# debugger_api.md — 远程 ABAP 调试（v0.22）

经网关自有**有状态 ADT 通道**做远程调试，不需要 Eclipse。移植自 [oisee/vibing-steampunk](https://github.com/oisee/vibing-steampunk)（MIT），契约笔记见仓库 `docs/DEBUGGER-CONTRACT.zh-CN.md`。
能力开关：`GET /api/version` → `capabilities.debug`；未启用时 `503`。作用域形式 `/api/s/{system}/debug/**`（关会话仍校验 sid 归属）。

## 端点一览

| 目标 | 端点 |
|------|------|
| 设断点（无需会话；整集合替换语义） | `POST /api/debug/breakpoints` |
| 列断点 | `GET /api/debug/breakpoints` |
| 删一个 / 清全部 | `DELETE /api/debug/breakpoints/{id}` · `DELETE /api/debug/breakpoints?all=true` |
| 建会话（listen 服务端阻塞；agent 轮询） | `POST /api/debug/sessions` |
| 轮询状态 | `GET /api/debug/sessions/{sid}` |
| 调用栈 | `GET /api/debug/sessions/{sid}/stack` |
| 变量（自动下探 `@ROOT`→`@LOCALS`；`?parent=ID` 展开结构/内表；`?frame=N` 切栈帧） | `GET /api/debug/sessions/{sid}/variables` |
| **写变量**（只读系统 403） | `PUT /api/debug/sessions/{sid}/variables/{name}` |
| 步进 / 放行（`step_into`/`step_over`/`step_out`/`resume`） | `POST /api/debug/sessions/{sid}/control` |
| 关会话（detach + 摘 listener + 清断点） | `DELETE /api/debug/sessions/{sid}` |

## 完整流程

```bash
# 1) 设断点：targets[].kind = prog / class / fm(+group) / uri；name 自动小写化（URI 映射大小写敏感）
curl -X POST http://127.0.0.1:3000/api/debug/breakpoints -H "Content-Type: application/json" \
  -d '{"targets":[{"kind":"class","name":"ZCL_MINE","line":42}]}'
#    SAP 标准码断点需 body 里带 "system_debug": true（否则被接受但永不触发）
#    无语句的行进 rejected[] 并带 SAP 原因

# 2) 建会话：listen_secs 同时是 debuggee 的等待窗
curl -X POST http://127.0.0.1:3000/api/debug/sessions -H "Content-Type: application/json" \
  -d '{"listen_secs":60}'
# → 202 {"sid":"dbg-…","state":"listening"}

# 3) 等 ~1s 再触发同用户代码（listener 服务端登记需要一拍；登记前撞断点的 debuggee 会被跳过）
curl -X POST http://127.0.0.1:3000/api/abap/run -H "Content-Type: application/json" \
  -d '{"source":"out->write( |hit| )."}'      # 每次强制新会话——最理想

# 4) 轮询 → 栈 / 变量 → 改变量 → 步进 → 关会话
curl http://127.0.0.1:3000/api/debug/sessions/{sid}                 # {"state":"stopped","position":{...}}
curl http://127.0.0.1:3000/api/debug/sessions/{sid}/stack
curl 'http://127.0.0.1:3000/api/debug/sessions/{sid}/variables?frame=1&parent=…'
curl -X PUT http://127.0.0.1:3000/api/debug/sessions/{sid}/variables/LV_X \
  -H "Content-Type: application/json" -d '{"value":"99"}'
curl -X POST http://127.0.0.1:3000/api/debug/sessions/{sid}/control \
  -H "Content-Type: application/json" -d '{"action":"step_over"}'
curl -X DELETE http://127.0.0.1:3000/api/debug/sessions/{sid}
```

## 关键行为（A4H/816 实测）

- **调试器与 debuggee 分属两会话**。状态轮询纯读内存，零 SAP 往返——可以高频轮询。
- **`DELETE /api/debug/sessions/{sid}` 会结束该网关用户的全部外部调试并清掉其全部外部断点**——SAP 语义，不是可选项；它同时是清场手段（残留监听/断点用 `?all=true` 或关会话清掉）。
- **外部断点没有监听会话时直接跳过**，不会挂死触发方；停住的 debuggee 等约 `listen_secs` 后自行放行。
- **每系统至多一个会话**（调试独占工作进程）；第二个 `POST` → `409 DEBUG_SESSION_EXISTS`；闲置 30 分钟自动拆除。
- **`resume` 以 `ended:true`（debuggeeEnded）收尾**——正常终局，不是错误。
- **read_only 分级**：观察类（listen / 栈 / 变量读 / 步进）在只读系统可用；仅**变量写** `403 READ_ONLY`。
- **优雅停机会善后**：SIGTERM/排空时退出前 ~20s teardown 全部会话（detach + 摘 listener + 清断点）——否则残留 listener 会静默吞掉该用户下一个 debuggee。
- MCP 镜像：`debug_manage` + `debug_inspect`。
