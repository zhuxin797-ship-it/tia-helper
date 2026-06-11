# 博图安装助手 (TIA Installation Helper)

一键诊断并修复西门子博图（TIA Portal）安装常见问题。

## 适用问题

| 问题 | 说明 |
|------|------|
| 🔴 ALM许可证管理器无法启动 | KB5058411与旧版ALM不兼容，需升级ALM |
| 🟡 PendingFileRenameOperations残留 | 注册表残留导致"请重启后再安装"循环 |
| 🟡 Defender误删许可证文件 | 实时保护误判Siemens相关文件 |
| 🟡 .NET/VC++运行库缺失 | 博图依赖的运行环境不完整 |
| 🟢 Siemens Installer Assistant缓存冲突 | 多次安装失败的残留缓存 |

## 快速使用

1. 从 [GitHub Releases](https://github.com/ice/tia-helper/releases) 下载 TIAHelper.exe
2. 双击运行
3. 点击 [🔍 系统环境诊断] 检查问题
4. 点击 [⚡ 一键修复] 解决问题

无需安装、无需命令行、无需管理员权限即可诊断。修复时按提示确认管理员权限。

## 按钮说明

| 按钮 | 功能 | 需要管理员？ |
|------|------|-------------|
| 🔍 系统环境诊断 | 全面检查系统环境，发现潜在问题 | 否 |
| ⚡ 一键修复 | 逐条确认并执行修复操作 | 是（点击时提权） |
| 📖 疑难杂症查询 | 按系统版本×博图版本×症状筛选方案 | 否 |
| 📋 导出诊断报告 | 保存诊断结果到文件 | 否 |

## 安全说明

**下载后如果工具打不开或提示"文件可能损坏"，请重新下载。**

下载来源（二选一）：
- [GitHub Releases](https://github.com/ice/tia-helper/releases)（首选）
- [Gitee Releases](https://gitee.com/ice/tia-helper/releases)（国内镜像）

不要从其他来源下载（QQ群文件、网盘分享等）。

### 验证文件完整性

```powershell
certutil -hashfile TIAHelper.exe SHA256
```

对比 GitHub Release 页面上的 SHA256 校验值。

## 构建

```powershell
# 安装构建工具（仅首次）
Install-Module -Name ps2exe -Scope CurrentUser

# 构建
.\tools\build.ps1
```

## 开源许可

MIT License
