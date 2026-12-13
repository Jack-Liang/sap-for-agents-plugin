# sap-for-agents-plugin

ZCode 插件 —— 为 AI 原生 SAP 网关 [**sap-for-agents**](https://github.com/Jack-Liang/sap-for-agents) 提供 Agent 技能封装(SKILL + 端点参考文档)。

安装本插件后,AI 编程助手即学会如何操作 sap-for-agents 网关:搜索/检视/调用任意 SAP RFC & BAPI 函数模块、读透明表数据、ST22 转储分诊、**创建/修改/激活 ABAP 对象**(prog/class/intf/func/CDS/DDIC)、跑 ABAP Unit(含覆盖率)与 ATC 质量检查、管理 CTS 传输请求、包导入导出等。

> 插件只包含**面向 AI 的技能文档**(`skills/sap-for-agents/`),不含网关本体——REST 服务、MCP 服务器与全部实现在 [sap-for-agents](https://github.com/Jack-Liang/sap-for-agents) 仓库,需另行运行。

## 前置要求

- 运行中的 sap-for-agents 网关(默认 `http://127.0.0.1:3000`)。插件文档基于网关 v0.24 编写,在 v0.26 上实测主要流程兼容;实时接口以运行中网关的 `/agents.md` 为准。
- ZCode(插件使用 `.zcode-plugin/plugin.json` 清单,面向 ZCode 插件体系)。

## 安装

**方式一:作为 marketplace 添加**(推荐)——把本仓库添加为 ZCode marketplace(repo: `Jack-Liang/sap-for-agents-plugin`,根目录即 `marketplace.json`),然后安装其中的 `sap-for-agents` 插件。

**方式二:手动安装**——`git clone` 本仓库后,把 `sap-for-agents/` 目录复制进你的本地 marketplace 目录,并在其 `marketplace.json` 的 `plugins` 数组中注册(格式参考本仓库根部的 `marketplace.json`)。

## 目录结构

```
marketplace.json            # marketplace 清单(插件名/版本/描述)
sap-for-agents/
├── .zcode-plugin/plugin.json
└── skills/sap-for-agents/
    ├── SKILL.md                     # AI 入口:网关发现、鉴权判定、端点总览、工作流
    └── references/
        ├── setup-and-admin.md       # 网关安装引导、多系统配置、运行期管理
        ├── api-endpoints.md         # 全端点参考:RFC/BAPI、读表、dump、ADT、测试、CTS
        └── code-write.md            # ABAP 对象写编排:锁→写→激活、replace/PUT 语义、响应解析、816 语法限制
```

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
