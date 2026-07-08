# Troubleshooting Log — OpenStack Kolla-Ansible Deployment

Ghi lại theo đúng trình tự các lỗi đã gặp và cách xử lý, để tra cứu nhanh khi
gặp lại hoặc khi deploy lại từ đầu trên cụm khác.

---

## 1. Bootstrap: Docker connection failed trên hầu hết nodes

**Lỗi**: `docker.errors.DockerException: Error while fetching server API
version: ('Connection aborted.', FileNotFoundError(2, 'No such file or
directory'))`

**Nguyên nhân**: Docker chưa được cài trên các node (dev version Kolla có bug
thứ tự — cố dùng Docker trước khi cài).

**Fix**: `scripts/install-docker-all.sh` — cài Docker qua `get.docker.com`,
start + enable service, add user vào group `docker`.

---

## 2. `apt update` báo Release file chưa valid (lệch giờ hệ thống)

**Lỗi**: `E: Release file ... is not valid yet (invalid for another 1d Xh...)`

**Nguyên nhân**: Đồng hồ hệ thống sai (Local time và RTC lệch nhau ~1 ngày),
`System clock synchronized: no`.

**Fix**: `scripts/fix-time-all.sh` — stop `systemd-timesyncd`, restart
`chrony`, force `chronyc makestep`, sync hardware clock.

⚠️ Đây là block-issue: mọi apt/Docker install đều fail cho đến khi giờ đúng.

---

## 3. Bootstrap prechecks: thiếu group `loadbalancer`

**Lỗi**: `Inventory's group loadbalancer does not exist... haproxy group was
renamed to loadbalancer in the Xena release.`

**Fix**: Thêm vào `multinode`:
```ini
[loadbalancer:children]
network
```

---

## 4. Prechecks: thiếu collection `ansible.utils`

**Lỗi**: `Could not load "ansible.utils.ipaddr": unable to locate collection
ansible.utils`

**Fix**:
```bash
ansible-galaxy collection install ansible.utils ansible.posix \
  community.general community.docker
```

⚠️ Nếu gặp lỗi `galaxy.yml ... missing mandatory keys: readme` do collection
`openstack.kolla` được symlink thủ công trước đó → xóa nó đi:
```bash
rm -rf ~/.ansible/collections/ansible_collections/openstack/
```
(Kolla-Ansible dev version không cần collection này vì roles được include trực tiếp.)

---

## 5. Prechecks: Cinder Ceph backend cần Redis/Etcd

**Lỗi**: `Please enable redis or etcd when using Cinder Ceph backend`

**Fix**: Thêm vào `globals.yml`:
```yaml
enable_redis: "yes"
```

---

## 6. Prechecks: thiếu `cinder_cluster_name` cho HA

**Lỗi**: `Multiple cinder-volume instances detected but cinder_cluster_name is
not set`

**Fix**: Thêm vào `globals.yml`:
```yaml
cinder_cluster_name: "ceph"
```

---

## 7. Prechecks: thiếu inventory groups cho Nova/Neutron

**Lỗi** (lặp lại nhiều lần với các service khác nhau):
```
Ansible inventory does not contain the expected group nova-metadata ...
Ansible inventory does not contain the expected group nova-super-conductor ...
Ansible inventory does not contain the expected group nova-spicehtml5proxy ...
Ansible inventory does not contain the expected group nova-serialproxy ...
Ansible inventory does not contain the expected group nova-compute-ironic ...
'dict object' has no attribute 'neutron-ovn-metadata-agent'
```

**Fix**: Thêm toàn bộ empty/children groups còn thiếu vào `multinode` — xem
danh sách đầy đủ trong `config/multinode` (phần cuối file, các group
optional/disabled services vẫn cần khai báo dù rỗng).

---

## 8. Deploy: Glance không tìm thấy Ceph keyring

**Lỗi**: `Could not find or access '/etc/kolla/config/glance/
ceph.client.glance.keyring' on the Ansible Controller.`

**Nguyên nhân**: Kolla-Ansible expect file config Ceph nằm sẵn tại
`/etc/kolla/config/<service>/` trên **Ansible Controller** (controller-01),
không phải chỉ ở `/etc/ceph/` trên các node.

**Fix**: `scripts/setup-kolla-ceph-config.sh` — copy `ceph.conf` +
`ceph.client.{glance,cinder,nova}.keyring` từ ceph-01 vào đúng cấu trúc thư
mục `/etc/kolla/config/{glance,cinder/cinder-volume,cinder/cinder-backup,nova}/`.

---

## 9. Deploy: `ceph.conf` có TAB characters → oslo.config parse lỗi

**Lỗi**: `oslo_config.iniparser.ParseError: at line 3, Unexpected continuation
line: '\tfsid = ...'`

**Nguyên nhân**: File `ceph.conf` gốc dùng TAB để indent, nhưng OpenStack's
`oslo.config` (INI parser) không chấp nhận TAB trong file INI.

**Fix**: Recreate `ceph.conf` sạch, dùng space thay vì tab (hoặc
`sed -i 's/\t/    /g' ceph.conf`).

---

## 10. Deploy: Permission denied khi đọc keyring

**Lỗi**: `[Errno 13] Permission denied: '/etc/kolla/config/glance/
ceph.client.glance.keyring'`

**Nguyên nhân**: File keyring có owner/permission (600, root) mà Ansible user
chạy deploy không đọc được.

**Fix**:
```bash
sudo chown -R $USER:$USER /etc/kolla/config/
chmod 644 /etc/kolla/config/*/ceph.conf
chmod 600 /etc/kolla/config/*/ceph.client.*.keyring
chmod 600 /etc/kolla/config/cinder/*/ceph.client.*.keyring
```

---

## 11. NGHIÊM TRỌNG — Mất SSH/network hoàn toàn sau khi deploy chạm loadbalancer

**Lỗi**: `controller-02: UNREACHABLE!`, sau đó cả `controller-01` cũng mất SSH.
Console cho thấy `ping 192.168.1.1` → 100% packet loss dù `ens18` vẫn UP và
còn IP.

**Nguyên nhân gốc**: Interface conflict — `network_interface` và
`neutron_external_interface` cùng trỏ vào `ens18`. Khi OVS tạo `br-ex`, host
routing bị phá vỡ dù interface báo UP.

**Fix triệt để**: Xem `docs/network-architecture.md` — tách hẳn interface
external (ens19 vật lý cho node local, dummy eth1 cho node VPN). Đơn thuần
`reboot` **không** đủ để fix nếu netplan gốc đã bị OVS ghi đè.

**Bài học**: Luôn deploy trong `screen`/`tmux` session, và **không bao giờ**
share interface giữa management và Neutron external trong bất kỳ deploy nào
sau này.

---

## 12. Deploy: thiếu collection `containers.podman`

**Lỗi**: `ERROR! couldn't resolve module/action
'containers.podman.podman_image_info'`

**Fix**:
```bash
ansible-galaxy collection install containers.podman
```

---

## 13. Deploy thất bại lần cuối (đang điều tra)

**Kết quả PLAY RECAP**:
```
ceph-01/02/03     : ok=17  failed=0   ✅
compute-01        : failed=1
compute-02        : failed=1
controller-01     : failed=1
controller-02     : failed=1
controller-03     : failed=8   ← đáng chú ý nhất
localhost         : ok=3   failed=0
Kolla Ansible playbook(s) .../site.yml exited 2
```

**Các warning không nghiêm trọng** (services optional không có host nào được
gán — bình thường vì cụm không dùng các service này):
octavia, zun, blazar, masakari, venus, skyline...

**Bước điều tra tiếp theo**:
1. Deploy lại với output ghi ra file: `scripts/deploy-with-logging.sh`
2. Tìm dòng `fatal:` đầu tiên trong log — đặc biệt ưu tiên các task fail trên
   `controller-03` (8 lỗi, nhiều khả năng liên quan tới `eth1` dummy interface
   hoặc `tap0` MTU/VPN).
3. Kiểm tra riêng từng container fail:
   ```bash
   docker ps -a --filter "status=exited" --format "{{.Names}}: {{.Status}}"
   docker logs --tail 100 <container_name>
   ```
4. Kiểm tra disk space trên các node — tại thời điểm audit, controller-01 đã
   ở mức 87% (`/dev/mapper/ubuntu--vg-ubuntu--lv 19G, used 16G`), cần theo dõi
   để tránh fail giữa chừng do hết dung lượng khi pull/build container images.

---

## Ghi chú chung / Bài học rút ra

- **Wildcard không expand qua remote sudo**: `ssh host 'sudo mv /tmp/*.keyring
  /etc/ceph/'` sẽ fail — phải liệt kê từng file hoặc dùng loop.
- **Dev version Kolla-Ansible (20.3.1.dev4) không ổn định**: nhiều breaking
  changes so với stable (đổi tên module path, thiếu file `bootstrap-servers.yml`,
  role `baremetal` không tồn tại — phải tạo symlink). Cân nhắc dùng
  `pip install 'kolla-ansible==19.0.0'` cho môi trường production.
- **Luôn deploy trong `screen`/`tmux`**: để không mất tiến trình nếu SSH rớt,
  và có thể `screen -r` lại để xem tiếp tình trạng.
- **Luôn backup trước khi deploy**: `globals.yml`, `multinode`,
  `/etc/kolla/config/`, và `netplan` config của toàn bộ nodes.
