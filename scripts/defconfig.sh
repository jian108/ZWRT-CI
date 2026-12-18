#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection.
# Usage: bash scripts/defconfig.sh <source_dir> [profile]
set -euo pipefail

SRC="${1:-$(pwd)}"
EXPECT_PROFILE="${2:-}"
cd "$SRC"

make defconfig

grep -q '^CONFIG_TARGET_zte=y' .config || {
  echo "::error::目标平台未选中 CONFIG_TARGET_zte"; exit 1; }
grep -q '^CONFIG_TARGET_zte_zx279133=y' .config || {
  echo "::error::Subtarget 未选中 CONFIG_TARGET_zte_zx279133"; exit 1; }

N=$(grep -c '^CONFIG_TARGET_zte_zx279133_DEVICE_.*=y' .config || true)
if [ "$N" -ne 1 ]; then
  echo "::error::应只选中 1 个机型，实际 $N 个"
  grep '^CONFIG_TARGET_zte_zx279133_DEVICE_' .config || true
  exit 1
fi

SELECTED=$(grep '^CONFIG_TARGET_zte_zx279133_DEVICE_.*=y' .config)
if [ -n "$EXPECT_PROFILE" ]; then
  grep -q "^CONFIG_TARGET_zte_zx279133_DEVICE_${EXPECT_PROFILE}=y" .config || {
    echo "::error::机型不匹配：期望 $EXPECT_PROFILE，实际 $SELECTED"; exit 1; }
fi

if [ "$EXPECT_PROFILE" = "zte_g7615" ]; then
  for symbol in CONFIG_KERNEL_DEBUG_INFO_BTF CONFIG_DWARVES CONFIG_KERNEL_CGROUPS CONFIG_KERNEL_CGROUP_BPF CONFIG_KERNEL_BPF_FS CONFIG_PACKAGE_honk CONFIG_PACKAGE_luci-app-honk CONFIG_PACKAGE_luci-i18n-daeuniverse-zh-cn CONFIG_PACKAGE_vmlinux-btf-builtin; do
    grep -q "^${symbol}=y$" .config || {
      echo "::error::G7615 Honk 配置缺失: ${symbol}=y（检查 daeuniverse feed / profile config）"; exit 1; }
  done
  echo "G7615 Honk/BTF 配置校验通过"
fi

echo "配置校验通过: $SELECTED"
