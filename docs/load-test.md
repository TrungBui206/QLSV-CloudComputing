# Kiểm thử tải

Mục tiêu: biết máy chủ `qlsv-server` (EC2 `c7i-flex.large`, 2 vCPU, 4 GB, app + MySQL + MinIO cùng máy)
chịu được bao nhiêu người dùng đồng thời và nghẽn ở đâu.

## 1. Công cụ và kịch bản

- **k6** (Grafana), chạy bằng Docker trên **máy cá nhân**, không chạy trên chính server (tránh tranh CPU với app).
- Script: [`loadtest/k6-students.js`](../loadtest/k6-students.js). Mỗi người dùng ảo (VU):
  1. Đăng nhập một lần `POST /api/auth/login` (tài khoản demo `lecturer`), giữ token như người dùng thật.
  2. Lặp lại: `GET /api/students` → nghỉ 1 giây → `GET /api/students/search?page=..&size=10` → nghỉ 1–2 giây.
- Ba mức tải chạy riêng: **10, 50, 100 VU**, mỗi mức **3 phút**, nghỉ 60 giây giữa các mức
  (CloudWatch basic monitoring lấy CPU 5 phút một lần, nên mỗi mức cần đủ dài).
- Ngưỡng nhóm tự đặt: 95% request dưới 1 giây (`p95 < 1000 ms`), tỷ lệ lỗi dưới 1%.

## 2. Cách chạy

```bash
# Máy cá nhân có Docker Desktop, ở thư mục repo:
bash loadtest/run-k6.sh http://<IP-hoac-ten-mien>        # Git Bash / macOS / Linux
loadtest\run-k6.cmd http://<IP-hoac-ten-mien>            # Windows cmd
```

Tổng thời gian khoảng 13 phút. Kết quả lưu ở `loadtest/results/summary-<N>vu-<thời điểm>.txt` và `.json`
(không commit). Script in giờ UTC bắt đầu/kết thúc mỗi mức để đối chiếu CPU.

**Lấy CPU:** EC2 → `qlsv-server` → tab Monitoring → CPU utilization, chọn khoảng thời gian chạy test
(hoặc CloudWatch → Metrics → EC2 → Per-Instance → `CPUUtilization`, thống kê Maximum, chu kỳ 1 phút nếu đã bật
detailed monitoring). Chụp ảnh biểu đồ cho báo cáo.

Trong lúc chạy có thể xem thêm trên server: `docker stats --no-stream` (CPU, RAM từng container).

## 3. Kết quả trên AWS

_(Điền sau khi chạy. Ngày chạy: ......, máy chạy k6: ......, URL: ......)_

| Mức tải | Request/giây | Thời gian TB (ms) | p95 (ms) | p95 đăng nhập (ms) | Tỷ lệ lỗi | CPU EC2 cao nhất |
|---|---|---|---|---|---|---|
| 10 VU | | | | | | |
| 50 VU | | | | | | |
| 100 VU | | | | | | |

Ảnh minh chứng: kết quả k6 trên terminal, biểu đồ CPU trên CloudWatch trong khoảng thời gian chạy.

## 4. Phân tích (điền sau khi có số liệu)

Gợi ý các ý cần trả lời:

- Ở mức nào p95 vượt 1 giây hoặc bắt đầu có lỗi? Đó là giới hạn của cấu hình hiện tại.
- CPU có chạm gần 100% không? Nếu có thì nghẽn ở CPU; nếu CPU thấp mà vẫn chậm thì xem kết nối DB, RAM.
- Request nào chậm nhất? Đăng nhập dùng **BCrypt** để so mật khẩu (cố ý tốn CPU, chống dò mật khẩu),
  nên thường chậm hơn hẳn các request đọc dữ liệu.
- Hướng cải thiện: tách MySQL sang RDS để app có đủ CPU; tăng cỡ máy; chạy nhiều bản app sau load balancer
  (đã thử nhân bản trên Kubernetes ở bài giữa kỳ).

## 5. Lần chạy thử script (môi trường giả lập, không phải kết quả trên AWS)

Ngày 17/12/2026, chạy script với các mức 1, 10, 50 VU trong 20 giây vào bản Docker cục bộ, chỉ để kiểm tra script chạy đúng:
0% lỗi ở cả ba mức; ở 50 VU, p95 chung 462 ms nhưng p95 đăng nhập 1 028 ms, trong khi `GET /api/students/search` chỉ 9 ms.
Cho thấy đăng nhập (BCrypt) là điểm cần chú ý khi phân tích kết quả thật.
