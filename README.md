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
| `zte_f7615mv3` | `zte_f7615mv3` | ZTE ZXHN F7615MV3（测试，仅 initramfs） | 仅 initramfs.itb |
| `zte_f7615mv30` | `zte_f7615mv30` | ZTE ZXHN F7615MV30（WiFi 6） | sysupgrade.bin + initramfs.itb |
| `zte_g7615` | `zte_g7615` | ZTE ZXHN G7615 | sysupgrade.bin + initramfs.itb |
| `zte_g7615av5` | `zte_g7615av5` | ZTE ZXHN G7615AV5 | sysupgrade.bin + initramfs.itb |
| `zte_g7615v2` | `zte_g7615v2` | ZTE ZXHN G7615V2（测试） | sysupgrade.bin + initramfs.itb |
| `zte_g7715v5` | `zte_g7715v5` | ZTE ZXHN G7715V5（测试，WiFi 7） | sysupgrade.bin + initramfs.itb |
| `cmdc_hx5-9salite` | `cmdc_hx5-9salite` | CMDC HX5-9saLite | sysupgrade.bin + initramfs.itb |
| `skyworth_sk-d840n` | `skyworth_sk-d840n` | Skyworth SK-D840N | sysupgrade.bin + initramfs.itb |
| `skyworth_sk-d849n-cu` | `skyworth_sk-d849n-cu` | Skyworth SK-D849N CU | sysupgrade.bin + initramfs.itb |

> 上游新增机型时，需要在 `configs/` 新建同名 `.config`，并在 `.github/workflows/build.yml` 的 `prepare` 矩阵中加入一项。

## 触发编译

在 Actions 页面选择 **Build ZWRT Firmware** → **Run workflow**：

- **勾选多个机型**：`Run workflow` 表单里的 `☑ ...` 勾选框可任意多选（17 个机型各一个）。只要勾了任意一个，就只编译勾中的机型，`device` 单选被忽略；一个都不勾才按 `device` 走。默认同时最多 8 个并发（每个任务使用独立 runner，公开仓库并发额度足够）。
- `device`：机型单选；`all` 表示全部（全部勾选框均未勾选时生效）
- `upstream_ref`：上游分支，可选 `next`（默认）/ `master`（停更分支，仅用于复现旧固件）
- `plugins`：可选插件（`none` / `common` / `all` / 空格分隔的包名）
- `scope`：`firmware` 正常出包；`toolchain-only` 仅预热缓存
- `ignore_cache`：忽略缓存强制重编
- `fwupdate`：是否编译 Web"固件更新"插件（`false` 默认关闭 / `true` 启用，指向本仓库 Release）
- `upload_release` / `prune_release`：是否发布 Release、是否清理旧资产

## 仓库结构

```
.github/workflows/build.yml            # 云编译工作流
.github/workflows/cache-keepalive.yml  # 缓存保活：每 3 天恢复一次各缓存族最新一代，防 7 天回收
.github/workflows/cache-clean.yml      # 缓存清理：每周 rollover，手动可 all/prefix/runs
configs/common.config                  # 通用配置（含可选插件开关示例）
configs/<profile>.config               # 每个机型的 Target Profile 配置
diy-part1.sh                           # 拉取可选插件到 package/custom
diy-part2.sh                           # 时区 / 主机名 / LuCI 语言主题 / 固件版本
files/                                 # 自定义覆盖层，prepare-config.sh 复制到源码根
patches/                               # 额外补丁，路径与上游源码树一致
scripts/build.sh                       # 本地一键编译
scripts/prepare-config.sh              # 生成 .config + 复制补丁与 files/
scripts/defconfig.sh                   # 唯一一次 defconfig，并校验目标/机型
scripts/build-cache.sh                 # 缓存认账助手：build_dir 戳镜像 + 工具链指纹判定 + 落地自检
scripts/cache-roll.jq                  # 缓存 rollover 族规则（clean 工作流用）
```

## 缓存维护

Actions 缓存 7 天无访问会被自动回收，`cache-keepalive.yml` 每 3 天把每个缓存族
（`zwrt-tool-*` / `zwrt-ccache-*` / `zwrt-dl-*` / 旧版 `zwrt-<ref>-*-final|early`）
最新的一条真实恢复一次以刷新访问时间；`cache-clean.yml` 每周一按同一族规则做
rollover（每族只留最新一代），也可手动选 `all` 清空缓存、`prefix` 按前缀删、
`runs` 清理构建历史。族规则统一在 `scripts/cache-roll.jq`。

编译缓存命中后的处理由 `scripts/build-cache.sh` 负责（思路来自
`qwe-qaq/Actions-OpenWrt-AN758X`）：

- **build_dir 戳镜像**：host 包（golang/rust/python 等）的 `.built/.configured/.prepared*`
  戳在 `build_dir/`，本不在缓存路径里，恢复后缺失会让 make 把整条依赖链重做（source
  模式自举一次多花 20~40 分钟）。`freeze` 把这些 0 字节戳冻进
  `staging_dir/host/.builddir-stamps`（随 `zwrt-tool-*` 缓存自动保存），`prepare` 时
  `thaw` 还原，host 包直接跳过。
- **工具链指纹判定**：工具链编好后，对核心输入（`include/version.mk` + `tools/**/Makefile`
  + `toolchain/**/Makefile`，递归含 `gcc/final` 等三级路径）算 sha256 写入
  `staging_dir/toolchain-fingerprint`（随 tool 缓存保存）。恢复后重算比对：
  一致就保留 compile 戳、完整 make 完全跳过工具链（哪怕 key 是前缀回退命中）；
  只有工具链源码真变了才删戳重编（ccache 加速），编完补存一次缓存避免重复重编。
  比"key 精确命中"精准——commit 天天变但绝大多数提交只改 DTS/驱动/LuCI，未动工具链。
- **ccache 补装**：缓存命中会跳过 `tools/install`，若那份缓存没有 `staging_dir/host/bin/ccache`，
  `Setup ccache` 步骤会补装 `tools/ccache`，仍失败则关闭 ccache，避免 `TARGET_CC` 报
  Error 127。另外 `prepare` 只刷新非 target 的 stamp，避免误让固件包跳过重编。

## 修改配置

- **增加软件包**：编辑 `configs/common.config` 或对应机型的 `configs/<profile>.config`。
- **新增机型**：在上游 `target/linux/zte/image/Makefile`（及其 `boards/*.mk`）确认 Profile 名，新建同名 `.config`，并在 `build.yml` 矩阵加入一项。
- **补丁**：按上游相对路径放到 `patches/`，例如 `patches/target/linux/zte/patches-7.3/`；构建时按相对路径覆盖同名文件。

## DIY 定制

- `diy-part1.sh`：`plugins=common` 拉 passwall / smartdns / mosdns / taskplan / nikki / fluent；`all` 拉全部插件；也可填空格分隔的包名。拉取到 `package/custom/`，源码树或 feeds 已有同名包会跳过，失败只告警不中断编译。
- **拉了包不等于会编译**：还要在 `configs/common.config` 里取消对应 `CONFIG_PACKAGE_xxx=y` 的注释。
- `diy-part2.sh`：默认时区 `CST-8 / Asia/Shanghai`（含保留配置升级的 uci-defaults）；主机名按机型生成；LuCI 默认语言 zh_cn、Design 主题兜底；固件版本只追加构建时间。WiFi 首次启用由上游 `mac80211.uc`（`disabled='0'`）负责，不再单独打补丁。
- 需要额外开机文件可在本仓库创建 `files/`，`prepare-config.sh` 会复制到上游源码根目录。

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
