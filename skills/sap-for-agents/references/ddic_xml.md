# ddic_xml.md — 结构化 DDIC 类型的 ADT 文档模板（实测）

域 / 数据元素 / 表类型是**结构编辑器对象、无文本源码**，`/api/objects` 管线不覆盖。做法：POST 对象文档 → 激活服务 → （无锁）DELETE。以下模板全部在 ABAP Platform 816 端到端实证（创建 → 激活 → `version="active"` → ABAP 可用 → 删除）。

```bash
# 1) 创建
curl -X POST http://127.0.0.1:3000/api/adt/ddic/domains \
  -H "Content-Type: application/*" -H "Accept: */*" -d @domain.xml

# 2) 激活（与所有对象同一个激活服务）
curl -X POST "http://127.0.0.1:3000/api/adt/activation?method=activate&preauditRequested=true" \
  -H "Content-Type: application/xml" -H "Accept: */*" \
  -d '<?xml version="1.0" encoding="UTF-8"?><adtcore:objectReferences xmlns:adtcore="http://www.sap.com/adt/core"><adtcore:objectReference adtcore:uri="/sap/bc/adt/ddic/domains/zmy_dom" adtcore:name="ZMY_DOM"/></adtcore:objectReferences>'

# 3) 删除
curl -X DELETE http://127.0.0.1:3000/api/adt/ddic/domains/zmy_dom
```

学习任何对象的完整形态：`GET /api/adt/ddic/<集合>/<已有名>`（如 `domains/char10`、`dataelements/mtext_d`、`tabletypes/string_table`），照抄活对象再改名——比猜 XML 快得多。

## 域（`ddic/domains`，CHAR(10)）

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

## 数据元素（`ddic/dataelements`，引用域）

根是 **`blue:wbobj`**（命名空间与域不同！），子元素 `dtel:dataElement`；四组字段标签（short/medium/long/heading，各需 Label + Length + MaxLength）**全部必填**：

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

## 表类型（`ddic/tabletypes`）

`rowType` 与 `primaryKey` 的子元素是全量必填（`builtInType`、`kind`…）：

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

## 要点

- 被拒的文档会**点名缺失项**（"System expected the element '…'"）——补上重试，两三轮即收敛。
- 修改已有对象：`GET` 文档 → 改 XML → `PUT` 回去（etag 约定与 tabl/stru 相同）。
- 经典 SE11 视图在此无路可走：`RPY_VIEW_INSERT` 弹窗（`DYNPRO_SEND_IN_BACKGROUND`，后台不可用），ADT 的 `ddic/views` 只管**外部 HANA 视图**。用 CDS 视图实体（`POST /api/objects/cds/{name}/create`）替代。
