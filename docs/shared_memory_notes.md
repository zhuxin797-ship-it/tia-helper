# shared_memory_notes.md — 博图安装助手 结构化记忆快照

> 更新：2026-06-11 22:32 | 版本：v1.0
> 用途：Agent间共享记忆，替代pin_memory的read-only限制

---

## 一、项目状态

| 维度 | 状态 |
|------|------|
| Phase | 编码阶段 |
| 当前任务 | A1：ALM版本检测逻辑 + 引导页UI |
| 编码顺序 | A1→A2→A3→B1→B2→C2→D1→E1 |
| 方案版本 | v1.0（已冻结） |
| 审核状态 | ✅ 完成（管理交叉审核 + Claude Code盲审，0冲突全吸收） |

## 二、审核结论摘要

### 审核流程
1. 管理交叉审核 → 1项🔴 + 7项🟡 + 3项🟢 + 2项🔵 → 小花全部采纳
2. Claude Code盲审（v2审核文档）→ 与管理审核高度收敛 → 2条微调吸收

### 三条🔴（编码时必须先补）
- A1：第2层顶部增加ALM版本兼容检查 + KB5058411检测 + 引导页
- A2：三层备份防护（Documents\博图助手备份\ + 逐条弹窗 + 撤销按钮）
- A3：延迟提权策略（启动不弹UAC→点修复时才提权→状态保持JSON）

### 技术栈敲定
- PS2EXE打包（$PSScriptRoot决定性因素）
- PS 5.1锁定（脚本顶部版本检测+自动重启动）
- 三级更新回退（GitHub→Gitee→静默）
- 数据目录：%APPDATA%\博图安装助手\（解耦OneDrive）
- 备份目录：%USERPROFILE%\Documents\博图助手备份\

## 三、编码进度

### 主脚本（src\TIAHelper.ps1）
| 模块 | 状态 | 负责人 | 产出 |
|------|------|--------|------|
| A1 ALM检测+引导页 | 🔜 编码中 | xiaohua | — |
| A2 备份机制 | ⏳ 待编码 | xiaohua | — |
| A3 延迟提权 | ⏳ 待编码 | xiaohua | — |
| B1 PS版本锁定 | ⏳ 待编码 | xiaohua | — |
| B2 PS2EXE配置 | ⏳ 待编码 | xiaohua | — |
| C2 更新检测 | ⏳ 待编码 | xiaohua | — |
| D1 异常场景防御 | ⏳ 待编码 | xiaohua | — |
| E1 远程更新 | ⏳ 待编码 | xiaohua | — |

### 主脚本（src\TIAHelper.ps1）
| 模块 | 状态 | 负责人 | 产出 |
|------|------|--------|------|
| A1 ALM检测+引导页 | ✅ 已完成 | xiaohua | src\TIAHelper.ps1 |
| A2 备份机制 | ✅ 已完成 | xiaohua | src\TIAHelper.ps1 |
| A3 延迟提权 | ✅ 已完成 | xiaohua | src\TIAHelper.ps1 |
| B1 PS版本锁定 | ✅ 已完成 | xiaohua | src\TIAHelper.ps1 |
| D1 异常场景防御 | ✅ 已完成 | xiaohua | src\TIAHelper.ps1 |
| C2 更新检测 | ✅ 已完成 | xiaohua | src\TIAHelper.ps1 |
| E1 远程更新 | ⏳ 待编码 | xiaohua | — |

### 外围文件
| 文件 | 状态 | 负责人 | 产出 |
|------|------|--------|------|
| AGENTS.md | ✅ 已创建 | guanli | D:\hana work\TIA-Helper\AGENTS.md |
| shared_memory_notes.md | ✅ 已创建 | guanli | D:\hana work\TIA-Helper\docs\shared_memory_notes.md |
| README.md | ✅ 已创建 | hanako | D:\hana work\TIA-Helper\README.md |
| knowledge_base.json | ✅ 已创建 | hanako | D:\hana work\TIA-Helper\kb\knowledge_base.json |
| version.txt | ✅ 已创建 | hanako | D:\hana work\TIA-Helper\assets\version.txt |
| build.ps1 | ✅ 已更新（kb复制逻辑） | hanako | D:\hana work\TIA-Helper\tools\build.ps1 |
| .gitignore | ✅ 已创建 | hanako | D:\hana work\TIA-Helper\.gitignore |

### 交叉审查
| 项目 | 状态 | 负责人 |
|------|------|--------|
| 主脚本审查 | ✅ 通过（8项✅，2项🟡已修复） | guanli |
| build.ps1审查 | ✅ 已更新 | hanako |

## 四、关键决策记录

| 日期 | 决策 | 理由 |
|------|------|------|
| 2026-06-11 | 项目隔离到 D:\hana work\TIA-Helper\ | 与PLC知识库管线正交 |
| 2026-06-11 | PS2EXE替代IExpress | $PSScriptRoot指向问题决定性 |
| 2026-06-11 | 备份放Documents而非%TEMP% | A类用户能找到 |
| 2026-06-11 | 延迟提权（点修复时才弹UAC） | 先建立信任再提权 |
| 2026-06-11 | 锁定PS 5.1而非兼容PS 7+ | 100%覆盖率，WinForms零问题 |

## 五、触发词规则

沿用PLC项目v4.5的触发词逻辑，匹配规则：

| 触发词 | 加载内容 |
|--------|---------|
| 博图安装助手 / TIA-Helper / 安装助手 | AGENTS.md + shared_memory_notes.md |
| A1 / A2 / A3 / 编码进度 / TIAHelper | shared_memory_notes.md 编码进度表 |
| 审核 / 交叉审核 | 第二章审核结论摘要 |
| 打包 / 发布 / build.ps1 | 第三章编码进度 + AGENTS.md |
| 知识库 / KB / knowledge_base | shared_memory_notes.md |

## 六、Agent分工

| Agent | 角色 | 当前任务 |
|-------|------|---------|
| guanli（管理） | 交叉审核 + 方案决策 + 记忆管理 | AGENTS.md + shared_memory_notes.md 维护 |
| xiaohua（小花） | 主编码 | src\TIAHelper.ps1 A1模块 |
| hanako（工程助理） | 外围文件 + 并行加速 | docs/kb/tools/assets |

## 七、与PLC项目的隔离边界

- 独立目录：D:\hana work\TIA-Helper\
- 独立知识库：不共享plc-kb的Milvus/error-patterns
- 独立Agent管线：不使用Parse→Code→Verify→Fix→Knowledge
- 共享规范：UTF-8 BOM、触发词逻辑、Agent协作模式
- 共享平台：GitHub + Gitee双源分发
