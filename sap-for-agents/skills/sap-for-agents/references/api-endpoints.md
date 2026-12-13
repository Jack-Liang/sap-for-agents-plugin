# sap-for-agents 端点参考:搜索 / 检视 / 调用 / 注册表 / dump / ADT / 多系统

本文件覆盖只读与调用类端点。代码写入见 [code-write.md](code-write.md);系统配置与运维见 [setup-and-admin.md](setup-and-admin.md)。
示例中 `BASE` = `http://127.0.0.1:3000`(可用 `SAP_GATEWAY_URL` 覆盖)。若 `capabilities.auth` 为真,所有 `/api/*` 调用加 `-H "Authorization: Bearer $SAP_API_KEY"`。

## 端点速查表

| 目标 | 端点 |
|------|------|
| 首次部署未配置系统 → 引导式配置 | `GET /api/setup`(公开)→ `POST /api/setup/system` |
| 新会话 → 列出已连接系统 | `GET /api/systems`(公开) |
| 新会话 → 自描述:版本/commit、能力开关(auth / read_only / adt / registry / 限流)、SAP sysid & release | `GET /api/version`(公开) |
| 新会话 → 查注册表(跨会话记忆) | `GET /api/registry` |
| 发布/更新某个 API 的契约(intent/notes/example) | `PUT /api/registry/{alias}` |
| 外部系统免 SAP 方言调用已注册 API(flat JSON 进出) | `POST /api/invokes/{alias}` |
| 注册 API 的类型化 OpenAPI 目录(供 codegen) | `GET /openapi.json`(公开)或 `GET /api/openapi` |
| 按名称通配符模糊搜索函数 | `POST /api/functions/search` |
| 看某函数怎么填参数(实时新鲜) | `GET /api/functions/{name}` |
| 读完整函数文档(目的/示例) | `GET /api/functions/{name}/doc` |
| 读函数 ABAP 源码 | `GET /api/functions/{name}/source`(`?prologue=true` 附带被调函数签名) |
| 读程序/report/include 源码 | `GET /api/programs/{name}/source` |
| 看 DDIC 表/结构字段 | `GET /api/ddic/type/{name}` |
| 理解字段含义与合法值 | `GET /api/ddic/field/{table}/{field}` |
| 查函数 where-used(改代码前) | `GET /api/functions/{name}/where-used` |
| 直接调用 SAP 函数 | `POST /api/rfc` |
| 免填 `func_name` 的类型化调用 | `POST /api/functions/{name}/invoke` |
| 读透明表数据(不直接调 RFC_READ_TABLE) | `POST /api/table/read` |
| 结构化列出 ABAP short dump | `GET /api/dumps` |
| 看"什么一直在挂"(按错误类型+程序分组) | `GET /api/dumps/grouped` |
| 单个 dump 的调用栈/挂掉行/组件 | `GET /api/dumps/{key}/detail` |
| 原始完整 ST22 文本(What happened/Error analysis) | `GET /api/adt/runtime/dump/{key}/formatted` |
| ADT REST 代理(Eclipse 工具链能看的都能代理) | `ANY /api/adt/{path}` |
| MCP 客户端挂载 | `POST /mcp`(Streamable HTTP,stateless) |
| 人机交互文档 | `GET /docs`(Redoc) |
| 调用历史排查(alias/函数/耗时/IP) | `GET /api/invokes/audit` |
| RFC 接口改了 SE37 → 刷新该系统运行时状态(不重启) | `POST /api/admin/reload` |
| 改了 `.env`/换了二进制 → 真重启 | `POST /api/admin/restart`(202;轮询 `/ready` 503→200) |
| 运行 ABAP 片段(临时 classrun 类,自动建删) | `POST /api/abap/run` |
| 跑 ABAP Unit 测试(json/junit4/raw,可带覆盖率) | `POST /api/tests/aunit` |
| 跑 ATC 质量检查(写码后的质量门) | `POST /api/atc/run` |
| CTS 传输请求(建/查/释放/改描述/删) | `POST`·`GET`·`PUT`·`DELETE /api/cts/requests` |
| 全对象类型快速搜索(补函数搜索只找 FM 的短板) | `GET /api/objects/search?q=` |
| OpenSQL SELECT(读池表/JOIN,RFC_READ_TABLE 读不到的) | `POST /api/table/osql` |
| 包快照导出(abapGit 风格 zip,git 备份/对比) | `GET /api/export/package/{devclass}` |
| 包快照导入(dry_run 预检,依赖排序 + 两阶段激活) | `POST /api/import/package/{devclass}` |
| 写前探查对象 exists/locked/active/author | `GET /api/objects/{type}/{name}/meta` |
| 全对象 where-used/大纲/继承层级/历史版本/上下文打包/跨包 grep/Pretty-Printer/批量激活 | 见「v0.21–v0.24 新增能力速览」 |
| ABAP 调试器(断点/单步/读写变量,需 `capabilities.debug`) | `/api/debug/**` |

## 0. 注册表:跨会话记忆 + 交付端口

每个**通过本网关**成功写入的远程函数模块会被自动注册为 `draft` 条目(幂等,不会覆盖你的 intent/notes);删除 FM 会对条目做墓碑。存储是本地 JSON 文件(`SAP_REGISTRY_FILE`,默认 `./registry.json`),跨网关重启存活,不依赖 SAP。

```bash
# 本会话开局第 0 步:之前建过什么?
curl $BASE/api/registry
# 按子串过滤(alias / func_name / intent,大小写不敏感)
curl "$BASE/api/registry?q=customer"
# 充实一个自动注册的 draft(PUT = 全量替换:先 GET,合并后 PUT 回)
curl -X PUT $BASE/api/registry/z_calc -H "Content-Type: application/json" \
  -d '{"func_name":"Z_CALC","group":"ZMATH","intent":"customer list for the frontend",
       "notes":"must pass MAX_ROWS; read-only, no commit needed",
       "example":{"inputs":{"IV_A":20,"IV_B":22}},"status":"published"}'
# 单条查看 / 删除(默认墓碑;?purge=true 物理删除)
curl $BASE/api/registry/z_calc
curl -X DELETE "$BASE/api/registry/z_calc"
```

- 条目字段:`alias`(唯一小写 URL 安全 id,允许 `team/name` 前缀)、`func_name`、`group`、`intent`(用途)、`notes`(坑点/经验)、`doc`(面向消费者的 Markdown 文档,进 OpenAPI 目录)、`example`(示例调用体)、`status`(`draft`/`published`;墓碑显示 `deleted` 并从默认列表隐藏,`?include_deleted=true` 可见)、`max_rows`(flat 调用行上限,默认 100)。
- 删除 SAP 对象 → 条目墓碑(绝不静默移除);重写同名函数 → 条目复活。fugr 删除不级联成员 FM 条目,需手工清理。
- 重新注册保留 `intent`/`notes`/`example`,只刷新 status/group/时间戳。注册失败不会让 SAP 写入失败(降级为警告)。
- MCP 客户端:`list_registry_apis` 工具即同一目录。

### 交付端口:`POST /api/invokes/{alias}`(flat JSON 进 / flat JSON 出)

外部系统免 SAP 方言调用 —— 无大写参数约定、无输出声明。契约每次调用都从函数的**服务端实时接口**(`FUNCTION_IMPORT_INTERFACE`)推导,SE37 改动立即生效:

```bash
curl -X POST $BASE/api/invokes/z_calc -H "Content-Type: application/json" \
  -d '{"iv_a": 20, "iv_b": 22}'
# → {"EV_SUM": 42}     ← flat 响应,真类型(INT→integer,BYTE→Base64)
# 输出表行上限:?limit= > 条目 max_rows > 默认 100
curl -X POST "$BASE/api/invokes/bapi-users?limit=50" -d '{}' -H "Content-Type: application/json"
```

- 请求体键**大小写不敏感**(`requtext` = `REQUTEXT`);未知键 → `400 INVOKE_PARAM_UNKNOWN`(带允许列表,能抓拼写错误)。结构是 JSON 对象,表是行对象数组。
- 所有输出按真类型返回;输出表有行上限,被截断时出现 `"_truncated": [...]` 键。
- `GET /openapi.json`(公开)按已发布条目带类型化 operation —— 交给 openapi-generator 可生成客户端 SDK。公开 spec 有 watcher 预热缓存,SAP 宕机时也快且可用。
- 墓碑条目 → 404(FM 已删)。draft 条目可调用但不进公开目录,直到 `status:"published"`。
- flat 端点按条目记录的 `system` 路由(alias 全局);显式 scope 与条目不一致 → `409 SYSTEM_MISMATCH`。
- 签名在**网关外**(SE37 直接改)变更且该函数已被调用过 → SDK 缓存过期,网关拒绝而不瞎猜:`409 SIGNATURE_STALE` → 调 `POST /api/admin/reload` 即可,不用重启进程。写 BAPI 防重传:`?retry=false`。

## 1. 搜索函数

```bash
curl -X POST $BASE/api/functions/search -H "Content-Type: application/json" \
  -d '{"pattern":"BAPI_USER_*","max_results":10}'
```

- `pattern`:函数名通配符,`*` 匹配任意。如 `BAPI_*`、`RFC_*`、`Z*USER*`。
- 返回 `functions` 数组,每项含 `name` / `group` / `description`。
- 无匹配返回 `200 {"count":0,"functions":[]}`(**不是错误**)。

## 2. 检视函数接口

```bash
curl $BASE/api/functions/BAPI_USER_GETLIST
```

返回函数的**全部参数**,每个参数含:
- `name`:参数名(**传值时必须用这个精确大写名**)
- `type`:`CHAR` / `INT` / `STRUCTURE` / `TABLE` / `BCD` / `DATE` … 或 `ELEMENT`(见下)
- `direction`:`IMPORT`(你填)/ `EXPORT`(返回值)/ `TABLES`(进或出)
- `length`:字符长度(CHAR/NUM/DATE 等)
- `optional`:可否省略
- `description`:参数描述
- `fields`:STRUCTURE/TABLE 的嵌套字段列表

接口**从 SAP 服务器实时读取**(`FUNCTION_IMPORT_INTERFACE`,响应字段 `interface_via: "fii"`),签名变更立即可见。SDK 描述符已知的参数带精确 type/length/fields;**新加的**参数(SDK 缓存慢一步)尽力推导:ABAP 内建(`I`→`INT`、`STRING`、`D`→`DATE`…)精确映射,结构/表从 DDIC 解析字段,其余显示 `type: "ELEMENT"`,引用对象在 `description` 里(如 `TYPE BAPIEXTUIDGET`)。网关侧写入或 `POST /api/admin/reload` 后 SDK 视图跟上,精确类型出现。

> 命名空间函数名(含 `/`,如 `/SDF/EWA_GET_ABAP_DUMPS`)受支持。URL 路径里可用原始形式(`/api/functions//SDF/EWA_GET_ABAP_DUMPS`)或百分号编码形式(`/api/functions/%2FSDF%2FEWA_GET_ABAP_DUMPS`);JSON 请求体(如 `/api/rfc` 的 `func_name`)原样传。

## 3. 读函数文档

```bash
curl "$BASE/api/functions/BAPI_USER_GETLIST/doc?lang=EN"
```

返回 `short_text`(短描述)、`long_text`(SE37 完整文档,可能很长)、`parameter_docs`(逐参数描述)。`lang` 省略时用网关的 `SAP_LANG` 环境变量(默认 EN)。

> 不是所有函数都有长文档。`long_text` 为空是正常的 —— 读 `parameter_docs`。

## 4-5. DDIC 与源码

```bash
# DDIC 结构/表字段
curl $BASE/api/ddic/type/BAPIRET2
# 字段语义:数据元素/域/描述/固定值(状态码、类型字段的合法值尤其有用)
curl "$BASE/api/ddic/field/BAPIRET2/TYPE?lang=EN"
# 函数 ABAP 源码;?prologue=true 附带它调用的每个函数的紧凑签名块(prologue.text,ABAP 注释风格)
curl "$BASE/api/functions/BAPI_USER_GETLIST/source"
curl "$BASE/api/functions/BAPI_USER_GETLIST/source?prologue=true"
# 程序/report/include 源码(WITH_LOWERCASE,读到什么就是存的原样大小写)
curl $BASE/api/programs/ZMY_REPORT/source
# where-used:改代码前先看谁在调它
curl $BASE/api/functions/BAPI_USER_GETLIST/where-used
```

- ⚠️ `GET /api/ddic/type/{name}` 对**结构**(如 `BAPIRET2`)普遍可用;对**透明表**(如 `MARA`)取决于目标系统 DDIC 配置,有的系统返回 `NOT_FOUND`。
- 源码端点先走 RFC 路径(`RPY_FUNCTIONMODULE_READ` / `RPY_PROGRAM_READ`),失败(除 NOT_FOUND)自动回落 ADT;响应 `source_via` 字段标明通道(`rfc`/`adt`)。超 72 字符宽行(现代 ABAP 常见)在部分系统上 RFC 路径会失败 —— 此时走 ADT。
- prologue 读取失败的项保留为 `FUNCTION X -- 接口读取失败` 行,不静默丢弃。

## 6. 调用 SAP 函数

```bash
curl -X POST $BASE/api/rfc -H "Content-Type: application/json" \
  -d '{
    "func_name": "STFC_CONNECTION",
    "inputs": {"REQUTEXT": "hello"},
    "string_outputs": {"ECHOTEXT": 255, "RESPTEXT": 255}
  }'
```

请求体字段:
- `func_name`:**必填**,函数名(大写)
- `inputs`:IMPORT 标量参数 → 值。字符串直接传,整数传数字
- `table_inputs`:TABLES 输入参数 → 行对象数组(每行 `{field: value}`)
- `struct_inputs`:顶层 IMPORT 结构参数 → `{field: value}`
- `string_outputs`:要读的 EXPORT 字符串参数 → 最大长度(`null` 表示自动发现)
- `int_outputs`:要读的 EXPORT 整数参数名数组
- `auto_outputs`:按 DDIC 真类型读取的 EXPORT 标量参数名(INT→integer、FLOAT→float、INT8→i64、BCD→string、BYTE/XSTRING→Base64)
- `table_outputs`:要遍历的 EXPORT 表 → 字段列表。字段项 `{"name":"FIELD"}` 或 `{"name":"FIELD","max_len":12}`;加 `"auto":true` 按真类型读
- `struct_outputs`:顶层结构输出 → 字段列表(规则同 `table_outputs`)
- `read_return`:是否自动读取 BAPI 的 RETURN 消息表
- `timeout_secs`:本次调用超时秒数(可选,≥1)。省略用全局默认 60s;慢端点(批量 BAPI、大表查询)放宽。超时返回 504
- `retry`:通信类错误是否自动重试(可选,默认 `true`,最多 3 轮)。⚠️ 重试可能重复执行响应丢失的调用 —— **posting 类写 BAPI 传 `false` 防双发**(重试次数可通过 `rfc_call_retries_total` 指标观察)。flat 端点用 `?retry=false`

响应体:
- `scalars`:标量输出(参数名 → 值,值类型取决于读取方式)
- `tables`:表输出(表名 → 行数组,每行 `{field: value}`;`auto:true` 的字段按真类型返回)
- `structs`:顶层结构输出(值类型规则同 `tables`)
- `return_table`:RETURN 消息(如有;字段统一字符串)

> ⚠️ **表/结构输出默认按字符串读。** 要保留数值语义就给字段加 `"auto":true`,服务端按 DDIC 真类型选 getter(INT/FLOAT/INT8/BYTE)。

### 直调 RFC_READ_TABLE 与 shell 实战坑(2026-12 吸收自早期实战技能)

- **宽表触发 `DATA_BUFFER_EXCEEDED`**:RFC_READ_TABLE 的 WA 缓冲上限 512 字节,直调宽表(如 USR02)带全部列必炸——用 `table_inputs.FIELDS` 收窄到需要的列;或改走 `POST /api/table/read` 封装(见端点速查表)。
- **WHERE 单引号被 shell 吃掉**:shell 内联 `-d '...BNAME = '\''U9001'\''...'` 会被转义搅乱,报 `OPTION_NOT_VALID`——把 JSON 写入文件再 `curl -d @file.json`。
- **X-structure 更新模式**:BAPI 的 CHANGE 类函数用 `LOGONDATAX.CLASS = 'X'` 表示"该字段要更新",真值放 `LOGONDATA`;漏掉 X 标志则改动不生效。
- **DDIC 端点对透明表可能 `NOT_FOUND`**:`/api/ddic/type/{name}` 对 STRUCTURE(如 BAPIRET2)可靠,透明表(如 MARA)取决于系统配置。
- **连通性冒烟**:`RFC_SYSTEM_INFO`(scalar `FQHN` 给完整主机名)或 `STFC_CONNECTION` 一发即知通不通。
- **WebFetch 类工具对 localhost 通常不可用**:访问 `127.0.0.1` 一律走 Bash curl,不走网页抓取工具。

## 7. ADT REST 代理

`ANY /api/adt/{path}` 透明代理 SAP 的 **ADT REST API**(`/sap/bc/adt/**`,Eclipse 用的同一套)。网关持凭据、自动处理写方法的 CSRF token:

```bash
# 列 ABAP short dump(Atom feed:错误 id、挂掉的程序、用户、时间)
curl -H "Accept: */*" $BASE/api/adt/runtime/dumps
# 单个 dump 完整 ST22 文本(key 取 feed 条目 rel="self" 链接)
curl -H "Accept: text/plain" "$BASE/api/adt/runtime/dump/<key>/formatted"
# 读 ABAP class 源码(命名空间/长名也行)
curl -H "Accept: */*" $BASE/api/adt/oo/classes/cl_runtime_error/source/main
# ADT 服务发现(注意:需要 Accept: application/atomsvc+xml)
curl -H "Accept: application/atomsvc+xml" $BASE/api/adt/discovery
```

- `/api/adt/` 后的路径 1:1 映射 ADT 路径;百分号编码(如 dump key 里的 `%20`)可用。
- 请求转发 `Accept`、`Content-Type`、`If-Match`/`If-None-Match` 与 body;响应原样透传 ADT 的状态码、`Content-Type`、`ETag`、`Last-Modified`、body(多为 XML)—— 这里的 404/406 来自 ADT 本身,不是网关。
- 写方法(POST/PUT/DELETE/PATCH)网关自动取 `X-CSRF-Token` + 会话 cookie 并在 403(token 过期)时重试一次。
- 网关自身失败走 JSON 错误契约:400 `ADT_PATH_INVALID`、502 `ADT_UNREACHABLE`、503 `ADT_DISABLED`(`SAP_ADT_BASE_URL` 为空)、504 `ADT_TIMEOUT`。
- 需要目标系统 SICF 里 ADT ICF 服务激活。Base URL 默认 `http://<SAP_ASHOST>:50000`,可用 `SAP_ADT_BASE_URL` 覆盖(空字符串禁用)。

## 8. 结构化 short dump 分析(ST22)

同一 ADT 数据的结构化 JSON 视图,替代原始 XML feed / 45KB–1MB 的 ST22 文本:

```bash
# 结构化列表,最新在前:error_type、program、user、at、message、key
curl "$BASE/api/dumps?limit=100"
# 什么一直在挂:按 (错误类型, 挂掉程序) 折叠,按 count 降序
curl $BASE/api/dumps/grouped
# 单个 dump 解析详情:key 取自列表/grouped 响应
curl $BASE/api/dumps/20260824012009%20a4h/detail
```

- `GET /api/dumps`:查询参数 `from`/`to`(`yyyyMMddHHmmss`,UTC,透传 ADT)、`limit`(默认 100,最大 1000)。
- `GET /api/dumps/grouped`:同参数;每组含 `count` / `first` / `last` / `users` / `latest_key` / `latest_message`。`latest_key` 可直接接 detail 端点。
- `GET /api/dumps/{key}/detail`:网关取英文渲染并解析:`error_type`、`exception`、`program`(RAISE_EXCEPTION 时可能与 feed 的挂掉程序不同)、`component`(未分配时为空)、`include`/`line`/`procedure`/`main_program`、`stack[]`(position/type/program/include/line/name)、原始 `header` label→value 映射。
- **典型排查流**:`grouped` → 选 top 组 → 用 `latest_key` 查 `detail` → 经 `/api/programs/{program}/source` 读挂掉行的源码。
- detail 的 `program` 对 class dump 是 **class pool 名**(`ZCL_X=========CP`)—— 类本身是 `ZCL_X`。
- 依赖 ADT 启用;`SAP_ADT_BASE_URL` 为空时这些端点返回 503 `ADT_DISABLED`。detail 解析匹配英文标签 —— 非英文系统字段返回空而非错值;需要时回落到 7 节的 `/formatted` 原文。detail 404 = dump 已消失或该版本无 per-dump 详情(7.50 有 feed 无详情)。

## 读透明表数据

```bash
# 结构化读表(不必自己调 RFC_READ_TABLE)
curl -X POST $BASE/api/table/read -H "Content-Type: application/json" \
  -d '{"table":"MARA","fields":["MATNR","MTART"],"max_rows":50}'
```

行数上限类参数与 `max_rows` 语义同 flat 端点(默认 100,`?limit=` 语义见网关响应)。读大表时配合 `timeout_secs` 放宽超时。

## v0.21–v0.24 新增能力速览

> 本节是精简快照;参数细节、错误码与边界情况以网关实时文档为准(`~/.zcode/sap-for-agents/agents.md`,见 SKILL.md「版本自动更新」;在线 `GET $BASE/agents.md`)。

### Agent 运行时面(sapcli 吸收,走 ADT 通道)

```bash
# ① 跑 ABAP 片段:临时 if_oo_adt_classrun 类 → 激活 → 执行 → 删除(失败也清理)
curl -X POST $BASE/api/abap/run -H "Content-Type: application/json" \
  -d '{"source": "out->write( |Hello, { sy-uname }!| )."}'
# → 200 {"ok":true,"output":"...","duration_ms":...};业务失败也是 200 + ok:false + step("syntax_check"|"activate"|"execute") + issues/problems

# ② ABAP Unit(内部异步三步:启动→轮询→取结果;可带覆盖率)
curl -X POST $BASE/api/tests/aunit -H "Content-Type: application/json" \
  -d '{"objects":[{"type":"class","name":"ZCL_MINE"}],"format":"json","coverage":true}'
# format: json(解析)| junit4 | raw(原始 XML);objects[].type: class|program|interface|fugr|func|package(package 不能混);coverage=true 需 format=json
# 响应解析(json,2026-12-13 实测):aUnit 明细在 programs[].test_classes[].methods[](不是 programs[].tests[]);"no test relation" 是 tolerable 提示,不是失败

# ③ ATC 检查(小类也要 ~60s,放宽 timeout)
curl -X POST $BASE/api/atc/run -H "Content-Type: application/json" \
  -d '{"objects":[{"type":"class","name":"ZCL_MINE"}]}'
# variant 省略 → 读系统 customizing
# 响应解析(2026-12-13 实测):发现文本字段是 messageTitle(不是 text/message)

# ④ CTS 传输请求
curl -X POST $BASE/api/cts/requests -H "Content-Type: application/json" -d '{"type":"workbench","description":"my change"}'
curl $BASE/api/cts/requests/A4HK900100                                  # 详情 + 任务 + 锁定对象;?status=D&max=20 过滤
curl -X POST "$BASE/api/cts/requests/A4HK900100/release?recursive=true"  # 业务失败仍是 200 + released:false
curl -X PUT $BASE/api/cts/requests/A4HK900100 -H "Content-Type: application/json" -d '{"description":"new title"}'
# ⚠️ 已释放的请求不能删;type ∈ workbench|customizing|…;read_only 阻断写操作

# ⑤ 全对象类型搜索(词尾自动加 *);返回 uri 可直接喂 /api/adt/{path}
curl "$BASE/api/objects/search?q=BAPIRET"

# ⑥ OpenSQL SELECT(ADT data preview;能读池表/JOIN 如 ENLFDIR,无 512 字节行上限)
curl -X POST $BASE/api/table/osql -H "Content-Type: application/json" -d '{"sql":"select mandt, cccategory from t000","rows":10}'
# 仅 SELECT/WITH;写走 BAPI/RFC/对象端点;值是字符串
```

典型回路:**写代码(`POST /api/objects/...`)→ `POST /api/tests/aunit` → `POST /api/atc/run` → 迭代**;上传输用 `POST /api/cts/requests` + 写端点的 `transport` 字段。

### 包快照导出 / 导入(abapGit 模型)

```bash
# 导出:先看清单(不读源码,快),再拉 zip(.abapgit.xml + export_manifest.json + src/ 树)
curl "$BASE/api/export/package/ZAGT_TEST?manifest=true"
curl "$BASE/api/export/package/ZAGT_TEST" -o zagt_test.zip
# 递归默认开(子包 BFS 深度 10);?recurse=false&max_objects=200 收敛;>max_objects(默认 500,≤2000)→ 400 EXPORT_TOO_LARGE

# 导入:dry_run 预检(零写入)→ 真导入(建缺包 → 全部 inactive 写入 → 按依赖相序两阶段激活,失败自动重试一轮)
curl -X POST "$BASE/api/import/package/ZRESTORE?dry_run=true" -H "Content-Type: application/zip" --data-binary @zagt_test.zip
curl -X POST "$BASE/api/import/package/ZRESTORE" -H "Content-Type: application/zip" --data-binary @zagt_test.zip
# ?activate=false 全部保持 inactive 供人工审核;?overwrite=false 跳过已存在对象
```

- 覆盖:PROG(含 incl 拆分)/CLAS/INTF/FUGR 全组 include/DDLS/TABL(INTAB 拆分)/DEVC;其他类型在 manifest 标 `skipped` —— 缺口可见,不静默。单对象读取失败不整体失败。
- ⚠️ **SAP 对象名全局唯一**:导入时同名对象在别的包里 → 原地更新(不会挪包),结果 `real_package` 报实际落点;快照恢复流应先删原对象。
- read_only 下导出可用、导入禁止(dry_run 除外);导入请求体上限 32 MB。

### 对象元数据与导航动词(写前探查;除批量激活外均可在 read_only 用)

```bash
# 写前探查:exists / locked / active / author / changed_by,一次往返
curl "$BASE/api/objects/prog/ZFOO/meta"        # func 加 ?group= 免组解析
# 全对象 where-used(class/intf/prog/tabl/stru/cds/func/…)
curl "$BASE/api/objects/stru/BAPIRET2/where-used?max=50"
# 结构大纲(嵌套方法/类型/属性 + 定义/实现行号范围)
curl "$BASE/api/objects/class/CX_SY_ZERODIVIDE/outline?version=active"
# 继承层级(direction=both|supertypes|subtypes)
curl "$BASE/api/objects/class/CX_SY_ARITHMETIC_ERROR/hierarchy?direction=both"
# 历史源码版本:列出 → 按版本号读(class 可 ?include=main|definitions|implementations|testclasses|macros)
curl "$BASE/api/objects/class/CL_RUNTIME_ERROR/versions"
curl "$BASE/api/objects/class/CL_RUNTIME_ERROR/versions/00000"
# 上下文打包:目标源码 + 依赖的剥离版 Public API(控制上下文体积)
curl "$BASE/api/objects/class/ZCL_MINE/context?max_deps=12&include_standard=false"
# 跨对象/包 grep(纯 ADT,on-prem 与 BTP 都可用)
curl -X POST $BASE/api/objects/grep -H "Content-Type: application/json" \
  -d '{"package":"SABP_REGEX","pattern":"create_pcre","max_objects":50,"context_lines":1}'
# Pretty-Printer(只格式化文本,不动对象);跨依赖批量激活(先 activate:false 写,再一起激活)
curl -X POST $BASE/api/abap/format -H "Content-Type: application/json" -d '{"source":"report ztest.\ndata lv_x type i."}'
curl -X POST $BASE/api/objects/activate -H "Content-Type: application/json" -d '{"objects":[{"type":"intf","name":"ZIF_FOO"},{"type":"class","name":"ZCL_FOO"}]}'
```

`POST /api/objects/activate` 与 `PUT /api/cts/requests/{tr}` 是写,read_only 下 403。

### ABAP 调试器(v0.22;需 `capabilities.debug`)

四步:**设断点 → 开会话 → 触发同一用户的代码 → 轮询/单步/改变量 → 收尾**:

```bash
curl -X POST $BASE/api/debug/breakpoints -H "Content-Type: application/json" \
  -d '{"targets":[{"kind":"class","name":"ZCL_MINE","line":42}]}'   # 名字自动转小写;kinds: prog/class/fm/uri
curl -X POST $BASE/api/debug/sessions -H "Content-Type: application/json" -d '{"listen_secs":60}'  # 202 listening
# 约 1 秒后触发断点同一用户的代码(/api/abap/run 理想 —— 强制新会话;或 /api/rfc)
curl $BASE/api/debug/sessions/{sid}                 # state=stopped + position
curl $BASE/api/debug/sessions/{sid}/stack
curl "$BASE/api/debug/sessions/{sid}/variables"     # ?parent=ID 展开;?frame=N 读调用帧
curl -X PUT $BASE/api/debug/sessions/{sid}/variables/LV_X -H "Content-Type: application/json" -d '{"value":"99"}'
curl -X POST $BASE/api/debug/sessions/{sid}/control -H "Content-Type: application/json" -d '{"action":"step_over"}'  # step_into/step_over/step_out/resume
curl -X DELETE $BASE/api/debug/sessions/{sid}
```

- 调试器与被调试方是**不同会话**;无监听会话的断点被跳过、不会挂住触发方;被调试方停 ≈`listen_secs` 后自行继续。
- **DELETE 会话 = 结束该网关用户的外部调试并清掉其全部外部断点**(SAP 语义,也是清理手段;`DELETE /api/debug/breakpoints?all=true` 同效)。
- 每系统一个会话(占 work process):重复 POST → `409 DEBUG_SESSION_EXISTS`;闲置 >30 分钟自动拆;`resume` 终态 `ended:true` 是正常结束。
- `system_debug:true`(断点请求体 flag,不是会话 flag)才能在 SAP 标准代码命中;多系统用 `/api/s/{system}/debug/**`;read_only 下只挡变量写入。

## 健康检查

两个探针语义不同:

- `GET /health` — 存活,**不碰 SAP**,立即返回 `{"status":"ok","version":"..."}`。
- `GET /ready` — 就绪,用连接池调 `RFC_PING`(5s 超时)验证 SAP 可达;成功 `{"status":"ready","sap":"ok"}`,失败/超时 503。
- `GET /metrics` — Prometheus 指标(无鉴权):连接池 idle/total/max、RFC 调用计数/延迟。

```bash
curl $BASE/health    # → {"status":"ok","version":"0.24.0"}
curl $BASE/ready
```

## 多系统

多系统部署下所有 `/api/*` 业务端点打**默认系统**,同时每个端点有 **scoped 形式** —— 在 `/api` 前缀位置插入 `/api/s/{system}`:

```bash
curl -X POST $BASE/api/s/prd/rfc                  # 在系统 "prd" 上调用
curl $BASE/api/s/prd/functions/BAPI_USER_GETLIST
curl $BASE/api/s/a4h/dumps/grouped
curl $BASE/api/s/prd/ready                        # 该系统的就绪状态
```

- 会话开局 `GET /api/systems` —— 列出每个系统(`name`、是否 `default`、`read_only`、`adt`、`sysid`、`quarantined`,加 60s 探测的连接状态 `connected` / `connect_error`)。单系统部署返回一条,可完全忽略 scoping。
- **网关始终启动,即使 SAP 不可达**(所有系统惰性连接,无启动 fail-fast)。连接问题以降级状态呈现:`GET /api/systems` 显示 `connected:false` + `connect_error`,`/ready` 返回 503(严格,供负载均衡器),业务调用对不可达系统返回 **503 `SYSTEM_UNREACHABLE`** 并附原始 RFC detail。恢复自动:60s 探测翻转状态,业务调用按需重试。
- 未知系统名 → `404 SYSTEM_UNKNOWN`(错误里列有效名)。跨系统对比对象:同一读端点打两个 scope 后 diff。
- 同一 ashost/sysnr 不同 `client` 的多条目完全支持(仓储对象跨 client,签名相同;每条目有独立 pool/ADT/registry 命名空间)。
- 硬限制:两个**不同后端**共享一个 SYSID(如经不同主机访问的克隆开发容器)被隔离,业务调用 503 `SYSTEM_SYSID_CONFLICT` —— SDK 描述符缓存按 SYSID 分区,跨后端 SYSID 双胞胎会静默共享错误签名。

## MCP 挂载

MCP 客户端(Claude 等)可把网关挂载为 MCP 工具服务器:`POST /mcp`(Streamable HTTP,stateless)。MCP 工具接受可选 `system` 参数(默认 = 默认系统)。
