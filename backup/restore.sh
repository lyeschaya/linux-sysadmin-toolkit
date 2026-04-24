#!/bin/bash
# restore.sh — Restauration interactive depuis une sauvegarde rsync

set -euo pipefail

BACKUP_DEST="${BACKUP_DEST:-/backup}"
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; RESET='\033[0m'

info() { echo -e "${GREEN}[INFO]${RESET} $*"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
err()  { echo -e "${RED}[ERR] ${RESET} $*" >&2; exit 1; }

list_backups() {
    echo -e "${CYAN}Sauvegardes disponibles :${RESET}"
    local i=1
    mapfile -t backups < <(find "$BACKUP_DEST" -maxdepth 1 -mindepth 1 -type d \
        ! -name "lost+found" | sort -r)
    if [[ ${#backups[@]} -eq 0 ]]; then
        err "Aucune sauvegarde trouvée dans $BACKUP_DEST"
    fi
    for b in "${backups[@]}"; do
        local size; size=$(du -sh "$b" 2>/dev/null | awk '{print $1}')
        printf "  [%2d]  %-35s  (%s)\n" "$i" "$(basename "$b")" "$size"
        (( i++ ))
    done
    echo ""
    echo -n "Choisir le numéro de sauvegarde [1-${#backups[@]}]: "
    read -r choice
    if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > ${#backups[@]} )); then
        err "Choix invalide: $choice"
    fi
    SELECTED_BACKUP="${backups[$((choice-1))]}"
}

verify_checksum() {
    local checksum_file="${SELECTED_BACKUP}.sha256"
    if [[ -f "$checksum_file" ]]; then
        info "Vérification des checksums..."
        if sha256sum --check "$checksum_file" --quiet 2>/dev/null; then
            info "Checksums OK"
        else
            warn "Certains checksums ne correspondent pas — sauvegarde potentiellement corrompue"
            echo -n "Continuer quand même ? [o/N] "; read -r ans
            [[ "$ans" =~ ^[oO]$ ]] || exit 1
        fi
    else
        warn "Pas de fichier checksum trouvé — vérification ignorée"
    fi
}

do_restore() {
    local dest="$1"
    warn "RESTAURATION: $SELECTED_BACKUP → $dest"
    echo -n "Confirmer la restauration ? [o/N] "; read -r confirm
    [[ "$confirm" =~ ^[oO]$ ]] || { info "Restauration annulée."; exit 0; }

    mkdir -p "$dest"
    rsync -avh --delete "$SELECTED_BACKUP/" "$dest/"
    info "Restauration terminée → $dest"
}

# ── Main ─────────────────────────────────────────────────────────────────────
[[ -d "$BACKUP_DEST" ]] || err "Répertoire de sauvegardes introuvable: $BACKUP_DEST"

list_backups
info "Sauvegarde sélectionnée: $SELECTED_BACKUP"
verify_checksum

RESTORE_DEST="${1:-/tmp/restore_$(date +%s)}"
do_restore "$RESTORE_DEST"
