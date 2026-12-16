#!/usr/bin/env bash
# =============================================================
# build-cache.sh —— 构建缓存助手（移植自 qwe-qaq/Actions-OpenWrt-AN758X
#                    的 scripts/pwrt-cache.sh，按 ZWRT-CI 缓存结构适配）
#
#   本仓库缓存拆成三份：
#     tool-key   = zwrt-tool-<ref>-<commit>   host*/tool* 目录
#     ccache-key = zwrt-ccache-<ref>-<run>-a<n>  .ccache
#     dl-key     = zwrt-dl-<ref>-<week>       dl
#   这里只负责 tool-key 那一份的「恢复后认账」与「build_dir 戳镜像」，
#   ccache 与 dl 由工作流里独立的 restore/save 步骤处理。
#
#   子命令：
#     prepare <dir>   恢复缓存后：还原 build_dir 戳 + 刷新非 target 的
#                     stamp + 写 tmp/.build + 按精确命中区分处理
#                     tools/toolchain 的 compile 戳 + 落地自检
#     freeze <dir>    把 build_dir/host* 的 .built/.configured/.prepared*
#                     戳冻结到 staging_dir/host/.builddir-stamps
#                     （落在 host* 缓存路径里，随缓存自动保存）
#     status <dir>    打印体积与戳统计，便于日志排查
#
#   环境变量：
#     CACHE_EXACT  true  = 精确命中（缓存就是当前提交编出来的），保留
#                          tools/toolchain compile 戳让 world 跳过；
#                  false = 前缀回退（可能是旧提交），删掉两个 compile 戳
#                          迫使 make 重编，由 ccache 加速。
# =============================================================

set -u

CMD="${1:-}"
OW="${2:-$PWD}"

HOST_STAMP_MIRROR="staging_dir/host/.builddir-stamps"

die() { echo "::error::$*"; exit 1; }

# ---------------------------------------------------------------
# freeze —— 把 host 包的 build_dir 戳冻进缓存路径
#
#   include/host-build.mk 把 host 包的四个戳拆在两处：
#     INSTALLED  = staging_dir/hostpkg/stamp/.<pkg>_installed   ✅ 跟缓存走
#     BUILT      = build_dir/host/<pkg>/.built                  ❌ 不在缓存
#     CONFIGURED = build_dir/host/<pkg>/.configured             ❌
#     PREPARED   = build_dir/host/<pkg>/.prepared_<md5>         ❌
#   依赖链 installed ← built ← configured ← prepared。
#   build_dir 不缓存 → 恢复后 built 层缺失 → make 认为没编过 → 整条链重做
#   （golang/rust 自举实测多花 20~40 分钟、多写 13~14 GB）。
#
#   所以只把「戳」冻进缓存，不冻内容：staging_dir 里已有 installed 产物，
#   缺的只是「我做过了」这个证据。戳全是 0 字节空文件，体积可忽略。
#   ⚠ 镜像放 staging_dir/host/.builddir-stamps：host* 本来就在缓存路径里，
#     actions/cache 自动带上，不用改 workflow 的 with.path。
# ---------------------------------------------------------------
cmd_freeze() {
  cd "$OW" || die "无法进入 $OW"

  rm -rf "$HOST_STAMP_MIRROR"
  mkdir -p "$HOST_STAMP_MIRROR"

  local n=0 rel
  while IFS= read -r -d '' f; do
    rel="${f#./}"
    mkdir -p "$HOST_STAMP_MIRROR/$(dirname "$rel")"
    cp -a "$f" "$HOST_STAMP_MIRROR/$rel" 2>/dev/null || continue
    n=$((n + 1))
  done < <(find build_dir/host build_dir/hostpkg \
             -maxdepth 2 -type f \
             \( -name '.prepared*' -o -name '.configured' -o -name '.built' \) \
             -print0 2>/dev/null)

  echo "已冻结 build_dir 戳 $n 个（$(du -sh "$HOST_STAMP_MIRROR" 2>/dev/null | cut -f1)）-> $HOST_STAMP_MIRROR"
  [ "$n" -gt 0 ] || echo "::warning::一个戳都没找到 —— build_dir 可能已被清理，下一轮仍会自举"

  local pkgs
  pkgs=$(cd "$HOST_STAMP_MIRROR" && find . -mindepth 3 -name '.built' -printf '%h\n' 2>/dev/null \
         | sed 's#^\./##' | sort -u | head -20 | tr '\n' ' ')
  [ -n "$pkgs" ] && echo "  覆盖的 host 包: $pkgs"
}

thaw_host_stamps() {
  [ -d "$HOST_STAMP_MIRROR" ] || { echo "无 build_dir 戳镜像，跳过还原"; return 0; }

  local n=0 rel
  while IFS= read -r -d '' f; do
    rel="${f#./}"
    mkdir -p "$(dirname "$rel")"
    cp -a "$HOST_STAMP_MIRROR/$rel" "$rel" 2>/dev/null || continue
    n=$((n + 1))
  done < <(cd "$HOST_STAMP_MIRROR" && find . -type f -print0)

  if [ "$n" -gt 0 ]; then
    echo "已还原 build_dir 戳 $n 个 —— 这些 host 包 make 会跳过，不再自举"
  else
    echo "::warning::戳镜像存在但还原了 0 个，本轮仍会自举"
  fi
}

# ---------------------------------------------------------------
# host_self_check —— 落地校验：这份缓存到底能省掉什么
# ---------------------------------------------------------------
host_self_check() {
  local miss=""
  [ -x staging_dir/host/bin/gcc ] || miss="$miss gcc"

  local go_hit rustc_hit cargo_hit
  go_hit=$(find staging_dir -path '*/bin/go'    \( -type f -o -type l \) 2>/dev/null | head -1)
  rustc_hit=$(find staging_dir -path '*/bin/rustc' \( -type f -o -type l \) 2>/dev/null | head -1)
  cargo_hit=$(find staging_dir -path '*/bin/cargo' \( -type f -o -type l \) 2>/dev/null | head -1)

  echo "=== host 工具链自检 ==="
  probe_bin() {
    local name="$1" p="$2"
    if [ -z "$p" ]; then echo "  $name : 不存在"; return 0; fi
    if [ -L "$p" ] && [ ! -e "$p" ]; then
      echo "  $name : ❌ 悬空符号链接 -> $(readlink "$p")"
    elif [ -L "$p" ]; then
      echo "  $name : 符号链接 -> $(readlink "$p")"
    else
      echo "  $name : 真实文件 $p"
      "$p" --version 2>/dev/null | head -1 | sed 's/^/          /' || true
    fi
  }
  probe_bin gcc   "$([ -x staging_dir/host/bin/gcc ] && echo staging_dir/host/bin/gcc)"
  probe_bin go    "$go_hit"
  probe_bin rustc "$rustc_hit"
  probe_bin cargo "$cargo_hit"

  local nbuilt nconf nprep ninst
  nbuilt=$(find build_dir/host build_dir/hostpkg -maxdepth 2 -type f -name '.built'      2>/dev/null | wc -l)
  nconf=$( find build_dir/host build_dir/hostpkg -maxdepth 2 -type f -name '.configured' 2>/dev/null | wc -l)
  nprep=$( find build_dir/host build_dir/hostpkg -maxdepth 2 -type f -name '.prepared*'  2>/dev/null | wc -l)
  ninst=$(find staging_dir/host/stamp staging_dir/hostpkg/stamp -maxdepth 1 -type f -name '*_installed' 2>/dev/null | wc -l)
  echo "  host 戳 installed=$ninst（staging_dir）  built=$nbuilt configured=$nconf prepared=$nprep（build_dir）"

  if [ "$ninst" -gt 0 ] && [ "$nbuilt" -eq 0 ]; then
    echo "::warning::host 包只有 installed 戳、build_dir 的 built 戳一个都没有 ——"
    echo "          make 会重跑 installed←built←configured←prepared 整条链"
  elif [ "$nbuilt" -gt 0 ]; then
    echo "✅ build_dir 的 built 戳也在，host 包的自举会整段跳过"
  fi

  if [ -n "$miss" ]; then
    echo "::warning::恢复出来的缓存缺:$miss —— host 工具链不完整，本次仍会补编"
  fi
}

# ---------------------------------------------------------------
# prepare —— 恢复缓存之后的「让 make 认账」步骤
#
#   ⚠ 范围只到「非 target」：
#     staging_dir/host/stamp、hostpkg/stamp、toolchain-*/stamp 是 host 侧
#     产物，恢复后本就当作已装好；而 staging_dir/target-*/stamp 是固件包
#     安装标记，碰了就会让 target 侧包不重编 —— 那是错的。
# ---------------------------------------------------------------
cmd_prepare() {
  cd "$OW" || die "无法进入 $OW"

  # 先还原 build_dir 戳，再刷新 staging 戳 —— 顺序不能反：还原的戳要保持
  # 构建时的旧 mtime，installed 要刷成「现在」，这样 installed 才比 built 新。
  thaw_host_stamps

  local nstamp=0
  while IFS= read -r d; do
    [ -d "$d" ] || continue
    find "$d" -type f -exec touch {} + 2>/dev/null || true
    nstamp=$(( nstamp + $(find "$d" -type f 2>/dev/null | wc -l) ))
  done <<< "$(find staging_dir -type d -name stamp -not -path '*target*' 2>/dev/null)"

  # ⚠ 不直接 touch tools/toolchain 的 compile 戳：
  #   它们不是文件而是 make 变量，指向
  #     staging_dir/host/stamp/.tools_compile_*
  #     staging_dir/toolchain-*/stamp/.toolchain_compile
  #   只有「精确命中」才等于这份缓存是当前提交编出来的，tools/toolchain
  #   一定完整，保留戳让 world 跳过；前缀回退可能来自别的提交、源码已变，
  #   删戳迫使 make 重编这两步（ccache 会加速，代价可控）。
  if [ "${CACHE_EXACT:-false}" = "true" ]; then
    echo "精确命中：保留 tools / toolchain 的 compile 戳，world 会跳过这两步"
  else
    rm -f staging_dir/host/stamp/.tools_compile* 2>/dev/null || true
    for d in staging_dir/toolchain-*/stamp; do
      [ -d "$d" ] || continue
      rm -f "$d"/.toolchain_compile 2>/dev/null || true
    done
    echo "非精确命中：清掉 tools / toolchain 的 compile 戳，本轮重编（ccache 加速）"
  fi

  # 构建环境已初始化：没有它 make 会重走 prereq / prepare 阶段。
  mkdir -p tmp
  echo "1" > tmp/.build

  # 目录本身也刷一下，避免「目录比内容旧」触发不必要的重建
  find staging_dir -maxdepth 1 -type d -exec touch {} + 2>/dev/null || true
  for f in staging_dir/.prepared staging_dir/host/.prereq-build; do
    [ -f "$f" ] && touch "$f"
  done

  echo "已刷新 stamp: ${nstamp} 个（不含 target）；已写入 tmp/.build"
  host_self_check
}

cmd_status() {
  cd "$OW" || die "无法进入 $OW"
  echo "=== 缓存体积 ==="
  for d in staging_dir/host staging_dir/hostpkg .ccache dl; do
    [ -d "$d" ] && printf '%-40s %s\n' "$d" "$(du -sh "$d" 2>/dev/null | cut -f1)"
  done
  echo "=== build_dir 戳镜像 ==="
  if [ -d "$HOST_STAMP_MIRROR" ]; then
    echo "$(du -sh "$HOST_STAMP_MIRROR" 2>/dev/null | cut -f1) / $(find "$HOST_STAMP_MIRROR" -type f 2>/dev/null | wc -l) 个戳"
  else
    echo "无"
  fi
  echo "=== 关键戳 ==="
  for f in tools/stamp-compile toolchain/stamp-compile tmp/.build; do
    printf '%-40s %s\n' "$f" "$([ -f "$f" ] && echo 存在 || echo 缺失)"
  done
}

case "$CMD" in
  prepare) cmd_prepare ;;
  freeze)  cmd_freeze  ;;
  status)  cmd_status  ;;
  *) echo "用法: $0 {prepare|freeze|status} <dir>"; exit 2 ;;
esac
