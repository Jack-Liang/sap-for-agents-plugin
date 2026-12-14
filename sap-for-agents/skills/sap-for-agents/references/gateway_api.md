# gateway_api.md — 函数与数据面（v0.24）

基址 `http://127.0.0.1:3000`；任何 `/api/*` 端点都有作用域形态 `/api/s/{system}/...`。
错误统一为 `{"error":{"code":<HTTP 码>,"key":"<机器码>","message":"...","hint":"..."}}`（`hint` 可能缺省）。
启用鉴权时每个 `/api/*` 调用加 `-H "Authorization: Bearer <token>"`。

---

## 0. 注册表与交付端口（跨会话记忆）

注册表是网关的持久记忆（本地 JSON：`SAP_REGISTRY_FILE`，默认 `./registry.json`）。凡**经本网关**成功写入的 remote-enabled 函数会自动登记为 `draft`；删除对象 → 条目转墓碑（不静默消失）。

```bash
# 每个会话的第 0 步：之前建过什么？
curl http://127.0.0.1:3000/api/registry
# → {"count":1,"version":1,"entries":[{"alias":"z_calc","func_name":"Z_CALC",
#     "intent":"...","notes":"...","example":{...},"status":"draft",...}]}

curl 'http://127.0.0.1:3000/api/registry?q=customer'            # alias/func_name/intent 子串过滤
curl 'http://127.0.0.1:3000/api/registry?system=prd'            # 按系统过滤
curl 'http://127.0.0.1:3000/api/registry?include_deleted=true'  # 含墓碑

# 完善条目（PUT = 全量替换：先 GET、改完再 PUT 回来）
curl -X PUT http://127.0.0.1:3000/api/registry/z_calc -H "Content-Type: application/json" \
  -d '{"func_name":"Z_CALC","group":"ZMATH","intent":"给前端用的计算器",
       "notes":"必须传 MAX_ROWS；只读接口无需 commit",
       "example":{"inputs":{"IV_A":20,"IV_B":22}},"status":"published"}'

curl -X DELETE 'http://127.0.0.1:3000/api/registry/z_calc'            # 墓碑
curl -X DELETE 'http://127.0.0.1:3000/api/registry/z_calc?purge=true' # 物理删
```

字段：`alias`（唯一、小写、URL 安全，支持 `team/name`）、`func_name`、`group`、`intent`、`notes`、`doc`（Markdown，流入 OpenAPI 目录）、`example`、`status`（`draft` / `published` / 墓碑 `deleted`）、`max_rows`（默认 100）。

### 交付端口 `POST /api/invokes/{alias}`（扁平进 / 扁平出）

```bash
curl -X POST http://127.0.0.1:3000/api/invokes/z_calc \
  -H "Content-Type: application/json" -d '{"iv_a":20,"iv_b":22}'
# → {"EV_SUM":42}    ← 真实类型（INT→整数、BYTE→Base64）

curl -X POST 'http://127.0.0.1:3000/api/invokes/bapi-users?limit=50' -d '{}' -H "Content-Type: application/json"
```

- 请求键**大小写不敏感**（`requtext` ≡ `REQUTEXT`）；未知键 → `400 INVOKE_PARAM_UNKNOWN`（附合法参数清单）。结构体传对象、表传行数组。
- 输出表行数封顶：`?limit=` > 条目 `max_rows` > 默认 100；截断时响应带 `"_truncated":[...]`。
- 契约从 SAP 接口（`FUNCTION_IMPORT_INTERFACE`）**实时读**派生，带 **15s 短 TTL 缓存**吸收调用突发（v0.25）：经本网关的签名写入即时失效缓存；SE37 直改最迟一个 TTL 窗口（15s）内可见。SDK 描述符陈旧 → `409 SIGNATURE_STALE`（修法 `POST /api/admin/reload`，一并清 FII 缓存）。
- 墓碑条目 → 404；draft 可调但不进公开目录。`?retry=false` 关闭通信重试（写 BAPI 防双执行）。
- 排障：`GET /api/invokes/audit` — 最近约 500 次调用（alias / 函数 / 成败 / 状态码 / 耗时 / IP，最新在前）。

---

## 1. 搜索函数

```bash
curl -X POST http://127.0.0.1:3000/api/functions/search \
  -H "Content-Type: application/json" -d '{"pattern":"BAPI_USER_*","max_results":10}'
```

`pattern` 支持 `*`；返回 `functions[]`（`name` / `group` / `description`）。无匹配是 `200 {"count":0}`，不是错误。

## 2. 查函数接口（调用前必做）

```bash
curl http://127.0.0.1:3000/api/functions/BAPI_USER_GETLIST
```

每参数：`name`（传入即用这个大写名）、`type`、`direction`（IMPORT/EXPORT/TABLES）、`length`、`optional`、`description`、`fields`（结构/表的嵌套字段）。
接口**实时读服务器**（`FUNCTION_IMPORT_INTERFACE`，响应 `interface_via:"fii"`）；SDK 尚不认识的新增参数显示 `type:"ELEMENT"`，引用对象写进 `description`（如 `TYPE BAPIEXTUIDGET`），重启网关后自然出现精确类型。

命名空间函数（含 `/`）：`/api/functions//SDF/EWA_GET_ABAP_DUMPS` 与 `%2FSDF%2F...` 均可；JSON 里 `func_name` 原样传。

## 3. 查函数文档

```bash
curl 'http://127.0.0.1:3000/api/functions/BAPI_USER_GETLIST/doc?lang=EN'
```

返回 `short_text` / `long_text`（可能为空，正常）/ `parameter_docs`。`lang` 缺省用 `SAP_LANG`。

## 4. 查 DDIC 表/结构字段

```bash
curl http://127.0.0.1:3000/api/ddic/type/BAPIRET2
curl http://127.0.0.1:3000/api/ddic/type/MARA          # 透明表：多数系统可用，404 再退 DD03L
```

结构普遍可用；透明表取决于系统 DDIC 配置（752/816 实测返回 `name/type/length`）。本端点**不含文本描述**——描述查 `DD03T` / `DD04T`。

## 5. 查字段语义

```bash
curl 'http://127.0.0.1:3000/api/ddic/field/BAPIRET2/TYPE?lang=EN'
```

返回 `data_element` / `domain` / `description` / `fixed_values`（域固定值——查状态码、类型字段合法值的正路）。

---

## 6. 调用函数 `POST /api/rfc`

```bash
curl -X POST http://127.0.0.1:3000/api/rfc -H "Content-Type: application/json" -d '{
  "func_name": "STFC_CONNECTION",
  "inputs": {"REQUTEXT": "hello"},
  "string_outputs": {"ECHOTEXT": 255, "RESPTEXT": 255}
}'
```

| 字段 | 说明 |
|------|------|
| `func_name` | 必填，大写 |
| `inputs` | IMPORT 标量 → 值（CHAR 传字符串、INT 传数字） |
| `struct_inputs` | 顶层 IMPORT 结构体 → `{字段:值}` |
| `table_inputs` | TABLES 输入 → 行对象数组 |
| `string_outputs` | EXPORT 字符串参数 → 最大长度（`null` = 自动发现） |
| `int_outputs` | EXPORT 整型参数名数组 |
| `auto_outputs` | EXPORT 标量按真实类型读（INT→整数、FLOAT→浮点、INT8→i64、BCD→字符串、BYTE/XSTRING→Base64） |
| `table_outputs` / `struct_outputs` | 表/结构输出 → 字段列表；项 `{"name":"F"}` 或 `{"name":"F","max_len":12}`，加 `"auto":true` 保类型 |
| `read_return` | 自动读 BAPI `RETURN` 表 |
| `timeout_secs` | 本次超时（≥1，缺省 60s；超时 504） |
| `retry` | 通信类错误换连接重试（默认 true，最多 3 轮）；**过账类写 BAPI 传 false 防双执行** |

响应：`scalars` / `tables` / `structs` / `return_table` / `unknown_fields[]`（v0.24：契约外顶层键只警告不拒绝，拼写错误不再静默失效）。

> 表/结构输出默认按字符串读；要数值语义就给字段加 `"auto":true`。

类型化端点（免填 `func_name`）：`POST /api/functions/{name}/invoke`，请求体与 `/api/rfc` 同契约，函数名以路径为准（body 里的 `func_name` 被覆盖）。

---

## 7. ADT REST 代理 `ANY /api/adt/{path}`

`/api/adt/` 之后 1:1 映射 `/sap/bc/adt/`；凭证与 CSRF 由网关处理，写方法遇 403 自动刷新 token 重试一次。

```bash
curl -H "Accept: */*" http://127.0.0.1:3000/api/adt/runtime/dumps
curl -H "Accept: text/plain" "http://127.0.0.1:3000/api/adt/runtime/dump/<key>/formatted"
curl -H "Accept: */*" http://127.0.0.1:3000/api/adt/oo/classes/cl_runtime_error/source/main
curl -H "Accept: application/atomsvc+xml" http://127.0.0.1:3000/api/adt/discovery
```

- 透传 `Accept` / `Content-Type` / `If-Match` / body；响应状态码、`ETag`、body 原样返回（此处的 404/406 来自 ADT 本身）。
- 网关侧故障：`400 ADT_PATH_INVALID`、`502 ADT_UNREACHABLE`、`503 ADT_DISABLED`（`adt.base_url` 为空）、`504 ADT_TIMEOUT`。
- 需目标系统 ADT ICF 激活（SICF）；基址默认 `http://<ashost>:50000`。
- ⚠️ 别用裸 PUT 写源码（不自动激活）——源码写入一律走 `/api/objects/{type}/{name}/source`；裸代理只留给结构编辑器对象（doma/dtel/ttyp）及其后的激活 POST。

## 8. 短转储结构化分析（ST22）

```bash
curl http://127.0.0.1:3000/api/dumps                          # 列表（最新在前）
curl http://127.0.0.1:3000/api/dumps/grouped                  # 按 (错误类型, 终止程序) 聚合
curl http://127.0.0.1:3000/api/dumps/20260824012009%20a4h/detail
```

- `?from=&to=`（`yyyyMMddHHmmss` UTC）、`limit`（默认 100，上限 1000）。
- `grouped` 每组 `count` / `first` / `last` / `users` / `latest_key` / `latest_message`，`latest_key` 直接接详情。
- `detail`：`error_type` / `exception` / `program` / `component` / `include` / `line` / `procedure` / `stack[]`（最内层在前）/ `header`。类转储的 `program` 是 class pool 名（`ZCL_X=========CP`），类本身是 `ZCL_X`。
- 解析按英文标签匹配；非英文系统字段为空 → 用 `/api/adt/runtime/dump/{key}/formatted`。404 = 转储过期或该 release 无详情资源（7.50 有 feed 无详情）。
- 典型流：`grouped` → 取 top 组 → `latest_key` → `detail` → `/api/programs/{program}/source` 读失败行。

---

## 9. 读表

```bash
# 透明表数据（封装 RFC_READ_TABLE；老版本缺 USE_ET_DATA_4_RETURN 时自动回落 DATA.WA）
curl -X POST http://127.0.0.1:3000/api/table/read -H "Content-Type: application/json" -d '{
  "table":"T000","fields":["MANDT","CCCATEGORY"],"where":["MANDT = '\''001'\''"],"rowcount":50
}'
```

`table` / `fields` 必填；`where[]` 为 ABAP Open SQL 片段；`rowcount` 默认 1000（上限 10000）；`delimiter` 默认 `\u0001`。值均为字符串。

```bash
# 池表 / JOIN / 行宽超 512 字节——ADT SQL console（无行宽限制）
curl -X POST http://127.0.0.1:3000/api/table/osql -H "Content-Type: application/json" -d '{
  "sql":"select mandt, cccategory from t000","rows":10
}'
# → {"columns":[...],"rows":[{...}],"row_count":3,"total_rows":3}
```

只接受 `SELECT` / `WITH`；`rows` 默认 100（上限 5000）；可选 `aging`（HANA data aging，默认 true）、`timeout_secs`。写操作走 BAPI/RFC 或对象端点。

---

## 10. OpenAPI 契约

```bash
curl http://127.0.0.1:3000/openapi.json                          # 公开；published 条目带类型化 operation
curl 'http://127.0.0.1:3000/api/openapi?functions=BAPI_X,BAPI_Y' # 按接口元数据生成类型化 operation
curl http://127.0.0.1:3000/docs                                  # Redoc 交互文档
```

## 11. 探针与自描述

```bash
curl http://127.0.0.1:3000/health    # 不碰 SAP，秒回 {"status":"ok","version":"0.24.0"}
curl http://127.0.0.1:3000/ready     # 借池跑 RFC_PING（5s）；失败/超时 503
curl http://127.0.0.1:3000/metrics   # Prometheus（池 idle/total/max、调用计数/耗时、重试计数）
curl http://127.0.0.1:3000/api/version
```

`/api/version` 关键字段：

```json
{"name":"sap-for-agents","version":"0.24.0","commit":"f447161",
 "capabilities":{"mode":"full","auth":false,"read_only":false,"adt":true,
                 "debug":true,"registry":true,"setup":true,"rate_limit_rps":null},
 "latest":{"version":"0.24.0","url":"...","update_available":false},
 "sap":{"sysid":"A4H","release":"816","host":"...","os":"Linux","client":"001"},
 "systems":{"a4h":{"default":true,"read_only":false,"adt":true,"quarantined":false,"sysid":"A4H"}}}
```

- SAP 不可达时 `sap` 为 `null` + `sap_error`，端点仍 200（失败结果 60s 负缓存，别高频重试）。
- `sap.release` 是 Basis 版本，不区分 ECC / S/4；判定 S/4 查 `CVERS` 有无 `S4CORE`（`POST /api/table/read`）。
- `mode:"runtime"` = 消费方运行档（仅注册表读 + `/api/invokes`，其余 `/api/*` 返回 `403 RUNTIME_MODE`）。
- `/api/systems` 的系统卡片（v0.26 起）另带三项 abapGit 相关字段：`abapgit`（库已装与否，`null` = 尚未探测，首次导出时探）、`abapgit_version`、`bridge`（SAP 侧桥 `Z_SFA_BRIDGE` 版本，落后会在下次写操作自动升级；升级失败 → `503 BRIDGE_VERSION_STALE`）。详见 `repos_plugins_api.md`。

## 12. 多系统速记

```bash
curl http://127.0.0.1:3000/api/s/prd/rfc
curl http://127.0.0.1:3000/api/s/a4h/dumps/grouped
curl http://127.0.0.1:3000/api/s/prd/ready
```

未知系统 → `404 SYSTEM_UNKNOWN`（附有效清单）。跨系统对比：同一读取端点换作用域各调一次再 diff。详见 `config_api.md`。
