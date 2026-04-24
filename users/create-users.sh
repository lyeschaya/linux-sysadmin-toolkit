#!/bin/bash
# create-users.sh — Création en masse d'utilisateurs depuis un fichier CSV
# Format CSV: username,fullname,groups,ssh_pubkey
# Exemple:    jdupont,"Jean Dupont",sudo:docker,ssh-ed25519 AAAA...

set -euo pipefail

[[ "$(id -u)" -eq 0 ]] || { echo "Ce script requiert root." >&2; exit 1; }

CSV_FILE="${1:-users.csv}"
LOG_FILE="/var/log/user-creation.log"
DEFAULT_SHELL="/bin/bash"
PASSWORD_LENGTH=16

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RESET='\033[0m'
ok()   { echo -e "  ${GREEN}✔${RESET} $*" | tee -a "$LOG_FILE"; }
err()  { echo -e "  ${RED}✗${RESET} $*" | tee -a "$LOG_FILE"; }
warn() { echo -e "  ${YELLOW}⚠${RESET} $*" | tee -a "$LOG_FILE"; }

generate_password() {
    tr -dc 'A-Za-z0-9!@#$%^&*' </dev/urandom | head -c "$PASSWORD_LENGTH"
}

create_user() {
    local username="$1" fullname="$2" groups="$3" pubkey="$4"

    # Validation
    if [[ ! "$username" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
        err "Nom d'utilisateur invalide: $username"; return 1
    fi

    # Déjà existant ?
    if id "$username" &>/dev/null; then
        warn "Utilisateur $username existe déjà — mise à jour groupes"
    else
        local password; password=$(generate_password)
        useradd -m -s "$DEFAULT_SHELL" -c "$fullname" "$username"
        echo "$username:$password" | chpasswd
        chage -d 0 "$username"   # force changement au premier login
        ok "$username créé  (mot de passe temporaire loggué)"
        echo "$(date) | $username | $password" >> /var/log/user-passwords.log
        chmod 600 /var/log/user-passwords.log
    fi

    # Groupes
    if [[ -n "$groups" ]]; then
        IFS=':' read -ra group_list <<< "$groups"
        for grp in "${group_list[@]}"; do
            if getent group "$grp" &>/dev/null; then
                usermod -aG "$grp" "$username"
                ok "$username ajouté au groupe $grp"
            else
                warn "Groupe inexistant ignoré: $grp"
            fi
        done
    fi

    # Clé SSH
    if [[ -n "$pubkey" ]]; then
        local ssh_dir="/home/${username}/.ssh"
        mkdir -p "$ssh_dir"
        echo "$pubkey" >> "${ssh_dir}/authorized_keys"
        chown -R "${username}:${username}" "$ssh_dir"
        chmod 700 "$ssh_dir"
        chmod 600 "${ssh_dir}/authorized_keys"
        ok "$username: clé SSH ajoutée"
    fi
}

# ── Main ──────────────────────────────────────────────────────────────────────
[[ -f "$CSV_FILE" ]] || { echo "Fichier CSV introuvable: $CSV_FILE" >&2; exit 1; }

echo "$(date) ═══ CRÉATION UTILISATEURS ($CSV_FILE) ═══" >> "$LOG_FILE"
created=0; failed=0

while IFS=',' read -r username fullname groups pubkey || [[ -n "$username" ]]; do
    [[ "$username" =~ ^#|^$ ]] && continue
    username="${username// /}"   # trim espaces
    if create_user "$username" "$fullname" "$groups" "$pubkey"; then
        (( created++ ))
    else
        (( failed++ ))
    fi
done < "$CSV_FILE"

echo ""
ok "Résumé: $created créé(s), $failed erreur(s)"
warn "Mots de passe temporaires dans /var/log/user-passwords.log (root uniquement)"
