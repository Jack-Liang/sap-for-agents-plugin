# objects_api.md — ABAP 对象面（v0.26）

写入编排在一个 HTTP 请求内完成：**建会话 → LOCK → PUT 源码 → UNLOCK → 激活**（lockHandle 不跨请求）。
`tabl` / `stru` 例外：**无锁**（GET etag → PUT `If-Match` → 激活），并发冲突 `412 ETAG_CONFLICT`。
所有写端点需要 ADT 启用；只读部署返回 `403 READ_ONLY`（`POST .../syntax` 与 `POST /api/objects/grep` 仍可用）。**v0.25 起只读守卫 fail-closed**：对象面非 `GET`/`HEAD` 一律拦，`POST` 仅放行 `syntax` / `grep`，未知动作也拦（不再按 `replace`/`create`/`activate`/`publish` 白名单放行其余）。

## `{type}` 取值

| type | 含义 | 源码形态 |
|------|------|----------|
| `prog` | 程序 / 报表 | ABAP |
| `incl` | include | ABAP（激活受限，见文末） |
| `class` | 类 | ABAP（`include:"testclasses"` 写本地测试类包含） |
| `intf` | 接口 | ABAP |
| `func` | 函数模块 | ABAP（SEDI 形态，签名内联） |
| `fugr` | 函数组 | ABAP |
| `cds` | CDS 视图（DDLS） | DDL 文本 |
| `dcl` | CDS 访问控制 | DCL 文本 |
| `bdef` | RAP 行为定义 | BDL 文本 |
| `srvd` | RAP 服务定义 | SRVD 文本 |
| `srvb` | RAP 服务绑定 | 无源码（元数据创建 + publish） |
| `msag` | 消息类 | 无源码（结构化 messages） |
| `tabl` | DDIC 透明表 | `define table …` DDL |
| `stru` | DDIC 结构 | `define structure …` DDL |
| `package` | 开发包 | 无源码（仅创建/删除） |

---

## 1. 创建

```bash
# 程序 / 类 / 接口 / include：建壳（可选顺带首版源码 + 激活）
curl -X POST http://127.0.0.1:3000/api/objects/prog/ZMY_REPORT/create \
  -H "Content-Type: application/json" \
  -d '{"description":"my report","devclass":"$TMP","source":"REPORT zmy_report.\nWRITE 1."}'

# 函数模块：建壳 + 写源 + 激活 + 置 remote-enabled 一步到位
curl -X POST http://127.0.0.1:3000/api/objects/func/Z_CALC/create \
  -H "Content-Type: application/json" \
  -d '{"description":"calculator","group":"ZMATH","rfc_enabled":true,
       "source":"FUNCTION z_calc IMPORTING VALUE(iv_a) TYPE i VALUE(iv_b) TYPE i EXPORTING VALUE(ev_sum) TYPE i.\n  ev_sum = iv_a + iv_b.\nENDFUNCTION."}'

# 函数组（老系统必须带 devclass + transport，否则落在 $TMP）
curl -X POST http://127.0.0.1:3000/api/objects/fugr/ZMATH/create \
  -H "Content-Type: application/json" \
  -d '{"description":"math helpers","devclass":"ZMATH","transport":"A4HK900123"}'

# RAP 服务绑定（无源码，metadata 创建）
curl -X POST http://127.0.0.1:3000/api/objects/srvb/ZUI_MY_BINDING/create \
  -H "Content-Type: application/json" \
  -d '{"description":"my binding","service_definition":"ZUI_MY_SERVICE",
       "binding_type":"ODATA","binding_version":"V2"}'

# 消息类（可直接附 messages[]）
curl -X POST http://127.0.0.1:3000/api/objects/msag/ZMY_MSG/create \
  -H "Content-Type: application/json" \
  -d '{"description":"my messages","messages":[{"number":"001","text":"Not found"}]}'
```

字段：`description` **必填**；`devclass`（默认 `$TMP`）、`transport`、`source`、`group`（func）、`rfc_enabled`（func）、`software_component`（仅 package；缺省按 ZLOCAL→LOCAL→HOME 试）、`service_definition` + `binding_type` / `binding_version` / `binding_category`（srvb）、`messages[]`（msag）。
`prog` / `func` 在 ADT 创建失败时回落 RFC RPY 插入；`func` 组缺失会自动建 `fugr`。

## 2. 读源码

```bash
curl http://127.0.0.1:3000/api/objects/class/zcl_foo/source        # 保留原文大小写（ADT 通道）
curl http://127.0.0.1:3000/api/objects/func/Z_CALC/source           # SEDI 形态（与写入口径一致）
curl 'http://127.0.0.1:3000/api/objects/class/ZCL_FOO/source?version=active'
curl 'http://127.0.0.1:3000/api/objects/class/ZCL_FOO/source?include=testclasses'
curl http://127.0.0.1:3000/api/programs/ZMY_REPORT/source           # 报表/include（RPY 失败自动回落 ADT）
curl 'http://127.0.0.1:3000/api/functions/Z_CALC/source?prologue=true'  # 源码 + 依赖函数签名前言
```

`source_via` 说明读源通道（`rfc` / `adt`）。行宽 >72 字符的现代源码在 RPY 路径会失败（`FL 180`），自动回落 ADT。

## 3. 全量写 / AI 式替换 / 语法检查

```bash
# 全量写（自动激活）
curl -X PUT http://127.0.0.1:3000/api/objects/class/ZCL_FOO/source \
  -H "Content-Type: application/json" \
  -d '{"source":"CLASS zcl_foo DEFINITION PUBLIC FINAL CREATE PUBLIC. ... ENDCLASS.",
       "transport":"A4HK900123","activate":true,"rfc_enabled":false}'

# AI 式编辑：old_string 必须唯一匹配（0 命中先读源码；>1 加上下文）
curl -X POST http://127.0.0.1:3000/api/objects/prog/ZMY_REPORT/replace \
  -H "Content-Type: application/json" \
  -d '{"old_string":"WRITE '\''old'\''.","new_string":"WRITE '\''new'\''."}'

# 语法检查（不写库）
curl -X POST http://127.0.0.1:3000/api/objects/prog/ZMY_REPORT/syntax \
  -H "Content-Type: application/json" -d '{"source":"REPORT zmy_report.\nWRITE 1."}'
```

`PUT .../source` 字段：`source`（必填）、`transport`、`activate`（默认 true）、`group`（func）、`create` + `description`（对象不存在时自动建壳再重试）、`devclass`、`rfc_enabled`（仅 func）、`doc`（仅 func，Markdown 文档入注册表并流入 OpenAPI）、`include`（仅 class，`"testclasses"`）、`force_regen`、`verify`。

- **no-op 检测（v0.24）**：源码与当前活动版等价时返回 `{"written":false,"noop":true,"hint":...}`，**不会**重新生成 load。需要强制重建（改了 include 但主程序文本没变）→ `"force_regen": true`（注入一行无语义标记注释）。
- **`verify: true`**：写后回读 `?version=active` 与写入内容逐字节核对，结果在响应里。
- `replace` 匹配容忍阶梯：精确 → CRLF/LF 归一 → 末尾 `\n` 修剪 → **大小写不敏感唯一匹配**；多命中仍报错。
- `syntax` 返回 `issues[]`：`severity`（E/W）、`line`、`offset`、`text`。
- 响应 `activated`：`success` + `messages[]` / `problems[]`（"Line N: 文本"）。HTTP 200 ≠ 激活成功。
- 锁冲突：`409 OBJECT_LOCKED`；另一种是 `500 ExceptionResourceSaveFailure` + 「… already locked in request ED1K…」——把该请求号当 `transport` 传。
- `rfc_enabled: true`（func）：同锁下再 PUT 模块元数据（`processingType="rfc"`），写完即可经 `/api/rfc` 调用。

## 4. 删除

```bash
curl -X DELETE 'http://127.0.0.1:3000/api/objects/func/Z_CALC?group=ZMATH'
curl -X DELETE 'http://127.0.0.1:3000/api/objects/class/ZCL_FOO?transport=A4HK900123'
```

删 `fugr` 会连带其中函数模块。删除带分类时注册表条目转墓碑。

## 5. 元数据动词（写前探测，一次往返）

```bash
curl 'http://127.0.0.1:3000/api/objects/prog/ZFOO/meta'
# → {"type":"prog","name":"ZFOO","exists":true,"locked":false,"lock_mode":"adt_lock",
#    "active":true,"active_check":"adt","changed_by":"DEVELOPER","changed_by_via":"adt",
#    "author":"DEVELOPER","author_via":"tadir",...}
```

- `exists`：ADT base GET 探测，`false` 时其余字段为空语义（不报错）。
- `locked`：非破坏性探测（LOCK 成功立刻 UNLOCK）；`true` 时 `lock_message` 带 SAP 原因。无编辑锁概念的对象返回 `null`（tabl/stru → `lock_mode:"etag"`，package → `"none"`）。
- `lock_probe_degraded`（v0.26）：`true` = 锁探测没能执行（ICM 压力下会话创建被拒等），此时 `locked:null` + `lock_message` 带原因，而全部 stateless 字段（`exists` / `active` / `changed_by` / …）照常完整返回——**端点答 200 而不是整体 502**。看到它就重试探测，别当成「无锁」。
- `active`：`true` = 无待激活版本（主判据 ADT 对象节点；缺失回退 REPOSRC）。这是「我上次激活成没成」的读侧答案。
- `changed_by` / `author` 及 `*_via`（`adt` / `reposrc` / `tadir` / `none`）。func 可传 `?group=` 跳过组反解。

## 6. RAP 服务绑定 publish / 消息类读写

```bash
# 发布 / 取消发布 OData V2/V4 服务绑定
curl -X POST   http://127.0.0.1:3000/api/objects/srvb/ZUI_MY_BINDING/publish
curl -X DELETE http://127.0.0.1:3000/api/objects/srvb/ZUI_MY_BINDING/publish

# 消息类：结构化读写（PUT 为整集合替换）
curl http://127.0.0.1:3000/api/objects/msag/ZMY_MSG/messages
curl -X PUT http://127.0.0.1:3000/api/objects/msag/ZMY_MSG/messages \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"number":"001","text":"Not found","self_explanatory":true}],"transport":"A4HK900123"}'
```

## 7. 结构化 DDIC 类型（doma / dtel / ttyp）——经裸代理

域 / 数据元素 / 表类型是**结构编辑器对象、无文本源码**，`/api/objects` 管线不覆盖。三段式：POST 对象文档到集合 → 激活服务 → （无锁）DELETE。**完整 XML 模板见 `ddic_xml.md`**。

```bash
curl -X POST http://127.0.0.1:3000/api/adt/ddic/domains \
  -H "Content-Type: application/*" -H "Accept: */*" -d @domain.xml

curl -X POST "http://127.0.0.1:3000/api/adt/activation?method=activate&preauditRequested=true" \
  -H "Content-Type: application/xml" -H "Accept: */*" \
  -d '<?xml version="1.0" encoding="UTF-8"?><adtcore:objectReferences xmlns:adtcore="http://www.sap.com/adt/core"><adtcore:objectReference adtcore:uri="/sap/bc/adt/ddic/domains/zmy_dom" adtcore:name="ZMY_DOM"/></adtcore:objectReferences>'

curl -X DELETE http://127.0.0.1:3000/api/adt/ddic/domains/zmy_dom
```

集合与根元素：`ddic/domains` → `doma:domain`；`ddic/dataelements` → **`blue:wbobj`**（内含 `dtel:dataElement`，四组字段标签的 Label/Length/MaxLength 全必填）；`ddic/tabletypes` → `ttyp:tableType`（`rowType` 与 `primaryKey` 子元素全量必填）。

- 最省事的办法：`GET /api/adt/ddic/<集合>/<已有对象>`（如 `domains/char10`、`dataelements/mtext_d`、`tabletypes/string_table`）照抄活对象再改名。
- 被拒的文档会点名缺失元素（"System expected the element '…'"），两三轮即收敛。
- 修改已有对象：GET 文档 → 改 XML → PUT 回去（etag 约定同 tabl/stru）。
- 经典 SE11 视图无路可走（`RPY_VIEW_INSERT` 弹窗）；用 CDS 视图实体（`POST /api/objects/cds/{name}/create`）替代。

## 8. 包导出 / 导入（abapGit 吸收，v0.21）

```bash
# 清单预览（JSON，不读源码）
curl 'http://127.0.0.1:3000/api/export/package/ZAGT_TEST?manifest=true'

# 完整导出（zip：.abapgit.xml + export_manifest.json + src/<包>/ 文件树）
curl 'http://127.0.0.1:3000/api/export/package/ZAGT_TEST' -o zagt_test.zip

# 范围控制：递归默认开（TDEVC 子包 BFS，深度 10）；max_objects 默认 500、上限 2000
curl 'http://127.0.0.1:3000/api/export/package/ZFOO?recurse=false&max_objects=200'

# 导入预检（零写入）
curl -X POST 'http://127.0.0.1:3000/api/import/package/ZRESTORE?dry_run=true' \
  -H "Content-Type: application/zip" --data-binary @zagt_test.zip

# 真导入（缺包先建 → 依赖序写入 → 两阶段激活 + 失败重试）
curl -X POST 'http://127.0.0.1:3000/api/import/package/ZRESTORE' \
  -H "Content-Type: application/zip" --data-binary @zagt_test.zip
curl -X POST '...?activate=false&overwrite=false' --data-binary @zagt_test.zip
```

- 导出覆盖：PROG（含 include）、CLAS、INTF、FUGR（全量组 include）、DDLS、TABL/STRU、DEVC；其余类型记 `status:"skipped"`。单对象读失败只在该条目带 `error`，不影响整体。
- 文件名走 abapGit 约定（FULL 目录逻辑、小写、`/NS/` → `#ns#`），但**元数据 XML（TPOOL/SOTR/VSEOCLASS）不生成**——zip 尚不可被 abapGit 直接导入；网关自有的 `export_manifest.json` 逐对象记录作者/状态/跳过原因。
- 导入只吃网关自己导出的 zip（`sap-for-agents-export/1`，round-trip）。包重映射 PREFIX 式：根包 → `{devclass}`，子包 → `{devclass}_{叶名}`。
- 导入选项：`overwrite`（默认 true；false → `skipped_exists`）、`activate`（默认 true；false 全部留未激活）、`dry_run`（零写入、read_only 也豁免）。请求体上限 32 MB。
- ⚠️ SAP 对象名全局唯一：同名对象在别的包里时，往新包导入是**原地更新**，结果里的 `real_package` 如实回显实际所在包。

## 9. 单对象导出 / 导入（v0.26；v0.27 换桥）

整包太重时只搬一个对象。产物是 **abapGit 文件集**（XML 元数据 + 源码），修改在其上进行，导入也从中回来。

```bash
# 导出：JSON（默认，免解压）| zip（abapGit 布局文件集）| xml（仅主 XML 文本）
curl 'http://127.0.0.1:3000/api/export/object/class/ZCL_FOO'
curl 'http://127.0.0.1:3000/api/export/object/class/ZCL_FOO?format=zip' -o zcl_foo.zip
curl 'http://127.0.0.1:3000/api/export/object/ddls/ZC_VIEW?format=xml&engine=native'

# 导入：三种 body 全收（导出怎么给，导入就怎么收）
curl -X POST 'http://127.0.0.1:3000/api/import/object/ZTARGET?overwrite=true&activate=true' \
  -H "Content-Type: application/json" \
  -d '{"type":"clas","name":"ZCL_FOO","files":{"src/zfoo/zcl_foo.clas.abap":"…","src/zfoo/zcl_foo.clas.xml":"…"}}'
curl -X POST 'http://127.0.0.1:3000/api/import/object/ZTARGET' \
  -H "Content-Type: application/zip" --data-binary @zcl_foo.zip
curl -X POST 'http://127.0.0.1:3000/api/import/object/ZTARGET' \
  -H "Content-Type: application/xml" --data-binary @zsobj_demo.tabl.xml
```

`GET /api/export/object/{type}/{name}` 查询参数：

| 参数 | 默认 | 说明 |
|---|---|---|
| `format` | json | `json` / `zip` / `xml`（仅主 XML 文本） |
| `engine` | auto | `auto`（探测有桥+abapGit 即 abapgit，否则 native）/ `abapgit` / `native` |

`POST /api/import/object/{devclass}` 查询参数：

| 参数 | 默认 | 说明 |
|---|---|---|
| `overwrite` | true | false → 已存在则 `action:"skipped_exists"` |
| `activate` | true | false → 写入保持未激活（**仅 native 引擎**；abapgit 引擎的激活是 deserialize 尾步，实参被忽略并给 warning） |
| `dry_run` | false | 真预检：零写入（read_only 也豁免） |
| `transport` | 空 | 绑定传输请求 |
| `engine` | native | `native`（网关自有写管道 + 回读验证）/ `abapgit`（桥直调 `zcl_abapgit_objects=>deserialize`） |
| `mode` | files | 仅 abapgit 引擎：`files`（导入给定文件集）/ `pull`（对包上在线 repo 走 refresh+deserialize，body 可空） |
| `lang_version` | 空 | 仅 abapgit 引擎：强制 ABAP 语言版本（如 `cloudDevelopment`），治 `DD_ABAP_LANG_VERS(013)` |

- **导出响应**：`{format:"sap-for-agents-object-export/1", engine, type, name, group?, package, folder:"src/{包}/", files:[{path,content,bytes,sha256}], warnings[], meta}`（`meta` 与 `GET .../meta` 同款）。同对象两次导出**逐字节稳定**。
- **导入响应**：`{format:"sap-for-agents-import-object/1", engine, dry_run, devclass, overwrite, activate_flag, type, name, group?, action, activated, problems[], warnings[], readback}`。`action`: `created|updated|skipped_exists|planned`；`activated`: `activated|activation_failed|inactive|skipped|planned|not_needed|failed`；`readback`（源码对象才有）：`{matches_input, source_sha256}`——「SAP 回读即真相」的工作流化。
- **两引擎分工**：`native` 永远可用，走网关写管道（写钩子生效：registry 自动注册、SDK 描述缓存失效）；`abapgit` 需系统装了 abapGit（v0.27 起经持久桥走普通 RFC，serialize 是纯读所以只读系统也能导出；显式 `engine=abapgit` 而桥不在 → `503 BRIDGE_NOT_INSTALLED`，不静默回退）。
- **abapgit 引擎与 GUI 同源**（repo 驱动）：包上无 repo → 临时离线 repo 随建随删；已有离线 repo → 复用（远端文件集被替换）；已有**在线** repo → `files` 模式拒绝（保护 git 绑定态，拉全量请用 `mode=pull`）。覆盖决策自动全 yes。
- **族语义**：`func` 入参自动解析函数组，两引擎都产出/吃掉整组文件集（FM 签名内联在组 XML 的 FUNCTIONS 段）。DDIC 结构编辑器对象（doma / dtel / ttyp）只能走 abapgit 引擎或包级导入——native 路径不覆盖。
- **已知边界全在 `warnings[]`**：native 不迁移 TPOOL / CLAS 方法描述 / SOTR / 表技术设置 / 组 include 内容；TABL 从 abapGit XML 的 DD03P 重建 `define table` DDL（DD09L 技术设置 DDL 无法表达 → warning；v0.26 起兼容 INTTAB 结构形态，按 DD02V.TABCLASS 分流）。abapgit 引擎绕过写钩子——经它导入 FUGR/FUNC 后需 `POST /api/admin/reload` 刷 SDK 描述缓存（响应带提示）。
- **门禁**：read_only 部署 `403 READ_ONLY`（dry_run 豁免；导入 `engine=abapgit` 是写，409/403 同理）、32 MB body 上限、多系统作用域 `/api/s/{system}/import/object/...`。


---

## 写后激活检查清单（必做）

1. 读 `activated.success`；`false` → 读 `problems[]`，改源码重试。
2. 源码写入走 `/api/objects/{type}/{name}/source`（自动激活），**不要**裸 PUT `/api/adt/**`。
3. `GET .../meta` → `active:true` 复核。
4. 收尾只补激活自己留下的对象：`GET /api/adt/activation/inactiveobjects`。
5. 走传输的写入带 `transport`；TR 已释放 → `ADT_WRITE_FAILED`，先建新 TR。

## 手感/坑位（实测，细节见 learned.md）

- **include 激活**：ADT 建出的 include 缺 master program，激活恒报 `invalidMainProgram`。写法：include 与主程序都 `"activate": false` → 用 `/api/abap/run` 跑 `RS_WORKING_OBJECTS_ACTIVATE`（按主程序整体激活）或 `INSERT REPORT`。往 `D010INC` 补行无效。
- **7.52 函数组**：`PUT func/.../source` + `create:true` 恒 405，请用 `POST .../func/{n}/create`；`fugr` 必须带 `devclass` + `transport`（RPY 路径才置 `TRDIR-UCCHECK='X'`）；这样建出的 FM 在 `TADIR` 里没有 `FUNC` 行是常态。
- **func 源码必须是完整 SEDI 形态**：`FUNCTION z_x.` 带句号，结尾 `ENDFUNCTION.`；`TABLES` 形参用 ADT 规范形态 `TABLES OPTIONS LIKE /SAPDS/RFC_DB_OPT`。
- **函数组内 include** 不能用 `programs/incl` 资源写，走 `func` 资源。
- **tabl/stru** 缺注解会被 "Can't save due to errors in source" 拒绝 → 先 `POST .../syntax` 看缺哪个注解。
