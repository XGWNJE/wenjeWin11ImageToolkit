<div align="center">

# wenje-win11-image-toolkit

输入 Windows 11 ISO → 离线清理 `WinSxS`、移除 Edge 浏览器本体与 `OneDriveSetup.exe`、重建高压缩 WIM 并封装双引导新 ISO，同时固化防蓝牙弹窗修复（可选嵌入离线工具）。

[适用场景](#适用场景) · [环境准备](#环境准备) · [五分钟上手](#五分钟上手) · [脚本速查](#脚本速查) · [配置](#配置) · [排错](#排错) · [路线规划](#路线规划)

[![平台：Windows 10/11](https://img.shields.io/badge/Platform-Windows%2010%2F11-0078D6)](#环境准备) [![PowerShell：5.1+](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)](#环境准备) [![许可证：MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

</div>

## 适用场景

把原版或已集成更新的 Windows 11 ISO 做**可复现的离线瘦身、去冗余与重封装**（实测可把膨胀至 12.07 GB 的 25H2 镜像压回 8.26 GB，并消除 WIM 引用计数异常）：

- **组件存储瘦身与 WIM 重建**：离线执行 `DISM /StartComponentCleanup /ResetBase`（支持自动降级），并用 `/Compress:max` 导出重建 `install.wim` 与 `boot.wim`，重新生成 BIOS + UEFI 双引导 ISO。
- **浏览器与冗余安装器清理**：移除 Edge 浏览器本体、`EdgeUpdate`（及禁止自动重装策略）和 `OneDriveSetup.exe`，同时**完整保留 `Microsoft-Edge-WebView`、应用商店、Terminal 与 `GameInputSvc`**，保证常用软件和游戏兼容性。
- **可选嵌入便携工具**：支持通过开关把离线急救/调试 Agent（PEA）一并打包进新系统的 `C:\Tools\PEA\`，装机后无需浏览器即可直接命令行联网拉取工具。
- **附带精简系统踩坑修复**：离线固化并支持单机修复「精简 Xbox 组件后连接蓝牙触发 `ms-gamingoverlay` 弹窗踢出全屏游戏」的问题。

```console
> .\scripts\Verify-CustomIso.ps1
ISO: 8.26 GB | install.wim: 7.22 GB | boot.wim: 0.78 GB
7z ReferenceCountWarning: False
PROTO Classes\ms-gamingoverlay\shell\open\command -> {'(default)': 'rundll32.exe'}
PresenceWriter ActivationType -> 0
Policy AllowGameDVR -> 0
```

## 环境准备

- **离线构建与重封装 ISO**：Windows 10/11 管理员权限 + `oscdimg.exe`（剩余磁盘空间建议 > 40 GB）：

```powershell
# 1. 构建双引导 ISO 必需
winget install --id Microsoft.OSCDIMG -e

# 2. 只读校验输出 ISO 内容必需（Verify-CustomIso.ps1）
winget install --id 7zip.7zip -e
python -m pip install --user python-registry
```

- **仅修复当前电脑蓝牙弹窗**：Windows 自带 PowerShell 5.1 即可，无需安装额外工具。

## 五分钟上手

### 场景 A：离线瘦身并封装新版 Windows 11 ISO（主流程）

```powershell
# 1. 复制模板并填写原始 ISO 与输出 ISO 路径
Copy-Item config.example.json local.config.json
notepad local.config.json
```

2. 若需在镜像内同时嵌入 PEA 工具，可将 `local.config.json` 中 `"embed_pea"` 设为 `true`，并复制 `local.secrets.example.json` 为 `local.secrets.json` 填入密钥（两个 `local.*.json` 均已被 `.gitignore` 忽略）。
3. 右键 [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) → **以管理员身份运行**（约 5–15 分钟，自动完成本机修复、离线挂载清理、WIM 导出、ISO 封包及临时目录清理）。
4. 封装完成后，运行只读校验脚本确认体积与镜像内容：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
```

### 场景 B：仅修复当前已装系统的蓝牙弹窗

右键 [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) → **以管理员身份运行**，完成后注销或重启一次即可。

## 脚本速查

| 文件 | 权限 | 用途 |
| --- | --- | --- |
| [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) | 管理员 | 按 `local.config.json` 一键构建瘦身封装版 ISO（含本机修复） |
| [Resume-PackIsoAsAdmin.cmd](Resume-PackIsoAsAdmin.cmd) | 管理员 | 若构建中途中断且 `iso_root` 已提交，从 WIM 导出与封包断点续跑 |
| [scripts/Build-CustomIso.ps1](scripts/Build-CustomIso.ps1) | 管理员 | 离线挂载、清理 `WinSxS`/Edge/OneDrive、固化注册表、导出与封包主脚本 |
| [scripts/Verify-CustomIso.ps1](scripts/Verify-CustomIso.ps1) | 普通用户 | 只读检验输出 ISO 的体积、WIM 引用计数、注册表项与留存组件 |
| [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) | 管理员 | 仅修复当前电脑蓝牙 / GameBar 抢焦点弹窗 |
| [scripts/Fix-LocalBluetoothGameBarPopup.ps1](scripts/Fix-LocalBluetoothGameBarPopup.ps1) | 管理员 | 写入空协议占位、接管 `PresenceWriter` 权限并禁用 `GameDVR` |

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

| 字段 / 参数 | 说明 |
| --- | --- |
| `source_iso` / `-SourceIso` | 原始 Windows 11 ISO 路径（只读挂载，不会被修改） |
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
