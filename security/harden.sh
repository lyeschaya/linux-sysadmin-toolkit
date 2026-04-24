#!/bin/bash
# harden.sh — Durcissement SSH + pare-feu UFW + paramètres kernel
# DOIT être exécuté en root. Testé sur Ubuntu 20.04/22.04 et Debian 11/12.

set -euo pipefail

[[ "$(id -u)" -eq 0 ]] || { echo "Ce script doit être exécuté en root." >&2; exit 1; }

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; RESET='\033[0m'
LOG="/var/log/harden.log"

ok()   { echo -e "  ${GREEN}✔${RESET} $*" | tee -a "$LOG"; }
warn() { echo -e "  ${YELLOW}⚠${RESET} $*" | tee -a "$LOG"; }
info() { echo -e "  ${CYAN}→${RESET} $*" | tee -a "$LOG"; }
section() { echo -e "\n${CYAN}━━━ $* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}" | tee -a "$LOG"; }

# ── SSH Hardening ─────────────────────────────────────────────────────────────
harden_ssh() {
    section "SSH Hardening"
    local sshd_conf="/etc/ssh/sshd_config"
    cp "$sshd_conf" "${sshd_conf}.bak.$(date +%s)"
    info "Sauvegarde: ${sshd_conf}.bak"

    declare -A settings=(
        [PermitRootLogin]="no"
        [PasswordAuthentication]="no"
        [PubkeyAuthentication]="yes"
        [X11Forwarding]="no"
        [MaxAuthTries]="3"
        [LoginGraceTime]="30"
        [ClientAliveInterval]="300"
        [ClientAliveCountMax]="2"
        [Protocol]="2"
        [PermitEmptyPasswords]="no"
        [AllowAgentForwarding]="no"
        [AllowTcpForwarding]="no"
    )

    for key in "${!settings[@]}"; do
        local val="${settings[$key]}"
        if grep -qE "^#?${key}" "$sshd_conf"; then
            sed -i "s|^#*${key}.*|${key} ${val}|" "$sshd_conf"
        else
            echo "${key} ${val}" >> "$sshd_conf"
        fi
        ok "$key = $val"
    done

    if sshd -t; then
        systemctl reload sshd
        ok "SSH rechargé avec succès"
    else
        warn "Erreur de config SSH — restauration"
        cp "${sshd_conf}.bak."* "$sshd_conf"
    fi
}

# ── Pare-feu UFW ─────────────────────────────────────────────────────────────
configure_ufw() {
    section "Pare-feu UFW"
    if ! command -v ufw &>/dev/null; then
        info "Installation de ufw..."
        apt-get install -y ufw &>/dev/null
    fi

    ufw --force reset
    ufw default deny incoming
    ufw default allow outgoing
    ufw allow ssh
    ufw allow 80/tcp
    ufw allow 443/tcp
    ufw --force enable

    ok "UFW activé — règles: SSH(22), HTTP(80), HTTPS(443)"
    ufw status verbose | tee -a "$LOG"
}

# ── Paramètres Kernel ─────────────────────────────────────────────────────────
harden_kernel() {
    section "Paramètres Kernel (sysctl)"
    local sysctl_file="/etc/sysctl.d/99-harden.conf"
    cat > "$sysctl_file" <<'EOF'
# Protection réseau
net.ipv4.ip_forward = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.tcp_syncookies = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1

# Protection contre les dépassements de buffer
kernel.randomize_va_space = 2
kernel.dmesg_restrict = 1
kernel.kptr_restrict = 2
EOF
    sysctl --system &>/dev/null
    ok "Paramètres kernel appliqués ($sysctl_file)"
}

# ── Fail2ban ─────────────────────────────────────────────────────────────────
install_fail2ban() {
    section "Fail2ban"
    if ! command -v fail2ban-server &>/dev/null; then
        apt-get install -y fail2ban &>/dev/null
        ok "Fail2ban installé"
    else
        ok "Fail2ban déjà présent"
    fi

    cat > /etc/fail2ban/jail.local <<'EOF'
[DEFAULT]
bantime  = 3600
findtime = 600
maxretry = 5

[sshd]
enabled  = true
port     = ssh
logpath  = %(sshd_log)s
EOF
    systemctl enable --now fail2ban
    ok "Fail2ban activé (SSH: 5 essais max, ban 1h)"
}

# ── Mises à jour automatiques ─────────────────────────────────────────────────
enable_auto_updates() {
    section "Mises à jour automatiques"
    apt-get install -y unattended-upgrades &>/dev/null
    dpkg-reconfigure -plow unattended-upgrades <<< "yes" &>/dev/null || true
    ok "unattended-upgrades activé"
}

# ── Main ──────────────────────────────────────────────────────────────────────
echo "$(date) ═══ DÉBUT DURCISSEMENT ═══" > "$LOG"
harden_ssh
configure_ufw
harden_kernel
install_fail2ban
enable_auto_updates

echo ""
ok "Durcissement terminé. Log: $LOG"
warn "Vérifiez votre accès SSH avant de fermer cette session !"
