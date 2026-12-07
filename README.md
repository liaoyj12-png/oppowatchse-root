# OPPO Watch 2 / Watch SE (OWW213 · OW20W3) — A.92 临时/永久 Root 完整记录

> 适用设备：**OPPO Watch（型号 `OWW213`，产品代号 `OW20W3`，骁龙 Wear 4100 / `msm8937`）**
> 适用固件：**`OWW213_11_A.92`**（内核 `4.9.193-perf+ #1 SMP PREEMPT Wed Feb 12 12:08:09 CST 2025`）
> 状态：**已在实机验证成功**（2026-12-07）

---

## ⚠️ 免责声明

本项目仅用于**你自己拥有的设备**的安全研究。刷写分区有变砖风险，本设备**没有 recovery / fastboot / EDL 兜底**，操作后果自负。请完整阅读后再动手。

本项目**不包含**任何第三方二进制（boot 镜像、TWRP、载体 APK、magiskpolicy），你需要自行从上游项目获取，见 [docs/UPSTREAM.md](docs/UPSTREAM.md)。

---

## 一、这台设备的特殊性

| 项目 | 值 |
|---|---|
| 型号 / 代号 | `OWW213` / `OW20W3` |
| 系统 | ColorOS Watch V3.0 · Android 8.1.0 · SDK 27 |
| 构建 | `user` / `release-keys`，`ro.debuggable=0`，SELinux Enforcing |
| 启动 | `verifiedbootstate=orange`、`flash.locked=0`（BL 解锁） |
| **但没有** | fastboot、可用的 recovery、EDL 兜底 |
| 分区 | boot=`mmcblk0p52`，recovery=p51，system=p55，vendor=p56，userdata=p58 |

`adb reboot bootloader` 实测 45 秒内不出现任何 fastboot 设备——这台表的 ABL 不接受 bootloader 模式。所以**唯一可行的提权路径是 fastrpc（高通 DSP）内核漏洞链**，由普通 App 触发。

## 二、原理（简述）

1. 载体 App（`com.gc.p2`，含 `libp2probe.so`）通过 `/dev/adsprpc-smd` 触发 fastrpc 驱动的 UAF，配合 kgsl（GPU）对象喷洒与 `setxattr`/`poll` 等堆形状，最终把 `cred` 换成 `init_cred`，得到 `uid=0`、`u:r:kernel:s0` 的内核域进程。
2. 该进程通过 `execve("/data/local/tmp/x")` 执行你放置的载荷 —— 这是**唯一的用户可控入口**。
3. 载荷在 root 窗口内把打过补丁的 boot 镜像写入 boot 分区；补丁内容：`ro.debuggable=1`、`service.adb.root=1`、`service.adb.tcp.port=5555`、内核命令行追加 `androidboot.selinux=permissive`，并在 `sys.boot_completed=1` 时执行 `magiskpolicy --live` 放开 `setenforce`。
4. 重启后 adbd 直接以 root 运行。

## 三、为什么必须 A.89 / A.92

漏洞链把内核符号地址硬编码在 `.so` 与启动参数里，例如：

```
0xc14e862c                       # debug.p2.tgts
do_sys_poll+0x144@0xc02abd80
setxattr+0x7c@0xc02bdda8
```

这些值对应 A.89/A.92 的内核布局。**在 A.83 上实测：一启动就 panic 重启**（`panic_on_oops=1`），所以 A.83 无法使用本方案，必须先升级到 A.92。

判断依据（必须三项全对）：

```bash
adb shell getprop ro.build.display.id          # 含 A.92
adb shell getprop ro.bootimage.build.date.utc  # 1739333172
adb shell cat /proc/version                    # Wed Feb 12 12:08:09 CST 2025
```

## 四、操作步骤

### 1. 准备

- 手表：升级到 A.92、开启 USB 调试、**授权时务必勾选「一律允许使用这台计算机进行调试」**（不勾选的话每次重启都要重新点，实测确认过）。
- 电脑：platform-tools、Git Bash 或 PowerShell。
- 从上游获取：`ea0.apk`、`boot_wifiadb_v7_policy_a92.img`、`magiskpolicy_arm32`。

### 2. 推送文件

```bash
adb push ea0.apk /data/local/tmp/ea0.apk
adb shell pm install -r /data/local/tmp/ea0.apk
adb push boot_wifiadb_v7_policy_a92.img /data/local/tmp/boot_debuggable_v2.img
adb shell md5sum /data/local/tmp/boot_debuggable_v2.img   # 期望 ab62f167eab2983a43bd419af600c9a3
adb push magiskpolicy_arm32 /data/local/tmp/magiskpolicy
adb shell chmod 755 /data/local/tmp/magiskpolicy
```

### 3. 放载荷

把 [scripts/payload_both.sh](scripts/payload_both.sh) 推到 `/data/local/tmp/x` 并 `chmod 755`。

> 该载荷在 root 窗口内**先 dd 出原厂 boot 到 `/data/local/tmp/boot_stock.img`，再写入 v7**；写前校验镜像 md5，不符即中止。

### 4. 磨机

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/hunt.ps1 -Serial <你的序列号>
```

每轮：重启 → 等开机与 uptime → 设置 `debug.p2.*` 参数 → 拉起载体 App → 轮询命中证据。
单发命中率约 2%，实测第 2 轮即命中（运气）。

### 5. 验证

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify.ps1
```

期望：`uid=0(root)` / `ro.debuggable=1` / `service.adb.tcp.port=5555` / `Permissive`。

## 五、回滚

本方案**没有在窗口内成功备份原厂 boot**（见下节坑位），回滚需要原厂 A.92 的 `boot.img`：

```bash
adb push stock_boot.img /data/local/tmp/stock_boot.img
adb shell "setenforce 0"
adb shell "dd if=/data/local/tmp/stock_boot.img of=/dev/block/bootdevice/by-name/boot bs=1048576"
adb shell sync && adb reboot
```

## 六、踩过的坑（重要）

1. **授权不持久**：弹窗里不勾「一律允许」时，只对当次连接有效。实测勾选后：仅重启 adb 服务保持授权、温重启保持授权，**但强制冷启动会掉**。
2. **窗口内备份会失败**：`dd` 到 `/data/local/tmp/boot_stock.img` 报 `Required key not available` —— `/data/local/tmp` 受 FBE 加密，内核域进程无法在那里创建文件；**而写 boot 分区的 dd 是成功的**。所以别指望在窗口内拿到原厂备份。
3. **A.83 一启动就 panic**：地址不匹配，`panic_on_oops=1` 直接重启，不是"磨得不够久"。
4. **首启可能长时间卡住**：写 v7 后第一次开机 adb 长时间 `offline`、屏幕亮但卡死；**强制重启一次即正常进入**（我们就是这么过的）。
5. **`magiskpolicy` 钩子**：只在 `sys.boot_completed=1` 执行，缺文件只会跳过该规则、不影响开机；但缺了它 `setenforce 0` 会被拒绝（会卡在 Enforcing）。

## 七、上游与致谢

- 漏洞链、boot 镜像、TWRP、载体 APK 均来自 **[lokkl-LZY/oppowatch2-root](https://github.com/lokkl-LZY/oppowatch2-root)**（Apache-2.0）。本仓库只提供我们自己的编排脚本与实测记录，不分发其二进制。
- 如需完整的"一键"流程（含 TWRP 刷入、recovery 维护通道），请直接使用上游项目。

## 八、License

本仓库的脚本与文档采用 **MIT**。上游项目的二进制与脚本遵循其各自的 Apache-2.0 许可。
