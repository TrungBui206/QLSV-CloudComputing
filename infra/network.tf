# Dùng VPC mặc định của region (đủ cho một máy chủ, không tốn thêm phí NAT Gateway).
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# Dải IP của EC2 Instance Connect (mở terminal trên trình duyệt) trong region
data "aws_ec2_managed_prefix_list" "instance_connect" {
  name = "com.amazonaws.${var.region}.ec2-instance-connect"
}

resource "aws_security_group" "app" {
  name        = "${var.project}-sg"
  description = "QLSV: chi mo HTTP/HTTPS ra Internet, SSH gioi han"
  vpc_id      = data.aws_vpc.default.id
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  security_group_id = aws_security_group.app.id
  description       = "HTTP cho nguoi dung (va Let's Encrypt)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  count             = var.enable_https ? 1 : 0
  security_group_id = aws_security_group.app.id
  description       = "HTTPS qua Caddy"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "ssh_instance_connect" {
  security_group_id = aws_security_group.app.id
  description       = "SSH qua EC2 Instance Connect"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  prefix_list_id    = data.aws_ec2_managed_prefix_list.instance_connect.id
}

resource "aws_vpc_security_group_ingress_rule" "ssh_admin" {
  count             = var.admin_cidr == "" ? 0 : 1
  security_group_id = aws_security_group.app.id
  description       = "SSH tu IP cua nhom"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = var.admin_cidr
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.app.id
  description       = "Ra Internet (apt, Docker Hub, GitHub, AWS API)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
