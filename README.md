<div align="center">

# wenje-win11-image-toolkit

把膨胀的 Windows 11 ISO 离线瘦身并重封装成干净可用的双引导新镜像，顺手修掉精简系统连蓝牙弹窗踢出全屏游戏的顽疾。

![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-475569?style=flat-square)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-2563eb?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)

[快速开始](#快速开始) · [核心体验](#核心体验) · [配置与排错](docs/GUIDE.md) · [只修蓝牙弹窗](#只修当前电脑的蓝牙弹窗)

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

集成过几次系统更新后，Windows 11 的安装镜像很容易膨胀到十几 GB，里面还塞满过期组件、重复文件和用不上的 Edge / OneDrive 安装器。手动挂载一次能清理掉，但过阵子就忘了当时改过哪些注册表、删过哪些文件，下次换新版本又得从头摸索。

`wenje-win11-image-toolkit` 把整套**离线清理、组件保留边界、WIM 高压缩重建与双引导封包**写成可复现的脚本。实测可以把一份 12.07 GB 的 Win11 25H2 镜像干净地压回 8.26 GB，同时消除 WIM 引用计数警告。

## 核心体验

- **可复现的瘦身与重建**：离线执行 `DISM /StartComponentCleanup /ResetBase`（遇到挂起更新会自动降级重试），再用 `/Compress:max` 导出重建 `install.wim` 与 `boot.wim`，重新封出 BIOS + UEFI 双引导 ISO。
- **删掉冗余，保住日常兼容**：清理 Edge 浏览器本体、`EdgeUpdate` 自动重装策略与 `OneDriveSetup.exe`，但**刻意保留 `Microsoft-Edge-WebView`、应用商店、Terminal 和 `GameInputSvc`**，日常办公软件和游戏手柄都不受影响。
- **根治蓝牙连外设抢焦点**：精简掉 Xbox 应用后，连蓝牙常会触发 `ms-gamingoverlay` 协议报错弹窗把全屏游戏踢回桌面。脚本会在离线注册表里自动补上空协议占位、接管 `PresenceWriter` 权限并禁用 `GameDVR`。
- **可选嵌入便携调试工具**：如果镜像删掉了浏览器，可在配置里打开 `embed_pea`，把便携命令行工具（PEA）一起打进新系统的 `C:\Tools\PEA\`，装完机打开终端就能直接拉取软件。
- **支持断点续跑与只读校验**：封装中途意外中断不必从头来过，可以直接从 WIM 导出步骤续跑；构建完还能用只读脚本一键核验离线注册表与文件留存。

## 快速开始

### 1. 准备工具

构建双引导 ISO 需要安装 `oscdimg.exe`（剩余磁盘空间建议 > 40 GB）；若需运行只读校验脚本，再补装 `7-Zip` 和 `python-registry`：

```powershell
winget install --id Microsoft.OSCDIMG -e
winget install --id 7zip.7zip -e
python -m pip install --user python-registry
```

### 2. 配置并开始封装

```powershell
# 复制模板并填写你的原始 ISO 与输出 ISO 路径
Copy-Item config.example.json local.config.json
notepad local.config.json
```

右键 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) → **以管理员身份运行**（约 5–15 分钟，完成后会自动清理临时挂载目录）。之后运行校验脚本确认成果：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
```

### 只修当前电脑的蓝牙弹窗

如果你暂时不想重做镜像，只想先解决手头这台电脑连蓝牙弹窗踢游戏的问题，直接右键 [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) → **以管理员身份运行**，完成后注销或重启一次即可（无需安装任何额外工具）。

## 了解更多

- 完整脚本列表、配置字段与常见报错处理见 [脚本、配置与排错指南](docs/GUIDE.md)
- 本地运行会自动忽略 `local.config.json` 与 `local.secrets.json`，避免个人路径与密钥误传到仓库

本项目基于 [MIT](LICENSE) 协议开源。
