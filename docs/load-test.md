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

Ngày chạy **23/12/2026, 09:14–09:26 UTC**. Máy chạy k6: **AWS CloudShell** (Docker `grafana/k6`), cùng region Sydney nhưng là máy khác máy chủ.
URL: `http://13.54.130.53` (EC2 `qlsv-server`, `c7i-flex.large`). Mỗi mức 3 phút, nghỉ 60 giây giữa các mức.

| Mức tải | Tổng request | Request/giây | TB (ms) | p95 (ms) | max (ms) | TB đăng nhập (ms) | p95 đăng nhập (ms) | Tỷ lệ lỗi | CPU EC2 (TB 5 phút) |
|---|---|---|---|---|---|---|---|---|---|
| 1 VU (20 s, thử) | 19 | 0,9 | 44,8 | 108,0 | 249,1 | 164,8 | 240,7 | 0% | — |
| 10 VU | 1 448 | 7,9 | 11,7 | 16,6 | 444,0 | 384,6 | 442,5 | 0% | 6,8% (max 9,6%) |
| 50 VU | 7 178 | 39,3 | 16,6 | 7,7 | 2 179,9 | 1 238,3 | 2 141,8 | 0% | 10,6% (max 12,9%) |
| 100 VU | 14 258 | 77,9 | 25,8 | 4,4 | 4 162,8 | 2 208,4 | 4 028,9 | 0% | 10,8% (max 12,3%) |

Thời gian theo API ở mức 100 VU: `GET /api/students` TB 12,8 ms, p95 4,4 ms; `GET /api/students/search` TB 7,7 ms, p95 4,0 ms.
CPU lấy từ CloudWatch (`CPUUtilization`, basic monitoring, chu kỳ 5 phút) nên là trung bình 5 phút, không thấy được đỉnh ngắn vài giây.

Ảnh minh chứng: kết quả k6 trên terminal, biểu đồ CPU trên CloudWatch trong khoảng thời gian chạy.

## 4. Phân tích

- **Không lỗi ở cả 3 mức.** Tới 100 người dùng đồng thời (78 request/giây), tỷ lệ lỗi 0% và p95 toàn bộ request 4,4 ms, đạt ngưỡng nhóm đặt (p95 < 1 giây, lỗi < 1%).
- **Đọc dữ liệu rất nhanh và không chậm đi khi tăng tải**: danh sách và tìm kiếm sinh viên có p95 dưới 17 ms ở mọi mức (dữ liệu demo nhỏ, 18 sinh viên, truy vấn có phân trang).
- **Đăng nhập là điểm nghẽn duy nhất.** p95 đăng nhập tăng từ 0,44 s (10 VU) lên 2,1 s (50 VU) và 4,0 s (100 VU). Nguyên nhân: kịch bản cho mọi VU đăng nhập cùng lúc khi bắt đầu, mỗi lần đăng nhập phải băm **BCrypt** (cố ý tốn CPU để chống dò mật khẩu), nên các request xếp hàng chờ CPU trong vài giây đầu.
- **CPU trung bình chỉ khoảng 11%** vì đợt đăng nhập chỉ kéo dài vài giây đầu mỗi mức, phần còn lại là request đọc rất nhẹ; số liệu 5 phút của CloudWatch làm phẳng đỉnh này. Muốn thấy đỉnh cần bật detailed monitoring (1 phút) hoặc xem `docker stats` trong lúc chạy.
- **Kết luận:** với cấu hình 1 máy 2 vCPU, hệ thống đủ cho một lớp học vài trăm sinh viên dùng cùng lúc; giới hạn thực tế đến từ đăng nhập đồng loạt, không phải từ đọc/ghi dữ liệu.
- **Hướng cải thiện:** giảm cost của BCrypt (hiện mặc định 10) chỉ khi chấp nhận giảm an toàn; tách MySQL sang RDS để app có đủ CPU; tăng cỡ máy; chạy nhiều bản app sau load balancer (đã thử nhân bản trên Kubernetes ở bài giữa kỳ); giới hạn số lần đăng nhập mỗi IP để chống dò mật khẩu.

## 5. Lần chạy thử script (môi trường giả lập, không phải kết quả trên AWS)

Ngày 17/12/2026, chạy script với các mức 1, 10, 50 VU trong 20 giây vào bản Docker cục bộ, chỉ để kiểm tra script chạy đúng:
0% lỗi ở cả ba mức; ở 50 VU, p95 chung 462 ms nhưng p95 đăng nhập 1 028 ms, trong khi `GET /api/students/search` chỉ 9 ms.
Cho thấy đăng nhập (BCrypt) là điểm cần chú ý khi phân tích kết quả thật.
