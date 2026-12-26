# PICO 4 Ultra 国行（A9210 / sparrow）临时 root + 防休眠 一键工具

面向 **PICO 4 Ultra 国行**（PICO OS 5.15.8.U，Android 14）的 Windows 一键工具：插 USB 线，
双击 `run-windows.bat`，自动读状态 → 缺组件就装 → 取临时 root → 把休眠相关设置改成"不灭屏"。

本工具是 `NKU100/LSPrivilege` fork 的附加物，不改动上游 LSPrivilege 的任何代码。

## 实测通过的组合

| 项目 | 值 |
| --- | --- |
| 设备 | PICO 4 Ultra 国行，型号 `A9210`（`sparrow`） |
| 系统 | PICO OS `5.15.8.U`，Android 14 |
| 内核 | `5.10.198-perf-g49587cd7a509-ab176` |
| 系统指纹 | `Pico/sparrow/sparrow:14/UKQ1.240321.001/1791402274:user/dev-keys` |
| KernelSU 管理器 | PICO 配套版 `v3.3.2-8-g45deccab`（versionCode `32775`），签名 `CN=NKU100 KernelSU PICO CN` |
| LSPrivilege | `v1.2 (632)`，`arm64-v8a` |
| 加载的内核模块 | `android12-5.10-pico-ab176-uapi7.ko`（447,584 字节，SHA-256 `60b1d2f92588560ea47c7d09e55d4ba36279c1c3b5e163e4b98c68579076c227`） |

**实测结果（2026-12-26，真机）**

- LSPrivilege 界面显示"受支持 / 配置已就绪"，点击一次"执行"即成功。
- 日志：W1 SELinux → permissive，W2 子进程 `uid 0`，Zygote 交接，`ksud late-load --module` 退出码 0。
- `/proc/modules`：`kernelsu 249856 1 - Live`。
- `su -c id` → `uid=0(root) gid=0(root) context=u:r:ksu:s0`。
- SELinux 恢复 `Enforcing`，设备未重启（boot_id 不变）。
- KernelSU 管理器显示"工作中 [越狱模式]"。

## 脚本做的事情

1. **只认 USB 直连的 PICO**（`product:sparrow` / `model:A9210`）。网络 adb 设备（串口含 `:`）、
   其他机型一律忽略；找不到 PICO 就等待，不会去操作手机之类的设备。
2. 打印当前状态：型号、Android 版本、内核 `uname -r`、boot_id、KernelSU / LSPrivilege 版本、
   `kernelsu` 模块是否加载、`su` 是否可用、五项设置的当前值。
3. **缺什么装什么**：
   - KernelSU 管理器不是 `32775` → 卸载后安装 PICO 配套版（注意：会清掉 KernelSU 管理器自身的应用数据）；
   - LSPrivilege 未安装或不是 `632` → 安装/覆盖安装（失败则卸载重装）。
4. **没有 root 才取**：唤醒屏幕 → 启动 LSPrivilege → 找到它的虚拟 display → 滑动页面
   → 从 UI 树里找到"执行"按钮并点击 → 最多等 90 秒 `su` 可用；失败重试一次。
   已有 `su` 时跳过这一步。
5. **设置防休眠**（不一致才写，写完逐项复核）：

| 名字 | 实际位置 | 目标值 |
| --- | --- | --- |
| `sleep.delay` | 属性 `persist.psensor.sleep.delay` | `-1` |
| `screenoff.delay` | 属性 `persist.psensor.screenoff.delay` | `65535` |
| `sleep_by_static` | 属性 `persist.pvr.sleep_by_static` | `0` |
| `screen_off_timeout` | `Settings.System` | `2147483647` |
| `sleep_timeout` | `Settings.Secure` | `-1` |

前三个是 PICO 的系统属性（在 PICO 的 `SystemExt` / 设置 APK 里核对过写法），不是普通的
`settings get` 键，所以用 `setprop` 写入；后两个用 `settings put`。

## 使用方法

1. 从本仓库的 [Releases](../../../releases) 下载 `PICO4Ultra-LSPrivilege-Toolkit.zip` 并解压
   （压缩包内已带 Windows 版 `adb.exe`、两个 APK 和脚本）。
   也可以只用本目录的脚本：把 `adb.exe` 放到 `tools/pico-toolkit/adb/`，或确保 `adb` 在 PATH 里，
   再把两个 APK 放到 `tools/pico-toolkit/apk/`：
   - `apk/LSPrivilege-632.apk`（本仓库 tag `pico-cn-632` 构建，SHA-256
     `06aa3051a002748e351c3c11a8b13af5a6c412ff4835166afabd5e169fc6a532`）
   - `apk/KernelSU-pico-32775.apk`（来自
     [`NKU100/KernelSU` release `pico-ab176-lateload-20261215`](https://github.com/NKU100/KernelSU/releases/tag/pico-ab176-lateload-20261215)，
     SHA-256 `d19e7b01a505db423e4154cd0fa564b6d21aba718cdfb680ba727311dda3fbaa`）
2. 用 **USB 线**把 PICO 4 Ultra 连到电脑（需要 ADB 调试；首次连接在头显里点"允许 USB 调试"）。
3. 唤醒并解锁头显（停在桌面即可），双击 `run-windows.bat`。
4. 看输出里的"最终状态"，确认 `su` 可用、五项设置都是目标值。

## 注意事项

- **临时 root = late-load 内核模块，重启后失效**。重启后重新双击 `.bat` 即可恢复。
- 脚本运行时会驱动头显界面（唤醒、切到 LSPrivilege、滑动、点击"执行"），过程中不要遮挡其窗口。
- 它是给**国行 5.15.8.U（ab176）**准备的；其他固件版本、国际版不在范围内。
- 仅安装、取 root、写设置；不做备份，也不动 BL / 系统分区。

## 验证记录

真机门禁记录见 [`docs/analysis/device-gates/PICO-TOOLKIT-01-20261226-cn-ab176-pass.md`](../../docs/analysis/device-gates/PICO-TOOLKIT-01-20261226-cn-ab176-pass.md)。
脚本本身还验证过三条路径：

- 无 root 时：识别设备 → 找到 display 6 → 点击"执行" → `su` 可用；
- 已有 root 时：跳过触发，直接核对设置；
- 设置不一致时：把 `sleep.delay` 临时改成 `-2`，脚本检测到后自动改回 `-1`。

---

### English summary

Windows one-click toolkit for **PICO 4 Ultra China** (A9210 / `sparrow`, PICO OS 5.15.8.U,
kernel `5.10.198-perf-g49587cd7a509-ab176`): connect the headset **via USB** and run
`run-windows.bat`. It reports device state, installs the PICO-paired KernelSU manager
(`v3.3.2-8-g45deccab`, 32775) and LSPrivilege `1.2 (632)` when missing, triggers LSPrivilege's
"Run" button to late-load the `ab176` UAPI 7 kernel module (obtaining temporary root), then sets
and verifies the anti-sleep settings listed above. Network-ADB devices and other models are
ignored on purpose. Tested on hardware (see the gate record linked above).
