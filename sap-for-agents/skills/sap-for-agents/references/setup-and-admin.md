# sap-for-agents 配置与运维参考:首次配置 / 运行时管理 / reload / 错误码

本文件覆盖系统配置(引导用户)、运行时系统与网关管理、进程级 reload/restart、写入门禁与错误码。
代码写入见 [code-write.md](code-write.md);只读与调用端点见 [api-endpoints.md](api-endpoints.md)。

## 首次运行:agent 引导式配置

全新部署(无 `sap_systems.toml`、无 `SAP_*` 连接环境变量)**仍会启动并监听** —— 所有碰 SAP 的端点答 `503 SYSTEM_NOT_CONFIGURED`,直到配置一个系统。这就是你引导用户的信号:

```bash
# 1. 发现:缺什么、该向用户要哪些字段、是否允许写
curl http://127.0.0.1:3000/api/setup
# → {"configured":false,"writable":true,"fields":[{"name":"ashost","required":"direct form",...},...],
#    "example":{...},"connection_forms":{...}}

# 2. 按 fields 列表逐项问用户:短系统名(小写,如 a4h)、
#    ashost/sysnr/client、user、password。建议密码用 ${VAR} 形式,
#    密钥永远不出现在明文里(连接时从环境变量插值)。

# 3. 提交:先验证 → 真实测试连接 → 持久化 → 热加载(不重启)
curl -X POST http://127.0.0.1:3000/api/setup/system -H "Content-Type: application/json" \
  -d '{"name":"a4h","ashost":"vhcala4h","sysnr":"00","client":"001",
       "user":"DEVELOPER","passwd":"${SAP_A4H_PASSWD}"}'
# → {"saved":true,"default":true,"file":"sap_systems.toml",
#    "connection":{"tested":true,"sysid":"A4H","release":"753",...},"systems_count":1,...}

# 4. 确认 —— 网关立即完全可用
curl http://127.0.0.1:3000/api/systems
```

- 请求体字段对应 `sap_systems.toml` 的一个 `[systems.{name}]` 表(未知键 → 422);负载均衡连接用 `conn: {"MSHOST": "...", "R3NAME": "...", "GROUP": "..."}` 替代 `ashost`/`sysnr`。
- **连接先测试后持久化** —— 主机/凭据错误返回 `502 SETUP_CONNECT_FAILED`(或 `502 SETUP_CONNECT_TIMEOUT`),什么都不写。`"test": false` 跳过检查,供离线预置。
- 成功 = 持久化到 `sap_systems.toml` **并热加载**。第一个系统自动成为默认;之后加系统同理(`default:true` 切换默认)。进程原来跑在环境变量配置上时,那个系统也会持久化进文件,重启无变化。
- 人工交接:未配置的桌面运行会自动在用户浏览器打开 `/setup`;页面提供一段可复制的消息,完整描述上述流程(地址已填好)。用户粘给你,照做即可。配置完成后同一页面就是完整的**配置控制台**(浏览器内增删改系统、切换默认)。

## 运行时系统管理(v0.20:不重启、不改文件)

四个管理动词共用同一写入门禁(见下)和同一"先测试后持久化"纪律:

```bash
# 读一个系统配置(passwd 永不回显 —— 只回 ref 形式或 "set" 标志)
curl $BASE/api/setup/system/a4h
# → {"name":"a4h","default":true,"ashost":"vhcala4h","sysnr":"00",...,"passwd":{"ref":"${SAP_A4H_PASSWD}"},"source":"toml"}

# 改(部分更新:省略的字段保持存储值 —— 比如只换密码)
curl -X PUT $BASE/api/setup/system/a4h -H "Content-Type: application/json" -d '{"passwd":"${SAP_A4H_PASSWD2}"}'
# → 验证 → 测试连接(可 "test":false 跳过)→ toml 条目原位替换 → 热切换(旧池经在途请求排干)

# 删(热卸载;default 标志自动提升第一个剩余系统)
curl -X DELETE $BASE/api/setup/system/a4h
# 删最后一个系统需要 ?force=true(显式同意回到未配置模式:503 SYSTEM_NOT_CONFIGURED)

# 切换默认系统(之后无前缀路径都打它)—— 热
curl -X PUT $BASE/api/setup/default -H "Content-Type: application/json" -d '{"name":"a4h"}'
```

- **不支持重命名**(名字同时是 URL 段、toml 键、audit/registry 引用)—— 删除后重加。
- 每次写都原位更新 `sap_systems.toml`,重启无变化(单一事实源)。

## 运行时网关设置(v0.20:热,持久化到 `sap_gateway.toml`)

三档,`GET /api/settings` 诚实标注(每项带 `source`:`default` / `env` / `file`):

- **hot** — 下一个请求即生效并持久化:`request_timeout_secs`、`rate_limit_rps`(0 = 关)、`read_only`(全局;与每系统标志 OR)、`api_key`(值永不回显;`""` 关闭鉴权)、`drain_secs`、`update_check`、`lang`。
- **apply_on_system_rebuild** — 烤进系统句柄的全局默认(`pool_size`、`pool_idle_validate_secs`、`adt_base_url`):改动影响之后创建/编辑的系统;改*运行中*的系统经 `PUT /api/setup/system/{name}`。
- **apply_on_restart** — `listen_addr`、`mode`、`systems_file`、`registry_file`:改 `.env` 并重启(`/setup` 控制台有重启按钮)。

```bash
curl $BASE/api/settings
# → {"hot":{"request_timeout_secs":{"value":60,"source":"default"},...},
#    "apply_on_system_rebuild":{...},"apply_on_restart":{...},"file":"sap_gateway.toml"}

curl -X PUT $BASE/api/settings -H "Content-Type: application/json" \
  -d '{"request_timeout_secs":120,"rate_limit_rps":10,"read_only":true}'
# → {"saved":true,"applied":["request_timeout_secs","rate_limit_rps","read_only"],...}
#    下一个请求立即生效并持久化。
```

- 写操作与系统配置共用同一门禁(无鉴权 → 仅 loopback)。
- 持久化在独立文件 `sap_gateway.toml`(`SAP_GATEWAY_FILE`,0600 —— API key 明文存放,信任级别同 `.env`);优先级 **file > env > default**;从文件删掉某键回落到 env。
- 改 API key 立即生效 —— **下一个**请求(包括你的)就需要新 Bearer token。别把自己锁在外面。

## SAP 侧登录方式(v0.21 `auth` 块;v0.23 oauth 浏览器授权)

⚠️ **v0.21 配置破坏性变更**:toml 里平铺的 `user`/`passwd`/`mysapsso2`/`snc_*`/`adt_user`… 字段已删除,一律迁移到 `auth.*` / `adt.*` 块。每个系统主通道四选一(basic / sso2 / plugin / oauth),可叠加 `snc` 覆盖层;密码/票据支持 `${VAR}` 插值。ADT 通道有自己的 `adt` 块(`base_url`、`tls` mTLS、`auth` 覆盖 —— 缺省继承系统 auth,写则整体替换)。

**BTP trial / `binding-secret` 绑定的 oauth**:broker 客户端只允许 `client_credentials`,但 trial ABAP 系统拒绝这种无用户身份的 token(401 "Anmeldung fehlgeschlagen")。两条可行路径:

- **密码授权**(最简单):oauth 块加 `user` + `passwd`(BTP 登录账号)—— 网关直接取用户身份 token,refresh token 自动复用。先探测:假密码返回 "User authentication failed"(而不是 "unauthorized_client")说明该授权已启用。
- **浏览器授权**(哪里都行):`grant = "authorization_code"` 后跑一次流:

```bash
# 1) 启动流 → 拿授权 URL
curl -X POST $BASE/api/setup/system/btp/authorize
# → 202 {"authorize_url":"https://<tenant>.authentication.../oauth/authorize?…",
#        "redirect_uri":"http://localhost:3000/oauth/callback","expires_in_secs":600}
# 2) 浏览器打开 authorize_url,BTP 用户登录 → 回调落到本地网关,refresh token 持久化 + 热注入
#    网关在远程主机(回调不可达)?从浏览器地址栏复制 ?code= 手动收尾:
curl -X POST $BASE/api/setup/system/btp/authorize -H "Content-Type: application/json" -d '{"code":"<paste>"}'
# 3) 确认
curl $BASE/api/setup/system/btp   # → "oauth":{"grant":"authorization_code","authorized":true,"user":"…"}
```

- refresh token 存 `sap_oauth_state.json`(0600),重启存活;`/setup` 控制台此类系统带 Authorize 按钮。
- 刷新失败 fail-fast(`ADT_OAUTH_REAUTH`)—— 绝不回落到会被系统拒掉的 client_credentials;重跑授权流即可。
- 回调默认 `http://localhost:<port>/oauth/callback`(XSUAA 无 redirect-uris 时只允许 localhost),浏览器须与网关同机;`redirect_uri` 可在 authorize 调用上覆盖。

**ADT-only 系统(BTP/ABAP Cloud,v0.23)**:无 `ashost`/`conn`、只有 `adt` 块(`base_url` + `auth`)即 ADT-only 系统 —— 不需要占位的 system-level auth 块。`/api/systems` 报 `auth:"adt-only"`;就绪探测(`/ready`、控制台 Test、60s 探测)改 ping ADT 轻量发现,不再永远显示 "unreachable"。RFC 侧调用(`/api/rfc`、`/api/functions/**`、`/api/table/**`…)入口直接拒 `400 RFC_NOT_AVAILABLE`;该系统的 API 面 = `/api/s/{name}/adt/**` + `/api/s/{name}/dumps|tests|atc/**`。

- `GET /api/systems` 每系统报 `auth`:basic | sso2 | plugin | oauth(+snc)。
- `conn` 直通在加载时拒绝 auth 键(`USER`/`PASSWD`/`MYSAPSSO2`/`SNC_*`)—— auth 只来自 auth 块,无双表示。

## reload vs restart

两个都是"让 SAP 侧变更生效"的手段,范围不同:

### `POST /api/admin/reload` — 刷新该系统的运行时状态(不重启进程)

SE37 改了 RFC 参数、网关还报旧签名时调用。RFC 接口变更会缓存在三处 —— SAP 侧函数组加载(每连接)、SDK 函数/类型描述符缓存(**每 SYSID,进程全局**;换连接不刷新)、网关元数据缓存(每函数名)。reload 一次清三处:提升连接池代际(空闲连接立即关,借出的归还时丢弃)、清函数/DDIC 元数据缓存、按名移除匹配的 SDK 缓存条目(`RfcRemoveFunctionDesc`)。可选请求体 `{"func_names":["Z_FOO"]}` 点删被调用过但未检视的函数。

- scoped 形式:`POST /api/s/{system}/admin/reload`。
- 响应:`system`、`connections_closed`、`func_metadata_cleared`、`type_metadata_cleared`、`sdk_desc_removed`、`sdk_type_removed`。
- **不**重启进程,**不**重读 `.env` / `sap_systems.toml`。

### `POST /api/admin/restart` — 真重启进程(改了 `.env` 或换了二进制)

排干后退出;**只有 supervisor 拉它才会回来**(`start.sh` 守护循环、launchd `KeepAlive`、systemd `Restart=always`、docker `--restart`);裸 `exec` 启动的就停了。

- 立即返回 **202**,异步重启:`/ready` 在 `SAP_DRAIN_SECS` 秒内(默认 5)答 **503 + `Retry-After`**(监听器继续收尾在途请求),然后进程 exit 0。
- 正确客户端序列:POST → 202 → 轮询 `/ready` → 见 503(**先别重试业务**)→ 见 200 → 恢复。
- `SIGTERM`/`SIGINT` 走同一排干路径 —— 普通 `kill` 不再产生 `ECONNREFUSED`,调用方拿到可重试的 503。

### 门禁

`/api/admin/reload`、`/api/admin/restart` 及全部配置写操作(v0.20)共用门禁:**无鉴权部署只能从 loopback 调用**(Host 头也必须是 loopback —— 防 DNS rebinding);远程调用方设 `SAP_API_KEY` 并带 Bearer token。

## 写入门禁错误码汇总

| 场景 | 返回 |
|------|------|
| 部署者设 `SAP_SETUP=off` | 403 `SETUP_DISABLED` |
| 非 loopback、无鉴权部署上写配置(防滥用:防凭据中转/内网探测/DNS rebinding) | 403 `SETUP_LOCKED` —— 修复是部署侧开关:`SAP_API_KEY`(远程鉴权)或 `SAP_SETUP=force`(有意覆盖) |
| 系统名已存在 | 409 `SETUP_NAME_EXISTS` —— 换名 |
| 两个后端共享 SYSID | 403/503 `SYSTEM_SYSID_CONFLICT` —— SDK 描述符缓存按 SYSID 分区,跨后端 SYSID 双胞胎会静默共享错误签名 |
| 连接测试失败/超时 | 502 `SETUP_CONNECT_FAILED` / `502 SETUP_CONNECT_TIMEOUT`(什么都没写) |
| 系统未配置 | 503 `SYSTEM_NOT_CONFIGURED` —— 引导用户走 `/api/setup` 流程 |
| 系统不可达 | 503 `SYSTEM_UNREACHABLE`(带原始 RFC detail;60s 探测自动恢复) |
| 未知系统名 | 404 `SYSTEM_UNKNOWN`(错误列有效名) |
| 只读部署写端点 | 403 `READ_ONLY` —— 别重试,只做读和 syntax 检查 |
| flat 端口签名过期(网关外 SE37 改动) | 409 `SIGNATURE_STALE` → `POST /api/admin/reload` |
| flat 端口未知参数 | 400 `INVOKE_PARAM_UNKNOWN`(带允许列表) |
| alias 指向的系统与显式 scope 不一致 | 409 `SYSTEM_MISMATCH` |
| ADT 代理故障 | 400 `ADT_PATH_INVALID` / 502 `ADT_UNREACHABLE` / 503 `ADT_DISABLED` / 504 `ADT_TIMEOUT` |
| ADT-only(BTP)系统上调 RFC 侧端点 | 400 `RFC_NOT_AVAILABLE` —— 入口即拒;系统面只有 `/api/s/{name}/adt|dumps|tests|atc/**` |
| oauth refresh token 失效 | fail-fast `ADT_OAUTH_REAUTH` —— 重跑 `POST /api/setup/system/{name}/authorize` |
| 限流(`SAP_RATE_LIMIT_RPS` 设置时,按调用方 IP) | 429,`key=RATE_LIMITED`(默认无限流) |
| 函数不存在 | 4xx,`key=FU_NOT_FOUND` |

通用分支规则:4xx(400/401/403/404/405/429)多为调用方问题;5xx(500/502/504)多为 SAP 系统/网络问题。响应体 `error.code` = HTTP 状态码,`error.key` = 机器码 —— 两者都要看。

## 401 的处理

- 缺失或错误 token → `401 {"code":401,"message":"..."}`。
- 是否启用鉴权由部署者决定:查 `GET /api/version` → `capabilities.auth`,不要试探。本地默认环境通常无鉴权。
- 启用时向用户索取 token,经环境变量(如 `SAP_API_KEY`)注入命令,不要写进文件或命令历史。
