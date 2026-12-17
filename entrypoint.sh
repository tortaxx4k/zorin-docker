#!/bin/sh
set -eu

STORAGE_DIR="${STORAGE_DIR:-/storage}"
ISO_PATH="${ISO_PATH:-${STORAGE_DIR}/zorin-os.iso}"
ISO_URL="${ISO_URL:-https://zrn.co/18core64}"
DISK_PATH="${DISK_PATH:-${STORAGE_DIR}/zorin.qcow2}"
DISK_SIZE="${DISK_SIZE:-64G}"
RAM_SIZE="${RAM_SIZE:-4G}"
CPU_CORES="${CPU_CORES:-2}"
BOOT_ORDER="${BOOT_ORDER:-dc}"

mkdir -p "$STORAGE_DIR" "$(dirname "$ISO_PATH")" "$(dirname "$DISK_PATH")"

websockify --web /usr/share/novnc 6080 localhost:5900 &

if [ ! -s "$ISO_PATH" ]; then
    if [ -z "$ISO_URL" ]; then
        echo "No ISO found at $ISO_PATH. Set ISO_URL or mount an ISO there." >&2
        exit 1
    fi

    echo "Downloading the official Zorin OS ISO..."
    temporary_iso="${ISO_PATH}.download"
    if ! curl --fail --location --retry 3 --retry-delay 2 \
        --output "$temporary_iso" "$ISO_URL"; then
        rm -f "$temporary_iso"
        echo "Could not download the Zorin OS ISO from $ISO_URL" >&2
        exit 1
    fi
    mv "$temporary_iso" "$ISO_PATH"
fi

if [ ! -f "$DISK_PATH" ]; then
    echo "Creating a ${DISK_SIZE} virtual disk at $DISK_PATH..."
    qemu-img create -f qcow2 "$DISK_PATH" "$DISK_SIZE"
fi

if [ -r /dev/kvm ] && [ -w /dev/kvm ] && [ "${KVM:-auto}" != "off" ]; then
    ACCELERATOR_OPTIONS="kvm"
    CPU_MODEL="host"
    echo "KVM acceleration enabled."
else
    ACCELERATOR_OPTIONS="tcg,thread=multi"
    CPU_MODEL="max"
    echo "KVM is unavailable; using software emulation (slower)."
fi

echo "Open http://localhost:8006/vnc.html?autoconnect=true&resize=scale"
exec qemu-system-x86_64 \
    -name zorin-os \
    -machine type=q35 \
    -accel "$ACCELERATOR_OPTIONS" \
    -cpu "$CPU_MODEL" \
    -m "$RAM_SIZE" \
    -smp "$CPU_CORES" \
    -drive "file=${DISK_PATH},if=virtio,format=qcow2" \
    -drive "file=${ISO_PATH},media=cdrom,readonly=on" \
    -boot "order=${BOOT_ORDER},menu=on" \
    -device virtio-vga \
    -nic user,model=virtio-net-pci \
    -display none \
    -vnc 0.0.0.0:0
