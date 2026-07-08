# OpenStack 2025.1 Multinode HA Deployment (Kolla-Ansible)

Repo lưu lại toàn bộ config, scripts, và tài liệu troubleshooting cho quá trình
deploy OpenStack 2025.1 HA trên hạ tầng hybrid LAN + VPN, dùng Kolla-Ansible
(dev version 20.3.1.dev4) + Ceph backend.

## Kiến trúc cụm

| Node | Role | Management IP/Interface | External Interface |
|---|---|---|---|
| controller-01 | Controller | 192.168.1.42 (ens18) | ens19 (physical, no IP) |
| controller-02 | Controller | 192.168.1.43 (ens18) | ens19 (physical, no IP) |
| controller-03 | Controller (VPN) | 192.168.1.220 (tap0) | eth1 (dummy) |
| compute-01 | Compute | 192.168.1.47 (ens18) | - |
| compute-02 | Compute (VPN) | 192.168.1.222 (tap0) | - |
| ceph-01/02 | Ceph Storage | ens18 | - |
| ceph-03 | Ceph Storage (VPN) | tap0 | - |

- **VIP**: 192.168.1.200 (HAProxy + Keepalived)
- **Ceph FSID**: `b4bd4b26-d2b5-11f0-bc2c-bc2411149b90`
- **Ceph pools**: images, volumes, vms
- **MTU**: 1450 (VPN overhead)

## Nguyên tắc kiến trúc quan trọng

⚠️ **KHÔNG BAO GIỜ** dùng chung 1 interface cho cả management (SSH/Ansible) và
`neutron_external_interface`. Open vSwitch sẽ chiếm quyền điều khiển interface
đó khi tạo bridge `br-ex`, xóa mất IP configuration của OS → mất SSH.

**Giải pháp**: Tách biệt interface (xem `docs/network-architecture.md`):
- Controller-01/02 (LAN): thêm NIC vật lý thứ 2 (`ens19`, không gán IP) làm external.
- Controller-03 (VPN, chỉ có 1 NIC dùng được): tạo dummy interface (`eth1`) làm external.

## Cấu trúc repo

```
.
├── README.md
├── docs/
│   ├── network-architecture.md    # Chi tiết giải pháp tách interface
│   ├── troubleshooting.md         # Toàn bộ lỗi đã gặp + cách fix (log chính)
│   ├── deployment-tutorial.md     # Tutorial tổng quát, đầy đủ từ đầu đến cuối
│   ├── quick-reference.md         # Cheat sheet lệnh hay dùng (kolla-ansible, docker, ceph...)
│   ├── rebuild-10gb-guide.md      # Biến thể deploy tối ưu cho node RAM thấp (10GB)
│   ├── swap-setup.md              # Hướng dẫn bật SWAP trên toàn cụm
│   └── swap-quick-reference.md    # Cheat sheet nhanh cho SWAP
├── config/
│   ├── multinode                  # Ansible inventory (đã sanitize)
│   ├── globals.yml                # Các setting quan trọng cần thêm vào /etc/kolla/globals.yml
│   ├── globals-optimized-10gb.yml # Biến thể globals.yml cho node 10GB RAM (tắt Heat/Magnum)
│   └── kolla-config/              # Cấu trúc /etc/kolla/config/ cho Ceph
│       ├── glance/
│       ├── cinder/
│       └── nova/
└── scripts/
    ├── install-docker-all.sh      # Cài Docker trên toàn cụm
    ├── fix-time-all.sh            # Fix NTP/chrony sync
    ├── setup-kolla-ceph-config.sh # Copy Ceph keyrings vào Kolla config dir
    ├── deploy-with-logging.sh     # Deploy + ghi log ra file
    ├── check-deployment-status.sh # Health check nhanh toàn cụm (SSH, keyring, Ceph, VIP)
    ├── fix-compute-ceph.sh        # Copy Ceph keyring còn thiếu sang compute nodes
    ├── enable-swap-all-nodes.sh   # Bật SWAP trên toàn bộ nodes qua SSH
    └── enable-swap-single.sh      # Bật SWAP trên 1 node (chạy trực tiếp)
```

## Quy trình deploy (tóm tắt thứ tự đã làm)

1. Chuẩn bị hạ tầng: hostnames, /etc/hosts, SSH key, sudo NOPASSWD, chrony NTP
   → `scripts/fix-time-all.sh`
2. Deploy Ceph cluster (3 MON/MGR/OSD) → HEALTH_OK
3. Cài Kolla-Ansible trong venv, generate passwords
4. Cài Docker trên toàn bộ nodes → `scripts/install-docker-all.sh`
5. Tách network interface (xem `docs/network-architecture.md`)
6. Cập nhật `config/multinode` với đúng interface/group cho từng node
7. Copy Ceph keyrings vào `/etc/kolla/config/` → `scripts/setup-kolla-ceph-config.sh`
8. `kolla-ansible bootstrap-servers -i multinode`
9. `kolla-ansible prechecks -i multinode` (xem các lỗi thường gặp trong troubleshooting.md)
10. `kolla-ansible deploy -i multinode` → dùng `scripts/deploy-with-logging.sh` để lưu log

## Trạng thái hiện tại

Deploy đã chạy đến bước cuối nhưng `exited 2` với:
- controller-03: 8 failed tasks (cần điều tra ưu tiên)
- controller-01/02/compute-01/02: 1 failed task mỗi node
- ceph nodes: OK toàn bộ

→ Xem `docs/troubleshooting.md` mục "Deploy thất bại lần cuối" để biết bước điều tra tiếp theo.
