#!/bin/bash
# Cài Docker trên toàn bộ nodes của cụm Kolla-Ansible.
# Chạy từ node deployment (controller-01), yêu cầu SSH key đã distribute.
set -euo pipefail

HOSTS=(controller-01 controller-02 controller-03 compute-01 compute-02 ceph-01 ceph-02 ceph-03)

echo "Installing Docker on all nodes..."
for host in "${HOSTS[@]}"; do
  echo ""
  echo "=== $host ==="
  ssh "user@${host}" '
    curl -fsSL https://get.docker.com | sudo bash &&
    sudo systemctl start docker &&
    sudo systemctl enable docker &&
    sudo usermod -aG docker "$USER" &&
    sudo docker --version
  '
done

echo ""
echo "=== Verification ==="
for host in "${HOSTS[@]}"; do
  status=$(ssh "user@${host}" 'sudo systemctl is-active docker' 2>&1 || true)
  if [[ "$status" == "active" ]]; then
    echo "✅ $host"
  else
    echo "❌ $host ($status)"
  fi
done
