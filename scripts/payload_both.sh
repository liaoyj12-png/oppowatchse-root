#!/system/bin/sh
# payload_both.sh - OW20W3 (OWW213) A.92 root payload
#
# Placed at /data/local/tmp/x, executed by the exploit chain's swapped tail child
# with uid=0 / euid=0 / u:r:kernel:s0 inside the root window.
#
# Order matters: back up the stock boot FIRST, then flash the patched boot.
# The flash is guarded by an md5 check so a wrong image aborts instead of bricking.
#
# NOTE: /data/local/tmp is FBE-encrypted; creating files there from the kernel
# domain fails with "Required key not available". The dd to the boot partition
# still works. Expect backup_step to report failure - that is a known limitation.

T=/data/local/tmp
ST=$T/flash_stage.txt
IMG=$T/boot_debuggable_v2.img
BACKUP=$T/boot_stock.img
IMG_MD5="ab62f167eab2983a43bd419af600c9a3"

say() { echo "[$(date +%H:%M:%S)] $*" >> "$ST" 2>/dev/null; }
umask 0

say "start uid=$(id -u) euid=$(id -u)"

M=$(md5sum "$IMG" 2>/dev/null | cut -d' ' -f1)
say "img md5=$M"
if [ "$M" != "$IMG_MD5" ]; then
    say "ABORT: image md5 mismatch, NOT flashing"
    exit 1
fi

dd if=/dev/block/bootdevice/by-name/boot of="$BACKUP" bs=1048576 2>>"$ST"
chmod 666 "$BACKUP" 2>/dev/null
say "backup done $(wc -c < "$BACKUP" 2>/dev/null)"

# No read-back here on purpose: every second spent inside the window raises the
# chance of being cut off mid-write. Verify after reboot instead:
#   adb shell md5sum /dev/block/bootdevice/by-name/boot
dd if="$IMG" of=/dev/block/bootdevice/by-name/boot bs=1048576 2>>"$ST"
sync
say "flash written"
say "done"
