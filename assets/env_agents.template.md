# env_agents.md — 环境锚点（只在 TEST）

> **本文件存在 = TEST；不存在 = PROD。**
> 往 PROD 复制时排除本文件；在 PROD 看到它 = 复制漏了，删掉并按 PROD 规则执行。
> **路径永远优先于锚点**：矛盾时以路径为准，并报告锚点异常。

## 1. 本项目环境值

| 项 | TEST | PROD |
|---|---|---|
| 代码目录 | `<PROJ_TEST>` | `<PROJ_PROD>` |
| 站点 | `<HOST_TEST>` | `<HOST_PROD>` |
| 数据库 | `<DB_TEST>` | `<DB_PROD>` |
| 环境配置 | `<CONFIG_TEST>` | `<CONFIG_PROD>` |

> 账号密码不写进本文件，也不写进项目 `docs/`；需要时由开发者在环境本地提供。

## 2. 本项目特有同步排除

- `<PROJ>/docs/env_agents.md`
- `<PROJ>/<CONFIG>`
- `<PROJ>/test_*`
- `<PROJ>` 下运行时目录：`<UPLOAD_DIRS>`

## 3. 详细规则

见 `<WS_TEST>/ENVIRONMENTS.md` 与 `<PROJ_TEST>/AGENTS.md` 环境章节。

<!-- Source: CClog · Project Agent Architect -->
