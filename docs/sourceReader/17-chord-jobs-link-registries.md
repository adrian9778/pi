# 17-chord-jobs-link-registries.md

> 文档库：docs/sourceReader/ · 第 17 篇（共 21 篇计划，形态 A 四层，P1-chord 第 6 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之十——chord 的 jobs（10 文件）/ link（13 文件）/ registries（7 文件）
> 关联：12 篇总览；本篇深潜 design.md §17（registry）、§18（jobs）、§8（link）。

## Why：jobs/link/registries 是应用级三件套

核心三层（contracts/data/documents/host/store）之上，chord 提供三个**应用级构件**：

- **jobs**：声明一个可持久化、可恢复、可重跑的**作业**（`defineJob`），带 `Outcome`/`RunState`/`running`。
- **link**：把两个 host 连起来的**通道**——`Link` 接口、内存对（`memoryLinkPair`）、IPC（`ipcLink`）、WebSocket（`webSocketLink`）、编解码（`binaryCodec`/`textCodec`）、消息（`Message`）、限长（`PartLimits`）、压缩（`Compression`）。
- **registries**：**注册表 token**（`defineRegistry`）——跨插件贡献的聚合（keyed/ordered entries、`compose` 表、`RegistryValue`）。

一句话：jobs 回答「长任务怎么声明/恢复」，link 回答「两 host 怎么连」，registries 回答「多插件怎么贡献/聚合」。

## What：公开面

### jobs（10 文件 / 2553 行）

`packages/chord/src/jobs/index.ts` 导出：`defineJob`、`JobAccepts`、`JobDefinition`、`JobError`、`JobOptions`、`Outcome`、`JobCtx`、`JobHandle`、`JobImplementation`、`RunState`、`StartOptions`、`BlockedReason`、`Run`、`RunningEntry`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `definition.ts`（163） | `defineJob`、`JobDefinition`、`JobOptions`、`JobPersistence`、`JobAccepts`、`Outcome`、`JobError` | 声明作业 |
| `job.ts`（543） | `Job`、`JobContext`、`JobHandle`、`JobImplementation`、`JobCtx`、`RunState`、`StartOptions`、`CutReason` | 作业句柄与实现 |
| `run.ts`（262） | `JobRun`、`Invocation`、`Run`、`Phase`、`BlockedReason`、`AnyOutcome` | 单次运行 |
| `run-states.ts`（284） | `RunStates`、`RunStatesOwner` | 运行状态（文档槽/持久化槽） |
| `running.ts`（123） | `Running`、`RunningEntry` | 正在运行的观测 |
| `persisted.ts`（108） | `PersistedRuns`、`LoadedRecord` | 持久化运行 |
| `stored.ts`（106） | `StoredRun`、`RUN_RECORD`、`storedRun`、`outcomeOf`、`recordOf` | 存储形态 |
| `records.ts`（947） | `JobRecords`、`RecordsOwner`、`Settled`、`Staging` | 记录索引 |

### link（13 文件 / 2874 行）

`packages/chord/src/link/index.ts` 导出：`binaryCodec`、`ipcLink`、`IpcPort`、`Link`、`memoryLinkPair`、`Codec`、`Message`、`Compression`、`Inflated`、`PartLimits`、`TellingLink`、`TellingLinkEvents`、`describeMessage`、`textCodec`、`WebSocketLike`、`webSocketLink`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `link.ts`（106） | `Link`、`memoryLinkPair`、`LinkEnd` | link 接口 + 内存对 |
| `channel.ts`（308） | `Channel`、`ChannelHandler`、`LinkCloseReason` | 通道 |
| `binary.ts`（1040） | `binaryCodec` | 二进制编解码 |
| `text.ts`（434） | `textCodec`、`describeMessage` | 文本编解码 |
| `message.ts`（310） | `Message`、`NAME_LENGTH`、`CARRIER`、`CHAIN`、`RETRY_HOPS`、`CAUSE_KINDS`、`WireError` | 消息协议 |
| `part.ts`（217） | `Part`、`Inflated`、`DeflatedPart`、`Compression`、`PartLimits`、`linkLimits`、`COMPRESS_ABOVE` | 分片/限长/压缩 |
| `websocket.ts`（106） | `webSocketLink`、`WebSocketLike` | WebSocket link |
| `ipc.ts`（78） | `ipcLink`、`IpcPort` | IPC link |
| `telling.ts`（71） | `TellingLink`、`TellingLinkEvents` | 告知关闭的 link |
| `values.ts`（128） | `jsonPart`、`parsePart`、`parsePayload`、`payloadPart`、`readUtf8` | 值编解码 |
| `errors.ts`（23） | `wireError`、`errorFromWire` | 错误跨 wire |

### registries（7 文件 / 914 行）

`packages/chord/src/registries/index.ts` 导出：`keyedEntries`、`orderedEntries`、`TableItem`、`ComposeContext`、`Contribution`、`defineRegistry`、`Registry`、`RegistryAccepts`、`RegistryConflict`、`RegistryEntry`、`RegistryProvider`、`RegistryTable`、`RegistryValue`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `registry.ts`（89） | `defineRegistry`、`Registry`、`RegistryEntry`、`RegistryTable`、`RegistryConflict`、`ComposeContext`、`RegistryAccepts`、`RegistryProvider`、`Contribution` | 注册表 token |
| `record.ts`（350） | `RegistryRecord`、`RegistryError`、`checkProvider` | 注册表记录 |
| `value.ts`（251） | `RegistryValueSource`、`RegistryWaiter` | 注册表值源 |
| `contribution.ts`（149） | `RegistryContribution`、`Contributor`、`ContributionContent` | 贡献 |
| `entries.ts`（54） | `TableItem`、`keyedEntries`、`orderedEntries` | 条目聚合 |

## How：关键机制拆解

### ① 作业声明（jobs/definition.ts）

`defineJob<A,R,S>(name, options)`（definition.ts:68）——`JobOptions`（11）：`{ args, result, state?, persistence?, ... }`。`JobDefinition` 类（125）：`name`/`args`/`result`/`state`/`persistence`。`JobPersistence`（40）：`{ resume: "rerun" | "abandon" }`。`JobAccepts`（43）。`Outcome`（51）：`{ id, args, state } & (… )`。`JobError`（62）。

`defineJob` 的 `persistence.resume` 决定中断后行为：`"rerun"`（重跑）/`"abandon"`（放弃）。

### ② 作业运行（jobs/job.ts / run.ts / running.ts）

`Job` 类（job.ts:119）实现 `JobHandle<JsonValue, unknown, JsonValue|undefined>`；`JobContext`（502）扩展 `CallContext`。`JobHandle` 接口（23）：`start`/`outcome`/`running`/`cut`。`StartOptions`（44）。`JobImplementation`（50）：`{ start, ..., resume?, ... }`。`JobCtx`（58）：`Ctx<P> & { jobId } & (…)`。

`JobRun` 类（run.ts:51）/`Invocation`（164）/`Phase="pending"|"running"|"stopped"|"finishing"|"blocked"`（33）/`BlockedReason="finish_failed"|"version"`（40）。`Running` 类（running.ts:32，Source）/`RunningEntry`（16）。

### ③ 运行状态与记录（jobs/run-states.ts / records.ts / persisted.ts / stored.ts）

`RunStates` 类（run-states.ts:45）实现 `DocumentSlot`/`PersistedSlot`；`RunStatesOwner`（33）。`JobRecords` 类（records.ts:97）/`RecordsOwner`（31）/`Settled`（46）/`Staging`（76）。`PersistedRuns`（persisted.ts:20）/`LoadedRecord`（14）。`StoredRun`（stored.ts:24）/`RUN_RECORD={version:1, fingerprint:"chord.job-run.1"}`（42）/`storedRun`（55）/`outcomeOf`（90）/`recordOf`（103）。

### ④ link 接口（link/link.ts）

`Link` 接口（link.ts:4）——`send`/`close`/`on` 等。`memoryLinkPair()`（19）——一对已连通 link。`LinkEnd`（32）抽象类实现 `Link`。

### ⑤ 通道与消息（link/channel.ts / message.ts）

`Channel` 类（channel.ts:67）/`ChannelHandler`（12）/`LinkCloseReason="local"|"heartbeat"|"protocol"|"peer"`（26）。

`message.ts` 常量：`NAME_LENGTH=256`（55）、`CARRIER={keys:8, length:256}`（70）、`CHAIN=32`（85）、`RETRY_HOPS=16`（88）、`CAUSE_KINDS=["transient","broken","waiting","denied"]`（91）、`Message`（218）、`WireError`（227）。

### ⑥ 编解码（link/binary.ts / text.ts / values.ts）

`binaryCodec`（binary.ts:87）/`textCodec`（text.ts:30）/`describeMessage`（text.ts:59）。`values.ts`：`jsonPart`/`parsePart`/`parsePayload`/`payloadPart`/`readUtf8`。

### ⑦ 分片/限长/压缩（link/part.ts）

`Part`（15）/`Inflated`（18）/`DeflatedPart` 类（27）/`Compression`（42）/`PartLimits`（48）/`Limits`（56）/`linkLimits(trusted, limits)`（66）/`COMPRESS_ABOVE=16*1024`（72）。

### ⑧ WebSocket/IPC/Telling（link/websocket.ts / ipc.ts / telling.ts）

`webSocketLink(socket)`（websocket.ts:30）/`WebSocketLike`（7）。`ipcLink(port)`（ipc.ts:26）/`IpcPort`（10）。`TellingLink` 类（telling.ts:21）/`TellingLinkEvents`（9）。

### ⑨ 注册表 token（registries/registry.ts）

`defineRegistry<C,V>(name, {version})`（registry.ts:83）——`Registry<C,V>`（14）：`name`/`version`/`entry`/`compose`。`RegistryEntry`（23）/`RegistryTable`（33）/`RegistryConflict`（36）/`ComposeContext`（39）/`RegistryAccepts`（49）/`RegistryProvider`（57）/`Contribution`（68）。

### ⑩ 注册表记录/值/贡献（registries/record.ts / value.ts / contribution.ts）

`RegistryRecord` 类（record.ts:71）/`RegistryError`（15）/`checkProvider`（66）。`RegistryValueSource`（value.ts:54，extends `FollowedSource`）/`RegistryWaiter`（15）。`RegistryContribution` 类（contribution.ts:25）/`Contributor`（9）/`ContributionContent`（15）。

### ⑪ 条目聚合（registries/entries.ts）

`TableItem`（7）/`keyedEntries`（13）/`orderedEntries`（38）——把多插件的贡献聚合成表。

## 重新实现检查清单（必须保持的客观行为）

1. `defineJob` 的 `persistence.resume` 只取值 `"rerun"|"abandon"`；`RUN_RECORD={version:1, fingerprint:"chord.job-run.1"}`。
2. `JobHandle` 提供 `start`/`outcome`/`running`/`cut`；`Phase` 五值（pending/running/stopped/finishing/blocked）；`BlockedReason` 两值（finish_failed/version）。
3. `memoryLinkPair()` 返回一对已连通 `Link`；`LinkEnd` 是 `Link` 的抽象基类。
4. `Channel` 的 `LinkCloseReason` 四值（local/heartbeat/protocol/peer）。
5. 消息常量：`NAME_LENGTH=256`、`CARRIER={keys:8,length:256}`、`CHAIN=32`、`RETRY_HOPS=16`、`CAUSE_KINDS=["transient","broken","waiting","denied"]`。
6. `binaryCodec`/`textCodec` 实现 `Codec`；`describeMessage` 描述消息；`jsonPart`/`parsePart`/`payloadPart`/`readUtf8` 往返一致。
7. `linkLimits(trusted, limits)` 默认 `COMPRESS_ABOVE=16*1024`。
8. `webSocketLink`/`ipcLink`/`TellingLink` 均实现 `Link`；`TellingLinkEvents` 提供关闭告知。
9. `defineRegistry(name, {version})` 产 `Registry`（`entry`/`compose`）；`keyedEntries`/`orderedEntries` 聚合贡献表。
10. `checkProvider` 校验 provider 形状（`RegistryError`）。

## Source References

- `packages/chord/src/jobs/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/jobs/definition.ts` · `JobOptions`+0、`JobPersistence`+0、`JobAccepts`+0、`Outcome`+0、`JobError`+0、`defineJob`+0、`JobDefinition`+0
- `packages/chord/src/jobs/job.ts` · `JobHandle`+0、`StartOptions`+0、`JobImplementation`+0、`JobCtx`+0、`RunState`+0、`JobOwner`+0、`CutReason`+0、`AnyJobImplementation`+0、`Job`+0、`JobContext`+0
- `packages/chord/src/jobs/run.ts` · `Run`+0、`AnyOutcome`+0、`Phase`+0、`BlockedReason`+0、`JobRun`+0、`Invocation`+0
- `packages/chord/src/jobs/run-states.ts` · `RunStatesOwner`+0、`RunStates`+0
- `packages/chord/src/jobs/running.ts` · `RunningEntry`+0、`Running`+0
- `packages/chord/src/jobs/persisted.ts` · `LoadedRecord`+0、`PersistedRuns`+0
- `packages/chord/src/jobs/stored.ts` · `StoredJobError`+0、`StoredOutcome`+0、`StoredRun`+0、`RUN_RECORD`+0、`StoredFields`+0、`storedRun`+0、`outcomeOf`+0、`recordOf`+0
- `packages/chord/src/jobs/records.ts` · `RecordsOwner`+0、`Settled`+0、`Staging`+0、`JobRecords`+0
- `packages/chord/src/jobs/internal.ts` · （re-export 桶：`Job`/`JobRecords`/`AnyJobImplementation`/`CutReason`/`JobOwner`/`RecordsOwner`；真身在 `job.ts`/`records.ts`，见上）
- `packages/chord/src/link/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/link/link.ts` · `Link`+0、`memoryLinkPair`+0、`LinkEnd`+0
- `packages/chord/src/link/channel.ts` · `ChannelHandler`+0、`LinkCloseReason`+0、`Channel`+0
- `packages/chord/src/link/binary.ts` · `binaryCodec`+0
- `packages/chord/src/link/text.ts` · `textCodec`+0、`describeMessage`+0
- `packages/chord/src/link/message.ts` · `NAME_LENGTH`+0、`CARRIER`+0、`CHAIN`+0、`RETRY_HOPS`+0、`CAUSE_KINDS`+0、`Message`+0、`WireError`+0、`OriginMessage`+0
- `packages/chord/src/link/part.ts` · `Part`+0、`Inflated`+0、`DeflatedPart`+0、`Compression`+0、`PartLimits`+0、`Limits`+0、`linkLimits`+0、`COMPRESS_ABOVE`+0
- `packages/chord/src/link/websocket.ts` · `WebSocketLike`+0、`webSocketLink`+0
- `packages/chord/src/link/ipc.ts` · `IpcPort`+0、`ipcLink`+0
- `packages/chord/src/link/telling.ts` · `TellingLinkEvents`+0、`TellingLink`+0
- `packages/chord/src/link/values.ts` · `jsonPart`+0、`parsePart`+0、`parsePayload`+0、`payloadPart`+0、`readUtf8`+0
- `packages/chord/src/link/internal.ts` · （re-export 桶；`wireError`/`errorFromWire` 真身在 `errors.ts`，见下）
- `packages/chord/src/link/errors.ts` · `wireError`+0、`errorFromWire`+0
- `packages/chord/src/registries/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/registries/registry.ts` · `Registry`+0、`RegistryEntry`+0、`RegistryTable`+0、`RegistryConflict`+0、`ComposeContext`+0、`RegistryAccepts`+0、`RegistryProvider`+0、`Contribution`+0、`defineRegistry`+0
- `packages/chord/src/registries/record.ts` · `RegistryError`+0、`checkProvider`+0、`RegistryRecord`+0
- `packages/chord/src/registries/value.ts` · `RegistryWaiter`+0、`RegistryValueSource`+0
- `packages/chord/src/registries/contribution.ts` · `Contributor`+0、`ContributionContent`+0、`RegistryContribution`+0
- `packages/chord/src/registries/entries.ts` · `TableItem`+0、`keyedEntries`+0、`orderedEntries`+0
- `packages/chord/src/registries/internal.ts` · （re-export 桶：`RegistryContribution`/`RegistryRecord`/`RegistryValueSource`/`Contributor`/`ContributionContent`/`checkProvider`/`RegistryError`/`RegistryWaiter`；真身在 `contribution.ts`/`record.ts`/`value.ts`，见上）
