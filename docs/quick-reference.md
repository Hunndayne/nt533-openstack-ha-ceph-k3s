# OpenStack Deployment Quick Reference

## 🚀 Quick Start Commands

### Initial Setup
```bash
# Install Kolla-Ansible
python3 -m venv ~/kolla-venv
source ~/kolla-venv/bin/activate
pip install -U pip
pip install 'ansible>=8,<10'
pip install git+https://opendev.org/openstack/kolla-ansible@stable/2025.1

# Setup configs
sudo mkdir -p /etc/kolla
sudo chown $USER:$USER /etc/kolla
cp -r ~/kolla-venv/share/kolla-ansible/etc_examples/kolla/* /etc/kolla/
cp ~/kolla-venv/share/kolla-ansible/ansible/inventory/multinode /etc/kolla/

# Generate passwords
kolla-genpwd
```

### Deployment
```bash
source ~/kolla-venv/bin/activate

# Bootstrap
kolla-ansible -i /etc/kolla/multinode bootstrap-servers

# Prechecks
kolla-ansible -i /etc/kolla/multinode prechecks

# Deploy
kolla-ansible -i /etc/kolla/multinode deploy

# Post-deploy
kolla-ansible -i /etc/kolla/multinode post-deploy
```

---

## 🔧 Troubleshooting Quick Fixes

### Nova Keyring Not Found
```bash
sudo mkdir -p /etc/kolla/config/nova
scp user@ceph-01:/etc/ceph/ceph.{conf,client.nova.keyring,client.cinder.keyring} /tmp/
sudo mv /tmp/ceph.* /etc/kolla/config/nova/
sudo chmod 644 /etc/kolla/config/nova/ceph.conf
sudo chmod 600 /etc/kolla/config/nova/*.keyring
kolla-ansible -i /etc/kolla/multinode deploy
```

### OVS Captured Management Interface
```bash
# Via console:
sudo ovs-vsctl del-port br-ex ens18
sudo ip addr add 192.168.1.X/24 dev ens18
sudo ip link set ens18 up
sudo ip route add default via 192.168.1.1

# Update multinode inventory:
compute-01 network_interface=ens18 neutron_external_interface=dummy0
```

### Out of Memory
```bash
# Add swap on all nodes
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo "/swapfile none swap sw 0 0" | sudo tee -a /etc/fstab
```

### Disk Full (Proxmox)
```bash
# Clean logs
journalctl --vacuum-size=50M
apt clean

# Extend LVM
lvextend -L +10G /dev/pve/root
resize2fs /dev/pve/root

# Fix corruption
fsck -fy /dev/mapper/pve-root
reboot
```

---

## 📋 Verification Commands

### After Deployment
```bash
source /etc/kolla/admin-openrc.sh

# Check all services
openstack service list
openstack compute service list
openstack network agent list
openstack volume service list

# Check Horizon password
grep keystone_admin_password /etc/kolla/passwords.yml
```

### Container Status
```bash
# All nodes
docker ps

# Stopped containers
docker ps -a | grep -v Up

# Restart container
docker restart <container_name>

# View logs
docker logs <container_name>
docker logs --tail 50 <container_name>
```

---

## 🌐 Network Configuration

### Create Provider Network
```bash
openstack network create --external \
  --provider-physical-network physnet1 \
  --provider-network-type flat \
  external-net

openstack subnet create --network external-net \
  --subnet-range 192.168.1.0/24 \
  --gateway 192.168.1.1 \
  --allocation-pool start=192.168.1.100,end=192.168.1.150 \
  external-subnet
```

### Create Private Network
```bash
openstack network create demo-net
openstack subnet create --network demo-net \
  --subnet-range 10.0.0.0/24 \
  --dns-nameserver 8.8.8.8 \
  demo-subnet

openstack router create demo-router
openstack router set --external-gateway external-net demo-router
openstack router add subnet demo-router demo-subnet
```

### Security Groups
```bash
openstack security group rule create --proto icmp default
openstack security group rule create --proto tcp --dst-port 22 default
```

---

## 🖼️ Image & Instance Management

### Upload Image
```bash
wget http://download.cirros-cloud.net/0.6.2/cirros-0.6.2-x86_64-disk.img

openstack image create "cirros" \
  --file cirros-0.6.2-x86_64-disk.img \
  --disk-format qcow2 \
  --container-format bare \
  --public
```

### Create Flavor
```bash
openstack flavor create --ram 512 --disk 1 --vcpus 1 m1.tiny
openstack flavor create --ram 2048 --disk 20 --vcpus 1 m1.small
openstack flavor create --ram 4096 --disk 40 --vcpus 2 m1.medium
```

### Launch Instance
```bash
openstack server create \
  --flavor m1.tiny \
  --image cirros \
  --network demo-net \
  --key-name mykey \
  test-vm

# Assign floating IP
openstack floating ip create external-net
openstack server add floating ip test-vm <FLOATING_IP>

# Console access
openstack console url show test-vm
```

---

## 💾 Ceph Commands

### Check Cluster Health
```bash
ssh user@ceph-01 'sudo ceph -s'
ssh user@ceph-01 'sudo ceph health detail'
```

### Pool Management
```bash
# List pools
sudo ceph osd pool ls

# Pool stats
sudo ceph osd pool stats

# Create pool
sudo ceph osd pool create <pool_name> 64 64
```

### RBD Management
```bash
# List images
sudo rbd ls <pool_name>

# Image info
sudo rbd info <pool_name>/<image_name>

# Snapshots
sudo rbd snap ls <pool_name>/<image_name>
```

---

## 🔄 Maintenance Commands

### Reconfigure Services
```bash
kolla-ansible -i /etc/kolla/multinode reconfigure
kolla-ansible -i /etc/kolla/multinode reconfigure --tags nova
```

### Restart Services
```bash
# Restart all on one node
kolla-ansible -i /etc/kolla/multinode deploy --limit controller-01

# Restart specific service
docker restart nova_compute
docker restart neutron_openvswitch_agent
```

### Update Images
```bash
kolla-ansible -i /etc/kolla/multinode pull
```

### Backup
```bash
# Config backup
sudo tar czf kolla-config-$(date +%Y%m%d).tar.gz /etc/kolla/

# Database backup
docker exec mariadb mysqldump -u root -p<password> --all-databases > openstack-backup.sql
```

---

## 📊 Monitoring

### Container Resources
```bash
docker stats
docker stats --no-stream
```

### OpenStack Resources
```bash
openstack hypervisor list
openstack hypervisor show <hypervisor>
openstack usage list
openstack server list --all-projects
```

### Logs
```bash
# Container logs
docker logs nova_compute | tail -100

# Kolla logs directory
ls -la /var/log/kolla/

# Specific service
tail -f /var/log/kolla/nova/nova-compute.log
```

---

## 🛠️ Useful Debugging

### Network Debugging
```bash
# OVS bridges
ovs-vsctl show

# Network namespaces
ip netns list
ip netns exec qrouter-<id> ip addr
ip netns exec qrouter-<id> ping 8.8.8.8

# Port status
ovs-ofctl dump-flows br-int
```

### Nova Debugging
```bash
# On compute node
docker exec -it nova_compute bash
ps aux | grep nova
nova-manage --version

# Check libvirt
docker exec -it nova_libvirt bash
virsh list --all
```

### Database Access
```bash
docker exec -it mariadb bash
mysql -u root -p<password>
show databases;
use nova;
show tables;
```

---

## 🚨 Emergency Procedures

### Stop All Services
```bash
kolla-ansible -i /etc/kolla/multinode stop
```

### Start All Services
```bash
kolla-ansible -i /etc/kolla/multinode deploy
```

### Rebuild Specific Node
```bash
# Destroy containers on node
kolla-ansible -i /etc/kolla/multinode destroy --limit compute-01 --yes-i-really-really-mean-it

# Redeploy
kolla-ansible -i /etc/kolla/multinode bootstrap-servers --limit compute-01
kolla-ansible -i /etc/kolla/multinode deploy --limit compute-01
```

### Database Recovery
```bash
# Stop all services accessing DB
kolla-ansible -i /etc/kolla/multinode stop

# Backup current DB
docker exec mariadb mysqldump -u root -p<password> --all-databases > emergency-backup.sql

# Restore from backup
docker exec -i mariadb mysql -u root -p<password> < openstack-backup.sql

# Restart services
kolla-ansible -i /etc/kolla/multinode deploy
```

---

## 📝 Configuration Files

### Key Files Location
```
/etc/kolla/
├── globals.yml              # Main config
├── passwords.yml            # All passwords
├── multinode               # Inventory
├── admin-openrc.sh         # Admin credentials
└── config/
    └── nova/
        ├── ceph.conf
        └── ceph.client.*.keyring
```

### Important Paths
```
Docker volumes:     /var/lib/docker/volumes/
Kolla logs:         /var/log/kolla/
Container configs:  /etc/kolla/<service>/
```

---

## 🎯 Common Issues & Solutions

| Issue | Quick Fix |
|-------|-----------|
| Service won't start | `docker logs <container>` then `docker restart <container>` |
| Can't SSH to node | Check VPN, check firewall, check network config |
| Disk full | Clean logs, extend LVM, check for large files |
| MariaDB won't bootstrap | Start mariadb on controller-01, then redeploy |
| Ceph unhealthy | Check OSD status, check network, restart OSDs |
| VM won't launch | Check nova-compute logs, check Ceph connectivity |
| Network not working | Check OVS, check neutron agents, check security groups |
| Horizon unreachable | Check HAProxy, check VIP, check horizon container |

---

## 🔗 Quick URLs

- **Horizon Dashboard**: http://192.168.1.200
- **Grafana** (if enabled): http://192.168.1.200:3000
- **API Endpoint**: http://192.168.1.200:5000/v3

---

## 📞 Get Help

### Check Status
```bash
openstack --version
kolla-ansible --version
docker --version
ceph --version
```

### Collect Debug Info
```bash
# System info
uname -a
cat /etc/os-release

# Services status
systemctl status docker
docker ps -a

# Disk usage
df -h
du -sh /var/lib/docker

# Network
ip addr
ip route
ping 8.8.8.8
```

---

**Quick Reference Version:** 1.0
**For:** OpenStack 2025.1 Deployment
**Last Updated:** December 2025
