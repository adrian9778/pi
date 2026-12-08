# 18-chord-state-delta-remote.md

> 文档库：docs/sourceReader/ · 第 18 篇（共 21 篇计划，形态 A 四层，P1-chord 第 7 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之十一——chord 的 state（11 文件）/ delta（7 文件）/ remote（11 文件）
> 关联：12 篇总览；本篇深潜 design.md §5（state）、§7（delta）、§10（remote）。

## Why：state/delta/remote 是响应式三件套

host/store 之上，chord 需要「值变化」的传播机制：

- **state**：`Watchable`（可观察值）——`Source`/`Constant`/`Writable`/`Derive`/`FramedSource`/`NativeSource`/`FollowedSource`/`Batch`。
- **delta**：**不可变增量追踪**——`track`/`Tracker`/`Change`/`Op`/`apply`/`encoder`/`decoder`/`diffRevisions`/`PendingOps`/`JsonRevisionValidator`。纯 JSON 修订追踪与操作（tuple 形态：`r`/`s`/`d`/`a`/`t`/`p`/`m`）。
- **remote**：**远程对象**——`Hold`（保持）/`RemoteObject`（目标）/`ProviderSide`/`ConsumerSide`/`RelayedCall`/`RelayedHold`/`HostLink`/`Path`/`Replica`/`CallWindow`/`Bindings`。

一句话：state 回答「值怎么被观察」，delta 回答「变更怎么被追踪/应用/编码」，remote 回答「跨 host 的对象怎么被保持/镜像」。

## What：公开面

### state（11 文件 / 1635 行）

`packages/chord/src/state/index.ts` 导出：`Watchable`（自 `../watch.ts`）、`mapShared`、`NativeObservation`、`NativeObserver`、`constant`、`Writable`。`packages/chord/src/state/internal.ts`（层内部）导出：`Batch`/`Derive`/`FirstOutcomes`/`followValue`/`FramedSource`/`FollowedSource`/`NativeSource`/`Constant`/`Dependent`/`Source`/`WritableSource`/`WritableOwner` 等。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `watchable.ts`（325） | `Watchable`（来自 `../watch.ts`）、`Source`、`Constant`、`Dependent`、`Subscriber`、`WatchStart`、`NONE_START`、`handedOut`、`valueless`、`openWhenValued`、`notReady` | 可观察值基类 |
| `native-source.ts`（300） | `NativeSource`、`FollowedSource`、`NativeObserver`、`NativeObservation`、`NativeStart` | 原生可观察源 |
| `derive.ts`（264） | `Derive`、`mapShared`、`DeriveInput`、`DeriveSource` | 派生值 |
| `framed.ts`（260） | `FramedSource`、`Demand`、`FramedOwner` | 分帧源 |
| `batch.ts`（193） | `Batch`、`Delivered`、`BatchError` | 批处理 |
| `dependents.ts`（93） | `Dependents` | 依赖者集 |
| `writable.ts`（78） | `Writable`、`WritableSource`、`WritableOwner` | 可写值 |
| `first-outcomes.ts`（55） | `FirstOutcomes` | 首次结果 |
| `follow.ts`（32） | `followValue` | 跟随值 |

### delta（7 文件 / 4022 行）

`packages/chord/src/delta/index.ts` 是**真实模块**（非 re-export 桶）：`Seg`/`Path`/`NonEmptyPath`/`PathRef`/`Op`/`WireOp`、`isReplace`/`isBase`/`opAt`/`overlap`/`ownedSlice`/`assertValidOp`/`assertValidWireOp`/`assertSafePath`/`apply`/`applyImmutable`/`applyImmutableBatches`/`encoder`/`decoder`/`PathError`/`UnsafePathError`/`RESERVED_SEGMENTS`、`diffRevisions`、`Draft`、`appendText`/`Change`/`Prepared`/`StringKeys`/`Tracker`/`track`、`PendingOps`/`PendingTake`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `tracker.ts`（2319） | `track`、`Tracker`、`Change`、`Prepared`、`StringKeys`、`appendText`、`Draft` | 追踪器 |
| `diff.ts`（558） | `diffRevisions` | 差异计算 |
| `pending.ts`（173） | `PendingOps`、`PendingTake`、`MAX_PENDING_OPS=10000` | 待处理 ops |
| `revision-validator.ts`（75） | `JsonRevisionValidator` | 修订校验 |
| `apply-immutable-trusted.ts`（125） | `applyImmutableTrusted` | 不可变应用 |
| `draft.ts`（10） | `Draft` | 草稿 |

### remote（11 文件 / 5181 行）

`packages/chord/src/remote/internal.ts` 导出：`HoldRequest`、`HostLink`、`LinkRole`、`Path`、`PathEvent`、`PathGate`、`Upstream`、`ProviderSide`、`RemoteObject`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `hold.ts`（1174） | `Hold`、`HoldRequest`、`actingFor` | 保持 |
| `remote-object.ts`（1153） | `RemoteObject`、`FreshIndex`、`freshIndex` | 远程对象 |
| `provider.ts`（961） | `ProviderSide` | 提供方 |
| `consumer.ts`（593） | `ConsumerSide` | 消费方 |
| `relay.ts`（436） | `RelayedCall`、`RelayedHold`、`endAll`、`relayEnded` | 中继 |
| `host-link.ts`（256） | `HostLink`、`LinkRole` | host link |
| `path.ts`（241） | `Path`、`PathEvent`、`PathGate`、`Upstream` | 路径 |
| `replica.ts`（228） | `Replica`、`MemberSnapshot`、`NO_SNAPSHOT` | 副本 |
| `calls.ts`（84） | `CallWindow`、`QueuedCall` | 调用窗口 |
| `bindings.ts`（47） | `Bindings` | 绑定 |

## How：关键机制拆解

### ① state 的 Watchable（state/watchable.ts）

`Watchable` 接口（来自 `../watch.ts`）：`current`/`subscribe`/`kind`。`Source` 抽象类（watchable.ts:74）实现 `Watchable<JsonValue>`。`Constant`（`constant()` 工厂）、`Dependent`（61）、`Subscriber`（16）、`WatchStart`（37，`{kind:"none"}`/`{kind:"started",...}`）、`NONE_START`（46）、`handedOut`（52）。

### ② 原生源与跟随（state/native-source.ts）

`NativeSource` 抽象类（45）实现 `NativeWatchable`；`FollowedSource`（119）扩展 `NativeSource`。`NativeObserver`（22）/`NativeObservation`（30，`{value, detach()}`）/`NativeStart`（36）。

### ③ 派生（state/derive.ts）

`Derive` 类（48）扩展 `Source` 实现 `Dependent`——由多个输入派生一个值。`mapShared(f)`（251）——把 `readonly E[]` 映射为 `R[]`（共享派生）。`DeriveSource`（12）/`DeriveInput`（15）。

### ④ 分帧与批（state/framed.ts / batch.ts）

`FramedSource` 抽象类（framed.ts:49）——按帧发送；`Demand`（23）/`FramedOwner`（13）。`Batch` 类（batch.ts:23）——批处理投递；`Delivered`（17）/`BatchError`（12）。

### ⑤ delta 的 Op 形态（delta/index.ts）

`Op`：`["r", v]`（替换根）/`["s", path, v]`/`["d", path]`/`["a", path, str]`（追加字符串）/`["t", path, n]`（截断）/`["p", path, i, r, items]`（splice）/`["m", path, perm]`（重排）。`WireOp` 增加两种压缩：`["#", id, path]`（路径二次使用定义 id）与数字 `PathRef`、短元组（复用上一 op 路径）。`isReplace`/`isBase`（`ops[0]==="r"`）。`overlap(a,b,scan)`——最长公共后缀/前缀（热循环用 indexOf + 精确相等校验）。`ownedSlice`——V8 切片防长串驻留。

### ⑥ delta 的追踪与编码（delta/tracker.ts / diff.ts / pending.ts）

`track(initial)`（tracker.ts:359）——`Tracker`（153）：`draft`/`commit`/`rollback`/`change` 等。`Change`（147）/`Prepared`（139）/`appendText`（370）。`diffRevisions(before, after)`（diff.ts:548）→ `Op[]`。`PendingOps`（pending.ts:51）/`MAX_PENDING_OPS=10000`（12）。

### ⑦ delta 的校验与应用（delta/index.ts / revision-validator.ts / apply-immutable-trusted.ts）

`assertValidOp`/`assertValidWireOp`——校验 decoded/wire op 形态（`r` 只替换整值；`s`/`d`/`a`/`t` 不能指向根）。`assertSafePath`——拒绝 `__proto__`/`constructor`/`prototype`（`RESERVED_SEGMENTS`）。`apply(target, ops)`（可变）/`applyImmutable`/`applyImmutableBatches`（不可变，`WeakSet` owned 防重复拷贝）。`JsonRevisionValidator`（revision-validator.ts:8）/`applyImmutableTrusted`（apply-immutable-trusted.ts:15）。

### ⑧ delta 的 codec（delta/index.ts）

`encoder()`——intern 二次使用（`#`），arity 省略限定批内，base 批清字典。`decoder()`——校验 wire op，`short` 由 arity 判定（`d` 1 元、`p` 4 元、其余 2 元）。`PathError`（不可解析路径）/`UnsafePathError`（不安全段）。

### ⑨ remote 的 Hold（remote/hold.ts）

`Hold` 类（hold.ts:169）实现 `Holder`/`UnboundRequest`——保持远程对象。`HoldRequest`（78）。`actingFor`（1172）——从 `Caller` 取 `{principal, incarnation}`。

### ⑩ remote 的对象/两侧/中继（remote/remote-object.ts / provider.ts / consumer.ts / relay.ts）

`RemoteObject` 类（remote-object.ts:194）实现 `Target`；`FreshIndex`（120）/`freshIndex`（126）。`ProviderSide` 类（provider.ts:93）实现 `EventSender`。`ConsumerSide` 类（consumer.ts:129）。`RelayedCall` 类（relay.ts:45）/`RelayedHold`（112）/`endAll`（101）/`relayEnded`（418）。

### ⑪ remote 的 link/路径/副本（remote/host-link.ts / path.ts / replica.ts / calls.ts / bindings.ts）

`HostLink` 类（host-link.ts:52）实现 `ChannelHandler`；`LinkRole="parent"|"child"|"route"`（33）。`Path` 类（path.ts:52）/`PathEvent`（18）/`PathGate`（27）/`Upstream`（12，`RemoteObject|RelayedHold`）。`Replica` 类（replica.ts:40）扩展 `Source`；`MemberSnapshot`（24）/`NO_SNAPSHOT`（30）。`CallWindow` 类（calls.ts:13）/`QueuedCall`（6）。`Bindings` 类（bindings.ts:9）。

## 重新实现检查清单（必须保持的客观行为）

1. `Op` 七种 tuple 形态：`r`（替换根，唯一可替换整值）/`s`/`d`/`a`/`t`/`p`/`m`；`s`/`d`/`a`/`t` 不能指向根。
2. `WireOp` 两种压缩：`["#", id, path]`（二次使用定义）与数字 `PathRef`、短元组（arity 消歧：`d` 1 元、`p` 4 元、其余 2 元）。
3. `encoder()` 只在路径**二次使用**时定义 id（首次 inline）；base 批（`r` 开头）清字典。
4. `RESERVED_SEGMENTS={"__proto__","constructor","prototype"}`；`assertSafePath` 拒绝这些段。
5. `apply` 用 `Object.defineProperty`（防原型链 setter 触发）；`applyImmutable`/`applyImmutableBatches` 用 `WeakSet` 防重复拷贝。
6. `MAX_PENDING_OPS=10000`；`PendingOps` 提供 `{kind:"ops", ops}`/`{kind:"replace"}` 两种 take。
7. `diffRevisions(before, after)` 返回 `Op[]`（增量差异）。
8. `State`：`Watchable`（来自 `../watch.ts`）是基接口；`Source`/`Constant`/`Writable`/`Derive`/`FramedSource`/`NativeSource`/`FollowedSource` 实现它。
9. `remote`：`Hold` 实现 `Holder`/`UnboundRequest`；`RemoteObject` 实现 `Target`；`HostLink` 实现 `ChannelHandler`；`LinkRole` 三值（parent/child/route）。
10. `Replica`/`ProviderSide`/`ConsumerSide`/`RelayedCall`/`RelayedHold` 是 remote 的镜像/两侧/中继构件。

## Source References

- `packages/chord/src/state/index.ts` · （re-export 桶：`Watchable` 自 `../watch.ts`，`mapShared` 自 `derive.ts`，`constant` 自 `watchable.ts`，`NativeObservation`/`NativeObserver` 自 `native-source.ts`，`Writable` 自 `writable.ts`——verify 不能穿桶，故真身锚点见下）
- `packages/chord/src/state/watchable.ts` · `Subscriber`+0、`WatchStart`+0、`NONE_START`+0、`handedOut`+0、`Dependent`+0、`Source`+0、`Constant`+0、`valueless`+0、`openWhenValued`+0、`notReady`+0
- `packages/chord/src/state/native-source.ts` · `NativeObserver`+0、`NativeObservation`+0、`NativeStart`+0、`NativeSource`+0、`FollowedSource`+0
- `packages/chord/src/state/derive.ts` · `DeriveSource`+0、`DeriveInput`+0、`Derive`+0、`mapShared`+0
- `packages/chord/src/state/framed.ts` · `FramedOwner`+0、`Demand`+0、`FramedSource`+0
- `packages/chord/src/state/batch.ts` · `BatchError`+0、`Delivered`+0、`Batch`+0
- `packages/chord/src/state/dependents.ts` · `Dependents`+0
- `packages/chord/src/state/writable.ts` · `Writable`+0、`WritableOwner`+0、`WritableSource`+0
- `packages/chord/src/state/first-outcomes.ts` · `FirstOutcomes`+0
- `packages/chord/src/state/follow.ts` · `followValue`+0
- `packages/chord/src/state/internal.ts` · （re-export 桶；真身在 `batch.ts`/`derive.ts`/`first-outcomes.ts`/`follow.ts`/`framed.ts`/`native-source.ts`/`watchable.ts`/`writable.ts`，见上）
- `packages/chord/src/delta/index.ts` · `Seg`+0、`Path`+0、`NonEmptyPath`+0、`PathRef`+0、`Op`+0、`WireOp`+0、`isReplace`+0、`isBase`+0、`opAt`+0、`overlap`+0、`ownedSlice`+0、`RESERVED_SEGMENTS`+0、`UnsafePathError`+0、`assertValidOp`+0、`assertValidWireOp`+0、`assertSafePath`+0、`PathError`+0、`apply`+0、`applyImmutable`+0、`applyImmutableBatches`+0、`Encoder`+0、`encoder`+0、`Decoder`+0、`decoder`+0（`diffRevisions`/`Draft`/`appendText`/`Change`/`Prepared`/`StringKeys`/`Tracker`/`track` re-export 自 `diff.ts`/`tracker.ts`，`PendingOps`/`PendingTake` 自 `pending.ts`，见下）
- `packages/chord/src/delta/tracker.ts` · `StringKeys`+0、`Prepared`+0、`Change`+0、`Tracker`+0、`track`+0、`appendText`+0
- `packages/chord/src/delta/diff.ts` · `diffRevisions`+0
- `packages/chord/src/delta/pending.ts` · `PendingTake`+0、`MAX_PENDING_OPS`+0、`PendingOps`+0
- `packages/chord/src/delta/revision-validator.ts` · `JsonRevisionValidator`+0
- `packages/chord/src/delta/apply-immutable-trusted.ts` · `applyImmutableTrusted`+0
- `packages/chord/src/delta/draft.ts` · `Draft`+0
- `packages/chord/src/remote/internal.ts` · （re-export 桶：`HoldRequest`/`HostLink`/`LinkRole`/`Path`/`PathEvent`/`PathGate`/`Upstream`/`ProviderSide`/`RemoteObject` 的真身在 `hold.ts`/`host-link.ts`/`path.ts`/`provider.ts`/`remote-object.ts`，见下）
- `packages/chord/src/remote/hold.ts` · `HoldRequest`+0、`Hold`+0、`actingFor`+0
- `packages/chord/src/remote/remote-object.ts` · `FreshIndex`+0、`freshIndex`+0、`RemoteObject`+0
- `packages/chord/src/remote/provider.ts` · `ProviderSide`+0
- `packages/chord/src/remote/consumer.ts` · `ConsumerSide`+0
- `packages/chord/src/remote/relay.ts` · `RelayedCall`+0、`endAll`+0、`RelayedHold`+0、`relayEnded`+0
- `packages/chord/src/remote/host-link.ts` · `LinkRole`+0、`HostLink`+0
- `packages/chord/src/remote/path.ts` · `Upstream`+0、`PathEvent`+0、`PathGate`+0、`Path`+0
- `packages/chord/src/remote/replica.ts` · `MemberSnapshot`+0、`NO_SNAPSHOT`+0、`Replica`+0
- `packages/chord/src/remote/calls.ts` · `QueuedCall`+0、`CallWindow`+0
- `packages/chord/src/remote/bindings.ts` · `Bindings`+0
