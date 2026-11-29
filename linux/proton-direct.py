# Runs Proton's own `proton` script without its steam.exe wrapper, so a
# program can be started through Proton outside a Steam game launch:
#
#   python3 proton-direct.py <path of proton> run <program> [args...]
#
# Proton's folder goes first on the module path (its bundled modules, such as
# filelock); the script is read, the steam.exe entry dropped from the command
# it builds, and run as if it were started directly.
import os
import sys

proton = sys.argv[1]
sys.path.insert(0, os.path.dirname(proton))
sys.argv = [proton] + sys.argv[2:]
source = open(proton).read()
source = source.replace(', "c:\\\\windows\\\\system32\\\\steam.exe"', '')
exec(compile(source, proton, 'exec'), {'__file__': proton, '__name__': '__main__'})
