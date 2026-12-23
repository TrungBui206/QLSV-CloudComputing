# ---------- S3 sao lưu (scripts/backup-s3.sh) ----------
resource "aws_s3_bucket" "backup" {
  bucket        = local.backup_bucket
  force_destroy = true # terraform destroy xóa luôn bản sao lưu: chỉ dùng cho môi trường học
}

resource "aws_s3_bucket_public_access_block" "backup" {
  bucket                  = aws_s3_bucket.backup.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id
  rule {
    id     = "expire-old-backups"
    status = "Enabled"
    filter {
      prefix = "qlsv/"
    }
    expiration {
      days = var.backup_retention_days
    }
  }
}

# ---------- CloudWatch: log và cảnh báo ----------
resource "aws_cloudwatch_log_group" "app" {
  count             = var.create_log_groups ? 1 : 0
  name              = "/qlsv/app"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "deploy" {
  count             = var.create_log_groups ? 1 : 0
  name              = "/qlsv/deploy" # log của lệnh triển khai do GitHub Actions gửi qua SSM
  retention_in_days = var.log_retention_days
}

resource "aws_sns_topic" "alerts" {
  count = var.alert_email != "" ? 1 : 0
  name  = "${var.project}-alerts"
}

resource "aws_sns_topic_subscription" "alerts_email" {
  count     = var.alert_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.alerts[0].arn
  protocol  = "email"
  endpoint  = var.alert_email # AWS gửi email xác nhận, phải bấm Confirm mới nhận được cảnh báo
}

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${var.project}-cpu-high"
  alarm_description   = "CPU qlsv-server tren 80% trong 10 phut"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching" # máy tắt thì không báo
  alarm_actions       = var.alert_email != "" ? [aws_sns_topic.alerts[0].arn] : []
}

# ---------- Ngân sách (budget alert theo yêu cầu đề) ----------
resource "aws_budgets_budget" "monthly" {
  count        = var.alert_email != "" ? 1 : 0
  name         = "${var.project}-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}
