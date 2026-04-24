#!/bin/bash
# process-monitor.sh — Surveille des processus et les redémarre si nécessaire
# Usage: ./process-monitor.sh [config_file]
# Config: une ligne par processus — "nom_service:commande_restart"

set -euo pipefail

CONFIG_FILE="${1:-/etc/process-monitor.conf}"
LOG_FILE="/var/log/process-monitor.log"
MAX_RESTART_ATTEMPTS=3

declare -A restart_counts

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" | tee -a "$LOG_FILE" 2>/dev/null || true; }

is_running() {
    local service=$1
    # essaie systemd d'abord, puis pgrep
    if command -v systemctl &>/dev/null && systemctl is-active --quiet "$service" 2>/dev/null; then
        return 0
    elif pgrep -x "$service" &>/dev/null; then
        return 0
    fi
    return 1
}

restart_service() {
    local service=$1 cmd=$2
    local count="${restart_counts[$service]:-0}"

    if (( count >= MAX_RESTART_ATTEMPTS )); then
        log "CRITICAL" "$service: max restart attempts ($MAX_RESTART_ATTEMPTS) atteint — intervention manuelle requise"
        return 1
    fi

    log "WARN" "$service: processus mort — tentative de redémarrage ($((count+1))/$MAX_RESTART_ATTEMPTS)"
    if command -v systemctl &>/dev/null && systemctl list-units --type=service | grep -q "$service"; then
        systemctl restart "$service" && log "INFO" "$service: redémarré via systemctl"
    else
        eval "$cmd" && log "INFO" "$service: redémarré via commande: $cmd"
    fi
    restart_counts[$service]=$(( count + 1 ))
}

monitor_from_config() {
    while IFS=: read -r service cmd || [[ -n "$service" ]]; do
        [[ "$service" =~ ^#|^$ ]] && continue
        service=$(echo "$service" | xargs)
        cmd=$(echo "$cmd" | xargs)
        if is_running "$service"; then
            log "INFO" "$service: OK"
            restart_counts[$service]=0
        else
            restart_service "$service" "$cmd"
        fi
    done < "$CONFIG_FILE"
}

# Si pas de config, lire depuis l'argument ou stdin
if [[ -f "$CONFIG_FILE" ]]; then
    log "INFO" "--- Début monitoring (config: $CONFIG_FILE) ---"
    monitor_from_config
else
    log "WARN" "Fichier de config introuvable: $CONFIG_FILE"
    log "INFO" "Exemple de config:"
    echo "nginx:systemctl start nginx"
    echo "mysql:systemctl start mysql"
    echo "redis-server:systemctl start redis"
fi
