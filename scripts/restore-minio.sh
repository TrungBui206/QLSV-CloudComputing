#!/usr/bin/env bash
# Khôi phục dữ liệu MinIO từ file do scripts/backup-minio.sh tạo ra.
# Dùng:  bash scripts/restore-minio.sh backups/minio_<ngày>_<giờ>.tar.gz
#
# GHI ĐÈ toàn bộ dữ liệu MinIO hiện tại (hỏi xác nhận YES). Tạm dừng minio trong lúc giải nén.
set -Eeuo pipefail

cd "$(dirname "$0")/.."

if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
    echo "Cach dung: bash scripts/restore-minio.sh backups/minio_<ngay>_<gio>.tar.gz" >&2
    exit 1
fi
BACKUP_FILE="$1"

# Không cho file nén chứa đường dẫn tuyệt đối hoặc ../ (tránh ghi ra ngoài thư mục dữ liệu)
if tar -tzf "$BACKUP_FILE" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
    echo "File nen co duong dan khong an toan. Huy restore." >&2
    exit 1
fi

CONTAINER_ID=$(docker compose ps -aq minio)
if [ -z "$CONTAINER_ID" ]; then
    echo "Khong tim thay container minio (chay docker compose up -d truoc)." >&2
    exit 1
fi

if [ "${CONFIRM:-}" != "YES" ]; then
    echo "CANH BAO: toan bo du lieu MinIO hien tai se bi GHI DE bang $BACKUP_FILE."
    read -r -p "Go YES de tiep tuc: " answer
    if [ "$answer" != "YES" ]; then
        echo "Da huy."
        exit 1
    fi
fi

MINIO_STOPPED=0
cleanup() {
    if [ "$MINIO_STOPPED" = "1" ]; then
        docker compose start minio >/dev/null || true
    fi
}
trap cleanup EXIT

echo "Tam dung minio..."
docker compose stop minio >/dev/null 2>&1
MINIO_STOPPED=1

docker run --rm -i --volumes-from "$CONTAINER_ID" alpine:3 \
    sh -c 'find /data -mindepth 1 -delete && tar -C /data -xzf -' < "$BACKUP_FILE"

echo "Bat lai minio..."
docker compose start minio >/dev/null 2>&1
MINIO_STOPPED=0
echo "Restore MinIO thanh cong tu $BACKUP_FILE."
