# 🚀 OPENSTACK REBUILD - 10GB RAM OPTIMIZED

## 📊 CHANGES FROM ORIGINAL:

### ❌ DISABLED (Save RAM):
- Heat (Orchestration): ~500MB saved
- Magnum (Container Orchestration): ~300MB saved

### ⚙️ OPTIMIZED:
- MariaDB max_connections: 10000 → 500
- RabbitMQ threads: Reduced
- Docker logging: 50MB → 10MB per container

### ✅ ENABLED (Core Services):
- Glance, Nova, Neutron, Cinder
- Horizon (Web UI)
- Keystone, HAProxy, Keepalived
- MariaDB, RabbitMQ, Memcached, Redis

---

## 📋 EXPECTED RAM USAGE (10GB TOTAL):

```
MariaDB:     ~800MB  (optimized)
RabbitMQ:    ~500MB  (optimized)
Nova:        ~1.5GB  (API, Conductor, Scheduler)
Neutron:     ~800MB  (Server, Agents)
Glance:      ~400MB
Cinder:      ~400MB
Keystone:    ~300MB
Horizon:     ~200MB
HAProxy:     ~100MB
Memcached:   ~100MB
Redis:       ~100MB
Other:       ~500MB

TOTAL:       ~5.7GB
Available:   ~4.3GB for spikes/overhead
Usage:       ~57% (SAFE!)
```

---

## 🚀 DEPLOYMENT STEPS:

### 1. Replace globals.yml
```bash
# Backup old config
sudo cp /etc/kolla/globals.yml /etc/kolla/globals.yml.backup

# Copy new optimized config
sudo cp ~/globals-optimized-10GB.yml /etc/kolla/globals.yml

# Verify
grep -E "enable_heat|enable_magnum|mariadb_max" /etc/kolla/globals.yml
```

### 2. Destroy old cluster
```bash
source ~/kolla-venv/bin/activate
kolla-ansible -i /etc/kolla/multinode destroy --yes-i-really-really-mean-it
```

### 3. Deploy new cluster
```bash
# Bootstrap
kolla-ansible -i /etc/kolla/multinode bootstrap-servers

# Prechecks
kolla-ansible -i /etc/kolla/multinode prechecks

# Deploy
kolla-ansible -i /etc/kolla/multinode deploy
```

---

## ⚠️ LIMITATIONS:

### Without Heat:
- ❌ No HOT template support
- ❌ No auto-scaling groups
- ✅ Can still use CLI to create VMs

### Without Magnum:
- ❌ No Kubernetes cluster provisioning
- ✅ Can run K8s manually in VMs

### With Horizon:
- ✅ Web UI still available
- ✅ Can create/manage VMs via GUI

---

## 🔍 POST-DEPLOY MONITORING:

```bash
# Check RAM usage
free -h

# Check container memory
docker stats --no-stream | sort -k4 -h

# Check swap usage (should be minimal)
swapon --show

# If RAM > 85%, consider:
# 1. Restart heavy containers
# 2. Reduce MariaDB connections further
# 3. Disable Horizon if needed
```

---

## ✅ SUCCESS CRITERIA:

```
✅ RAM usage < 80%
✅ No swap usage
✅ All services: State=up
✅ Can create VMs
✅ Can upload images
✅ Web UI accessible
```

---

## 🎯 IF YOU NEED MORE RAM:

### Option 1: Disable Horizon
```yaml
enable_horizon: "no"  # Save ~200MB
# Access via CLI only
```

### Option 2: Further reduce MariaDB
```yaml
mariadb_max_connections: "300"  # Save ~200MB
```

### Option 3: Single controller (NOT HA)
- Run only controller-01
- Disable controller-02, controller-03
- NOT RECOMMENDED for production
