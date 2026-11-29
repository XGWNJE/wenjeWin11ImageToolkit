<div align="center">

# wenje-win11-image-toolkit

修复精简版 Windows 11 连接蓝牙时弹出 `ms-gamingoverlay` 抢焦点踢出全屏游戏的 Bug，并提供可复现的离线 ISO 瘦身与封装脚本。

[适用场景](#适用场景) · [环境准备](#环境准备) · [五分钟上手](#五分钟上手) · [脚本速查](#脚本速查) · [配置](#配置) · [排错](#排错) · [路线规划](#路线规划)

[![平台：Windows 10/11](https://img.shields.io/badge/Platform-Windows%2010%2F11-0078D6)](#环境准备) [![PowerShell：5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)](#环境准备) [![许可证：MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

</div>

## 适用场景

很多精简版 Windows 11 镜像删除了 Xbox / Game Bar 应用，但没有切断后台 WinRT 激活项与系统默认配置。结果就是每次连接蓝牙耳机或手柄，系统尝试调起 `ms-gamingoverlay:` 协议失败，弹出系统级提示窗直接把全屏游戏踢到桌面。

本工具集覆盖两类需求：
- **仅修当前电脑**：双击或管理员运行脚本，3 秒修好本机注册表，不再弹窗抢焦点。
- **二次优化 Win11 ISO**：离线把修复固化进 `install.wim`，同时清理膨胀的 `WinSxS`、移除 Edge 浏览器本体与 `OneDriveSetup.exe`（完整保留 `Microsoft-Edge-WebView`、商店与 `GameInputSvc`），并可选嵌入离线急救 Agent（PEA）。

```console
> .\scripts\Verify-CustomIso.ps1
ISO: 8.26 GB | install.wim: 7.22 GB | boot.wim: 0.78 GB
7z ReferenceCountWarning: False
PROTO Classes\ms-gamingoverlay\shell\open\command -> {'(default)': 'rundll32.exe'}
PresenceWriter ActivationType -> 0
Policy AllowGameDVR -> 0
```

## 环境准备

- **仅修复当前电脑**：Windows 10/11 自带 PowerShell 5.1 即可，**无需安装任何额外工具**。
- **构建与校验 ISO**（按需安装）：

```powershell
# 1. 构建可引导 ISO 必需
winget install --id Microsoft.OSCDIMG -e

# 2. 只读校验 ISO 内容必需（Verify-CustomIso.ps1）
winget install --id 7zip.7zip -e
python -m pip install --user python-registry
```

## 五分钟上手

### 场景 A：只修当前这台电脑的蓝牙弹窗

1. 右键 [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) → **以管理员身份运行**。
2. 看到 `[OK] Done.` 后，**注销或重启一次电脑**即可生效。

### 场景 B：离线优化你的 Windows 11 ISO

```powershell
# 1. 复制模板并填写你自己的 ISO 路径
Copy-Item config.example.json local.config.json
notepad local.config.json
```

2. 如果 `local.config.json` 中开启了 `"embed_pea": true`，请同步复制 `local.secrets.example.json` 为 `local.secrets.json` 并填入你的 API Key（两个 `local.*.json` 均已被 `.gitignore` 忽略，不会误提交）。
3. 右键 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) → **以管理员身份运行**（约 5–15 分钟，主要耗时在 `WinSxS` 清理与高压缩导出）。
4. 构建完成后运行只读校验：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
```

## 脚本速查

| 文件 | 权限 | 用途 |
| --- | --- | --- |
| [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) | 管理员 | 仅修复当前系统的蓝牙 / GameBar 抢焦点弹窗 |
| [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) | 管理员 | 一键修复本机 + 按 `local.config.json` 构建优化版 ISO |
| [Resume-PackIsoAsAdmin.cmd](Resume-PackIsoAsAdmin.cmd) | 管理员 | 若构建中途中断且 `iso_root` 已提交，从 WIM 导出与封包续跑 |
| [scripts/Fix-LocalBluetoothGameBarPopup.ps1](scripts/Fix-LocalBluetoothGameBarPopup.ps1) | 管理员 | 写入空协议占位、接管 `PresenceWriter` 权限并禁用 `GameDVR` |
| [scripts/Build-CustomIso.ps1](scripts/Build-CustomIso.ps1) | 管理员 | 离线挂载、注册表固化、清理 Edge/OneDrive/WinSxS、导出封包 |
| [scripts/Verify-CustomIso.ps1](scripts/Verify-CustomIso.ps1) | 普通用户 | 只读检验输出 ISO 的体积、WIM 引用计数、注册表项与留存组件 |

## 配置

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

| 字段 / 环境变量 | 说明 |
| --- | --- |
| `source_iso` / `-SourceIso` | 原始 Windows 11 ISO 路径（不会被修改） |
| `output_iso` / `-OutputIso` | 输出的新 ISO 路径 |
| `work_dir` / `-WorkDir` | 临时解包与挂载目录，建议放在剩余空间 > 40 GB 的分区，成功后自动清理 |
| `embed_pea` / `-EmbedPea` | 是否把便携调试 Agent（PEA）嵌入镜像 `C:\Tools\PEA\` |
| `local.secrets.json` | 仅在开启 `embed_pea` 时读取，存放 `deepseek_api_key`，**严禁提交到仓库** |

## 排错

| 现象 | 处理方式 |
| --- | --- |
| 双击 `.cmd` 闪退或提示无权限 | 必须**右键 → 以管理员身份运行**，不能直接双击 |
| 提示找不到 `oscdimg.exe` | 运行 `winget install --id Microsoft.OSCDIMG -e` 或在 `local.config.json` 指定路径 |
| `/ResetBase` 报错退出 | 正常现象，脚本会自动降级为不带 `/ResetBase` 的 `/StartComponentCleanup` 继续完成 |
| 装机后部分应用打不开 | 检查是否误删了 WebView2；本脚本默认保留 `Microsoft-Edge-WebView`、`GameInputSvc` 与商店 |

## 路线规划

> [!NOTE]
> **接下来，值得期待**
>
> 以下是正在考虑的未来方向，不保证一定开发或交付；内容与优先顺序可能调整。

| 方向 | 你可以期待什么 | 当前状态 |
| --- | --- | --- |
| **可选 `install.esd` 极限压缩模式** | 在保留完整功能的前提下，支持导出微软标准 ESD 格式，进一步缩减 ISO 体积约 2 GB | 💭 构想中（未排期） |
| **PEA 侧免 OOBE 引导联动** | 不改动镜像本体，装机时在 PE 内按需注入 `unattend.xml` 跳过联网与微软账号 | 💭 构想中（未排期） |

## 许可

本项目采用 [MIT](LICENSE) 许可证开源。
