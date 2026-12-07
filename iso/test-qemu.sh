#!/usr/bin/env bash
# Arranca una ISO de Noga en QEMU para probarla a mano.
#
# Uso:
#   ./iso/test-qemu.sh                       # última ISO de build/iso-out
#   ./iso/test-qemu.sh --uefi                # firmware UEFI (edk2-ovmf)
#   ./iso/test-qemu.sh --disk build/noga.qcow2
#   ./iso/test-qemu.sh --iso build/iso-out/noga-....iso
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$REPO_DIR/build"
ISO=""
DISK=""
UEFI=0
KVM=1
DISPLAY_MODE=gtk
BOOT_ORDER=d
DAEMONIZE=0
VGA=std
MEMORY=4096
CPUS=4

usage() {
  cat <<'EOF'
Uso: test-qemu.sh [opciones]

  --iso RUTA      ISO a arrancar (por defecto, la última de build/iso-out)
  --disk RUTA     disco qcow2 para instalar (se crea de 24G si no existe)
  --uefi          arranca con OVMF (requiere edk2-ovmf)
  --vnc           muestra la VM por VNC en 127.0.0.1:1 (gvncviewer)
  --disk-boot     arranca primero el disco instalado (no la ISO)
  --daemonize     deja QEMU en segundo plano (usar con --vnc)
  --vga TIPO      tarjeta gráfica: std, virtio, qxl (por defecto std)
  --no-kvm        usa emulación TCG (lento; para depurar)
  --memory MB     RAM en MB (por defecto 4096)
  --cpus N        vCPUs (por defecto 4)
  -h, --help      esta ayuda
EOF
}

while (($#)); do
  case "$1" in
    --iso) ISO="$2"; shift 2 ;;
    --disk) DISK="$2"; shift 2 ;;
    --uefi) UEFI=1; shift ;;
    --vnc) DISPLAY_MODE=vnc; shift ;;
    --disk-boot) BOOT_ORDER=c; shift ;;
    --daemonize) DAEMONIZE=1; shift ;;
    --vga) VGA="$2"; shift 2 ;;
    --no-kvm) KVM=0; shift ;;
    --memory) MEMORY="$2"; shift 2 ;;
    --cpus) CPUS="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Opción desconocida: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
  printf 'Falta qemu. Instala qemu-full.\n' >&2
  exit 1
}

if [[ -z "$ISO" ]]; then
  ISO="$(find "$BUILD_DIR/iso-out" -maxdepth 1 -type f -name 'noga-*.iso' -printf '%T@ %p\n' 2>/dev/null |
    sort -nr | head -n1 | cut -d' ' -f2- || true)"
fi
if [[ -z "$ISO" || ! -f "$ISO" ]]; then
  printf 'No hay ISO. Constrúyela primero con: sudo %s/iso/build.sh\n' "$REPO_DIR" >&2
  exit 1
fi

args=(
  -machine q35,accel=kvm:tcg
  -m "$MEMORY"
  -smp "$CPUS"
  -boot "$BOOT_ORDER"
  -cdrom "$ISO"
  -device qemu-xhci
  -device usb-tablet
  -vga "$VGA"
  -name "Noga Linux (QEMU)"
  -netdev user,id=net0
  -device virtio-net-pci,netdev=net0
  -serial "file:$BUILD_DIR/qemu-serial.log"
)

if [[ "$DISPLAY_MODE" == vnc ]]; then
  args+=(-display vnc=127.0.0.1:1)
else
  args+=(-display gtk,show-cursor=on)
fi

if ((KVM)); then
  if [[ -r /dev/kvm ]]; then
    args+=(-cpu host -enable-kvm)
  else
    printf 'Aviso: /dev/kvm no está disponible; usando TCG (lento).\n' >&2
    args+=(-cpu max)
  fi
else
  args+=(-cpu max)
fi

if ((UEFI)); then
  OVMF_CODE=""
  for candidate in \
    /usr/share/edk2/x64/OVMF_CODE.4m.fd \
    /usr/share/edk2/x64/OVMF_CODE.fd \
    /usr/share/edk2-ovmf/x64/OVMF_CODE.fd \
    /usr/share/OVMF/OVMF_CODE.fd; do
    [[ -f "$candidate" ]] && { OVMF_CODE="$candidate"; break; }
  done
  if [[ -z "$OVMF_CODE" ]]; then
    printf 'Falta OVMF. Instala edk2-ovmf y vuelve a intentar.\n' >&2
    exit 1
  fi
  VARS="$BUILD_DIR/OVMF_VARS.fd"
  if [[ ! -f "$VARS" ]]; then
    cp "${OVMF_CODE/CODE/VARS}" "$VARS"
  fi
  args+=(
    -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE"
    -drive "if=pflash,format=raw,file=$VARS"
  )
fi

if ((DAEMONIZE)); then
  if [[ "$DISPLAY_MODE" != vnc ]]; then
    printf '--daemonize requiere --vnc.\n' >&2
    exit 1
  fi
  args+=(-daemonize -pidfile "$BUILD_DIR/qemu.pid")
fi

if [[ -n "$DISK" ]]; then
  mkdir -p "$(dirname "$DISK")"
  if [[ ! -f "$DISK" ]]; then
    qemu-img create -f qcow2 "$DISK" 24G >/dev/null
    printf 'Creado %s (24G).\n' "$DISK"
  fi
  args+=(-drive "file=$DISK,if=virtio,format=qcow2")
fi

printf 'Arrancando %s\n' "$ISO"
printf 'Serial: %s/qemu-serial.log\n' "$BUILD_DIR"
if [[ "$DISPLAY_MODE" == vnc ]]; then
  printf 'VNC: 127.0.0.1:1  →  gvncviewer 127.0.0.1:1\n'
fi
exec qemu-system-x86_64 "${args[@]}"
