# sap-for-agents 代码写入参考:ABAP 对象创建 / 修改 / 删除

网关跑完整 ADT 写序列 —— **建会话 → LOCK → PUT source → UNLOCK → activate** —— 在一个 HTTP 请求内完成;锁句柄不跨请求。写入需要 ADT 启用;写失败仍会 UNLOCK,不留孤儿锁。只读部署(`SAP_READ_ONLY=1`)下写端点返回 403 `READ_ONLY` —— 不要重试写,只做读和 `POST .../syntax`(它不落库,仍可用)。`POST /api/rfc` 不受只读开关影响。

## 对象类型

`{type}` 取值:`prog`(程序/report)、`incl`(include)、`class`、`intf`(接口)、`func`(函数模块)、`fugr`(函数组)、`cds`(CDS/DDLS 视图,source = DDL 文本)、`tabl`(DDIC 透明表,source = `define table` DDL)、`stru`(DDIC 结构,source = `define structure` DDL)、`package`(仅 create/delete —— 包没有源码)。

## 基本操作

```bash
# AI 式编辑(推荐):唯一 find-and-replace + 激活
curl -X POST $BASE/api/objects/prog/ZMY_REPORT/replace \
  -H "Content-Type: application/json" \
  -d '{"old_string":"WRITE '\''old'\''.","new_string":"WRITE '\''new'\''."}'

# 全量源码写入
curl -X PUT $BASE/api/objects/class/ZCL_FOO/source \
  -H "Content-Type: application/json" \
  -d '{"source":"CLASS zcl_foo DEFINITION ... ENDCLASS."}'

# 读回对象源码(原始大小写;所有源码类型可用)
curl $BASE/api/objects/intf/ZIF_FOO/source

# 创建 + 填充 + remote-enable 一个函数模块,一次调用;随后经 /api/rfc 调用
curl -X POST $BASE/api/objects/func/Z_CALC/create \
  -H "Content-Type: application/json" \
  -d '{"description":"calculator","group":"ZMATH","rfc_enabled":true,
       "source":"FUNCTION z_calc IMPORTING VALUE(iv_a) TYPE i VALUE(iv_b) TYPE i EXPORTING VALUE(ev_sum) TYPE i.\n  ev_sum = iv_a + iv_b.\nENDFUNCTION."}'
curl -X POST $BASE/api/rfc -H "Content-Type: application/json" \
  -d '{"func_name":"Z_CALC","inputs":{"IV_A":20,"IV_B":22},"auto_outputs":["EV_SUM"]}'
# → {"scalars":{"EV_SUM":42},...}

# 删除对象(fugr 删除会连带其函数模块)
curl -X DELETE "$BASE/api/objects/func/Z_CALC?group=ZMATH"

# 语法检查但不写入(source 内联发送,不落库)
curl -X POST $BASE/api/objects/prog/ZMY_REPORT/syntax \
  -H "Content-Type: application/json" \
  -d '{"source":"REPORT zmy_report.\nWRITE 1."}'
```

### replace 请求体

`old_string` / `new_string`(+ 可选 `transport`、`activate`(默认 true)、`group`、`rfc_enabled`、`doc`)。

- `old_string` 必须匹配**恰好一处**(0 处 → 先读当前源码;>1 处 → 加入更多上下文行;`\r\n`/`\n` 差异自动归一化)。空 `old_string` 只对空对象有效。
- 匹配容忍(按序):精确 → CRLF/LF 归一化 → 末尾 `\n` 裁剪(末行锚点)→ **大小写不敏感唯一匹配**(吸收读路径大小写漂移)。多处大小写不敏感命中仍以计数失败。

### PUT /source 请求体

`source`(全文)+ 同一组可选字段。`replace`/`PUT source` 都接受 `"create": true` + `"description"` —— 对象缺失时网关自动建壳并重试(⚠️ `create: true` 仅在 `prog`/`class`/`incl`/`intf` 上验证过;7.52 的 `func` PUT 会答 405 `ResourceMethodNotSupported`,改用 `POST /api/objects/func/{name}/create`)。

### syntax 请求体与响应

`source`。返回 `issues[]`,含 `severity`(E/W/…)、`line`、`offset`、`text`。

### create 请求体

`POST /api/objects/{type}/{name}/create`:`description` 必填,可选 `devclass`(默认 `$TMP`)、`transport`、`software_component`(仅 package;默认梯队 ZLOCAL→LOCAL→HOME)、`source`(首写+激活一步到位)。创建是 ADT 优先(标准 ADT objectcreation XML);`prog`/`func` 在 ADT 失败时回落 RFC RPY 插入路径。`func` 在组缺失时自动建 `fugr`(ADT 路径 —— 在 ABAP Cloud trial 上也可用)。

### `doc` 字段(仅 func)

`create`/`PUT source`/`replace` 接受 `doc` —— 面向消费者的 Markdown 文档,存到注册表条目并在 OpenAPI 目录渲染。文档随代码走:带新 `doc` 重写即更新条目;省略则保留原值。(当前版本 SE37 长文本没有远程写通道 —— 注册表条目就是文档仓库。)

### 响应语义

- `activated.success` 是**逻辑**结果:激活失败 = HTTP 200 + `activated.messages[]` / `problems[]`("Line N: text")—— 读它们,修源码,重试。传输类错误(网络、会话)才是 4xx/5xx。
- 锁冲突(别人在编辑)→ 409 `OBJECT_LOCKED` 带 SAP 消息。另一种冲突长像 HTTP 500 `ExceptionResourceSaveFailure` + "… is already locked in request ED1K… of user X":对象已记录在另一个 transport 里,**把那个请求号作为 `transport` 传入** —— 新请求不能收养它。
- `tabl`/`stru` 写入无锁(etag 乐观并发):GET etag → PUT(`If-Match`)→ activate。并发修改在你读和写之间发生 → 412 `ETAG_CONFLICT` —— 重读源码再试。缺失注解会被拒("Can't save due to errors in source…"),用 `POST .../syntax` 看缺哪个。

### 816 保存扫描器的语法限制(2026-12-13 实测,ABAP Platform 816)

- **RETURNING 参数必须全类型化**:`TYPE p LENGTH 4 DECIMALS 2` 内联写不进方法签名(保存报 `ExceptionResourceScanDuringSaveFailure`;`POST .../syntax` 报 "A RETURNING parameter must be fully typed")——先 `TYPES ty_rate TYPE p LENGTH 4 DECIMALS 2.` 命名再引用;推荐把领域 TYPES 定义在接口里(实现与调用方经 `zif_xxx~ty_rate` 共享)。
- **`ref IS BOUND` 不能作操作数表达式**(包装类与 `abap/run` 临时 classrun 类同受限):`DATA(lv) = lo_ref IS BOUND.` 报 "Unable to interpret IS"——改成显式 `IF lo_ref IS BOUND. ... ENDIF.`;普通调用与字符串模板正常。
- **对象按依赖顺序创建**:接口 → 抽象基类 → 具体子类 → 工厂 → 测试类;被依赖对象未建/未激活时,依赖对象激活必失败(激活失败的语义见上方「响应语义」——HTTP 200 而非传输错误)。

## 写后一致性

- 成功的 func 写/删会清网关元数据缓存、排干空闲 RFC 连接、并从 SDK 的 SYSID 键进程全局描述符缓存移除该函数(`RfcRemoveFunctionDesc`)。tabl/stru 写/删也清网关 DDIC 字段缓存。
- 契约侧**永远新鲜**:`GET /api/functions/{n}`、flat 端口契约推导、OpenAPI 目录、MCP `get_function_interface` 都实时读 SAP 服务端接口 —— 签名变更(含删除重建、SE37 直接改)立即可见。
- 执行侧跟随**网关侧**改动:删除重建换新签名可立即用新参数调用。唯一缺口:签名在**网关外**(SE37)被改且函数已被调用过 → SDK 还持旧 marshaling 视图;网关检测到后拒绝:`409 SIGNATURE_STALE`(flat 端口)或 `/api/rfc` 参数错误带 `POST /api/admin/reload` 提示 —— reload 移除过期条目,无需进程重启。body/逻辑修改不受影响(值走活跃连接);只有参数列表被缓存。

## 函数签名写法(SEDI 形式)

- 现代 ADT 系统把函数模块参数签名**内联在 FUNCTION 语句里**:`FUNCTION zfm IMPORTING VALUE(iv) TYPE i EXPORTING VALUE(ev) TYPE i.` …… `ENDFUNCTION.` —— 签名注册进 FM 接口。
- 网关也接受经典 `*" IMPORTING ...` 注释块(即 `/api/functions/{n}/source` 返回的形式)并自动转换;但 prefer `GET /api/objects/func/{n}/source`(ADT 形式)做读-改-写。
- ⚠️ **例外**:是(或曾是)`rfc_enabled` 的模块接口冻结 —— 源码写成功但参数变更被忽略;要改签名就删除 + 重建(`create` + `rfc_enabled`,很便宜)。改完后接口读立即新鲜,调用也立即工作(写钩子清 SDK 过期描述符)。
- 源码必须是完整 SEDI 形态:`FUNCTION z_x.` **带句点**收尾,且以 `ENDFUNCTION.` 关闭。缺句点扫描器会吞掉下一条语句;缺 `ENDFUNCTION.` 报未闭合 `FUNCTION`。

**`rfc_enabled: true`**(create/`PUT source`/`replace`,仅 func):源码写入后网关在同一锁下 PUT 模块元数据(`fmodule:processingType="rfc"`,description 带过去)。新 FM 立即可经 `POST /api/rfc` 调用。

## 函数组与函数模块(7.52 注意事项,ABAP_BASIS 7.52 / EHP8 验证)

- **`func` 不能经源码 PUT 创建**:`PUT /api/objects/func/{n}/source` + `"create": true` 每次都 405 `ResourceMethodNotSupported`(该版本对象级 source 路由不接受 PUT)。用 `POST /api/objects/func/{n}/create` 带 `group` + `devclass` + `transport` + `rfc_enabled` + `source`,一次完成创建+写入+激活+remote-enable。
- **先建 `fugr`,带 `devclass` 和 `transport`**:`POST /api/objects/fugr/{g}/create` 在该版本答 ADT 错误,网关回落 RPY 插入 —— 这正是好路径:RPY 设 `TRDIR-UCCHECK = 'X'`。缺该标志的组会让组内每个模块激活失败 "program is not Unicode-compatible"。建组后查 `TRDIR-UCCHECK`;若为空,`DELETE` 组并重建让 RPY 路径跑。
- **`TADIR` 没有 `FUNC` 行**:`OBJECT='FUNC' AND DEVCLASS=<package>` 查不到,即使模块已存在多年。这是正常现象不是注册失败:abapGit 从 `ENLFDIR` + 组成员序列化函数组,推拉仍能看到模块。别去补 `TADIR`。
- **新模块立即可调用;改参数列表也无需重启**(见"写后一致性")。
- **`TABLES x STRUCTURE y` 在签名注释块里会触发 7.52 保存扫描器**(`Parameter x declares no type`),而 `TYPE <table type>` 被拒因为 `TABLES` 参数需要表类型。写 ADT 规范形式 —— 内联 `TABLES OPTIONS LIKE /SAPDS/RFC_DB_OPT`,即 `GET /api/adt/functions/groups/{g}/fmodules/{fm}/source/main` 返回的形式;该形态一次保存+激活成功,RFC 契约不变。
- 函数组成员 include 不能经 `programs/incl` 写(SAP 答 "this syntax cannot be used for the object name")—— 走 `func` 资源。

## DDIC 结构化类型(doma / dtel / ttyp)经 raw 代理

域、数据元素、表类型是**结构编辑器对象**(无文本源码),`/api/objects` 管道不覆盖。经 raw ADT 代理创建 —— **创建文档即对象文档**:POST 到集合,激活,DELETE(无锁)。以下模板在 ABAP Platform 816 上端到端验证(创建 → 激活 → `version="active"` → ABAP 可用 → 删除):

```bash
# 1) 创建 —— 对象文档 POST 到集合
curl -X POST $BASE/api/adt/ddic/domains \
  -H "Content-Type: application/*" -H "Accept: */*" -d @domain.xml
# 2) 激活 —— 与其他对象相同的激活服务
curl -X POST "$BASE/api/adt/activation?method=activate&preauditRequested=true" \
  -H "Content-Type: application/xml" -H "Accept: */*" \
  -d '<?xml version="1.0" encoding="UTF-8"?><adtcore:objectReferences xmlns:adtcore="http://www.sap.com/adt/core"><adtcore:objectReference adtcore:uri="/sap/bc/adt/ddic/domains/zmy_dom" adtcore:name="ZMY_DOM"/></adtcore:objectReferences>'
# 3) 删除(无锁,同 tabl/stru)
curl -X DELETE $BASE/api/adt/ddic/domains/zmy_dom
```

**域**(`ddic/domains`;CHAR(10))—— 根 `doma:domain`,content 携带类型:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<doma:domain xmlns:doma="http://www.sap.com/dictionary/domain" xmlns:adtcore="http://www.sap.com/adt/core"
  adtcore:description="my domain" adtcore:name="ZMY_DOM" adtcore:type="DOMA/DD">
  <adtcore:packageRef adtcore:name="$TMP"/>
  <doma:content>
    <doma:typeInformation><doma:datatype>CHAR</doma:datatype><doma:length>000010</doma:length><doma:decimals>000000</doma:decimals></doma:typeInformation>
    <doma:outputInformation><doma:length>000010</doma:length><doma:style>00</doma:style><doma:conversionExit/><doma:signExists>false</doma:signExists><doma:lowercase>false</doma:lowercase><doma:ampmFormat>false</doma:ampmFormat></doma:outputInformation>
    <doma:valueInformation><doma:valueTableRef/><doma:appendExists>false</doma:appendExists><doma:fixValues/></doma:valueInformation>
  </doma:content>
</doma:domain>
```

**数据元素**(`ddic/dataelements`;引用一个域)—— 根是 `blue:wbobj`(命名空间与域不同!),子元素 `dtel:dataElement`;四组标签(short/medium/long/heading,各含 Label + Length + MaxLength)全必填:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<blue:wbobj xmlns:blue="http://www.sap.com/wbobj/dictionary/dtel" xmlns:adtcore="http://www.sap.com/adt/core"
  xmlns:dtel="http://www.sap.com/adt/dictionary/dataelements"
  adtcore:description="my element" adtcore:name="ZMY_ELEM" adtcore:type="DTEL/DE">
  <adtcore:packageRef adtcore:name="$TMP"/>
  <dtel:dataElement>
    <dtel:typeKind>domain</dtel:typeKind><dtel:typeName>ZMY_DOM</dtel:typeName>
    <dtel:dataType>CHAR</dtel:dataType><dtel:dataTypeLength>000010</dtel:dataTypeLength><dtel:dataTypeDecimals>000000</dtel:dataTypeDecimals>
    <dtel:shortFieldLabel>Id</dtel:shortFieldLabel><dtel:shortFieldLength>10</dtel:shortFieldLength><dtel:shortFieldMaxLength>10</dtel:shortFieldMaxLength>
    <dtel:mediumFieldLabel>My Element</dtel:mediumFieldLabel><dtel:mediumFieldLength>15</dtel:mediumFieldLength><dtel:mediumFieldMaxLength>20</dtel:mediumFieldMaxLength>
    <dtel:longFieldLabel>My Element</dtel:longFieldLabel><dtel:longFieldLength>20</dtel:longFieldLength><dtel:longFieldMaxLength>40</dtel:longFieldMaxLength>
    <dtel:headingFieldLabel>My Element</dtel:headingFieldLabel><dtel:headingFieldLength>25</dtel:headingFieldLength><dtel:headingFieldMaxLength>55</dtel:headingFieldMaxLength>
    <dtel:searchHelp/><dtel:searchHelpParameter/><dtel:setGetParameter/><dtel:defaultComponentName/>
    <dtel:deactivateInputHistory>false</dtel:deactivateInputHistory><dtel:changeDocument>false</dtel:changeDocument>
    <dtel:leftToRightDirection>false</dtel:leftToRightDirection><dtel:deactivateBIDIFiltering>false</dtel:deactivateBIDIFiltering>
  </dtel:dataElement>
</blue:wbobj>
```

**表类型**(`ddic/tabletypes`;数据元素的标准表)—— `rowType` 和 `primaryKey` 子元素全必填(`builtInType`、`kind`、…):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<ttyp:tableType xmlns:ttyp="http://www.sap.com/dictionary/tabletype" xmlns:adtcore="http://www.sap.com/adt/core"
  adtcore:description="my table type" adtcore:name="ZMY_TT" adtcore:type="TTYP/DA">
  <adtcore:packageRef adtcore:name="$TMP"/>
  <ttyp:rowType>
    <ttyp:typeKind>dataElement</ttyp:typeKind><ttyp:typeName>ZMY_ELEM</ttyp:typeName>
    <ttyp:builtInType><ttyp:dataType>CHAR</ttyp:dataType><ttyp:length>000010</ttyp:length><ttyp:decimals>000000</ttyp:decimals></ttyp:builtInType>
    <ttyp:rangeType/>
  </ttyp:rowType>
  <ttyp:initialRowCount>00000</ttyp:initialRowCount>
  <ttyp:accessType>standard</ttyp:accessType>
  <ttyp:primaryKey ttyp:isVisible="true" ttyp:isEditable="true"><ttyp:definition>standard</ttyp:definition><ttyp:kind>nonUnique</ttyp:kind><ttyp:components ttyp:isVisible="false"/><ttyp:alias/></ttyp:primaryKey>
  <ttyp:secondaryKeys ttyp:isVisible="true" ttyp:isEditable="true"><ttyp:allowed>notSpecified</ttyp:allowed></ttyp:secondaryKeys>
</ttyp:tableType>
```

技巧:

- 被拒文档会精确点名缺什么("System expected the element '…'")—— 补上重试;两三轮收敛。
- 改已有对象:`GET` 文档,改 XML,`PUT` 回(同 tabl/stru 的 etag 约定)。
- 学任何东西的完整形态:`GET /api/adt/ddic/<collection>/<existing-name>` 从活对象抄(如 `domains/char10`、`dataelements/mtext_d`、`tabletypes/string_table`)。
- **经典 SE11 视图没有可用路径**:`RPY_VIEW_INSERT` 弹对话框(background-unsafe),ADT `ddic/views` 只给**外部 HANA 视图**。改用 CDS view entity(`POST /api/objects/cds/{name}/create`)—— 现代替代品,完全支持。
- 其他 DDIC 类型(域、数据元素、表类型)在当前版本是**无文本源码的结构编辑器对象**,不在 `/api/objects` 端点范围内 —— 用上面的 raw 代理配方创建。
