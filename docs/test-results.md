# Kết quả kiểm thử

| Môi trường | Mô tả | Ngày |
|---|---|---|
| Local | Docker Desktop (`docker compose up -d --build`), dữ liệu demo `db/init/` | 10–11/11/2026 |
| Cloud | AWS EC2 `c7i-flex.large`, Ubuntu 24.04, Sydney; truy cập từ máy ngoài qua `http://<IP công khai>` | 12/11/2026 |

IP công khai đổi sau mỗi lần Start VM (lúc kiểm thử: `15.135.192.242`). Chi tiết T3, T4: [`database-test-results.md`](database-test-results.md).

## Chạy lại trên bản cuối kỳ (23/12/2026)

Bản `cloud` commit `1c2d780` (đã có CI/CD, sao lưu S3), triển khai bằng GitHub Actions. Chạy `scripts/test-t1-t7.sh http://13.54.130.53 <instance-id>` từ **AWS CloudShell** (máy bên ngoài máy chủ), 09:29:53 UTC.

| Mã | Kết quả |
|---|---|
| T1 | `GET /login.html` 200, tiêu đề "Đăng nhập - Quản lý sinh viên" |
| T2 | **Đăng ký tài khoản mới** `sv092953`: `POST /api/auth/register` 201; đăng nhập 200; `GET /api/auth/me` 200 trả đúng username; tài khoản STUDENT mới chưa gắn hồ sơ nên `GET /api/students` 200 với danh sách rỗng |
| T3 | Admin thêm sinh viên 201 (id 22), sửa 200 (tên mới trả về đúng), xóa 204, đọc lại 404 |
| T4 | Thêm sinh viên id 23; `docker compose restart app` qua SSM (Success); `/health` UP; đọc lại id 23: 200, còn nguyên; rồi xóa để dọn dữ liệu |
| T5 | `/health` 200 `{"status":"UP"}` |
| T6 | Email sai 400, ngày sinh tương lai 400, khoa không tồn tại 400, JSON hỏng 400, sai mật khẩu 401, không token 401, sai phương thức 405; `/health` vẫn UP |
| T7 | `GET /api/students/999999` 404; tìm trên CloudWatch Logs `/qlsv/app` thấy dòng `RequestLoggingFilter : GET /api/students/999999 -> 404 (10 ms)` |

Ghi chú: 2 tài khoản thử `sv092839`, `sv092953` (STUDENT) còn lại trong database sau lần chạy này.

## Lần kiểm thử ngày 12/11/2026

| Mã | Tình huống | Kết quả mong đợi | Local | Cloud | Minh chứng |
|---|---|---|---|---|---|
| T1 | Mở URL công khai | Trang web hiển thị bình thường | — | Đạt: `/login.html` trả 200, tiêu đề "Đăng nhập - Quản lý sinh viên" | Ảnh trang đăng nhập trên IP công khai |
| T2 | Đăng ký và đăng nhập | Người dùng truy cập được chức năng cá nhân | Đạt (3 tài khoản demo) | Đạt: `admin`, `lecturer`, `student01` đăng nhập 200; admin thấy 18 sinh viên; `student01` thấy 1 hồ sơ, xem hồ sơ mình 200, hồ sơ khác 403 | Ảnh 3 vai trò |
| T3 | Thêm, sửa, xóa | Dữ liệu thay đổi đúng trong database | Đạt | Đạt: thêm 201, sửa 200, xóa 204; SQL trên server khớp | `database-test-results.md` |
| T4 | Khởi động lại ứng dụng | Dữ liệu vẫn còn | Đạt (restart app) | Đạt: restart container app và reboot cả VM, dữ liệu còn nguyên | `database-test-results.md` |
| T5 | Gọi `/health` | Trả về trạng thái thành công | Đạt (`{"status":"UP"}`) | Đạt (`{"status":"UP"}`), cả sau reboot VM | Ảnh `/health` |
| T6 | Gửi dữ liệu không hợp lệ | Báo lỗi phù hợp, không bị dừng | Đạt (13 ca, bên dưới) | Đạt: chạy lại ca 1–5, 8, 11–13, kết quả giống local; `/health` vẫn UP | Bảng T6 |
| T7 | Xem log | Tìm được request hoặc lỗi thử nghiệm | Đạt (`docker compose logs app`) | Đạt: tìm thấy `GET /api/students/999999 -> 404` và `DELETE /api/students/19 -> 204` trên **CloudWatch Logs** (`/qlsv/app`) | `monitoring.md`, ảnh CloudWatch |

## T2: tài khoản demo (local)

| Tài khoản | Đăng nhập | Kiểm tra thêm |
|---|---|---|
| `admin` | 200 | Thấy 5 khoa, 3 lớp, 18 sinh viên, 2 niên khóa, 0 tài liệu |
| `lecturer` | 200 | |
| `student01` | 200 | `GET /api/students` chỉ trả 1 hồ sơ (Nguyễn Văn An); xem hồ sơ của mình 200, hồ sơ người khác 403 |

## T6: dữ liệu không hợp lệ (local; trên cloud chạy lại ca 1–5, 8, 11–13 cho kết quả giống hệt)

Gọi API bằng tài khoản `admin` (trừ các ca đăng ký/đăng nhập). Sau toàn bộ các ca, `/health` vẫn trả `UP`.

| # | Ca kiểm thử | Request | HTTP | Thông báo trả về |
|---|---|---|---|---|
| 1 | Email sinh viên sai định dạng | `POST /api/students` | 400 | `email: must be a well-formed email address` |
| 2 | Ngày sinh ở tương lai | `POST /api/students` | 400 | `dob: must be a past date` |
| 3 | Thiếu tên sinh viên | `POST /api/students` | 400 | `name: must not be blank` |
| 4 | Email sinh viên đã tồn tại | `POST /api/students` | 409 | `Email đã tồn tại: an.nguyen@example.com` |
| 5 | Khoa không tồn tại | `POST /api/students` (`departmentId: 999`) | 400 | `Department không tồn tại: 999` |
| 6 | Mã khoa trùng | `POST /api/departments` (`code: CNTT`) | 409 | `Mã khoa đã tồn tại: CNTT` |
| 7 | Năm kết thúc nhỏ hơn năm bắt đầu | `POST /api/academic-years` | 400 | `Năm kết thúc không được nhỏ hơn năm bắt đầu` |
| 8 | JSON hỏng | `POST /api/students` | 400 | `Nội dung JSON không hợp lệ` |
| 9 | Xóa khoa còn sinh viên | `DELETE /api/departments/1` | 409 | `Khoa đang có sinh viên, không thể xóa` |
| 10 | Mật khẩu đăng ký dưới 8 ký tự | `POST /api/auth/register` | 400 | `password: size must be between 8 and 72` |
| 11 | Sai mật khẩu | `POST /api/auth/login` | 401 | `Tài khoản hoặc mật khẩu không đúng` |
| 12 | Không gửi token | `GET /api/students` | 401 | `Bạn chưa đăng nhập hoặc phiên đăng nhập không hợp lệ` |
| 13 | Sai phương thức HTTP | `GET /api/academic-years` (chỉ nhận `POST`) | 405 | `Phương thức GET không được hỗ trợ cho đường dẫn này` (trước khi sửa trả nhầm 500; đã thêm handler `HttpRequestMethodNotSupportedException`) |

Ghi chú: thông báo validation của Bean Validation (ca 1–3, 10) đang là tiếng Anh mặc định.
