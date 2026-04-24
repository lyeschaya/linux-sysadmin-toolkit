#!/bin/bash
# watchdog.sh — Surveillance continue de services avec redémarrage automatique
# Usage: ./watchdog.sh [service1 service2 ...]
# Ou    : définir SERVICES="nginx mysql redis" comme variable d'env

set -euo pipefail

SERVICES="${SERVICES:-nginx mysql redis}"
INTERVAL="${WATCHDOG_INTERVAL:-30}"
MAX_RETRIES="${WATCHDOG_MAX_RETRIES:-3}"
LOG_FILE="/var/log/watchdog.log"
ALERT_EMAIL="${ALERT_EMAIL:-}"

declare -A retry_count
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RESET='\033[0m'

log() {
    local level=$1; shift
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$level] $*" | tee -a "$LOG_FILE"
}

send_alert() {
    local msg=$1
    log "ALERT" "$msg"
    if [[ -n "$ALERT_EMAIL" ]] && command -v mail &>/dev/null; then
        echo "$msg" | mail -s "[$(hostname)] Watchdog Alert" "$ALERT_EMAIL"
    fi
}

is_service_up() {
    local svc=$1
    systemctl is-active --quiet "$svc" 2>/dev/null
}

restart_service() {
    local svc=$1
    local count="${retry_count[$svc]:-0}"

    if (( count >= MAX_RETRIES )); then
        send_alert "CRITIQUE: $svc down après $MAX_RETRIES tentatives — intervention requise"
        return 1
    fi

    (( count++ ))
    retry_count[$svc]=$count
    log "WARN" "$svc DOWN — tentative de redémarrage ($count/$MAX_RETRIES)"

    if systemctl restart "$svc" 2>/dev/null; then
        sleep 3
        if is_service_up "$svc"; then
            log "INFO" "$svc redémarré avec succès"
            retry_count[$svc]=0
            return 0
        fi
    fi
    log "ERROR" "$svc: échec redémarrage ($count/$MAX_RETRIES)"
    return 1
}

monitor_services() {
    read -ra service_list <<< "$SERVICES"

    for svc in "${service_list[@]}"; do
        if is_service_up "$svc"; then
            log "INFO" "$svc OK"
            retry_count[$svc]=0
        else
            restart_service "$svc" || true
        fi
    done
}

handle_signal() { log "INFO" "Watchdog arrêté (signal reçu)"; exit 0; }
trap handle_signal SIGTERM SIGINT

# ── Mode daemon ou one-shot ───────────────────────────────────────────────────
if [[ $# -gt 0 ]]; then
    SERVICES="$*"
fi

log "INFO" "═══ Watchdog démarré — services: $SERVICES (interval: ${INTERVAL}s) ═══"

while true; do
    monitor_services
    sleep "$INTERVAL"
done
