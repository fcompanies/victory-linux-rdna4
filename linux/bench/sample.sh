#!/bin/sh
# Resource use of a benchmark run, sampled every few seconds into
# <run>/usage.csv until <leader pid> exits (bench.sh starts it beside the game).
#
#   sample.sh <run dir> <leader pid> [seconds between samples, default 2]
#
# Columns: unix time; the game process (the largest `victory*.exe run`
# process): resident RAM MB, CPU % of one core summed over its threads (100 =
# one core busy), thread count; the GPU (first amdgpu card): VRAM used MB,
# GTT (system memory mapped for the GPU) used MB, busy %, shader clock MHz;
# the whole system: RAM used MB (total - available), of total MB.
run=$1
leader=$2
every=${3:-2}
out="$run/usage.csv"
hz=$(getconf CLK_TCK)

card=
for d in /sys/class/drm/card*/device; do
    [ -r "$d/mem_info_vram_used" ] && { card=$d; break; }
done

echo "time,game_rss_mb,game_cpu_pct,game_threads,vram_mb,gtt_mb,gpu_busy_pct,gpu_sclk_mhz,sys_ram_used_mb,sys_ram_total_mb" > "$out"

game_pid() {
    best=
    best_rss=0
    for p in $(pgrep -f 'victory[^ /]*\.exe run'); do
        rss=$(awk '/^VmRSS:/ {print $2}' "/proc/$p/status" 2>/dev/null)
        [ -n "$rss" ] && [ "$rss" -gt "$best_rss" ] && { best=$p; best_rss=$rss; }
    done
    echo "$best"
}

pid=
last_ticks=
last_ns=
while kill -0 "$leader" 2>/dev/null; do
    # Picked again each time: early on the launcher's own processes are the
    # largest; the game grows past them as it loads.
    now_pid=$(game_pid)
    [ "$now_pid" = "$pid" ] || { pid=$now_pid; last_ticks=; }
    now_ns=$(date +%s%N)
    rss='' cpu='' threads=''
    if [ -n "$pid" ] && [ -r "/proc/$pid/stat" ]; then
        # utime + stime: fields 14 and 15, after the command name in brackets.
        ticks=$(sed 's/.*) //' "/proc/$pid/stat" | awk '{print $12 + $13}')
        rss=$(awk '/^VmRSS:/ {printf "%d", $2 / 1024}' "/proc/$pid/status")
        threads=$(awk '/^Threads:/ {print $2}' "/proc/$pid/status")
        if [ -n "$last_ticks" ]; then
            cpu=$(awk -v t="$((ticks - last_ticks))" -v ns="$((now_ns - last_ns))" -v hz="$hz" 'BEGIN {printf "%.0f", t / hz * 100 / (ns / 1e9)}')
        fi
        last_ticks=$ticks
        last_ns=$now_ns
    fi
    vram='' gtt='' busy='' sclk=''
    if [ -n "$card" ]; then
        vram=$(( $(cat "$card/mem_info_vram_used") / 1048576 ))
        gtt=$(( $(cat "$card/mem_info_gtt_used") / 1048576 ))
        busy=$(cat "$card/gpu_busy_percent" 2>/dev/null)
        sclk=$(sed -n 's/^[0-9]*: \([0-9]*\)Mhz \*$/\1/p' "$card/pp_dpm_sclk" 2>/dev/null)
    fi
    sys=$(awk '/^MemTotal:/ {t = $2} /^MemAvailable:/ {a = $2} END {printf "%d,%d", (t - a) / 1024, t / 1024}' /proc/meminfo)
    echo "$((now_ns / 1000000000)),$rss,$cpu,$threads,$vram,$gtt,$busy,$sclk,$sys" >> "$out"
    sleep "$every"
done
