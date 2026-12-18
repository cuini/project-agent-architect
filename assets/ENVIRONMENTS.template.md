# ENVIRONMENTS.md — <工作区名>

> **ENV**：<TEST / PROD / 单环境>
> 本文件是环境本地文件，**禁止跨环境复制**。环境判定：绝对路径优先，锚点辅助；矛盾时以路径为准并停下问用户。
> 生成：<YYYY-MM-DD> · 依据：<实际读取的配置/脚本路径>

## 0. 结论

- 判定：<DUAL_ENV 双环境 | 单环境（默认假设，用户未确认）>
- 依据：<检测到的锚点/配置文件/同步脚本/用户回答>

## 1. 我是谁

| 项 | 值 |
|---|---|
| 环境 | <TEST 验证/回归 / PROD 正式 / 单环境> |
| 工作区 | `<WS>` |
| 项目 | `<PROJ>` |
| 站点/入口 | `<HOST>` |
| 数据库 | `<DB>`（以 `<PROJ>/<config>` 的 DBName 为准） |
| 代码回滚 | <git / `.<agent>/backups/`> |
| 写库规则 | <自由造数 / 仅业务必需，破坏性操作前 mysqldump> |
| 造数 | <允许 / 禁止> |

## 2. 对照环境

| 项 | 本环境 | 对照环境 |
|---|---|---|
| 工作区 | `<WS>` | `<WS_COUNTERPART>` |
| 项目 | `<PROJ>` | `<PROJ_COUNTERPART>` |
| 站点 | `<HOST>` | `<HOST_COUNTERPART>` |
| 数据库 | `<DB>` | `<DB_COUNTERPART>` |
| 环境配置文件 | `<CONFIG>` | `<CONFIG_COUNTERPART>` |
| 锚点文件 | `<docs/env_agents.md 仅 TEST>` | 无 |

## 3. 环境值清单（同步判 ENV 的依据）

| 文件 | 环境值 | 本环境 | 对照环境 |
|---|---|---|---|
| `<CONFIG>` | DBName | `<DB>` | `<DB_COUNTERPART>` |
| `<CONFIG>` | 根路径 / WWW_ROOT |  |  |
| `<CONFIG>` | 环境相关常量（权限/菜单 ID、站点、路径等） |  |  |

> 同步时差异**只落在本表列出的值** → 判 `ENV`，保留目标环境值，永不覆盖。

## 4. 环境判定三步

1. **绝对路径**：命中 `<WS>` 或 `<WS_COUNTERPART>` → 对应环境；其它路径 → 停下问用户。
2. **锚点文件**：`<PROJ>/docs/env_agents.md` 存在 → 候选 TEST；不存在 → 候选 PROD；PROD 出现它 = 误复制，报告并删除。
3. **配置值**：读当前目录配置文件的 DBName/站点，与本节表比对；不一致停下。

## 5. 一键同步命令与 SOP

| 口号 | 动作 |
|---|---|
| `同步到正式环境` | 只读预检 + 逐文件清单 + 分类 `SYNC / ENV / PROD-LEAD / NEW / MANUAL`，不动文件 |
| `执行同步` | 按刚展示清单：备份 → 只复制清单内文件 → 校验 → 报告 |

- 预检脚本：`<脚本路径或“按脚本模板新建”>`（只读）
- 执行要点：只碰清单内文件；先备份到 `.<agent>/backups/sync_<时间戳>/`；不整目录覆盖；权限/菜单 ID 等环境值保留目标值；目标环境配置未被覆盖为第一项校验；不代提交 git；库/配置差异附建议 SQL 另存 `.<agent>/sql/`；完成后附建议提交文案。
- 反向（如有）：`同步到测试环境` → 预检 → `执行拉取`。

## 6. 永不复制清单

- 本文件 `ENVIRONMENTS.md`、`<PROJ>/docs/env_agents.md`
- `<CONFIG>`（如 `.env`、`config.*`）
- `.<agent>/` 归档区
- `__*`、`_*`、`*.bak`、`backups/`、`*.tmp`
- 运行时上传/日志/缓存、`node_modules/`、`vendor/`
- 密钥、token、SMTP 密码
- 测试专属 `test_*`；项目禁止的 `*.sql`

## 7. 变更记录

| 日期 | 内容 |
|---|---|
| <YYYY-MM-DD> | 建立本文件 |

<!-- Source: CClog · Project Agent Architect -->
