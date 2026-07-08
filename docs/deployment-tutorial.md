# OpenStack 2025.1 (Epoxy) Multinode HA Deployment Tutorial

## 📋 Table of Contents

1. [Overview](#overview)
2. [Architecture](#architecture)
3. [Prerequisites](#prerequisites)
4. [Infrastructure Setup](#infrastructure-setup)
5. [Network Configuration](#network-configuration)
6. [Kolla-Ansible Installation](#kolla-ansible-installation)
7. [OpenStack Deployment](#openstack-deployment)
8. [Troubleshooting Common Issues](#troubleshooting-common-issues)
9. [Verification & Testing](#verification--testing)
10. [Post-Deployment Tasks](#post-deployment-tasks)
11. [Maintenance & Operations](#maintenance--operations)

---

## Overview

### What We're Building

A production-ready OpenStack cloud with:
- **High Availability**: 3 controller nodes with HAProxy + Keepalived
- **Distributed Storage**: 3-node Ceph cluster for block, object, and image storage
- **Compute Resources**: 2 compute nodes for running VMs
- **Hybrid Infrastructure**: Mix of Proxmox and VMware hosts connected via OpenVPN

### Technologies Used

- **OpenStack**: 2025.1 (Epoxy release)
- **Deployment Tool**: Kolla-Ansible 20.3.1
- **Operating System**: Ubuntu 24.04 LTS (Noble)
- **Storage Backend**: Ceph Squid
- **Container Runtime**: Docker
- **Networking**: Open vSwitch with VLAN support
- **Load Balancing**: HAProxy with Keepalived VIP

---

## Architecture

### Infrastructure Topology

```
┌─────────────────────────────────────────────────────────────┐
│                    HYBRID INFRASTRUCTURE                     │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │ Proxmox i5   │  │ Proxmox i3   │  │ VMware i7    │      │
│  │ (LAN)        │  │ (LAN)        │  │ (Remote)     │      │
│  └──────────────┘  └──────────────┘  └──────────────┘      │
│         │                │                  │               │
│         └────────────────┴──────────────────┘               │
│                          │                                  │
│                   ┌──────┴──────┐                          │
│                   │  OpenVPN    │                          │
│                   │  Bridge     │                          │
│                   └─────────────┘                          │
│                          │                                  │
└──────────────────────────┼──────────────────────────────────┘
                           │
           ┌───────────────┴───────────────┐
           │                               │
    ┌──────▼──────┐              ┌────────▼────────┐
    │ LAN Network │              │ VPN Network     │
    │ 192.168.1.x │              │ 10.8.0.x        │
    └─────────────┘              └─────────────────┘
```

### Node Distribution

**Proxmox i5 Host (LAN - 192.168.1.x):**
- controller-01: 192.168.1.42 (8 vCPU, 16GB RAM, 80GB disk)
- compute-01: 192.168.1.47 (8 vCPU, 16GB RAM, 100GB disk)
- ceph-02: 192.168.1.46 (4 vCPU, 8GB RAM, 50GB + 100GB OSD)

**Proxmox i3 Host (LAN - 192.168.1.x):**
- controller-02: 192.168.1.43 (8 vCPU, 16GB RAM, 80GB disk)
- ceph-01: 192.168.1.44 (4 vCPU, 8GB RAM, 50GB + 100GB OSD)

**VMware i7 Host (Remote - via VPN tap0):**
- controller-03: 192.168.1.220 (8 vCPU, 16GB RAM, 80GB disk)
- compute-02: 192.168.1.222 (8 vCPU, 16GB RAM, 100GB disk)
- ceph-03: 192.168.1.221 (4 vCPU, 8GB RAM, 50GB + 100GB OSD)

### Network Architecture

```
                    ┌─────────────────────┐
                    │   Virtual IP (VIP)  │
                    │   192.168.1.200     │
                    └──────────┬──────────┘
                               │
            ┌──────────────────┼──────────────────┐
            │                  │                  │
    ┌───────▼────────┐ ┌──────▼───────┐ ┌───────▼────────┐
    │ controller-01  │ │controller-02 │ │ controller-03  │
    │   HAProxy      │ │   HAProxy    │ │   HAProxy      │
    │   Keepalived   │ │   Keepalived │ │   Keepalived   │
    └────────────────┘ └──────────────┘ └────────────────┘
            │                  │                  │
            └──────────────────┼──────────────────┘
                               │
                    ┌──────────┴──────────┐
                    │  OpenStack Services │
                    │  - Keystone         │
                    │  - Glance           │
                    │  - Nova             │
                    │  - Neutron          │
                    │  - Cinder           │
                    │  - Horizon          │
                    └─────────────────────┘
```

### Storage Architecture

```
┌───────────────────────────────────────────────────────┐
│              Ceph Cluster (3 nodes)                   │
├───────────────────────────────────────────────────────┤
│                                                        │
│  ┌──────────┐    ┌──────────┐    ┌──────────┐       │
│  │ ceph-01  │    │ ceph-02  │    │ ceph-03  │       │
│  │  + OSD   │    │  + OSD   │    │  + OSD   │       │
│  │  + MON   │    │  + MON   │    │  + MON   │       │
│  │  + MGR   │    │  + MGR   │    │  + MGR   │       │
│  └────┬─────┘    └────┬─────┘    └────┬─────┘       │
│       │               │               │              │
│       └───────────────┴───────────────┘              │
│                       │                              │
│            ┌──────────┴──────────┐                  │
│            │   Ceph Pools        │                  │
│            │  - images (Glance)  │                  │
│            │  - volumes (Cinder) │                  │
│            │  - vms (Nova)       │                  │
│            └─────────────────────┘                  │
└───────────────────────────────────────────────────────┘
```

---

## Prerequisites

### Hardware Requirements

**Minimum per node:**
- Controllers: 8 vCPU, 16GB RAM, 80GB disk
- Compute: 8 vCPU, 16GB RAM, 100GB disk
- Ceph: 4 vCPU, 8GB RAM, 50GB system + 100GB OSD disk

**Total cluster:**
- 36 vCPU total (across all nodes)
- 80GB RAM total
- 730GB storage total

### Software Requirements

- Ubuntu 24.04 LTS (Noble) on all nodes
- Python 3.11+
- Docker 24.0+
- Network connectivity between all nodes
- Internet access for package downloads

### Network Requirements

- At least 1 network interface per node
- Management network: 192.168.1.0/24
- Optional: Separate storage network (recommended)
- OpenVPN for hybrid infrastructure (if needed)

---

## Infrastructure Setup

### Step 1: Prepare Virtual Machines

**On Proxmox/VMware:**

1. Create VMs with specifications from Architecture section
2. Install Ubuntu 24.04 LTS
3. Configure static IP addresses
4. Set hostnames

```bash
# On each node
sudo hostnamectl set-hostname <node-name>

# Example:
sudo hostnamectl set-hostname controller-01
```

### Step 2: Configure Network Interfaces

**Example for LAN nodes (ens18):**

```bash
# /etc/netplan/00-installer-config.yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    ens18:
      addresses:
        - 192.168.1.42/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 8.8.4.4
```

**For VPN nodes (tap0):**

```bash
# /etc/netplan/01-tap0.yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    tap0:
      addresses:
        - 192.168.1.220/24
      routes:
        - to: default
          via: 192.168.1.1
      nameservers:
        addresses:
          - 8.8.8.8
```

Apply configuration:
```bash
sudo netplan apply
```

### Step 3: Configure Hosts File

**On all nodes:**

```bash
sudo tee -a /etc/hosts << 'EOF'
# OpenStack Controllers
192.168.1.42    controller-01
192.168.1.43    controller-02
192.168.1.220   controller-03

# OpenStack Compute
192.168.1.47    compute-01
192.168.1.222   compute-02

# Ceph Storage
192.168.1.44    ceph-01
192.168.1.46    ceph-02
192.168.1.221   ceph-03

# Virtual IP
192.168.1.200   openstack-vip
EOF
```

### Step 4: Setup SSH Keys

**On controller-01 (deploy node):**

```bash
# Generate SSH key
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa -N ""

# Copy to all nodes
for host in controller-{01..03} compute-{01..02} ceph-{01..03}; do
  ssh-copy-id user@$host
done

# Test connectivity
for host in controller-{01..03} compute-{01..02} ceph-{01..03}; do
  ssh user@$host 'hostname'
done
```

### Step 5: System Updates

**On all nodes:**

```bash
# Update system
sudo apt update && sudo apt upgrade -y

# Install basic tools
sudo apt install -y \
  python3-dev \
  python3-pip \
  python3-venv \
  git \
  vim \
  htop \
  net-tools \
  curl \
  wget

# Disable swap (required for Kubernetes/container workloads)
sudo swapoff -a
sudo sed -i '/ swap / s/^/#/' /etc/fstab

# Enable swap with lower priority (optional, helps with OOM)
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo "/swapfile none swap sw 0 0" | sudo tee -a /etc/fstab
```

### Step 6: Install Docker

**On all nodes:**

```bash
# Install Docker
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh

# Add user to docker group
sudo usermod -aG docker $USER

# Enable and start Docker
sudo systemctl enable docker
sudo systemctl start docker

# Verify
docker --version
sudo docker run hello-world
```

### Step 7: Configure NTP

**On all nodes:**

```bash
# Install chrony
sudo apt install -y chrony

# Start and enable
sudo systemctl enable chrony
sudo systemctl start chrony

# Verify time sync
chronyc tracking
```

---

## Network Configuration

### VPN Setup (For Hybrid Infrastructure)

**On VPN server:**

```bash
# Install OpenVPN
sudo apt install -y openvpn

# Generate server config
# (Detailed VPN setup omitted for brevity - use your VPN solution)

# Key points:
# - Use TAP mode (not TUN) for bridging
# - Bridge TAP interface with LAN
# - Ensure routing between sites
```

**On VPN clients (VMware nodes):**

```bash
# Install OpenVPN
sudo apt install -y openvpn

# Connect to VPN
sudo openvpn --config client.ovpn --daemon

# Verify connectivity
ping 192.168.1.42
```

### Network Interface Preparation

**On compute nodes - Create dummy interface for OVS:**

```bash
# Load dummy module
sudo modprobe dummy
echo "dummy" | sudo tee -a /etc/modules

# Create dummy0
sudo ip link add dummy0 type dummy
sudo ip link set dummy0 up

# Make persistent
sudo tee /etc/systemd/network/dummy0.netdev > /dev/null << 'EOF'
[NetDev]
Name=dummy0
Kind=dummy
EOF

sudo tee /etc/systemd/network/dummy0.network > /dev/null << 'EOF'
[Match]
Name=dummy0

[Network]
EOF

sudo systemctl restart systemd-networkd
```

---

## Kolla-Ansible Installation

### Step 1: Install Kolla-Ansible

**On controller-01 (deploy node):**

```bash
# Create virtual environment
python3 -m venv ~/kolla-venv
source ~/kolla-venv/bin/activate

# Upgrade pip
pip install -U pip

# Install Ansible and Kolla-Ansible
pip install 'ansible>=8,<10'
pip install git+https://opendev.org/openstack/kolla-ansible@stable/2025.1

# Install dependencies
pip install 'kolla-ansible[profiles]'

# Verify
kolla-ansible --version
# Should show: kolla-ansible 20.3.1
```

### Step 2: Copy Configuration Files

```bash
# Create Kolla config directory
sudo mkdir -p /etc/kolla
sudo chown $USER:$USER /etc/kolla

# Copy default configs
cp -r ~/kolla-venv/share/kolla-ansible/etc_examples/kolla/* /etc/kolla/
cp ~/kolla-venv/share/kolla-ansible/ansible/inventory/multinode /etc/kolla/
```

### Step 3: Generate Passwords

```bash
# Generate random passwords for all services
kolla-genpwd

# Passwords are stored in /etc/kolla/passwords.yml
# You can customize specific passwords if needed
```

### Step 4: Configure multinode Inventory

**Edit `/etc/kolla/multinode`:**

```ini
# Control nodes
[control]
controller-01 ansible_host=192.168.1.42 ansible_user=user
controller-02 ansible_host=192.168.1.43 ansible_user=user
controller-03 ansible_host=192.168.1.220 ansible_user=user

# Network nodes (same as control for converged setup)
[network:children]
control

# Compute nodes
[compute]
compute-01 ansible_host=192.168.1.47 ansible_user=user network_interface=ens18 neutron_external_interface=dummy0
compute-02 ansible_host=192.168.1.222 ansible_user=user network_interface=tap0 neutron_external_interface=dummy0

# Monitoring nodes (optional)
[monitoring:children]
control

# Storage nodes - Ceph
[storage]
ceph-01 ansible_host=192.168.1.44 ansible_user=user
ceph-02 ansible_host=192.168.1.46 ansible_user=user
ceph-03 ansible_host=192.168.1.221 ansible_user=user

# Deployment node
[deployment]
localhost ansible_connection=local

# Additional groups
[baremetal:children]
control
network
compute
storage
monitoring
```

### Step 5: Configure globals.yml

**Edit `/etc/kolla/globals.yml`:**

```yaml
---
# Kolla configuration

# OpenStack release
openstack_release: "2025.1"
kolla_base_distro: "ubuntu"
kolla_install_type: "source"

# Network configuration
network_interface: "ens18"
neutron_external_interface: "dummy0"
kolla_internal_vip_address: "192.168.1.200"

# Enable services
enable_haproxy: "yes"
enable_keepalived: "yes"

# Identity - Keystone
enable_keystone: "yes"

# Image - Glance
enable_glance: "yes"
glance_backend_ceph: "yes"
glance_backend_file: "no"

# Compute - Nova
enable_nova: "yes"
nova_backend_ceph: "yes"

# Networking - Neutron
enable_neutron: "yes"
enable_neutron_provider_networks: "yes"
neutron_plugin_agent: "openvswitch"

# Block Storage - Cinder
enable_cinder: "yes"
enable_cinder_backup: "no"
cinder_backend_ceph: "yes"
cinder_volume_group: "cinder-volumes"

# Dashboard - Horizon
enable_horizon: "yes"

# Orchestration - Heat
enable_heat: "yes"

# Ceph configuration
enable_ceph: "no"  # We manage Ceph externally
ceph_pool_pg_num: 64
ceph_pool_pgp_num: 64

# External Ceph
glance_ceph_user: "glance"
cinder_ceph_user: "cinder"
nova_ceph_user: "nova"
external_ceph_cephx_enabled: "yes"

# Docker configuration
docker_registry: "quay.io"
docker_namespace: "openstack.kolla"

# Logging
enable_central_logging: "no"
```

### Step 6: Configure Ceph Integration

**Create `/etc/kolla/config/nova/ceph.conf`:**

```bash
sudo mkdir -p /etc/kolla/config/nova

# Copy from Ceph cluster
scp user@ceph-01:/etc/ceph/ceph.conf /tmp/
sudo cp /tmp/ceph.conf /etc/kolla/config/nova/

# Copy keyrings
scp user@ceph-01:/etc/ceph/ceph.client.nova.keyring /tmp/
scp user@ceph-01:/etc/ceph/ceph.client.cinder.keyring /tmp/
scp user@ceph-01:/etc/ceph/ceph.client.glance.keyring /tmp/

sudo cp /tmp/ceph.client.*.keyring /etc/kolla/config/nova/
sudo chmod 644 /etc/kolla/config/nova/ceph.conf
sudo chmod 600 /etc/kolla/config/nova/*.keyring
```

---

## OpenStack Deployment

### Step 1: Bootstrap Servers

```bash
source ~/kolla-venv/bin/activate

# Bootstrap all nodes
kolla-ansible -i /etc/kolla/multinode bootstrap-servers

# This will:
# - Install Docker
# - Configure Docker registry
# - Set up log directories
# - Configure kernel parameters
```

### Step 2: Prechecks

```bash
# Run prechecks to validate configuration
kolla-ansible -i /etc/kolla/multinode prechecks

# Fix any errors before proceeding
# Common issues:
# - Network connectivity
# - Docker not running
# - Insufficient resources
```

### Step 3: Deploy Ceph (External)

**On ceph nodes - Install Ceph:**

```bash
# Add Ceph repository
sudo apt install -y cephadm

# Bootstrap Ceph cluster (on ceph-01)
sudo cephadm bootstrap \
  --mon-ip 192.168.1.44 \
  --cluster-network 192.168.1.0/24 \
  --ssh-user user

# Add other nodes
sudo ceph orch host add ceph-02 192.168.1.46
sudo ceph orch host add ceph-03 192.168.1.221

# Add OSDs (on each node)
sudo ceph orch daemon add osd ceph-01:/dev/sdb
sudo ceph orch daemon add osd ceph-02:/dev/sdb
sudo ceph orch daemon add osd ceph-03:/dev/sdb

# Create pools
sudo ceph osd pool create images 64
sudo ceph osd pool create volumes 64
sudo ceph osd pool create vms 64

# Create users
sudo ceph auth get-or-create client.glance \
  mon 'allow r' \
  osd 'allow class-read object_prefix rbd_children, allow rwx pool=images' \
  -o /etc/ceph/ceph.client.glance.keyring

sudo ceph auth get-or-create client.cinder \
  mon 'allow r' \
  osd 'allow class-read object_prefix rbd_children, allow rwx pool=volumes, allow rwx pool=vms' \
  -o /etc/ceph/ceph.client.cinder.keyring

sudo ceph auth get-or-create client.nova \
  mon 'allow r' \
  osd 'allow class-read object_prefix rbd_children, allow rwx pool=vms' \
  -o /etc/ceph/ceph.client.nova.keyring

# Verify cluster
sudo ceph -s
# Should show HEALTH_OK
```

### Step 4: Deploy OpenStack

```bash
source ~/kolla-venv/bin/activate

# Deploy OpenStack (takes 15-30 minutes)
kolla-ansible -i /etc/kolla/multinode deploy 2>&1 | tee ~/deploy.log

# Monitor progress
# You'll see various tasks executing across all nodes
```

**Expected output:**
```
PLAY RECAP *********************************************************************
ceph-01                    : ok=17   changed=0    unreachable=0    failed=0
ceph-02                    : ok=17   changed=0    unreachable=0    failed=0
ceph-03                    : ok=17   changed=0    unreachable=0    failed=0
compute-01                 : ok=50   changed=24   unreachable=0    failed=0
compute-02                 : ok=44   changed=23   unreachable=0    failed=0
controller-01              : ok=444  changed=288  unreachable=0    failed=0
controller-02              : ok=328  changed=212  unreachable=0    failed=0
controller-03              : ok=328  changed=212  unreachable=0    failed=0
```

### Step 5: Post-Deploy

```bash
# Generate admin credentials
kolla-ansible -i /etc/kolla/multinode post-deploy

# This creates /etc/kolla/admin-openrc.sh
```

---

## Troubleshooting Common Issues

### Issue 1: Nova Keyring Not Found

**Symptoms:**
```
TASK [nova-cell : Check nova keyring file]
fatal: [compute-01]: No file was found
```

**Root Cause:** Ceph keyrings not in correct location

**Solution:**
```bash
# Keyrings must be in /etc/kolla/config/nova/ on deploy node
sudo mkdir -p /etc/kolla/config/nova

# Copy from Ceph cluster
scp user@ceph-01:/etc/ceph/ceph.conf /tmp/
scp user@ceph-01:/etc/ceph/ceph.client.nova.keyring /tmp/
scp user@ceph-01:/etc/ceph/ceph.client.cinder.keyring /tmp/

# Move to correct location
sudo mv /tmp/ceph.* /etc/kolla/config/nova/
sudo chmod 644 /etc/kolla/config/nova/ceph.conf
sudo chmod 600 /etc/kolla/config/nova/*.keyring

# Re-deploy
kolla-ansible -i /etc/kolla/multinode deploy
```

### Issue 2: OVS Captures Management Interface

**Symptoms:**
```
TASK [openvswitch : Set system-id]
fatal: [compute-01]: Timeout waiting for privilege escalation
```

**Root Cause:** OVS added management interface to bridge, lost SSH

**Solution:**
```bash
# Via console or if SSH still works:
sudo ovs-vsctl del-port br-ex ens18
sudo ip addr add 192.168.1.47/24 dev ens18
sudo ip link set ens18 up
sudo ip route add default via 192.168.1.1

# Update multinode inventory to use dummy interface:
[compute]
compute-01 network_interface=ens18 neutron_external_interface=dummy0
```

### Issue 3: Out of Memory (OOM)

**Symptoms:**
```
Container "mariadb" killed due to OOM
```

**Root Cause:** Insufficient RAM or no swap

**Solution:**
```bash
# Add swap on all nodes
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo "/swapfile none swap sw 0 0" | sudo tee -a /etc/fstab

# Restart failed containers
docker ps -a | grep Exited
docker start <container_name>
```

### Issue 4: MariaDB Cluster Not Bootstrapping

**Symptoms:**
```
Timeout when waiting for MariaDB in 192.168.1.42:3306
```

**Root Cause:** First controller not designated for bootstrap

**Solution:**
```bash
# Check MariaDB containers
docker ps -a | grep mariadb

# If stopped, start manually on controller-01
docker start mariadb

# Then re-run deploy
kolla-ansible -i /etc/kolla/multinode deploy
```

### Issue 5: Proxmox Disk Full / Read-Only Filesystem

**Symptoms:**
```
EXT4-fs error: filesystem is read-only
/dev/mapper/pve-root 100% full
```

**Solution:**
```bash
# Clean up logs
journalctl --vacuum-size=50M
apt clean
rm -rf /var/log/*.gz

# Check disk usage
df -h /
du -sh /* | sort -hr | head -10

# Extend LVM if space available
vgdisplay pve | grep Free
lvextend -L +10G /dev/pve/root
resize2fs /dev/pve/root

# If filesystem corruption:
fsck -fy /dev/mapper/pve-root
reboot
```

### Issue 6: VPN Nodes Unreachable

**Symptoms:**
```
UNREACHABLE! => {"changed": false, "unreachable": true}
```

**Solution:**
```bash
# Check VPN connection
ping 192.168.1.220

# Restart OpenVPN on remote nodes
sudo systemctl restart openvpn@client

# Check routing
ip route
traceroute 192.168.1.220

# Verify tap0 interface
ip addr show tap0
```

---

## Verification & Testing

### Step 1: Verify Deployment

```bash
# Source credentials
source /etc/kolla/admin-openrc.sh

# Install OpenStack CLI
pip install python-openstackclient

# Check services
openstack service list
openstack endpoint list

# Check compute services
openstack compute service list
# Should show:
# nova-conductor, nova-scheduler on controllers
# nova-compute on compute nodes (status: up)

# Check network agents
openstack network agent list
# Should show:
# OVS agents, DHCP agents, L3 agents

# Check volume services
openstack volume service list
```

### Step 2: Access Horizon Dashboard

```bash
# Get admin password
grep keystone_admin_password /etc/kolla/passwords.yml

# Open browser
# URL: http://192.168.1.200
# Domain: Default
# Username: admin
# Password: <from above>
```

### Step 3: Create Test Resources

**Create Network:**

```bash
# Provider network (external)
openstack network create --external \
  --provider-physical-network physnet1 \
  --provider-network-type flat \
  external-net

openstack subnet create --network external-net \
  --subnet-range 192.168.1.0/24 \
  --gateway 192.168.1.1 \
  --allocation-pool start=192.168.1.100,end=192.168.1.150 \
  external-subnet

# Private network
openstack network create demo-net

openstack subnet create --network demo-net \
  --subnet-range 10.0.0.0/24 \
  --dns-nameserver 8.8.8.8 \
  demo-subnet

# Router
openstack router create demo-router
openstack router set --external-gateway external-net demo-router
openstack router add subnet demo-router demo-subnet
```

**Create Security Group Rules:**

```bash
# Allow ICMP (ping)
openstack security group rule create --proto icmp default

# Allow SSH
openstack security group rule create --proto tcp --dst-port 22 default
```

**Upload Image:**

```bash
# Download Cirros test image
wget http://download.cirros-cloud.net/0.6.2/cirros-0.6.2-x86_64-disk.img

# Upload to Glance
openstack image create "cirros" \
  --file cirros-0.6.2-x86_64-disk.img \
  --disk-format qcow2 \
  --container-format bare \
  --public

# Verify
openstack image list
```

**Create Keypair:**

```bash
# Generate if needed
ssh-keygen -t rsa -b 2048 -f ~/.ssh/id_rsa -N ""

# Upload public key
openstack keypair create --public-key ~/.ssh/id_rsa.pub mykey

# Verify
openstack keypair list
```

**Launch Test VM:**

```bash
# Create flavor if needed
openstack flavor create --ram 512 --disk 1 --vcpus 1 m1.tiny

# Launch instance
openstack server create \
  --flavor m1.tiny \
  --image cirros \
  --network demo-net \
  --key-name mykey \
  test-vm

# Check status
openstack server list
# Wait for status: ACTIVE

# Assign floating IP
openstack floating ip create external-net
FLOATING_IP=$(openstack floating ip list -f value -c "Floating IP Address" | head -1)
openstack server add floating ip test-vm $FLOATING_IP

# Test connectivity
ping -c 4 $FLOATING_IP

# SSH into VM
ssh cirros@$FLOATING_IP
# Password: gocubsgo
```

### Step 4: Verify Ceph Integration

```bash
# On controller-01
docker exec -it nova_compute bash

# Inside container
ceph -s
rbd ls images
rbd ls volumes
rbd ls vms

# Should see Ceph cluster healthy and pools
```

---

## Post-Deployment Tasks

### 1. Setup External Access

**Configure Neutron External Network:**

```bash
# If using VLAN tagging
openstack network create --external \
  --provider-physical-network physnet1 \
  --provider-network-type vlan \
  --provider-segment 100 \
  external-vlan-net
```

### 2. Configure Object Storage (Optional)

**If enabling Swift:**

```bash
# Edit globals.yml
enable_swift: "yes"

# Re-deploy
kolla-ansible -i /etc/kolla/multinode deploy
```

### 3. Setup Monitoring

**Enable Prometheus + Grafana:**

```bash
# Edit globals.yml
enable_prometheus: "yes"
enable_grafana: "yes"

# Deploy
kolla-ansible -i /etc/kolla/multinode deploy

# Access Grafana
# URL: http://192.168.1.200:3000
# Username: admin
# Password: (from passwords.yml)
```

### 4. Backup Configuration

```bash
# Backup Kolla configs
sudo tar czf kolla-config-$(date +%Y%m%d).tar.gz /etc/kolla/

# Backup Ceph configs
ssh user@ceph-01 'sudo tar czf ceph-config-$(date +%Y%m%d).tar.gz /etc/ceph/'
```

### 5. Setup Log Rotation

```bash
# Configure journald limits
sudo tee -a /etc/systemd/journald.conf << EOF
SystemMaxUse=500M
SystemKeepFree=1G
EOF

sudo systemctl restart systemd-journald
```

---

## Maintenance & Operations

### Upgrade OpenStack

```bash
source ~/kolla-venv/bin/activate

# Pull new images
kolla-ansible -i /etc/kolla/multinode pull

# Run upgrade
kolla-ansible -i /etc/kolla/multinode upgrade

# Post-upgrade
kolla-ansible -i /etc/kolla/multinode post-deploy
```

### Scale Compute Nodes

```bash
# Add new node to multinode inventory
[compute]
compute-01 ansible_host=192.168.1.47
compute-02 ansible_host=192.168.1.222
compute-03 ansible_host=192.168.1.48  # NEW

# Bootstrap new node
kolla-ansible -i /etc/kolla/multinode bootstrap-servers --limit compute-03

# Deploy to new node
kolla-ansible -i /etc/kolla/multinode deploy --limit compute-03
```

### Backup & Restore

**Backup Database:**

```bash
# On controller-01
docker exec mariadb mysqldump -u root -p$(grep database_password /etc/kolla/passwords.yml | cut -d: -f2) --all-databases > openstack-backup.sql
```

**Restore Database:**

```bash
docker exec -i mariadb mysql -u root -p$(grep database_password /etc/kolla/passwords.yml | cut -d: -f2) < openstack-backup.sql
```

### Monitor Health

```bash
# Check Docker containers
docker ps -a | grep -v Up  # Show stopped containers

# Check OpenStack services
openstack compute service list
openstack network agent list
openstack volume service list

# Check Ceph health
ssh user@ceph-01 'sudo ceph -s'
```

### Common Maintenance Commands

```bash
# Restart specific service
docker restart nova_compute

# Reconfigure (apply config changes)
kolla-ansible -i /etc/kolla/multinode reconfigure

# Stop all services
kolla-ansible -i /etc/kolla/multinode stop

# Start all services
kolla-ansible -i /etc/kolla/multinode deploy

# Destroy deployment (CAUTION!)
kolla-ansible -i /etc/kolla/multinode destroy --yes-i-really-really-mean-it
```

---

## Appendix

### A. Performance Tuning

**MariaDB:**
```bash
# Edit /etc/kolla/config/mariadb.cnf
[mysqld]
max_connections = 500
innodb_buffer_pool_size = 8G
```

**RabbitMQ:**
```bash
# Edit globals.yml
rabbitmq_server_additional_erl_args: "+K true +A 128"
```

### B. Security Hardening

1. Change default passwords in `/etc/kolla/passwords.yml`
2. Enable TLS for all services
3. Configure firewall rules
4. Regular security updates
5. Implement network segmentation

### C. Useful Resources

- **OpenStack Docs**: https://docs.openstack.org/
- **Kolla-Ansible**: https://docs.openstack.org/kolla-ansible/
- **Ceph Docs**: https://docs.ceph.com/
- **OpenStack Academy**: https://www.openstack.org/marketplace/training/

### D. Troubleshooting Tools

```bash
# Check container logs
docker logs <container_name>

# Enter container
docker exec -it <container_name> bash

# Check OpenStack logs
tail -f /var/log/kolla/nova/*.log

# Network debugging
ovs-vsctl show
ip netns
```

---

## Summary

You now have a fully functional OpenStack 2025.1 deployment with:

- ✅ 3-node HA controller cluster
- ✅ 2 compute nodes for VM workloads
- ✅ 3-node Ceph storage cluster
- ✅ Hybrid infrastructure (LAN + VPN)
- ✅ Production-ready configuration

### Next Steps

1. Deploy production workloads
2. Setup monitoring and alerting
3. Configure backup strategies
4. Plan for disaster recovery
5. Scale as needed

### Support

For issues and questions:
- OpenStack Mailing Lists
- #openstack IRC channel
- Stack Overflow #openstack tag

---

**Tutorial Version:** 1.0
**Last Updated:** December 2025
**OpenStack Version:** 2025.1 (Epoxy)
**Author:** Based on real deployment experience

---

*This tutorial represents a complete production deployment journey, including all troubleshooting steps and lessons learned.*
