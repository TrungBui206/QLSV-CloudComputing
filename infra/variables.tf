variable "region" {
  description = "Region AWS. Nhóm dùng Sydney vì tài khoản bị khóa region Singapore."
  type        = string
  default     = "ap-southeast-2"
}

variable "project" {
  description = "Tiền tố đặt tên tài nguyên. Khác tên tài nguyên tạo tay (qlsv-ec2-logs...) để không trùng."
  type        = string
  default     = "qlsv-tf"
}

variable "instance_type" {
  description = "Cỡ máy EC2: 2 vCPU, 4 GB RAM là đủ cho app + MySQL + MinIO."
  type        = string
  default     = "c7i-flex.large"
}

variable "root_volume_gb" {
  description = "Dung lượng ổ gp3 (GB)."
  type        = number
  default     = 30
}

variable "admin_cidr" {
  description = "IP của nhóm được SSH (vd 1.2.3.4/32). Để trống: chỉ SSH qua EC2 Instance Connect trên trình duyệt."
  type        = string
  default     = ""
}

variable "enable_https" {
  description = "Mở cổng 443 (khi dùng Caddy + Let's Encrypt, xem docs/https.md)."
  type        = bool
  default     = true
}

variable "enable_eip" {
  description = "Cấp Elastic IP (IP tĩnh, cần cho tên miền). Tính phí cả khi máy tắt, khoảng 3,65 USD/tháng."
  type        = bool
  default     = false
}

variable "backup_bucket_name" {
  description = "Tên bucket S3 sao lưu. Để trống: <project>-backup-<account id>."
  type        = string
  default     = ""
}

variable "backup_retention_days" {
  description = "Số ngày giữ bản sao lưu trên S3 trước khi tự xóa."
  type        = number
  default     = 30
}

variable "create_log_groups" {
  description = "Tạo log group /qlsv/app và /qlsv/deploy. Đặt false nếu tài khoản đã có (tạo tay hoặc bằng scripts/aws-setup-final.sh)."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Số ngày giữ log trên CloudWatch."
  type        = number
  default     = 7
}

variable "alert_email" {
  description = "Email nhận cảnh báo ngân sách và CPU cao. Để trống: không tạo budget và không gửi email."
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  description = "Ngưỡng ngân sách mỗi tháng (USD)."
  type        = number
  default     = 10
}

variable "github_repo" {
  description = "Repo được phép triển khai qua OIDC, dạng owner/repo. Để trống: không tạo role cho GitHub Actions."
  type        = string
  default     = "TrungBui206/QLSV-CloudComputing"
}

variable "github_branch" {
  description = "Nhánh được phép triển khai."
  type        = string
  default     = "cloud"
}

variable "github_oidc_provider_arn" {
  description = "ARN OIDC provider token.actions.githubusercontent.com nếu tài khoản đã có (mỗi tài khoản chỉ có một). Để trống: Terraform tạo mới."
  type        = string
  default     = ""
}
