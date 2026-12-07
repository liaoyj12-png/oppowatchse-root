# 技术记录：OWW213 / OW20W3 A.92 root 全过程

## 1. 设备摸底

```
ro.product.model        OWW213
ro.build.version.ota    OW20W3_11.A.92_0920_202502121205
ro.build.display.id     OWW213_11_A.92
ro.bootimage.build.date.utc 1739333172
uname                   Linux 4.9.193-perf+ #1 SMP PREEMPT Wed Feb 12 12:08:09 CST 2025 armv7l
getenforce              Enforcing
ro.boot.verifiedbootstate  orange
ro.boot.flash.locked    0
```

`ro.boot.flash.locked=0` + `verifiedbootstate=orange` 看似 BL 已解锁，但实测：

```
adb reboot bootloader
# 45 秒内 fastboot devices 始终为空
```

ABL 不接受 bootloader 模式，所以 fastboot 路线不通。recovery 也不可用（原厂 recovery 的 adbd 是关闭的）。

## 2. 为什么选 fastrpc 链

高通 DSP 的 `adsprpc` 驱动在本代固件上存在 UAF，普通 App 可通过 `/dev/adsprpc-smd` 触发。上游项目把它做成了可重复触发的链：

- 载体 App 读取 `debug.p2.*` 系列属性作为参数（目标地址、候选对象类型、喷洒大小等）；
- 通过 kgsl 对象喷洒 + `setxattr`/`poll` 堆形状制造可控释放；
- 把 `cred` 指向 `init_cred`，得到 `uid=0` 且 `u:r:kernel:s0` 的进程；
- 该进程 `execve("/data/local/tmp/x")`，执行我们放的载荷。

## 3. 关键地址是版本绑定的

链里硬编码了内核符号/偏移，例如：

```
debug.p2.tgts = 0xc14e862c
do_sys_poll+0x144 @ 0xc02abd80
setxattr+0x7c @ 0xc02bdda8
```

A.83 的内核构建于 2023-03-21，A.89 是 2024-08-22，A.92 是 2025-02-12。地址按 A.89/A.92 取值，所以在 A.83 上实测**一启动就 panic**（`panic_on_oops=1`，直接从 adb 消失）。

结论：必须先把固件升级到 A.92，并核对内核版本串逐字一致：

```
Linux version 4.9.193-perf+ (jks_apk1@ubuntu-122) (gcc version 4.9.x 20150123 (prerelease) (GCC) ) #1 SMP PREEMPT Wed Feb 12 12:08:09 CST 2025
```

## 4. 命中证据

成功的那一轮，设备侧写出的证据（`/data/local/tmp/root_proof.txt`）：

```
=== readchain root proof (in-app worker) ===
pid=2695 uid=0 euid=0
CapEff: 0000003fffffffff
...
u:r:kernel:s0
```

`u:r:kernel:s0` 说明该进程已脱离 `untrusted_app` 域，具备内核域权限——这是载荷能写块设备的前提。

## 5. 载荷设计

窗口只有十几秒，所以载荷必须极简且有序：

1. 校验待刷镜像 md5（`ab62f167…`），不符直接退出，绝不写；
2. `dd` 原厂 boot 到 `/data/local/tmp/boot_stock.img`（实测会因 FBE 失败，见下）；
3. `dd` 镜像到 `by-name/boot`；
4. `sync`；
5. 写 `flash_stage.txt` 标记。

**不做回读校验**：每多一秒都在增加写一半被打断的风险，回读放到重启后做。

## 6. 两个必须知道的坑

### 6.1 窗口内备份失败

```
dd: /data/local/tmp/boot_stock.img: Required key not available
```

`/data/local/tmp` 位于 FBE 加密的 `/data`，内核域进程（虽 uid=0）没有 CE 密钥，无法创建文件。但写 `/dev/block/...` 是成功的。所以**拿不到原厂 boot 备份**，回滚只能靠官方固件包里的 `boot.img`。

### 6.2 首启卡死

写入 v7 后第一次重启，会出现：USB 稳定枚举成 `Android Composite ADB Interface`、`adb` 长时间 `offline`、屏幕亮但卡死。这不是砖，**长按侧键 12 秒强制重启一次即可正常进入**（本次实测）。

## 7. 授权持久化

OPPO 手表的 ADB 授权默认只对当次连接有效。弹窗里必须勾选「一律允许使用这台计算机进行调试」，勾选后实测：

- 仅重启 adb 服务 → 保持授权；
- 温重启设备 → 保持授权；
- **强制冷启动（长按关机再开）→ 掉授权**，需要重新点。

这一点直接决定了无人值守磨机是否可行。

## 8. 时间线与统计

- 单发命中率约 2%（上游标称 2.2%），本次实测第 2 轮命中；
- 期间有 41 次有效开火、53 轮因设备离线空转（夜里掉了 5 小时），这是最大浪费；
- 单轮约 50 秒（重启 12s + 开机 ~15s + uptime 等待 + 开火 + 轮询）。

## 9. 最终结果

```
uid=0(root) gid=0(root)
ro.debuggable=1
service.adb.tcp.port=5555
getenforce -> Permissive
setenforce 1/0 双向可切
boot 分区 md5 = ab62f167eab2983a43bd419af600c9a3
```
