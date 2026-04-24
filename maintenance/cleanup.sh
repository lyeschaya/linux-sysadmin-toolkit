#!/bin/bash
# cleanup.sh — Nettoyage automatique : logs anciens, tmp, cache, images Docker

set -euo pipefail

LOG_RETENTION_DAYS="${LOG_RETENTION_DAYS:-30}"
TMP_RETENTION_DAYS="${TMP_RETENTION_DAYS:-7}"
DRY_RUN=false
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=true

YELLOW='\033[1;33m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; RESET='\033[0m'
freed=0

info()   { echo -e "  ${GREEN}✔${RESET} $*"; }
action() { echo -e "  ${CYAN}→${RESET} $*"; }
warn()   { echo -e "  ${YELLOW}⚠${RESET} $*"; }

run() {
    if $DRY_RUN; then
        warn "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

size_of() { du -sb "$1" 2>/dev/null | awk '{print $1}' || echo 0; }

echo "━━━ Nettoyage système $(date '+%Y-%m-%d %H:%M:%S') ━━━"
$DRY_RUN && warn "MODE DRY-RUN — aucun fichier supprimé"
echo ""

# ── Logs anciens ──────────────────────────────────────────────────────────────
action "Logs de plus de ${LOG_RETENTION_DAYS} jours dans /var/log..."
before=$(size_of /var/log)
run "find /var/log -type f -name '*.log.*' -mtime +${LOG_RETENTION_DAYS} -delete 2>/dev/null || true"
run "find /var/log -type f -name '*.gz'   -mtime +${LOG_RETENTION_DAYS} -delete 2>/dev/null || true"
after=$(size_of /var/log)
(( freed += before - after ))
info "Logs: $(numfmt --to=iec $((before - after))) libérés"

# ── /tmp ──────────────────────────────────────────────────────────────────────
action "Fichiers /tmp de plus de ${TMP_RETENTION_DAYS} jours..."
before=$(size_of /tmp)
run "find /tmp -type f -atime +${TMP_RETENTION_DAYS} -delete 2>/dev/null || true"
after=$(size_of /tmp)
(( freed += before - after )) || true
info "Tmp: $(numfmt --to=iec $((before - after))) libérés"

# ── Cache apt ─────────────────────────────────────────────────────────────────
if command -v apt-get &>/dev/null; then
    action "Cache apt..."
    before=$(size_of /var/cache/apt/archives)
    run "apt-get clean -y &>/dev/null"
    after=$(size_of /var/cache/apt/archives)
    (( freed += before - after )) || true
    info "Cache apt: $(numfmt --to=iec $((before - after))) libérés"
fi

# ── Images/containers Docker inutilisés ───────────────────────────────────────
if command -v docker &>/dev/null; then
    action "Docker: images et containers inutilisés..."
    if ! $DRY_RUN; then
        docker_freed=$(docker system prune -f --volumes 2>/dev/null | grep "Total reclaimed" | \
            grep -oE '[0-9.]+[A-Z]?B' || echo "0B")
        info "Docker: $docker_freed libérés"
    else
        warn "[DRY-RUN] docker system prune -f --volumes"
    fi
fi

# ── Journaux systemd ─────────────────────────────────────────────────────────
if command -v journalctl &>/dev/null; then
    action "Journaux systemd (garder 2 semaines)..."
    if ! $DRY_RUN; then
        journalctl --vacuum-time=2weeks 2>/dev/null || true
        info "Journaux systemd nettoyés"
    else
        warn "[DRY-RUN] journalctl --vacuum-time=2weeks"
    fi
fi

echo ""
info "Total libéré (hors Docker/Journal): $(numfmt --to=iec $freed)"
