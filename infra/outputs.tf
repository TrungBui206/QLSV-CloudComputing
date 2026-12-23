locals {
  # one() trả null khi không có Elastic IP, tránh lỗi "Invalid index" khi enable_eip = false
  public_ip = var.enable_eip ? one(aws_eip.app[*].public_ip) : aws_instance.app.public_ip
}

output "instance_id" {
  description = "Đặt vào biến EC2_INSTANCE_ID của GitHub Actions."
  value       = aws_instance.app.id
}

output "public_ip" {
  description = "IP công khai (đổi mỗi lần Start nếu không bật enable_eip)."
  value       = local.public_ip
}

output "app_url" {
  value = "http://${local.public_ip}"
}

output "backup_bucket" {
  description = "Đặt vào BACKUP_S3_BUCKET trong .env trên máy chủ."
  value       = aws_s3_bucket.backup.bucket
}

output "github_deploy_role_arn" {
  description = "Đặt vào biến AWS_DEPLOY_ROLE_ARN của GitHub Actions."
  value       = try(aws_iam_role.github_deploy[0].arn, "")
}

output "security_group_id" {
  value = aws_security_group.app.id
}
