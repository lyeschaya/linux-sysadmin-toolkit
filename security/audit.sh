#!/bin/bash
# audit.sh — Audit de sécurité système et rapport

set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; RESET='\033[0m'
REPORT_FILE="/tmp/security-audit-$(date +%Y%m%d-%H%M%S).txt"

pass()  { printf "  ${GREEN}[PASS]${RESET} %s\n" "$*" | tee -a "$REPORT_FILE"; }
fail()  { printf "  ${RED}[FAIL]${RESET} %s\n" "$*" | tee -a "$REPORT_FILE"; }
warn()  { printf "  ${YELLOW}[WARN]${RESET} %s\n" "$*" | tee -a "$REPORT_FILE"; }
info()  { printf "  ${CYAN}[INFO]${RESET} %s\n" "$*" | tee -a "$REPORT_FILE"; }
section() {
    echo "" | tee -a "$REPORT_FILE"
    echo "━━━ $* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━" | tee -a "$REPORT_FILE"
}

score=0; total=0
check() {
    local label="$1"; shift
    (( total++ ))
    if eval "$@" &>/dev/null; then
        pass "$label"; (( score++ ))
    else
        fail "$label"
    fi
}

# ── SSH ───────────────────────────────────────────────────────────────────────
audit_ssh() {
    section "SSH"
    local conf="/etc/ssh/sshd_config"
    check "Root login désactivé"        "grep -Eq '^PermitRootLogin no' $conf"
    check "Auth par mot de passe OFF"   "grep -Eq '^PasswordAuthentication no' $conf"
    check "Clé publique activée"        "grep -Eq '^PubkeyAuthentication yes' $conf"
    check "X11 Forwarding désactivé"    "grep -Eq '^X11Forwarding no' $conf"
    check "MaxAuthTries ≤ 3"            "[[ \$(grep '^MaxAuthTries' $conf | awk '{print \$2}') -le 3 ]]"
    check "Protocol SSH 2 uniquement"   "grep -Eq '^Protocol 2' $conf"
}

# ── Pare-feu ─────────────────────────────────────────────────────────────────
audit_firewall() {
    section "Pare-feu"
    check "UFW installé"    "command -v ufw"
    check "UFW actif"       "ufw status | grep -q 'Status: active'"
    check "iptables présent" "command -v iptables"
}

# ── Utilisateurs ─────────────────────────────────────────────────────────────
audit_users() {
    section "Utilisateurs"
    # Comptes sans mot de passe
    local empty_pass
    empty_pass=$(awk -F: '($2 == "" || $2 == "!!" ) && $1 != "root"' /etc/shadow 2>/dev/null | cut -d: -f1)
    if [[ -z "$empty_pass" ]]; then
        pass "Aucun compte sans mot de passe"
    else
        fail "Comptes sans mot de passe: $empty_pass"
    fi

    # Comptes UID 0 hors root
    local uid0
    uid0=$(awk -F: '($3 == 0) && ($1 != "root")' /etc/passwd | cut -d: -f1)
    if [[ -z "$uid0" ]]; then
        pass "Seul root a l'UID 0"
    else
        fail "Comptes avec UID 0 (hors root): $uid0"
    fi

    # Sudo sans mot de passe
    if grep -r "NOPASSWD" /etc/sudoers /etc/sudoers.d/ 2>/dev/null | grep -qv "^#"; then
        warn "Entrées NOPASSWD dans sudoers (vérifier si intentionnel)"
    else
        pass "Pas de sudo NOPASSWD non commenté"
    fi
}

# ── Services ──────────────────────────────────────────────────────────────────
audit_services() {
    section "Services"
    local risky_services=(telnet rsh ftp vsftpd rpcbind)
    for svc in "${risky_services[@]}"; do
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            fail "Service risqué actif: $svc"
        else
            pass "Service $svc inactif/absent"
        fi
    done
    check "Fail2ban actif"  "systemctl is-active --quiet fail2ban"
}

# ── Système de fichiers ───────────────────────────────────────────────────────
audit_filesystem() {
    section "Système de fichiers"
    check "/tmp noexec"  "mount | grep 'on /tmp' | grep -q noexec"
    check "/tmp nosuid"  "mount | grep 'on /tmp' | grep -q nosuid"

    # Fichiers SUID suspects
    local suid_count
    suid_count=$(find / -perm /4000 -not -path "/proc/*" 2>/dev/null | wc -l)
    info "Fichiers SUID: $suid_count (vérifier manuellement si > 20)"
    (( suid_count <= 20 )) && (( score++ )); (( total++ ))

    # Permissions /etc/passwd et /etc/shadow
    check "/etc/passwd 644"  "[[ \$(stat -c %a /etc/passwd) == 644 ]]"
    check "/etc/shadow 640"  "[[ \$(stat -c %a /etc/shadow) -le 640 ]]"
}

# ── Kernel ────────────────────────────────────────────────────────────────────
audit_kernel() {
    section "Paramètres Kernel"
    check "ASLR activé (=2)"      "[[ \$(sysctl -n kernel.randomize_va_space) == 2 ]]"
    check "SYN cookies activés"   "[[ \$(sysctl -n net.ipv4.tcp_syncookies) == 1 ]]"
    check "IP forwarding OFF"     "[[ \$(sysctl -n net.ipv4.ip_forward) == 0 ]]"
    check "Redirects refusés"     "[[ \$(sysctl -n net.ipv4.conf.all.accept_redirects) == 0 ]]"
}

# ── Mises à jour ──────────────────────────────────────────────────────────────
audit_updates() {
    section "Mises à jour"
    check "unattended-upgrades installé"  "dpkg -l unattended-upgrades 2>/dev/null | grep -q '^ii'"
    local pending
    pending=$(apt-get -s upgrade 2>/dev/null | grep "^[0-9]" | awk '{print $1}')
    if [[ "${pending:-0}" -eq 0 ]]; then
        pass "Système à jour"
    else
        warn "$pending mise(s) à jour en attente"
    fi
}

# ── Résumé ────────────────────────────────────────────────────────────────────
print_summary() {
    local pct=$(( score * 100 / total ))
    echo "" | tee -a "$REPORT_FILE"
    echo "════════════════════════════════════════" | tee -a "$REPORT_FILE"
    printf "  Score : %d/%d (%d%%)\n" "$score" "$total" "$pct" | tee -a "$REPORT_FILE"
    if   (( pct >= 80 )); then echo -e "  ${GREEN}Niveau : BON${RESET}" | tee -a "$REPORT_FILE"
    elif (( pct >= 60 )); then echo -e "  ${YELLOW}Niveau : MOYEN — améliorations recommandées${RESET}" | tee -a "$REPORT_FILE"
    else                       echo -e "  ${RED}Niveau : FAIBLE — exécuter harden.sh${RESET}" | tee -a "$REPORT_FILE"
    fi
    echo "  Rapport: $REPORT_FILE" | tee -a "$REPORT_FILE"
}

# ── Main ──────────────────────────────────────────────────────────────────────
{
echo "AUDIT SÉCURITÉ — $(hostname) — $(date)"
echo "Système: $(uname -r)  |  OS: $(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"')"
} | tee "$REPORT_FILE"

audit_ssh
audit_firewall
audit_users
audit_services
audit_filesystem
audit_kernel
audit_updates
print_summary
