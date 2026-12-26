$ErrorActionPreference = 'Continue'

$root    = Split-Path -Parent $PSScriptRoot
$ksuApk  = Join-Path $root 'apk\KernelSU-pico-32775.apk'
$lspApk  = Join-Path $root 'apk\LSPrivilege-632.apk'
$EXPECTED_KSU = 32775
$EXPECTED_LSP = 632
$script:serial = $null

# adb: prefer the copy bundled next to this script, fall back to one on PATH
$script:adb = Join-Path $root 'adb\adb.exe'
if (-not (Test-Path $script:adb)) {
    $onPath = Get-Command adb.exe -ErrorAction SilentlyContinue
    if (-not $onPath) { $onPath = Get-Command adb -ErrorAction SilentlyContinue }
    if ($onPath) {
        $script:adb = $onPath.Source
    } else {
        Write-Host "找不到 adb.exe：请把 Android SDK platform-tools 的 adb.exe 放到 $root\adb\，或把 adb 加入 PATH 后重试。" -ForegroundColor Red
        exit 1
    }
}

function Write-Step([string]$m) { Write-Host ""; Write-Host "=== $m ===" -ForegroundColor Cyan }
function Write-Info([string]$m) { Write-Host "    $m" }
function Write-Ok([string]$m)   { Write-Host "    [OK] $m" -ForegroundColor Green }
function Write-Warn2([string]$m){ Write-Host "    [!] $m" -ForegroundColor Yellow }

function Sh([string]$cmd) {
    $o = & $script:adb -s $script:serial shell $cmd 2>&1
    return (($o | Out-String) -replace "`r", "").Trim()
}
function Find-Device {
    $deadline = (Get-Date).AddMinutes(10)
    $sawOther = $false
    while ((Get-Date) -lt $deadline) {
        $txt = (& $script:adb devices -l 2>&1 | Out-String)
        $cands = @()
        foreach ($line in ($txt -split "`r?`n")) {
            if ($line -match '^(\S+)\s+device(\s|$)') {
                $cands += [pscustomobject]@{ Serial = $Matches[1]; Line = $line }
            }
        }
        # 只认 USB 直连的 PICO（sparrow / A9210）：网络 adb 串口（含 ":"）一律忽略，
        # 其他机型一律忽略，避免误操作手机等别的设备。
        $pico = $cands | Where-Object {
            ($_.Serial -notmatch ':') -and ($_.Line -match 'product:sparrow' -or $_.Line -match 'model:A9210')
        } | Select-Object -First 1
        if ($pico) { return $pico.Serial }
        $sawOther = ($cands | Where-Object { $_.Serial -match ':' }).Count -gt 0
        if ($sawOther) {
            Write-Warn2 "只看到网络 adb 设备（不是 USB 连接的 PICO），已忽略。请用 USB 线连接 PICO 4 Ultra 并在头显里点『允许 USB 调试』，脚本每 3 秒重试…"
        } else {
            Write-Warn2 "未检测到 USB 连接的 PICO 4 Ultra。请插上 USB 线并在头显里点『允许 USB 调试』，脚本每 3 秒重试…"
        }
        Start-Sleep -Seconds 3
    }
    throw "等待 USB 连接的 PICO 4 Ultra 超时（不会操作其他设备）。"
}
function Get-VersionCode([string]$pkg) {
    $o = Sh "dumpsys package $pkg"
    $m = [regex]::Match($o, 'versionCode=(\d+)')
    if ($m.Success) { return [int]$m.Groups[1].Value }
    return 0
}
function Test-Root {
    $o = Sh "su -c id"
    return ($o -match 'uid=0\(root\)')
}
function Test-ModuleLoaded {
    $o = Sh "cat /proc/modules"
    return ($o -match '(?m)^kernelsu\s')
}
function Get-DisplayId {
    $d = Sh "dumpsys display"
    $m = [regex]::Match($d, 'NS_APP\[org\.lsposed\.lsprivilege\]",\s*displayId\s+(\d+)')
    if ($m.Success) { return [int]$m.Groups[1].Value }
    $l = Sh "logcat -d | grep panelList"
    $m2 = [regex]::Match($l, '\{org\.lsposed\.lsprivilege,dID=(\d+),')
    if ($m2.Success) { return [int]$m2.Groups[1].Value }
    return $null
}
function Find-ExecuteButton {
    & $script:adb -s $script:serial shell "uiautomator dump /data/local/tmp/lsp_ui.xml" 2>&1 | Out-Null
    $xml = Sh "cat /data/local/tmp/lsp_ui.xml"
    if ($xml -notmatch 'org\.lsposed\.lsprivilege') { return $null }
    foreach ($m in [regex]::Matches($xml, '<node[^>]*>')) {
        $node = $m.Value
        if ($node -match 'text="执行"') {
            $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
            if ($b.Success) {
                $x1 = [int]$b.Groups[1].Value; $y1 = [int]$b.Groups[2].Value
                $x2 = [int]$b.Groups[3].Value; $y2 = [int]$b.Groups[4].Value
                return [pscustomobject]@{ X = [int](($x1 + $x2) / 2); Y = [int](($y1 + $y2) / 2) }
            }
        }
    }
    return $null
}
function Invoke-RootTrigger {
    Write-Step "获取临时 root（LSPrivilege）"
    & $script:adb -s $script:serial shell "input keyevent KEYCODE_WAKEUP" 2>&1 | Out-Null
    & $script:adb -s $script:serial shell "am start -n org.lsposed.lsprivilege/.ui.MainActivity" 2>&1 | Out-Null
    Start-Sleep -Seconds 7
    $disp = Get-DisplayId
    if ($null -eq $disp) { Write-Warn2 "未找到 LSPrivilege 窗口"; return $false }
    Write-Info "LSPrivilege 窗口在 display $disp"
    & $script:adb -s $script:serial shell "input -d $disp swipe 800 850 800 200 400" 2>&1 | Out-Null
    Start-Sleep -Milliseconds 1800
    $pos = Find-ExecuteButton
    if ($null -eq $pos) {
        & $script:adb -s $script:serial shell "input -d $disp swipe 800 500 800 380 300" 2>&1 | Out-Null
        Start-Sleep -Milliseconds 1200
        $pos = Find-ExecuteButton
    }
    if ($null -eq $pos) {
        & $script:adb -s $script:serial shell "input -d $disp swipe 800 300 800 700 400" 2>&1 | Out-Null
        Start-Sleep -Milliseconds 1200
        $pos = Find-ExecuteButton
    }
    if ($null -eq $pos) { Write-Warn2 "界面上未找到『执行』按钮"; return $false }
    Write-Info "点击『执行』按钮 ($($pos.X), $($pos.Y))"
    & $script:adb -s $script:serial shell "input -d $disp tap $($pos.X) $($pos.Y)" 2>&1 | Out-Null
    $deadline = (Get-Date).AddSeconds(90)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 3
        if (Test-Root) { Write-Ok "su 已可用（uid=0）"; return $true }
    }
    Write-Warn2 "90 秒内 su 仍未就绪"
    return $false
}

# ---------------- main ----------------
Write-Step "查找设备"
$script:serial = Find-Device
Write-Ok "设备: $script:serial (USB)"
$model   = Sh "getprop ro.product.model"
if ($model -ne 'A9210') {
    throw "连到的设备型号是 $model，不是 PICO 4 Ultra（A9210）。为安全起见已中止，未做任何改动。"
}

Write-Step "当前状态"
$release = Sh "getprop ro.build.version.release"
$uname   = Sh "uname -r"
Write-Info "型号      : $model"
Write-Info "Android   : $release"
Write-Info "内核      : $uname"
Write-Info "boot_id   : $(Sh 'cat /proc/sys/kernel/random/boot_id')"
$ksuVer = Get-VersionCode 'me.weishu.kernelsu'
$lspVer = Get-VersionCode 'org.lsposed.lsprivilege'
Write-Info "KernelSU  : $(if ($ksuVer -gt 0) { $ksuVer } else { '未安装' })"
Write-Info "LSPrivilege: $(if ($lspVer -gt 0) { $lspVer } else { '未安装' })"
Write-Info "内核模块  : $(if (Test-ModuleLoaded) { 'kernelsu 已加载' } else { '未加载' })"
Write-Info "su 可用   : $(if (Test-Root) { '是' } else { '否' })"

$items = @(
    @{ Name = 'sleep.delay';       Kind = 'prop';    Key = 'persist.psensor.sleep.delay';     Want = '-1';         Cmd = 'setprop persist.psensor.sleep.delay -1' },
    @{ Name = 'screenoff.delay';   Kind = 'prop';    Key = 'persist.psensor.screenoff.delay'; Want = '65535';      Cmd = 'setprop persist.psensor.screenoff.delay 65535' },
    @{ Name = 'sleep_by_static';   Kind = 'prop';    Key = 'persist.pvr.sleep_by_static';     Want = '0';          Cmd = 'setprop persist.pvr.sleep_by_static 0' },
    @{ Name = 'screen_off_timeout'; Kind = 'setting'; Namespace = 'system'; Key = 'screen_off_timeout'; Want = '2147483647'; Cmd = 'settings put system screen_off_timeout 2147483647' },
    @{ Name = 'sleep_timeout';     Kind = 'setting'; Namespace = 'secure'; Key = 'sleep_timeout';      Want = '-1';   Cmd = 'settings put secure sleep_timeout -1' }
)
function Get-ItemValue($it) {
    if ($it.Kind -eq 'prop') { return (Sh "getprop $($it.Key)") }
    return (Sh "settings get $($it.Namespace) $($it.Key)")
}
foreach ($it in $items) { Write-Info ("{0,-20}: {1}" -f $it.Name, (Get-ItemValue $it)) }

Write-Step "检查 / 安装组件"
if ($ksuVer -ne $EXPECTED_KSU) {
    if ($ksuVer -gt 0) {
        Write-Warn2 "当前 KernelSU ($ksuVer) 不是 PICO 配套版，卸载后安装配套版 $EXPECTED_KSU（其应用设置会被重置）"
        & $script:adb -s $script:serial uninstall me.weishu.kernelsu 2>&1 | Out-Null
        Start-Sleep -Seconds 2
    }
    Write-Info "安装 KernelSU PICO 配套管理器…"
    $r = & $script:adb -s $script:serial install -r $ksuApk 2>&1 | Out-String
    Write-Info ($r.Trim())
    if ($r -notmatch 'Success') { throw "KernelSU 安装失败: $r" }
    Write-Ok "KernelSU 已安装"
} else { Write-Ok "KernelSU PICO 配套版已安装 ($ksuVer)" }

if ($lspVer -ne $EXPECTED_LSP) {
    Write-Info "安装 LSPrivilege $EXPECTED_LSP…"
    $r = & $script:adb -s $script:serial install -r $lspApk 2>&1 | Out-String
    if ($r -notmatch 'Success') {
        Write-Warn2 "覆盖安装失败，改为卸载后安装"
        & $script:adb -s $script:serial uninstall org.lsposed.lsprivilege 2>&1 | Out-Null
        $r = & $script:adb -s $script:serial install $lspApk 2>&1 | Out-String
    }
    Write-Info ($r.Trim())
    if ($r -notmatch 'Success') { throw "LSPrivilege 安装失败: $r" }
    Write-Ok "LSPrivilege 已安装"
} else { Write-Ok "LSPrivilege 已安装 ($lspVer)" }

Write-Step "临时 root"
if (Test-Root) {
    Write-Ok "su 已可用（uid=0），无需重新触发"
} else {
    $ok = Invoke-RootTrigger
    if (-not $ok) {
        Write-Warn2 "第一次触发未成功，重试一次"
        Start-Sleep -Seconds 5
        $ok = Invoke-RootTrigger
    }
    if (-not $ok) { throw "无法获取临时 root。请确认头显处于唤醒/解锁状态后重新运行本脚本。" }
    if (-not (Test-ModuleLoaded)) { Write-Warn2 "su 可用但 /proc/modules 未看到 kernelsu，继续尝试设置" }
}

Write-Step "应用防休眠设置"
$allOk = $true
foreach ($it in $items) {
    $cur = Get-ItemValue $it
    if ($cur -eq $it.Want) {
        Write-Ok ("{0,-20} 已是目标值 {1}" -f $it.Name, $it.Want)
        continue
    }
    Write-Info ("{0,-20} {1} -> {2}，写入中…" -f $it.Name, $cur, $it.Want)
    & $script:adb -s $script:serial shell "su -c '$($it.Cmd)'" 2>&1 | Out-Null
    Start-Sleep -Milliseconds 300
    $new = Get-ItemValue $it
    if ($new -eq $it.Want) { Write-Ok ("{0,-20} 已设置" -f $it.Name) }
    else { Write-Warn2 ("{0,-20} 写入失败，当前 {1}" -f $it.Name, $new); $allOk = $false }
}

Write-Step "最终状态"
Write-Info "su      : $(Sh 'su -c id')"
Write-Info "模块    : $(if (Test-ModuleLoaded) { 'kernelsu 已加载' } else { '未加载' })"
foreach ($it in $items) { Write-Info ("{0,-20}: {1}" -f $it.Name, (Get-ItemValue $it)) }
if ($allOk) { Write-Host ""; Write-Host "完成：临时 root 已就绪，防休眠设置已确认。" -ForegroundColor Green }
else { Write-Host ""; Write-Host "部分设置写入失败，请查看上面的提示。" -ForegroundColor Yellow }
