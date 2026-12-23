# Ubuntu 24.04 LTS chính thức của Canonical (đã có sẵn SSM Agent)
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_instance" "app" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = data.aws_subnets.default.ids[0]
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2.name

  # Cài Docker + git, tạo swap. Không clone repo ở đây (repo private, không đưa khóa vào user_data):
  # sau khi apply, làm tiếp README mục 4c bước 3–4 (deploy key, clone, gen-env.sh, deploy.sh).
  user_data                   = file("${path.module}/user-data.sh")
  user_data_replace_on_change = false

  metadata_options {
    http_tokens                 = "required" # chỉ cho IMDSv2
    http_put_response_hop_limit = 2          # container (aws-cli --network host) đọc được role
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name = "${var.project}-server"
  }

  lifecycle {
    ignore_changes = [ami] # không tự thay máy khi Canonical ra AMI mới
  }
}

resource "aws_eip" "app" {
  count    = var.enable_eip ? 1 : 0
  domain   = "vpc"
  instance = aws_instance.app.id

  tags = {
    Name = "${var.project}-eip"
  }
}
