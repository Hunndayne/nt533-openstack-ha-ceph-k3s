#!/bin/bash
# Fix time synchronization trên toàn bộ nodes.
# Cần thiết vì apt/Docker install sẽ fail nếu Release file bị coi là
# "not valid yet" do đồng hồ hệ thống lệch.
set -euo pipefail

HOSTS=(controller-01 controller-02 controller-03 compute-01 compute-02 ceph-01 ceph-02 ceph-03)

echo "Fixing time synchronization on all nodes..."
for host in "${HOSTS[@]}"; do
  echo ""
  echo "=== $host ==="
  ssh "user@${host}" '
    sudo systemctl stop systemd-timesyncd 2>/dev/null || true
    sudo systemctl restart chrony
    sleep 2
    sudo chronyc makestep
    sudo hwclock --systohc
    echo "Time now: $(date)"
  '
done

echo ""
echo "=== All nodes time check ==="
for host in "${HOSTS[@]}"; do
  t=$(ssh "user@${host}" 'date +"%Y-%m-%d %H:%M:%S"')
  echo "$host: $t"
done
