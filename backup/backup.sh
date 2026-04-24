#!/bin/bash
# backup.sh — Sauvegarde incrémentale rsync avec politique de rétention
# Usage: ./backup.sh [--full] [--dry-run]

set -euo pipefail

# ── Configuration ────────────────────────────────────────────────────────────
BACKUP_SOURCE="${BACKUP_SOURCE:-/home}"
BACKUP_DEST="${BACKUP_DEST:-/backup}"
RETENTION_DAYS="${RETENTION_DAYS:-30}"
LOG_FILE="${BACKUP_DEST}/backup.log"
TIMESTAMP=$(date '+%Y-%m-%d_%H-%M-%S')
BACKUP_DIR="${BACKUP_DEST}/${TIMESTAMP}"
LATEST_LINK="${BACKUP_DEST}/latest"
# ─────────────────────────────────────────────────────────────────────────────

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RESET='\033[0m'
DRY_RUN=false
FULL_BACKUP=false

log()  { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }
info() { echo -e "${GREEN}[INFO]${RESET} $*"; log "INFO: $*"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $*"; log "WARN: $*"; }
err()  { echo -e "${RED}[ERR] ${RESET} $*" >&2; log "ERROR: $*"; }

parse_args() {
    for arg in "$@"; do
        case $arg in
            --dry-run)   DRY_RUN=true ;;
            --full)      FULL_BACKUP=true ;;
            --help|-h)   usage; exit 0 ;;
        esac
    done
}

usage() {
    echo "Usage: $0 [--full] [--dry-run]"
    echo "  --full     Sauvegarde complète (ignore le lien 'latest')"
    echo "  --dry-run  Simule sans copier"
    echo ""
    echo "Variables d'environnement:"
    echo "  BACKUP_SOURCE   Répertoire source  (défaut: /home)"
    echo "  BACKUP_DEST     Répertoire destination (défaut: /backup)"
    echo "  RETENTION_DAYS  Rétention en jours (défaut: 30)"
}

check_dependencies() {
    for cmd in rsync find; do
        command -v "$cmd" &>/dev/null || { err "Commande manquante: $cmd"; exit 1; }
    done
}

check_space() {
    local source_size dest_free
    source_size=$(du -sb "$BACKUP_SOURCE" 2>/dev/null | awk '{print $1}')
    dest_free=$(df -B1 "$BACKUP_DEST" | awk 'NR==2{print $4}')
    if (( source_size > dest_free )); then
        err "Espace insuffisant: source=$( numfmt --to=iec "$source_size") disponible=$(numfmt --to=iec "$dest_free")"
        exit 1
    fi
    info "Espace: source=$(numfmt --to=iec "$source_size"), disponible=$(numfmt --to=iec "$dest_free") — OK"
}

do_backup() {
    mkdir -p "$BACKUP_DIR"

    local rsync_opts=(-avh --delete --stats)
    $DRY_RUN     && rsync_opts+=(--dry-run)
    $FULL_BACKUP || [[ ! -L "$LATEST_LINK" ]] || rsync_opts+=(--link-dest="$LATEST_LINK")

    info "Démarrage sauvegarde: $BACKUP_SOURCE → $BACKUP_DIR"
    rsync "${rsync_opts[@]}" "$BACKUP_SOURCE/" "$BACKUP_DIR/" 2>&1 | tee -a "$LOG_FILE"

    if ! $DRY_RUN; then
        ln -snf "$BACKUP_DIR" "$LATEST_LINK"
        info "Lien 'latest' mis à jour → $BACKUP_DIR"
    fi
}

cleanup_old_backups() {
    info "Suppression des sauvegardes de plus de ${RETENTION_DAYS} jours..."
    local count=0
    while IFS= read -r old_backup; do
        if ! $DRY_RUN; then
            rm -rf "$old_backup"
        fi
        warn "Supprimé: $old_backup"
        (( count++ ))
    done < <(find "$BACKUP_DEST" -maxdepth 1 -type d -mtime +${RETENTION_DAYS} \
             ! -name "$(basename "$BACKUP_DIR")" 2>/dev/null)
    info "$count ancienne(s) sauvegarde(s) supprimée(s)"
}

generate_checksum() {
    if ! $DRY_RUN; then
        find "$BACKUP_DIR" -type f -exec sha256sum {} \; > "${BACKUP_DIR}.sha256"
        info "Checksum généré: ${BACKUP_DIR}.sha256"
    fi
}

# ── Main ─────────────────────────────────────────────────────────────────────
parse_args "$@"
check_dependencies

mkdir -p "$BACKUP_DEST"
log "═══ DÉBUT SAUVEGARDE ${TIMESTAMP} ═══"
$DRY_RUN && warn "MODE DRY-RUN — aucune modification ne sera effectuée"

check_space
do_backup
cleanup_old_backups
generate_checksum

log "═══ FIN SAUVEGARDE — $BACKUP_DIR ═══"
info "Sauvegarde terminée avec succès."
