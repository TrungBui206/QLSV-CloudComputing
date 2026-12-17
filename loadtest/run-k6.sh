#!/usr/bin/env bash
# Chạy kiểm thử tải QLSV bằng k6 trong Docker (không cần cài k6).
# Chạy từ MÁY KHÁC, không chạy trên chính server đang kiểm thử.
#
#   bash loadtest/run-k6.sh http://<IP-hoac-ten-mien>            # thử nhanh 1 VU, rồi 10, 50, 100 VU
#   bash loadtest/run-k6.sh http://<IP-hoac-ten-mien> 10 50     # chỉ chạy các mức đã chọn
#
# Kết quả: loadtest/results/summary-<N>vu-<thời điểm>.txt và .json (thư mục results/ không commit).
# Biến tùy chọn: K6_USER, K6_PASS, DURATION (mặc định 3m), PAUSE (nghỉ giữa các mức, mặc định 60 giây).
set -euo pipefail

cd "$(dirname "$0")"

if [ "$#" -lt 1 ]; then
  echo "Cach dung: bash loadtest/run-k6.sh http://<IP-hoac-ten-mien> [cac muc VU, mac dinh: 10 50 100]" >&2
  exit 1
fi

BASE_URL="$1"; shift
LEVELS=("$@")
if [ "${#LEVELS[@]}" -eq 0 ]; then LEVELS=(10 50 100); fi
DURATION="${DURATION:-3m}"
PAUSE="${PAUSE:-60}"

mkdir -p results
# Git Bash trên Windows tự đổi đường dẫn /scripts thành C:/..., tắt việc này
export MSYS_NO_PATHCONV=1

k6() {
  docker run --rm -i --user "$(id -u):$(id -g)" \
    -v "$(pwd):/scripts" -w /scripts \
    -e BASE_URL="$BASE_URL" -e K6_USER="${K6_USER:-}" -e K6_PASS="${K6_PASS:-}" \
    -e VUS="$1" -e DURATION="$2" \
    grafana/k6:latest run --quiet /scripts/k6-students.js
}

echo ">> Thu nhanh 1 VU trong 20 giay (kiem tra dang nhap va API)"
k6 1 20s

for n in "${LEVELS[@]}"; do
  echo ">> $(date -u +%H:%M:%S) UTC: bat dau muc $n VU trong $DURATION"
  k6 "$n" "$DURATION" || echo "!! Muc $n VU vuot nguong (p95 >= 1s hoac loi >= 1%). Van ghi ket qua."
  echo ">> $(date -u +%H:%M:%S) UTC: xong muc $n VU. Nghi ${PAUSE}s cho server ha tai."
  sleep "$PAUSE"
done

echo ">> Xong. Ket qua trong loadtest/results/. Ghi lai gio UTC o tren de doi chieu CPU tren CloudWatch."
