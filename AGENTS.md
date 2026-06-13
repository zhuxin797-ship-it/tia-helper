# AGENTS.md — 博图安装助手 Agent 规则

> 项目：博图安装助手 v1.0（TIA Installation Helper）
> 更新：2026-06-13 | 版本：v2.0
> 状态：v1.0.0已发布 → 待注册商标（阻塞：需个体工商户营业执照）

---

## 知识产权归属声明

本项目中所有 Agent（guanli、xiaohua、hanako）的产出均为项目所有者 ice 的工作成果，著作权归 ice 所有。所有 Agent 产出的代码、文档、知识库内容以 MIT 许可证授权。任何 Agent 不享有独立的著作权主张。

---

## 一、项目概述

面向全网博图用户的一键诊断+修复工具。单EXE、零依赖、纯点击操作。
解决KB5058411引发的ALM兼容问题及其他常见安装疑难杂症。

## 二、编码规范

### 技术栈
- 主语言：PowerShell 5.1（Windows内置，不可卸载）
- GUI：WinForms（System.Windows.Forms）
- 打包：PS2EXE
- 分发：GitHub Releases + SHA256
- 数据存储：%APPDATA%\博图安装助手\（解耦OneDrive）

### 代码规范
- 编码：UTF-8 with BOM
- 变量命名：中文注释 + 英文变量名
- 弹窗文案：面向A类用户（完全不懂电脑），纯中文描述，避免术语
- 错误处理：try-catch + 静默降级，用户不看到技术错误信息

### 目录结构
```
D:\hana work\TIA-Helper\
├── src\              # TIAHelper.ps1（主程序）
├── docs\             # 文档
├── kb\               # knowledge_base.json
├── tools\            # build.ps1
├── releases\         # 打包产物
└── assets\           # 图标、version.txt
```

## 三、架构规则

### 四层漏斗
1. 环境快照（只读）→ 2. 一键修复（提权+逐条确认）→ 3. 疑难杂症查询 → 4. 兜底引导

### 编码优先级
A1 → A2 → A3 → B1 → B2 → C2 → D1 → E1

### 三条铁律（任何情况下不得违反）
1. **A类用户优先**：所有弹窗和提示用纯中文，不显示注册表路径、命令行参数等技术细节
2. **先诊断后修复**：修复前必须完成诊断，备份任何即将修改的注册表项
3. **不阻塞启动**：任何网络操作（更新检测）超时后静默跳过，不弹窗

## 四、关键路径

| 用途 | 路径 |
|------|------|
| 主程序 | `D:\hana work\TIA-Helper\src\TIAHelper.ps1` |
| 知识库 | `D:\hana work\TIA-Helper\kb\knowledge_base.json` |
| 构建脚本 | `D:\hana work\TIA-Helper\tools\build.ps1` |
| 版本文件 | `D:\hana work\TIA-Helper\assets\version.txt` |
| 用户数据 | `%APPDATA%\博图安装助手\` |
| 注册表备份 | `%USERPROFILE%\Documents\博图助手备份\` |
| 共享记忆 | `D:\hana work\TIA-Helper\.agents\memory\shared_memory_notes.md` |
| 进化追踪 | `D:\hana work\TIA-Helper\.agents\memory\evolution_tracker.json` |

## 五、触发词规则（沿用PLC项目v4.5逻辑）

| 触发词 | 行为 |
|--------|------|
| 博图安装助手 / TIA-Helper / 安装助手 | 加载本项目AGENTS.md |
| 编码进度 / A1 / A2 / TIAHelper.ps1 | 检查shared_memory_notes最新状态 |
| 审核 / 交叉审核 / 审查 | 加载审核规范 |
| 打包 / 发布 / build | 检查tools/build.ps1 |

## 六、产品策略约束

### 文案规范（面向A类用户）
- 所有弹窗和提示用纯中文描述，避免任何术语（注册表、ALM、SP等）
- 修复按钮旁标注灰色文字说明操作效果（"将重启许可证服务"而非"重启ALM"）
- 错误信息翻译为用户可理解的语言（"许可证管理器没有正常运行"而非"ALM Service State = Stopped"）

### 知识库条目QA标记规范
- 每条KB必须包含 qa_status（draft/verified/disputed/deprecated）+ verified_by + verified_date + verified_envs
- draft状态的条目不在工具中展示，仅供内部跟踪
- 每新增3条KB进行一次全量交叉审核（对照SIOS官方文档）

### 免责声明规范
- 首次启动必须弹窗让用户确认MIT许可协议（记录到日志）
- 高风险操作（注册表修改/服务启停）执行前弹窗二次确认 + 告知备份位置

## 七、Agent协作规则

- guanli（管理）：交叉审核 + 方案决策
- xiaohua（小花）：主编码（src\TIAHelper.ps1）
- hanako（工程助理）：外围文件（docs/kb/tools/assets）

## 八、与PLC知识库项目的隔离

TIA-Helper 是独立项目，与 `D:\hana work\plc-kb\` 完全正交：
- 不共享知识库
- 不共享Agent管线
- 不共享handoff协议
- 仅共享：编码规范（UTF-8 BOM）、触发词逻辑、Agent协作模式
