# sap-for-agents-plugin

**sap-for-agents** 网关的 Agent Skill 封装 —— 面向任意支持 [Agent Skills](https://agentskills.io)(SKILL.md)开放标准的 AI 编程工具:ZCode、Claude Code、Codex CLI、OpenCode、Cursor、Gemini CLI、WorkBuddy 等。

安装本 skill 后,AI 编程助手即学会如何操作 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 网关:搜索/检视/调用任意 SAP RFC & BAPI 函数模块、读透明表与 DDIC 类型、ST22 转储分诊、**创建/修改/激活 ABAP 对象**(prog/class/intf/func/CDS/RAP/DDIC)、跑 ABAP 片段与 ABAP Unit(含覆盖率)、ATC 质量检查、管理 CTS 传输请求、**abapGit 风格导出导入包与单对象**、**把 SAP 包接到 git 仓库**(repos list/add/status/pull/push/delete)、安装与调用**瘦插件**、代码导航(where-used / outline / hierarchy / 版本历史 / 上下文打包 / 跨对象 grep)、**远程 ABAP 调试**。

> 本仓库只包含**面向 AI 的技能文档**(`sap-for-agents/skills/`),不含网关本体——REST 服务、MCP 服务器与全部实现在 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 仓库,需另行运行。仓库根目录附带 ZCode marketplace 清单(`marketplace.json`),方便 ZCode 用户一键安装;其他工具走下方通用安装方式即可。

## 前置要求

- 运行中的 sap-for-agents 网关(默认 `http://127.0.0.1:3000`)。skill 快照对应网关 **v0.26.0**;SKILL 内置了实时文档自动刷新逻辑,运行中网关的 `/agents.md` 始终优先于快照。
- 任意支持 Agent Skills 的 AI 编程工具(SKILL.md + name/description frontmatter 标准格式)。

## 安装

### 通用方式(任何工具)

```bash
git clone https://github.com/Jack-Liang/sap-for-agents-plugin.git
```

把其中的 skill 目录复制(或**软链**,推荐)到所用工具的 skills 目录:

| 工具 | skills 目录 |
|------|-------------|
| ZCode(手动方式) | `~/.agents/skills/` 或 `~/.zcode/skills/` |
| Claude Code | `~/.claude/skills/` |
| Codex CLI | `~/.codex/skills/` |
| OpenCode | `~/.opencode/skills/` |
| WorkBuddy | `~/.workbuddy/skills/` |
| Cursor / Gemini CLI / Windsurf 等 | 各自 skills 约定路径 |

软链一份真源、多工具共享:

```bash
SKILL_SRC=/path/to/sap-for-agents-plugin/sap-for-agents/skills/sap-for-agents
ln -s "$SKILL_SRC" ~/.claude/skills/sap-for-agents
ln -s "$SKILL_SRC" ~/.workbuddy/skills/sap-for-agents
```

更新 = 在本仓库 `git pull`,所有软链它的工具立即生效。

> 若目标目录已存在(例如本机已有开发版 `sap-for-agents` skill),换个目录名软链(如 `~/.workbuddy/skills/sap-for-agents-plugin`),避免同名 skill 撞车。

### ZCode:marketplace 一键

根目录 `marketplace.json` 即 ZCode marketplace 清单——把本仓库添加为 ZCode marketplace(repo: `Jack-Liang/sap-for-agents-plugin`),安装其中的 `sap-for-agents` 插件,后续在 ZCode 里更新插件完成升级。

## 目录结构

```
marketplace.json                    # ZCode marketplace 清单(仅 ZCode 安装方式使用)
sap-for-agents/
├── .zcode-plugin/plugin.json       # ZCode 插件清单(仅 ZCode 安装方式使用)
└── skills/sap-for-agents/          # 标准 Agent Skill(所有工具共用)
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

> 网关文档缓存与个人经验在 `~/.sap-for-agents/`(`SAP_SKILL_CACHE` 可覆盖;0.2.x 旧路径 `~/.zcode/sap-for-agents/` 仍被兼容读取)——这是网关的状态目录约定,与所用编程工具无关,各工具共享同一份。
> 公共经验请提到本仓库 `references/learned.md`;个人/环境相关经验写 `$CACHE/learned.md`,插件更新不会覆盖。

## 版本

当前 **0.3.0**(2026-12-14)。插件版本与网关版本独立演进;变更主要跟随网关端点与实测踩坑沉淀。

- **0.3.0** — 快照追平网关 **v0.26.0**(原 v0.24.0),references 由 3 份重组为 7 份:新增 `repos_plugins_api.md`(abapGit 仓库六端点 + SAP 侧桥安装 + 瘦插件)、`agentops_api.md`(abap run / aunit / atc / cts / 导航 / `activate/sweep`)、`debugger_api.md`(远程调试)、`config_api.md`(setup / auth 块 / OAuth / 多系统);`objects_api.md` 补单对象 `/api/export/object` 与 `/api/import/object`、meta 的 `lock_probe_degraded`;`gateway_api.md` 补 `/api/systems` 的 `abapgit` / `bridge` 字段。SKILL.md 规则扩到 22 条(repo 凭据与冲突纪律、`activate/sweep` 收尾),自愈缓存目录迁到 `~/.sap-for-agents/`(兼容旧 `~/.zcode/`),经验库拆公共基线(`references/learned.md`)+ 个人(`$CACHE/learned.md`)
- **0.2.2** — SKILL.md 新增「网关不可达时」(探活失败 → 指引安装,不在 skill 层自动装网关)与「学习沉淀」(registry / `$CACHE/learned.md` / 回流上游,三层防插件更新丢失);吸收早期实战沉淀 `sap-rfc-gateway` skill 的 5 条坑(DATA_BUFFER_EXCEEDED、shell WHERE 引号、X-structure、DDIC 对透明表、localhost 走 curl);约束 #5 补 return_table 键缺席;插件源指向本仓库
- **0.2.1** — 文档补充:aUnit/ATC 响应字段解析(`programs[].test_classes[].methods[]`、`messageTitle`)、「816 保存扫描器的语法限制」节(RETURNING 全类型化、`IS BOUND` 操作数表达式、对象依赖创建顺序);示例传输号泛化
- **0.2.0 及更早** — 随本地 marketplace 迭代,历史变更见 git

## 相关仓库

- [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) —— 网关本体(Rust,MIT)
- [sap-abap-ood](https://github.com/Jack-Liang/sap-abap-ood) —— ABAP 面向对象设计 Skill(设计原则/模式/重构;本插件负责把设计落地到系统,二者互补)

## 许可证

[MIT](./LICENSE)
