#!/usr/bin/env bash
# Backup diário do Postgres + avatares. Exemplo de cron (3h da manhã):
#   0 3 * * * cd /opt/pe-frio && ./deploy/backup.sh >> /var/log/pefrio-backup.log 2>&1
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="${BACKUP_DIR:-./backups}"; KEEP="${BACKUP_KEEP_DAYS:-14}"
mkdir -p "$DEST"; STAMP=$(date +%Y%m%d-%H%M%S)
docker compose exec -T db pg_dump -U pefrio -Fc pefrio > "$DEST/db-$STAMP.dump"
docker run --rm -v pe-frio_uploads:/u:ro -v "$(cd "$DEST" && pwd)":/b alpine tar czf "/b/uploads-$STAMP.tgz" -C /u . 2>/dev/null || echo "aviso: backup de uploads pulou (nome do volume difere?)"
find "$DEST" -type f -mtime +"$KEEP" -delete
echo "backup ok: $DEST/db-$STAMP.dump"
# Restaurar:  docker compose exec -T db pg_restore -U pefrio -d pefrio --clean --if-exists < backups/db-XXXX.dump
