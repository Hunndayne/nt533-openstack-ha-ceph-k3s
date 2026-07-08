# SWAP Quick Reference - OpenStack Lab

## 🚀 Quick Start (Copy-Paste Ready)

### ⚡ Fastest Method - Auto Deploy to All Nodes

```bash
# On controller-01 (deploy node)

# 1. Download and run
chmod +x enable-swap-all-nodes.sh
./enable-swap-all-nodes.sh

# 2. Verify
for host in controller-{01..03} compute-{01..02} ceph-{01..03}; do
  echo "$host: $(ssh user@$host 'free -h | grep Swap | awk "{print \$2}"')"
done
```

---

### 🔧 Manual Method - One Node at a Time

```bash
# Run on each node directly

chmod +x enable-swap-single.sh
./enable-swap-single.sh          # Creates 4GB swap
# OR
./enable-swap-single.sh 6        # Creates 6GB swap
```

---

## 📊 One-Liner Commands

### Check SWAP Status All Nodes
```bash
for h in controller-{01..03} compute-{01..02} ceph-{01..03}; do echo "$h: $(ssh user@$h 'free -h | grep Swap')"; done
```

### Check Swappiness All Nodes
```bash
for h in controller-{01..03} compute-{01..02} ceph-{01..03}; do echo "$h: $(ssh user@$h cat /proc/sys/vm/swappiness)"; done
```

### Monitor Real-Time SWAP Usage
```bash
# On specific node
watch -n 2 'free -h && echo "---" && swapon --show'

# All nodes summary
watch -n 5 'for h in controller-{01..03}; do echo "$h: $(ssh user@$h free -h | grep Swap | awk \"{print \\\$2, \\\$3}\")"; done'
```

---

## 🆘 Emergency - Manually Enable SWAP (No Scripts)

```bash
# Run on the node that's running out of memory

# Quick 4GB swap
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab

# Optimize
sudo sysctl vm.swappiness=10
echo 'vm.swappiness=10' | sudo tee -a /etc/sysctl.conf

# Verify
free -h
```

---

## 🔍 Quick Diagnostics

### Is OOM Killer Active?
```bash
# Check for OOM kills in logs
sudo dmesg | grep -i "oom\|killed" | tail -20

# Check system messages
sudo journalctl -k | grep -i "oom" | tail -20
```

### Which Process Was Killed?
```bash
# Recent OOM events
sudo journalctl -xe | grep -i "killed process" | tail -10
```

### Current Memory Pressure
```bash
# One-liner health check
free -h && echo "---" && swapon --show && echo "---" && cat /proc/sys/vm/swappiness
```

---

## 📈 Recommended SWAP Sizes Quick Ref

| Node | RAM | SWAP |
|------|-----|------|
| controller-01 | 4GB | 4-6GB |
| controller-02 | 2.5GB | 4GB |
| controller-03 | 2GB | 4GB |
| compute-01/02 | 6GB | 2-4GB |
| ceph-01/02/03 | 2GB | 4GB |

---

## ⚙️ Deployment Commands After SWAP Setup

```bash
# After SWAP is enabled, deploy with memory-optimized settings

source ~/kolla-venv/bin/activate

# Option 1: Full deployment (with --forks to limit parallelism)
kolla-ansible -i /etc/kolla/multinode deploy --forks 2 2>&1 | tee ~/deploy-with-swap.log

# Option 2: Monitor memory while deploying
# Terminal 1:
kolla-ansible -i /etc/kolla/multinode deploy --forks 2

# Terminal 2:
watch -n 5 'for h in controller-{01..03}; do echo "$h"; ssh user@$h "free -h | grep -E \"Mem|Swap\""; echo "---"; done'
```

---

## 🎯 After Deployment - Disable SWAP (Optional for Production)

```bash
# Only do this if you plan to add more RAM later
# For lab, KEEP SWAP ENABLED!

# On each node:
sudo swapoff /swapfile
sudo sed -i '/swapfile/d' /etc/fstab
sudo rm /swapfile
```

---

## 💡 Pro Tips

1. **Always enable SWAP before deployment** - Prevention is better than dealing with OOM
2. **Monitor first deployment** - Watch memory usage to understand your baseline
3. **Swappiness=10 is optimal** - Prefer RAM but have SWAP as safety net
4. **SWAP on SSD is fast enough** - Don't worry about performance for lab
5. **Keep SWAP for lab environments** - Production rules don't apply

---

## 🔥 If Deployment STILL Fails with OOM

1. ✅ Verify SWAP is actually enabled: `swapon --show`
2. ✅ Check SWAP is being used: `free -h` (look at "used" column under Swap)
3. ✅ Increase SWAP size: `./enable-swap-single.sh 8`
4. ✅ Reduce service workers in globals.yml:
   ```yaml
   openstack_service_workers: 1
   ```
5. ✅ Deploy in phases (not all at once)
6. ✅ Last resort: Add more RAM to VMs

---

**Quick Help:**
- Scripts not working? Check SSH keys and permissions
- SWAP not enabling? Check disk space with `df -h`
- Still OOM? Upload deployment logs for analysis
