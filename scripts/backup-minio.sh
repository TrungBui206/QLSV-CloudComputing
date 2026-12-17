#!/usr/bin/env bash
# Sao lưu toàn bộ dữ liệu MinIO (file tài liệu tải lên) ra backups/minio_<ngày>_<giờ>.tar.gz.
# Dùng:  bash scripts/backup-minio.sh
#
# Cách làm: tạm dừng container minio vài giây để dữ liệu nhất quán, nén thư mục /data của nó
# bằng một container alpine dùng chung volume, rồi bật lại minio. App vẫn chạy; chỉ chức năng
# Tài liệu tạm lỗi trong lúc minio dừng.
set -Eeuo pipefail

cd "$(dirname "$0")/.."
mkdir -p backups

CONTAINER_ID=$(docker compose ps -aq minio)
if [ -z "$CONTAINER_ID" ]; then
    echo "Khong tim thay container minio (chay docker compose up -d truoc)." >&2
    exit 1
fi

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_FILE="backups/minio_${TIMESTAMP}.tar.gz"
TEMP_FILE="${BACKUP_FILE}.tmp"

MINIO_STOPPED=0
cleanup() {
    rm -f "$TEMP_FILE"
    if [ "$MINIO_STOPPED" = "1" ]; then
        docker compose start minio >/dev/null || true
    fi
}
trap cleanup EXIT

echo "Tam dung minio de sao luu..."
docker compose stop minio >/dev/null 2>&1
MINIO_STOPPED=1

docker run --rm --volumes-from "$CONTAINER_ID" alpine:3 \
    tar -C /data -czf - . > "$TEMP_FILE"

docker compose start minio >/dev/null 2>&1
MINIO_STOPPED=0

if [ ! -s "$TEMP_FILE" ]; then
    echo "Backup MinIO that bai: file rong." >&2
    exit 1
fi
mv "$TEMP_FILE" "$BACKUP_FILE"
echo "Backup MinIO thanh cong: $BACKUP_FILE ($(wc -c < "$BACKUP_FILE") byte, $(tar -tzf "$BACKUP_FILE" | grep -vc '/$') file)"
