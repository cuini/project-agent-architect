---
name: project-agent-architect
description: "项目 Agent 协作架构师（Project Agent Architect）。用于给指定项目文件夹搭建多 Agent 协作体系：只读分析目录与关键配置，判定是否存在测试/正式双环境；有双环境则生成环境区分规则、一键同步正式环境口令与预检流程，没有则询问用户（不回答默认单环境）；读取已有项目文档/AGENTS.md，按功能模块综合生成协作规则与共用文档包，供 WorkBuddy、Codex、Trae、Doubao 等 agent 共用。当用户说「给这个项目搭 agent 协作架构」「生成多 agent 协作文档」「把这个项目的 agent 协作文档做成 skill」「分析项目环境并配置同步规则」或指定一个文件夹要求建立/整理 Agent 协作规范时使用。"
---

# Project Agent Architect（项目 Agent 协作架构师）

> 来源署名：CClog

把任意项目文件夹里的零散规则、环境配置和功能文档，整理成一套**多 Agent 共用的协作架构**：
先判定测试/正式环境，再按功能模块写清协作方式，最后产出 `<WS>/agent_shared/` 共用包。

## 输入与产出

- **输入**：用户指定的文件夹 `<WS>`（工作区根或项目根）；可选正式环境路径 `<WS_PROD>`。
- **默认产出**：`<WS>/agent_shared/`
  - `README.md` —— 所有 agent 的统一入口（读序、口令、写权、冲突裁决）
  - `MODULES.md` —— 按功能模块的协作矩阵与红线
  - `ENVIRONMENTS.md` —— 环境对照 + 同步口令（单环境时写明单环境假设）
  - `HANDOFF_TEMPLATE.md` —— 交接单模板
- **可补充**：缺失的根 `AGENTS.md` / 项目 `AGENTS.md` / `ENVIRONMENTS.md` / `docs/README.md`（只在缺失时按模板补，已有文件不重写）。
- **来源署名**：生成或复制模板落盘时保留 `Source: CClog` 标记（Markdown 用 HTML 注释，脚本用注释行），仅用于区分来源，不改正文与解析结果。
- **硬底线**：
  1. 先只读分析，不改业务代码；创建/更新文档属于纯文档动作，按用户当次指令执行。
  2. 不覆盖已有文件：已存在时只补缺失段或追加带标记的段落，先报告差异。
  3. 不写账号密码、token、SMTP 密码、密钥；不编造未核实的事实。
  4. 同步命令默认**只预检**，必须等用户单独回复执行口令才动文件；本 skill 不代执行数据库变更、不代提交 git。

## 工作流

### 第 0 步：只读摸底（不写文件）

1. 确认 `<WS>`：取用户指定目录的绝对路径；若指定的只是子项目，向上找包含多个项目或工作区 `AGENTS.md` 的根，说明你选定的 `<WS>`。
2. 列目录与现有规则，记录「已有 / 缺失 / 冲突」：
   - 规则文件：`AGENTS.md`、`CLAUDE.md`、`.cursorrules`、`.cursor/rules/`、`.github/copilot-instructions.md`
   - 文档：`docs/`、`docs/README.md`、各项目 `docs/<模块>/`
   - 归档与协作区：`.<agent>/` 私有归档区、项目已有的测试 / QA 协作区（按项目现状）
   - 环境线索：`ENVIRONMENTS.md`、`docs/env_agents.md`、配置文件、同步/部署脚本
3. 运行环境探测脚本（只读，输出 JSON）：
   ```powershell
   pwsh -NoProfile -File "<skill目录>/scripts/detect_env.ps1" -Root "<WS>"
   ```
   若本机无 pwsh，按 `references/env-sync.md` 的探测清单手工读取配置。
4. 运行模块清单脚本（只读）：
   ```powershell
   pwsh -NoProfile -File "<skill目录>/scripts/inventory_modules.ps1" -Root "<WS>"
   ```
5. 读已有项目 `AGENTS.md` 与 `docs/README.md`，提取模块索引、口令、写权、目录规则，后续只引用不重复抄。

### 第 1 步：判定环境并写环境规则

按 `detect_env.ps1` 的 `verdict` 与证据分三支：

| 判定 | 动作 |
|---|---|
| **DUAL_ENV**（发现 TEST / PROD 两套） | 读两侧关键配置确认值（库名、路径、站点、配置文件、锚点文件、同步脚本），生成/更新 `ENVIRONMENTS.md`，写清环境对照、判定顺序、永不复制清单、一键同步正式环境口令与流程。 |
| **SINGLE_ENV**（明确单环境） | 写明「单环境」及依据；不杜撰正式环境。 |
| **UNKNOWN**（没发现双环境） | **向用户问一次**：「这个项目是否有测试和正式两套环境？」选项：有 / 没有 / 暂不确定。用户不回答、跳过或答「不确定」→ **默认按没有（单环境）处理**，在 `ENVIRONMENTS.md` 标注 `单环境（默认假设，用户未确认）`，不再反复追问。用户答「有」→ 追问缺的正式环境路径/库名（一次只问必要信息）→ 转 DUAL_ENV 分支。 |

**DUAL_ENV 必须落地以下内容**（模板见 `assets/ENVIRONMENTS.template.md`、`assets/env_agents.template.md`，细则见 `references/env-sync.md`）：

1. **环境对照表**：两侧工作区路径、项目路径、站点/入口、数据库名、配置文件、角色（TEST 可造数验证 / PROD 正式）。
2. **判定顺序**：绝对路径 → 锚点文件（TEST 专属 `docs/env_agents.md` 或 `ENVIRONMENTS.md`）→ 当前目录配置文件的库名；三者矛盾时停下问用户，**路径优先**。
3. **环境本地文件（永不复制）**：配置文件（如 `.env`、`config.*`）、环境锚点、`.<agent>/` 归档、临时文件/备份/`*.sql`（按项目约定）、运行时上传/日志、密钥。
4. **一键同步正式环境命令**：
   - 用户说「**同步到正式环境**」→ 只跑只读预检，按 `SYNC / ENV / PROD-LEAD / NEW / MANUAL` 分类，逐文件列「源、目标、字节、mtime」+ 明确不动的内容；
   - 停下等用户回复「**执行同步**」；执行时只碰清单内文件：先备份到 `.<agent>/backups/sync_<时间戳>/` → 复制 → 校验 MD5 / BOM / 换行 / 语法 → 报告目标环境配置未被覆盖、git 状态、回滚路径；**不代提交**；
   - 库/菜单差异附「建议执行 SQL」并另存 `.<agent>/sql/`；同步完成后附建议 git 提交文案；
   - 若有项目已有预检/同步脚本，直接引用；若没有，复制 `assets/sync_precheck.template.ps1` 到 `.<agent>/scripts/` 并按真实路径填参数（只读预检，执行仍等口令）。
   - 反向（正式→测试）如项目存在，用「同步到测试环境 / 执行拉取」同套流程，不要混淆口令。
5. 在共用 `README.md` 的「环境红线」中引用 `ENVIRONMENTS.md`，并把同步口令写入口令表。

### 第 2 步：按功能模块写协作方式

1. **收集模块**（多来源取并集）：
   - 工作区 / 项目 `AGENTS.md` 的「模块索引 / 模块文档索引」表
   - `<PROJ>/docs/README.md` 的「当前收录」表与 `docs/*/` 目录
   - 没有索引时：按一级业务目录、路由/菜单/入口文件归纳
2. **已有文档**：读每个模块 `docs/<模块>/` 的文档（至少 01 总览/流程、数据模型、坑与决策/变更记录），提取：代码目录、文档位置、关键红线 1–3 条、验证入口、最近维护者。
3. **没有文档的模块**：按现有思路生成（不编造）：
   - 扫描入口文件、权限/菜单 ID、关键表与状态字段、提交/审核流转；
   - 在 `docs/<模块>/01-总览与流程.md` 写骨架：模块定位 / 入口与权限 / 主流程 / 关键数据与状态 / 红线 / 验证方式 / 待核对项；
   - 文件头写：作者、模型（未知写「未暴露」）、生成时间、依据（代码/库/实测）、可信度（未实测标「中」或「低」）；
   - 明确标注「待核对」，不写行号、不写凭记忆的单据号。
4. **生成 `agent_shared/MODULES.md`**，每个模块一行：
   `模块 | 代码目录 | 文档目录 | 协作方式 | 关键红线 | 验证/交接要点`
   - 协作方式默认：**主开发 agent** 写代码 + 模块文档；**测试/QA agent** 只读代码 + 在独立测试区写脚本/报告；**复核/调研** 只读、只写自己归档区。
   - 通用协作规则写进 `agent_shared/README.md`，模块表里不重复长文；有特殊写权/只读模块在行内注明。
5. **不改别人结论**：文档与代码冲突时并列写「文档 X / 代码 Y — 待复核，以代码为准」，不静默覆盖。

### 第 3 步：生成多 Agent 共用包

按 `assets/shared/` 模板生成 `<WS>/agent_shared/`：

1. `README.md`：所有 agent 从这读起（WorkBuddy / Codex / Trae / Doubao 通用）
   - 读序：本文件 → 项目/工作区 `AGENTS.md` → `ENVIRONMENTS.md` → `MODULES.md` → 对应模块 `docs/`
   - 口令表：`开始执行`（改代码）、`优化代码简练文件`（删无用代码/文档，先备份）、双环境同步口令
   - 角色与写权、私有归档区 `.<agent>/{docs,scripts,sql,backups}`、一个文件一个写者、5 行开工声明、交接单路径、冲突裁决顺序
   - 指向已有规则文件，不复制全文；写明本包由谁维护、何时生成
2. `MODULES.md`（第 2 步产物）
3. `ENVIRONMENTS.md`（第 1 步产物）
4. `HANDOFF_TEMPLATE.md`（交接单模板）
5. 已有 `agent_shared/` 时：只补缺文件；追加内容用 `<!-- PAA:BEGIN --> ... <!-- PAA:END -->` 标记，不覆盖用户内容，并报告差异。
6. 如项目已有根 `AGENTS.md` 且用户允许更新文档：只在末尾追加一行指针（例：`多 Agent 共用入口见 agent_shared/README.md`），不改其它规则。

### 第 4 步：验收与汇报

- [ ] 环境结论有证据（或已记录「默认单环境，用户未确认」）
- [ ] 双环境：`ENVIRONMENTS.md` 含对照表、判定顺序、永不复制清单、一键同步口令与流程
- [ ] `MODULES.md` 覆盖全部模块；缺文档的模块已建骨架并标「待核对」
- [ ] `agent_shared/` 文件齐全且相对链接可解析
- [ ] 未改任何业务代码；未写入账号密码/密钥
- [ ] 已有文件未被静默覆盖

汇报用表格（`文件 | 内容`），末尾附一段「也就是说：」2–4 条短句总结。列出待用户确认项（例如正式环境路径、默认单环境假设）。

## 资源

- `scripts/detect_env.ps1`：只读环境探测，输出 JSON（项目、配置、锚点、同步脚本、文档线索、verdict）。
- `scripts/inventory_modules.ps1`：只读模块清单，扫描 `docs/` 目录与 `AGENTS.md` 模块表。
- `references/architecture.md`：分层、角色、冲突、交接、清理阈值等架构原则。
- `references/env-sync.md`：环境探测清单、双环境规则与同步 SOP。
- `references/module-collab.md`：模块缺文档时的生成骨架与协作矩阵写法。
- `assets/`：可直接复制填写的规则/环境/交接单/共用包模板与预检脚本模板。