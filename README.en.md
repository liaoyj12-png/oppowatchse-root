# OPPO Watch 2 / Watch SE (OWW213 · OW20W3) — A.92 Root Write-up

> Device: **OPPO Watch (`OWW213` / product `OW20W3`, Snapdragon Wear 4100 / `msm8937`)**
> Firmware: **`OWW213_11_A.92`** (kernel `4.9.193-perf+ ... Wed Feb 12 12:08:09 CST 2025`)
> Status: **verified on real hardware** (2026-12-07)

## Disclaimer

For security research on **devices you own**. Flashing partitions can brick the
device. This model has **no recovery, no fastboot and no EDL fallback**. You have
been warned.

This repository contains **no third-party binaries** (boot image, TWRP, carrier
APK, magiskpolicy). Fetch them from the upstream project — see
[docs/UPSTREAM.md](docs/UPSTREAM.md).

## Why this device is special

| Item | Value |
|---|---|
| Model / codename | `OWW213` / `OW20W3` |
| OS | ColorOS Watch V3.0, Android 8.1.0, SDK 27 |
| Build | `user` / `release-keys`, `ro.debuggable=0`, SELinux Enforcing |
| Boot state | `verifiedbootstate=orange`, `flash.locked=0` |
| **Missing** | fastboot, usable recovery, EDL fallback |
| Partitions | boot=`mmcblk0p52`, recovery=p51, system=p55, vendor=p56, userdata=p58 |

`adb reboot bootloader` never produced a fastboot device (45s poll). The only
workable escalation is the **fastrpc (Qualcomm DSP) kernel bug** triggered by a
normal app.

## How it works

1. A carrier app (`com.gc.p2`, with `libp2probe.so`) triggers a UAF in the
   `adsprpc` driver via `/dev/adsprpc-smd`, shaped with kgsl sprays and
   `setxattr`/`poll` heap grooming.
2. It rotates the process credentials to `init_cred`, yielding `uid=0` in the
   `u:r:kernel:s0` domain.
3. That process runs `execve("/data/local/tmp/x")` — the only user-controlled
   entry point.
4. Our payload writes a patched `boot` image, which sets `ro.debuggable=1`,
   `service.adb.root=1`, `service.adb.tcp.port=5555`, appends
   `androidboot.selinux=permissive`, and runs `magiskpolicy --live` at
   `sys.boot_completed=1` so `setenforce` works both ways.
5. After a reboot adbd runs as root.

## Firmware gate

The chain hardcodes kernel addresses (`0xc14e862c`, `do_sys_poll+0x144@0xc02abd80`,
`setxattr+0x7c@0xc02bdda8`) taken from the A.89/A.92 kernel. On A.83 the device
**panics instantly** (`panic_on_oops=1`). Verify all three before starting:

```bash
adb shell getprop ro.build.display.id          # contains A.92
adb shell getprop ro.bootimage.build.date.utc  # 1739333172
adb shell cat /proc/version                    # Wed Feb 12 12:08:09 CST 2025
```

## Usage

```bash
adb install -r ea0.apk
adb push boot_wifiadb_v7_policy_a92.img /data/local/tmp/boot_debuggable_v2.img
adb push magiskpolicy_arm32 /data/local/tmp/magiskpolicy
adb push scripts/payload_both.sh /data/local/tmp/x && adb shell chmod 755 /data/local/tmp/x
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/hunt.ps1 -Serial <serial>
```

Success rate is ~2% per attempt; each attempt reboots the watch. Expect 20-60
attempts.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify.ps1
```

Expected: `uid=0(root)`, `ro.debuggable=1`, `service.adb.tcp.port=5555`, `Permissive`.

## Rollback

The in-window backup of the stock boot **fails** (`Required key not available`,
because `/data/local/tmp` is FBE-encrypted). To go back to stock you need the
official A.92 `boot.img`:

```bash
adb push stock_boot.img /data/local/tmp/stock_boot.img
adb shell "setenforce 0"
adb shell "dd if=/data/local/tmp/stock_boot.img of=/dev/block/bootdevice/by-name/boot bs=1048576"
adb shell sync && adb reboot
```

## Gotchas

1. **ADB authorization is not persistent** unless "Always allow" is checked.
   Even then, a **cold boot drops it**; a warm reboot keeps it.
2. **Backup inside the window fails** (FBE). The boot flash itself succeeds.
3. **A.83 panics immediately** — it is not "just unlucky", the addresses are wrong.
4. **First boot after flashing may hang** (screen on, adb offline). Force-reboot
   once with a 12s side-button hold; it boots normally after that.

## Credits

Exploit chain, boot images, TWRP and the carrier APK come from
**[lokkl-LZY/oppowatch2-root](https://github.com/lokkl-LZY/oppowatch2-root)**
(Apache-2.0). This repo only ships our own orchestration and the field notes.

## License

MIT for our scripts and docs. Upstream binaries keep their Apache-2.0 license.
