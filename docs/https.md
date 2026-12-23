# HTTPS và tên miền

Caddy làm reverse proxy trước container `app`: nhận cổng 80/443, tự xin và tự gia hạn chứng chỉ
**Let's Encrypt**, tự chuyển `http://` sang `https://`. Container `app` không còn publish cổng ra ngoài.

```
Người dùng --https:443--> caddy --http, mạng nội bộ compose--> app:8082 --> mysql, minio
           --http:80----> caddy (chuyển hướng 308 sang https)
```

| File | Nội dung |
|---|---|
| `docker-compose.https.yml` | Thêm service `caddy` (cổng 80, 443), bỏ cổng publish của `app`, volume giữ chứng chỉ |
| `deploy/Caddyfile` | Tên miền lấy từ `DOMAIN`, nén gzip, header HSTS, ẩn header `Server` |

## 1. Chuẩn bị (làm một lần)

1. **IP tĩnh:** EC2 → Elastic IPs → Allocate → Associate với `qlsv-server`. Không có bước này thì IP đổi mỗi lần bật máy và tên miền trỏ sai.
2. **Tên miền miễn phí:** đăng nhập [duckdns.org](https://www.duckdns.org), tạo subdomain (ví dụ `qlsv-nhom5`), điền Elastic IP vào ô *current ip*.
   Kết quả: `qlsv-nhom5.duckdns.org` trỏ về máy chủ. (Có tên miền riêng thì tạo bản ghi `A` trỏ về Elastic IP.)
3. **Security Group:** thêm Inbound rule `HTTPS`, TCP 443, nguồn `0.0.0.0/0`. Giữ cổng 80 (Let's Encrypt cần để xác minh và để chuyển hướng).

## 2. Bật HTTPS trên server

```bash
cd ~/qlsv
cat >> .env <<'ENV'
DOMAIN=qlsv-nhom5.duckdns.org
ACME_EMAIL=<email-nhan-thong-bao-chung-chi>
ENV
# Dòng COMPOSE_FILE cũ (có docker-compose.aws.yml) đổi thành:
sed -i 's#^COMPOSE_FILE=.*#COMPOSE_FILE=docker-compose.yml:docker-compose.aws.yml:docker-compose.https.yml#' .env
grep -q '^COMPOSE_FILE=' .env || echo 'COMPOSE_FILE=docker-compose.yml:docker-compose.aws.yml:docker-compose.https.yml' >> .env
bash scripts/deploy.sh          # tự kiểm tra https://<DOMAIN>/health khi đã bật HTTPS
docker compose logs caddy | grep -i certificate   # thấy "certificate obtained successfully"
```

## 3. Kiểm tra

| Kiểm tra | Mong đợi |
|---|---|
| `https://<DOMAIN>/health` trên trình duyệt | `{"status":"UP"}`, có biểu tượng ổ khóa (chụp ảnh cho báo cáo) |
| `curl -I http://<DOMAIN>/health` | `308` chuyển sang `https://` |
| `curl -I https://<DOMAIN>/login.html` | có `strict-transport-security` |
| `http://<Elastic-IP>:8082` | không vào được (app không còn mở cổng) |

Đã chạy thử cấu hình trên môi trường giả lập ngày 17/12/2026 với `DOMAIN=localhost` (Caddy dùng CA nội bộ thay cho Let's Encrypt):
`http://` trả `308` sang `https://`, `https://localhost/health` trả `UP` với HTTP/2 và header HSTS, cổng 8082 không còn mở.

## 4. Chi phí và dọn dẹp

- Elastic IP: 0,005 USD/giờ, tính cả khi máy tắt (khoảng 3,65 USD/tháng). Giải phóng (Release) ngay sau khi chấm.
- DuckDNS và Let's Encrypt miễn phí.
- Quay lại HTTP: bỏ `docker-compose.https.yml` khỏi `COMPOSE_FILE` rồi `docker compose up -d --remove-orphans`.
