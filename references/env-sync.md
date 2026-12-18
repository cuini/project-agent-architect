# 环境探测与同步规则

## 1. 只读探测清单

先看目录，再看配置，最后看文档/脚本。全程只读。

### 1.1 文件与目录线索

- 环境锚点：`ENVIRONMENTS.md`、`docs/env_agents.md`、`.env.test`、`.env.production`、`config.test.*`、`config.prod.*`
- 配置文件：`config.php`、`.env`、`config.json/yml`、`settings.py`、`application*.yml`、`appsettings*.json`、`docker-compose*.yml`
- 同步/部署脚本：`*sync*`、`*deploy*`、`*publish*`、`*release*`（含 `.<agent>/scripts/`）
- 文档线索：根/项目 `AGENTS.md`、`README.md`、`docs/README.md`、部署说明
- 兄弟目录：同名项目是否存在于另一根目录（如测试与正式分别位于 `<WS_TEST>`、`<WS_PROD>`）
- git：分支、remote、同一项目的多个 checkout

### 1.2 关键配置字段（只读字段值，不读密码）

- 数据库名：`DBName`、`DB_NAME`、`DATABASE`、`DATABASE_URL`
- 环境标识：`APP_ENV`、`NODE_ENV`、`ENVIRONMENT`、`RAILS_ENV`
- 路径/站点：`WWW_ROOT`、`APP_URL`、`BASE_URL`、`DOCUMENT_ROOT`、`SERVER_NAME`
- 环境相关常量：权限/菜单 ID、站点域名、物理路径等（同步时保留目标环境值）

禁止把 `password/passwd/secret/token/api_key/credential` 行的值写进报告。

### 1.3 判定口径

满足任一 → `DUAL_ENV`：

- 发现两个不同数据库名，或两份只有环境值不同的配置文件；
- 存在 `ENVIRONMENTS.md` / `docs/env_agents.md` 等锚点，且文档/配置提到测试与正式；
- 存在同步/部署脚本，且文档/脚本有 TEST/PROD 线索；
- 用户直接提供正式环境路径。

否则 → `UNDETERMINED`（没发现双环境证据）。

### 1.4 没发现双环境时怎么问

向用户问一次：

> 这个项目是否有测试和正式两套环境？（有 / 没有 / 暂不确定）

- 答「有」→ 追问缺的正式环境路径、库名/配置文件（一次只问必要项），转 DUAL_ENV。
- 答「没有」→ 单环境。
- 不回答 / 跳过 / 「暂不确定」→ **默认按没有（单环境）处理**，在 `ENVIRONMENTS.md` 写 `单环境（默认假设，用户未确认）`，不重复追问。

## 2. 双环境文档必须写什么

`ENVIRONMENTS.md`（每个环境各一份，环境本地文件，**禁止跨环境复制**）：

1. 我是谁：环境、工作区、项目、站点、数据库（以当前目录配置文件为准）、写库规则、造数规则、回滚方式。
2. 对照环境：本环境 vs 对照环境的路径/站点/库/配置文件。
3. 环境值清单：哪些文件里哪些值属于环境值（同步判 `ENV` 的依据）；同步时差异只落在这些值 → 保留目标环境值，永不覆盖。
4. 同步方向与口令：TEST→PROD `同步到正式环境` → 预检清单 → `执行同步`；反向（如有）`同步到测试环境` → `执行拉取`。
5. 永不复制清单。
6. 工具与命令（运行时、语法检查、数据库客户端、git 绝对路径）。
7. 变更记录。

`docs/env_agents.md`（或对应锚点，**只放 TEST**）：

- 声明「本文件存在 = TEST；不存在 = PROD」+ 路径优先；
- 本项目环境值对照表（不写账号密码）；
- 本项目特有排除项；
- 指向 `ENVIRONMENTS.md` 与项目规则。

### 环境判定三步（路径优先）

1. **绝对路径**：命中所属环境根目录 → 结论；其它路径 → `UNKNOWN`，停下问用户。
2. **锚点文件**：TEST 有 `docs/env_agents.md`，PROD 不应有；锚点出现在 PROD = 复制漏了，报告并删除。
3. **配置值**：读当前目录配置文件的库名/站点，与 `ENVIRONMENTS.md` 比对；不一致停下，不要猜。

三者矛盾时**以路径为准**，并把锚点/配置异常报给用户。

## 3. 一键同步正式环境 SOP

触发口令：用户说「**同步到正式环境**」= 只预检，不动文件；用户回复「**执行同步**」= 按刚展示的清单执行。口令只对当次清单有效，源变了要重跑预检。

| 阶段 | 动作 | 写文件 |
|---|---|---|
| 0 预检 | 识别环境、算差异、查风险 | 否 |
| 1 列清单 | 逐文件列源/目标/字节/mtime + 明确不动部分 | 否 |
| 2 等口令 | 停下等 `执行同步` | 否 |
| 3 备份 | 将被覆盖/删除的目标文件备份到 `.<agent>/backups/sync_<时间戳>/` | 是 |
| 4 执行 | 只复制清单内文件；删除项移入备份，不硬删 | 是 |
| 5 校验 | MD5、BOM/换行、语法、目标配置未被覆盖、页面/接口冒烟 | 否 |
| 6 报告 | 同步了什么、没动什么、git 状态、回滚路径；不代提交 | 否 |

### 分类判定（内容差异 + mtime + 环境值）

| 类 | 判据 | 动作 |
|---|---|---|
| `SYNC` | 内容不同且源 mtime 更新 | 列入待同步清单 |
| `ENV` | 差异只在环境值（库名/路径/菜单 ID 等） | 保留目标值，永不覆盖 |
| `PROD-LEAD` | 内容不同但目标 mtime 更新 | 禁止覆盖，报告 |
| `NEW` | 目标缺文件 | 不自动纳入，点名才带 |
| `MANUAL` | 内容不同且 mtime 相同 | 人工判断 |

### 永不复制清单

- 环境本地文件：`ENVIRONMENTS.md`、`docs/env_agents.md`、项目配置文件（`.env`、`config.*`、`config/local.*`）
- 环境值：权限/菜单 ID、域名、物理路径、公司名
- 私域：`.<agent>/`
- 临时/备份：`__*`、`_*`、`*.bak`、`backups/`、`*.tmp`
- 运行时：uploads、logs、cache、`node_modules/`、`vendor/`
- 密钥：`.env`、token、SMTP 密码
- 测试专属：`test_*`
- 项目禁止的：如项目约定不存 `*.sql`

### 同步后检查顺序

1. 目标环境配置未被覆盖（库名/根路径/域名/公司名仍是目标值）——第一项。
2. 逐文件 MD5 与源一致；不一致立即回滚该文件。
3. 文件属性按项目契约核对（BOM/换行/编码；不要一刀切）。
4. 用目标环境运行时跑语法检查（`php -l` / `node --check` / `python -m py_compile`）。
5. 页面/接口冒烟：关键入口 200、含预期关键字、无 Fatal/forbidden。
6. git 状态只报告，**不代提交**；同步完成后给一段可复制的建议提交文案。
7. 清理同步用临时文件。

### 数据库/菜单差异

发现两端库结构/数据不一致（缺列/缺菜单/UseStatus 未启用等）时：报告里直接给可整段复制执行的 SQL（注明目标库名、含执行后核对 SELECT），并另存到 `.<agent>/sql/`；agent 不代执行数据库，由用户手工执行。

### 反向同步与回滚

- 反向（如有）：`同步到测试环境` 只预检列清单 → `执行拉取` 才执行；语义、排除清单、校验、manifest 同套。
- 回滚凭备份目录 + manifest，按文件逐项还原；**禁止** `git checkout .`、`git reset --hard`、`git clean -fd`，只允许单文件 `git checkout -- <path>`。
- 生产库破坏性操作（DROP / 批量 UPDATE / DELETE / ALTER）前必须先 `mysqldump`。

<!-- Source: CClog · Project Agent Architect -->
