#!/usr/bin/env bash
# Sao lưu MySQL + MinIO rồi chép bản sao lưu lên Amazon S3 (ra ngoài máy ảo).
#
#   bash scripts/backup-s3.sh              # MySQL + MinIO
#   bash scripts/backup-s3.sh --no-minio   # chỉ MySQL
#
# Cần BACKUP_S3_BUCKET trong .env và IAM role của EC2 có quyền s3:PutObject, s3:GetObject,
# s3:ListBucket trên bucket đó (docs/backup-s3.md). Bản trên máy chỉ giữ KEEP_LOCAL_DAYS ngày
# (mặc định 7); bản trên S3 do lifecycle rule của bucket quản lý.
# Chạy định kỳ bằng cron: xem docs/backup-s3.md.
set -Eeuo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=scripts/s3-common.sh
. scripts/s3-common.sh
load_s3_config

WITH_MINIO=1
if [ "${1:-}" = "--no-minio" ]; then
    WITH_MINIO=0
fi
KEEP_LOCAL_DAYS="${KEEP_LOCAL_DAYS:-7}"
DATE_DIR="$(date +%Y/%m)"

echo ">> 1. Sao luu MySQL"
bash scripts/backup.sh
FILES=("$(ls -t backups/qlsv_*.sql | head -n 1)")

if [ "$WITH_MINIO" = "1" ]; then
    echo ">> 2. Sao luu MinIO"
    bash scripts/backup-minio.sh
    FILES+=("$(ls -t backups/minio_*.tar.gz | head -n 1)")
fi

echo ">> 3. Chep len ${S3_BASE}/${DATE_DIR}/"
for f in "${FILES[@]}"; do
    name="$(basename "$f")"
    aws_cli s3 cp "/backups/${name}" "${S3_BASE}/${DATE_DIR}/${name}" --only-show-errors
    # Kiểm tra lại: file trên S3 phải có đúng kích thước như file trên máy
    remote_size="$(aws_cli s3api head-object --bucket "$BACKUP_S3_BUCKET" \
        --key "${BACKUP_S3_PREFIX}/${DATE_DIR}/${name}" --query ContentLength --output text)"
    local_size="$(wc -c < "$f" | tr -d ' ')"
    if [ "$remote_size" != "$local_size" ]; then
        echo "Kich thuoc tren S3 ($remote_size) khac tren may ($local_size): $name" >&2
        exit 1
    fi
    echo "   Da len S3: ${S3_BASE}/${DATE_DIR}/${name} (${local_size} byte)"
done

echo ">> 4. Xoa ban sao luu tren may cu hon ${KEEP_LOCAL_DAYS} ngay"
find backups -maxdepth 1 -type f \( -name 'qlsv_*.sql' -o -name 'minio_*.tar.gz' \) \
    -mtime "+${KEEP_LOCAL_DAYS}" -print -delete

echo ">> Xong sao luu len S3."
