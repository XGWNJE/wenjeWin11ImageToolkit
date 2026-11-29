# AGENTS.md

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

- `Fix-LocalOnlyAsAdmin.cmd`：管理员一键入口（仅修复本机蓝牙/GameBar 弹窗）。
- `Run-AllAsAdmin.cmd`：管理员一键入口（本机修复 + 按 `local.config.json` 构建 ISO）。
- `Resume-PackIsoAsAdmin.cmd`：管理员断点续跑入口（WIM 导出 + 封包）。
- `config.example.json` / `local.secrets.example.json`：公开配置与密钥模板。
- `docs/GUIDE.md`：脚本速查、配置说明与排错指南。
- `scripts/Fix-LocalBluetoothGameBarPopup.ps1`：本机蓝牙/GameBar 弹窗修复脚本。
- `scripts/Build-CustomIso.ps1`：离线挂载、可选嵌入 PEA、优化清理与封装新 ISO 主脚本。
- `scripts/Verify-CustomIso.ps1`：非管理员只读验证新 ISO 的脚本。
