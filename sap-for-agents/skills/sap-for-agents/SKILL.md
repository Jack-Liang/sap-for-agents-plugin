---
name: sap-for-agents
description: 通过 sap-for-agents REST 网关操作 SAP 系统:搜索、检视、调用 RFC/BAPI 函数模块,读取透明表数据,分析 ABAP short dump(ST22),创建/修改/删除 ABAP 对象(prog、class、func、CDS、DDIC)。当用户要求操作 SAP、查询 SAP 数据、调用 BAPI、排查 dump、读写 ABAP 代码,或提到 sap-for-agents / SAP 网关时使用。Operate SAP over HTTP via the sap-for-agents gateway (RFC/BAPI invoke, table read, ST22 dump triage, ABAP code editing).
---

# sap-for-agents:SAP RFC/BAPI → REST 网关操作

sap-for-agents 把 SAP RFC/BAPI 函数模块暴露为 HTTP 端点。无需安装 SAP 客户端,即可搜索、检视、调用函数模块、读表、分析 dump、修改 ABAP 代码。
项目主页:https://github.com/Jack-Liang/sap-for-agents

## 网关地址与认证

- 默认 `http://127.0.0.1:3000`;会话内可用环境变量 `SAP_GATEWAY_URL` 覆盖(下方示例统一用 `BASE`)。
- 鉴权:默认本地无鉴权。若部署者设置了 `SAP_API_KEY`,所有 `/api/*` 需要 `Authorization: Bearer <token>`;`/health`、`/ready`、`/api/version`、`/openapi.json`、`/agents.md` 永远公开。
- 判断是否需要 token:看 `GET /api/version` → `capabilities.auth`,不要靠试探 401。需要时向用户要 token 并从环境变量读取,不要写死在命令里。

## 版本自动更新(每次会话自检)

`references/` 是随插件打包的静态快照(对应某个网关版本时点);网关的 `/agents.md` 才是实时文档。每次会话先自检网关版本,版本变化时自动刷新本地缓存 —— skill 的知识自动跟随网关更新:

```bash
BASE=${SAP_GATEWAY_URL:-http://127.0.0.1:3000}
CACHE="$HOME/.zcode/sap-for-agents"
VER=$(curl -s --max-time 5 "$BASE/api/version" | grep -o '"version":"[^"]*"' | tail -1 | cut -d'"' -f4)
if [ -n "$VER" ] && [ "$VER" != "$(cat "$CACHE/gateway-version" 2>/dev/null)" ]; then
  mkdir -p "$CACHE"
  curl -s --max-time 10 "$BASE/agents.md" -o "$CACHE/agents.md" && printf '%s' "$VER" > "$CACHE/gateway-version"
fi
```

- 版本未变或网关不可达(VER 为空)时不动缓存;命中缓存直接读 `$CACHE/agents.md`,不重复下载。
- **优先级**:`$CACHE/agents.md`(当前网关版本)> `references/` 快照。快照没覆盖的端点、或与 agents.md 有出入的细节,一律以 agents.md 为准;快照只当入门导读。
- 想更新**插件本身**(SKILL.md/references 快照):源码在 https://github.com/Jack-Liang/sap-for-agents-plugin —— 改源码、升版本,随所用工具的插件安装/更新机制进行。

## 网关不可达时

`GET /api/version` 或 `/health` 探活失败(连接拒绝/超时)= 网关未运行:

1. 告知用户"网关未运行",并指向网关仓库 README「快速开始」安装/启动:https://github.com/Jack-Liang/sap-for-agents ;
2. **不要在 skill 层自动安装或编译网关**——Rust 工具链、NWRFC SDK 属重副作用操作,装不装、怎么装由用户决定;
3. 网关可达但未配置 SAP 系统 → 走 `references/setup-and-admin.md` 的 `/api/setup` 引导流程。

## 标准工作流(六步)

绝大多数任务:**查注册表 → 搜索 → 检视接口 → 读文档 → 看源码 → 调用**。

```bash
BASE=${SAP_GATEWAY_URL:-http://127.0.0.1:3000}
# 0. 跨会话记忆:之前会话通过网关建过的 API(alias/intent/坑点/示例);为空则跳过
curl $BASE/api/registry
# 1. 按通配符搜索函数(* 匹配任意字符;无匹配返回 count:0,不是错误)
curl -X POST $BASE/api/functions/search -H "Content-Type: application/json" \
  -d '{"pattern":"BAPI_USER_*","max_results":10}'
# 2. 检视接口(参数名/类型/方向,服务端实时读取,签名变更立即可见)
curl $BASE/api/functions/BAPI_USER_GETLIST
# 3. 读函数文档(long_text 为空属正常,读 parameter_docs)
curl "$BASE/api/functions/BAPI_USER_GETLIST/doc?lang=EN"
# 4. 看 ABAP 实现(可选;?prologue=true 一并返回它调用的函数签名块)
curl $BASE/api/functions/BAPI_USER_GETLIST/source
# 5. 调用(参数名必须与第 2 步返回完全一致)
curl -X POST $BASE/api/rfc -H "Content-Type: application/json" \
  -d '{"func_name":"BAPI_USER_GETLIST",
       "table_outputs":{"USERLIST":[{"name":"USERNAME","max_len":12}]},
       "read_return":true}'
```

> 不要跳过第 2 步直接调用 —— SAP 参数名大小写敏感且必须全大写,类型(CHAR/INT/BCD…)决定传值方式。先检视接口可避免 90% 的参数错误。

## 学习沉淀(跨会话、防插件更新丢失)

实战中发现的新坑/新行为,按层级沉淀,**不要写进插件安装目录**(插件更新按版本化目录换装,目录内改动会被搁浅):

1. **API 级**(某函数的坑点/示例/别名):写入网关注册表 `POST /api/registry` —— 服务端持久,工作流第 0 步自动读到;
2. **文档级**(端点行为、快照没覆盖的细节):追加到 `$CACHE/learned.md`(即 `~/.zcode/sap-for-agents/learned.md`,插件更新永不触碰该目录);每次读快照前先叠加此文件;
3. **回流**:验证确实重要的发现 → 在插件仓库提 issue/PR,进下一版基线。

## 关键约束(必读)

1. **参数名必须全大写**:JSON 里也一样(`USERNAME`,不是 `username`)。唯一例外:flat 端点 `/api/invokes/{alias}` 的请求体键大小写不敏感。
2. **先检视接口再调用**:不要猜参数名/类型,用第 2 步确认。
3. CHAR 传字符串,INT 传数字;BCD/INT8/二进制用类型标记:值写 `{"type":"BCD","value":"123.45"}`、`{"type":"BYTES","value":"<base64>"}`。
4. **写 BAPI 成功后必须调 `BAPI_TRANSACTION_COMMIT`**,否则改动不生效。
5. **检查 RETURN**:BAPI 通常不抛 HTTP 错误,而是 RETURN 表里 `TYPE=E`;`"read_return":true` 自动带出。注意 `return_table` 为空时**整个键可能缺席**——先判键再读,别假设空数组。
6. HTTP 状态码语义化:4xx 是调用方问题,5xx 是 SAP/网络问题;按响应体的 `error.code` + `error.key`(如 `FU_NOT_FOUND` / `RATE_LIMITED`)精确分支。
7. 单次调用默认 60s 超时(返回 504);`/api/rfc` 请求体可传 `timeout_secs` 放宽(批量 BAPI、大表查询)。
8. **激活失败不是 HTTP 错误**:写端点成功保存但激活失败时返回 HTTP 200 + `activated.success=false` + `problems[]`("Line N: text")——必须检查 `activated`,改源码重试。
9. 表/结构输出默认按字符串读;要保留数值语义给字段加 `"auto":true`(INT→整数,FLOAT→浮点,BYTE→Base64)。
10. 多系统部署先 `GET /api/systems` 看默认系统;指定系统用 `/api/s/{system}/...` 前缀。
11. 防重复执行:写 BAPI 传 `"retry":false` 关闭通信类错误自动重试(重试可能重复执行已发出的调用)。
12. 会话开局先看三件事:`GET /api/version`(网关能力)、`GET /api/systems`(已连接系统)、`GET /api/registry`(可复用的已建 API)。

## 参考文件(按场景查阅)

> 快照时点:网关 v0.24.0(插件 0.2.2)。最新端点一律以 `~/.zcode/sap-for-agents/agents.md` 为准(见「版本自动更新」)。

| 场景 | 文件 |
|------|------|
| **实时完整文档(权威来源,优先于下方快照)** | `$HOME/.zcode/sap-for-agents/agents.md`(自动更新)或 `GET $BASE/agents.md` |
| 搜索/检视/调用/注册表/flat 调用端口/读表/dump 分析/ADT 代理/健康检查/多系统 | [references/api-endpoints.md](references/api-endpoints.md) |
| 运行 ABAP 片段/aUnit/ATC/CTS 请求/全对象搜索/OpenSQL 读表/调试器/包快照导出导入/对象元数据(meta/outline/hierarchy/versions/context/grep) | [references/api-endpoints.md](references/api-endpoints.md) 的「v0.21–v0.24 新增能力速览」 |
| 创建/修改/删除 ABAP 对象、函数签名写法、函数组与 7.52 注意事项、DDIC 结构化类型(doma/dtel/ttyp) | [references/code-write.md](references/code-write.md) |
| 首次配置 SAP 系统(引导用户)、运行时系统/网关管理、reload/restart、错误码 | [references/setup-and-admin.md](references/setup-and-admin.md) |
