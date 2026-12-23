#!/bin/bash
# Chạy một lần khi máy khởi tạo (cloud-init, quyền root). Log: /var/log/cloud-init-output.log
# Cùng cách cài với scripts/server-setup.sh: Docker Engine + Compose plugin từ kho apt của Docker.
set -euxo pipefail

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl git jq
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${UBUNTU_CODENAME:-$VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
usermod -aG docker ubuntu

# Swap 2 GB để bước build Maven trong Docker không hết RAM
if [ "$(swapon --show --noheadings | wc -l)" -eq 0 ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# SSM Agent có sẵn trên AMI Ubuntu (snap); bảo đảm đang chạy để GitHub Actions triển khai được
snap start amazon-ssm-agent || true

echo "user-data xong: $(date -u)" > /var/log/qlsv-user-data.done
