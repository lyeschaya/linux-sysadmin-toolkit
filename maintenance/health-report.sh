#!/bin/bash
# health-report.sh — Rapport complet de santé système (texte ou HTML)
# Usage: ./health-report.sh [--html]

set -euo pipefail

HTML_MODE=false
[[ "${1:-}" == "--html" ]] && HTML_MODE=true

REPORT_DIR="/var/log/reports"
DATE=$(date '+%Y-%m-%d_%H-%M')
EXT=$( $HTML_MODE && echo "html" || echo "txt" )
REPORT="${REPORT_DIR}/health-${DATE}.${EXT}"
mkdir -p "$REPORT_DIR"

# ── Helpers ───────────────────────────────────────────────────────────────────
row() { printf "  %-30s %s\n" "$1:" "$2"; }

if $HTML_MODE; then
    header() { echo "<h2>$*</h2>"; }
    para()   { echo "<pre>$*</pre>"; }
    open()   { echo '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Health Report</title>
<style>body{font-family:monospace;background:#1e1e2e;color:#cdd6f4;padding:2rem}
h1{color:#89dceb}h2{color:#a6e3a1;border-bottom:1px solid #45475a}
pre{background:#313244;padding:1rem;border-radius:4px;overflow-x:auto}
.ok{color:#a6e3a1}.warn{color:#f9e2af}.fail{color:#f38ba8}</style></head><body>'; }
    close()  { echo "</body></html>"; }
    title()  { echo "<h1>$*</h1>"; }
else
    header() { echo ""; echo "━━━ $* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"; }
    para()   { echo "  $*"; }
    open()   { true; }
    close()  { true; }
    title()  { echo "═══ $* ═══"; }
fi

{
open
title "RAPPORT SANTÉ SYSTÈME — $(hostname) — $(date '+%Y-%m-%d %H:%M:%S')"

# ── Infos système ──────────────────────────────────────────────────────────
header "SYSTÈME"
row "Hostname"   "$(hostname -f 2>/dev/null || hostname)"
row "OS"         "$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"')"
row "Kernel"     "$(uname -r)"
row "Uptime"     "$(uptime -p)"
row "Date"       "$(date)"

# ── CPU ───────────────────────────────────────────────────────────────────
header "CPU"
idle=$(vmstat 1 2 2>/dev/null | tail -1 | awk '{print $15}')
cpu_pct=$((100 - idle))
row "Utilisation"   "${cpu_pct}%"
row "Cores"          "$(nproc)"
row "Load average"  "$(cat /proc/loadavg | awk '{print $1, $2, $3}')"
row "Architecture"  "$(uname -m)"

# ── Mémoire ───────────────────────────────────────────────────────────────
header "MÉMOIRE"
free -h | awk 'NR==2{printf "  %-30s %s / %s (libre: %s)\n", "RAM:", $3, $2, $4}'
free -h | awk 'NR==3 && $2!="0B"{printf "  %-30s %s / %s\n", "Swap:", $3, $2}'

# ── Disque ────────────────────────────────────────────────────────────────
header "DISQUE"
df -h | awk 'NR>1 && $1 !~ /tmpfs|udev/ {
    printf "  %-25s %6s / %6s utilisé (%s)\n", $6, $3, $2, $5
}'

# ── Réseau ────────────────────────────────────────────────────────────────
header "RÉSEAU"
ip -4 addr | awk '/inet / {printf "  %-10s %s\n", $NF, $2}'
row "Connexions actives" "$(ss -tn state established 2>/dev/null | tail -n +2 | wc -l)"

# ── Services critiques ────────────────────────────────────────────────────
header "SERVICES"
for svc in ssh docker nginx mysql postgresql redis fail2ban; do
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
        printf "  %-20s %s\n" "$svc" "actif"
    elif systemctl list-units --type=service 2>/dev/null | grep -q "$svc"; then
        printf "  %-20s %s\n" "$svc" "inactif"
    fi
done

# ── Top processus ─────────────────────────────────────────────────────────
header "TOP PROCESSUS (CPU)"
ps aux --sort=-%cpu 2>/dev/null | awk 'NR>1 && NR<=8 {
    printf "  %-25s CPU:%5s%%  MEM:%5s%%\n", $11, $3, $4
}'

# ── Dernières connexions ──────────────────────────────────────────────────
header "DERNIÈRES CONNEXIONS"
last 2>/dev/null | head -8 | awk '{printf "  %s\n", $0}'

# ── Sécurité rapide ───────────────────────────────────────────────────────
header "SÉCURITÉ"
ufw_status=$(ufw status 2>/dev/null | head -1 || echo "non disponible")
f2b_status=$(systemctl is-active fail2ban 2>/dev/null || echo "inactif")
row "UFW"       "$ufw_status"
row "Fail2ban"  "$f2b_status"
updates=$(apt-get -s upgrade 2>/dev/null | grep "^[0-9]" | awk '{print $1}' || echo "?")
row "Mises à jour en attente" "$updates"

close
} > "$REPORT"

echo "Rapport généré : $REPORT"
$HTML_MODE && echo "Ouvrir dans un navigateur : firefox $REPORT"
