#!/bin/bash
# Copy ceph.conf + keyrings từ ceph-01 vào cấu trúc /etc/kolla/config/ mà
# Kolla-Ansible mong đợi trên Ansible Controller (node chạy `kolla-ansible deploy`).
#
# QUAN TRỌNG: ceph.conf gốc có thể chứa TAB characters — oslo.config (INI
# parser của OpenStack) sẽ reject file có TAB. Script này ghi lại file sạch
# bằng space thay vì copy nguyên bản.
set -euo pipefail

CEPH_SOURCE_HOST="user@ceph-01"
CEPH_FSID="b4bd4b26-d2b5-11f0-bc2c-bc2411149b90"
CEPH_MON_HOSTS="192.168.1.44,192.168.1.46,192.168.1.221"

echo "Creating Kolla config directories..."
sudo mkdir -p /etc/kolla/config/glance
sudo mkdir -p /etc/kolla/config/cinder/cinder-volume
sudo mkdir -p /etc/kolla/config/cinder/cinder-backup
sudo mkdir -p /etc/kolla/config/nova

echo "Fetching keyrings from ${CEPH_SOURCE_HOST}..."
scp "${CEPH_SOURCE_HOST}:/etc/ceph/ceph.client.glance.keyring" /tmp/
scp "${CEPH_SOURCE_HOST}:/etc/ceph/ceph.client.cinder.keyring" /tmp/
scp "${CEPH_SOURCE_HOST}:/etc/ceph/ceph.client.nova.keyring" /tmp/

echo "Writing clean ceph.conf (no tabs)..."
cat > /tmp/ceph.conf.clean << EOF
[global]
fsid = ${CEPH_FSID}
mon_host = ${CEPH_MON_HOSTS}
auth_cluster_required = cephx
auth_service_required = cephx
auth_client_required = cephx
public_network = 192.168.1.0/24
cluster_network = 192.168.1.0/24

[mon]
mon_allow_pool_delete = true
EOF

echo "Installing to Kolla config directories..."
sudo cp /tmp/ceph.conf.clean /etc/kolla/config/glance/ceph.conf
sudo cp /tmp/ceph.conf.clean /etc/kolla/config/cinder/ceph.conf
sudo cp /tmp/ceph.conf.clean /etc/kolla/config/nova/ceph.conf

sudo cp /tmp/ceph.client.glance.keyring /etc/kolla/config/glance/
sudo cp /tmp/ceph.client.cinder.keyring /etc/kolla/config/cinder/cinder-volume/
sudo cp /tmp/ceph.client.cinder.keyring /etc/kolla/config/cinder/cinder-backup/
sudo cp /tmp/ceph.client.nova.keyring /etc/kolla/config/nova/

rm -f /tmp/ceph.conf.clean /tmp/ceph.client.*.keyring

echo "Fixing ownership/permissions (readable by Ansible user)..."
sudo chown -R "$USER":"$USER" /etc/kolla/config/
chmod 644 /etc/kolla/config/*/ceph.conf
chmod 600 /etc/kolla/config/glance/ceph.client.glance.keyring
chmod 600 /etc/kolla/config/nova/ceph.client.nova.keyring
chmod 600 /etc/kolla/config/cinder/cinder-volume/ceph.client.cinder.keyring
chmod 600 /etc/kolla/config/cinder/cinder-backup/ceph.client.cinder.keyring

echo ""
echo "✅ Done! Verifying (no tabs check)..."
if grep -rP '\t' /etc/kolla/config/*/ceph.conf; then
  echo "❌ Still has tabs!"
  exit 1
else
  echo "✅ No tabs found. Clean!"
fi

echo ""
echo "=== Final structure ==="
find /etc/kolla/config -type f -exec ls -la {} \;
