# Kiến trúc mạng: Tách biệt Management vs External Interface

## Vấn đề gốc

**Triệu chứng**: Sau khi `kolla-ansible deploy`, controller mất hoàn toàn kết nối
mạng (Destination Host Unreachable), không ping được gateway, mất SSH.

**Nguyên nhân**: File cấu hình cũ gán cùng một card `ens18` cho cả:
- `network_interface` (quản lý/SSH/Ansible)
- `neutron_external_interface` (đường ra Internet cho VM OpenStack)

Khi deploy, Open vSwitch (OVS) chiếm quyền điều khiển `ens18` để đưa vào bridge
ảo `br-ex`, xóa mất cấu hình IP của hệ điều hành host → mất toàn bộ kết nối.

## Giải pháp: Dedicated Interface Separation

### A. Node Local (Controller-01, 02) — có sẵn 2 NIC vật lý

- **Management**: `ens18` — giữ nguyên IP tĩnh, dùng cho SSH/Ansible/API.
- **External**: `ens19` — NIC vật lý thứ 2, **không gán IP** (`dhcp4: no`,
  `link-local: []`). Chỉ đóng vai trò "ống dẫn" vật lý để OVS đưa vào `br-ex`.

Netplan bổ sung (ens19):
```yaml
network:
  version: 2
  ethernets:
    ens19:
      dhcp4: no
      link-local: []
```

### B. Node Remote (Controller-03) — chỉ có 1 NIC dùng được (qua VPN)

- **Management**: `tap0` (VPN tunnel) — giữ nguyên, dùng cho SSH/Ansible/API.
- **External**: `eth1` — **dummy interface** (không phải NIC thật), chỉ để
  "đánh lừa" Kolla-Ansible cho quá trình deploy thành công mà không chạm vào `tap0`.

Tạo dummy interface:
```bash
sudo ip link add eth1 type dummy
sudo ip link set eth1 up
```

Persist qua netplan:
```yaml
network:
  version: 2
  ethernets:
    eth1:
      dhcp4: no
      link-local: []
```

> Lưu ý: VM trên node này sẽ ra Internet thông qua tunnel về Controller-01/02
> chứ không đi trực tiếp qua `eth1` (vì eth1 không phải NIC thật).

## Kết quả xác nhận (ifconfig)

**controller-01**:
```
ens18: inet 192.168.1.42/24   ← management, KHÔNG đổi
ens19: UP, không có inet      ← external, sẵn sàng cho OVS
```

**controller-02**:
```
ens18: inet 192.168.1.43/24   ← management, KHÔNG đổi
ens19: UP, không có inet      ← external, sẵn sàng cho OVS
```

**controller-03**:
```
tap0: inet 192.168.1.220/24   ← management (VPN), KHÔNG đổi
eth1: UP, NOARP, không có inet ← external dummy
ens33: inet 192.168.120.128/24 ← NIC local VMware, KHÔNG dùng cho Kolla
```

## Áp dụng vào Ansible inventory

Xem file `config/multinode` — mỗi node trong group `[control]` và `[network]`
có thêm biến `neutron_external_interface` trỏ đến interface riêng biệt (ens19
hoặc eth1), trong khi `network_interface`/`api_interface`/`tunnel_interface`/
`storage_interface` vẫn giữ nguyên interface quản lý (ens18/tap0).

## Quy trình xử lý khi bị mất mạng do lỗi cấu hình cũ

1. Console/VNC access vào node bị mất SSH (không dùng SSH được nữa).
2. Kiểm tra bridge/interface ảo Kolla đã tạo: `ip addr show`, tìm `br-ex`,
   `ovs-system`, `docker0` ở trạng thái bất thường.
3. Dừng OVS, xóa bridge lỗi:
   ```bash
   sudo systemctl stop openvswitch-switch
   sudo ovs-vsctl del-br br-ex
   sudo ip link delete ovs-system 2>/dev/null
   ```
4. Recreate netplan sạch cho interface quản lý, `sudo netplan apply`.
5. Nếu vẫn không fix được → `sudo reboot` (lưu ý: reboot đơn thuần **không**
   tự sửa được nếu netplan gốc bị OVS ghi đè vĩnh viễn — phải sửa lại file
   netplan trước khi reboot).
6. Xác nhận lại bằng `ping gateway`, `ssh` từ node khác trước khi retry deploy.
