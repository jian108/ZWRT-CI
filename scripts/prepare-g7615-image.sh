#!/usr/bin/env bash
# Make the G7615 CI artifact RAM-boot-only. The upstream G7615 profile inherits
# a Syzygy dual-UBI sysupgrade recipe that is unsafe on OEM U-Boot/stock layouts.
# Keep the 64-bit FIT initramfs recipe intact, but remove sysupgrade from IMAGES.
set -euo pipefail

SRC="${1:?usage: prepare-g7615-image.sh <openwrt-source-dir>}"
IMAGE_MK="$SRC/target/linux/zte/image/pon-onus.mk"
[ -f "$IMAGE_MK" ] || { echo "::error::missing $IMAGE_MK"; exit 1; }

python3 - "$IMAGE_MK" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
parent_name = "define Device/zte-zx279132-onu-syzygy\n"
child_name = "define Device/zte_g7615\n"

if parent_name not in text or child_name not in text:
    raise SystemExit("::error::G7615 Syzygy parent/profile definition not found; refusing to patch")

parent_start = text.index(parent_name)
parent_end = text.index("endef", parent_start)
parent = text[parent_start:parent_end]
if "DEVICE_DTS_CONFIG := conf@132SG" not in parent:
    raise SystemExit("::error::G7615 FIT config is not conf@132SG; refusing to patch")
if "KERNEL_INITRAMFS = kernel-bin | gzip | fit-64bit" not in parent:
    raise SystemExit("::error::G7615 parent no longer builds a 64-bit FIT initramfs; refusing to patch")

start = text.index(child_name)
end_marker = "endef"
end = text.index(end_marker, start) + len(end_marker)
block = text[start:end]

if "$(Device/zte-zx279132-onu-syzygy)" not in block:
    raise SystemExit("::error::G7615 no longer inherits the expected Syzygy parent; refusing to patch")
if "DEVICE_DTS := zx279132-zte-g7615" not in block:
    raise SystemExit("::error::G7615 DTS changed; refusing to patch")

# Idempotent: if already patched, require both overrides to be empty.
if re.search(r"^\s*IMAGES\s*:=\s*$", block, re.M):
    if not re.search(r"^\s*IMAGE/sysupgrade\.bin\s*:=\s*$", block, re.M):
        raise SystemExit("::error::G7615 has IMAGES disabled but sysupgrade override is not empty")
else:
    marker = "  DEVICE_DTS := zx279132-zte-g7615\n"
    if marker not in block:
        raise SystemExit("::error::G7615 DTS insertion marker not found")
    block = block.replace(
        marker,
        marker
        + "  # CI: RAM-boot initramfs only; never publish the inherited Syzygy sysupgrade.\n"
        + "  IMAGES :=\n"
        + "  IMAGE/sysupgrade.bin :=\n",
        1,
    )
    text = text[:start] + block + text[end:]
    path.write_text(text)

# Final verification: the 64-bit initramfs definition remains inherited and
# the flashable sysupgrade target is disabled for this CI profile.
start = text.index(child_name)
end = text.index(end_marker, start) + len(end_marker)
block = text[start:end]
assert re.search(r"^\s*IMAGES\s*:=\s*$", block, re.M)
assert re.search(r"^\s*IMAGE/sysupgrade\.bin\s*:=\s*$", block, re.M)
assert "KERNEL_INITRAMFS" not in block  # inherited unchanged from Syzygy parent
print("G7615 image policy verified: 64-bit FIT initramfs retained; sysupgrade disabled")
PY
