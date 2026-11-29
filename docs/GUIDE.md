# 功能移除边界与官方 ISO 定制指南

## 功能移除与保留边界

定制精简镜像时，核心原则是**只删明确不需要的功能，守住系统与常用软件的底层依赖**：

| 类别 | 建议处理 | 配套兜底 / 说明 |
| --- | --- | --- |
| **Edge 浏览器本体与更新器** | 移除 `Edge`、`EdgeUpdate` 及桌面/开始菜单快捷方式 | 写入 `EdgeUpdate` 策略防止后台自动回装；**必须保留 `Microsoft-Edge-WebView`** 供商店和第三方应用使用 |
| **OneDrive 安装器** | 移除 `OneDriveSetup.exe` 与默认用户 `Run\OneDriveSetup` | 防止首次登录自动弹出安装 |
| **Xbox / GameBar 组件** | 按需移除 Xbox 系列应用与任务 | **必须同步修复蓝牙抢焦点弹窗**：补齐 `ms-gamebar` / `ms-gamingoverlay` / `ms-gamebarservices` 空协议占位、接管 `PresenceWriter` 置 `ActivationType=0`、禁用 `AllowGameDVR` |
| **内置游戏与终端底层** | **必须保留** | 保留 `GameInputSvc`（手柄与外设驱动）、`WindowsTerminal`、应用商店、`BFE` / `mpssvc` 防火墙服务 |
| **便携调试工具（可选）** | 按需嵌入 `C:\Tools\PEA\` | 移除 Edge 后无需浏览器即可在终端输入 `pea` 联网拉取所需软件 |

---

## 官方 ISO 定制经验路径（六步标准流水线）

1. **只读解包源 ISO**：挂载源 ISO 后用 `robocopy` 拷出到临时目录并去掉只读属性，随即卸载源 ISO，确保原镜像永不被污染。
2. **挂载目标分卷**：使用 `dism /Mount-Image` 挂载 `install.wim`（通常为 Index 1）。
3. **执行功能移除与工具嵌入**：按上表边界移除目标文件并嵌入可选工具，严禁破坏保留依赖。
4. **离线注册表固化与安全卸载**：
   - 使用 `reg load` 挂载 `Windows\System32\config\SOFTWARE` 与 `Users\Default\NTUSER.DAT`。
   - 对 `TrustedInstaller` 保护的键（如 `PresenceWriter`）先接管所有权再改值。
   - **必须在 `try/finally` 中执行 `[GC]::Collect()` 并确认 `reg unload` 退出码为 `0`**，否则后续提交 WIM 必然失败。
5. **组件清理与干净导出**：
   - 执行 `dism /Cleanup-Image /StartComponentCleanup /ResetBase`（若遇挂起操作报错，自动降级为不带 `/ResetBase` 的 `/StartComponentCleanup`）。
   - `/Unmount-Image /Commit` 后，用 `dism /Export-Image` 重建 `install.wim` 与 `boot.wim`（Index 2 需加 `/Bootable`），消除 WIM 引用计数警告。
6. **双引导封包与只读验收**：
   - 使用 `oscdimg.exe` 打包 BIOS（`etfsboot.com`）+ UEFI（`efisys.bin`）双引导 ISO，并清理临时工作目录。
   - 在非管理员权限下运行 `scripts/Verify-CustomIso.ps1` 核验移除项、保留项、WIM 引用计数与离线注册表键值。

---

## 脚本速查

| 文件 | 权限 | 用途 |
| --- | --- | --- |
| [Run-AllAsAdmin.cmd](../Run-AllAsAdmin.cmd) | 管理员 | 按 `local.config.json` 一键构建定制版 ISO（含本机蓝牙弹窗修复） |
| [Resume-PackIsoAsAdmin.cmd](../Resume-PackIsoAsAdmin.cmd) | 管理员 | 若构建中途中断且 `iso_root` 已提交，从 WIM 导出与封包断点续跑 |
| [scripts/Build-CustomIso.ps1](../scripts/Build-CustomIso.ps1) | 管理员 | 离线挂载、移除冗余功能、固化注册表、导出与封包主脚本 |
| [scripts/Verify-CustomIso.ps1](../scripts/Verify-CustomIso.ps1) | 普通用户 | 只读检验输出 ISO 的移除项、保留项、WIM 引用计数与注册表键值 |
| [Fix-LocalOnlyAsAdmin.cmd](../Fix-LocalOnlyAsAdmin.cmd) | 管理员 | 仅修复当前电脑蓝牙 / GameBar 抢焦点弹窗 |
| [scripts/Fix-LocalBluetoothGameBarPopup.ps1](../scripts/Fix-LocalBluetoothGameBarPopup.ps1) | 管理员 | 写入空协议占位、接管 `PresenceWriter` 权限并禁用 `GameDVR` |

## 配置说明

配置优先级：**命令行参数 > `local.config.json`**。

```json
{
  "source_iso": "D:\\ISOs\\Win11_25H2_Pro_zh-CN_x64.iso",
  "output_iso": "D:\\ISOs\\Win11_25H2_Pro_zh-CN_x64_optimized.iso",
  "work_dir": "D:\\IsoBuild",
  "embed_pea": false,
  "pea_dist_dir": "",
  "oscdimg_path": ""
}
```

| 字段 / 参数 | 说明 |
| --- | --- |
| `source_iso` / `-SourceIso` | 原始 Windows 11 ISO 路径（只读挂载，不会被修改） |
| `output_iso` / `-OutputIso` | 输出的新 ISO 路径 |
| `work_dir` / `-WorkDir` | 临时解包与挂载目录，建议放在剩余空间 > 40 GB 的分区，成功后自动清理 |
| `embed_pea` / `-EmbedPea` | 是否把便携调试 Agent（PEA）嵌入镜像 `C:\Tools\PEA\`（需在 `local.secrets.json` 配置密钥） |
| `oscdimg_path` / `-OscdimgPath` | 可选，留空时自动从系统环境与 WinGet / ADK 路径查找 |

## 排错

| 现象 | 处理方式 |
| --- | --- |
| 双击 `.cmd` 闪退或提示无权限 | 必须**右键 → 以管理员身份运行**，不能直接双击 |
| 提示找不到 `oscdimg.exe` | 运行 `winget install --id Microsoft.OSCDIMG -e` 或在 `local.config.json` 指定路径 |
| `/ResetBase` 报错退出 | 正常现象，脚本会自动降级为不带 `/ResetBase` 的 `/StartComponentCleanup` 继续完成 |
| 装机后部分应用打不开 | 检查是否误删了 WebView2；本脚本默认保留 `Microsoft-Edge-WebView`、`GameInputSvc` 与商店 |
