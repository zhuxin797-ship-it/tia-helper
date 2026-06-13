# 博图安装助手 (TIA Installation Helper)

> **本工具为独立社区项目，与 Siemens AG 无任何关联。TIA 和 TIA Portal 为 Siemens AG 的注册商标。**

**一个被博图安装折磨了两天的自动化工程师写的工具。** 一键诊断并修复西门子博图（TIA Portal）V13-V20 安装常见问题。单文件 EXE，不到 1MB，放 U 盘里带到任何现场，双击就能用。

---

## 适用问题

| 问题 | 说明 |
|------|------|
| 🔴 ALM许可证管理器无法启动 | KB5058411与旧版ALM不兼容，需升级ALM |
| 🟡 PendingFileRenameOperations残留 | 注册表残留导致"请重启后再安装"循环 |
| 🟡 Defender误删许可证文件 | 实时保护误判Siemens相关文件 |
| 🟡 .NET/VC++运行库缺失 | 博图依赖的运行环境不完整 |
| 🟢 Siemens Installer Assistant缓存冲突 | 多次安装失败的残留缓存 |
| 🔵 更多问题 | 工具内置知识库持续更新 |

---

## 快速使用

1. 从下方链接下载 TIAHelper.exe
2. 双击运行（无需安装）
3. 点击 [🔍 系统环境诊断] 检查问题
4. 点击 [⚡ 一键修复] 解决问题

**无需安装、无需命令行、无需管理员权限即可诊断。** 修复时按提示确认管理员权限。

---

## 下载

| 渠道 | 链接 | 推荐 |
|------|------|------|
| 🏠 Gitee（国内镜像，一定能打开） | [Gitee Releases](https://gitee.com/iceqiny/tia-helper/releases) | ✅ 首选 |
| 🌐 GitHub | [GitHub Releases](https://github.com/zhuxin797-ship-it/tia-helper/releases) | 备选 |

> ⚠️ 不要从其他来源下载！QQ群文件、网盘分享等渠道可能被篡改。

### 验证文件完整性

```powershell
certutil -hashfile TIAHelper.exe SHA256
```

对比 Release 页面上公布的 SHA256 校验值。每次发布会附带 VirusTotal 扫描结果。

---

## 工具权限说明（为什么需要这些权限）

| 操作 | 权限 | 理由 |
|------|------|------|
| 读取注册表 `HKLM\SOFTWARE\Siemens` | 只读 | 检测已安装的博图版本和组件 |
| 读取注册表 `HKLM\SYSTEM` | 只读 | 检测 PendingFileRenameOperations 残留 |
| 读取系统服务状态 | 只读 | 检测 ALM / Windows Defender 服务状态 |
| 写入注册表 | 管理员 | 修复服务配置 / 清除 Pending 残留（仅修复时） |
| 写入文件到 `%APPDATA%` | 用户 | 日志和缓存 |
| 访问 GitHub / Gitee API | 外网 | 检查新版本（可选，网络不通自动跳过） |

## 安全说明

**首次使用建议**：
1. 先点 [系统环境诊断]，不点 [一键修复]
2. 看诊断报告确认没有误判
3. 确认无误后再点修复

**所有写操作前会自动备份**到 `文档\博图助手备份\`，发现问题可以回滚。

---

## 按钮说明

| 按钮 | 功能 | 需要管理员？ |
|------|------|-------------|
| 🔍 系统环境诊断 | 全面检查系统环境，发现潜在问题 | 否 |
| ⚡ 一键修复 | 逐条确认并执行修复操作 | 是（点击时提权） |
| 📖 疑难杂症查询 | 按系统版本×博图版本×症状筛选方案 | 否 |
| 📋 导出诊断报告 | 保存诊断结果到文件 | 否 |

---

## 构建

```powershell
# 安装构建工具（仅首次）
Install-Module -Name ps2exe -Scope CurrentUser

# 构建
.\tools\build.ps1
```

---

## 开源许可

MIT License — 代码自由使用和修改。知识库内容保留署名权。
