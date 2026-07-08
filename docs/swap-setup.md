# SWAP Enablement Scripts - OpenStack Lab

## 📋 Overview

Hai scripts để enable SWAP cho tất cả nodes trong môi trường OpenStack lab:

1. **enable-swap-all-nodes.sh** - Tự động enable SWAP trên TẤT CẢ nodes qua SSH
2. **enable-swap-single.sh** - Enable SWAP trên một node (chạy trực tiếp trên node đó)

---

## 🚀 Method 1: Auto Deploy to All Nodes (RECOMMENDED)

### Prerequisites
- SSH key-based authentication đã setup
- SSH access từ controller-01 đến tất cả nodes
- User có sudo privileges

### Usage

```bash
# 1. Upload script lên controller-01
scp enable-swap-all-nodes.sh user@controller-01:~/

# 2. SSH vào controller-01
ssh user@controller-01

# 3. Chỉnh sửa SSH_USER nếu cần (mặc định là "user")
nano enable-swap-all-nodes.sh
# Sửa dòng: SSH_USER="user"  # Thay "user" bằng username của bạn

# 4. Make executable
chmod +x enable-swap-all-nodes.sh

# 5. Run script
./enable-swap-all-nodes.sh
```

### What It Does

Script sẽ:
1. ✅ Test SSH connectivity đến tất cả nodes
2. ✅ Tạo swap file (4GB mặc định)
3. ✅ Enable và configure swap
4. ✅ Set swappiness = 10 (prefer RAM over SWAP)
5. ✅ Make persistent qua reboots
6. ✅ Verify và show summary

### Output Example

```
========================================
  OpenStack Lab - SWAP Enablement
========================================

[INFO] This script will enable 4GB swap on all nodes:

Controllers: controller-01 controller-02 controller-03
Compute:     compute-01 compute-02
Ceph:        ceph-01 ceph-02 ceph-03

Do you want to proceed? (yes/no): yes

========================================
  Processing: controller-01
========================================
[INFO] Testing SSH connection to controller-01...
[SUCCESS] SSH connection to controller-01: OK
[INFO] Enabling 4GB SWAP on controller-01...
[SUCCESS] SWAP enabled successfully on controller-01

...

========================================
  Verification Summary
========================================

NODE                 TOTAL RAM       SWAP SIZE       SWAPPINESS     
------------------------------------------------------------------------
controller-01        3.8Gi           4.0Gi           10             
controller-02        2.4Gi           4.0Gi           10             
controller-03        1.9Gi           4.0Gi           10             
...

========================================
  Final Summary
========================================
[SUCCESS] Successfully configured: 8 nodes
```

---

## 🔧 Method 2: Manual Deploy per Node

Nếu SSH không hoạt động hoặc muốn control từng node:

### Usage

```bash
# 1. Copy script lên từng node
scp enable-swap-single.sh user@controller-01:~/
scp enable-swap-single.sh user@controller-02:~/
# ... repeat for all nodes

# 2. SSH vào node và chạy
ssh user@controller-01

# 3. Run script (default 4GB)
chmod +x enable-swap-single.sh
./enable-swap-single.sh

# OR specify custom size (e.g., 2GB)
./enable-swap-single.sh 2
```

### What It Does

1. Removes old swap if exists
2. Creates new swap file with specified size
3. Sets permissions (600)
4. Formats and enables swap
5. Makes persistent in /etc/fstab
6. Optimizes swappiness and cache pressure
7. Shows verification info

---

## 📊 Recommended SWAP Sizes

Based on your RAM allocation:

| Node Type | RAM | Recommended SWAP | Reason |
|-----------|-----|------------------|---------|
| controller-01 | 4GB | 4-6GB | Deploy node, needs extra for Ansible |
| controller-02 | 2.5GB | 4GB | Many containers |
| controller-03 | 2GB | 4GB | Many containers |
| compute-01 | 6GB | 2-4GB | VM overhead |
| compute-02 | 6GB | 2-4GB | VM overhead |
| ceph-01/02/03 | 2GB | 4GB | Ceph services |

**Rule of thumb:** SWAP = 2x RAM cho nodes < 4GB RAM

---

## ✅ Verification

### Check SWAP on All Nodes

```bash
for host in controller-{01..03} compute-{01..02} ceph-{01..03}; do
  echo "=== $host ==="
  ssh user@$host 'free -h | grep -E "Mem|Swap"'
  echo ""
done
```

### Check Swappiness

```bash
for host in controller-{01..03} compute-{01..02} ceph-{01..03}; do
  echo "$host: $(ssh user@$host 'cat /proc/sys/vm/swappiness')"
done
```

Expected output: `10` for all nodes

### Monitor SWAP Usage During Deployment

```bash
# Real-time monitoring on controller-01
watch -n 2 'free -h && echo "---" && swapon --show'
```

---

## 🎯 Swappiness Explained

**vm.swappiness = 10** means:
- System prefers to use RAM
- Only uses SWAP when RAM is nearly full
- Prevents performance degradation

**Values:**
- `0` = Avoid SWAP unless absolutely necessary (can cause OOM)
- `10` = Prefer RAM, use SWAP as last resort ⭐ **RECOMMENDED**
- `60` = Default, balanced
- `100` = Use SWAP aggressively

---

## 🔍 Troubleshooting

### Problem: "fallocate: fallocate failed: Text file busy"

**Solution:**
```bash
sudo swapoff /swapfile
sudo rm /swapfile
# Re-run script
```

### Problem: "Device or resource busy"

**Solution:**
```bash
# Check what's using swap
sudo lsof | grep swapfile
# Force off
sudo swapoff -a
sudo swapon -a
```

### Problem: SWAP not persistent after reboot

**Solution:**
```bash
# Check fstab
cat /etc/fstab | grep swap

# Should see: /swapfile none swap sw 0 0
# If not, add it:
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

### Problem: Still getting OOM during deployment

**Additional steps:**
1. ✅ Verify SWAP is actually being used: `swapon --show`
2. ✅ Increase SWAP size: `./enable-swap-single.sh 8`
3. ✅ Optimize globals.yml (reduce workers)
4. ✅ Deploy in phases (see main deployment guide)
5. ✅ Consider increasing VM RAM

---

## 🧪 Testing

After enabling SWAP, test it works:

```bash
# Stress test (install stress if needed)
sudo apt install stress -y

# Consume memory to trigger SWAP
stress --vm 1 --vm-bytes 2G --timeout 30s

# While running, check SWAP usage
watch -n 1 'free -h'
```

---

## 📝 Notes

### Performance Impact
- SWAP on SSD: Acceptable performance
- SWAP on HDD: Slower but prevents OOM kills
- Swappiness=10: Minimal impact on normal operations

### When to Disable SWAP
For production OpenStack, you might want to disable SWAP after deployment to ensure consistent performance. But for lab environments with limited RAM, SWAP is essential.

---

## 🚀 Next Steps After Enabling SWAP

1. ✅ Verify SWAP on all nodes
2. ✅ Optimize `globals.yml` for memory
3. ✅ Proceed with deployment:
   ```bash
   source ~/kolla-venv/bin/activate
   kolla-ansible -i /etc/kolla/multinode deploy --forks 2
   ```

---

## 📞 Support

If issues persist after enabling SWAP:
1. Check deployment logs for specific errors
2. Monitor `dmesg | grep -i oom` for OOM killer events
3. Review `docker stats` on controller nodes
4. Consider deploying in phases

---

**Created for:** OpenStack 2025.1 Lab Environment  
**Date:** December 2024  
**Version:** 1.0
