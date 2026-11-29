# 脚本、配置与排错指南

## 脚本速查

| 文件 | 权限 | 用途 |
| --- | --- | --- |
| [Run-AllAsAdmin.cmd](../Run-AllAsAdmin.cmd) | 管理员 | 按 `local.config.json` 一键构建瘦身封装版 ISO（含本机蓝牙弹窗修复） |
| [Resume-PackIsoAsAdmin.cmd](../Resume-PackIsoAsAdmin.cmd) | 管理员 | 若构建中途中断且 `iso_root` 已提交，从 WIM 导出与封包断点续跑 |
| [scripts/Build-CustomIso.ps1](../scripts/Build-CustomIso.ps1) | 管理员 | 离线挂载、清理 `WinSxS`/Edge/OneDrive、固化注册表、导出与封包主脚本 |
| [scripts/Verify-CustomIso.ps1](../scripts/Verify-CustomIso.ps1) | 普通用户 | 只读检验输出 ISO 的体积、WIM 引用计数、注册表项与留存组件 |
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
