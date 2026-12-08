# 14-chord-host.md

> 文档库：docs/sourceReader/ · 第 14 篇（共 21 篇计划，形态 A 四层，P1-chord 第 3 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之七——chord 的 host（运行时核心，60 文件 / 20,841 行）
> 关联：12 篇总览；本篇深潜 design.md §2（host）与 §3（生命周期）。

## Why：host 是 chord 的运行时大脑

chord 的对象类型契约（13 篇）是「声明」，**host** 是「执行」。它负责：

- **装载**：把一组 plugin 的契约 staged、发布成类型注册表（`#types`）。
- **实例化**：按 `(Type, params)` 取得对象——`get`/`hold` 是入口，内部走 `acquire → binding.reference`。
- **生命周期**：对象从 `loading → live`，失败走 `failed`（transient 重试 / broken 不重试），结束走 `ended`。
- **跨对象连接**：`accept`/`connect` 建 link（含跨 link 路由 `route`）；`revoke` 撤销。
- **驻留与回收**：`backoff` 控制失败重试窗口；`#objects` 驻留表。
- **统一错误与遥测**：`onError`、`telemetry`、`PluginFailure`。

一句话：host 回答「这个对象实例化后怎么活、失败怎么退、被引用怎么保、怎么被关」。

## What：host 的公开面

`packages/chord/src/host/index.ts`（59 行，re-export 聚合）导出四组：

| 组 | 导出 |
|---|---|
| 入口 | `createHost`、`Host`、`HostOptions`、`GetOptions`、`HoldOptions`、`LinkOptions`、`RootOptions`、`QueriesOptions`、`ListOptions`、`LoadReport`、`ReloadedObject`、`ReloadOptions`、`ReloadReport`、`HostDeleteOptions`、`DeleteOptions` |
| 生命周期/状态 | `HostError`、`HostState`、`ActivityCounts`、`RefState`、`ReloadFate`、`Presence`、`NativeCloseReason`、`NativeOptions`、`Native`、`Position`、`PluginFailure` |
| 类型/成员 | `BuiltQuery`、`Factory`、`ListHandle`、`OrderedSourceOptions`、`QueryBuilder`、`QueryBuilders`、`Self`、`StoreSelf`、`Ctx`、`Reference`、`ReferenceState`、`followMembers`、`sortedSplices`、`sleep`、`untilAborted` |
| 面/路由 | `Facet`、`FacetHost`、`FacetSelf`、`defineFacet`、`ServeOptions`、`Admission`、`AdmitSelf`、`Admit`、`allow`、`deny`、`RouteHandle`、`RouteOptions`、`OnHandler`、`OnLiveHandler`、`OnNativeHandler`、`RoutineDeclarations`、`FollowAttach`、`FollowObserver`、`FollowOverAttach`、`OrderedValueAttach`、`OrderedValueCall`、`OrderedValueObserver`、`OrderedValueOp`、`OrderedValueOverAttach`、`PartnerRow`、`PrincipalAttributes`、`RevokedBy`、`CommitedReload`、`List` |

### 顶层文件按角色（60 文件）

- **核心类**：`host.ts`（ChordHost，2092 行）、`object.ts`（ChordObject，1984 行）、`attempt.ts`（Attempt，2508 行）、`reference.ts`（Reference，1724 行）、`admission.ts`（775）、`staging.ts`（628）。
- **list/查询**：`list.ts`、`list-window.ts`、`list-lifecycle.ts`、`list-requests.ts`、`list-ops.ts`、`ordered-list.ts`、`ordered-window.ts`、`ordered-source.ts`（755）、`ordered-member.ts`、`query-reader.ts`（554）、`query-facade.ts`、`own-query.ts`、`named-query.ts`（435）、`follow.ts`、`follow-over.ts`（445）。
- **状态/驻留**：`ref-state.ts`、`backoff.ts`、`presence.ts`、`readiness.ts`、`member-demand.ts`、`member-reads.ts`、`cached-member.ts`、`cached-table.ts`、`dependencies.ts`（207）、`reload-cycle.ts`、`route.ts`（429）、`route-admission.ts`、`destination.ts`。
- **原生/例行**：`native.ts`、`routines.ts`（504）、`adapted.ts`、`read-declarations.ts`（374）、`reference-source.ts`（523）、`reference-keys.ts`、`reference-events.ts`。
- **facet/ctx/杂**：`facet.ts`、`ctx.ts`、`host-data.ts`、`events.ts`、`unbound.ts`、`unbound-clock.ts`、`parked.ts`、`old-work.ts`、`retry-on.ts`、`backoff.ts`、`activity.ts`、`revocation.ts`、`root.ts`、`uuid.ts`、`internal.ts`。

## How：关键机制拆解

### ① 入口与选项（host.ts）

`createHost(options)`（host.ts:583）返回 `new ChordHost(options)`。`HostOptions`（host.ts:103）字段：

| 字段 | 默认 | 说明 |
|---|---|---|
| `address` | 必填 | 本 host 的地址（`Address`） |
| `principal`/`principalKey` | 必填 | 调用者身份/规范化键 |
| `telemetry` | — | 遥测句柄 |
| `principalAttributes` | — | principal 附加属性（供 admission） |
| `onError` | — | 未捕获错误回调 |
| `closeTimeout` | 30s | 关闭超时 |
| `readyTimeout` | 60s | 装载就绪超时 |
| `reloadDrainTimeout` | 5s | reload 排空超时 |
| `heartbeat` | `{ping:15s, close:30s}` | link 心跳 |
| `callWindow` | 10000 | 调用窗口 |
| `eventWindow` | 32 | 事件窗口 |
| `revokedBy` | — | 撤销来源 |
| `compression`/`store` | — | link 压缩/存储 |

`Host` 接口（host.ts:316）：`principalAttributes`、`load`、`reload`、`get`、`hold`、`accept`、`connect`、`route`、`revoke`、`references`、`registry`、`root`、`exportHostData`、`importHostData`、`deleteHostData`、`close`。

`ChordHost` 类（host.ts:599）内部字段：`batch`、`timeouts{close,ready,reload}`、`callWindow`、`eventWindow`、`events`、`oldWork`、`reloadCycles`、`backoff`、`address`、`principal`、`incarnation`（uuidv7）、`compression`、`store`、`hostData`、`telemetry`、`spanHost`、`metrics`、`#counting`、`#activity`、`#principalKey`、`#principalAttributes`、`#revocationKeys`、`#references`、`#onError`、`#types`、`#plugins`、`#reloading`、`#objects`、`#endings`、`#clock`、`#unbound`、`#publication`、`#published`、`#links`、`#parent`、`#unplaced`、`#shared`、`#routes`、`#destination`、`#relays`、`#nextOrigin`、`#routing`、`#heartbeat`、`#registries`、`#roots`、`#ticking`、`#state`（`"new"|"loading"|"loaded"|"closed"`）、`#closing`。

### ② 装载流程（load）

`load`（host.ts:714）：断言 `load` 之外（`assertOutside("load")`）、`assertOpen`、`state==="new"`、`checkPluginNames`；进入 `#load`（731）：

1. `emptyStaged()`——清空 staging。
2. `loop stagePlugin → addStaged`——逐个 plugin 装入；**同名 plugin 第二次加时拒收**（`loadedTwice`）。
3. `#types = staged.types`——类型注册表就位。
4. `batch.commit(#publish + composeServed)`——发布已服务的对象。
5. `#published=true`、`#publication.resolve()`、`reportUndeclared`、`unbound.wakeAll`。
6. `activate` hostLifetime local 对象、`await firstOutcome`、`state="loaded"`。

`reload`（808）→ `#commit(plan)`（1002）→ `#publish`——按 plan 换装载。

### ③ 实例化（get/hold）

`get(Type, params, options)`（host.ts:1123）：`acquire(Type, params, #own(), ctx, options) → binding.reference`——**先 binding 后 reference**。`hold`（1133）：`batch.assertOutside("hold")`、`#hold`。`accept`/`connect`（1145/1150）：link 建立。

### ④ 对象生命周期与失败（object.ts）

`ChordObject` 类（object.ts:314）。失败路径 `#failed`（1699）：

1. `dropKept`；`transient → backoff.failed` 否则 `backoff.delete`。
2. `state=failed`、`lastFailure=cause.error`、`attempt.seal`、`attempt.close(END)`。
3. `host.ending`、report `activation_failed`、`unbindUnfit(refusedBy)`、`notify`、`settleFirstOutcome`、`idle`；若 `wokenBy` 则 `retry`。

唤醒 `#wake`（1724）：`activating→parked`（记住 `during`）；`failed && !leaving → queueMicrotask(retry)`。`retry`（600）：`retryWalk(RETRY_HOPS)`（`RETRY_HOPS` 定义在 link/internal.ts:34）；`retryWalk`（reference.ts:260）：`{visited:Set, hosp:number}`。

### ⑤ 失败状态与重试（ref-state.ts / backoff.ts）

`RefState`（ref-state.ts:18）：`loading | live | failed{cause,retryAt} | ended{error}`；常量 `LOADING`/`LIVE`；`ReferenceState` 类（40）继承 `NativeSource`。

- `failed.transient`：`retryAt=backoff.until`（可自动重试）。
- `failed.broken`：不自动重试。
- `failed.waiting`：由事件唤醒。

`Backoff`（backoff.ts）：`FIRST_DELAY=1000`、`MAX_DELAY=60000`、`nextDelay(prev)=prev ? min(prev*2,60000) : 1000`。方法：`failed(identity)`（记窗口）/`waiting(identity)`/`until(identity)`/`skip(identity)`（`ref.retry`）/`ended(identity)`/`delete(identity)`/`clear()`。

### ⑥ Self 面（attempt.ts）

`Self` 接口（attempt.ts:146）：`document`/`derive`/`get`/`registry`/`writable`/`events`/`open`/`tx`/`follow`（2 重载）/`liveQuery`/`list`（3）/`job`/`ordered`/`count`。`StoreSelf`（365）增加：`document(persisted)`/`table`/`query`/`queries`/`cache`（2）/`subscribeCommit`/`contribute`。`Factory`（442）：`local(attempt)→Implementation`、`remote(attempt,principal,admitted?)→members`。`Attempt` 类（603）；`notLive`（529）。`Activated`（523）、`PinnedKey`（433）。

### ⑦ 准入（admission.ts）

`Admission`（47）/`AdmitSelf`（55）/`Admit`（62）/`Allowed`（72）/`AdmittedValue`（79）/`Denied`（82）/`Verdict`（89）/`DecisionOwner`（92）/`allow`（116）/`deny`（124）/`Decision` 类（143）/`refuseAdmittedJob`（754）/`revoked`（766）。**准入决策发生在 link 建立时**：远端类型是否被允许接入，由 `AcceptsTable`（13 篇）驱动。

### ⑧ 面（facet.ts）

`FacetHost`（18）/`ServeArguments`（44）/`ServeOptions`（49）/`FacetSelf`（75）/`ServedEntry`（84）/`FacetContribution`（98）/`Facet`（107）/`defineFacet`（114）/`setUp`（122）。**facet 把一组对象能力聚合成服务面**，由 host 组装。

### ⑨ 原生与例行（native.ts / routines.ts）

`NativeCloseReason`（11）/`Native`（14）/`NativeOptions`（20）/`CloseFailed`（26）/`NativeSlot`（45）/`NativeHandle` 类（59）/`within`（170）/`drained`（183）。`RoutineOwner`（31）/`OnHandler`（50）/`WatchValueCall`（53）/`NativeWatchValueCall`（56）/`OnNativeHandler`（59）/`OnLiveHandler`（62）/`RoutineDeclarations`（65）/`Routines` 类（115）。

### ⑩ 上下文（ctx.ts）

`Ctx`（16）/`Caller`（36）/`CallContext`（42）/`SpanCtx`（170）/`withLinkedAbortSignal`（237）。**ctx 贯穿一次调用**（span/abort 信号），跨 link 传递。

### ⑪ staging（staging.ts）

`PluginFacet`（54）/`StagedRegistry`（57）/`StagedPlugin`（64）/`Staged`（75）/`StagingHost`（82）/`isPluginName`（97）/`checkPluginNames`（108）/`emptyStaged`（113）/`stagePlugin`（122）/`addStaged`（140）/`Recorded`（229）/`Request`（239）/`recordFactory`（257）。**staging 是装载前的暂存**：plugin 先 staged 后 addStaged，重复名拒收。

## 重新实现检查清单（必须保持的客观行为）

1. `createHost` 返回 `ChordHost`；`HostOptions` 字段默认值（closeTimeout=30s、readyTimeout=60s、reloadDrainTimeout=5s、heartbeat={ping:15s,close:30s}、callWindow=10000、eventWindow=32）必须与实测一致。
2. `load` 只在 `state==="new"` 时执行；同名 plugin 第二次 staged 拒收（`loadedTwice`）。
3. `get` 走 `acquire → binding.reference`（先 binding 后 reference）；`hold` 在 `batch.assertOutside("hold")` 之外。
4. 失败分类：`transient`（自动重试，`retryAt=backoff.until`）/`broken`（不自动重试）/`waiting`（事件唤醒）。
5. `Backoff` 首窗 1000ms、倍增至 60000ms 封顶；`skip`（`ref.retry`）清窗。
6. `Self` 面提供 `document/derive/get/registry/writable/events/open/tx/follow/liveQuery/list/job/ordered/count`；`StoreSelf` 加 `table/query/queries/cache/subscribeCommit/contribute`。
7. 准入决策在 link 建立时发生（`Admission`/`allow`/`deny`），由 `AcceptsTable` 驱动。
8. `ctx` 贯穿一次调用（span/abort 信号），跨 link 传递。
9. 关停顺序（`#close`）：先关 link（child/route/parent），再 `roots.close`、`unbound.close`、`backoff.clear`，然后对象逆序 `stop`、`endings` 等待、`unbindSets`、`types.clear`、`plugins.clear`、`registries.close`、`store.detach`；native 关闭抛错则聚合 `AggregateError`。

## Source References

- `packages/chord/src/host/host.ts` · `HostOptions`+0、`Host`+0、`createHost`+0、`ChordHost`+0、`Serving`+0（`index.ts` 是 re-export 桶，其符号真身在对应子文件，故锚点直接指向子文件）
- `packages/chord/src/host/object.ts` · `LocalContract`+0、`RemoteContract`+0、`Served`+0、`ServedAdmission`+0、`Holder`+0、`Removal`+0、`ReloadFate`+0、`ChordObject`+0
- `packages/chord/src/host/attempt.ts` · `OrderedSourceOptions`+0、`ListHandle`+0、`WholeList`+0、`BuiltQuery`+0、`QueryBuilder`+0、`QueryBuilders`+0、`PinnedKey`+0、`AttemptTrace`+0、`Activated`+0、`Self`+0、`StoreSelf`+0、`Factory`+0、`Attempt`+0、`notLive`+0
- `packages/chord/src/host/reference.ts` · `Reference`+0、`Target`+0、`followMembers`+0、`Binding`+0、`resolveKeyed`+0、`resolveWatchable`+0、`retryWalk`+0
- `packages/chord/src/host/ref-state.ts` · `RefState`+0、`LOADING`+0、`LIVE`+0、`ReferenceState`+0
- `packages/chord/src/host/backoff.ts` · `Backoff`+0、`FIRST_DELAY`+0、`MAX_DELAY`+0、`nextDelay`+0
- `packages/chord/src/host/admission.ts` · `Admission`+0、`AdmitSelf`+0、`Admit`+0、`Allowed`+0、`AdmittedValue`+0、`Denied`+0、`Verdict`+0、`DecisionOwner`+0、`allow`+0、`deny`+0、`Decision`+0、`refuseAdmittedJob`+0、`revoked`+0
- `packages/chord/src/host/facet.ts` · `FacetHost`+0、`ServeArguments`+0、`ServeOptions`+0、`FacetSelf`+0、`ServedEntry`+0、`FacetContribution`+0、`Facet`+0、`defineFacet`+0、`setUp`+0
- `packages/chord/src/host/native.ts` · `NativeCloseReason`+0、`Native`+0、`NativeOptions`+0、`CloseFailed`+0、`NativeSlot`+0、`NativeHandle`+0、`within`+0、`drained`+0
- `packages/chord/src/host/ctx.ts` · `Ctx`+0、`Caller`+0、`CallContext`+0、`SpanCtx`+0、`withLinkedAbortSignal`+0
- `packages/chord/src/host/routines.ts` · `RoutineOwner`+0、`OnHandler`+0、`WatchValueCall`+0、`NativeWatchValueCall`+0、`OnNativeHandler`+0、`OnLiveHandler`+0、`RoutineDeclarations`+0、`Routines`+0
- `packages/chord/src/host/staging.ts` · `PluginFacet`+0、`StagedRegistry`+0、`StagedPlugin`+0、`Staged`+0、`StagingHost`+0、`isPluginName`+0、`checkPluginNames`+0、`emptyStaged`+0、`stagePlugin`+0、`addStaged`+0、`Recorded`+0、`Request`+0、`recordFactory`+0
- `packages/chord/src/host/list.ts` · `List`+0
- `packages/chord/src/host/ordered-list.ts` · `OrderedList`+0
- `packages/chord/src/host/query-reader.ts` · `Reader`+0、`GivenQuery`+0、`IN_GAP`+0（`QueryReader` 是旧名，实际类为 `Reader`）
- `packages/chord/src/host/query-facade.ts` · `QueryFacade`+0
- `packages/chord/src/host/named-query.ts` · `NamedQueryHandle`+0、`OwnQuery`+0（`NamedQuery` 是旧名）
- `packages/chord/src/host/follow.ts` · `FollowSource`+0（`Follow` 是旧名）
- `packages/chord/src/host/follow-over.ts` · `FollowOver`+0
- `packages/chord/src/host/route.ts` · `Route`+0
- `packages/chord/src/host/destination.ts` · `Destination`+0
- `packages/chord/src/host/host-data.ts` · `HostDataGate`+0、`importInto`+0、`deleteFrom`+0（`HostData` 是旧名）
- `packages/chord/src/host/presence.ts` · `Presence`+0
- `packages/chord/src/host/readiness.ts` · `Readiness`+0
- `packages/chord/src/host/activity.ts` · `Activity`+0
- `packages/chord/src/host/uuid.ts` · `uuidv7`+0
- `packages/chord/src/host/retry-on.ts` · `RetryWakes`+0、`retrySource`+0（`RetryOn` 是旧名）
- `packages/chord/src/host/revocation.ts` · `RevocationKeys`+0（`Revocation` 是旧名）
- `packages/chord/src/host/root.ts` · `RootScopes`+0、`RootOptions`+0（`Root` 是旧名）
- `packages/chord/src/host/unbound.ts` · `UnboundIndex`+0（`Unbound` 是旧名）
- `packages/chord/src/host/internal.ts` · （本文件是内部重导出桶；`asRemoteOldWork` 真身在 `old-work.ts`，见下；`revoked`/`nextDelay` 真身在 `admission.ts`/`backoff.ts`，已另列锚点）
- `packages/chord/src/host/old-work.ts` · `asRemoteOldWork`+0
