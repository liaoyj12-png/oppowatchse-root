[CmdletBinding()]
param(
    [string]$Serial = "",
    [string]$Adb    = "adb",
    [string]$OutDir = "$PSScriptRoot\..\backup"
)

# Verifies that the patched boot actually produced a root adbd, and pulls the
# partition images that are useful if you ever want to restore something.

$ErrorActionPreference = 'Continue'
function Sh([string]$cmd) {
    if ($Serial) { ((& $Adb -s $Serial shell $cmd 2>$null | Out-String).Trim()) }
    else         { ((& $Adb shell $cmd 2>$null | Out-String).Trim()) }
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

"=== identity ==="
$id  = Sh 'id'
$dbg = Sh 'getprop ro.debuggable'
$tcp = Sh 'getprop service.adb.tcp.port'
$enf = Sh 'getenforce'
$rel = Sh 'getprop ro.build.display.id'
$kern = Sh 'cat /proc/version'

"build      : $rel"
"kernel     : $kern"
"id         : $id"
"debuggable : $dbg"
"tcp port   : $tcp"
"selinux    : $enf"

$ok = ($id -match 'uid=0') -and ($dbg -eq '1')
if ($ok) { "RESULT: ROOT OK" } else { "RESULT: NOT ROOT" }

"`n=== setenforce round trip ==="
Sh 'setenforce 1' | Out-Null
$e1 = Sh 'getenforce'
Sh 'setenforce 0' | Out-Null
$e0 = Sh 'getenforce'
"enforce=1 -> $e1"
"enforce=0 -> $e0"

"`n=== backups ==="
$dst = Join-Path $OutDir 'boot.img'
Sh 'dd if=/dev/block/bootdevice/by-name/boot of=/data/local/tmp/boot_now.img bs=1048576' | Out-Null
Sh 'chmod 666 /data/local/tmp/boot_now.img' | Out-Null
$pull = @(); if ($Serial) { $pull += @('-s', $Serial) }
& $Adb @pull pull /data/local/tmp/boot_now.img $dst 2>&1 | Select-Object -Last 1
if (Test-Path $dst) {
    "boot.img   : {0:N0} bytes  md5={1}" -f (Get-Item $dst).Length, (Get-FileHash $dst -Algorithm MD5).Hash.ToLower()
    "note: this is the PATCHED boot (the one you flashed), not the stock one."
}
