# sap-for-agents-skills

**sap-for-agents** 网关的 Agent Skill —— 纯 [Agent Skills](https://agentskills.io)(SKILL.md)开放标准分发,面向任意支持的 AI 编程工具:Claude Code、Codex CLI、OpenCode、Cursor、Gemini CLI、WorkBuddy、DeepSeek Harness 等。

安装本 skill 后,AI 编程助手即学会如何操作 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 网关:搜索/检视/调用任意 SAP RFC & BAPI 函数模块、读透明表与 DDIC 类型、ST22 转储分诊、**创建/修改/激活 ABAP 对象**(prog/class/intf/func/CDS/RAP/DDIC)、跑 ABAP 片段与 ABAP Unit(含覆盖率)、ATC 质量检查、管理 CTS 传输请求、**abapGit 风格导出导入包与单对象**、**把 SAP 包接到 git 仓库**(repos list/add/status/pull/push/delete)、安装与调用**瘦插件**、代码导航(where-used / outline / hierarchy / 版本历史 / 上下文打包 / 跨对象 grep)、**远程 ABAP 调试**。

> 本仓库只包含**面向 AI 的技能文档**(`skills/sap-for-agents/`),不含网关本体——REST 服务、MCP 服务器与全部实现在 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 仓库,需另行运行。

## 前置要求

- 运行中的 sap-for-agents 网关(默认 `http://127.0.0.1:3000`)。skill 快照对应网关 **v0.26.0**;SKILL 内置了实时文档自动刷新逻辑,运行中网关的 `/agents.md` 始终优先于快照。
- 任意支持 Agent Skills 的 AI 编程工具(SKILL.md + name/description frontmatter 标准格式)。

## 安装

### 方式一:install.sh(推荐)

```bash
git clone https://github.com/Jack-Liang/sap-for-agents-skills.git
cd sap-for-agents-skills
./install.sh                    # 默认软链到 ~/.agents/skills/
./install.sh ~/.claude/skills   # 或指定任意工具的 skills 目录
```

脚本以**软链**方式安装:一份真源、多工具共享;目标已存在同名 skill 时拒绝覆盖并提示。

### 方式二:手动复制/软链

把 `skills/sap-for-agents/` 复制(或软链,推荐)到所用工具的 skills 目录:

| 工具 | skills 目录 |
|------|-------------|
| Claude Code | `~/.claude/skills/` |
| Codex CLI | `~/.codex/skills/` |
| OpenCode | `~/.opencode/skills/` |
| WorkBuddy | `~/.workbuddy/skills/` |
| 其他(Cursor / Gemini CLI / Windsurf / DeepSeek Harness 等) | 各自的 skills 约定路径 |

软链一份真源、多工具共享:

```bash
SKILL_SRC=/path/to/sap-for-agents-skills/skills/sap-for-agents
ln -s "$SKILL_SRC" ~/.claude/skills/sap-for-agents
ln -s "$SKILL_SRC" ~/.workbuddy/skills/sap-for-agents
```

更新 = 在本仓库 `git pull`(软链安装立即生效;复制安装的重新复制一次)。

> 若目标目录已存在(例如本机已有开发版 `sap-for-agents` skill),换个目录名软链(如 `sap-for-agents-skills`),避免同名 skill 撞车。

## 目录结构

```
install.sh                          # 通用安装脚本(软链到任意工具的 skills 目录)
skills/
└── sap-for-agents/                 # 标准 Agent Skill(所有工具共用)
    ├── SKILL.md                     # AI 入口:网关发现、鉴权判定、版本自愈、工作流、22 条规则、参考索引
    └── references/
        ├── gateway_api.md           # 函数与数据面:registry/搜索/检视/doc/源码/DDIC/rfc/读表/dumps
        ├── objects_api.md           # ABAP 对象面:创建/全量写/replace/syntax/删除/meta/包与单对象导出导入
        ├── repos_plugins_api.md     # 生态面:abapGit 仓库六端点、SAP 侧桥、瘦插件
        ├── agentops_api.md          # 运行面与只读导航:abap run/aunit/atc/cts/where-used/sweep/format
        ├── debugger_api.md          # 远程调试:断点/会话/栈/变量/步进
        ├── config_api.md            # 配置与鉴权:/api/setup、系统 CRUD、auth.*/adt.*、OAuth、多系统
        ├── ddic_xml.md              # 结构化 DDIC(doma/dtel/ttyp)ADT XML 模板
        └── learned.md               # 实测经验库基线(append-only,公共部分)
```

> 网关文档缓存与个人经验在 `~/.sap-for-agents/`(`SAP_SKILL_CACHE` 可覆盖)——这是网关的状态目录约定,与所用编程工具无关,各工具共享同一份。
> 公共经验请提到本仓库 `skills/sap-for-agents/references/learned.md`;个人/环境相关经验写 `$CACHE/learned.md`,skill 更新不会覆盖。

## 版本

当前 **0.4.1**(2026-12-18)。skill 版本与网关版本独立演进;变更主要跟随网关端点与实测踩坑沉淀。

- **0.4.1** — 快照追平网关 v0.27.0(待发布,主干先行)的 MCP 面:协议协商升级 2025-03-26/2025-06-18 双版本(2025-06-18 起 tools/call 带 structuredContent,按 MCP-Protocol-Version 头逐请求判定;不再盲目回显客户端版本),MCP 工具补齐开发闭环七件 run_abap / run_aunit / run_atc / cts_manage / objects_search / grep_source / read_table_osql(agentops_api.md ⑪)。
- **0.4.0** — 去除编辑器插件封装(删除 marketplace 清单与 plugin 清单),仓库改为纯 Agent Skills 布局(`skills/sap-for-agents/`);新增通用安装脚本 `install.sh`;SKILL.md 移除旧缓存路径兼容与插件更新机制,改为「更新本 Skill」(git pull + 重新复制/软链)
- **0.3.0** — 快照追平网关 **v0.26.0**(原 v0.24.0),references 由 3 份重组为 7 份:新增 `repos_plugins_api.md`(abapGit 仓库六端点 + SAP 侧桥安装 + 瘦插件)、`agentops_api.md`(abap run / aunit / atc / cts / 导航 / `activate/sweep`)、`debugger_api.md`(远程调试)、`config_api.md`(setup / auth 块 / OAuth / 多系统);`objects_api.md` 补单对象 `/api/export/object` 与 `/api/import/object`、meta 的 `lock_probe_degraded`;`gateway_api.md` 补 `/api/systems` 的 `abapgit` / `bridge` 字段。SKILL.md 规则扩到 22 条(repo 凭据与冲突纪律、`activate/sweep` 收尾),自愈缓存目录迁到 `~/.sap-for-agents/`(兼容更早的旧缓存路径),经验库拆公共基线(`references/learned.md`)+ 个人(`$CACHE/learned.md`)
- **0.2.2** — SKILL.md 新增「网关不可达时」(探活失败 → 指引安装,不在 skill 层自动装网关)与「学习沉淀」(registry / `$CACHE/learned.md` / 回流上游,三层防 skill 更新丢失);吸收早期实战沉淀 `sap-rfc-gateway` skill 的 5 条坑(DATA_BUFFER_EXCEEDED、shell WHERE 引号、X-structure、DDIC 对透明表、localhost 走 curl);约束 #5 补 return_table 键缺席;skill 源指向本仓库
- **0.2.1** — 文档补充:aUnit/ATC 响应字段解析(`programs[].test_classes[].methods[]`、`messageTitle`)、「816 保存扫描器的语法限制」节(RETURNING 全类型化、`IS BOUND` 操作数表达式、对象依赖创建顺序);示例传输号泛化
- **0.2.0 及更早** — 早期版本,历史变更见 git

## 相关仓库

- [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) —— 网关本体(Rust,MIT)
- [sap-abap-ood](https://github.com/Jack-Liang/sap-abap-ood) —— ABAP 面向对象设计 Skill(设计原则/模式/重构;本 skill 负责把设计落地到系统,二者互补)

## 许可证

[MIT](./LICENSE)
