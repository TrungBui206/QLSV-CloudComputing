# Yêu cầu cuối kỳ và tình trạng (QLSV – Cloud Computing)

Tóm tắt từ đề `Project-Cloud-Computing.pdf` (nguồn chính khi cần đối chiếu câu chữ). Cập nhật **23/12/2026, sau khi chạy trên AWS**.

Ký hiệu: **Xong** = có trong repo và đã kiểm chứng · **Có code** = đã viết, chỉ chạy thử trên máy cá nhân hoặc chưa chạy, cần chạy trên AWS và chụp minh chứng · **Chưa** = chưa làm.

## 1. Sản phẩm nộp

| Sản phẩm | Tình trạng | Ai làm |
|---|---|---|
| Link repository Git | Xong | |
| Link ứng dụng đang hoạt động | Xong khi bật `qlsv-server` (IP đổi mỗi lần bật; lần chạy 23/12: `13.54.130.53`) | Bật máy trước khi chấm |
| Báo cáo PDF 10–20 trang | **Chưa** | Trung |
| Slide thuyết trình | **Chưa** | Thiện, Yến |
| Video demo 5–7 phút | **Chưa** | Thiện |
| Bảng phân công và tỷ lệ đóng góp | **Chưa** có tỷ lệ %; vai trò đã ghi trong README | Cả nhóm |

## 2. Yêu cầu kỹ thuật bắt buộc

| Yêu cầu | Tình trạng |
|---|---|
| Đăng nhập, CRUD, lưu DB, giao diện web + xử lý server, `/health`, dữ liệu mẫu | Xong |
| Dockerfile, image chạy trên máy khác, `.dockerignore`, tag phiên bản | Xong; CI build image mỗi PR; tag/release tự động qua `release.yml` (chưa đẩy tag) |
| Không có secret trong repo | Xong: gitleaks quét toàn bộ lịch sử ngày 23/12/2026, chỉ có khóa giả trong test; CI quét lại mỗi PR |
| Compute EC2, MySQL container, CloudWatch Logs + CPU | Xong |
| URL công khai, triển khai lại được | Xong: `deploy.sh`, GitHub Actions tự triển khai, Terraform dựng lại từ đầu (đã chạy 23/12) |
| Chỉ mở cổng cần thiết, secret qua biến môi trường | Xong |
| **MFA** cho tài khoản AWS | **Chưa**: `AccountMFAEnabled = 0` (kiểm tra 23/12). Chỉ chủ tài khoản root bật được |
| **Budget alert** | Xong: budget `qlsv-monthly` 10 USD/tháng (theo dõi, không gửi email); Terraform có cảnh báo email khi đặt `alert_email` |
| Không dùng tài khoản quản trị cao nhất hằng ngày | Một phần: thành viên làm việc qua role được chia sẻ `AccountFullAccessRole`, không dùng root; quyền vẫn là toàn quyền |

## 3. Kiểm thử T1–T7

**Xong**: chạy lại cả 7 ca trên bản cuối ngày 23/12/2026 từ CloudShell, gồm T2 đăng ký tài khoản mới (`docs/test-results.md`, `scripts/test-t1-t7.sh`).

## 4. Giám sát, chi phí, hoàn thiện

| Yêu cầu | Tình trạng |
|---|---|
| Log trên cloud, ít nhất 1 metric | Xong (CloudWatch Logs `/qlsv/app`, `/qlsv/deploy`, CPU); cảnh báo CPU > 80% trong Terraform |
| Ước tính chi phí 1 tháng | Xong (`docs/cost-estimate.md`, `infra/README.md`) |
| README đủ mục, có thành viên | Xong (thêm thành viên, CI/CD, Terraform ngày 23/12) |
| Một thành viên khác triển khai theo README trên cloud | **Chưa** |
| Tag/release cho phiên bản chấm | **Chưa** – đẩy tag `v1.0-final` khi chốt |
| Ảnh minh chứng | Đã có: web, CI, Deploy, S3 khôi phục, Terraform plan/apply/destroy, kiểm thử tải, T1–T7. Còn thiếu: MFA, ảnh sau đăng nhập |
| Dọn tài nguyên sau khi chấm | Có hướng dẫn (README 4c.8, `terraform destroy`) |
| Xóa 3 máy EC2 Kubernetes và `k8s-midterm-sg` | Xong (terminate 23/12) |

## 5. Điểm cộng

| Mục | Điểm | Tình trạng | Việc còn lại |
|---|---|---|---|
| Sao lưu và khôi phục DB có kiểm chứng | +0,25 | **Xong**: AWS 11/11; S3 23/12 (khôi phục khớp 18 sinh viên) | — |
| CI/CD tự động | +0,5 | **Xong**: CI 856 test xanh, Deploy qua OIDC + SSM thành công 23/12 | Tag `v1.0-final` khi chốt |
| Terraform | +0,5 | **Xong**: apply 18 tài nguyên rồi destroy, 23/12 | Demo lại khi thuyết trình |
| Kiểm thử tải và phân tích | +0,25 | **Xong**: 10/50/100 VU, 0% lỗi, phân tích trong `docs/load-test.md` | — |
| HTTPS và tên miền | +0,25 | **Có code** (Caddy, `docs/https.md`), chỉ chạy thử cục bộ | Không làm trên AWS: cần tên miền và Elastic IP tính phí cả khi máy tắt |

Còn lại cần người làm: bật MFA root (chủ tài khoản), gắn tag `v1.0-final`, báo cáo PDF, slide, video, tỷ lệ đóng góp.

## 6. Checklist trước khi nộp (mục 12 của đề)

- [x] URL công khai truy cập được (khi bật máy)
- [x] Tài khoản demo và dữ liệu mẫu hoạt động
- [x] Repository không chứa secret (gitleaks 23/12/2026)
- [x] Docker image build và chạy thành công
- [x] Database lưu dữ liệu bền vững (T4)
- [x] `/health` trả về trạng thái hợp lệ
- [x] Có log và ít nhất một thông tin monitoring
- [x] Sơ đồ kiến trúc đúng với hệ thống thực tế (`docs/architecture.md`)
- [ ] README đủ để người khác triển khai lại – cần một thành viên thử
- [ ] Báo cáo có kết quả kiểm thử và ước tính chi phí – đang viết
- [x] Có phương án dọn toàn bộ tài nguyên sau khi chấm
