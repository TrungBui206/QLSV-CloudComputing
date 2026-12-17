#!/usr/bin/env bash
# Hàm dùng chung cho backup-s3.sh và restore-s3.sh. Không chạy trực tiếp file này.
#
# Cấu hình đọc từ .env (chỉ các khóa dưới đây, không nạp cả file):
#   BACKUP_S3_BUCKET   tên bucket S3 riêng, không công khai (bắt buộc)
#   BACKUP_S3_PREFIX   thư mục trong bucket (mặc định: qlsv)
#   AWS_REGION         region của bucket (mặc định: ap-southeast-2, Sydney)
#   S3_ENDPOINT_URL    chỉ dùng khi thử với S3 giả lập (MinIO); để trống trên AWS
#
# Quyền: trên EC2 dùng IAM role gắn vào máy (không cần access key). AWS CLI chạy trong
# container amazon/aws-cli với --network host để đọc được thông tin role của EC2.

env_value() {
    # In giá trị của một khóa trong .env (bỏ dấu nháy bao quanh nếu có)
    local key="$1"
    [ -f .env ] || return 0
    { grep -E "^${key}=" .env || true; } | tail -n 1 | cut -d= -f2- \
        | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}

load_s3_config() {
    BACKUP_S3_BUCKET="${BACKUP_S3_BUCKET:-$(env_value BACKUP_S3_BUCKET)}"
    BACKUP_S3_PREFIX="${BACKUP_S3_PREFIX:-$(env_value BACKUP_S3_PREFIX)}"
    BACKUP_S3_PREFIX="${BACKUP_S3_PREFIX:-qlsv}"
    AWS_REGION="${AWS_REGION:-$(env_value AWS_REGION)}"
    AWS_REGION="${AWS_REGION:-ap-southeast-2}"
    S3_ENDPOINT_URL="${S3_ENDPOINT_URL:-$(env_value S3_ENDPOINT_URL)}"
    export AWS_REGION
    if [ -z "$BACKUP_S3_BUCKET" ]; then
        echo "Chua cau hinh BACKUP_S3_BUCKET trong .env (vi du: BACKUP_S3_BUCKET=qlsv-backup-<ten-nhom>)." >&2
        exit 1
    fi
    S3_BASE="s3://${BACKUP_S3_BUCKET}/${BACKUP_S3_PREFIX}"
}

aws_cli() {
    local endpoint=()
    if [ -n "${S3_ENDPOINT_URL:-}" ]; then
        endpoint=(--endpoint-url "$S3_ENDPOINT_URL")
    fi
    docker run --rm --network host \
        --user "$(id -u):$(id -g)" -e HOME=/tmp \
        -v "$(pwd)/backups:/backups" \
        -e AWS_REGION -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_SESSION_TOKEN \
        amazon/aws-cli:latest "${endpoint[@]}" "$@"
}
