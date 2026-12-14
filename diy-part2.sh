#!/bin/bash
# ================================================================
# diy-part2.sh —— ZWRT 默认值定制
#   1) 时区 CST-8 / Asia/Shanghai（含升级保留配置的 uci-defaults）
#   2) 主机名 = 机型名
#   3) LuCI 默认语言 zh_cn / 默认主题兜底（不覆盖用户已选主题）
#   4) 固件版本只追加构建时间（不带作者）
#   5) WiFi 首次开机默认启用（若上游 ucode 仍按无默认配置禁用）
#
# 运行目录：上游源码根目录；时机：.config 已写入、make defconfig 之前。
# ================================================================

set -euo pipefail

FW_BUILD_TIME="${FW_BUILD_TIME:-}"
FW_DESC_SUFFIX="${FW_DESC_SUFFIX:-}"

echo "=========================================="
echo "默认值定制 (diy-part2.sh)"
echo "=========================================="

CFG="package/base-files/files/bin/config_generate"

# 1) 时区：改 config_generate，保证首次开机即生效
if [ -f "$CFG" ]; then
  sed -i "s/^[[:space:]]*set system\.@system\[-1\]\.timezone=.*/\t\tset system.@system[-1].timezone='CST-8'/" "$CFG"
  sed -i "s/^[[:space:]]*set system\.@system\[-1\]\.zonename=.*/\t\tset system.@system[-1].zonename='Asia\/Shanghai'/" "$CFG"
  echo "✅ config_generate 时区 -> CST-8 / Asia/Shanghai"
else
  echo "::warning::未找到 $CFG，跳过时区源码修改"
fi

# 2) 主机名：按 profile 生成
case "${PROFILE:-}" in
  zte_zxslc-sr1010)      HOSTNAME_MODEL="SR1010" ;;
  zte_zxslc-sr1010-max)  HOSTNAME_MODEL="SR1010-MAX" ;;
  star_sg350h)           HOSTNAME_MODEL="SG350H" ;;
  cmdc_hx5-9salite)      HOSTNAME_MODEL="HX5-9SALITE" ;;
  zte_f7005mv3)          HOSTNAME_MODEL="F7005MV3" ;;
  zte_f7005tv3)          HOSTNAME_MODEL="F7005TV3" ;;
  zte_f7015tv3)          HOSTNAME_MODEL="F7015TV3" ;;
  zte_f7015uv3b)         HOSTNAME_MODEL="F7015UV3B" ;;
  zte_f7615uv3b)         HOSTNAME_MODEL="F7615UV3B" ;;
  zte_g7615)             HOSTNAME_MODEL="G7615" ;;
  zte_g7615av5)          HOSTNAME_MODEL="G7615AV5" ;;
  zte_g7615v2)           HOSTNAME_MODEL="G7615V2" ;;
  zte_g7715v5)           HOSTNAME_MODEL="G7715V5" ;;
  skyworth_sk-d840n)     HOSTNAME_MODEL="SK-D840N" ;;
  skyworth_sk-d849n-cu)  HOSTNAME_MODEL="SK-D849N-CU" ;;
  *)
    HOSTNAME_MODEL=$(printf '%s' "${PROFILE:-}" \
      | sed -e 's/^zte_//; s/^star_//; s/^cmdc_//; s/^skyworth_//' \
      | tr '[:lower:]' '[:upper:]')
    ;;
esac

if [ -n "$HOSTNAME_MODEL" ] && [ -f "$CFG" ]; then
  sed -i -E "s/(set system\.@system\[-1\]\.hostname=).*/\1'${HOSTNAME_MODEL}'/" "$CFG"
  echo "✅ 默认主机名 -> $HOSTNAME_MODEL (profile=${PROFILE:-})"
fi

mkdir -p files/etc/uci-defaults

cat > files/etc/uci-defaults/99-zwrt-timezone-cn <<'EOF'
#!/bin/sh
uci -q batch <<'UCI'
set system.@system[0].zonename='Asia/Shanghai'
set system.@system[0].timezone='CST-8'
commit system
UCI
exit 0
EOF
chmod +x files/etc/uci-defaults/99-zwrt-timezone-cn

if [ -n "$HOSTNAME_MODEL" ]; then
  cat > files/etc/uci-defaults/96-zwrt-hostname <<EOF
#!/bin/sh
cur="\$(uci -q get system.@system[0].hostname)"
case "\$cur" in
  ''|OpenWrt|ImmortalWrt)
    uci -q set system.@system[0].hostname='${HOSTNAME_MODEL}'
    uci -q commit system
    ;;
esac
exit 0
EOF
  chmod +x files/etc/uci-defaults/96-zwrt-hostname
fi

# 2b) 固件更新客户端（fwupdate）用的机型/分支标识。
# 打进固件的 /etc/zwrt-profile 与 /etc/zwrt-ref，供魔改版 fwupdate.uc
# 精确匹配 Release tag：zwrt-<profile>-<ref>。保留配置升级时会随 sysupgrade 更新。
if [ "${ENABLE_FWUPDATE:-false}" = "true" ] && [ -n "${PROFILE:-}" ]; then
  printf '%s\n' "$PROFILE" > files/etc/zwrt-profile
  printf '%s\n' "${UPSTREAM_REF:-master}" > files/etc/zwrt-ref
  echo "✅ 固件更新标识 -> profile=${PROFILE} ref=${UPSTREAM_REF:-master}（fwupdate 已启用）"
fi

# 3) LuCI 语言与主题兜底：仅在用户未设置时才写，保留配置升级不覆盖
cat > files/etc/uci-defaults/98-zwrt-luci-lang-cn <<'EOF'
#!/bin/sh
lang="$(uci -q get luci.main.lang)"
case "$lang" in
  ''|auto)
    uci -q set luci.main.lang='zh_cn'
    uci -q commit luci
    ;;
esac
exit 0
EOF
chmod +x files/etc/uci-defaults/98-zwrt-luci-lang-cn

cat > files/etc/uci-defaults/97-zwrt-luci-theme <<'EOF'
#!/bin/sh
# 上游 ZWRT 默认 Design 主题；仅当主题完全未配置时兜底，不覆盖用户选择。
uci -q get luci.themes.Design >/dev/null 2>&1 && exit 0
base="$(uci -q get luci.main.mediaurlbase 2>/dev/null)"
case "$base" in
  ''|/luci-static/*) exit 0 ;;
esac
uci -q batch <<'UCI'
set luci.themes.Design=/luci-static/design
set luci.main.mediaurlbase=/luci-static/design
commit luci
UCI
exit 0
EOF
chmod +x files/etc/uci-defaults/97-zwrt-luci-theme

# 时区数据库
if [ -f .config ]; then
  pkg=zoneinfo-asia
  sed -i "/^CONFIG_PACKAGE_${pkg}=/d; /^# CONFIG_PACKAGE_${pkg} is not set/d" .config
  echo "CONFIG_PACKAGE_${pkg}=y" >> .config
fi

# 4) WiFi 首次开机启用：上游 mac80211.uc 若按 defaults 判定则改为 disabled=0
DETECT_UC="package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc"
if [ -f "$DETECT_UC" ]; then
  if grep -qF "disabled='\${defaults ? 0 : 1}'" "$DETECT_UC"; then
    sed -i "s/disabled='\${defaults ? 0 : 1}'/disabled='0'/" "$DETECT_UC"
    echo "✅ WiFi 首次开机启用：$DETECT_UC disabled -> 0"
  else
    echo "✅ WiFi 首次开机启用：$DETECT_UC 无需修改"
  fi
else
  echo "::warning::未找到 $DETECT_UC，跳过 WiFi 启用补丁"
fi

# 4b) G7615 (ZX279132) WiFi 修复，仅对 zte_g7615 机型生效：
#     a) 启用 PCIe RC0/RC1 + 对应 MSI 控制器。上游为 wired-only 禁用了
#        msi0/pcie0/msi1/pcie1，导致 MT7916 (14c3:7906) 从未被枚举。
#        msi2/pcie2/woe 保持上游原样，避免未验证的冷启动风险。
#     b) 覆盖校准热插拔脚本：默认 wlan 分区失败时，按 mtd name 定位
#        usercfg 分区再提取（G7615 出厂 EEPROM 在 usercfg 而非 wlan）。
if [ "${PROFILE:-}" = "zte_g7615" ]; then
  G7615_DTS="target/linux/zte/files/arch/arm64/boot/dts/zte/zx279132-zte-g7615.dts"
  if [ -f "$G7615_DTS" ]; then
    python3 - "$G7615_DTS" <<'PYEOF'
import sys, re
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
changed = []
for node in ('msi0', 'pcie0', 'msi1', 'pcie1'):
    pat = re.compile(r'(&' + node + r'\s*\{)(.*?)(\n\};)', re.S)
    def repl(m):
        body = m.group(2)
        if 'status = "disabled"' in body:
            body = body.replace('status = "disabled"', 'status = "okay"', 1)
            changed.append(node)
        return m.group(1) + body + m.group(3)
    s = pat.sub(repl, s, count=1)
open(p, 'w', encoding='utf-8').write(s)
print("✅ G7615 DTS 启用 PCIe/MSI:", ",".join(changed) if changed else "无需修改")
PYEOF
  else
    echo "::warning::未找到 $G7615_DTS，G7615 PCIe 未启用"
  fi

  # 直接覆盖源码树 base-files 的校准脚本（核心包，initramfs.itb 必定包含），
  # 而非 files/ 覆盖层——G7615 只出 initramfs，files/ 不一定进入镜像。
  G7615_HOTPLUG="target/linux/zte/zx279133/base-files/etc/hotplug.d/firmware/11-mt7916-caldata"
  mkdir -p "$(dirname "$G7615_HOTPLUG")"
  cat > "$G7615_HOTPLUG" <<'EOF'
#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# G7615: extract MT7916 per-unit 4 KiB EEPROM from wlan or usercfg partition.
[ -n "$FIRMWARE" ] || exit 0
[ -e "/lib/firmware/$FIRMWARE" ] && exit 0
case "$FIRMWARE" in
mediatek/mt7916_eeprom.bin|mt7916_eeprom.bin|\
mediatek/mt7915_eeprom.bin|mediatek/mt7915_eeprom_dbdc.bin) ;;
*) exit 0 ;;
esac
[ -x /usr/sbin/zte-wlan-caldata ] || exit 0

stage="/tmp/zte-wlan/${FIRMWARE##*/}"
mkdir -p "/tmp/zte-wlan" "/lib/firmware/${FIRMWARE%/*}" || exit 0

# 1) 常规机型：默认 wlan 分区
if /usr/sbin/zte-wlan-caldata -e "$stage" >/dev/kmsg 2>&1 || \
   /usr/sbin/zte-wlan-caldata -e "$stage" >/dev/null 2>&1; then
  ln -sf "$stage" "/lib/firmware/$FIRMWARE"
  exit 0
fi

# 2) G7615：出厂 EEPROM 在 usercfg 分区，按 mtd name 动态定位
for n in /sys/class/mtd/mtd*/name; do
  [ -r "$n" ] || continue
  b="$(basename "$(dirname "$n")")"
  case "$b" in *r*) continue ;; esac
  [ "$(cat "$n" 2>/dev/null)" = "usercfg" ] || continue
  dev="/dev/$b"
  if /usr/sbin/zte-wlan-caldata -i "$dev" -e "$stage" >/dev/kmsg 2>&1 || \
     /usr/sbin/zte-wlan-caldata -i "$dev" -e "$stage" >/dev/null 2>&1; then
    ln -sf "$stage" "/lib/firmware/$FIRMWARE"
    break
  fi
done
exit 0
EOF
  chmod +x "$G7615_HOTPLUG"
  echo "✅ G7615 WiFi 校准脚本已覆盖（wlan → usercfg 回退）"
fi

# 5) 固件版本信息：只追加构建时间
# 构建时间戳在编译开始时统一确定一次，写入 .zwrt_build_ts 供 build.yml 的
# 文件命名复用，保证"固件内描述时间"与"固件文件名时间"属于同一次构建，
# fwupdate 才能用分钟精度正确比对（否则开始/结束相差几十分钟会误报更新）。
NOW="$(TZ="${TZ:-Asia/Shanghai}" date '+%Y-%m-%d %H:%M:%S')"
DATE_PART="${NOW%% *}"
TIME_PART="${NOW#* }"
ZWRTS="${DATE_PART}_${TIME_PART//:/}(Shanghai)"
if [ -n "${GITHUB_WORKSPACE:-}" ]; then
  printf '%s\n' "$ZWRTS" > "$GITHUB_WORKSPACE/.zwrt_build_ts"
  echo "✅ 构建时间戳 -> $ZWRTS (供固件命名复用)"
fi
[ -z "$FW_BUILD_TIME" ] && FW_BUILD_TIME="${DATE_PART} ${TIME_PART%:??}"
VER_CODE="$(sed -n 's/^CONFIG_VERSION_CODE="\(.*\)"$/\1/p' .config 2>/dev/null || true)"
if [ -n "$VER_CODE" ]; then
  DESC_BODY='%D %V %C'
else
  DESC_BODY='%D %V'
fi
[ -z "$FW_DESC_SUFFIX" ] && FW_DESC_SUFFIX="· ${FW_BUILD_TIME}"

FW_DESC_LINE="DISTRIB_DESCRIPTION='${DESC_BODY} ${FW_DESC_SUFFIX}'"
OSREL_LINE="OPENWRT_RELEASE=\"${DESC_BODY} ${FW_DESC_SUFFIX}\""
export FW_DESC_LINE OSREL_LINE

RELEASE_TPL="package/base-files/files/etc/openwrt_release"
OSREL_TPL="package/base-files/files/usr/lib/os-release"
replace_line() {
  local file="$1" pattern="$2" value="$3"
  if command -v perl >/dev/null 2>&1; then
    REPLACE_FILE="$file" REPLACE_PATTERN="$pattern" REPLACE_VALUE="$value" \
      perl -i -pe 's/$ENV{REPLACE_PATTERN}/$ENV{REPLACE_VALUE}/' "$file"
  else
    REPLACE_FILE="$file" REPLACE_PATTERN="$pattern" REPLACE_VALUE="$value" \
      python3 -c 'import os,re
p=os.environ["REPLACE_FILE"]
s=open(p,encoding="utf-8").read()
s=re.sub(os.environ["REPLACE_PATTERN"],lambda m:os.environ["REPLACE_VALUE"],s,flags=re.M)
open(p,"w",encoding="utf-8").write(s)'
  fi
}

if [ -f "$RELEASE_TPL" ]; then
  replace_line "$RELEASE_TPL" '^DISTRIB_DESCRIPTION=.*' "$FW_DESC_LINE"
  echo "✅ 固件版本 -> $FW_DESC_LINE"
fi
if [ -f "$OSREL_TPL" ]; then
  replace_line "$OSREL_TPL" '^OPENWRT_RELEASE=.*' "$OSREL_LINE"
  echo "✅ os-release 已同步"
fi

echo "🎉 diy-part2.sh 完成 (hostname=${HOSTNAME_MODEL:-?})"
