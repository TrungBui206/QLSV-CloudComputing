# Hạ tầng bằng Terraform (Infrastructure as Code)

Tạo toàn bộ hạ tầng AWS của QLSV bằng một lệnh, và xóa sạch bằng một lệnh. Dùng khi cần triển khai lại
từ đầu (đề yêu cầu: tắt tài nguyên để tiết kiệm thì phải triển khai lại được khi giảng viên yêu cầu).

## Tạo những gì

| File | Tài nguyên |
|---|---|
| `network.tf` | Security Group `qlsv-tf-sg`: mở 80, 443 (tắt được), 22 chỉ từ EC2 Instance Connect và IP nhóm (nếu khai báo) |
| `ec2.tf` | EC2 Ubuntu 24.04 `c7i-flex.large`, ổ gp3 30 GB mã hóa, chỉ cho IMDSv2; `user-data.sh` cài Docker, git, swap. Elastic IP tùy chọn |
| `iam.tf` | Role của máy: ghi CloudWatch, nhận lệnh SSM, đọc/ghi `qlsv/` trong bucket sao lưu. OIDC provider và role cho GitHub Actions (chỉ nhánh `cloud`, chỉ gửi lệnh tới đúng máy này) |
| `storage-monitoring.tf` | Bucket S3 sao lưu (chặn công khai, mã hóa, tự xóa sau 30 ngày); log group `/qlsv/app`, `/qlsv/deploy` (giữ 7 ngày); cảnh báo CPU > 80%; **budget** hằng tháng gửi email ở 80% thực tế và 100% dự báo |

Tên tài nguyên có tiền tố `qlsv-tf` nên không đụng tới các tài nguyên nhóm đã tạo tay (`qlsv-server`, `qlsv-ec2-logs`, `k8s-midterm-sg`).
Riêng log group `/qlsv/app`, `/qlsv/deploy` trùng tên: nếu tài khoản đã có thì đặt `create_log_groups = false`.
Tài khoản đã có OIDC provider của GitHub (do `scripts/aws-setup-final.sh` tạo) thì điền `github_oidc_provider_arn`, hoặc đặt `github_repo = ""` để không tạo role GitHub.

## Chạy

Cần: Terraform ≥ 1.6, AWS CLI đã đăng nhập bằng **tài khoản IAM riêng** (không dùng root). Dễ nhất là chạy trong **AWS CloudShell**:

```bash
# Cài Terraform trong CloudShell (mỗi lần mở phiên mới)
curl -fsSLo tf.zip https://releases.hashicorp.com/terraform/1.9.8/terraform_1.9.8_linux_amd64.zip
unzip -o tf.zip -d ~/bin && terraform -version

git clone -b cloud https://github.com/TrungBui206/QLSV-CloudComputing.git && cd QLSV-CloudComputing/infra
cp terraform.tfvars.example terraform.tfvars    # sửa alert_email
terraform init
terraform plan          # xem trước, không tạo gì
terraform apply         # gõ yes; khoảng 2–3 phút
terraform output        # instance_id, public_ip, backup_bucket, github_deploy_role_arn
```

Repo private thì clone bằng `gh auth login` hoặc tải zip từ GitHub rồi tải lên CloudShell.
Tài khoản đã có OIDC provider của GitHub (tạo tay ở `docs/ci-cd.md`) thì điền `github_oidc_provider_arn` trong `terraform.tfvars`.

**Sau khi apply:**

1. Bấm *Confirm subscription* trong email AWS gửi tới `alert_email` (budget và cảnh báo CPU).
2. Vào máy bằng EC2 Instance Connect, làm README mục 4c bước 3–4: deploy key, `git clone`, `bash scripts/gen-env.sh`, `bash scripts/deploy.sh`.
   (`user-data.sh` đã cài Docker; xem `/var/log/qlsv-user-data.done` để biết đã xong.)
3. Thêm vào `.env` trên máy: `COMPOSE_FILE=docker-compose.yml:docker-compose.aws.yml` và `BACKUP_S3_BUCKET=<output backup_bucket>`.
4. Điền `instance_id`, `github_deploy_role_arn` vào biến của GitHub Actions (`docs/ci-cd.md` mục 2.2).

## Xóa sạch sau khi chấm

```bash
cd infra && terraform destroy    # xóa EC2, ổ đĩa, EIP, SG, role, bucket (cả bản sao lưu), log group, budget
```

`terraform.tfstate` chứa ID tài nguyên, không commit (đã có trong `.gitignore`). Giữ file này ở máy người chạy apply; mất file thì phải xóa tài nguyên bằng tay.

## Chi phí ước tính (Sydney, bật 8 giờ/ngày)

| Tài nguyên | USD/tháng |
|---|---|
| EC2 `c7i-flex.large` khoảng 0,111 USD/giờ × 240 giờ | ~26,6 |
| EBS gp3 30 GB × 0,096 | ~2,9 |
| S3, CloudWatch Logs (vài trăm MB) | < 1 |
| Elastic IP (nếu bật, tính cả khi máy tắt) | ~3,65 |
| Budget, SNS email, IAM, OIDC | 0 |

Giá EC2 theo giá on-demand đã ghi ở `docs/cost-estimate.md`; kiểm tra lại trên trang giá AWS trước khi đưa vào báo cáo.

## Đã chạy thật (23/12/2026, AWS CloudShell, Terraform 1.9.8)

| Bước | Kết quả |
|---|---|
| `terraform plan` | 18 tài nguyên sẽ tạo, 0 sửa, 0 xóa (`create_log_groups = false` vì tài khoản đã có `/qlsv/app`; dùng lại OIDC provider có sẵn) |
| `terraform apply` lần 1 | 17 tài nguyên tạo xong; 1 lỗi: mô tả luật Security Group có dấu `'` (`Let's`), AWS chỉ nhận một số ký tự ASCII |
| Sửa mô tả, `apply` lại | `Apply complete! 1 added`. Output: EC2 `13.211.219.225`, bucket `qlsv-tf-backup-415248230077`, role `qlsv-tf-github-deploy` |
| Kiểm tra máy mới | Console output: `user-data xong: Wed Dec 23 09:18:04 UTC 2026`, Docker 29.10.2 đã cài, cloud-init xong sau 37 giây |
| `terraform destroy` | `Destroy complete! Resources: 18 destroyed.`, state còn 0 |

Máy chủ dùng để chấm vẫn là `qlsv-server` tạo tay; Terraform dùng để chứng minh dựng lại toàn bộ hạ tầng được bằng mã và xóa sạch bằng một lệnh.
