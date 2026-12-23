#!/usr/bin/env bash
# Chạy lại kiểm thử T1–T7 từ máy bên ngoài (vd AWS CloudShell) vào URL công khai.
# Dùng: bash scripts/test-t1-t7.sh http://<IP-hoac-ten-mien> [instance-id]
#   instance-id (tùy chọn): để T4 khởi động lại container app qua SSM và T7 tìm log trên CloudWatch.
# Cần: curl, jq; T4/T7 cần AWS CLI có quyền SSM và CloudWatch Logs.
set -uo pipefail
B="${1:?Cach dung: bash scripts/test-t1-t7.sh http://<IP> [instance-id]}"; B="${B%/}"
IID="${2:-}"
OUT="t1-t7-$(date -u +%Y%m%d-%H%M%S).txt"
log() { echo "$*" | tee -a "$OUT"; }
c() { curl -s -m 20 -o /tmp/qlsv_body -w '%{http_code}' "$@"; }
body() { head -c "${1:-160}" /tmp/qlsv_body | tr '\n' ' '; }
J=(-H 'Content-Type: application/json')

log "== QLSV T1-T7: $B, $(date -u '+%Y-%m-%d %H:%M:%S') UTC"

log "T1 GET /login.html -> $(c "$B/login.html") $(grep -o '<title>[^<]*' /tmp/qlsv_body | sed 's/<title>//')"

log "T5 GET /health -> $(c "$B/health") $(body)"
log "   GET /info   -> $(c "$B/info") $(body)"

U="sv$(date -u +%H%M%S)"; P='MatKhau@2026'
log "T2 POST /api/auth/register ($U) -> $(c "${J[@]}" -d "{\"username\":\"$U\",\"email\":\"$U@example.com\",\"password\":\"$P\"}" "$B/api/auth/register") $(body 120)"
log "   POST /api/auth/login ($U) -> $(c "${J[@]}" -d "{\"username\":\"$U\",\"password\":\"$P\"}" "$B/api/auth/login")"
TU=$(jq -r '.data.accessToken // .accessToken // empty' /tmp/qlsv_body)
log "   GET /api/auth/me -> $(c -H "Authorization: Bearer $TU" "$B/api/auth/me") $(body 160)"
log "   GET /api/students (STUDENT mới) -> $(c -H "Authorization: Bearer $TU" "$B/api/students") $(body 80)"

c "${J[@]}" -d '{"username":"admin","password":"Admin@Demo2026"}' "$B/api/auth/login" >/dev/null
TA=$(jq -r '.data.accessToken // .accessToken // empty' /tmp/qlsv_body)
A=(-H "Authorization: Bearer $TA" "${J[@]}")
log "   admin login -> $([ -n "$TA" ] && echo 200 || echo FAIL)"

log "T3 POST /api/students -> $(c "${A[@]}" -d "{\"name\":\"Kiem Thu T3\",\"email\":\"t3.$U@example.com\",\"dob\":\"2004-05-06\",\"departmentId\":1}" "$B/api/students")"
S3=$(jq -r '.data.id // .id // empty' /tmp/qlsv_body); log "   id=$S3"
log "   PUT /api/students/$S3 -> $(c -X PUT "${A[@]}" -d "{\"name\":\"Kiem Thu T3 Da Sua\",\"email\":\"t3.$U@example.com\",\"dob\":\"2004-05-06\",\"departmentId\":1}" "$B/api/students/$S3") $(jq -r '.data.name // .name' /tmp/qlsv_body)"
log "   DELETE /api/students/$S3 -> $(c -X DELETE "${A[@]}" "$B/api/students/$S3")"
log "   GET /api/students/$S3 sau khi xoa -> $(c "${A[@]}" "$B/api/students/$S3")"

log "T4 POST sinh vien giu lai -> $(c "${A[@]}" -d "{\"name\":\"Kiem Thu T4\",\"email\":\"t4.$U@example.com\",\"dob\":\"2004-07-08\",\"departmentId\":1}" "$B/api/students")"
S4=$(jq -r '.data.id // .id // empty' /tmp/qlsv_body); log "   id=$S4"
if [ -n "$IID" ]; then
  CMD=$(aws ssm send-command --instance-ids "$IID" --document-name AWS-RunShellScript \
    --parameters 'commands=["cd /home/ubuntu/qlsv && docker compose restart app"]' --query Command.CommandId --output text)
  aws ssm wait command-executed --command-id "$CMD" --instance-id "$IID" 2>/dev/null
  log "   docker compose restart app (SSM) -> $(aws ssm get-command-invocation --command-id "$CMD" --instance-id "$IID" --query Status --output text)"
  for _ in $(seq 1 30); do [ "$(c "$B/health")" = 200 ] && break; sleep 3; done
  log "   /health sau restart -> $(c "$B/health") $(body)"
  c "${J[@]}" -d '{"username":"admin","password":"Admin@Demo2026"}' "$B/api/auth/login" >/dev/null
  TA=$(jq -r '.data.accessToken // .accessToken // empty' /tmp/qlsv_body); A=(-H "Authorization: Bearer $TA" "${J[@]}")
  log "   GET /api/students/$S4 sau restart -> $(c "${A[@]}" "$B/api/students/$S4") $(jq -r '.data.name // .name' /tmp/qlsv_body)"
fi
log "   DELETE /api/students/$S4 (don dep) -> $(c -X DELETE "${A[@]}" "$B/api/students/$S4")"

log "T6 email sai dinh dang -> $(c "${A[@]}" -d '{"name":"X","email":"khong-phai-email","departmentId":1}' "$B/api/students") $(body 100)"
log "   ngay sinh tuong lai -> $(c "${A[@]}" -d '{"name":"X","email":"x1@example.com","dob":"2999-01-01","departmentId":1}' "$B/api/students") $(body 100)"
log "   khoa khong ton tai -> $(c "${A[@]}" -d '{"name":"X","email":"x2@example.com","departmentId":999}' "$B/api/students") $(body 100)"
log "   JSON hong -> $(c "${A[@]}" -d '{"name":' "$B/api/students") $(body 100)"
log "   sai mat khau -> $(c "${J[@]}" -d '{"username":"admin","password":"sai-mat-khau"}' "$B/api/auth/login") $(body 100)"
log "   khong gui token -> $(c "$B/api/students") $(body 100)"
log "   sai phuong thuc -> $(c "${A[@]}" "$B/api/academic-years") $(body 100)"
log "   /health sau cac ca loi -> $(c "$B/health") $(body)"

MARK=999999
log "T7 GET /api/students/$MARK -> $(c "${A[@]}" "$B/api/students/$MARK")"
if [ -n "$IID" ]; then
  sleep 15
  START=$(( $(date +%s) - 300 ))000
  log "   CloudWatch /qlsv/app tim \"$MARK\":"
  aws logs filter-log-events --log-group-name /qlsv/app --start-time "$START" --filter-pattern "\"$MARK\"" \
    --query 'events[].message' --output text | tr '\t' '\n' | cut -c1-200 | tail -3 | tee -a "$OUT"
fi
log "== Xong. Ket qua: $OUT"
