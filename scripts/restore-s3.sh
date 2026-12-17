#!/usr/bin/env bash
# Tải bản sao lưu từ Amazon S3 về rồi khôi phục.
#
#   bash scripts/restore-s3.sh --list                                  # liệt kê các bản trên S3
#   bash scripts/restore-s3.sh 2026/12/qlsv_20261217_020000.sql        # MySQL vào DB thử qlsv_restore_test
#   bash scripts/restore-s3.sh --main 2026/12/qlsv_20261217_020000.sql # MySQL vào DB CHÍNH (hỏi YES)
#   bash scripts/restore-s3.sh 2026/12/minio_20261217_020000.tar.gz    # MinIO (ghi đè, hỏi YES)
#
# Đường dẫn tính từ thư mục BACKUP_S3_PREFIX trong bucket, đúng như --list in ra.
set -Eeuo pipefail

cd "$(dirname "$0")/.."
# shellcheck source=scripts/s3-common.sh
. scripts/s3-common.sh
load_s3_config
mkdir -p backups

if [ "${1:-}" = "--list" ]; then
    aws_cli s3 ls "${S3_BASE}/" --recursive --human-readable \
        | sed "s#${BACKUP_S3_PREFIX}/##"
    exit 0
fi

MAIN=()
if [ "${1:-}" = "--main" ]; then
    MAIN=(--main)
    shift
fi
if [ "$#" -ne 1 ]; then
    echo "Cach dung: bash scripts/restore-s3.sh [--list | [--main] <duong-dan-tren-S3>]" >&2
    exit 1
fi

KEY="${1#/}"
NAME="$(basename "$KEY")"
case "$NAME" in
    qlsv_*.sql|minio_*.tar.gz) ;;
    *) echo "Ten file khong hop le: $NAME (chi nhan qlsv_*.sql hoac minio_*.tar.gz)" >&2; exit 1 ;;
esac

echo ">> Tai ${S3_BASE}/${KEY} ve backups/${NAME}"
aws_cli s3 cp "${S3_BASE}/${KEY}" "/backups/${NAME}" --only-show-errors

case "$NAME" in
    *.sql)    bash scripts/restore.sh "${MAIN[@]}" "backups/${NAME}" ;;
    *.tar.gz) bash scripts/restore-minio.sh "backups/${NAME}" ;;
esac
