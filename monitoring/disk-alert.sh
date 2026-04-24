#!/bin/bash
# disk-alert.sh — Alerte quand l'utilisation disque dépasse le seuil

set -euo pipefail

THRESHOLD="${DISK_THRESHOLD:-90}"
LOG_FILE="/var/log/disk-alert.log"
ALERT_EMAIL="${ALERT_EMAIL:-}"

timestamp() { date '+%Y-%m-%d %H:%M:%S'; }

log() { echo "[$(timestamp)] $*" | tee -a "$LOG_FILE" 2>/dev/null || echo "[$(timestamp)] $*"; }

send_alert() {
    local mount=$1 usage=$2
    local msg="ALERTE DISQUE — $(hostname): $mount à ${usage}% (seuil: ${THRESHOLD}%)"
    log "ALERT: $msg"
    if [[ -n "$ALERT_EMAIL" ]] && command -v mail &>/dev/null; then
        echo "$msg" | mail -s "[$( hostname)] Disk Alert: $mount" "$ALERT_EMAIL"
    fi
}

check_disks() {
    local alert_raised=0
    while IFS= read -r line; do
        local pct mount
        pct=$(echo "$line" | awk '{print $5}' | tr -d '%')
        mount=$(echo "$line" | awk '{print $6}')
        if (( pct >= THRESHOLD )); then
            send_alert "$mount" "$pct"
            alert_raised=1
        else
            log "OK: $mount à ${pct}%"
        fi
    done < <(df -h | awk 'NR>1 && $1 !~ /tmpfs|udev/')
    return $alert_raised
}

log "--- Vérification disque (seuil: ${THRESHOLD}%) ---"
check_disks
