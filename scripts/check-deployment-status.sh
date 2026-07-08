#!/bin/bash
# Quick verification script to check deployment status

echo "============================================"
echo "OpenStack Deployment Status Check"
echo "============================================"
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${YELLOW}Checking Controllers...${NC}"
for host in controller-01 controller-02 controller-03; do
    if ssh -o ConnectTimeout=3 user@$host 'hostname' &>/dev/null; then
        container_count=$(ssh user@$host 'docker ps --format "{{.Names}}" 2>/dev/null | wc -l')
        echo -e "  ${GREEN}✓${NC} $host: SSH OK, Docker containers: $container_count"
    else
        echo -e "  ${RED}✗${NC} $host: SSH FAILED"
    fi
done
echo ""

echo -e "${YELLOW}Checking Compute Nodes...${NC}"
for host in compute-01 compute-02; do
    if ssh -o ConnectTimeout=3 user@$host 'hostname' &>/dev/null; then
        has_keyring=$(ssh user@$host 'sudo ls /etc/ceph/ceph.client.nova.keyring 2>/dev/null && echo yes || echo no')
        container_count=$(ssh user@$host 'docker ps --format "{{.Names}}" 2>/dev/null | wc -l')
        if [ "$has_keyring" == "yes" ]; then
            echo -e "  ${GREEN}✓${NC} $host: SSH OK, Nova keyring: ${GREEN}YES${NC}, Containers: $container_count"
        else
            echo -e "  ${YELLOW}!${NC} $host: SSH OK, Nova keyring: ${RED}NO${NC}, Containers: $container_count"
        fi
    else
        echo -e "  ${RED}✗${NC} $host: SSH FAILED"
    fi
done
echo ""

echo -e "${YELLOW}Checking Ceph Nodes...${NC}"
for host in ceph-01 ceph-02 ceph-03; do
    if ssh -o ConnectTimeout=3 user@$host 'hostname' &>/dev/null; then
        echo -e "  ${GREEN}✓${NC} $host: SSH OK"
    else
        echo -e "  ${RED}✗${NC} $host: SSH FAILED"
    fi
done
echo ""

echo -e "${YELLOW}Checking Ceph Cluster Status...${NC}"
if ssh user@ceph-01 'sudo ceph -s 2>/dev/null' | grep -q "HEALTH_OK"; then
    echo -e "  ${GREEN}✓${NC} Ceph cluster: HEALTH_OK"
    ssh user@ceph-01 'sudo ceph -s 2>/dev/null | grep -E "cluster:|health:|mon:|osd:|mgr:"'
else
    echo -e "  ${YELLOW}!${NC} Ceph cluster: Check needed"
    ssh user@ceph-01 'sudo ceph -s 2>/dev/null | head -10'
fi
echo ""

echo -e "${YELLOW}Checking VIP (192.168.1.200)...${NC}"
if ping -c 1 -W 2 192.168.1.200 &>/dev/null; then
    echo -e "  ${GREEN}✓${NC} VIP 192.168.1.200: Reachable"
    for host in controller-01 controller-02 controller-03; do
        if ssh user@$host "ip a | grep -q 192.168.1.200"; then
            echo -e "  ${GREEN}→${NC} VIP currently on: $host"
            break
        fi
    done
else
    echo -e "  ${RED}✗${NC} VIP 192.168.1.200: Not reachable"
fi
echo ""

echo -e "${YELLOW}Summary:${NC}"
echo -e "  Run ${GREEN}bash fix-compute-ceph.sh${NC} to copy Ceph keyrings to compute nodes"
echo -e "  Then run ${GREEN}kolla-ansible -i /etc/kolla/multinode deploy${NC} to complete"
echo ""
