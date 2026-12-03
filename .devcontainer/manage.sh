#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Storage Selection Logic
# Since /workspaces is often full in Codespaces, we use /tmp for the heavy lifting.
DISK_DIR="/vmdata/disks"
VM_DATA_DIR="/vmdata" # Persistent via Docker volume

SYS_DISK="$DISK_DIR/hdd.qcow2"
DATA_DISK="$DISK_DIR/data.qcow2"
VARS="$VM_DATA_DIR/OVMF_VARS.fd"
QEMU_PID="$VM_DATA_DIR/qemu.pid"
VNC_PID="$VM_DATA_DIR/websockify.pid"
LOG_DIR="$VM_DATA_DIR/logs"

WIN_ISO="${WIN_ISO:-$REPO_DIR/SERVER_EVAL_x64FRE_en-us.iso}"
VM_RAM="${VM_RAM:-8192}"
VM_CPUS="${VM_CPUS:-2}"

log() { printf '[INFO] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

check_pid() { [[ -f "$1" ]] && kill -0 "$(cat "$1")" 2>/dev/null; }

vm_start() {
    mkdir -p "$DISK_DIR" "$LOG_DIR"
    [[ -f "$WIN_ISO" ]] || die "ISO not found: $WIN_ISO"

    # Firmware
    if [[ ! -f "$VARS" ]]; then
        TEMPLATE=$(find /usr/share/OVMF -name "OVMF_VARS*.fd" | head -n 1)
        cp "$TEMPLATE" "$VARS"
        log "UEFI vars initialized."
    fi

    # Disks
    [[ -f "$SYS_DISK" ]] || { log "Creating Sys Disk..."; qemu-img create -f qcow2 "$SYS_DISK" 40G; }
    [[ -f "$DATA_DISK" ]] || { log "Creating Data Disk..."; qemu-img create -f qcow2 "$DATA_DISK" 100G; }

    # noVNC
    if ! check_pid "$VNC_PID"; then
        log "Starting noVNC..."
        nohup websockify --web=/usr/share/novnc 0.0.0.0:6080 127.0.0.1:5901 >"$LOG_DIR/vnc.log" 2>&1 &
        echo $! > "$VNC_PID"
    fi

    # QEMU
    if check_pid "$QEMU_PID"; then log "VM already running."; return 0; fi

    ACCEL="-accel tcg,thread=multi"
    CPU="-cpu max"
    [[ -c /dev/kvm ]] && { ACCEL="-accel kvm"; CPU="-cpu host"; log "KVM enabled."; }

    log "Starting QEMU..."
    nohup qemu-system-x86_64 \
        -name "Windows-Lab" -machine q35 $ACCEL $CPU \
        -smp "$VM_CPUS" -m "$VM_RAM" \
        -drive if=pflash,format=raw,readonly=on,file="$(find /usr/share/OVMF -name "OVMF_CODE*.fd" | head -n 1)" \
        -drive if=pflash,format=raw,file="$VARS" \
        -device virtio-scsi-pci,id=scsi0 \
        -drive if=none,id=sys,format=qcow2,file="$SYS_DISK" -device scsi-hd,drive=sys,bus=scsi0.0,bootindex=0 \
        -drive if=none,id=dat,format=qcow2,file="$DATA_DISK" -device scsi-hd,drive=dat,bus=scsi0.1 \
        -drive if=none,id=cd,media=cdrom,file="$WIN_ISO" -device ide-cd,drive=cd,bus=sata.1 \
        -device virtio-net-pci,netdev=n1 -netdev user,id=n1,hostfwd=tcp::3389-:3389 \
        -device qemu-xhci -device usb-tablet \
        -vnc 127.0.0.1:1 -monitor unix:"$VM_DATA_DIR/qemu.sock",server,nowait \
        >"$LOG_DIR/qemu.log" 2>&1 &
    echo $! > "$QEMU_PID"
    log "VM Started. Console: http://localhost:6080/vnc.html"
}

vm_stop() {
    [[ -f "$QEMU_PID" ]] && kill "$(cat "$QEMU_PID")" && rm "$QEMU_PID" && log "VM Stopped."
    [[ -f "$VNC_PID" ]] && kill "$(cat "$VNC_PID")" && rm "$VNC_PID" && log "noVNC Stopped."
}

case "${1:-status}" in
    start) vm_start ;;
    stop)  vm_stop ;;
    status) 
        check_pid "$QEMU_PID" && echo "VM: Running" || echo "VM: Stopped"
        df -h /tmp | awk 'NR==2 {print "Space in /tmp: " $4 " available"}'
        ;;
    *) echo "Usage: $0 {start|stop|status}" ;;
esac
