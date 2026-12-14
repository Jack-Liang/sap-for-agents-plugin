---
name: sap-for-agents
description: 通过 sap-for-agents REST 网关操作 SAP 系统——搜索、检视、调用 RFC/BAPI 函数模块；读透明表与 DDIC 类型；分析 ST22 short dump；创建/修改/删除 ABAP 对象（prog、class、intf、func、fugr、CDS、RAP BDEF/SRVD/SRVB、MSAG、DDIC 表/结构/域/数据元素/表类型）；跑 ABAP 片段、ABAP Unit、ATC、CTS 传输请求；abapGit 风格导出/导入包与单对象、把 SAP 包接到 git（repos list/add/status/pull/push/delete）、装或调用瘦插件；代码导航（where-used / outline / hierarchy / 版本历史 / 上下文打包 / 跨对象 grep）；远程调试 ABAP；运行期配置网关（系统 CRUD、热设置、auth 块、OAuth）。当用户要求操作 SAP、查询 SAP 数据、调用 BAPI、排查 dump、读写 ABAP 代码、跑 AUnit/ATC/传输、远程调试，或提到 sap-for-agents / rust_sap_rfc / localhost:3000 / SAP 网关时使用。Operate SAP over HTTP via the sap-for-agents gateway (RFC/BAPI invoke, table read, ST22 dump triage, ABAP code editing, code navigation, remote debugging).
gateway_version: 0.26.0
---

# sap-for-agents：SAP NWRFC → REST 网关

`sap-for-agents` 把 SAP 的 RFC / BAPI / ADT 能力暴露成 HTTP 端点。无需安装 SAP 客户端，即可搜索、检视、调用函数模块、读表、分析 dump、读写 ABAP 源码、跑测试、导航代码、远程调试。
项目主页：https://github.com/Jack-Liang/sap-for-agents

- 默认监听 `http://127.0.0.1:3000`（`SAP_LISTEN_ADDR` 可覆盖），示例统一用 `BASE`。
- `references/` 是**网关 v0.26.0 时点的静态快照**；`/agents.md` 才是实时文档（见「版本自愈」）。
- 本技能只描述**如何使用网关的 HTTP 接口**，不替代 `rust_sap_rfc` 仓库本身。

## 网关地址与认证

- 鉴权：默认**本地无鉴权**。若部署方设了 `api_key`（`SAP_API_KEY` 或 `sap_gateway.toml`），所有 `/api/*` 需 `Authorization: Bearer <token>`；缺失/错误 → `401`。
- 判断要不要 token：看 `GET /api/version` → `capabilities.auth`，**不要靠试探 401**。需要时向用户要 token 并从环境变量读取，不要写死在命令里。
- 始终公开（免鉴权）：`/health`、`/ready`、`/metrics`、`/api/version`、`/api/systems`、`/api/setup`（GET）、`/agents.md`、`/openapi.json`、`/docs`、`/setup`、`/oauth/callback`。
- **配置写入门（admin gate）**：未启用鉴权且监听非回环地址时，配置类写入（`/api/setup/**`、`/api/settings`、`/api/admin/*`）返回 `403 SETUP_LOCKED`——刻意防滥用，出路是部署侧设 `SAP_API_KEY` 或本机回环调用。
- SAP 侧登录（v0.21 起**破坏性变更**）：不再有平铺的 `user` / `passwd` / `adt_user`，统一收敛到 `sap_systems.toml` 的 `auth.*` 块（basic / sso2 / plugin / oauth 四选一 + 可选 `snc` 叠加）与 `adt.*` 块（`base_url` / mTLS / `auth` 覆盖）。详见 `references/config_api.md`。

## 版本自愈（每次会话自检）

`references/` 是随插件打包的静态快照；网关内嵌的 `/agents.md` 才是实时文档。每次会话先自检版本，变了就刷缓存——技能知识自动跟随网关演进：

```bash
BASE=${SAP_GATEWAY_URL:-http://127.0.0.1:3000}
CACHE="${SAP_SKILL_CACHE:-$HOME/.sap-for-agents}"
[ -f "$CACHE/gateway-version" ] || { [ -f "$HOME/.zcode/sap-for-agents/gateway-version" ] && CACHE="$HOME/.zcode/sap-for-agents"; }  # 兼容 0.2.x 旧路径
VER=$(curl -s --max-time 5 "$BASE/api/version" | grep -o '"version":"[^"]*"' | tail -1 | cut -d'"' -f4)
if [ -n "$VER" ] && [ "$VER" != "$(cat "$CACHE/gateway-version" 2>/dev/null)" ]; then
  mkdir -p "$CACHE"
  curl -s --max-time 10 "$BASE/agents.md" -o "$CACHE/agents.md" && printf '%s' "$VER" > "$CACHE/gateway-version"
fi
```

- 版本未变或网关不可达（`VER` 为空）时不动缓存；命中缓存直接读 `$CACHE/agents.md`，不重复下载。
- **优先级**：`$CACHE/agents.md`（当前网关版本）> `references/` 快照。快照未覆盖的端点、或与 agents.md 有出入的细节，一律以 agents.md 为准；快照只当入门导读。
- 快照与网关版本差得远时，先 `curl $BASE/agents.md | head -80` 看变更摘要，再决定要不要读全文。

## 网关不可达时

`GET /api/version` 或 `/health` 探活失败（连接拒绝/超时）= 网关未运行：

1. 告知用户"网关未运行"，并指向网关仓库 README「快速开始」安装/启动：https://github.com/Jack-Liang/sap-for-agents ；
2. **不要在 skill 层自动安装或编译网关**——Rust 工具链、NWRFC SDK 属重副作用操作，装不装、怎么装由用户决定；
3. 网关可达但未配置 SAP 系统（`503 SYSTEM_NOT_CONFIGURED`）→ 走 `references/config_api.md` 的 `/api/setup` 引导流程。

## Session bootstrap（每次会话开头先做）

不要靠 401/403/503 试错来猜部署开关，先自描述：

1. `GET /api/version`（公开）— 看 `capabilities`：`mode`（full / runtime）、`auth`、`read_only`、`adt`、`debug`、`registry`、`setup`、`rate_limit_rps`；以及 `sap.sysid` / `sap.release` / `systems`。
2. `GET /api/registry` — 跨会话内存：复用历史会话写过的 API（alias / intent / 示例），空则跳过。
3. `GET /api/systems`（公开）— 多系统部署时列出已连接系统（`name` / `default` / `read_only` / `adt` / `sysid` / `quarantined` / `needs_reauth` / `connected` / `connect_error` / `auth`；v0.26 起另带 `abapgit`（库是否已装，`null` = 尚未探测）/ `abapgit_version` / `bridge`）。`needs_reauth:true` = ADT-only OAuth 系统的 refresh token 已被拒（探测转静默），需重走 `POST /api/setup/system/{name}/authorize`。
4. 读 `references/learned.md`（公共经验基线）+ `$CACHE/learned.md`（个人实测，若存在，**优先级更高**）。
5. 不确定某端点请求形状时读 `references/`（见文末索引），不要凭记忆拼参数。

## 经验回写（自进化）

- **公共经验**（任何部署都可能踩）：在插件仓库 `references/learned.md` 末尾追加，提 PR 进下一版基线。
- **个人/环境经验**（特定系统、补丁级、一次性事故）：追加到 `$CACHE/learned.md`（默认 `~/.sap-for-agents/learned.md`），**不要写进插件安装目录**——插件按版本化目录换装，目录内改动会被搁浅。
- 两端都只追加、不改已有条目；格式见 `references/learned.md` 头部。

## Standard workflow（六步）

RFC 类任务：**registry → search → inspect → doc → source → invoke**。

```bash
BASE=${SAP_GATEWAY_URL:-http://127.0.0.1:3000}
# 0. 跨会话记忆：之前会话通过网关建过的 API（alias/intent/坑点/示例）；为空则跳过
curl $BASE/api/registry
# 1. 按通配符搜索函数（* 匹配任意字符；无匹配返回 count:0，不是错误）
curl -X POST $BASE/api/functions/search -H "Content-Type: application/json" \
  -d '{"pattern":"BAPI_USER_*","max_results":10}'
# 2. 检视接口（参数名/类型/方向，服务端实时读取，签名变更立即可见）
curl $BASE/api/functions/BAPI_USER_GETLIST
# 3. 读函数文档（long_text 为空属正常，读 parameter_docs）
curl "$BASE/api/functions/BAPI_USER_GETLIST/doc?lang=EN"
# 4. 看 ABAP 实现（可选；?prologue=true 一并返回它调用的函数签名块）
curl $BASE/api/functions/BAPI_USER_GETLIST/source
# 5. 调用（参数名必须与第 2 步返回完全一致）
curl -X POST $BASE/api/rfc -H "Content-Type: application/json" \
  -d '{"func_name":"BAPI_USER_GETLIST",
       "table_outputs":{"USERLIST":[{"name":"USERNAME","max_len":12}]},
       "read_return":true}'
```

> 不要跳过第 2 步直接调用 —— SAP 参数名大小写敏感且必须全大写，类型（CHAR/INT/BCD…）决定传值方式。先检视接口可避免 90% 的参数错误。

ADT 类任务（写码 / 测试 / 导航 / 调试）走另一条主线：**meta → 读源 → 写 → 读 `activated` → 验证 active → 首尾清扫**（见规则 12/13/15/22）。

## Key rules（必须遵守）

1. **参数名必须全大写**：JSON 里也一样（`USERNAME`，不是 `username`）。唯一例外：flat 端点 `/api/invokes/{alias}` 的请求体键大小写不敏感。
2. **调用前先查接口**：`GET /api/functions/{name}` 确认参数名/类型，不要猜。
3. **CHAR 传字符串、INT 传数字**；BCD / INT8 / 二进制用类型标记：`{"type":"BCD","value":"123.45"}`、`{"type":"BYTES","value":"<base64>"}`。
4. **写类 BAPI 后必须调 `BAPI_TRANSACTION_COMMIT`**，否则改动不生效。
5. **检查 RETURN 表**：BAPI 通常不抛 HTTP 错误，而是在 `RETURN` 里给 `TYPE=E`；`read_return:true` 自动带出。`return_table` 为空时**整个键可能缺席**——先判键再读。
6. **HTTP 状态码语义化**：4xx 是调用方问题，5xx 是 SAP/网络/资源问题；按 `error.code`（= HTTP 码）+ `error.key`（`FU_NOT_FOUND` / `AUTH_INVALID` / `RATE_LIMITED` / `POOL_EXHAUSTED` / `SIGNATURE_STALE` / `ETAG_CONFLICT` / `RFC_NOT_AVAILABLE` …）精确分支。
7. **读 `error.hint`**（v0.24 自愈提示）：高频坑位（`DATA_BUFFER_EXCEEDED`、`USE_ET_DATA_4_RETURN` 不支持、`SIGNATURE_STALE`、413 超限、`OBJECT_LOCKED`、`ETAG_CONFLICT`、`ADT_DISABLED`、`RFC_NOT_AVAILABLE`、RPY `FL 180` 72 字符）会附可直接照做的 `hint`，先看它再推断。
8. **DDIC 查询**：`GET /api/ddic/type/{name}` 对结构普遍可用，对透明表多数系统也可用（752/816 实测返回字段名/类型/长度）；返回 `NOT_FOUND` 时退 `DD03L`/`DD04T`（`ddic/type` 不含文本，描述查 `DD03T`/`DD04T`）。
9. **未知顶层键会被点名**（v0.24）：`/api/rfc` 响应带 `unknown_fields[]`（契约外键只警告）；`/api/invokes/{alias}` 更严——未知参数直接 `400 INVOKE_PARAM_UNKNOWN` 并附合法清单。
10. **调用有超时**：单次 SAP 调用默认 60s（`SAP_REQUEST_TIMEOUT_SECS`），超时 `504`；`/api/rfc` 可传 `timeout_secs` 覆盖。连接池耗尽返回 **`503 POOL_EXHAUSTED`**（不是 504），等空闲连接而非盲目重试。
11. **激活失败不是 HTTP 错误**：写端点返回 200 但 `activated.success=false` + `problems[]`（"Line N: text"）/`messages[]` 时，SAP 拒绝激活——必须检查 `activated`。要"到底成没成"的读侧答案：`GET /api/objects/{type}/{name}/meta` 的 `active`。
12. **no-op 写入**（v0.24）：源码与当前版本字面一致时 `PUT .../source` 返回 `{"written":false,"noop":true,"hint":...}`，不触发重新生成 load。需强制重建（改了 include 但主程序文本没变）传 `"force_regen": true`；要逐字节核对活动版传 `"verify": true`。
13. **FM 签名写在源码里（SEDI 形式）**：现代 ADT 把签名内联在 `FUNCTION` 语句（`FUNCTION zfm IMPORTING VALUE(iv) TYPE i EXPORTING VALUE(ev) TYPE i.`），并拒绝经典 `*" IMPORTING ...` 注释块（400）。网关写时自动转换；读改写用 `GET /api/objects/func/{n}/source`。**例外**：`rfc_enabled` 过（现在或曾经）的 FM 接口被冻结——改签名要删除重建。网关之外改签名会让 SDK 描述符陈旧：`409 SIGNATURE_STALE`，修法 `POST /api/admin/reload`（无需重启）。
14. **include 不能靠 ADT 单独激活**：`POST /api/objects/incl/{n}/create` 建出的 include 缺 master program 属性，激活恒报 `invalidMainProgram`。正确姿势：include 与主程序都 `"activate": false` 写入，再用 `/api/abap/run` 跑 `RS_WORKING_OBJECTS_ACTIVATE`（按主程序整体激活）或 `INSERT REPORT`——细节见 `references/learned.md`。
15. **`tabl` / `stru` 写走 etag 乐观并发**：GET etag → PUT（`If-Match`）→ 激活；并发改动 `412 ETAG_CONFLICT`，重读重试。缺注解会被"Can't save due to errors in source"拒绝，先 `POST .../syntax` 看缺哪个。
16. **只读分级**：`SAP_READ_ONLY=1` 下写端点 403 `READ_ONLY`（含导入、`/api/abap/run`、CTS 写、调试变量写），但 `POST .../syntax`、`/api/table/*`、`/api/dumps*`、导航面、`dry_run` 导入、调试观察面（listen/栈/变量读/步进）仍可用；`POST /api/rfc` 不受该开关影响。
17. **ADT-only 系统（BTP / ABAP Cloud）**：无 RFC 坐标时 `/api/systems` 回显 `auth:"adt-only"`，RFC 侧端点直接 `400 RFC_NOT_AVAILABLE`。可用面是 `/api/s/{name}/adt/**` 及 ADT 派生端点（dumps / tests / atc / objects / abap run / table osql）。
18. **大结果别硬拉**：读表优先 `POST /api/table/read`（`table` + `fields` + `where[]` + `rowcount`，值统一字符串）；池表 / JOIN / 行宽超 512 字节（`DATA_BUFFER_EXCEEDED`）用 `POST /api/table/osql`（ADT SQL console，只接受 SELECT/WITH，`rows` 默认 100）；需要数值语义用 `/api/rfc` 的 `table_outputs[].auto:true`。
19. **作用域形态对全部端点生效**：`/api/s/{system}/...`；未知系统 `404 SYSTEM_UNKNOWN`（附有效清单），跨系统对比 = 同一端点换作用域各调一次再 diff。
20. **abapGit repo 面有凭据与冲突纪律**：push 必带 `auth`（缺 → `401 REPO_AUTH_MISSING`，公开仓库也不例外）与 `author{name,email}`（缺 → `400 PUSH_NO_AUTHOR`）；push **永不 force**，上次同步后远端改过的文件 `409 PUSH_CONFLICT`——先 pull 再推。凭据 per-call 传递，不落盘、不进日志。
21. **会话收尾优先用 `POST /api/objects/activate/sweep`**：默认只清扫网关用户自己的 inactive 残留（`all:true` 才全量），比裸读 `activation/inactiveobjects` 再逐个激活省往返；别去激活别人写了一半的对象。

## 写码后的固定检查清单

每次源码写入（`create` 带 source / `PUT .../source` / `replace`）之后：

1. 读 `activated.success`；`false` 就读 `problems[]`，改源码重试。
2. 不要用裸 `/api/adt/**` PUT 写源码（不自动激活）——结构编辑器对象（doma/dtel/ttyp）除外，且其后必须跟激活 POST。
3. `GET /api/objects/{type}/{name}/meta` → `active: true` 才算落定。
4. 收尾清扫自己留下的未激活对象：`POST /api/objects/activate/sweep`（默认只扫网关用户的；核查清单用 `GET /api/adt/activation/inactiveobjects`）。
5. 走传输的写入要带 `transport`；TR 已释放时写入失败（`ADT_WRITE_FAILED`）——先建新 TR（`POST /api/cts/requests`）。

## Agent 运行面与质量门禁

- `POST /api/abap/run` — 跑一段 ABAP（临时 classrun 类，强制新会话，结束即删）。写码后**行为验证**首选。
- `POST /api/tests/aunit` — ABAP Unit（`format`: json / junit4 / raw；`coverage:true` + `include_statements:true` 采覆盖率）。
- `POST /api/atc/run` — ATC 检查（写码后的质量门禁；小类也要 ~60s，放宽 timeout）。
- `GET|POST|PUT|DELETE /api/cts/requests…` — 传输请求建/读/列/改描述/释放/删。
- 典型闭环：写码 → `abap/run` 验行为 → `tests/aunit` → `atc/run` → 迭代 → `cts/requests` 建单并释放。

## Dump 分析（ST22）

`GET /api/dumps`（列表）→ `GET /api/dumps/grouped`（按错误类型 + 终止程序聚合，给 `latest_key`）→ `GET /api/dumps/{key}/detail`（终止点 + 调用栈）→ `GET /api/programs/{program}/source` 读失败行源码。原始全文走 `/api/adt/runtime/dump/{key}/formatted`。需 ADT 启用。

## 参考文件（按场景查阅）

> 快照时点：网关 **v0.26.0**（插件 0.3.0）。最新端点一律以 `$CACHE/agents.md` 或 `GET $BASE/agents.md` 为准。

| 场景 | 文件 |
|------|------|
| **实时完整文档（权威来源，优先于下方快照）** | `$HOME/.sap-for-agents/agents.md`（自动更新）或 `GET $BASE/agents.md` |
| 函数与数据面：registry / 交付端口 / 搜索 / 接口 / 文档 / 源码 / DDIC / `/api/rfc` 全字段 / table read+osql / dumps / OpenAPI / health+version | [references/gateway_api.md](references/gateway_api.md) |
| ABAP 对象面：创建 / 全量写 / replace / syntax / 删除 / meta / msag / srvb publish / 读源 / 包与单对象导出导入 | [references/objects_api.md](references/objects_api.md) |
| 生态面：abapGit 仓库六端点（list / add / status / pull / push / delete）、SAP 侧桥安装、瘦插件安装 / 调用 / 文档 / 卸载 | [references/repos_plugins_api.md](references/repos_plugins_api.md) |
| 运行面与只读导航：abap run / aunit / atc / cts / search / where-used / outline / hierarchy / versions / context / grep / activate+sweep / format | [references/agentops_api.md](references/agentops_api.md) |
| 远程调试：断点 / 会话 / 栈 / 变量读写 / 步进 / 生命周期与限制 | [references/debugger_api.md](references/debugger_api.md) |
| 配置与鉴权：`/api/setup` 引导 / 系统 CRUD / `/api/settings` / `auth.*` 与 `adt.*` / OAuth 授权码 / ADT-only / 多系统 / reload+restart | [references/config_api.md](references/config_api.md) |
| 结构化 DDIC 类型（doma / dtel / ttyp）的 ADT XML 模板（实测可创建→激活→删除） | [references/ddic_xml.md](references/ddic_xml.md) |
| 实测经验库（公共基线，append-only） | [references/learned.md](references/learned.md) |

网关自带完整说明书：`GET $BASE/agents.md`（英文，随二进制内嵌）；中文版见仓库 `AGENTS.zh-CN.md`。v0.26 起仓库 README 瘦身，深入章节拆到 `docs/`（英文单语：ARCHITECTURE / CONFIGURATION / DEPLOYMENT / EXAMPLES / PLUGINS / RELEASING）；瘦插件 ABI 见仓库根 `CONTRIBUTING-PLUGINS.md`。

## 更新插件本身

插件源码：https://github.com/Jack-Liang/sap-for-agents-plugin —— 改 `SKILL.md` / `references/`、升版本，随所用工具的插件安装/更新机制生效。本仓库只分发文档，不含网关代码。
