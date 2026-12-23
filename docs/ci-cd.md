# CI/CD bằng GitHub Actions

Ba workflow trong `.github/workflows/`:

| Workflow | Khi nào chạy | Làm gì |
|---|---|---|
| `ci.yml` (CI) | Mỗi Pull Request vào `cloud`, mỗi lần đẩy lên `cloud` | `./mvnw verify` (toàn bộ test + JaCoCo), build Docker image, quét secret bằng gitleaks trên toàn bộ lịch sử, `terraform fmt` + `validate` thư mục `infra/` |
| `deploy.yml` (Deploy) | Sau khi CI xanh trên `cloud` (lần đẩy, không phải PR), hoặc bấm *Run workflow* | Đăng nhập AWS bằng OIDC, chạy `scripts/deploy.sh` trên `qlsv-server` qua SSM Run Command, rồi gọi `/health` và `/info` từ Internet |
| `release.yml` (Release) | Khi đẩy tag dạng `v*` (vd `v1.0-final`) | Chạy test, build image gắn tag đó, đẩy lên Docker Hub, tạo GitHub Release |

```mermaid
flowchart LR
    PR[Pull Request vào cloud] --> CI
    Push[Gộp vào cloud] --> CI
    subgraph CI[CI]
      T[mvn verify] --- D[docker build] --- G[gitleaks] --- TF[terraform validate]
    end
    CI -->|xanh, sự kiện push| DEP[Deploy]
    DEP -->|OIDC, không có access key| AWS[(AWS STS)]
    DEP -->|SSM Run Command| EC2[qlsv-server: scripts/deploy.sh]
    EC2 --> H[/health = UP, /info = phiên bản/]
    Tag[tag v*] --> REL[Release] --> HUB[(Docker Hub)]
```

## 1. Vì sao chọn cách này

- **Không lưu access key trên GitHub.** GitHub Actions xin token OIDC, AWS chỉ cấp quyền tạm thời cho workflow chạy trên nhánh `cloud` của đúng repo (điều kiện `sub` trong trust policy).
- **Không mở cổng 22 cho GitHub.** Lệnh triển khai đi qua SSM Run Command; máy chỉ cần SSM Agent (có sẵn trên AMI Ubuntu) và IAM role `AmazonSSMManagedInstanceCore`.
- **Dùng lại `scripts/deploy.sh`** như khi triển khai tay: pull nhánh `cloud`, build, chờ `/health`, không xóa volume nên dữ liệu còn nguyên.
- **Máy tắt thì bỏ qua.** Nhóm chỉ bật EC2 khi cần, nên workflow kiểm tra trạng thái máy trước: đang tắt thì báo cảnh báo và dừng, không làm CI đỏ. Bật máy xong bấm *Run workflow* để triển khai.
- **Biết chắc bản nào đang chạy.** `deploy.sh` gắn `APP_VERSION = git describe` vào image; workflow đọc `/info` và so với mã commit.

## 2. Cấu hình một lần

### 2.1. Trên AWS (người giữ tài khoản)

Cách nhanh nhất là `terraform apply` trong `infra/` (xem `infra/README.md`): Terraform tạo sẵn OIDC provider, role `qlsv-tf-github-deploy` và gắn `AmazonSSMManagedInstanceCore` cho role của máy.

Với máy `qlsv-server` tạo tay (role `qlsv-ec2-logs`), nhóm đã chạy **`scripts/aws-setup-final.sh`** trong CloudShell ngày 23/12/2026.
Script làm hết các bước dưới đây (và tạo bucket S3 sao lưu, budget), chạy lại nhiều lần không sao:
role GitHub là `qlsv-github-deploy`, chỉ nhận token từ nhánh `cloud` của repo này. Các bước tương đương nếu làm tay:

```bash
# 1. Cho máy nhận lệnh SSM
aws iam attach-role-policy --role-name qlsv-ec2-logs \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
# Sau vài phút, máy hiện trong Systems Manager → Fleet Manager (trạng thái Online)

# 2. OIDC provider cho GitHub (mỗi tài khoản một lần; báo lỗi EntityAlreadyExists thì bỏ qua)
aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

Bước 3 (tạo role cho GitHub với trust policy và quyền tối thiểu) dài hơn, nên dùng Terraform; hoặc tạo trên giao diện IAM → Roles → *Web identity* → provider `token.actions.githubusercontent.com`, audience `sts.amazonaws.com`, GitHub organization `TrungBui206`, repository `QLSV-CloudComputing`, branch `cloud`; quyền giống `data.aws_iam_policy_document.github_deploy` trong `infra/iam.tf`.

### 2.2. Trên GitHub (chủ repo)

Repo → **Settings → Secrets and variables → Actions**:

| Loại | Tên | Giá trị |
|---|---|---|
| Variable | `AWS_DEPLOY_ROLE_ARN` | ARN role ở bước trên (output `github_deploy_role_arn`) |
| Variable | `EC2_INSTANCE_ID` | ID máy, vd `i-0abc…` (output `instance_id`) |
| Variable | `APP_URL` | Không bắt buộc. Có tên miền HTTPS thì điền, vd `https://qlsv-nhom5.duckdns.org` |
| Secret | `DOCKERHUB_USERNAME` | Tài khoản Docker Hub (chỉ cho Release) |
| Secret | `DOCKERHUB_TOKEN` | Personal access token của Docker Hub, **không** dùng mật khẩu |

Chưa đặt các biến trên thì CI vẫn chạy bình thường; Deploy chỉ in cảnh báo và bỏ qua.

**Bảo vệ nhánh** (khuyên dùng): Settings → Branches → *Add rule* cho `cloud`: bắt buộc Pull Request, bắt buộc các job `Test (mvn verify)`, `Docker build`, `Quét secret (gitleaks)` xanh trước khi gộp.

## 3. Cách dùng hằng ngày

1. Tạo nhánh `feature/...`, mở Pull Request vào `cloud` → CI chạy, xem tab **Checks**.
2. Gộp PR → CI chạy lại trên `cloud` → nếu `qlsv-server` đang bật, Deploy tự triển khai.
3. Xem kết quả: tab **Actions** → workflow *Deploy* → phần *Summary* có URL, trạng thái `/health`, phiên bản.
4. Máy đang tắt lúc gộp: bật máy, vào Actions → *Deploy* → **Run workflow** (nhánh `cloud`).
5. Phiên bản nộp chấm: `git tag v1.0-final && git push origin v1.0-final` → Release tạo GitHub Release và đẩy image.

Log lệnh triển khai trên máy: CloudWatch → Log groups → `/qlsv/deploy`.

## 4. Kiểm chứng (điền khi chạy thật)

| Kiểm tra | Kết quả | Minh chứng |
|---|---|---|
| PR mở ra, CI chạy đủ 4 job | | Ảnh tab Checks |
| Số test trong *Summary* của job Test | | Ảnh Summary |
| Gộp vào `cloud`, Deploy chạy, `/health` UP | | Ảnh Summary của Deploy |
| `/info` trả đúng mã commit vừa gộp | | `curl http://<IP>/info` |
| Đẩy tag `v1.0-final`, có GitHub Release và image trên Docker Hub | | Ảnh trang Releases, Docker Hub |

## 5. Giới hạn

- Build Docker diễn ra trên chính máy chủ (như triển khai tay), mất vài phút và tốn CPU của máy; image trên Docker Hub chỉ dùng cho bản phát hành.
- Trong lúc `docker compose up -d --build` thay container, ứng dụng gián đoạn vài giây (một máy, không có bản dự phòng).
- Deploy chỉ chạy cho nhánh `cloud`; trust policy của role cũng chỉ chấp nhận nhánh này.
