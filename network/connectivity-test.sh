#!/bin/bash
# connectivity-test.sh — Diagnostic réseau complet

set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; RESET='\033[0m'

ok()      { printf "  ${GREEN}✔${RESET} %-35s %s\n" "$1" "${2:-}"; }
fail()    { printf "  ${RED}✗${RESET} %-35s %s\n" "$1" "${2:-}"; }
section() { echo -e "\n${CYAN}━━━ $* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"; }

TARGETS_HTTP=("google.com" "github.com" "cloudflare.com")
DNS_SERVERS=("8.8.8.8" "1.1.1.1" "9.9.9.9")

# ── Interfaces réseau ─────────────────────────────────────────────────────────
section "Interfaces réseau"
ip -4 addr show | awk '/inet / {printf "  %-10s %s\n", $NF, $2}'

# ── Passerelle ────────────────────────────────────────────────────────────────
section "Passerelle par défaut"
gw=$(ip route | awk '/default/{print $3}' | head -1)
if ping -c1 -W2 "$gw" &>/dev/null 2>&1; then
    ok "Passerelle $gw" "$(ping -c1 "$gw" 2>/dev/null | grep 'time=' | awk -F'time=' '{print $2}')"
else
    fail "Passerelle $gw" "inaccessible"
fi

# ── DNS ───────────────────────────────────────────────────────────────────────
section "Résolution DNS"
for dns in "${DNS_SERVERS[@]}"; do
    if dig +short +time=2 @"$dns" google.com &>/dev/null; then
        ok "DNS $dns" "OK"
    else
        fail "DNS $dns" "timeout"
    fi
done

# ── Connectivité HTTP ────────────────────────────────────────────────────────
section "Connectivité HTTP/S"
for host in "${TARGETS_HTTP[@]}"; do
    http_code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "https://${host}" 2>/dev/null || echo "000")
    latency=$(curl -s -o /dev/null -w "%{time_total}s" --max-time 5 "https://${host}" 2>/dev/null || echo "?")
    if [[ "$http_code" =~ ^[23] ]]; then
        ok "https://$host" "HTTP $http_code — ${latency}"
    else
        fail "https://$host" "HTTP $http_code"
    fi
done

# ── Ports ouverts locaux ──────────────────────────────────────────────────────
section "Ports en écoute (locaux)"
ss -tlnp | awk 'NR>1 {printf "  %-25s %s\n", $4, $6}' | sort

# ── Statistiques réseau ───────────────────────────────────────────────────────
section "Statistiques"
IFACE=$(ip route | awk '/default/{print $5}' | head -1)
if [[ -n "$IFACE" ]]; then
    rx=$(cat "/sys/class/net/${IFACE}/statistics/rx_bytes" 2>/dev/null | numfmt --to=iec)
    tx=$(cat "/sys/class/net/${IFACE}/statistics/tx_bytes" 2>/dev/null | numfmt --to=iec)
    printf "  Interface %-10s  RX: %-10s  TX: %s\n" "$IFACE" "$rx" "$tx"
fi

echo ""
echo -e "${GREEN}Diagnostic réseau terminé.${RESET}"
