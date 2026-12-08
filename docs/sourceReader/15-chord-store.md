# 15-chord-store.md

> 文档库：docs/sourceReader/ · 第 15 篇（共 21 篇计划，形态 A 四层，P1-chord 第 4 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之八——chord 的 store（持久化核心，60 文件 / 14,807 行）
> 关联：12 篇总览、14 篇 host；本篇深潜 design.md §6（store 六层：schema/事务/提交队列/导出/导入/宿主数据）与 §11（读取）。

## Why：store 是 chord 的持久化引擎

host 管「活的对象」，store 管「死的字节」。它把文档/表写入 **SQLite 后端**（`Backend`），并提供：

- **提交**：`commit`/`commitSeries`——每次写一个 seq，分组/成系列走同一后端事务。
- **表**：`defineTable` 建表定义（列 + 键列），`TableHandle` 提供分页读。
- **查询**：`query` 构建查询，`expression` 构建 WHERE/SET 表达式，`read-plan` 编排读计划。
- **缓存**：`cache.ts` 的 `TableCache`/`CachedTable`——缓存表（ERNDL-1354），`cache-index` 的 `CacheIndex` 做等值/前缀/有序索引。
- **窗口**：`window.ts` 的 `Window`——表行的活窗口。
- **迁移**：`table-migration`/`table-evolve`/`import-migration`——表演进与迁移。
- **导出/导入**：`archive`/`export`/`import`/`jsonl`——归档（ArchiveManifest/ArchivePart/JSONL）。
- **宿主数据**：`host-data.ts`——`exportHostData`/`importHostData`（host 专属数据搬运）。
- **outbox**：`outbox.ts`——提交记录（sync 层读取）。

一句话：store 回答「这批写入怎么原子地落库、怎么被读回、怎么被导出导入」。

## What：store 的公开面

`packages/chord/src/store/index.ts`（82 行，re-export 聚合）导出：

| 组 | 导出 |
|---|---|
| 入口 | `openStore`、`Store`、`StoreOptions`、`Backend`、`sqliteBackend`、`StoreWrite` |
| 表 | `defineTable`、`TableDefinition`、`TableOptions`、`KeyOf`、`Table`、`TableOf`、`Page`、`PageOptions`、`Columns`、`PutRowOf`、`RowOf`、`ColumnSet`、`ColumnSetOptions`、`defineColumns` |
| 查询/表达式 | `query`、`Query`、`ColumnRefs`、`add`/`and`/`or`/`not`/`eq`/`ne`/`lt`/`lte`/`gt`/`gte`/`inArray`/`isNull`/`coalesce`/`concat`/`max`/`min`/`sub`/`when`/`prefix`/`replacePrefix`/`exists`/`existsNode`、`Expression`、`Condition`、`ColumnRef`、`WhereNode`、`Match`、`SetOf` |
| 缓存 | `CachedTable`、`CachedTableOf`、`CachedRowOf`、`CachedRead`、`CachedIndex`、`CachedOrdered`、`CachedChange`、`CacheSpec`、`MappedSpec`、`MappedTableOf`、`ExactlyTheSchema`、`FitsExactly`、`RowKey`、`CachedRow`、`CheckRead`、`CheckResult`、`FactRead`、`CommitChanges` |
| 演进/迁移 | `evolveTable`、`TableEditor`、`TableTailEditor`、`AddedColumn`、`EvolveOptions`、`PatchOf` |
| 导出/导入 | `exportHostData`、`importStore`、`readHostArchive`、`HostArchive`、`HostDataCounts`、`HostImportOptions`、`ArchiveManifest`、`ArchivePart`、`encodeJsonl`、`decodeJsonl` |
| 列/杂 | `host`、`HostColumnSchema`、`json`、`JsonColumnOptions`、`JsonColumnSchema`、`compareText`、`Outbox`、`OutboxCommit` |

### 顶层文件按角色（60 文件）

- **入口/核心**：`store.ts`（1120，`Store`/`ChordStore`/`openStore`）、`backend.ts`（24，`Backend`/`sqliteBackend`）、`adapter.ts`（152，`StoreOwnerTables`/`OwnerTable`）。
- **提交/写入**：`applier.ts`（428，`Diverged`）、`apply-batch.ts`（99，`applyBatch`）、`table-writes.ts`（265，`stage*`）、`step.ts`（122，`Step`）、`writes.ts`（8，`StoreWrite`）、`catalog.ts`（37，`readCatalog`/`writeCatalog`）、`allocator.ts`（33，`IdAllocator`/`FIRST_ID`）。
- **表定义/查询**：`table.ts`（228，`defineTable`/`TableDefinition`）、`table-handle.ts`（180，`TableHandle`/`Page`）、`table-changes.ts`（195，`TableChanges`）、`table-evolve.ts`（322，`evolveTable`）、`table-migration.ts`（279）、`columns.ts`（193）、`column-set.ts`（137，`defineColumns`）、`query.ts`（261，`query`/`Query`）、`expression.ts`（749，`Expression`/`Condition`）、`evaluate.ts`（133，`matches`/`applySet`）、`sql.ts`（359，`TableSql`）。
- **读取**：`read-plan.ts`（1096，`identity`/`Bindings`）、`reads.ts`（304，`Reads`/`ReadRefresh`）、`read.ts`（199，`Keeper`）、`read-index.ts`（306，`ReadIndex`）、`shared-read.ts`（215，`SharedReads`）、`window.ts`（545，`Window`）、`window-rows.ts`（311）、`decoded-rows.ts`（195）、`ranged.ts`（172，`Ranged`）、`live-query.ts`（136，`LiveQuery`）、`open-query.ts`（368）、`skip.ts`（114，`skips`）、`page.ts`（43，`readPage`）。
- **缓存**：`cache.ts`（1060，`TableCache`）、`cache-index.ts`（442，`CacheIndex`/`EqKey`）、`cache-ordered.ts`（226，`OrderedIndex`）、`cache-overlay.ts`（219，`Overlay`/`CacheView`）、`cache-step.ts`（205，`CacheRefresh`）、`cache-commit.ts`（114，`CommitFeed`）、`cache-check.ts`（91）、`caches.ts`（26）。
- **宿主数据/导出/导入**：`host-data.ts`（522，`exportHostData`）、`export.ts`（260，`StoreExport`）、`import.ts`（302，`importStore`）、`import-migration.ts`（140，`migrateRows`）、`archive.ts`（201，`checkPart`/`checkWrite`）、`jsonl.ts`（62，`encodeJsonl`/`decodeJsonl`）。
- **outbox/杂**：`outbox.ts`（112，`Outbox`/`OUTBOX_FORMAT`）、`engine.ts`（593，`createDocument`/`changeDocument`）、`schema.ts`（135，`TABLES`/`STORE_SCHEMA`）、`claims.ts`（73，`Claims`）、`interner.ts`（43，`Interner`）、`json-column.ts`（80，`json`）、`host-column.ts`（46，`host`）、`text.ts`（51，`compareText`/`storedText`）、`refusal.ts`（43）、`table-history.ts`（99）。

## How：关键机制拆解

### ① 打开（store.ts）

`openStore(backend, context, options)`（store.ts:70）：
1. `context.abortSignal?.throwIfAborted()`。
2. `switchOutboxAtOpen(db, await applyStoreSchema(db), options.outbox)`——应用 schema 迁移、读元数据、按需切换 outbox。
3. `new ChordStore(db, meta, await readCatalog(db))`。
4. 失败则 `db.close()` 并 rethrow（rule 12）。

`StoreOptions`：`{ outbox?: boolean }`——省略则保持持久化设置（新 store 默认 off）。`switchOutboxAtOpen`：开 outbox 从当前 `lastSeq` 记，关则丢弃已记提交。

### ② Store 接口（store.ts:28）

`Store` 接口字段/方法：`lastSeq`（0 for new）、`outbox`、`setOutbox(on, context)`、`onCommitted(listener, onError)`、`export(context)`（AsyncIterableIterator）、`close(context)`。`ChordStore` 类（store.ts:204）额外：`mintId()`、`table(name)`、`tableVersion(name)`、`announceTable`、`attach`/`detach`、`commit`、`commitSeries`、`read`、`readTransaction`、`inLine`、`maintain`、`replay`、`assertUsable`。

### ③ 提交（commit / commitSeries）

`commit(writes, fence, context)`（store.ts:441）：
1. `assertUsable()`。
2. 空 commit（`writes.length===0`）不开启事务——既不加入也不开启 group。
3. 有 `#open` group 则 push 进组（组内多 commit 共享一事务）。
4. 否则 `#tail.then(#group([queued]))`——按队列串行。
5. `#queued(undefined)`、`#open = group`。

`#group`（611）：`admit()` 过滤（拒收 → `discarded()` 或 rethrow），`admitted.length===1` → `#alone(#admittedStep)`，`>1` → `#grouped`。

`#admittedStep`（735）：`#failure!==undefined → throw storageFailed`；空 commit → `fence.adopt(lastSeq, [], 0)` 返回 `lastSeq`；否则 `seq=lastSeq+1`（超 `MAX_SAFE_INTEGER` → fail），`#db.transaction(#write + writeMeta)`；`COMMIT` 后 `lastSeq=seq`、`committedNextId`、catalog 更新、`#committed()`；随后 `fence.adopt(seq, step.created, step.rows)`（adopt 抛错 → fail，commit 持久但未采纳）。

`#grouped`（652）：`lastSeq+admitted.length > MAX_SAFE_INTEGER → #eachAlone`；否则单事务 `#writeGroup`（每 commit 独立 step+seq，元数据一次）；写入抛错 → 若 `error===thrown`（commit 自己的写抛错，refusal）→ `#eachAlone` 重跑；否则 fail（未知结果停 store）。

`commitSeries(commits, receive, context)`（477）：一事务内每 commit 一个 step；`#series`（799）——检查 `lastSeq+seqs > MAX`、单事务 `#writeSeries`（每 commit check→writes，refuse 回调捕获 refusal）；COMMIT 后 `lastSeq=last.seq`、`#committed()`、`receive(index,seq,created)`；返回 `{kind:"stored",stored:n}` 或 `{kind:"refused",stored:n,refused}`。

### ④ 表定义（table.ts）

`defineTable<C,K,V>(name, options)`（table.ts:54）：`{ columns, key, version?, index?, ... }`。`TableDefinition` 类（78）：`name`/`columns`/`key`/`version`/`index`/`host`。常量：`TABLE_FORM_VERSION=1`、`INDEX_NAME=/^[a-z0-9_]+$/`、`HOST_INDEX="host"`、`KEY_COLUMN_TYPES={str,int}`、`INDEX_COLUMN_TYPES={str,int,bool}`。`orderColumns`（172）/`indexColumns`（184）校验键列/索引列。

`TableHandle`（table-handle.ts:90）：分页读——`Page<T>={items,next?}`、`PageOptions`；`rowsPage`（85）算每页行数。

### ⑤ 查询与表达式（query.ts / expression.ts）

`query(table)`（query.ts:45）返回 `Query<C,K>`（56）：`condition`/`order`/`limit`/`key` 等构建器。`ColumnRefs`（30）、`Joined`（38）。`encodeCursor`（210）/`decodeCursor`（222）游标编解码。

`expression.ts`：`WhereNode`（27）、`ExistsNode`（43）、`ExprNode`（49）、`SetNode`（64）、`Comparison`（67）、`Operation`（70）、`Expression`（73）、`ColumnRef`（90）、`Condition`（102）、`SetOf`（116）。构建器：`eq`（132）/`ne`（137）/`lt`/`lte`/`gt`/`gte`/`inArray`/`isNull`/`and`/`or`/`not`/`coalesce`/`concat`/`max`/`min`/`sub`/`when`/`prefix`/`replacePrefix`/`exists`/`existsNode`。

### ⑥ 读取编排（read-plan.ts / reads.ts）

`identity(values)`（read-plan.ts:90）/`identityOf`（98）——读取身份。`Bindings`（41）、`Bound`（38）、`Projection`（44）、`Position`（69）、`Range`（72）、`Bounds`（75）、`PAIRED_ROWS=9`（81）、`StoredRead`（84）。`Reads` 类（reads.ts:27）实现 `Bindings`；`setsOf(query)`（224）；`ReadRefresh`（244）。

### ⑦ 缓存（cache.ts / cache-index.ts）

`CachedRead`（161）/`CachedTable`（180）/`CachedIndex`（199）/`CachedOrdered`（210）/`TableCache` 类（328）。`cache-index.ts`：`EqKey`（40）、`CacheIndex`（205）、`prefixesOf`（413）、`mirroredIndex`（426）、`NO_ROWS`（30）。`cache-ordered.ts`：`OrderedIndex`（36）、`NO_ORDERED_ROWS`（24）。`cache-overlay.ts`：`Overlay`（25）/`CacheView`（81）。

### ⑧ 窗口（window.ts）

`Window` 类（window.ts:122）实现 `Keeper`——表行活窗口；`outcomeOf(run)`（360）→ `WindowOutcome`。`window-rows.ts`：`WindowView`（31）/`WindowRows`（51）/`NO_ROWS`（41）。

### ⑨ 迁移与演进（table-evolve.ts / table-migration.ts）

`evolveTable`（table-evolve.ts:111）——`TableEditor`/`TableTailEditor`（28/41）、`AddedColumn`/`EvolveOptions`/`PatchOf`。`table-migration.ts`：`MIGRATION_CHUNK=100`（85）、`patchSet`（237）。`import-migration.ts`：`migrateRows`（29）。

### ⑩ 宿主数据与导出/导入（host-data.ts / export.ts / import.ts / archive.ts / jsonl.ts）

`exportHostData(store, address, context)`（host-data.ts:66）——AsyncIterableIterator<ArchivePart>。`HostImportOptions`（33）/`HostDataCounts`（41）/`HostArchive`（44）/`HostTable`（52）/`tablesToMigrate`（278）/`tableOwner`（512）。

`export.ts`：`EXPORT_PAGE=100`（22）、`ExportSelection`（28，`{kind:"all"}|{kind:"host",key}`）、`StoreExport`（36）、`hostColumn`（161）。`import.ts`：`importStore`（28）、`each`（273）。

`archive.ts`：`ARCHIVE_FORMAT=1`（27）、`ArchiveManifest`（33）、`ArchivePart`（47）、`checkPart`（186）、`checkWrite`（196）。`jsonl.ts`：`encodeJsonl`（11）/`decodeJsonl`（28）。

### ⑪ outbox（outbox.ts）

`OUTBOX_FORMAT=1`（13）、`OutboxCommit={seq,nextId,writes}`（16）、`Outbox` 类（21）——记录每笔提交，sync 层读取。`apply-batch.ts`：`applyBatch(store, commits, context)`（24）。

### ⑫ 文档引擎（engine.ts）

`createDocument`（99）/`changeDocument`（174）——文档创建/变更产生 `StagedWrite`。类型：`DocumentAddress`（17）、`DocumentHistory="none"|"latest"|"rewindable"`（29）、`DocumentRecord`（32）、`DocumentContent`（54）、`DocumentRevision`（64）、`DocumentWrite`（70）、`StoredDocument`（82）、`DocumentPoint=number|"current"`（92）。

## 重新实现检查清单（必须保持的客观行为）

1. `openStore`：先应用 schema 迁移（`applyStoreSchema`），读元数据一次，按 `options.outbox` 切换；失败关后端并 rethrow。
2. 空 commit 不开启事务（不 seq）；`#open` 组内多 commit 共享一后端事务，组外按队列串行。
3. `#admittedStep`：seq=lastSeq+1；`fence.adopt` 在 COMMIT 之后调用，adopt 抛错 → fail（持久未采纳）。
4. `commitSeries`：单事务每 commit 一 step；check 抛错 → 该 commit refused（前序已存）；写入抛错 → 整系列回滚。
5. `defineTable`：`TABLE_FORM_VERSION=1`、`INDEX_NAME=/^[a-z0-9_]+$/`、`HOST_INDEX="host"`、键列类型 `{str,int}`、索引列类型 `{str,int,bool}`。
6. `query` 构建器产出 `Query`；`encodeCursor`/`decodeCursor` 游标编解码往返一致。
7. `exportHostData` 产 `AsyncIterableIterator<ArchivePart>`；`ARCHIVE_FORMAT=1`；`EXPORT_PAGE=100`。
8. `ArchiveManifest`/`ArchivePart` 与 `checkPart`/`checkWrite` 校验一致；`encodeJsonl`/`decodeJsonl` 往返一致。
9. `OUTBOX_FORMAT=1`；outbox 开从当前 `lastSeq` 记，关则丢弃已记提交。
10. `TableCache`/`CacheIndex` 实现 `CachedTable`/`CachedIndex` 接口；`EqKey`/`prefixesOf` 提供等值/前缀索引。

## Source References

- `packages/chord/src/store/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/store/store.ts` · `Store`+0、`StoreOptions`+0、`openStore`+0、`ChordStore`+0、`CommitFence`+0、`SeriesCommit`+0、`SeriesResult`+0、`Attachment`+0、`Replayed`+0、`QueuedWork`+0
- `packages/chord/src/store/backend.ts` · `Backend`+0、`sqliteBackend`+0
- `packages/chord/src/store/table.ts` · `defineTable`+0、`KeyOf`+0、`TableDefinition`+0、`TableOptions`+0、`TABLE_FORM_VERSION`+0、`INDEX_NAME`+0、`HOST_INDEX`+0、`orderColumns`+0、`indexColumns`+0
- `packages/chord/src/store/table-handle.ts` · `Page`+0、`PageOptions`+0、`Table`+0、`TableOf`+0、`TableOwner`+0、`rowsPage`+0、`TableHandle`+0
- `packages/chord/src/store/query.ts` · `ColumnRefs`+0、`NoColumns`+0、`Joined`+0、`query`+0、`Query`+0、`encodeCursor`+0、`decodeCursor`+0
- `packages/chord/src/store/expression.ts` · `WhereNode`+0、`ExistsNode`+0、`ExprNode`+0、`SetNode`+0、`Comparison`+0、`Operation`+0、`Expression`+0、`ColumnRef`+0、`Condition`+0、`SetOf`+0、`eq`+0、`ne`+0
- `packages/chord/src/store/read-plan.ts` · `Bound`+0、`Bindings`+0、`Projection`+0、`Use`+0、`Position`+0、`Range`+0、`Bounds`+0、`PAIRED_ROWS`+0、`StoredRead`+0、`identity`+0、`identityOf`+0、`ShapeSlot`+0
- `packages/chord/src/store/reads.ts` · `Reads`+0、`setsOf`+0、`ReadRefresh`+0
- `packages/chord/src/store/read.ts` · `Keeper`+0、`BETWEEN`+0、`UNCHANGED`+0
- `packages/chord/src/store/read-index.ts` · `ReadIndex`+0
- `packages/chord/src/store/shared-read.ts` · `sharedRead`+0、`SharedReads`+0、`SharedRead`+0
- `packages/chord/src/store/window.ts` · `Window`+0、`outcomeOf`+0
- `packages/chord/src/store/window-rows.ts` · `WindowView`+0、`WindowRows`+0、`NO_ROWS`+0
- `packages/chord/src/store/decoded-rows.ts` · `DecodedRows`+0
- `packages/chord/src/store/ranged.ts` · `Ranged`+0
- `packages/chord/src/store/live-query.ts` · `checkLiveQuery`+0、`LiveQuery`+0
- `packages/chord/src/store/open-query.ts` · `OpenQuery`+0
- `packages/chord/src/store/skip.ts` · `Change`+0、`KeyedChange`+0、`skips`+0
- `packages/chord/src/store/page.ts` · `StoredPage`+0、`readPage`+0
- `packages/chord/src/store/cache.ts` · `CachedRead`+0、`CachedTable`+0、`CachedIndex`+0、`CachedOrdered`+0、`TableCache`+0、`CacheSpec`+0、`MappedSpec`+0
- `packages/chord/src/store/cache-index.ts` · `NO_ROWS`+0、`EqKey`+0、`heldConditions`+0、`OneRow`+0、`CacheIndex`+0、`prefixesOf`+0、`mirroredIndex`+0
- `packages/chord/src/store/cache-ordered.ts` · `NO_ORDERED_ROWS`+0、`OrderedIndex`+0
- `packages/chord/src/store/cache-overlay.ts` · `Overlay`+0、`CacheView`+0
- `packages/chord/src/store/cache-step.ts` · `stageChangedKeys`+0、`CacheRefresh`+0
- `packages/chord/src/store/cache-commit.ts` · `CommitChanges`+0、`tellOwners`+0、`CommitFeed`+0
- `packages/chord/src/store/cache-check.ts` · `CheckRead`+0、`VIEW_AT`+0、`stageCheck`+0
- `packages/chord/src/store/caches.ts` · `Caches`+0
- `packages/chord/src/store/table-evolve.ts` · `TableTailEditor`+0、`TableEditor`+0、`evolveTable`+0、`AddedColumn`+0、`EvolveOptions`+0、`PatchOf`+0
- `packages/chord/src/store/table-migration.ts` · `MIGRATION_CHUNK`+0、`patchSet`+0
- `packages/chord/src/store/table-writes.ts` · `jsonVersions`+0、`recordedVersions`+0、`stageTable`+0、`stageIndex`+0、`stageEdit`+0、`stagePut`+0、`stageUpdate`+0、`stageDelete`+0
- `packages/chord/src/store/applier.ts` · `Diverged`+0
- `packages/chord/src/store/apply-batch.ts` · `applyBatch`+0
- `packages/chord/src/store/step.ts` · `Step`+0
- `packages/chord/src/store/writes.ts` · `StoreWrite`+0
- `packages/chord/src/store/catalog.ts` · `TableRecord`+0、`readCatalog`+0、`writeCatalog`+0
- `packages/chord/src/store/allocator.ts` · `FIRST_ID`+0、`IdAllocator`+0
- `packages/chord/src/store/engine.ts` · `DocumentAddress`+0、`DocumentHistory`+0、`DocumentRecord`+0、`DocumentBase`+0、`DocumentContent`+0、`RevisionContent`+0、`DocumentRevision`+0、`DocumentWrite`+0、`StoredDocument`+0、`DocumentPoint`+0、`createDocument`+0、`changeDocument`+0
- `packages/chord/src/store/host-data.ts` · `HostImportOptions`+0、`HostDataCounts`+0、`HostArchive`+0、`HostTable`+0、`exportHostData`+0、`HostCommit`+0、`HostImportPlan`+0、`tablesToMigrate`+0、`tableOwner`+0
- `packages/chord/src/store/export.ts` · `EXPORT_PAGE`+0、`ExportSelection`+0、`StoreExport`+0、`hostColumn`+0
- `packages/chord/src/store/import.ts` · `importStore`+0、`each`+0
- `packages/chord/src/store/import-migration.ts` · `migrateRows`+0
- `packages/chord/src/store/archive.ts` · `ARCHIVE_FORMAT`+0、`ArchiveManifest`+0、`ArchivePart`+0、`checkPart`+0、`checkWrite`+0
- `packages/chord/src/store/jsonl.ts` · （`encodeJsonl`/`decodeJsonl` 均为 `async function*`，verify 不解析生成器，此处省略；真身在 11/28 行）
- `packages/chord/src/store/outbox.ts` · `OUTBOX_FORMAT`+0、`OutboxCommit`+0、`Outbox`+0
- `packages/chord/src/store/schema.ts` · `TABLES`+0、`STORE_SCHEMA`+0
- `packages/chord/src/store/claims.ts` · `Claims`+0
- `packages/chord/src/store/interner.ts` · `Interner`+0
- `packages/chord/src/store/json-column.ts` · `JsonColumnSchema`+0、`json`+0、`JsonColumn`+0
- `packages/chord/src/store/host-column.ts` · `HostColumnSchema`+0、`host`+0、`HostColumn`+0
- `packages/chord/src/store/text.ts` · `compareText`+0、`storedText`+0、`prefixUpperBound`+0
- `packages/chord/src/store/refusal.ts` · `Refusal`+0
- `packages/chord/src/store/table-changes.ts` · `TableChanges`+0
- `packages/chord/src/store/table-history.ts` · `TableEdit`+0、`AlterEdit`+0、`DataStep`+0、`Migration`+0、`TablePlan`+0、`planTable`+0、`historyOf`+0（无 `TableHistory` 类，是 `planTable`/`historyOf` 函数）
- `packages/chord/src/store/columns.ts` · `COLUMN_NAME`+0、`describeColumns`+0、`checkColumnName`+0
- `packages/chord/src/store/column-set.ts` · `defineColumns`+0、`ColumnSet`+0、`checkExposes`+0
- `packages/chord/src/store/adapter.ts` · `DecodedRow`+0、`StoreOwnerTables`+0、`OwnerTable`+0
- `packages/chord/src/store/sql.ts` · `quote`+0、`tableSqlName`+0、`createTableSql`+0、`columnSql`+0、`recordedPut`+0、`createIndexSql`+0、`dropIndexSql`+0、`TableSql`+0
- `packages/chord/src/store/evaluate.ts` · `matches`+0、`compareScalar`+0、`applySet`+0
- `packages/chord/src/host/cached-table.ts` · `AttemptCaches`+0（`CachedTableStore` 不存在；真身为 host 层缓存尝试，见 doc 14）
