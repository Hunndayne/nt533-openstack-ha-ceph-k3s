#!/bin/bash
# ========================================
# AUTOMATIC SWAP ENABLEMENT SCRIPT
# For OpenStack 2025.1 Lab Environment
# ========================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SSH_USER="user"  # ⚠️ CHANGE THIS to your SSH username if different
SWAP_SIZE_GB=4   # Default swap size in GB

# Node lists
CONTROLLER_NODES=("controller-01" "controller-02" "controller-03")
COMPUTE_NODES=("compute-01" "compute-02")
CEPH_NODES=("ceph-01" "ceph-02" "ceph-03")

# Combine all nodes
ALL_NODES=("${CONTROLLER_NODES[@]}" "${COMPUTE_NODES[@]}" "${CEPH_NODES[@]}")

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  OpenStack Lab - SWAP Enablement${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# Function to print colored messages
print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

# Function to check SSH connectivity
check_ssh_connectivity() {
    local host=$1
    print_info "Testing SSH connection to $host..."
    
    if ssh -o ConnectTimeout=5 -o BatchMode=yes "${SSH_USER}@${host}" 'exit 0' 2>/dev/null; then
        print_success "SSH connection to $host: OK"
        return 0
    else
        print_error "SSH connection to $host: FAILED"
        return 1
    fi
}

# Function to enable swap on a node
enable_swap_on_node() {
    local host=$1
    local swap_size=$2
    
    echo ""
    echo -e "${YELLOW}========================================${NC}"
    echo -e "${YELLOW}  Processing: $host${NC}"
    echo -e "${YELLOW}========================================${NC}"
    
    if ! check_ssh_connectivity "$host"; then
        print_error "Skipping $host due to SSH connection failure"
        return 1
    fi
    
    print_info "Enabling ${swap_size}GB SWAP on $host..."
    
    ssh "${SSH_USER}@${host}" bash -s <<EOF
        set -e
        
        # Check if swap already exists
        if [ -f /swapfile ]; then
            echo "[INFO] Swap file already exists, removing old one..."
            sudo swapoff /swapfile 2>/dev/null || true
            sudo rm -f /swapfile
        fi
        
        # Remove old swap entry from fstab if exists
        sudo sed -i '/\/swapfile/d' /etc/fstab
        
        echo "[INFO] Creating ${swap_size}GB swap file..."
        sudo fallocate -l ${swap_size}G /swapfile
        
        echo "[INFO] Setting permissions..."
        sudo chmod 600 /swapfile
        
        echo "[INFO] Setting up swap..."
        sudo mkswap /swapfile
        
        echo "[INFO] Enabling swap..."
        sudo swapon /swapfile
        
        echo "[INFO] Making swap persistent..."
        echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
        
        echo "[INFO] Optimizing swappiness..."
        # Remove old swappiness setting if exists
        sudo sed -i '/vm.swappiness/d' /etc/sysctl.conf
        echo 'vm.swappiness=10' | sudo tee -a /etc/sysctl.conf
        sudo sysctl vm.swappiness=10 >/dev/null
        
        echo "[INFO] Setting cache pressure..."
        sudo sed -i '/vm.vfs_cache_pressure/d' /etc/sysctl.conf
        echo 'vm.vfs_cache_pressure=50' | sudo tee -a /etc/sysctl.conf
        sudo sysctl vm.vfs_cache_pressure=50 >/dev/null
        
        echo ""
        echo "=== Memory Status ==="
        free -h
        echo ""
        echo "=== Swap Status ==="
        swapon --show
        echo ""
        echo "=== Swappiness ==="
        cat /proc/sys/vm/swappiness
EOF
    
    if [ $? -eq 0 ]; then
        print_success "SWAP enabled successfully on $host"
        return 0
    else
        print_error "Failed to enable SWAP on $host"
        return 1
    fi
}

# Function to verify swap on all nodes
verify_all_nodes() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}  Verification Summary${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
    
    printf "%-20s %-15s %-15s %-15s\n" "NODE" "TOTAL RAM" "SWAP SIZE" "SWAPPINESS"
    echo "------------------------------------------------------------------------"
    
    for host in "${ALL_NODES[@]}"; do
        result=$(ssh "${SSH_USER}@${host}" 'free -h | grep Mem | awk "{print \$2}"; free -h | grep Swap | awk "{print \$2}"; cat /proc/sys/vm/swappiness' 2>/dev/null | tr '\n' ' ')
        
        if [ -n "$result" ]; then
            read -r total_ram swap_size swappiness <<< "$result"
            printf "%-20s %-15s %-15s %-15s\n" "$host" "$total_ram" "$swap_size" "$swappiness"
        else
            printf "%-20s %-15s %-15s %-15s\n" "$host" "ERROR" "ERROR" "ERROR"
        fi
    done
    
    echo ""
}

# Main execution
main() {
    echo ""
    print_info "This script will enable ${SWAP_SIZE_GB}GB swap on all nodes:"
    echo ""
    echo "Controllers: ${CONTROLLER_NODES[*]}"
    echo "Compute:     ${COMPUTE_NODES[*]}"
    echo "Ceph:        ${CEPH_NODES[*]}"
    echo ""
    
    read -p "Do you want to proceed? (yes/no): " confirm
    
    if [[ "$confirm" != "yes" && "$confirm" != "y" ]]; then
        print_warning "Operation cancelled by user"
        exit 0
    fi
    
    # Track results
    SUCCESS_COUNT=0
    FAIL_COUNT=0
    
    # Enable swap on all nodes
    for host in "${ALL_NODES[@]}"; do
        # Customize swap size based on node type
        local swap_gb=$SWAP_SIZE_GB
        
        # Smaller nodes get more swap
        case $host in
            controller-02|controller-03|ceph-*)
                swap_gb=4
                ;;
            controller-01|compute-*)
                swap_gb=4
                ;;
        esac
        
        if enable_swap_on_node "$host" "$swap_gb"; then
            ((SUCCESS_COUNT++))
        else
            ((FAIL_COUNT++))
        fi
        
        # Small delay between nodes
        sleep 2
    done
    
    # Final verification
    verify_all_nodes
    
    # Summary
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}  Final Summary${NC}"
    echo -e "${BLUE}========================================${NC}"
    print_success "Successfully configured: $SUCCESS_COUNT nodes"
    
    if [ $FAIL_COUNT -gt 0 ]; then
        print_error "Failed: $FAIL_COUNT nodes"
    fi
    
    echo ""
    print_info "SWAP configuration complete!"
    print_info "You can now proceed with OpenStack deployment"
    echo ""
    print_warning "Note: If deployment still runs out of memory, consider:"
    print_warning "  1. Optimizing globals.yml (reduce service workers)"
    print_warning "  2. Deploying services in phases"
    print_warning "  3. Increasing VM RAM if possible"
    echo ""
}

# Run main function
main
