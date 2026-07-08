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

## Tóm tắt báo cáo đồ án

Repo này là sản phẩm của đồ án môn **NT533.Q12 - Hệ tính toán phân bố**
(GVHD: Lê Anh Tuấn), đề tài **"Triển khai hệ thống Private Cloud với
OpenStack High Availability"**, nhóm 7. Thời gian thực hiện: 15/10/2025 – 28/12/2025.

**Thành viên nhóm**:

| STT | Họ tên | MSSV | Ghi chú |
|---|---|---|---|
| 1 | Hoàng Xuân Đồng | 23520297 | Trưởng nhóm |
| 2 | Trần Thanh Hùng | 23520580 | Thành viên |
| 3 | Nguyễn Thái Bảo Châu | 23520173 | Thành viên |

**Mục tiêu**: thiết kế và triển khai hạ tầng Cloud-Native kết hợp
Infrastructure as a Service (OpenStack HA + Ceph) với Container as a
Service (Kubernetes/K3s), chứng minh tính khả thi của mô hình IaaS làm
nền cho CaaS.

**Kiến trúc tổng thể** (chi tiết hơn bảng ở trên):
- **Kết nối**: các thành viên không cùng lớp mạng LAN nên dùng **OpenVPN
  TAP (Layer 2)** làm backbone, bridge các node như cùng 1 segment vật lý.
- **Control Plane (HA)**: 3 controller — MariaDB Galera, RabbitMQ cluster,
  Memcached, HAProxy + Keepalived (VIP) đứng trước Keystone/Nova/Neutron/
  Glance/Cinder/Horizon.
- **Compute Plane**: 2 node chạy KVM (nova-compute) + Neutron agent, nhận
  lệnh qua RabbitMQ.
- **Storage Plane**: 3 node Ceph (MON/MGR/OSD), cấp block storage qua RBD
  cho Cinder/Glance/Nova.
- **Container Layer (CaaS)**: cụm K3s (1 master + 1 worker) chạy trên
  chính các instance OpenStack, minh họa lớp CaaS phía trên IaaS.

**Kịch bản kiểm thử & kết quả**:
1. **OpenStack core**: `openstack service/server/network/endpoint list` —
   toàn bộ dịch vụ lõi hoạt động tốt.
2. **HA failover**: tắt node controller đang giữ VIP → Keepalived chuyển
   VIP sang controller còn lại gần như ngay lập tức, Horizon/API không
   gián đoạn; khi node cũ quay lại, VIP trở về vị trí ban đầu.
3. **Ceph storage**: cluster ở `HEALTH_WARN` (do latency qua VPN hybrid,
   1/3 MON tạm down + cảnh báo dung lượng đĩa) nhưng toàn bộ PG vẫn
   `active+clean`; tạo volume Cinder từ Ceph thành công (boot-from-volume
   hoạt động ổn định).
4. **Kubernetes (K3s)**: worker join thành công vào master, cả 2 node
   `Ready`.
5. **Cloud-native**: deploy Nginx trên K3s, expose qua NodePort, mở
   Security Group tương ứng trên Horizon, truy cập được từ Internet/LAN
   ngoài.
6. **Phân quyền**: tạo user/project mới qua Horizon, đăng nhập và thao
   tác tài nguyên (security group, keypair, network, instance) bằng tài
   khoản non-admin thành công.

**Kết quả đạt được**: triển khai hoàn toàn tự động hóa qua Kolla-Ansible,
HA control-plane hoạt động đúng thiết kế (failover VIP không gián đoạn
dịch vụ), tích hợp Ceph RBD ổn định, vận hành được K3s trên nền OpenStack,
quy hoạch mạng tách biệt rõ ràng (management/tunnel/external).

**Hạn chế**: chưa stress-test với quy mô lớn (>50 instance) do giới hạn
phần cứng; nested virtualization (K3s trong VM OpenStack) làm tăng
latency mạng; chưa có giám sát tập trung (Prometheus/Grafana) cho
Ceph/RabbitMQ.

**Hướng phát triển**: Ceph cache tiering (SSD write-back), auto-scaling
Kubernetes worker qua Heat/Magnum, WAF + TLS cho endpoint public, pipeline
CI/CD (Jenkins/GitLab CI), và mở rộng HA sang cả Ceph/Compute plane.


