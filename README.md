# ZWRT-CI

中兴 ZX279133 / ZX279132 系列路由与光猫的 **GitHub Actions 云编译仓库**。

- **上游源码**：[fxfall/ZWRT](https://github.com/fxfall/ZWRT)（ImmortalWrt `v25.12.1` + Linux 7.3，默认分支 `next`；`master` 已停更，仅保留兼容）
- 本仓库**只保存编译配置、脚本与工作流**；编译时从云端拉取上游源码，源码树结构保持不变。

## 支持机型

Target 为 `zte / zx279133`，下列 profile 与上游 `target/linux/zte/image/` 中的 `Device/*` 一一对应：

| 云编译选项 | Target Profile | 机型 | 固件产物 |
|---|---|---|---|
| `zte_zxslc-sr1010` | `zte_zxslc-sr1010` | ZTE ZXSLC SR1010（双槽） | sysupgrade.bin + initramfs.itb |
| `zte_zxslc-sr1010-max` | `zte_zxslc-sr1010-max` | ZTE ZXSLC SR1010 Max | sysupgrade.bin + initramfs.itb |
| `star_sg350h` | `star_sg350h` | STAR SG350H / SG351 | sysupgrade.bin + initramfs.itb |
| `zte_f7005mv3` | `zte_f7005mv3` | ZTE ZXHN F7005MV3 | sysupgrade.bin + initramfs.itb |
| `zte_f7005tv3` | `zte_f7005tv3` | ZTE ZXHN F7005TV3 | sysupgrade.bin + initramfs.itb |
| `zte_f7015tv3` | `zte_f7015tv3` | ZTE ZXHN F7015TV3 | sysupgrade.bin + initramfs.itb |
| `zte_f7015uv3b` | `zte_f7015uv3b` | ZTE ZXHN F7015UV3b | sysupgrade.bin + initramfs.itb |
| `zte_f7615uv3b` | `zte_f7615uv3b` | ZTE ZXHN F7615UV3b | sysupgrade.bin + initramfs.itb |
| `zte_g7615` | `zte_g7615` | ZTE ZXHN G7615 | sysupgrade.bin + initramfs.itb |
| `zte_g7615av5` | `zte_g7615av5` | ZTE ZXHN G7615AV5 | sysupgrade.bin + initramfs.itb |
| `zte_g7615v2` | `zte_g7615v2` | ZTE ZXHN G7615V2（测试） | sysupgrade.bin + initramfs.itb |
| `zte_g7715v5` | `zte_g7715v5` | ZTE ZXHN G7715V5（测试，WiFi 7） | 仅 initramfs.itb |
| `cmdc_hx5-9salite` | `cmdc_hx5-9salite` | CMDC HX5-9saLite | sysupgrade.bin + initramfs.itb |
| `skyworth_sk-d840n` | `skyworth_sk-d840n` | Skyworth SK-D840N | sysupgrade.bin + initramfs.itb |
| `skyworth_sk-d849n-cu` | `skyworth_sk-d849n-cu` | Skyworth SK-D849N CU | sysupgrade.bin + initramfs.itb |

> 上游新增机型时，需要在 `configs/` 新建同名 `.config`，并在 `.github/workflows/build.yml` 的 `prepare` 矩阵中加入一项。

## 触发编译

在 Actions 页面选择 **Build ZWRT Firmware** → **Run workflow**：

- **勾选多个机型**：`Run workflow` 表单里的 `☑ ...` 勾选框可任意多选（15 个机型各一个）。只要勾了任意一个，就只编译勾中的机型，`device` 单选被忽略；一个都不勾才按 `device` 走。默认同时最多 3 个并发，避免 runner 资源不足。
- `device`：机型单选；`all` 表示全部（全部勾选框均未勾选时生效）
- `upstream_ref`：上游分支，可选 `next`（默认）/ `master`（停更分支，仅用于复现旧固件）
- `plugins`：可选插件（`none` / `common` / `all` / 空格分隔的包名）
- `scope`：`firmware` 正常出包；`toolchain-only` 仅预热缓存
- `ignore_cache`：忽略缓存强制重编
- `fwupdate`：是否编译 Web"固件更新"插件（`false` 默认关闭 / `true` 启用，指向本仓库 Release）
- `upload_release` / `prune_release`：是否发布 Release、是否清理旧资产

## 仓库结构

```
.github/workflows/build.yml   # 云编译工作流
configs/common.config         # 通用配置（含可选插件开关示例）
configs/<profile>.config      # 每个机型的 Target Profile 配置
diy-part1.sh                  # 拉取可选插件到 package/custom
diy-part2.sh                  # 时区 / 主机名 / LuCI 语言主题 / 固件版本 / WiFi 默认启用
files/                        # 自定义覆盖层，prepare-config.sh 复制到源码根
patches/                      # 额外补丁，路径与上游源码树一致
scripts/build.sh              # 本地一键编译
scripts/prepare-config.sh     # 生成 .config + 复制补丁与 files/
scripts/defconfig.sh          # 唯一一次 defconfig，并校验目标/机型
```

## 修改配置

- **增加软件包**：编辑 `configs/common.config` 或对应机型的 `configs/<profile>.config`。
- **新增机型**：在上游 `target/linux/zte/image/Makefile`（及其 `boards/*.mk`）确认 Profile 名，新建同名 `.config`，并在 `build.yml` 矩阵加入一项。
- **补丁**：按上游相对路径放到 `patches/`，例如 `patches/target/linux/zte/patches-7.3/`；构建时按相对路径覆盖同名文件。

## DIY 定制

- `diy-part1.sh`：`plugins=common` 拉 passwall / smartdns / mosdns / taskplan / nikki / fluent；`all` 拉全部插件；也可填空格分隔的包名。拉取到 `package/custom/`，源码树或 feeds 已有同名包会跳过，失败只告警不中断编译。
- **拉了包不等于会编译**：还要在 `configs/common.config` 里取消对应 `CONFIG_PACKAGE_xxx=y` 的注释。
- `diy-part2.sh`：默认时区 `CST-8 / Asia/Shanghai`（含保留配置升级的 uci-defaults）；主机名按机型生成；LuCI 默认语言 zh_cn、Design 主题兜底；固件版本只追加构建时间；WiFi 首次开机默认启用（若上游 mac80211.uc 仍按无默认配置禁用）。
- 需要额外开机文件可在本仓库创建 `files/`，`prepare-config.sh` 会复制到上游源码根目录。

## 内建修复

- **G7615AV5 / G7715V5 有线 WAN 无法联网**（`patches/package/zte/zte-core/src/wan_ports.c`）：这两类机型使用 ZX279201 伴生芯片，2.5G `lan1` 网口（`zx279133-eth`，设备树带 `zte,companion-port`）的 hw_port(5) 实际是 SoC 到伴生芯片的 10GBASE-R 互联口。原版 `zx279133-wan-ports` 把 `lan1` 当 WAN 时会让驱动改写该互联口的 PPU 协议表 / `iswanport` 属性，导致网口 CPU 发送路径失效（`udhcpc` 发 discover、`tcpdump` 可见出包、`xmac_tx_frames` 增长，但对端收不到）。覆盖版 `wan_ports.c` 在检测到 `zte,companion-port` 时跳过把 `zx279133-eth` 加入 NPU WAN 角色同步，`lan1` 保持 LAN 角色并作为普通软件转发 WAN 口使用；PON / 直连 GE 口 WAN 与 `lan1` 作 LAN 口的行为不变。详见 `patches/README.md`。

## 产物与发布

- 固件目录：`bin/targets/zte/zx279133`
- 产物按构建时间重命名并生成 `sha256sums`，同时上传为 Actions artifact。
- Release 使用固定 tag `zwrt-<profile>-<ref>` 滚动更新，每个机型一个 prerelease；下载时取文件名时间戳最新的一份。
- **Web 后台"固件更新"（可选，默认不编译）**：Run workflow 选 `fwupdate=true` 才启用；此时 `configs/fwupdate.config` 追加进 `.config`、`patches/package/utils/fwupdate/` 的魔改版生效（只改了检查与识别逻辑——从本仓库按 `zwrt-<profile>-<ref>` 精确匹配对应机型的 Release，用构建时间戳（分钟精度）比对新旧；下载/校验/安装流程与上游一致）。机型与分支由 `diy-part2.sh` 在编译时写入固件的 `/etc/zwrt-profile`、`/etc/zwrt-ref`，也可用 `/etc/config/fwupdate` 的 `model`、`ref` 覆盖。构建时间戳在编译开始时生成一次并复用于文件命名，保证固件内描述时间与文件名时间一致。关闭时上述配置、补丁与标识文件均不进入固件。

## 本地编译

需要 Ubuntu/Debian 环境（上游源码要求 Perl、Python3、build-essential 等完整依赖）：

```bash
bash scripts/build.sh zte_g7615av5 next
# 可选：BUILD_DIR=/path/to/ZWRT DIY_PLUGINS=common bash scripts/build.sh ...
```
