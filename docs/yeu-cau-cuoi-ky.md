# Yêu cầu cuối kỳ và tình trạng (QLSV – Cloud Computing)

Tóm tắt từ đề `Project-Cloud-Computing.pdf` (nguồn chính khi cần đối chiếu câu chữ). Cập nhật **23/12/2026**.

Ký hiệu: **Xong** = có trong repo và đã kiểm chứng · **Có code** = đã viết, chỉ chạy thử trên máy cá nhân hoặc chưa chạy, cần chạy trên AWS và chụp minh chứng · **Chưa** = chưa làm.

## 1. Sản phẩm nộp

| Sản phẩm | Tình trạng | Ai làm |
|---|---|---|
| Link repository Git | Xong | |
| Link ứng dụng đang hoạt động | Xong khi bật `qlsv-server` (IP đổi mỗi lần bật; có tên miền thì cố định) | Mừng bật máy trước khi chấm |
| Báo cáo PDF 10–20 trang | **Chưa** | Trung |
| Slide thuyết trình | **Chưa** | Thiện, Yến |
| Video demo 5–7 phút | **Chưa** | Thiện |
| Bảng phân công và tỷ lệ đóng góp | **Chưa** có tỷ lệ %; vai trò đã ghi trong README | Cả nhóm |

## 2. Yêu cầu kỹ thuật bắt buộc

| Yêu cầu | Tình trạng |
|---|---|
| Đăng nhập, CRUD, lưu DB, giao diện web + xử lý server, `/health`, dữ liệu mẫu | Xong |
| Dockerfile, image chạy trên máy khác, `.dockerignore`, tag phiên bản | Xong; tag phiên bản tự động qua `release.yml` (Có code) |
| Không có secret trong repo | Xong: gitleaks quét toàn bộ lịch sử ngày 23/12/2026, chỉ có khóa giả trong test; CI quét lại mỗi PR |
| Compute EC2, MySQL container, CloudWatch Logs + CPU | Xong |
| URL công khai, triển khai lại được | Xong (`scripts/deploy.sh`); thêm Terraform để dựng lại từ đầu (Có code) |
| Chỉ mở cổng cần thiết, secret qua biến môi trường | Xong |
| **MFA** cho tài khoản AWS | **Chưa kiểm tra** – người giữ tài khoản bật và chụp ảnh |
| **Budget alert** | **Có code** (Terraform `alert_email`); hoặc tạo tay Billing → Budgets ngưỡng 10 USD – cần ảnh chụp |
| Không dùng tài khoản quản trị cao nhất hằng ngày | **Chưa kiểm tra** – tạo IAM user riêng, chụp ảnh |

## 3. Kiểm thử T1–T7

Đã làm trên AWS ngày 12/11/2026 (`docs/test-results.md`). Còn: **T2 với đăng ký tài khoản mới** và **chạy lại T1–T7 trên bản cuối** sau khi gộp các phần mới.

## 4. Giám sát, chi phí, hoàn thiện

| Yêu cầu | Tình trạng |
|---|---|
| Log trên cloud, ít nhất 1 metric | Xong; thêm cảnh báo CPU > 80% trong Terraform (Có code) |
| Ước tính chi phí 1 tháng | Xong (`docs/cost-estimate.md`, `infra/README.md`) |
| README đủ mục, có thành viên | Xong (thêm thành viên, CI/CD, Terraform ngày 23/12) |
| Một thành viên khác triển khai theo README trên cloud | **Chưa** |
| Tag/release cho phiên bản chấm | **Chưa** – đẩy tag `v1.0-final` khi chốt |
| Ảnh minh chứng | **Chưa đủ**: web trên URL công khai, CloudWatch, CPU, Security Group, budget, MFA, CI/CD, Terraform, kiểm thử tải, HTTPS, S3 |
| Dọn tài nguyên sau khi chấm | Có hướng dẫn (README 4c.8, `terraform destroy`) |
| Xóa 3 máy EC2 Kubernetes và `k8s-midterm-sg` | **Chưa rõ** – kiểm tra trên EC2 console |

## 5. Điểm cộng

| Mục | Điểm | Tình trạng | Việc còn lại |
|---|---|---|---|
| Sao lưu và khôi phục DB có kiểm chứng | +0,25 | **Xong** (`docs/backup-restore-test.md`, chạy trên AWS 11/11) | Sao lưu lên S3: Có code, chạy `backup-s3.sh` trên máy và điền mục kiểm chứng `docs/backup-s3.md` |
| CI/CD tự động | +0,5 | **Có code** (`.github/workflows/`, `docs/ci-cd.md`) | Đặt biến/secret trên GitHub, cấp role AWS, gộp một PR để thấy Deploy chạy, chụp ảnh |
| Terraform | +0,5 | **Có code** (`infra/`) | `terraform apply` trong CloudShell (người giữ tài khoản), chụp output, `terraform destroy` sau khi chấm |
| Kiểm thử tải và phân tích | +0,25 | **Có code** (`loadtest/`, `docs/load-test.md`), mới chạy thử cục bộ | Chạy 10/50/100 VU vào máy AWS, điền bảng kết quả và phân tích, ảnh CPU |
| HTTPS và tên miền | +0,25 | **Có code** (Caddy, `docs/https.md`), mới chạy thử cục bộ | Elastic IP, DuckDNS, mở 443, bật trên máy, ảnh ổ khóa |

Mọi phần "Có code" đều cần **máy `qlsv-server` đang bật và quyền tài khoản AWS**, nên phải do người giữ tài khoản (Mừng) làm hoặc cấp quyền.

## 6. Checklist trước khi nộp (mục 12 của đề)

- [ ] URL công khai truy cập được
- [ ] Tài khoản demo và dữ liệu mẫu hoạt động
- [x] Repository không chứa secret (gitleaks 23/12/2026)
- [x] Docker image build và chạy thành công
- [x] Database lưu dữ liệu bền vững (T4)
- [x] `/health` trả về trạng thái hợp lệ
- [x] Có log và ít nhất một thông tin monitoring
- [x] Sơ đồ kiến trúc đúng với hệ thống thực tế (`docs/architecture.md`)
- [ ] README đủ để người khác triển khai lại – cần một thành viên thử
- [ ] Báo cáo có kết quả kiểm thử và ước tính chi phí – báo cáo PDF chưa viết
- [x] Có phương án dọn toàn bộ tài nguyên sau khi chấm
