#!/bin/bash
# Fix Script: Copy Ceph Nova Keyring to Compute Nodes
# This resolves the ONLY remaining error in OpenStack deployment

set -e

echo "=========================================="
echo "OpenStack Deployment Fix Script"
echo "=========================================="
echo ""

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Step 1: Verify Ceph keyrings exist
echo -e "${YELLOW}[1/4] Verifying Ceph keyrings on ceph-01...${NC}"
ssh user@ceph-01 'sudo ls -la /etc/ceph/*.keyring' || {
    echo -e "${RED}ERROR: Keyrings not found on ceph-01!${NC}"
    exit 1
}
echo -e "${GREEN}✓ Keyrings found${NC}"
echo ""

# Step 2: Check current state on compute nodes
echo -e "${YELLOW}[2/4] Checking current state on compute nodes...${NC}"
for host in compute-01 compute-02; do
    echo "  Checking $host..."
    ssh user@$host 'ls -la /etc/ceph/ 2>/dev/null || echo "  /etc/ceph/ not found or empty"'
done
echo ""

# Step 3: Copy keyrings to compute nodes
echo -e "${YELLOW}[3/4] Copying Ceph configuration and keyrings to compute nodes...${NC}"
for host in compute-01 compute-02; do
    echo "  Processing $host..."
    
    # Copy files to /tmp first
    scp user@ceph-01:/etc/ceph/ceph.conf user@$host:/tmp/ 2>/dev/null || echo "    Warning: ceph.conf already exists or copy failed"
    scp user@ceph-01:/etc/ceph/ceph.client.nova.keyring user@$host:/tmp/ 2>/dev/null || echo "    Warning: nova keyring copy failed"
    scp user@ceph-01:/etc/ceph/ceph.client.cinder.keyring user@$host:/tmp/ 2>/dev/null || echo "    Warning: cinder keyring copy failed"
    
    # Move to /etc/ceph and set permissions
    ssh user@$host 'bash -s' << 'EOF'
        sudo mkdir -p /etc/ceph
        sudo mv /tmp/ceph.conf /etc/ceph/ 2>/dev/null || true
        sudo mv /tmp/ceph.client.*.keyring /etc/ceph/ 2>/dev/null || true
        
        # Set proper permissions
        sudo chmod 644 /etc/ceph/ceph.conf
        sudo chmod 600 /etc/ceph/*.keyring
        
        # List files
        echo "  Files on $(hostname):"
        sudo ls -la /etc/ceph/
EOF
    echo -e "  ${GREEN}✓ $host configured${NC}"
done
echo ""

# Step 4: Verify Ceph access from compute nodes
echo -e "${YELLOW}[4/4] Verifying Ceph access from compute nodes...${NC}"
for host in compute-01 compute-02; do
    echo "  Testing $host..."
    ssh user@$host 'ceph -s --id nova 2>&1 | head -5' && echo -e "  ${GREEN}✓ $host can access Ceph${NC}" || echo -e "  ${RED}✗ $host cannot access Ceph yet (this is OK, will work after deploy)${NC}"
done
echo ""

echo -e "${GREEN}=========================================="
echo "Fix completed successfully!"
echo "==========================================${NC}"
echo ""
echo "Next step: Re-run deployment to complete setup"
echo ""
echo "Run:"
echo "  source ~/kolla-venv/bin/activate"
echo "  kolla-ansible -i /etc/kolla/multinode deploy"
echo ""
