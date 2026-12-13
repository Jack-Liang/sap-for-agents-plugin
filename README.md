# sap-for-agents-plugin

**sap-for-agents** 网关的 Agent Skill 封装 —— 面向任意支持 [Agent Skills](https://agentskills.io)(SKILL.md)开放标准的 AI 编程工具:ZCode、Claude Code、Codex CLI、OpenCode、Cursor、Gemini CLI、WorkBuddy 等。

安装本 skill 后,AI 编程助手即学会如何操作 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 网关:搜索/检视/调用任意 SAP RFC & BAPI 函数模块、读透明表数据、ST22 转储分诊、**创建/修改/激活 ABAP 对象**(prog/class/intf/func/CDS/DDIC)、跑 ABAP Unit(含覆盖率)与 ATC 质量检查、管理 CTS 传输请求、包导入导出等。

> 本仓库只包含**面向 AI 的技能文档**(`sap-for-agents/skills/`),不含网关本体——REST 服务、MCP 服务器与全部实现在 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 仓库,需另行运行。仓库根目录附带 ZCode marketplace 清单(`marketplace.json`),方便 ZCode 用户一键安装;其他工具走下方通用安装方式即可。

## 前置要求

- 运行中的 sap-for-agents 网关(默认 `http://127.0.0.1:3000`)。skill 文档基于网关 v0.24 编写,在 v0.26 上实测主要流程兼容;SKILL 内置了实时文档自动刷新逻辑,以运行中网关的 `/agents.md` 为准。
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

### ZCode:marketplace 一键

根目录 `marketplace.json` 即 ZCode marketplace 清单——把本仓库添加为 ZCode marketplace(repo: `Jack-Liang/sap-for-agents-plugin`),安装其中的 `sap-for-agents` 插件,后续在 ZCode 里更新插件完成升级。

## 目录结构

```
marketplace.json                    # ZCode marketplace 清单(仅 ZCode 安装方式使用)
sap-for-agents/
├── .zcode-plugin/plugin.json       # ZCode 插件清单(仅 ZCode 安装方式使用)
└── skills/sap-for-agents/          # 标准 Agent Skill(所有工具共用)
    ├── SKILL.md                     # AI 入口:网关发现、鉴权判定、端点总览、工作流、学习沉淀
    └── references/
        ├── setup-and-admin.md       # 网关安装引导、多系统配置、运行期管理
        ├── api-endpoints.md         # 全端点参考 + 实战坑
        └── code-write.md            # ABAP 对象写编排、响应解析、816 语法限制
```

> SKILL 的实时文档缓存在 `~/.zcode/sap-for-agents/`——这是网关的状态目录约定,与所用编程工具无关,各工具共享同一份缓存。

## 版本

当前 **0.2.2**(2026-12-13)。插件版本与网关版本独立演进;变更主要跟随网关端点与实测踩坑沉淀。

- **0.2.2** — SKILL.md 新增「网关不可达时」(探活失败 → 指引安装,不在 skill 层自动装网关)与「学习沉淀」(registry / `$CACHE/learned.md` / 回流上游,三层防插件更新丢失);吸收早期实战沉淀 `sap-rfc-gateway` skill 的 5 条坑(DATA_BUFFER_EXCEEDED、shell WHERE 引号、X-structure、DDIC 对透明表、localhost 走 curl);约束 #5 补 return_table 键缺席;插件源指向本仓库
- **0.2.1** — 文档补充:aUnit/ATC 响应字段解析(`programs[].test_classes[].methods[]`、`messageTitle`)、「816 保存扫描器的语法限制」节(RETURNING 全类型化、`IS BOUND` 操作数表达式、对象依赖创建顺序);示例传输号泛化
- **0.2.0 及更早** — 随本地 marketplace 迭代,历史变更见 git

## 相关仓库

- [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) —— 网关本体(Rust,MIT)
- [sap-abap-ood](https://github.com/Jack-Liang/sap-abap-ood) —— ABAP 面向对象设计 Skill(设计原则/模式/重构;本插件负责把设计落地到系统,二者互补)

## 许可证

[MIT](./LICENSE)
