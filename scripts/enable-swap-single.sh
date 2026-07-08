#!/bin/bash
# ========================================
# SWAP ENABLEMENT - Single Node Version
# Run this directly on each node
# ========================================

set -e

SWAP_SIZE_GB=${1:-4}  # Default 4GB, or use first argument

echo "========================================="
echo "  Enabling ${SWAP_SIZE_GB}GB SWAP"
echo "  Hostname: $(hostname)"
echo "========================================="
echo ""

# Check if running as root or with sudo
if [ "$EUID" -eq 0 ]; then
    SUDO=""
else
    SUDO="sudo"
fi

echo "[1/8] Checking existing swap..."
if [ -f /swapfile ]; then
    echo "      Removing old swap file..."
    $SUDO swapoff /swapfile 2>/dev/null || true
    $SUDO rm -f /swapfile
fi

# Remove old fstab entry
$SUDO sed -i '/\/swapfile/d' /etc/fstab

echo "[2/8] Creating ${SWAP_SIZE_GB}GB swap file..."
$SUDO fallocate -l ${SWAP_SIZE_GB}G /swapfile

echo "[3/8] Setting permissions..."
$SUDO chmod 600 /swapfile

echo "[4/8] Formatting swap..."
$SUDO mkswap /swapfile

echo "[5/8] Enabling swap..."
$SUDO swapon /swapfile

echo "[6/8] Making persistent (add to /etc/fstab)..."
echo '/swapfile none swap sw 0 0' | $SUDO tee -a /etc/fstab

echo "[7/8] Optimizing swappiness (set to 10)..."
$SUDO sed -i '/vm.swappiness/d' /etc/sysctl.conf
echo 'vm.swappiness=10' | $SUDO tee -a /etc/sysctl.conf
$SUDO sysctl vm.swappiness=10

echo "[8/8] Optimizing cache pressure..."
$SUDO sed -i '/vm.vfs_cache_pressure/d' /etc/sysctl.conf
echo 'vm.vfs_cache_pressure=50' | $SUDO tee -a /etc/sysctl.conf
$SUDO sysctl vm.vfs_cache_pressure=50

echo ""
echo "========================================="
echo "  SWAP Enabled Successfully!"
echo "========================================="
echo ""
echo "=== Memory Status ==="
free -h
echo ""
echo "=== Swap Details ==="
swapon --show
echo ""
echo "=== Swappiness ==="
echo "vm.swappiness = $(cat /proc/sys/vm/swappiness)"
echo "vm.vfs_cache_pressure = $(cat /proc/sys/vm/vfs_cache_pressure)"
echo ""
