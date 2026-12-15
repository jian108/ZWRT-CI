# patches/

在此目录放置需要在编译前覆盖到上游源码的文件。

目录结构必须与上游源码树一致，例如：

```
patches/target/linux/zte/patches-7.3/0999-my-fix.patch
```

构建脚本会把这里的文件复制到拉取下来的 `openwrt/` 对应路径后再开始编译。
不需要额外补丁时保持本目录为空即可。

## 当前包含的覆盖文件

### `package/zte/zte-core/src/wan_ports.c`

基于上游 `next`（`e020f87`）的 `wan_ports.c` 修改，修复 **G7615AV5 / G7715V5（ZX279201 伴生交换芯片方案）有线 WAN 无法联网** 的问题：

- 问题现象：把 2.5G 网口 `lan1` 设为 WAN（`network.WAN.device='lan1'`）后，`udhcpc` 一直发 discover 拿不到地址；`tcpdump -i lan1` 能看到发出的 ARP/DHCP 包、`xmac_tx_frames` 计数也在涨，但上游完全收不到，`tx_packets` 停在旧值。把 `lan1` 放回 `br-lan` 当普通 LAN 口则双向正常。
- 原因：`lan1` 是 `zx279133-eth` 驱动注册的 companion netdev（`zte,companion-port`），它的 hw_port(5) 实际是 SoC 到 ZX279201 伴生芯片的 10GBASE-R 内部互联口。`zx279133-wan-ports` 把它加入 NPU WAN 角色同步后，驱动会改写该口的 PPU 协议表 / SPA `iswanport` 属性（`zx279133_direct_port_mode_write(..., 5, true)`），导致该口 CPU 发送路径失效。
- 修改：`is_eligible_wan_port()` 中，当设备树存在 `zte,companion-port` 属性时，不再把 `zx279133-eth`（companion 网口）加入 NPU WAN 角色同步请求。`lan1` 保持 LAN 角色，由 Linux 以普通软件转发方式作为 WAN 使用（功能正常，仅不走 NPU 硬件 NAT 卸载）；PON 与直连 GE 口 WAN 逻辑不变；`lan1` 在 `br-lan` 中作为 LAN 口使用时行为也不变。
- 涉及函数：新增 `dt_uses_companion_port()`；修改 `is_eligible_wan_port()`。其余与上游一致。
- 后续上游更新 `wan_ports.c` 时，可据此重新 rebase 覆盖文件（diff 很小）。
