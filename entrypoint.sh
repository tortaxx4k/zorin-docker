#!/bin/sh
set -eu

STORAGE_DIR="${STORAGE_DIR:-/storage}"
ISO_PATH="${ISO_PATH:-${STORAGE_DIR}/zorin-os.iso}"
ISO_URL="${ISO_URL:-https://zrn.co/18core64}"
DISK_PATH="${DISK_PATH:-${STORAGE_DIR}/zorin.qcow2}"
DISK_SIZE="${DISK_SIZE:-64G}"
RAM_SIZE="${RAM_SIZE:-auto}"
CPU_CORES="${CPU_CORES:-auto}"
BOOT_ORDER="${BOOT_ORDER:-cd}"

count_cpu_list() {
    awk -F, '{
        count = 0
        for (i = 1; i <= NF; i++) {
            split($i, range, "-")
            count += range[2] ? range[2] - range[1] + 1 : 1
        }
        print count
    }' "$1"
}

detect_cpu_cores() {
    cores="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"

    for cpuset_file in /sys/fs/cgroup/cpuset.cpus.effective /sys/fs/cgroup/cpuset/cpuset.cpus; do
        if [ -r "$cpuset_file" ]; then
            cpuset_cores="$(count_cpu_list "$cpuset_file")"
            if [ "$cpuset_cores" -gt 0 ] && [ "$cpuset_cores" -lt "$cores" ]; then
                cores="$cpuset_cores"
            fi
            break
        fi
    done

    if [ -r /sys/fs/cgroup/cpu.max ]; then
        read -r quota period < /sys/fs/cgroup/cpu.max
        if [ "$quota" != "max" ] && [ "$period" -gt 0 ]; then
            quota_cores=$((quota / period))
            [ "$quota_cores" -gt 0 ] || quota_cores=1
            [ "$quota_cores" -lt "$cores" ] && cores="$quota_cores"
        fi
    elif [ -r /sys/fs/cgroup/cpu/cpu.cfs_quota_us ] && [ -r /sys/fs/cgroup/cpu/cpu.cfs_period_us ]; then
        read -r quota < /sys/fs/cgroup/cpu/cpu.cfs_quota_us
        read -r period < /sys/fs/cgroup/cpu/cpu.cfs_period_us
        if [ "$quota" -gt 0 ] && [ "$period" -gt 0 ]; then
            quota_cores=$((quota / period))
            [ "$quota_cores" -gt 0 ] || quota_cores=1
            [ "$quota_cores" -lt "$cores" ] && cores="$quota_cores"
        fi
    fi

    [ "$cores" -gt 0 ] || cores=1
    echo "$cores"
}

detect_ram_size() {
    host_memory_mb="$(awk '/MemTotal:/ { print int($2 / 1024) }' /proc/meminfo)"
    memory_limit_mb=0

    for limit_file in /sys/fs/cgroup/memory.max /sys/fs/cgroup/memory/memory.limit_in_bytes; do
        if [ -r "$limit_file" ]; then
            read -r limit < "$limit_file"
            case "$limit" in
                ''|max) continue ;;
            esac
            if [ "$limit" -lt 9000000000000000000 ] 2>/dev/null; then
                candidate_mb=$((limit / 1048576))
                if [ "$candidate_mb" -gt 0 ] &&
                    { [ "$memory_limit_mb" -eq 0 ] || [ "$candidate_mb" -lt "$memory_limit_mb" ]; }; then
                    memory_limit_mb="$candidate_mb"
                fi
            fi
        fi
    done

    if [ "$memory_limit_mb" -gt 0 ] && [ "$memory_limit_mb" -lt "$host_memory_mb" ]; then
        host_memory_mb="$memory_limit_mb"
    fi

    guest_memory_mb=$((host_memory_mb * 3 / 4))
    [ "$guest_memory_mb" -ge 512 ] || guest_memory_mb=512
    echo "${guest_memory_mb}M"
}

if [ "$CPU_CORES" = "auto" ]; then
    CPU_CORES="$(detect_cpu_cores)"
    echo "Automatically allocated ${CPU_CORES} CPU cores."
fi

if [ "$RAM_SIZE" = "auto" ]; then
    RAM_SIZE="$(detect_ram_size)"
    echo "Automatically allocated ${RAM_SIZE} RAM (75% of the available memory)."
fi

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
