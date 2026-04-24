# Linux SysAdmin Toolkit

> Collection de scripts Bash avancés pour l'administration, la sécurité et l'automatisation de systèmes Linux.

---

## Contenu

```
linux-sysadmin-toolkit/
│
├── monitoring/
│   ├── system-health.sh       Dashboard terminal (CPU, RAM, Disk, Load, Réseau)
│   ├── disk-alert.sh          Alerte quand l'espace disque dépasse un seuil
│   └── process-monitor.sh     Détecte les processus morts et les redémarre
│
├── backup/
│   ├── backup.sh              Sauvegarde incrémentale rsync + rétention automatique
│   └── restore.sh             Restauration interactive avec vérification de checksum
│
├── security/
│   ├── harden.sh              Durcissement SSH + UFW + kernel sysctl + fail2ban
│   └── audit.sh               Audit de sécurité avec score (PASS/FAIL/WARN)
│
├── users/
│   ├── create-users.sh        Création en masse depuis CSV (groupes + clé SSH)
│   └── users.csv.example      Exemple de fichier d'entrée
│
├── logs/
│   └── log-analyzer.sh        Analyse syslog/auth.log — top IPs, erreurs, OOM
│
├── services/
│   ├── watchdog.sh            Surveille des services et les redémarre si down
│   └── systemd/watchdog.service  Unité systemd pour lancer le watchdog en daemon
│
├── network/
│   └── connectivity-test.sh   Diagnostic réseau : DNS, HTTP, ports ouverts, stats
│
├── maintenance/
│   ├── health-report.sh       Rapport complet texte ou HTML
│   └── cleanup.sh             Nettoyage logs/tmp/cache apt/Docker/journald
│
└── cron/
    └── crontab.example        Planification clé en main de tous les scripts
```

---

## Installation

```bash
git clone https://github.com/lyeschaya/linux-sysadmin-toolkit.git
cd linux-sysadmin-toolkit
chmod +x **/*.sh
sudo cp -r . /opt/linux-sysadmin-toolkit
```

---

## Utilisation

### Monitoring — Dashboard temps réel

```bash
# Affichage unique
sudo ./monitoring/system-health.sh

# Rafraîchissement toutes les 5 secondes
sudo ./monitoring/system-health.sh --watch 5
```

### Monitoring — Alerte disque

```bash
# Seuil par défaut 90%
sudo ./monitoring/disk-alert.sh

# Seuil personnalisé + alerte email
DISK_THRESHOLD=80 ALERT_EMAIL=admin@example.com sudo ./monitoring/disk-alert.sh
```

### Backup

```bash
# Sauvegarde incrémentale
BACKUP_SOURCE=/home BACKUP_DEST=/backup sudo ./backup/backup.sh

# Sauvegarde complète (ignore le lien 'latest')
sudo ./backup/backup.sh --full

# Simuler sans modifier (dry-run)
sudo ./backup/backup.sh --dry-run

# Restauration interactive
BACKUP_DEST=/backup sudo ./backup/restore.sh /tmp/restore
```

### Sécurité

```bash
# Durcissement complet du système (root requis)
sudo ./security/harden.sh

# Audit avec score
sudo ./security/audit.sh
```

Exemple de sortie de l'audit :
```
━━━ SSH ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  [PASS] Root login désactivé
  [PASS] Auth par mot de passe OFF
  [FAIL] MaxAuthTries ≤ 3

━━━ RÉSUMÉ ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  Score : 18/22 (81%)
  Niveau : BON
```

### Gestion des utilisateurs

```bash
# Créer les utilisateurs du fichier CSV
sudo ./users/create-users.sh users.csv
```

Format `users.csv` :
```
username,fullname,groups,ssh_pubkey
jdupont,Jean Dupont,sudo:docker,ssh-ed25519 AAAA...
mmartin,Marie Martin,docker,
```

### Watchdog de services

```bash
# One-shot
sudo ./services/watchdog.sh nginx mysql redis

# En daemon (via systemd)
sudo cp services/systemd/watchdog.service /etc/systemd/system/
sudo systemctl enable --now watchdog
```

### Rapport de santé

```bash
# Format texte
sudo ./maintenance/health-report.sh

# Format HTML
sudo ./maintenance/health-report.sh --html
# → ouvrir /var/log/reports/health-*.html dans un navigateur
```

### Nettoyage

```bash
# Simuler
sudo ./maintenance/cleanup.sh --dry-run

# Exécuter (logs >30j, tmp >7j, cache apt, Docker, journald)
sudo ./maintenance/cleanup.sh
```

### Diagnostic réseau

```bash
./network/connectivity-test.sh
```

---

## Planification (cron)

```bash
# Installer la planification complète
sudo crontab cron/crontab.example
```

---

## Variables d'environnement

| Variable | Défaut | Script |
|---|---|---|
| `BACKUP_SOURCE` | `/home` | backup.sh |
| `BACKUP_DEST` | `/backup` | backup.sh, restore.sh |
| `RETENTION_DAYS` | `30` | backup.sh |
| `DISK_THRESHOLD` | `90` | disk-alert.sh |
| `ALERT_EMAIL` | _(vide)_ | disk-alert.sh, watchdog.sh |
| `SERVICES` | `nginx mysql redis` | watchdog.sh |
| `WATCHDOG_INTERVAL` | `30` | watchdog.sh |
| `LOG_RETENTION_DAYS` | `30` | cleanup.sh |

---

## Compatibilité

- Ubuntu 20.04 / 22.04 / 24.04
- Debian 11 / 12
- Bash 5.x

---

**Auteur** : Chaya Lyes  
**Contexte** : Administration système Linux — automatisation DevOps
