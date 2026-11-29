<div align="center">

# wenje-win11-image-toolkit

从官方 Windows 11 原版 ISO 出发，用 AI Agent 接管定制需求、避开装机踩坑、稳定交付可引导的成品镜像。

![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-475569?style=flat-square)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-2563eb?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)

[怎么和 Agent 配合](#怎么和-agent-配合) · [沉淀了哪些经验](#沉淀了哪些经验) · [快速开始](#快速开始) · [经验路径与脚本指南](docs/GUIDE.md)

</div>

```console
> .\scripts\Verify-CustomIso.ps1
ISO: 8.26 GB | install.wim: 7.22 GB | boot.wim: 0.78 GB
7z ReferenceCountWarning: False
PROTO Classes\ms-gamingoverlay\shell\open\command -> {'(default)': 'rundll32.exe'}
PresenceWriter ActivationType -> 0
Policy AllowGameDVR -> 0
```

## 为什么做它

直接让 AI Agent 从零写脚本改官方 Windows 11 镜像，很容易在真实构建里踩中一连串隐蔽大坑：离线挂载忘记 `reg unload` 导致 WIM 提交锁死、`TrustedInstaller` 注册表键写不进去、删完 Edge 把 WebView2 连带破坏、精简 Xbox 后连蓝牙弹出 `ms-gamingoverlay` 窗口踢出全屏游戏，或者 PowerShell 5.1 默认参数与 `.cmd` 换行符直接闪退。

`wenje-win11-image-toolkit` 把这些实战踩过的坑沉淀成**标准化的经验路径、Agent 协作红线（[AGENTS.md](AGENTS.md)）和可直接复用的封装脚本骨架**。你不需要从头教 Agent 怎么挂载和封装 ISO，只需要提需求，Agent 就能沿着这条路径把成品镜像交到你手里。

## 怎么和 Agent 配合

1. **准备官方原版 ISO**：下载微软官方 Windows 11 ISO（或已有基础镜像），放进本仓库工作区打开你的 AI Agent。
2. **用大白话提定制要求**：例如：
   > 「基于我的官方 Win11 25H2 ISO，删掉 Edge 和 OneDrive，保留商店和 WebView2，修复蓝牙弹窗，嵌入我自己的命令行工具，最后导出成可启动的新 ISO。」
3. **Agent 改脚本、你点一次管理员运行、Agent 验收交付**：Agent 会按 [AGENTS.md](AGENTS.md) 的红线修改脚本并做语法检查，你右键运行一次 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) 完成提权构建，最后由 Agent 跑完只读校验并交付成品路径。

## 沉淀了哪些经验

- **完整的六步封装流水线**：只读挂载源 ISO → DISM 挂载 `install.wim` → 离线文件/组件定制 → 离线注册表修改与安全卸载 → `WinSxS` 清理与 `/Compress:max` 重建 → `oscdimg` BIOS + UEFI 双引导封包。
- **经过实机验证的避坑红线**：明确区分该删与不能删的组件（如清理 Edge 必须保留 `Microsoft-Edge-WebView`、商店、`Terminal` 与 `GameInputSvc`），以及离线注册表 `try/finally` + GC 卸载规范。
- **开箱即用的高频定制模块**：自带 Edge / `OneDriveSetup.exe` 清理、蓝牙/`ms-gamingoverlay` 抢焦点弹窗根治（含 `TrustedInstaller` 权限接管）、可选嵌入便携工具（PEA）与中断续跑机制。
- **非管理员只读验收**：构建结束后无需管理员权限即可用 `7-Zip` + `python-registry` 自动核对 WIM 引用计数、离线注册表键值和留存文件。

## 快速开始

### 1. 安装基础工具

构建双引导 ISO 需要 `oscdimg.exe`（工作分区建议预留 > 40 GB）；运行只读验收脚本需要 `7-Zip` 和 `python-registry`：

```powershell
winget install --id Microsoft.OSCDIMG -e
winget install --id 7zip.7zip -e
python -m pip install --user python-registry
```

### 2. 配置路径并运行

```powershell
Copy-Item config.example.json local.config.json
notepad local.config.json
```

右键 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) → **以管理员身份运行**（约 5–15 分钟，完成后自动清理临时目录），再运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
```

如果只是想先修手头这台电脑的蓝牙弹窗，直接右键 [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) → **以管理员身份运行**即可。

## 了解更多

- Agent 协作流程与不可逾越的修改红线：[AGENTS.md](AGENTS.md)
- 官方 ISO 定制经验路径、脚本参数与常见报错处理：[经验路径与脚本指南](docs/GUIDE.md)

本项目基于 [MIT](LICENSE) 协议开源。
