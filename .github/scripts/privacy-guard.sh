#!/bin/sh
# Fails if a tracked file holds something that does not belong in a public
# repository: a home folder path, a Nix store path, an e-mail address other
# than GitHub's no-reply ones, a private IPv4 address, a Windows binary, a
# binary file not allowed below, or a file over 5 MB.
#
# Only generic patterns: nothing here names a person or a machine.
# Run from anywhere inside the repository: .github/scripts/privacy-guard.sh
set -eu
cd "$(git rev-parse --show-toplevel)"

# Binary files that are meant to be here.
ALLOWED_BINARIES='crates/victory-formats/src/bcpack-tables.bin'
# Private addresses used as obvious examples in tests (an RTSP URL the media
# module must refuse).
ALLOWED_ADDRESSES='10.0.0.1'
MAX_BYTES=$((5 * 1024 * 1024))

failed=0
fail() {
    echo "::error::$1"
    failed=1
}

# Text matches of an extended regex in tracked text files, this script left
# out (its patterns would match themselves). Prints file:line:match.
matches() {
    git grep -nIoE -e "$1" -- . ':(exclude).github/scripts/privacy-guard.sh' || true
}

# Where, as file:line only: what was found is not repeated in the log,
# which is as public as the repository.
report() {
    what=$1
    found=$2
    if [ -n "$found" ]; then
        fail "$what in tracked files:"
        printf '%s\n' "$found" | cut -d: -f1,2 | sed 's/^/    /'
    fi
}

# Home folders: /home/<name>/ and /Users/<name>/.
report "home folder paths" "$(matches '/(home|Users)/[A-Za-z0-9._-]+/')"

# Nix store paths.
report "Nix store paths" "$(matches '/nix/store/')"

# E-mail addresses, except GitHub's and the co-author's no-reply ones.
report "e-mail addresses" "$(matches '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' \
    | grep -vE '@users\.noreply\.github\.com$|:noreply@anthropic\.com$' || true)"

# Private IPv4 addresses (10/8, 172.16/12, 192.168/16), whole addresses only.
octet='(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
private="(10\\.$octet|172\\.(1[6-9]|2[0-9]|3[01])|192\\.168)\\.$octet\\.$octet"
# (Each match with the character on either side; those are cut off before
# the address is compared with the allowed ones.)
found=$(matches "(^|[^0-9.])$private([^0-9.]|\$)" \
    | awk -F: -v allowed=" $ALLOWED_ADDRESSES " '{
        address = $3
        gsub(/^[^0-9]+|[^0-9]+$/, "", address)
        if (index(allowed, " " address " ") == 0) print $1 ":" $2
    }')
report "private IPv4 addresses" "$found"

# Windows binaries and debug databases.
report "executables, DLLs or PDBs" "$(git ls-files | grep -iE '\.(exe|dll|pdb|sys|lib|obj)$' | sed 's/$/:/' || true)"

# Any other binary file (git's own test: not text) that is not allowed above.
text=$(mktemp)
trap 'rm -f "$text"' EXIT
git grep -Il '' | sort > "$text"
binaries=$(git ls-files | sort | comm -23 - "$text")
for allowed in $ALLOWED_BINARIES; do
    binaries=$(printf '%s\n' "$binaries" | grep -vxF "$allowed" || true)
done
report "binary files not on the allowed list" "$(printf '%s' "$binaries" | sed 's/$/:/')"

# Big files.
big=$(git ls-files -z | xargs -0 du -b -- | awk -v max="$MAX_BYTES" '$1 > max { print $2 ":" $1 " bytes" }')
report "files over 5 MB" "$big"

if [ "$failed" = 0 ]; then
    echo "privacy guard: nothing found"
fi
exit "$failed"
