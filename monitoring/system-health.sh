#!/bin/bash
# system-health.sh — Dashboard terminal : CPU, RAM, Disk, Load, Réseau

set -euo pipefail

RED='\033[0;31m'; YELLOW='\033[1;33m'; GREEN='\033[0;32m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

THRESHOLD_CPU=80
THRESHOLD_RAM=85
THRESHOLD_DISK=90

log_file="/var/log/system-health.log"

status_color() {
    local val=$1 warn=${2:-70} crit=${3:-90}
    if   (( val >= crit )); then echo -e "${RED}"
    elif (( val >= warn )); then echo -e "${YELLOW}"
    else                         echo -e "${GREEN}"
    fi
}

print_header() {
    clear
    echo -e "${BOLD}${CYAN}"
    echo "╔══════════════════════════════════════════════════════╗"
    echo "║           SYSTEM HEALTH DASHBOARD                   ║"
    printf "║  %-52s ║\n" "Host: $(hostname)  —  $(date '+%Y-%m-%d %H:%M:%S')"
    echo "╚══════════════════════════════════════════════════════╝"
    echo -e "${RESET}"
}

check_cpu() {
    local idle cpu_pct
    idle=$(vmstat 1 2 | tail -1 | awk '{print $15}')
    cpu_pct=$((100 - idle))
    local color; color=$(status_color "$cpu_pct" 70 "$THRESHOLD_CPU")
    printf "${BOLD}  CPU Usage :${RESET} ${color}%3d%%${RESET}\n" "$cpu_pct"
    echo "$(date) CPU=${cpu_pct}%" >> "$log_file" 2>/dev/null || true
}

check_ram() {
    local total used free_mem pct
    total=$(free -m | awk '/^Mem:/{print $2}')
    used=$(free  -m | awk '/^Mem:/{print $3}')
    free_mem=$(free -m | awk '/^Mem:/{print $4}')
    pct=$(( used * 100 / total ))
    local color; color=$(status_color "$pct" 70 "$THRESHOLD_RAM")
    printf "${BOLD}  RAM Usage :${RESET} ${color}%3d%%${RESET}  (%d MB used / %d MB total, %d MB free)\n" \
        "$pct" "$used" "$total" "$free_mem"
}

check_disk() {
    echo -e "${BOLD}  Disk Usage :${RESET}"
    df -h | awk 'NR>1 && $1 !~ /tmpfs|udev/ {
        pct=$5+0
        printf "    %-20s %5s used of %5s  (%s)\n", $6, $3, $2, $5
    }' | while IFS= read -r line; do
        local pct; pct=$(echo "$line" | grep -oP '\d+(?=%)' | tail -1)
        local color; color=$(status_color "${pct:-0}" 70 "$THRESHOLD_DISK")
        echo -e "${color}${line}${RESET}"
    done
}

check_load() {
    local cpus load1 load5 load15
    cpus=$(nproc)
    read -r load1 load5 load15 _ < /proc/loadavg
    local load_pct; load_pct=$(echo "$load1 $cpus" | awk '{printf "%d", ($1/$2)*100}')
    local color; color=$(status_color "$load_pct" 70 90)
    printf "${BOLD}  Load Avg  :${RESET} ${color}%s %s %s${RESET}  (%d CPU cores)\n" \
        "$load1" "$load5" "$load15" "$cpus"
}

check_network() {
    echo -e "${BOLD}  Network   :${RESET}"
    ip -4 addr show | awk '/inet / {printf "    %-10s %s\n", $NF, $2}' | head -5
    echo -e "    Connections actives : $(ss -tn state established | tail -n +2 | wc -l)"
}

check_top_processes() {
    echo -e "${BOLD}  Top Processes (CPU) :${RESET}"
    ps aux --sort=-%cpu | awk 'NR>1 && NR<=6 {
        printf "    %-20s  CPU:%5s%%  MEM:%5s%%\n", $11, $3, $4
    }'
}

check_uptime() {
    printf "${BOLD}  Uptime    :${RESET} %s\n" "$(uptime -p)"
}

print_section() { echo -e "\n${CYAN}── $1 $( printf '%.0s─' {1..40} )${RESET}"; }

main() {
    print_header
    print_section "CPU & LOAD"
    check_cpu
    check_load
    print_section "MÉMOIRE"
    check_ram
    print_section "DISQUE"
    check_disk
    print_section "RÉSEAU"
    check_network
    print_section "PROCESSUS"
    check_top_processes
    print_section "SYSTÈME"
    check_uptime
    echo ""
}

# Mode watch : rafraîchissement toutes les N secondes
if [[ "${1:-}" == "--watch" ]]; then
    interval="${2:-5}"
    while true; do main; sleep "$interval"; done
else
    main
fi
