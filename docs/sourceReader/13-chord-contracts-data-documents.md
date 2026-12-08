# 13-chord-contracts-data-documents.md

> 文档库：docs/sourceReader/ · 第 13 篇（共 21 篇计划，形态 A 四层，P1-chord 第 2 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之六——chord 的契约（contracts）、数据（data）、文档（documents）三层
> 关联：12 篇总览；本篇深潜 design.md §2/§5/§9 的契约、数据、文档。§2 概念表「object type / document / keyed」在本篇展开。

## Why：为什么契约/数据/文档是三块独立层

chord 把「**类型契约**」「**运行时数据**」「**持久文档**」分成三层，因为三者的生命周期和校验职责不同：

- **contracts**：定义「一个对象类型长什么样」——名字、参数、成员（状态/方法/事件/查询）、版本。这是**声明期**的，是运行时值（JSON Schema），被 `local`/`remote` 构建，被 `declare()` 校验，被 `fingerprint` 哈希。**契约定版后不可变**，跨进程靠它对齐。
- **data**：定义「一次调用/一次数据交换的形态」——principal、参数、错误、JSON 表示。这是**运行期**的，每个值都要能校验、能跨 link 编码。
- **documents**：定义「对象拥有的命名 JSON 值」——`defineDocument`、`Tx`（事务）、`Keyed`（按 key 的文档族）、持久化（`Persistence`/`storedAfter`）。这是**数据层**，事务是其写入单元。

一句话：contracts 回答「这类型是什么」，data 回答「这次传值合不合法」，documents 回答「这份数据怎么原子地写」。

## What：三个子目录的公开面

### contracts（19 文件）——契约构建器

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `declare.ts` | `local`/`remote` | 构建 object type 契约（kind=local/remote） |
| `contract.ts` | `Contract`/`ContractShape`/`CurrentMembers`/`CurrentTicks`/`ShapeOf` | 契约句柄与形状 |
| `host-kind.ts` | `hostKind`/`HostKind`/`Address`/`KindShape`/`ParamsOfKind` | host kind 与地址类型 |
| `schema.ts` | `str`/`num`/`bool`/`lit`/`obj`/`arr`/`map`/`union`/`oneOf`/`opt`/`unknown`/`bytes`/`method`/`event`/`keyed`/`queries`/`listOf`/`whileFollowed`/`Followed`/`Brand`/`Defaulted` + `Schema`/`Static` | 成员 schema 构建器（pi-schema 的薄封装） |
| `evolve.ts` | `evolve`/`MembersShape`/`TicksShape`/`Change` | 契约演进（版本化增量改） |
| `fingerprint.ts` | `schemaFingerprint` | 契约指纹（hash64，忽略 description/title） |
| `ordered.ts` | `ordered`/`OrderedMember`/`OrderedOptions` | 有序 member（全序、list 读） |
| `cached.ts` | `cached`/`cachedFacts`/`CachedMember`/`CachedFact`/`CachedFacts` | 缓存 member（commit step 读） |
| `cache-forms.ts` | `byEq`/`byPrefix`/`ByEq`/`ByPrefix`/`CacheValue`/`IndexForm`/`IndexValues`/`IndexWhere`/`IndexOptions`/`OrderedForm`/`PrefixOptions` | 缓存索引形式（等值/前缀/有序） |
| `ticks.ts` | `ticksOf`/`tickMapping`/`TickDeclaration` | 时间 tick（`self.ticks`） |
| `images.ts` | `TickImages` | 图片 tick |
| `schema.ts` | `keyed`/`KeyedMember`（schema.ts:209/248，非独立文件） | keyed member（按 key 的文档族） |
| `accepts.ts` | `AcceptsTable`/`accepts` | 远程类型接受表（admission 决策） |
| `cached.ts` 等 | 见上 | — |

### data（9 文件）——运行时值

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `principal.ts` | `Principal`/`principalKey`/`principalJson`/`canonicalJson`/`canonicalJsonOnly`/`samePrincipal` | 调用者身份 + 规范化键 |
| `args.ts` | `bindProvider`/`checkArgs`/`Provider`/`Value`/`CheckedArgs` | 参数绑定与校验 |
| `params.ts` | `checkParams`/`identityKey`/`checkAddress` | 契约参数校验 + 身份键 |
| `errors.ts` | `ChordError`/`isChordError`/`PluginError`/`invalid`/`forbidden`/`chordErrorFromJson`/`PROTOCOL_VERSION=5` | 统一错误 + wire 协议版本 |
| `failure.ts` | `broken`/`openFailure`/`waitingFor`/`sameCause` | 失败原因（断连模型） |
| `validator.ts` | `validatorFor`/`check` | 值校验 |
| `plain-json.ts` | `sameJson` | JSON 深度比较 |

### documents（13 文件）——文档与事务

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `definition.ts` | `defineDocument`/`JsonObject`/`KeyedBy`/`CommitPersistence`/`DocumentDefinition` | 文档定义（schema/version/initial/migrate/keyed/persist/checkpointWhen） |
| `transaction.ts` | `Tx`（接口）/`Transaction`（类） | 事务：draft/retire/start/get/page/rows/put/update/delete |
| `documents.ts` | `Documents`/`DocumentsOwner`/`TransactionCancelled` | 文档集合宿主 |
| `persistence.ts` | `Persistence`/`checkReadable`/`storedAfter`/`Stored`/`FoundDocument`/`Loaded`/`DocumentChange`/`Held`/`StoredChange` | 持久化判定（storedAfter 门槛） |
| `residency.ts` | `Resident`/`RETENTION_MS`/`Residency` | 驻留（对象生命周期保持） |
| `slot.ts` | `SlotDefinition`/`SingletonSlot`/`AnyDefinition` | 槽（document 在对象里的挂载位） |
| `keyed-slot.ts` | `KeyedSlot`/`KeySource`/`Access`/`ChangedDocument` | keyed 槽 |
| `handles.ts` | `HandleOf`/`KeyedHandle`/`SingletonHandle`/`Singleton`/`Keyed` | 文档句柄类型 |
| `fence.ts` | `SealToken` | 密封令牌 |
| `line.ts` | `Line` | 行 |
| `address-source.ts` | `AddressSource` | 地址源 |

## How：关键机制拆解

### ① 契约构建（declare.ts）

`local(type, shape)`（declare.ts:331）流程：
1. `checkName(type)`——名字非空、无冲突。
2. `checkKeys(["version","params","members"])`——shape 只能有这三个键（local 无 hostAddress/admission）。
3. 把 `members` 按键名拆成：state（schema）、methods（`method`）、keyed（`keyed`）、events（`event`）、queries（`queries`）、ordered（`ordered`）、cached（`cached`）映射，并收集 `followed` 集合（`whileFollowed` 成员依赖的 source）。
4. `base = { kind: "local", hostAddress: undefined, admission: undefined }`。
5. 返回 `declare({ ...base, name, params, version, members })`。

`remote(type, shape)`（declare.ts:173）流程：
1. 同 `checkName`。
2. `checkKeys(["version","params","hostAddress","admission","state","methods","events","ticks"])`——remote 多了 hostAddress/admission/ticks。
3. `hostAddress` 必须是函数（`(params) => Address`），且**不参与指纹**（hostAddress 是运行期路由，不是契约形状）。
4. `admission` 经 `admissionData` 读取（可为 undefined）。
5. `ticks` 经 `readTick` 映射（`tickMapping`）。
6. `hostAddress` 在运行时**不做校验**（它是路由函数，契约期只验存在性）。

### ② 契约形状与指纹

- `ContractShape`（contract.ts:22）= `{ kind, name, params, history, admission? }`——`Contract` 句柄是 branded handle（`{kind,name,version,fingerprint,~shape}`），`~shape` 是私有形状引用。
- `schemaFingerprint`（fingerprint.ts:66）：把 schema 归一化（去 description/title）后 hash64——**同一契约在两进程必须得到同一指纹**，否则跨 link 对不上。
- `evolve`（evolve.ts:297）：改 `MembersShape`/`TicksShape`/`Change`——用于版本迁移（老契约 → 新契约的增量改），不改指纹历史。

### ③ 数据层（data/）

- `principalKey(p)`（principal.ts）：把 `Principal` 规范化为可比较的字符串键（`canonicalJson` 排序字段）；`samePrincipal` 判断两个 principal 是否同一调用者。
- `checkArgs`（args.ts）：参数绑定——`bindProvider` 把 provider 绑到契约，`checkArgs` 校验调用参数是否符合契约 schema；返回值 `CheckedArgs` 携带校验后的参数。
- `checkParams`/`identityKey`（params.ts）：契约参数校验；`identityKey` 从 params 构造对象身份键（**同 params 同 key**）。
- `ChordError`/`isChordError`（errors.ts）：统一错误类型；`PROTOCOL_VERSION = 5` 是 wire 协议版本（跨进程握手用）；`chordErrorFromJson` 反序列化远端错误。

### ④ 文档定义（documents/definition.ts）

`defineDocument(name, options)`（definition.ts:61-73）流程：
1. `checkName(name)`。
2. options = `{ schema, version, initial, migrate, keyed, persist, checkpointWhen }`。
3. **`keyed` 必须已声明的 hostKind**（`keyed` 字段是 `(kindParams) => KindShape`，经 `kindParams` 校验）；非 keyed 是 singleton 文档。
4. `persist ?? false`——默认不持久化；`persist: "checkpoint" | true` 决定提交门槛（见 persistence）。
5. 返回 `DocumentDefinition`。

### ⑤ 事务（documents/transaction.ts）

`Tx` 接口：`draft`（开草稿）/`retire`（退役）/`start`（开始）/`get`（读单文档）/`page`（分页读）/`rows`（读多行）/`put`/`update`/`delete`（写）。

**关键纪律**（design.md §9）：`tx` 方法只在事务里 await，事务内不得再开 `self.tx`、不得调用其它对象——事务是**单对象单事务**，跨对象写靠 owner 编排。

### ⑥ 持久化判定（documents/persistence.ts）

`storedAfter` 返回一个门槛：写操作只有在「事务提交点之后」才持久化（`persist: true` = 每次提交都存；`persist: "checkpoint"` = 只在 checkpoint 提交存；`false` = 不存）。`checkReadable` 判断已存储文档是否可读。

### ⑦ 驻留（documents/residency.ts）

`Resident`/`RETENTION_MS`/`Residency`——对象驻留时间窗；对象存活多久由「reference 持有 + residency」决定，`RETENTION_MS` 是默认保留窗口。

## 重新实现检查清单（必须保持的客观行为）

1. `local`/`remote` 契约是**运行时 JSON Schema 值**，非 TS 类型；`declare()` 校验键集（local 只 `version/params/members`；remote 另有 `hostAddress/admission/ticks`）。
2. `remote` 的 `hostAddress` 是路由函数（`(params) => Address`），**不参与指纹**；admission 运行期不校验（契约期只验存在性）。
3. `schemaFingerprint` 忽略 `description`/`title`（归一化后 hash64）——跨进程契约指纹必须一致。
4. 事务纪律：`tx.*` 只在事务内 await；事务内不得再 `self.tx`、不得调用其它对象。
5. `defineDocument` 的 `keyed` 必须指向已声明 hostKind；`persist ?? false`（默认不持久化）。
6. `storedAfter` 决定持久化门槛：`true`=每次提交、`checkpoint`=仅 checkpoint、`false`=不存。
7. `principalKey`/`canonicalJson` 规范化（排序字段）——同 principal 必须同键。
8. `PROTOCOL_VERSION = 5` 是 wire 版本，跨进程握手必须一致。

## Source References

- `packages/chord/src/contracts/declare.ts` · `local`+0、`remote`+0、`REMOTE_KEYS`+0、`declare`+0
- `packages/chord/src/contracts/contract.ts` · `Contract`+0、`ContractShape`+0、`CurrentMembers`+0、`CurrentTicks`+0、`ShapeOf`+0
- `packages/chord/src/contracts/host-kind.ts` · `hostKind`+0、`HostKind`+0、`Address`+0、`KindShape`+0、`ParamsOfKind`+0
- `packages/chord/src/contracts/schema.ts` · `str`+0、`num`+0、`bool`+0、`lit`+0、`obj`+0、`arr`+0、`map`+0、`union`+0、`oneOf`+0、`unknown`+0、`bytes`+0、`method`+0、`event`+0、`keyed`+0、`queries`+0、`listOf`+0、`whileFollowed`+0、`Followed`+0、`Brand`+0、`Defaulted`+0、`Schema`+0、`Static`+0
- `packages/chord/src/contracts/schema.ts:23` · `opt`+0（re-export 自 `@earendil-works/pi-schema`，跨包重导出故 verify 不解析）
- `packages/chord/src/contracts/evolve.ts` · `evolve`+0、`editWith`+0（`MembersShape`/`TicksShape`/`Change` 定义在 history.ts，见下）
- `packages/chord/src/contracts/history.ts` · `MembersShape`+0、`Change`+0、`TicksShape`+0、`ChangesAfter`+0
- `packages/chord/src/contracts/fingerprint.ts` · `schemaFingerprint`+0
- `packages/chord/src/contracts/ordered.ts` · `ordered`+0、`OrderedMember`+0、`OrderedOptions`+0
- `packages/chord/src/contracts/cached.ts` · `cached`+0、`cachedFacts`+0、`CachedMember`+0、`CachedFact`+0、`CachedFacts`+0
- `packages/chord/src/contracts/cache-forms.ts` · `byEq`+0、`byPrefix`+0、`ByEq`+0、`ByPrefix`+0、`CacheValue`+0、`IndexForm`+0、`IndexValues`+0、`IndexWhere`+0、`IndexOptions`+0、`OrderedForm`+0、`PrefixOptions`+0
- `packages/chord/src/contracts/ticks.ts` · `DeclaredTick`+0、`VersionTicks`+0、`versionTicks`+0、`recordGiven`+0、`tickMapping`+0、`ticksOf`+0（无 `TickDeclaration`；`TickInfo` 见 `ticks.ts` 内联）
- `packages/chord/src/contracts/images.ts` · `TickImages`+0
- `packages/chord/src/contracts/accepts.ts` · `AcceptsTable`+0、`AcceptedVersion`+0、`checkAccepts`+0（无 `accepts`）
- `packages/chord/src/data/principal.ts` · `Principal`+0、`principalKey`+0、`principalJson`+0、`canonicalJson`+0、`canonicalJsonOnly`+0、`samePrincipal`+0
- `packages/chord/src/data/args.ts` · `bindProvider`+0、`checkArgs`+0、`Provider`+0、`Value`+0、`CheckedArgs`+0
- `packages/chord/src/data/params.ts` · `checkParams`+0、`identityKey`+0、`checkAddress`+0
- `packages/chord/src/data/errors.ts` · `ChordError`+0、`isChordError`+0、`PluginError`+0、`invalid`+0、`forbidden`+0、`chordErrorFromJson`+0、`PROTOCOL_VERSION`+0
- `packages/chord/src/data/failure.ts` · `broken`+0、`openFailure`+0、`waitingFor`+0、`sameCause`+0
- `packages/chord/src/data/validator.ts` · `validatorFor`+0、`check`+0
- `packages/chord/src/data/plain-json.ts` · `sameJson`+0
- `packages/chord/src/documents/definition.ts` · `defineDocument`+0、`JsonObject`+0、`KeyedBy`+0、`CommitPersistence`+0、`DocumentDefinition`+0
- `packages/chord/src/documents/transaction.ts` · `Tx`+0、`Transaction`+0
- `packages/chord/src/documents/documents.ts` · `Documents`+0、`DocumentsOwner`+0、`TransactionCancelled`+0
- `packages/chord/src/documents/persistence.ts` · `Persistence`+0、`checkReadable`+0、`storedAfter`+0、`Stored`+0、`FoundDocument`+0、`Loaded`+0、`DocumentChange`+0、`Held`+0、`StoredChange`+0
- `packages/chord/src/documents/residency.ts` · `Resident`+0、`RETENTION_MS`+0、`Residency`+0
- `packages/chord/src/documents/slot.ts` · `SlotDefinition`+0、`SingletonSlot`+0、`AnyDefinition`+0
- `packages/chord/src/documents/keyed-slot.ts` · `KeyedSlot`+0、`KeySource`+0、`Access`+0、`ChangedDocument`+0
- `packages/chord/src/documents/handles.ts` · `HandleOf`+0、`KeyedHandle`+0、`SingletonHandle`+0、`Singleton`+0、`Keyed`+0
- `packages/chord/src/documents/fence.ts` · `SealToken`+0
- `packages/chord/src/documents/line.ts` · `Line`+0
- `packages/chord/src/documents/address-source.ts` · `AddressSource`+0
