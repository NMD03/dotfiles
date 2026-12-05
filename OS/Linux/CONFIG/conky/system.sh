#!/usr/bin/env bash
#
# Extra system lines for the conky widget (${execpi} in claude.conf):
# CPU temperature and GPU, which conky has no built-in for (except NVIDIA).

# CPU package temperature: Intel x86_pkg_temp, AMD k10temp/zenpower, else ACPI
cpu_temp() {
    local z h
    for z in /sys/class/thermal/thermal_zone*; do
        [[ $(cat "$z/type" 2>/dev/null) == x86_pkg_temp ]] && { echo $(($(cat "$z/temp") / 1000)); return; }
    done
    for h in /sys/class/hwmon/hwmon*; do
        case $(cat "$h/name" 2>/dev/null) in
        k10temp | zenpower) echo $(($(cat "$h/temp1_input") / 1000)); return ;;
        esac
    done
    for z in /sys/class/thermal/thermal_zone*; do
        [[ $(cat "$z/type" 2>/dev/null) == acpitz ]] && { echo $(($(cat "$z/temp") / 1000)); return; }
    done
}

gib() { awk -v b="$1" 'BEGIN { printf "%.1f", b / 1073741824 }'; }

gpus() {
    local card dev driver
    for card in /sys/class/drm/card[0-9]*; do
        [[ ${card##*/} == *-* ]] && continue # connectors like card1-DP-1
        dev=$card/device
        driver=$(basename "$(readlink "$dev/driver")" 2>/dev/null)
        case $driver in
        amdgpu)
            printf '${color2}GPU ${alignr}%s%% · VRAM %s / %s GiB\n' \
                "$(cat "$dev/gpu_busy_percent" 2>/dev/null)" \
                "$(gib "$(cat "$dev/mem_info_vram_used" 2>/dev/null || echo 0)")" \
                "$(gib "$(cat "$dev/mem_info_vram_total" 2>/dev/null || echo 0)")"
            ;;
        i915)
            # Intel: utilisation needs root (intel_gpu_top), the clock is readable
            printf '${color2}GPU ${alignr}%s / %s MHz\n' \
                "$(cat "$card/gt_cur_freq_mhz" 2>/dev/null)" "$(cat "$card/gt_max_freq_mhz" 2>/dev/null)"
            ;;
        nvidia)
            command -v nvidia-smi >/dev/null || continue
            nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total \
                --format=csv,noheader,nounits 2>/dev/null | head -1 |
                awk -F', ' '{ printf "${color2}GPU ${alignr}%s%% · VRAM %.1f / %.1f GiB\n", $1, $2/1024, $3/1024 }'
            ;;
        esac # evdi (DisplayLink), virtio, simpledrm...: no useful stats
    done
}

t=$(cpu_temp)
[[ -n $t ]] && printf '${color2}Temp ${alignr}%s°C\n' "$t"
gpus
