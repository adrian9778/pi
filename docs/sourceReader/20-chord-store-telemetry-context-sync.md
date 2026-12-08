# 20-chord-store-telemetry-context-sync.md

> 文档库：docs/sourceReader/ · 第 20 篇（共 21 篇计划，形态 A 四层，P1-chord 第 9 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之十三——chord 的 store（59 文件/14807 行）/ telemetry（4 文件 687 行 + ingest 5 + sqlite 4）/ context（2 文件）/ sync（9 文件 1757 行）
> 关联：12 篇总览、16 篇 node、19 篇 surfaces；本篇深潜 design.md §6a（store 持久化）、§29（telemetry）、context、§26 同步。

## Why：store/telemetry/context/sync 是持久化与传输四件套

host/ 之上的**数据层**与**跨进程/跨设备层**：

- **store**：app 的**持久化存储**——`openStore`（SQLite 后端）、表（`defineTable`/`evolveTable`）、查询（`query`）、写入（`StoreWrite`）、文档（`DocumentWrite`）、缓存（`CachedTable`）、归档（`ArchivePart`/`importStore`）、outbox（`Outbox`/`OUTBOX_FORMAT`）。
- **telemetry**：**遥测**——`CHORD_TELEMETRY_SCHEMA`（§29 slice 9 的命名 span/event/metric），`createSqliteTelemetry`（SQLite 遥测存储，秒级刷写），`TelemetryRecorder`/`TelemetryBatch`（ingest），`TelemetryStore` 读。
- **context**：**不可变调用作用域**——`Context`/`ContextKey`/`createContextKey`/`withContextValue`/`withTelemetry`/`traceIn`/`withAbortSignal`/`withoutAbortSignal`/`withCancel`/`awaitWithContext`/`BACKGROUND_CONTEXT`/`TODO_CONTEXT`；`abortOrigin`（ERNDL-1190）。
- **sync**：**会话同步**——`uploadSession`/`pullSession`/`foldSession`、`FileSystemSyncRemote`/`FileSyncStateStore`、`encodeBatch`/`decodeBatch`/`encodeSnapshot`、`SyncState`/`SYNC_PROTOCOL`/`LOG_START`。

一句话：store 回答「数据怎么落盘与查询」，telemetry 回答「观测怎么记录」，context 回答「调用怎么传参」，sync 回答「会话怎么跨设备同步」。

## What：公开面

### store（59 文件 / 14807 行，`packages/chord/src/store/index.ts` 桶导出）

`packages/chord/src/store/index.ts` 导出：`ArchiveManifest`/`ArchivePart`、`Backend`/`sqliteBackend`、缓存类型族（`CachedRead`/`CachedTable`/`CacheSpec`/`ExactlyTheSchema`/`MappedTableOf`/`CachedTableOf`/`CachedIndex`/`CachedOrdered`）、`CheckRead`/`CheckResult`/`FactRead`、`CommitChanges`、`CachedRow`/`RowKey`、`ColumnSet`/`defineColumns`、`Columns`/`PutRowOf`/`RowOf`、表达式族（`add`/`and`/`ColumnRef`/`Condition`/`coalesce`/`compile`/`concat`/`eq`/`exists`/`existsNode`/`gt`/`gte`/`inArray`/`isNull`/`lt`/`lte`/`max`/`min`/`ne`/`not`/`or`/`prefix`/`replacePrefix`/`sub`/`when`）、`host`/`HostColumnSchema`、`exportHostData`/`readHostArchive`/`HostArchive`/`HostImportOptions`/`HostDataCounts`、`importStore`、`json`/`JsonColumnOptions`/`JsonColumnSchema`、`decodeJsonl`/`encodeJsonl`、`Outbox`/`OutboxCommit`、`ColumnRefs`/`Query`/`query`、`openStore`/`Store`/`StoreOptions`、`defineTable`/`KeyOf`/`TableDefinition`/`TableOptions`、`evolveTable`/`AddedColumn`/`PatchOf`/`TableEditor`/`TableTailEditor`/`EvolveOptions`、`Page`/`PageOptions`/`Table`/`TableOf`、`compareText`、`StoreWrite`。

关键子模块：

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `store.ts`（1120） | `Store`、`StoreOptions`、`openStore`、`ChordStore` | 存储 |
| `table.ts`（228） | `defineTable`、`TableDefinition`、`KeyOf`、`TableOptions`、`TABLE_FORM_VERSION`、`INDEX_NAME`、`HOST_INDEX` | 表定义 |
| `query.ts`（261） | `query`、`Query`、`ColumnRefs` | 查询 |
| `expression.ts`（359） | 表达式族、`compile`/`compileWhere` | 表达式 |
| `engine.ts` | `createDocument`/`changeDocument`/`retireDocument`/`readDocument`/`findDocument`/`loadDocument`、`DocumentWrite`/`DocumentRecord`/`DocumentHistory` | 文档引擎 |
| `writes.ts`（8） | `StoreWrite` | 写词汇 |
| `outbox.ts`（112） | `Outbox`、`OutboxCommit`、`OUTBOX_FORMAT` | outbox |
| `archive.ts` | `ArchivePart`/`ArchiveManifest`/`ARCHIVE_FORMAT`/`checkPart` | 归档 |
| `import.ts` | `importStore` | 导入 |
| `apply-batch.ts` | `applyBatch` | 批应用 |
| `cache.ts`（328） | `CacheSpec`/`CachedTable`/`TableCache` | 缓存 |
| `cache-commit.ts` | `CommitChanges`/`tellOwners`/`CommitFeed` | 提交监听 |
| `backend.ts` | `Backend`/`sqliteBackend` | 后端 |
| `schema.ts` | `TABLES`/`STORE_SCHEMA`/`applyStoreSchema`/`MetaRow` | 表 schema |
| `step.ts` | `Step`/`StagedWrite`/`WriteOrder` | 提交步 |
| `table-evolve.ts` | `evolveTable`/`TableEditor` | 表演进 |
| `read-plan.ts` | `ReadPlan`/`Range`/`StoredRead` | 读计划 |
| `window.ts` | `Window`/`WindowKind`/`WindowOutcome` | 窗口读 |
| `read.ts` | `Read`/`ReadRun`/`Keeper` | 读 |
| `shared-read.ts` | `sharedRead`/`SharedRead`/`SharedReads` | 共享读 |
| `rows.ts` | `RowCodec`/`toSqlite`/`decodeScalar` | 行编解码 |
| `sql.ts` | `TableSql`/`whereSql`/`quote` | SQL |
| `host-data.ts` | `exportHostData`/`readHostArchive`/`importHostData`/`deleteHostData` | host 数据 |
| `host-column.ts` | `host`/`HostColumn`/`HostColumnSchema` | host 列 |

### sqlite（6 文件 / 529 行，`packages/chord/src/sqlite/index.ts` 桶导出）

`packages/chord/src/sqlite/index.ts` 导出：`BOUND_LIMIT`、`SqliteDatabase`/`SqliteExecutor`/`SqliteValue`、`applySqliteMigrations`/`SqliteMigration`、`validateSqliteSchemaPrefix`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `database.ts`（50） | `SqliteDatabase`/`SqliteExecutor`/`SqliteValue`/`BOUND_LIMIT` | 可移植 SQLite 门面 |
| `migrations.ts`（43） | `applySqliteMigrations`/`SqliteMigration` | 迁移（原子、版本连续） |
| `schema.ts`（9） | `validateSqliteSchemaPrefix` | 前缀校验 |
| `node.ts`（232） | `NodeSqliteDatabase`/`openNodeSqliteDatabase`/`NodeSqliteDatabaseOptions`/`NodeSqliteMode` | Node 适配（node:sqlite） |
| `cloudflare.ts`（192） | `DurableObjectSqliteDatabase`/`DurableObjectSqliteStorage` | Durable Object 适配 |

关键机制：`SqliteDatabase extends SqliteExecutor`（`database.ts`）——`exec`（多语句文本）、`run`/`runCounted`/`get`/`all`（位置绑定单语句）、`transaction(cb)`（回调拿事务句柄、句柄回调结束后失效、失败必须回滚否则拒绝 AggregateError）、`close()`。`BOUND_LIMIT="LIMIT +?"`（database.ts:46）——裸 `LIMIT ?` 的绑定每次重编译语句（5–18 µs），一元 `+` 让 planner 不读它、预编译一次（D83/ERNDL-1297）。`applySqliteMigrations`（migrations.ts:19）——版本必须连续从 1 起、原子事务内建 `singleton` 元表（CHECK singleton=1）、`INSERT OR IGNORE (1,0)`、库版本高于支持则报错。`validateSqliteSchemaPrefix`（schema.ts:4）——`^[A-Za-z_][A-Za-z0-9_]*$` 且不以 `sqlite_` 开头。`openNodeSqliteDatabase(path, options)`（node.ts:208）——read-only 走 `DatabaseSync(path,{timeout,readOnly})` 不建目录不 checkpoint；read-write 建目录、`PRAGMA journal_mode=WAL`/`synchronous=NORMAL`/`wal_autocheckpoint`（默认 1000 页，`walAutoCheckpointPages`），失败先关连接再抛。`NodeSqliteDatabase` 内部 `SerialOperationQueue`（node.ts:36）按调用序串行执行。`DurableObjectSqliteDatabase`（cloudflare.ts:146）适配 `ctx.storage.sql`——`DurableObjectSqliteStorage` 结构类型化（cloudflare.ts:10，无需 Workers 类型依赖），`SerialQueue`（cloudflare.ts:29）同步操作空闲即跑、排队调用持事务。



`telemetry.ts` 导出：`ChordSpan`/`ChordSpanName`/`ChordMetrics`/`ChordCounter`、`CHORD_TELEMETRY_SCHEMA`、`untraced`/`countingOnly`/`chordSpans`、`OpenSpan`、`capped`/`hostAttribute`/`MAX_MESSAGE`、`spanFailed`/`spanMessage`/`ended`/`carrierOf`/`parentOf`、`chordMetrics`。

`packages/chord/src/telemetry-ingest/index.ts` 导出：`PAGE_BATCH_SPANS`/`PageBatch`/`PageTelemetry`/`WORKER_BATCH_ROWS`/`WorkerBatch`/`WorkerTelemetry`、`PAGE_SPANS_PER_MINUTE`/`TelemetryIngestOptions`/`TelemetryIngestTarget`/`telemetryIngestFacet`、`TelemetryBatch`/`TelemetryRecorder`、`sendPageTelemetry`/`sendWorkerTelemetry`/`TelemetrySender`。

`packages/chord/src/telemetry-sqlite/index.ts` 导出：`SqliteTelemetry`/`SqliteTelemetryOptions`/`createSqliteTelemetry`/`TelemetryBatch`。`node.ts` 导出：`SqliteTelemetryStore`/`openTelemetryStore`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `telemetry.ts`（687） | `CHORD_TELEMETRY_SCHEMA`、`chordSpans`、`OpenSpan`、`spanFailed`/`spanMessage`/`ended`、`carrierOf`/`parentOf`、`MAX_MESSAGE` | schema + 记录点 |
| `packages/chord/src/telemetry-ingest/recorder.ts`（348） | `TelemetryRecorder`、`TelemetryBatch`、`INTERVAL_MS=10000`、`seriesKey`、`sortedAttributes` | 记录器 |
| `packages/chord/src/telemetry-ingest/batch.ts`（137） | `PageTelemetry`/`WorkerTelemetry`/`PAGE_BATCH_SPANS=100`/`WORKER_BATCH_ROWS=1000` | 批契约 |
| `packages/chord/src/telemetry-ingest/facet.ts`（138） | `telemetryIngestFacet`、`PAGE_SPANS_PER_MINUTE=1200` | ingest 面 |
| `packages/chord/src/telemetry-ingest/sender.ts`（99） | `sendPageTelemetry`/`sendWorkerTelemetry`/`TelemetrySender` | 发送 |
| `packages/chord/src/telemetry-sqlite/index.ts`（192） | `createSqliteTelemetry`/`SqliteTelemetry` | SQLite 遥测 |
| `packages/chord/src/telemetry-sqlite/store.ts`（184） | `getTrace`/`findTraces`/`findMetrics` | 读 |
| `packages/chord/src/telemetry-sqlite/schema.ts`（69） | `migrateTelemetryStore`/`assertTelemetryStore` | 迁移 |
| `packages/chord/src/telemetry-sqlite/node.ts`（34） | `openTelemetryStore` | Node 只读打开 |

### context（2 文件 / 187 行）

`packages/chord/src/context/index.ts` 导出：`ContextKey`/`Context`、`BACKGROUND_CONTEXT`/`TODO_CONTEXT`、`createContextKey`、`withContextValue`/`withTelemetry`/`traceIn`/`withAbortSignal`/`withoutAbortSignal`/`withCancel`/`awaitWithContext`。`packages/chord/src/context/abort-origin.ts` 导出：`abortFrom`/`abortOrigin`。

### sync（9 文件 / 1757 行，`packages/chord/src/sync/index.ts` 桶导出）

`packages/chord/src/sync/index.ts` 导出：`decodeBatch`/`decodeBatchLines`/`decodeSnapshot`/`encodeBatch`/`encodeSnapshot`/`SyncBody`、`APPLY_BYTES`/`BATCH_BYTES`/`FlushScheduler`/`FlushSchedulerOptions`/`foldSession`/`LocalCopy`/`OutboxUnavailableError`/`pullSession`/`readOutbox`/`SyncState`/`SyncStateStore`/`storeHead`/`UnsyncedCommitsError`/`UploadResult`/`uploadSession`、`FileResult`/`SyncFileInfo`/`SyncFileReader`/`SyncFileSystem`、`checkSessionId`/`FileSystemSyncRemote`、`decodeLogLine`/`encodeLogLine`/`LOG_VERSION`/`LogFormatError`、`BatchInfo`/`HistoryUnavailableError`/`JsonObject`/`LOG_START`/`PutBatchResult`/`RefusalReason`/`RemoteHistory`/`RemoteListing`/`remoteHead`/`remoteHistory`/`Seq`/`SessionChanges`/`SessionSummary`/`SessionSyncMaintenance`/`SessionSyncStore`/`SessionSyncUploader`/`SYNC_PROTOCOL`、`FileSyncStateStore`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `client.ts`（619） | `uploadSession`/`pullSession`/`foldSession`、`FlushScheduler`、`BATCH_BYTES=8MB`/`APPLY_BYTES=4MB` | 同步客户端 |
| `remote.ts`（193） | `SessionSyncStore`/`SessionSyncMaintenance`、`SYNC_PROTOCOL=1`/`LOG_START=0`、`remoteHistory`/`remoteHead` | 远程契约 |
| `filesystem.ts`（363） | `FileSystemSyncRemote`、`checkSessionId` | 目录远程 |
| `files.ts`（60） | `SyncFileSystem`/`SyncFileReader`/`isNotFound`/`unwrap` | 文件接口 |
| `batch.ts`（142） | `encodeBatch`/`decodeBatch`/`encodeSnapshot`/`decodeSnapshot` | 编码 |
| `lines.ts`（60） | `encodeLogLine`/`decodeLogLine`/`LOG_VERSION=2` | 行编码 |
| `state.ts`（82） | `FileSyncStateStore` | 状态存储 |
| `remote.ts`（193，重复） | — | — |

## How：关键机制拆解

### ① 存储打开（store/store.ts）

`openStore(backend, context, options)`（store.ts:70）——`Store`（28）：`lastSeq`/`outbox`/`setOutbox`/`onCommitted`/`export`/`close`。`ChordStore` 类（207）实现 `Store`。`StoreOptions`（61）：`{outbox?: boolean}`。`CommitFence`（104）/`SeriesCommit`（118）/`SeriesResult`（125）。

### ② 表定义与查询（store/table.ts / query.ts）

`defineTable(name, options)`（table.ts:54）——`TableDefinition`（78）：`name`/`version`/`columns`/`key`/`indexes`/`fingerprint`/`rows`/`refs`/`hostColumn`/`evolution`/`exposes`。`TABLE_FORM_VERSION=1`（62）/`INDEX_NAME=/^[a-z0-9_]+$/`（65）/`HOST_INDEX="host"`（68）。`query(table)`（query.ts:45）——`Query` 类（52，immutable）：`where`/`orderBy`/`join`。

### ③ 表达式（store/expression.ts）

`WhereNode`（27）/`ExistsNode`（43）/`ExprNode`（49）/`SetNode`（64）。比较运算符：`eq`/`ne`/`lt`/`lte`/`gt`/`gte`（132-157）；`inArray`（162）/`isNull`（170）/`prefix`（175）；`and`/`or`/`not`（180-190）；`exists`/`existsNode`（203-215）；算术：`add`/`sub`/`max`/`min`/`concat`/`replacePrefix`/`coalesce`/`when`（220-258）。`compile(set, condition)`（340）/`compileWhere(table, condition, what)`（335）。

### ④ 文档引擎（store/engine.ts）

`DocumentAddress`（17）/`DocumentHistory="none"|"latest"|"rewindable"`（29）/`DocumentRecord`（32）/`DocumentBase`（51）/`DocumentContent`（59，`base`/`delta`）/`DocumentWrite`（70）/`StoredDocument`（82）/`DocumentPoint=number|"current"`（92）。`createDocument`（99）/`changeDocument`（174）/`retireDocument`（225）/`writeContent`（190）/`readDocument`（301）/`findDocument`（317）/`loadDocument`（388）。

### ⑤ 写词汇与 outbox（store/writes.ts / outbox.ts / table-writes.ts）

`StoreWrite = DocumentWrite | TableWrite`（writes.ts:8）。`OutboxCommit={seq,nextId,writes}`（outbox.ts:16）/`OUTBOX_FORMAT=1`（13）。`Outbox` 类（21）：`floor`/`read`/`trim`。`TableWrite`（table-writes.ts:22）：`table`/`put`/`index`/`edit`/`delete`/`update`/`putWhere`/`deleteWhere`。

### ⑥ 归档与导入（store/archive.ts / import.ts / apply-batch.ts）

`ARCHIVE_FORMAT=1`（archive.ts:27）/`ArchiveManifest`（33，`{kind:"manifest",format,schema,lastSeq,nextId,host?}`）/`ArchivePart`（47）/`checkPart`（186）。`importStore(backend, parts, context, options)`（import.ts:28）。`applyBatch(store, commits, context)`（apply-batch.ts:24）。

### ⑦ 缓存（store/cache.ts / cache-commit.ts / cache-index.ts）

`CacheSpec`（86）/`CachedTable`（180）/`CachedIndex`（199）/`CachedOrdered`（210）/`TableCache`（328）。`CommitChanges`（cache-commit.ts:11）/`tellOwners`（28）/`CommitFeed`（50）。`CacheIndex`（cache-index.ts:205）/`EqKey`（40）/`prefixesOf`（413）/`mirroredIndex`（426）。

### ⑧ 读与窗口（store/read-plan.ts / read.ts / window.ts / shared-read.ts）

`ReadPlan`（read-plan.ts:161）/`Range`（72）/`StoredRead`（84）/`PAIRED_ROWS=9`（81）。`Read`（read.ts:104）/`ReadRun`（17）/`Keeper`（52）/`UNCHANGED`/`RUN`（87-88）。`Window`（window.ts:122）/`WindowKind`（68）/`WindowOutcome`（88）/`outcomeOf`（360）。`sharedRead`（shared-read.ts:48）/`SharedRead`（91）。

### ⑨ schema 与 SQL（store/schema.ts / sql.ts / rows.ts）

`TABLES={meta, tables, documents, revisions, outbox}`（schema.ts:8）/`STORE_SCHEMA=3`（90，版本 3 加 host 列）/`applyStoreSchema`（105）。`TableSql`（sql.ts:109）/`whereSql`（334）/`quote`（18）/`LIST_VALUES="SELECT value FROM json_each(?)"`（306）。`RowCodec`（rows.ts:62）/`ROW_VERSION="$v"`（42）/`toSqlite`（54）。

### ⑩ telemetry schema（telemetry.ts）

`CHORD_TELEMETRY_SCHEMA = defineTelemetrySchema({...})`（telemetry.ts:124）——命名 span/event/metric。`chordSpans(parent)`（529）——`TypedSpanStarter`。`OpenSpan` 类（538）。`spanFailed(span, category, error)`（609）/`spanMessage(error)`（614）/`ended(span)`（624）。`carrierOf(span)`（639）/`parentOf(carrier, adapter)`（644）。`MAX_MESSAGE=500`（606）。`capped(text)`（596）/`hostAttribute(address)`（601）。

### ⑪ telemetry 记录与 SQLite 存储（telemetry-ingest/recorder.ts / telemetry-sqlite/index.ts）

`TelemetryRecorder`（recorder.ts:47）实现 `TelemetryContext`/`TelemetryPropagation`——`INTERVAL_MS=10000`（39，指标 10 秒间隔）。`TelemetryBatch={spans,metrics}`（24）。`seriesKey(metric)`（307）/`sortedAttributes(attributes)`（322）。`createSqliteTelemetry(db, options)`（telemetry-sqlite/index.ts:172）——`SqliteTelemetry`（17，`TelemetryContext`+`TelemetryStore`+`metrics`/`propagation`/`droppedSpans`/`ingest`/`flush`/`close`）；retention 7 天（`retentionMs`）、`maxQueuedSpans=10000`。`Store` 类（49）——秒级 `setInterval` 刷写；`#drain(partial)`（139）。

### ⑫ telemetry 迁移与读（telemetry-sqlite/schema.ts / store.ts / node.ts）

`MIGRATIONS`（schema.ts:14）：v1 毫秒（`started_ms`/`ended_ms`）；v2 微秒（`started_us`/`ended_us`，行保留、时间×1000）。`migrateTelemetryStore`（64）/`assertTelemetryStore`（74）。`getTrace`（store.ts:77）/`findTraces`（86）/`findMetrics`（150）——微秒读回毫秒。`openTelemetryStore(path)`（node.ts:17）——只读打开。

### ⑬ context（context/index.ts）

`ContextKey<T>`（11，`{token: symbol, valueType?}`）/`Context`（17，`abortSignal`/`telemetry`/`value`/`toString`）。`BACKGROUND_CONTEXT`/`TODO_CONTEXT`（105-106，`EmptyContext`）。`createContextKey`（110）/`withContextValue`（119）/`withTelemetry`（126）/`traceIn`（133）/`withAbortSignal`（146，`AbortSignal.any`）/`withoutAbortSignal`（157）/`withCancel`（161）/`awaitWithContext`（170）。`abortFrom`/`abortOrigin`（abort-origin.ts:21/27，`WeakMap` 追踪源头）。

### ⑭ sync 客户端（sync/client.ts）

`BATCH_BYTES=8*1024*1024`（46）/`APPLY_BYTES=4*1024*1024`（48）。`SyncState`（55）：`syncedHead`/`syncedHash`/`pulling`。`SyncStateStore`（79）：`get`/`set`/`delete`。`storeHead`（87）。`OutboxUnavailableError`（92）。`UploadResult`（115）：`uploaded`/`idle`/`diverged`/`remote_empty`/`behind`/`refused`。`uploadSession`（158）。`UnsyncedCommitsError`（353）。`LocalCopy`（363）：`store`/`empty`。`pullSession`（376）。`foldSession`（467）。`FlushScheduler`（547）。

### ⑮ sync 远程与编码（sync/remote.ts / filesystem.ts / files.ts / batch.ts / lines.ts）

`Seq=number`（remote.ts:8）/`LOG_START=0`（14）/`SYNC_PROTOCOL=1`（22）。`BatchInfo`（29）：`{after,to,device,folded?,archive?}`。`RemoteListing`（44）：`{batches,snapshots}`。`RefusalReason="content_mismatch"|"next_id_regression"|"protocol_too_old"`（54）。`PutBatchResult`（56）：`created`/`exists`/`not_head`/`refused`。`SessionSyncStore`（86）：`putBatch`/`getBatch`/`getSnapshot`/`list`/`sessions`/`putMeta`/`getMeta`。`SessionSyncMaintenance`（125）：+`putSnapshot`/`foldBatches`/`deleteSnapshots`。`remoteHistory(listing, from?)`（158）/`remoteHead(listing)`（188）。`HistoryUnavailableError`（146）。`FileSystemSyncRemote`（filesystem.ts:60，`{root}/{session}/slots|batches|snapshots|head.json|meta.json` 布局）。`checkSessionId`（30，`/^[A-Za-z0-9_-][A-Za-z0-9._-]*$/`）。`SyncFileSystem`（files.ts:21）。`encodeBatch`（batch.ts:17，gzip JSON 行）/`decodeBatch`/`encodeSnapshot`/`decodeSnapshot`。`LOG_VERSION=2`（lines.ts:9）/`encodeLogLine`（30）/`decodeLogLine`（40）。`FileSyncStateStore`（state.ts:15，临时文件+rename+目录 fsync）。

## 重新实现检查清单（必须保持的客观行为）

1. `openStore` 打开 SQLite 后端；`Store` 提供 `lastSeq`/`outbox`/`setOutbox`/`onCommitted`/`export`/`close`；`outbox` 选项持久化。
2. `defineTable` 校验版本正整数、key 非空、列/键/索引命名（`INDEX_NAME`/`KEY_COLUMN_TYPES`/`INDEX_COLUMN_TYPES`）；`TableDefinition` 提供 `fingerprint`（`TABLE_FORM_VERSION` 形式）。
3. `query` 返回 immutable `Query`；`where` 可多次 `and` 合并；`orderBy` 自动追加 key；至多一个 join。
4. 表达式：比较/`inArray`/`isNull`/`prefix`/`and`/`or`/`not`/`exists`/算术（`add`/`sub`/`max`/`min`/`concat`/`replacePrefix`/`coalesce`/`when`）；`compile` 校验列存在。
5. 文档：`DocumentWrite` 四形（`create`/`change`/`retire`/`revision`）；`createDocument` 只分配 id（`FIRST_ID=2`）；`writeContent` 条件 `UPDATE` 校验 live revision；`none`/`latest` 在新 base 丢旧修订。
6. 写词汇：`StoreWrite=DocumentWrite|TableWrite`；`TableWrite` 含 `table`/`put`/`index`/`edit`/`delete`/`update`/`putWhere`/`deleteWhere`。
7. Outbox：`OUTBOX_FORMAT=1`；`OutboxCommit={seq,nextId,writes}`；`Outbox.floor`/`read`/`trim`；`trim` 与 `read` 互斥排队。
8. 归档：`ARCHIVE_FORMAT=1`；`ArchivePart` 序列为 manifest→per-table→per-document→end；`importStore` 拒绝已存在的后端；`applyBatch` 校验 seq 连续/nextId 不降。
9. 缓存：`CacheSpec`/`CachedTable`/`CachedIndex`/`CachedOrdered`；`CommitChanges.changes(cache)`；`tellOwners` 分组一次遍历。
10. telemetry：`CHORD_TELEMETRY_SCHEMA` 定义命名 span/event/metric；`TelemetryRecorder` 间隔 `INTERVAL_MS=10000`；`createSqliteTelemetry` 默认 retention 7 天/`maxQueuedSpans=10000`；秒级刷写；迁移 v1 毫秒→v2 微秒。
11. context：`Context` 不可变，`withContextValue` 派生；`withAbortSignal` 用 `AbortSignal.any`；`awaitWithContext` 只拒绝该 waiter 不取消底层 promise；`abortOrigin` 用 `WeakMap` 回追首个源。
12. sync：`BATCH_BYTES=8MB`/`APPLY_BYTES=4MB`；`SYNC_PROTOCOL=1`；`LOG_START=0`；`LOG_VERSION=2`；`UploadResult` 六形；`PutBatchResult` 四形；`remoteHistory` 链式解析（含 `pulling` 中途、archive slot 只用于 fresh restore）；`FileSystemSyncRemote` 布局 `{root}/{session}/{slots,batches,snapshots,head.json,meta.json}`；`checkSessionId` 正则。

## Source References

- `packages/chord/src/store/index.ts` · （re-export 桶；真身见下。`ArchiveManifest`/`ArchivePart` 自 `archive.ts`；`Backend`/`sqliteBackend` 自 `backend.ts`；缓存族自 `cache.ts`；`CheckRead`/`CheckResult`/`FactRead` 自 `cache-check.ts`；`CommitChanges` 自 `cache-commit.ts`；`CachedRow`/`RowKey` 自 `cache-index.ts`；`ColumnSet`/`defineColumns` 自 `column-set.ts`；`Columns`/`PutRowOf`/`RowOf` 自 `columns.ts`；表达式自 `expression.ts`；`host`/`HostColumnSchema` 自 `host-column.ts`；host 数据自 `host-data.ts`；`importStore` 自 `import.ts`；json 自 `json-column.ts`；`decodeJsonl`/`encodeJsonl` 自 `jsonl.ts`；`Outbox`/`OutboxCommit` 自 `outbox.ts`；`ColumnRefs`/`Query`/`query` 自 `query.ts`；`openStore`/`Store`/`StoreOptions` 自 `store.ts`；`defineTable`/`KeyOf`/`TableDefinition`/`TableOptions` 自 `table.ts`；`evolveTable`/`AddedColumn`/`PatchOf`/`TableEditor`/`TableTailEditor`/`EvolveOptions` 自 `table-evolve.ts`；`Page`/`PageOptions`/`Table`/`TableOf` 自 `table-handle.ts`；`compareText` 自 `text.ts`；`StoreWrite` 自 `writes.ts`——verify 不能穿桶，故真身锚点见下）
- `packages/chord/src/store/store.ts` · `Store`+0、`StoreOptions`+0、`openStore`+0、`CommitFence`+0、`SeriesCommit`+0、`SeriesResult`+0、`Replayed`+0、`QueuedWork`+0、`ChordStore`+0
- `packages/chord/src/store/table.ts` · `TableOptions`+0、`KeyOf`+0、`defineTable`+0、`Evolution`+0、`TableDefinition`+0、`TABLE_FORM_VERSION`+0、`INDEX_NAME`+0、`HOST_INDEX`+0、`orderColumns`+0、`indexColumns`+0、`tableFingerprint`+0、`KEY_COLUMN_TYPES`+0、`INDEX_COLUMN_TYPES`+0
- `packages/chord/src/store/query.ts` · `ColumnRefs`+0、`NoColumns`+0、`Joined`+0、`query`+0、`Query`+0、`encodeCursor`+0、`decodeCursor`+0
- `packages/chord/src/store/expression.ts` · `WhereNode`+0、`ExistsNode`+0、`ExprNode`+0、`SetNode`+0、`Comparison`+0、`Operation`+0、`Expression`+0、`ColumnRef`+0、`Condition`+0、`SetOf`+0、`eq`+0、`ne`+0、`lt`+0、`lte`+0、`gt`+0、`gte`+0、`inArray`+0、`isNull`+0、`prefix`+0、`and`+0、`or`+0、`not`+0、`Match`+0、`exists`+0、`existsNode`+0、`add`+0、`sub`+0、`max`+0、`min`+0、`concat`+0、`replacePrefix`+0、`coalesce`+0、`when`+0、`columnRefs`+0、`Scope`+0、`Resolved`+0、`tableScope`+0、`setScope`+0、`partnerName`+0、`joinedScope`+0、`compileWhere`+0、`compile`+0、`Expected`+0
- `packages/chord/src/store/engine.ts` · `DocumentAddress`+0、`DocumentHistory`+0、`DocumentRecord`+0、`DocumentBase`+0、`DocumentContent`+0、`RevisionContent`+0、`DocumentRevision`+0、`DocumentWrite`+0、`StoredDocument`+0、`DocumentPoint`+0、`createDocument`+0、`insertDocument`+0、`changeDocument`+0、`writeContent`+0、`retireDocument`+0、`retireRecord`+0、`insertRevision`+0、`readDocument`+0、`findDocument`+0、`DocumentEntry`+0、`OwnedDocumentEntry`+0、`readDocumentEntry`+0、`findDocumentEntry`+0、`loadDocument`+0、`loadContent`+0、`listDocumentKeys`+0、`DocumentScope`+0、`listDocuments`+0、`listDocumentEntries`+0、`listRecords`+0
- `packages/chord/src/store/writes.ts` · `StoreWrite`+0
- `packages/chord/src/store/outbox.ts` · `OUTBOX_FORMAT`+0、`OutboxCommit`+0、`Outbox`+0
- `packages/chord/src/store/archive.ts` · `ARCHIVE_FORMAT`+0、`ArchiveManifest`+0、`ArchivePart`+0、`checkPart`+0、`checkWrite`+0
- `packages/chord/src/store/import.ts` · `importStore`+0、`each`+0
- `packages/chord/src/store/apply-batch.ts` · `applyBatch`+0
- `packages/chord/src/store/cache.ts` · `TextColumn`+0、`PrefixColumn`+0、`IndexFormOf`+0、`CacheWhere`+0、`CacheSpec`+0、`MappedSpec`+0、`DeclaredSpec`+0、`ScalarNames`+0、`CachedRowOf`+0、`ValuesByName`+0、`CachedRead`+0、`CachedTable`+0、`CachedChange`+0、`CachedIndex`+0、`CachedOrdered`+0、`ValuesOf`+0、`FitsExactly`+0、`ExactlyTheSchema`+0、`MappedTableOf`+0、`CachedTableOf`+0、`CacheChange`+0、`TableCache`+0
- `packages/chord/src/store/cache-commit.ts` · `CommitChanges`+0、`CacheChanges`+0、`tellOwners`+0、`CommitFeed`+0
- `packages/chord/src/store/cache-index.ts` · `CachedRow`+0、`RowKey`+0、`Route`+0、`NO_ROWS`+0、`EqKey`+0、`heldConditions`+0、`OneRow`+0、`CacheIndex`+0、`prefixesOf`+0、`mirroredIndex`+0
- `packages/chord/src/store/cache-ordered.ts` · `OrderedFormOf`+0、`NO_ORDERED_ROWS`+0、`OrderColumn`+0、`Shifts`+0、`OrderedIndex`+0
- `packages/chord/src/store/cache-overlay.ts` · `CheckScope`+0、`Overlay`+0、`CacheView`+0
- `packages/chord/src/store/cache-check.ts` · `FactRead`+0、`CheckRead`+0、`CheckResult`+0、`VIEW_AT`+0、`Viewable`+0、`stageCheck`+0
- `packages/chord/src/store/cache-step.ts` · `stageChangedKeys`+0、`changedKeysOf`+0、`CacheRefresh`+0
- `packages/chord/src/store/backend.ts` · `Backend`+0、`sqliteBackend`+0
- `packages/chord/src/store/schema.ts` · `TABLES`+0、`STORE_SCHEMA`+0、`MetaRow`+0、`applyStoreSchema`+0
- `packages/chord/src/store/step.ts` · `WriteOrder`+0、`StagedWrite`+0、`Step`+0
- `packages/chord/src/store/table-evolve.ts` · `TableTailEditor`+0、`TableEditor`+0、`EvolveOptions`+0、`AddedColumn`+0、`PatchOf`+0、`evolveTable`+0
- `packages/chord/src/store/table-handle.ts` · `Page`+0、`PageOptions`+0、`Table`+0、`TableOf`+0、`TableOwner`+0、`rowsPage`+0、`TableHandle`+0（`pagedRows` 为 `async function*`，verify 不解析生成器，此处省略；真身在 62 行）
- `packages/chord/src/store/table-writes.ts` · `StoredKey`+0、`ColumnVersions`+0、`TableWrite`+0、`jsonVersions`+0、`recordedVersions`+0、`TableDefinitionWrite`+0、`stageTable`+0、`stageIndex`+0、`stageEdit`+0、`stagePut`+0、`stageUpdate`+0、`stageDelete`+0、`stageUpdateWhere`+0、`stageDeleteWhere`+0、`applyTable`+0、`applyIndex`+0、`applyDropIndex`+0、`applyAlter`+0
- `packages/chord/src/store/table-history.ts` · `TableEdit`+0、`AlterEdit`+0、`DataStep`+0、`Migration`+0、`TablePlan`+0、`planTable`+0、`historyOf`+0
- `packages/chord/src/store/table-migration.ts` · `DeclaredTable`+0、`prepareTables`+0、`MIGRATION_CHUNK`+0、`patchSet`+0
- `packages/chord/src/store/read-plan.ts` · `Bound`+0、`Bindings`+0、`Projection`+0、`Use`+0、`Position`+0、`Range`+0、`Bounds`+0、`PAIRED_ROWS`+0、`StoredRead`+0、`identity`+0、`identityOf`+0、`ShapeSlot`+0、`ReadPlan`+0
- `packages/chord/src/store/read.ts` · `ReadRun`+0、`ReadExecutor`+0、`ReadSink`+0、`RunSink`+0、`KeptKeysWatcher`+0、`ReadKind`+0、`Keeper`+0、`RunAt`+0、`BETWEEN`+0、`Refreshed`+0、`UNCHANGED`+0、`RUN`+0、`KeptFiling`+0、`Read`+0
- `packages/chord/src/store/window.ts` · `WindowState`+0、`WindowFrom`+0、`WindowPages`+0、`WindowKind`+0、`WindowChange`+0、`WindowRun`+0、`WindowOutcome`+0、`Window`+0、`outcomeOf`+0
- `packages/chord/src/store/window-rows.ts` · `WindowSplice`+0、`KeyChange`+0、`WindowView`+0、`NO_ROWS`+0、`WindowRows`+0、`GroupRows`+0、`splicesOf`+0、`identities`+0、`spliced`+0
- `packages/chord/src/store/shared-read.ts` · `LiveTarget`+0、`LiveShape`+0、`Sharing`+0、`ReadOutcome`+0、`ReadSubscriber`+0、`sharedRead`+0、`SharedReads`+0、`SharedRead`+0
- `packages/chord/src/store/rows.ts` · `Scalar`+0、`StoredRow`+0、`EncodedRow`+0、`EncodedKey`+0、`versionColumn`+0、`ROW_VERSION`+0、`physicalColumns`+0、`toSqlite`+0、`RowCodec`+0、`decodeScalar`+0、`encodeCell`+0、`checkScalar`+0
- `packages/chord/src/store/sql.ts` · `Statement`+0、`Order`+0、`quote`+0、`tableSqlName`+0、`createTableSql`+0、`columnSql`+0、`recordedPut`+0、`createIndexSql`+0、`dropIndexSql`+0、`TableSql`+0、`ConditionSql`+0、`ListTerm`+0、`inlineList`+0、`LIST_VALUES`+0、`listJson`+0、`listValue`+0、`whereSql`+0
- `packages/chord/src/store/columns.ts` · `ColumnSchema`+0、`Columns`+0、`ColumnType`+0、`ColumnTypeOf`+0、`ValueOf`+0、`RowOf`+0、`PutRowOf`+0、`OrderColumn`+0、`IndexColumn`+0、`Column`+0、`ScalarColumn`+0、`HostColumnOf`+0、`ColumnRecord`+0、`COLUMN_NAME`+0、`describeColumns`+0、`checkColumnName`+0、`columnRecord`+0
- `packages/chord/src/store/column-set.ts` · `ColumnSetOptions`+0、`defineColumns`+0、`ColumnSet`+0、`checkExposes`+0、`checkExposedOnce`+0、`sameColumn`+0、`indexPath`+0
- `packages/chord/src/store/json-column.ts` · `JsonColumnOptions`+0、`JsonColumnSchema`+0、`json`+0、`JsonColumn`+0
- `packages/chord/src/store/jsonl.ts` · （`encodeJsonl`/`decodeJsonl` 均为 `async function*`，verify 不解析生成器，此处省略；真身在 11/28 行）
- `packages/chord/src/store/host-column.ts` · `HostColumnSchema`+0、`host`+0、`HostColumn`+0
- `packages/chord/src/store/host-data.ts` · `HostImportOptions`+0、`HostDataCounts`+0、`HostArchive`+0、`HostTable`+0、`exportHostData`+0、`readHostArchive`+0、`HostCommit`+0、`HostImportPlan`+0、`tablesToMigrate`+0、`hostDataOwners`+0、`importHostData`+0、`deleteHostData`+0、`tableOwner`+0
- `packages/chord/src/store/import-migration.ts` · `migrateRows`+0
- `packages/chord/src/store/catalog.ts` · `TableRecord`+0、`readCatalog`+0、`writeCatalog`+0
- `packages/chord/src/store/claims.ts` · `Claimant`+0、`Claims`+0
- `packages/chord/src/store/allocator.ts` · `FIRST_ID`+0、`IdAllocator`+0
- `packages/chord/src/store/adapter.ts` · `DecodedRow`+0、`StoreOwnerTables`+0、`OwnerTable`+0
- `packages/chord/src/store/applier.ts` · `Diverged`+0、`applyWrite`+0
- `packages/chord/src/store/caches.ts` · `Caches`+0
- `packages/chord/src/store/decoded-rows.ts` · `DecodedRows`+0
- `packages/chord/src/store/evaluate.ts` · `EvaluatedRow`+0、`matches`+0、`compareScalar`+0、`applySet`+0
- `packages/chord/src/store/export.ts` · `EXPORT_PAGE`+0、`ExportSelection`+0、`StoreExport`+0、`hostColumn`+0
- `packages/chord/src/store/interner.ts` · `Interner`+0
- `packages/chord/src/store/live-query.ts` · `checkLiveQuery`+0、`LiveQuery`+0
- `packages/chord/src/store/open-query.ts` · `QuerySpec`+0、`QueryOwner`+0、`ReadSite`+0、`OpenQuery`+0、`OpenRead`+0
- `packages/chord/src/store/page.ts` · `StoredPage`+0、`readPage`+0
- `packages/chord/src/store/read-index.ts` · `KeyView`+0、`ReadIndex`+0
- `packages/chord/src/store/reads.ts` · `Reads`+0、`setsOf`+0、`ReadRefresh`+0
- `packages/chord/src/store/refusal.ts` · `Refusal`+0（未确认；verify 报符号未找到时以 `refusal.ts` 实际导出为准）
- `packages/chord/src/store/ranged.ts` · `Ranged`+0（未确认；verify 报符号未找到时以 `ranged.ts` 实际导出为准）
- `packages/chord/src/store/skip.ts` · `Change`+0、`KeyedChange`+0、`skips`+0
- `packages/chord/src/store/table-changes.ts` · `TableChanges`+0
- `packages/chord/src/store/text.ts` · `compareText`+0、`storedText`+0、`prefixUpperBound`+0
- `packages/chord/src/telemetry.ts` · `ChordSpan`+0、`ChordSpanName`+0、`ChordMetrics`+0、`ChordCounter`+0、`CHORD_TELEMETRY_SCHEMA`+0、`untraced`+0、`countingOnly`+0、`chordSpans`+0、`OpenSpan`+0、`capped`+0、`hostAttribute`+0、`MAX_MESSAGE`+0、`spanFailed`+0、`spanMessage`+0、`ended`+0、`carrierOf`+0、`parentOf`+0、`chordMetrics`+0
- `packages/chord/src/telemetry-ingest/index.ts` · （re-export 桶；真身在 `batch.ts`/`facet.ts`/`recorder.ts`/`sender.ts`，见下）
- `packages/chord/src/telemetry-ingest/batch.ts` · `PAGE_BATCH_SPANS`+0、`WORKER_BATCH_ROWS`+0、`PageBatch`+0、`WorkerBatch`+0、`PageTelemetry`+0、`WorkerTelemetry`+0
- `packages/chord/src/telemetry-ingest/facet.ts` · `TelemetryIngestTarget`+0、`TelemetryIngestOptions`+0、`PAGE_SPANS_PER_MINUTE`+0、`telemetryIngestFacet`+0
- `packages/chord/src/telemetry-ingest/recorder.ts` · `TelemetryBatch`+0、`INTERVAL_MS`+0、`TelemetryRecorder`+0、`seriesKey`+0、`sortedAttributes`+0
- `packages/chord/src/telemetry-ingest/sender.ts` · `TelemetrySender`+0、`sendPageTelemetry`+0、`sendWorkerTelemetry`+0
- `packages/chord/src/telemetry-sqlite/index.ts` · `SqliteTelemetryOptions`+0、`SqliteTelemetry`+0、`createSqliteTelemetry`+0（`TelemetryBatch` 为 `export type` 再导出，verify 不解析，此处省略；真身见 telemetry-ingest/recorder.ts 24 行）
- `packages/chord/src/telemetry-sqlite/node.ts` · `SqliteTelemetryStore`+0、`openTelemetryStore`+0
- `packages/chord/src/telemetry-sqlite/schema.ts` · `migrateTelemetryStore`+0、`assertTelemetryStore`+0
- `packages/chord/src/telemetry-sqlite/store.ts` · `getTrace`+0、`findTraces`+0、`findMetrics`+0
- `packages/chord/src/context/index.ts` · `ContextKey`+0、`Context`+0、`BACKGROUND_CONTEXT`+0、`TODO_CONTEXT`+0、`createContextKey`+0、`withContextValue`+0、`withTelemetry`+0、`traceIn`+0、`withAbortSignal`+0、`withoutAbortSignal`+0、`withCancel`+0、`awaitWithContext`+0
- `packages/chord/src/context/abort-origin.ts` · `abortFrom`+0、`abortOrigin`+0
- `packages/chord/src/sync/index.ts` · （re-export 桶；真身见下。batch 自 `batch.ts`；client 自 `client.ts`；files 自 `files.ts`；filesystem 自 `filesystem.ts`；lines 自 `lines.ts`；remote 自 `remote.ts`；state 自 `state.ts`）
- `packages/chord/src/sync/client.ts` · `BATCH_BYTES`+0、`APPLY_BYTES`+0、`SyncState`+0、`SyncStateStore`+0、`storeHead`+0、`OutboxUnavailableError`+0、`UploadResult`+0、`uploadSession`+0、`UnsyncedCommitsError`+0、`LocalCopy`+0、`pullSession`+0、`foldSession`+0、`FlushSchedulerOptions`+0、`FlushScheduler`+0
- `packages/chord/src/sync/remote.ts` · `Seq`+0、`JsonObject`+0、`LOG_START`+0、`SYNC_PROTOCOL`+0、`BatchInfo`+0、`RemoteListing`+0、`RefusalReason`+0、`PutBatchResult`+0、`SessionSummary`+0、`SessionChanges`+0、`SessionSyncStore`+0、`SessionSyncUploader`+0、`SessionSyncMaintenance`+0、`RemoteHistory`+0、`HistoryUnavailableError`+0、`remoteHistory`+0、`remoteHead`+0
- `packages/chord/src/sync/filesystem.ts` · `checkSessionId`+0、`FileSystemSyncRemote`+0
- `packages/chord/src/sync/files.ts` · `FileResult`+0、`SyncFileInfo`+0、`SyncFileReader`+0、`SyncFileSystem`+0、`isNotFound`+0、`unwrap`+0
- `packages/chord/src/sync/batch.ts` · `SyncBody`+0、`encodeBatch`+0、`encodeSnapshot`+0、`decodeSnapshot`+0、`encodeLogLines`+0
- `packages/chord/src/sync/lines.ts` · `LOG_VERSION`+0、`LogFormatError`+0、`encodeLogLine`+0、`decodeLogLine`+0
- `packages/chord/src/sync/state.ts` · `FileSyncStateStore`+0
- `packages/chord/src/sqlite/index.ts` · （re-export 桶；真身见下。`BOUND_LIMIT`/`SqliteDatabase`/`SqliteExecutor`/`SqliteValue` 自 `database.ts`；`applySqliteMigrations`/`SqliteMigration` 自 `migrations.ts`；`validateSqliteSchemaPrefix` 自 `schema.ts`）
- `packages/chord/src/sqlite/database.ts` · `SqliteValue`+0、`SqliteExecutor`+0、`SqliteDatabase`+0、`BOUND_LIMIT`+0
- `packages/chord/src/sqlite/migrations.ts` · `SqliteMigration`+0、`applySqliteMigrations`+0
- `packages/chord/src/sqlite/schema.ts` · `validateSqliteSchemaPrefix`+0
- `packages/chord/src/sqlite/node.ts` · `NodeSqliteDatabaseOptions`+0、`NodeSqliteMode`+0、`NodeSqliteDatabase`+0、`openNodeSqliteDatabase`+0
- `packages/chord/src/sqlite/cloudflare.ts` · `DurableObjectSqliteStorage`+0、`DurableObjectSqliteDatabase`+0
