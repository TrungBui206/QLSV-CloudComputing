#!/usr/bin/env bash
# Cập nhật mã nguồn và (re)deploy ứng dụng trên server bằng docker compose.
# Dùng:  bash scripts/deploy.sh [nhánh]      (mặc định: cloud)
# Script KHÔNG xóa volume, nên dữ liệu trong database được giữ nguyên.
set -euo pipefail

cd "$(dirname "$0")/.."

BRANCH="${1:-cloud}"

if [ ! -f .env ]; then
  echo "Chua co .env. Chay truoc: bash scripts/gen-env.sh" >&2
  exit 1
fi

echo ">> Lay ma nguon moi nhat cua nhanh $BRANCH"
git fetch origin
git checkout "$BRANCH"
git pull --ff-only origin "$BRANCH"

# Phiên bản gắn vào image (xem GET /info): tag gần nhất + mã commit, vd v1.0-final-0-gabc1234
APP_VERSION="$(git describe --tags --long --always 2>/dev/null || git rev-parse --short HEAD)"
export APP_VERSION
echo ">> Build image ($APP_VERSION) va khoi dong container"
docker compose up -d --build

PORT="$(grep -E '^PUBLIC_PORT=' .env | cut -d= -f2 || true)"
PORT="${PORT:-8082}"
DOMAIN="$(grep -E '^DOMAIN=' .env | cut -d= -f2 || true)"

# Khi bật HTTPS (docker-compose.https.yml), app không publish cổng nữa: kiểm tra qua Caddy
if grep -Eq '^COMPOSE_FILE=.*docker-compose\.https\.yml' .env && [ -n "$DOMAIN" ]; then
  HEALTH=(curl -fsS --resolve "${DOMAIN}:443:127.0.0.1" "https://${DOMAIN}/health")
else
  HEALTH=(curl -fsS "http://127.0.0.1:${PORT}/health")
fi

echo ">> Doi app san sang: ${HEALTH[*]: -1} (toi da 3 phut)"
for _ in $(seq 1 36); do
  if "${HEALTH[@]}" >/dev/null 2>&1; then
    echo ">> /health: $("${HEALTH[@]}")"
    docker compose ps
    echo ">> Deploy xong. Kiem tra tu may ngoai: http://<IP-cong-khai>/health"
    exit 0
  fi
  sleep 5
done

echo "App chua san sang sau 3 phut. 50 dong log cuoi cua app:" >&2
docker compose logs --tail 50 app >&2
exit 1
