#!/bin/bash
# log-analyzer.sh — Analyse des logs système et génération d'un rapport

set -euo pipefail

RED='\033[0;31m'; YELLOW='\033[1;33m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; RESET='\033[0m'

SYSLOG="${SYSLOG:-/var/log/syslog}"
AUTH_LOG="${AUTH_LOG:-/var/log/auth.log}"
REPORT_DIR="${REPORT_DIR:-/var/log/reports}"
DATE=$(date '+%Y-%m-%d')
REPORT="${REPORT_DIR}/log-report-${DATE}.txt"

section() { echo -e "\n${CYAN}━━━ $* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"; }
row()      { printf "  %-35s %s\n" "$1" "$2"; }

mkdir -p "$REPORT_DIR"

{
echo "════════════════════════════════════════════════"
echo "  RAPPORT D'ANALYSE LOGS — $(hostname)"
echo "  Généré le : $(date '+%Y-%m-%d %H:%M:%S')"
echo "════════════════════════════════════════════════"

# ── Erreurs système ────────────────────────────────────────────────────────
echo ""
echo "━━━ ERREURS SYSTÈME (dernières 24h) ━━━━━━━━━━━━"
if [[ -f "$SYSLOG" ]]; then
    local_errors=$(grep -iE "error|critical|emerg|alert|crit" "$SYSLOG" \
        --since="$(date -d '24 hours ago' '+%b %e %H:%M:%S' 2>/dev/null || date -v-24H '+%b %e %H:%M:%S')" \
        2>/dev/null | tail -20 || \
        grep -iE "error|critical|emerg" "$SYSLOG" | tail -20)
    echo "$local_errors" | head -20
    echo "Total: $(echo "$local_errors" | wc -l) entrées"
else
    echo "  syslog introuvable ($SYSLOG)"
fi

# ── Tentatives SSH ─────────────────────────────────────────────────────────
echo ""
echo "━━━ SÉCURITÉ SSH ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
if [[ -f "$AUTH_LOG" ]]; then
    failed=$(grep -c "Failed password" "$AUTH_LOG" 2>/dev/null || echo 0)
    accepted=$(grep -c "Accepted"      "$AUTH_LOG" 2>/dev/null || echo 0)
    invalid=$(grep -c "Invalid user"   "$AUTH_LOG" 2>/dev/null || echo 0)
    printf "  Connexions réussies  : %d\n"  "$accepted"
    printf "  Mots de passe faux   : %d\n"  "$failed"
    printf "  Utilisateurs invalides: %d\n" "$invalid"

    echo ""
    echo "  Top 5 IPs suspectes (echecs):"
    grep "Failed password" "$AUTH_LOG" 2>/dev/null | \
        grep -oE 'from [0-9.]+' | awk '{print $2}' | \
        sort | uniq -c | sort -rn | head -5 | \
        awk '{printf "    %-20s %d tentatives\n", $2, $1}'
else
    echo "  auth.log introuvable ($AUTH_LOG)"
fi

# ── Utilisation disque ─────────────────────────────────────────────────────
echo ""
echo "━━━ UTILISATION DISQUE ━━━━━━━━━━━━━━━━━━━━━━━━━"
df -h | awk 'NR==1 || $1 !~ /tmpfs|udev/' | column -t

# ── OOM Killer ────────────────────────────────────────────────────────────
echo ""
echo "━━━ OOM KILLER (mémoire) ━━━━━━━━━━━━━━━━━━━━━━━"
oom_count=$(dmesg 2>/dev/null | grep -c "Killed process" || echo 0)
if (( oom_count > 0 )); then
    printf "  ALERTE: %d processus tués par OOM\n" "$oom_count"
    dmesg 2>/dev/null | grep "Killed process" | tail -5
else
    echo "  Aucun événement OOM détecté"
fi

# ── Fichiers gros/récents ──────────────────────────────────────────────────
echo ""
echo "━━━ GROS FICHIERS LOG (>100MB) ━━━━━━━━━━━━━━━━━"
find /var/log -type f -size +100M 2>/dev/null | while read -r f; do
    printf "  %-50s %s\n" "$f" "$(du -sh "$f" | awk '{print $1}')"
done || echo "  Aucun fichier > 100MB"

echo ""
echo "════ FIN DU RAPPORT ════"
} | tee "$REPORT"

echo -e "\n${GREEN}Rapport sauvegardé :${RESET} $REPORT"
