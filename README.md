<div align="center">

# wenje-win11-image-toolkit

从官方 Windows 11 原版 ISO 出发，用 AI Agent 精准移除不想要的功能、守住兼容底线，稳定交付可引导的成品镜像。

![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-475569?style=flat-square)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-2563eb?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)

[怎么和 Agent 配合](#怎么和-agent-配合) · [沉淀了哪些经验](#沉淀了哪些经验) · [快速开始](#快速开始) · [移除边界与脚本指南](docs/GUIDE.md)

</div>

```console
> .\scripts\Verify-CustomIso.ps1
7z ReferenceCountWarning: False
PROTO Classes\ms-gamingoverlay\shell\open\command -> {'(default)': 'rundll32.exe'}
PresenceWriter ActivationType -> 0
Policy AllowGameDVR -> 0
Default GameBar -> {'UseNexusForGameBarEnabled': 0, 'ShowStartupPanel': 0}
```

## 为什么做它

直接让 AI Agent 从零写脚本删 Windows 11 功能，很容易在真实装机里踩中隐蔽大坑：删掉 Edge 把 WebView2 连带破坏导致一堆应用打不开、删掉 Xbox 后每次连蓝牙都弹出 `ms-gamingoverlay` 窗口把全屏游戏踢回桌面、离线挂载忘记 `reg unload` 导致 WIM 提交锁死，或者脚本语法不兼容直接闪退。

`wenje-win11-image-toolkit` 把这些实战经验沉淀成**「能删什么 / 必须留什么 / 删后怎么兜底」的标准清单、Agent 协作红线（[AGENTS.md](AGENTS.md)）和可直接复用的封装脚本**。你不需要从头教 Agent 避坑，只需告诉它你想去掉哪些功能，Agent 就能沿着这条路径把成品镜像交到你手里。

## 怎么和 Agent 配合

1. **准备官方原版 ISO**：下载微软官方 Windows 11 ISO（或已有基础镜像），放进工作区打开你的 AI Agent。
2. **用大白话告诉它要去掉什么、保留什么**：例如：
   > 「基于我的官方 Win11 25H2 ISO，删掉 Edge 和 OneDrive，禁用遥测和 GameBar，保留商店和 WebView2，修复蓝牙弹窗，并嵌入我自己的工具。」
3. **Agent 改脚本、你点一次管理员运行、Agent 验收交付**：Agent 会按 [AGENTS.md](AGENTS.md) 的红线修改脚本并做语法检查，你右键运行一次 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) 完成提权构建，最后由 Agent 跑完只读校验并交付成品路径。

## 沉淀了哪些经验

- **可安全移除的功能清单**：明确覆盖 Edge 浏览器本体与 `EdgeUpdate` 自动回装、OneDrive 安装器与自启、Xbox / GameBar 相关组件、预装冗余应用与后台遥测等高频「不想要」项。
- **必须守住的兼容底线**：删减时强制保留 `Microsoft-Edge-WebView`、应用商店、`WindowsTerminal`、系统防火墙（`BFE` / `mpssvc`）与 `GameInputSvc`，避免日常软件、开发终端和游戏手柄异常。
- **删后防踩坑配套修复**：针对「移除 Xbox 后连蓝牙触发 `ms-gamingoverlay` 抢焦点弹窗」这一经典副作用，自动补齐空协议占位、接管 `PresenceWriter` 权限并禁用 `GameDVR`；移除 Edge 后可选嵌入便携命令行工具（PEA）。
- **稳定封装与只读验收**：固化离线注册表 `try/finally` + GC 安全卸载、中断续跑，以及非管理员只读脚本自动核验移除项与保留项。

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

右键 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) → **以管理员身份运行**（完成后自动清理临时目录），再运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
```

如果只是想先修手头这台电脑因删掉 Xbox 导致的蓝牙弹窗，直接右键 [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) → **以管理员身份运行**即可。

## 了解更多

- Agent 协作流程与不可逾越的修改红线：[AGENTS.md](AGENTS.md)
- 功能移除与保留边界、经验路径与脚本参数：[移除边界与脚本指南](docs/GUIDE.md)

本项目基于 [MIT](LICENSE) 协议开源。
