# Project Agent Architect（项目 Agent 协作架构师）

> 来源署名：CClog

通用 Skill：分析指定项目文件夹，把零散规则、环境配置和功能文档整理成一套多 Agent 共用的协作架构。

## 能做什么

- **环境探测**：只读扫描目录、关键配置和文档，判断项目是否存在测试/正式双环境；有则生成环境区分与「同步到正式环境 → 执行同步」流程，没发现则询问一次（不回答默认单环境）。
- **模块协作**：读取已有 `AGENTS.md`、`docs/` 与功能文档，生成按模块的协作矩阵；缺文档的模块按骨架生成并标「待核对」。
- **共用文档包**：输出 `agent_shared/`（`README.md`、`MODULES.md`、`ENVIRONMENTS.md`、`HANDOFF_TEMPLATE.md`），供 WorkBuddy、Codex、Trae、Doubao 等 agent 共用。
- **来源标记**：所有生成文档、模板与脚本带 `Source: CClog` 标记，仅用于区分来源，不影响解析与运行。

## 目录结构

```text
SKILL.md
scripts/
  detect_env.ps1            # 只读环境探测，输出 JSON
  inventory_modules.ps1     # 只读模块清单，输出 JSON
references/
  architecture.md           # 多 Agent 协作架构原则
  env-sync.md               # 环境探测与同步 SOP
  module-collab.md          # 功能模块协作规则
assets/
  AGENTS.workspace.template.md
  PROJECTS.template.md
  ENVIRONMENTS.template.md
  env_agents.template.md
  docs_README.template.md
  sync_precheck.template.ps1
  shared/
    README.template.md
    MODULES.template.md
    HANDOFF.template.md
```

## 安装

把本仓库克隆或复制到 agent 的 Skill 目录，保持 `SKILL.md` 在根目录，例如：

```powershell
git clone https://github.com/cuini/project-agent-architect.git "<用户数据目录>\.doubao\agent_mode\workspace\.user_skills\project-agent-architect"
```

其他支持 Skill 的 agent（WorkBuddy / Codex / Trae 等）按其 Skill 目录约定放置同名文件夹即可。

## 使用

在对话中要求 agent：

- 「给这个项目搭 agent 协作架构」
- 「生成多 agent 协作文档」
- 「分析项目环境并配置同步规则」

Skill 会先只读探测目标目录，再按工作流生成环境规则、模块协作矩阵与 `agent_shared/` 共用文档包。
