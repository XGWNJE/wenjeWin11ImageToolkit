# AGENTS.md

本项目用于 **以官方 Windows 11 原版 ISO 为起点，由用户向 Agent 提出定制需求，Agent 沿本仓库沉淀的经验路径修改脚本、交付成品 ISO**。

## Agent 协作交付流程

1. **明确输入与需求**：确认用户的源 ISO 路径、输出路径（写入被忽略的 `local.config.json`）以及具体增删需求（组件、工具嵌入、策略微调等）。
2. **基于骨架修改与本地回归**：在 `scripts/Build-CustomIso.ps1` 与 `scripts/Verify-CustomIso.ps1` 基础上调整逻辑，修改后必须完成 PowerShell AST 语法检查与 `.cmd` 编码检查。
3. **提权构建**：若当前会话非管理员且无法发起 UAC，不强行绕过权限，明确引导用户右键 `Run-AllAsAdmin.cmd`（或中断后用 `Resume-PackIsoAsAdmin.cmd`）以管理员身份运行。
4. **只读验收与交付**：构建结束后运行 `scripts/Verify-CustomIso.ps1`，核对新 ISO 体积、WIM 引用计数警告、离线注册表键值与关键留存组件，确认无误后再交付。

## 核心项目规则

1. **语言与沟通**：默认使用简洁中文大白话沟通，高风险或阻塞原因直接说明。
2. **安全边界**：`local.secrets.json`、`local.config.json`、真实 API Key 及本机私人路径严禁写入 Git 历史或任何追踪文档（`README.md`、`AGENTS.md`、脚本源码）。
3. **脚本兼容红线**：
   - `.cmd` 文件必须使用纯 ASCII + Windows CRLF (`\r\n`) 换行，避免 `cmd.exe` 解析闪退。
   - `.ps1` 文件不得在 `param(...)` 默认值中使用 `$PSScriptRoot`，且函数参数不得命名为保留变量 `$Args`。
4. **镜像修改红线**：
   - 不得破坏 `Windows\Setup\Scripts\ImageCustomization.marker.json` 中的校验字段（若源镜像存在）。
   - 清理 Edge 时必须保留 `Windows\System32\Microsoft-Edge-WebView` 与 `Program Files (x86)\Microsoft\EdgeWebView`，以及 `GameInputSvc`、`WindowsTerminal`、商店和防火墙服务（`BFE`、`mpssvc`）。
   - 离线挂载注册表后必须在 `try/finally` 中执行 GC 并 `reg unload` 成功后再提交 WIM。
5. **验证**：构建新 ISO 后使用 `scripts\Verify-CustomIso.ps1` 验证 WIM 引用计数、离线注册表键值和关键组件留存。

## 文件索引

- `Run-AllAsAdmin.cmd`：管理员一键入口（本机修复 + 按 `local.config.json` 构建 ISO）。
- `Resume-PackIsoAsAdmin.cmd`：管理员断点续跑入口（WIM 导出 + 封包）。
- `Fix-LocalOnlyAsAdmin.cmd`：管理员一键入口（仅修复本机蓝牙/GameBar 弹窗）。
- `config.example.json` / `local.secrets.example.json`：公开配置与密钥模板。
- `docs/GUIDE.md`：官方 ISO 定制经验路径、脚本速查与排错指南。
- `scripts/Build-CustomIso.ps1`：离线挂载、可选嵌入 PEA、优化清理与封装新 ISO 主脚本。
- `scripts/Verify-CustomIso.ps1`：非管理员只读验证新 ISO 的脚本。
- `scripts/Fix-LocalBluetoothGameBarPopup.ps1`：本机蓝牙/GameBar 弹窗修复脚本。
