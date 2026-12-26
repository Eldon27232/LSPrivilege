# PICO-TOOLKIT-01 device gate: one-click temporary root + anti-sleep on PICO 4 Ultra China (ab176), PASS

## Scope

Verifies `tools/pico-toolkit` (Windows one-click script) end to end on a real PICO 4 Ultra
China headset: device detection over USB ADB, state reporting, component installation,
temporary-root acquisition through LSPrivilege, and the five anti-sleep settings.

- Device: PICO 4 Ultra China, model `A9210` (`sparrow`), PICO OS `5.15.8.U`, Android 14.
- Kernel: `5.10.198-perf-g49587cd7a509-ab176`.
- Fingerprint: `Pico/sparrow/sparrow:14/UKQ1.240321.001/1791402274:user/dev-keys`.
- Host: Windows 11, Windows PowerShell 5.1, ADB over **USB** (the script ignores network-ADB
  serials and non-PICO models on purpose).
- Date: 2026-12-26.

## Components under test

| Component | Version | Notes |
| --- | --- | --- |
| LSPrivilege | `v1.2 (632)`, `arm64-v8a` | built from tag `pico-cn-632`, SHA-256 `06aa3051a002748e351c3c11a8b13af5a6c412ff4835166afabd5e169fc6a532` |
| KernelSU manager | `v3.3.2-8-g45deccab` (32775), signer `CN=NKU100 KernelSU PICO CN` | from `NKU100/KernelSU` release `pico-ab176-lateload-20261215` |
| Kernel module | `android12-5.10-pico-ab176-uapi7.ko`, 447,584 bytes | SHA-256 `60b1d2f92588560ea47c7d09e55d4ba36279c1c3b5e163e4b98c68579076c227` |
| LSPrivilege binary build | `1.2+632 build 2026-12-26 05:41:01` | Windows build: JDK 21, Gradle 9.7.1, AGP 9.1.0, Android SDK platform 37.2 / build-tools 37.0.0, ONDK r30.1 (NDK 30.0.15729638 + Rust 1.97.1-nightly) |

## Settings targeted by the toolkit

| Name | Location | Target |
| --- | --- | --- |
| `sleep.delay` | system property `persist.psensor.sleep.delay` | `-1` |
| `screenoff.delay` | system property `persist.psensor.screenoff.delay` | `65535` |
| `sleep_by_static` | system property `persist.pvr.sleep_by_static` | `0` |
| `screen_off_timeout` | `Settings.System` | `2147483647` |
| `sleep_timeout` | `Settings.Secure` | `-1` |

The three property names were verified against PICO `SystemExt` (`/product/priv-app/SystemExt/SystemExt.apk`)
and the PICO settings APK (`/system/priv-app/settings/settings.apk`); they are properties, not
`settings` keys.

## Run 1: root acquisition from a clean boot

State before: device just rebooted (uptime < 2 min), KernelSU manager 32775 and LSPrivilege 632
installed, kernel module **not** loaded, `su` absent.

Script output (excerpt):

```
=== 查找设备 ===
    [OK] 设备: <USB serial>

=== 当前状态 ===
    型号      : A9210
    Android   : 14
    内核      : 5.10.198-perf-g49587cd7a509-ab176
    KernelSU  : 32775
    LSPrivilege: 632
    内核模块  : 未加载
    su 可用   : 否

=== 临时 root ===
    LSPrivilege 窗口在 display 6
    点击『执行』按钮 (800, 856)
    [OK] su 已可用（uid=0）

=== 最终状态 ===
    su      : uid=0(root) gid=0(root) groups=0(root) context=u:r:ksu:s0
    模块    : kernelsu 已加载
    sleep.delay         : -1
    screenoff.delay     : 65535
    sleep_by_static     : 0
    screen_off_timeout  : 2147483647
    sleep_timeout       : -1

完成：临时 root 已就绪，防休眠设置已确认。
```

Device-side evidence after the run:

- `/proc/modules`: `kernelsu 249856 1 - Live 0xffffffed95d8b000 (O)`.
- `su -c id`: `uid=0(root) gid=0(root) context=u:r:ksu:s0`.
- `getenforce`: `Enforcing`.
- KernelSU manager UI: "工作中 [越狱模式]", manager `v3.3.2-8-g45deccab (32775-7)`,
  kernel `5.10.198-perf-g49587cd7a509-ab176`.
- Logcat: `KernelSU: ksud::late_load: Kernel module loaded successfully!`,
  `KernelSU: welcome to KernelSU version 32775, package name me.weishu.kernelsu`.
- LSPrivilege log (`Download/lsprivilege-debug-log/.../lsprivilege-direct-0.log`):
  `ksud ready: .../libksud.so loader=kernelsu uapi=7`, `late-load exit=0`,
  `KernelSU ready`, `native exited code=0`.

No reboot occurred during the run (boot ID unchanged throughout).

## Run 2: already root

Script detects `su` and skips the trigger; it reports the settings and writes only values
that differ.

## Run 3: wrong settings are corrected

Set `persist.psensor.sleep.delay` to `-2` manually, then ran the toolkit again:

```
    sleep.delay         : -2
    sleep.delay         -2 -> -1，写入中…
    [OK] sleep.delay          已设置
    sleep.delay         : -1
```

## Device selection safety

Running the toolkit with **only** a network-ADB phone connected produces:

```
    [!] 未检测到 USB 连接的 PICO 4 Ultra。请插上 USB 线并在头显里点『允许 USB 调试』，脚本每 3 秒重试…
```

No command is issued to the network-ADB device. Additionally the script re-checks
`ro.product.model == A9210` before proceeding and aborts otherwise.

## Notes

- Temporary root is late-loaded and does not survive a reboot; re-running the toolkit after a
  reboot restores it.
- The script is scoped to the China firmware 5.15.8.U (kernel `...ab176`); other firmware
  releases and regional variants are out of scope.
