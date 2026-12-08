# 12-chord-总览与架构.md

> 文档库：docs/sourceReader/ · 第 12 篇（共 21 篇计划，形态 A 四层，P1-chord 第 1 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L2 包级总览之三——`@earendil-works/chord`（v2 实验性，durable 的地基）
> 关联：11 篇把 chord 列为「支撑包」但只写了一句；本篇是 chord 的完整总览；13–20 篇按子目录逐块深潜（函数级）。

## Why：为什么需要 chord

chord 是 Pi monorepo 里**跨进程对象系统**的地基：它定义「对象怎么跨进程存活、插件怎么热重载、数据怎么落地」，是 `durable`（分布式持久层）直接依赖的地基包（durable 71 个文件 import `@earendil-works/chord`，env 3 个；全库 310 个文件 import 它）。

它解决一个具体问题：**一个应用由多个进程组成（一个 server、若干 worker、若干浏览器 tab / TUI），这些进程里的对象要互相调用、共享数据、并在插件更新时不中断**。chord 提供的不是「ORM」或「RPC 框架」，而是这套跨进程模型的**全部规则**——规则书是 `docs/design.md`（5230 行）+ `docs/decisions.md`（决策日志，4994 行）+ `docs/slices.md`（构建计划，806 行）。

## What：chord 是什么、边界、核心概念

### 核心概念（design.md §2 的完整概念表）

| 概念 | 是什么（大白话） | 锚点 |
|---|---|---|
| **host** | 一个参与者（一个进程 / 一个 tab / 一个 Durable Object）：逻辑身份 + 化身 | design.md §3 |
| **link** | 两个 host 之间的连接 | design.md §3 |
| **host kind / address** | 可寻址 host 的类型化描述 / 某一种 kind 的一个 host（如 `Session({ id })`） | design.md §3 |
| **facet** | 一个插件对一种 host 的**声明**：提供哪些类型、向注册表贡献什么；无状态无行为 | design.md §16 |
| **object type** | 一个契约：名字、params（选实例）、host 地址、members（状态与方法）、版本 | design.md §5 |
| **object** | 每个 (type, params, principal key) 一个实例；`local` 的按 (type, params) 一个 | design.md §6 |
| **principal** | 谁在调用；由 link 盖章、由应用定型；对象按 principal key 保存 | design.md §4 |
| **reference** | `get` 返回的东西；保持对象存活；await 后 live + hydrated；本地与跨 link 一致 | design.md §7 |
| **event member** | 对象发出的 JSON 值（`self.events`），发给绑定到它（emit 前）的 reference 一次，不留存 | design.md §2 |
| **document** | 对象拥有的、在事务里写入的命名 JSON 值 | design.md §9 |
| **derive** | 从 watchables 计算出的值 | design.md §12 |
| **named query** | store 以名字提供的查询，参数 schema 在契约里（`queries` / `self.queries`） | design.md §11 |
| **live query** | 由提交保持最新的行：owner 自己的窗口（`self.query`），或 store 所在 host 上任何对象的命名查询（`self.liveQuery`） | design.md §11 |
| **list** | 命名查询或有序 member，屏幕加载更多用的；从顺序起点读到一端（`self.list`） | design.md §11 |
| **ordered member** | provider 在内存里按声明的全序保存的行，list 读取（`ordered(Row,{key,order})`、`self.ordered`） | design.md §11 |
| **cached table** | 表行由 commit step 保存在内存里、按声明的索引归档（`byEq`/`byPrefix`）和有序索引，同步读（`self.cache`） | design.md §10 |
| **cached member** | owner 缓存（行、key、读者可读的索引）的记录，host 上其它对象在 step check 里读（`cached(cachedFacts(...))`） | design.md §5/6 |
| **step check** | 事务声明的函数，在其 commit step 里对缓存运行；抛错即拒绝提交 | design.md §6 |
| **column set** | 表契约声明的列集合，供其它插件做条件与 join（`defineColumns`） | design.md §10 |
| **probe** | 提交用来问「写入的行是否可能在某读里」的键化语句，在重跑读之前运行 | design.md §10 |
| **admission** | 远程类型或路由在构建/启动前的决定：给工厂的类型化值，或拒绝 | design.md §3/6 |
| **native** | 用 `self.open` 打开的 OS 级值；只能在对象里 | design.md §13 |
| **routine** | 对象的常驻行为：`self.on(source, fn)`、`self.onLive(fn)` | design.md §14 |
| **job** | 调用启动、比调用长寿的属主工作：intent、run、finish；每次运行可选状态 document | design.md §15 |
| **registry** | owner 的扩展点：每个贡献者一条贡献，由 owner 组合 | design.md §17 |
| **shared store** | 持有共享数据一次的 `local` 对象，背后是按 principal 的 `remote` 视图 | design.md §2 |
| **ctx** | 每次调用：取消、principal、调用作用域的 reference | design.md §8 |
| **revision** | (server 化身, 序列号)：host 运行的完整代码集 | design.md §2 |

### 边界

- **不提供**：HTTP 服务框架（那是 `/http` 子路径的 fetch handler）、ORM（那是 store 层的表/查询）、UI 组件库（那是 `/surfaces` `/web` `/react` `/tui` 子路径的客户端面）。
- **chord v2 是实验性**：`docs/design.md` 开头明确「everything is decided unless marked Decision needed」，且 `apps/p2/docs/target-design.md` 已被它取代——**文档按当前 `adrian` 分支快照写，后续 v2 演进会漂移**。
- **依赖极少**：`packages/chord/package.json` deps 只有 `@earendil-works/pi-schema`（契约的 JSON Schema 构建器）+ `@earendil-works/pi-telemetry`；`esbuild`/`ws`/`react` 是**可选 peer**，只在对应子路径 import。

### 入口与子路径（真实 `packages/chord/package.json` exports）

根 `@earendil-works/chord` 导出契约构建器（`local`/`remote`/`method`）、错误（`ChordError`/`isChordError`）、host/facet（`createHost`/`defineFacet`）、文档（`defineDocument`）、derive/native（`constant`/`mapShared`）、routine/job（`defineJob`）、link（`memoryLinkPair`/`ipcLink`/`webSocketLink`）、注册表（`defineRegistry`）、store（`openStore`/`defineTable`/查询/导出导入）、客户端面共享（`Themes`/`ThemeChoice`/`WebScripts`/`TuiScripts`/`defineMessages`/`Translations`/`LocaleChoice`/`formatTime`/`formatNumber`）。

真实子路径（26 个，`packages/chord/package.json` `exports` 全列出）：

| 子路径 | 导出 | 跑在哪 |
|---|---|---|
| `/http` | `createHttp`（fetch handler，由 routes + wraps + sockets 插件贡献到 `Http` registry 构成）、`Authenticators`、安全基线默认开、`nodeRequest`、links endpoint | Node |
| `/workers` | `createWorkers`（每个 host kind 地址一个 forked worker，按需启动、空闲停）、`workerMain`、`processLock` | Node |
| `/compression` | `nodeCompression`（`createHost({ compression })` 的同步压缩器，>16 KiB JSON 部分 deflate） | Node |
| `/workers/child` | worker 侧单独：`workerMain`、`processLock`，不带 esbuild | Node |
| `/plugins` | 插件发现、esbuild 构建（`buildFacet`）、求值、watcher、rollout、`createPlugins`、`installPlugin`、`testPlugin`、`pluginFile`；`esbuildBuild` | Node |
| `/plugins/runtime` | `createPluginRuntime`：加载已构建插件、不带 esbuild（worker 侧） | Node |
| `/app` | `startServer`/`startWorker`、start-data 对象、sessions、owner 登录、设备配对、files、每地址导出导入、可选插件（users/invites/ephemeral login） | Node |
| `/surfaces` | 客户端面 server 侧：`webSurface`（base bundle、插件脚本、页面）、`tuiSurface`（终端面） | Node |
| `/web` | web 面 browser 侧：`startPage`（app 的 web entry 里）、`followThemes`、`followLanguage` | 浏览器 |
| `/react` | 可选 React 绑定：`HostProvider`/`useHold`/`useWatch`/`useRefState`/`useLive`/`useRegistry`/`usePageState`/`useMessages`/`watchStore` | 浏览器 |
| `/tui` | 终端面 sandbox 侧：`startTerminalRuntime`、`BridgeTerminal`、`TerminalTheme`、`TuiScope` | Node（沙箱） |
| `/tui/launcher` | 终端 launcher（可信侧）：`startTerminal`、`requireSandboxNode` | Node |
| `/context` | 显式取消/遥测/调用值：`BACKGROUND_CONTEXT`/`withCancel`/`withAbortSignal`/`withoutAbortSignal`/`withTelemetry`/`traceIn`/`withContextValue`/`awaitWithContext` | Node+浏览器 |
| `/delta` | 事务 JSON tracker、结构 diff、不可变 apply、操作批的 wire 编解码 | Node+浏览器 |
| `/json` | `JsonValue`/`JsonRepresentation`/`copyJson`/`isJsonValue` | Node+浏览器 |
| `/watch` | `Watchable`/`WatchHandle`/`NativeWatchable`/`NativeWatchHandle`/`WatchCall`/`NativeWatchCall`/`WatchEnd` + 实现 `Watch`/`NativeWatch` | Node+浏览器 |
| `/output` | 有界输出流与节奏化进度：`OutputBuffer`（head/tail 窗口，`OutputLimits`/`OutputSkip`）、`boundOutput`、`sanitizeOutput`、`utf8ByteLength`、`Progress` | Node+浏览器 |
| `/telemetry-sqlite` | `createSqliteTelemetry(db,{retentionMs?,maxQueuedSpans?})`：缓冲记录 + 后端无关的 `TelemetryStore` 查询 | 任意 SQLite adapter |
| `/sqlite` | 可移植 `SqliteDatabase`/`SqliteExecutor`/`SqliteValue`、原子 `applySqliteMigrations(db,migrations,{table})`、`validateSqliteSchemaPrefix`、`BOUND_LIMIT` | 任意 SQLite adapter |
| `/sqlite/node` | `NodeSqliteDatabase`/`openNodeSqliteDatabase`/`NodeSqliteDatabaseOptions` | Node |
| `/sqlite/cloudflare` | `DurableObjectSqliteDatabase` + 结构 `DurableObjectSqliteStorage` 绑定类型 | Cloudflare DO |
| `/sync` | 实验性同步：store 的 outbox 提交上传到远端 slot（`uploadSession`）、另一副本应用（`pullSession`）、折进快照（`foldSession`）、`FlushScheduler`、remote/sync-state 接口、目录版（dev/tests 用 `SyncFileSystem`） | Node+浏览器 |

> `esbuild`/`ws`/`react` 是可选 peer；`/app` 用除 react 外全部。

## How：子目录全景（13–20 篇的分布地图）

`packages/chord/src/` 共 **369 个逻辑文件 / 86,593 行**，21 个子目录。按功能聚成 8 篇：

| 篇 | 子目录（文件数） | 功能 | 对应 design.md 节 |
|---|---|---|---|
| **13** | contracts(19) + data(9) + documents(13) | 契约构建器 / 数据（JSON+bytes）/ 文档抽象 | §2,5,9 |
| **14** | host(60) | 宿主抽象：hosts/facets/objects/natives/references 与失败重试 | §3,6,7,13 |
| **15** | store(60) | 存储后端适配 / 提交队列 / 分组提交 / 迁移 / 导出 | §10 |
| **16** | node(80) | 运行时节点：app/plugins/workers/http/surfaces/tui 装配 | §18,21,23 |
| **17** | jobs(10) + link(13) + registries(7) | 任务 / 连接 / 注册表 | §3,15,17 |
| **18** | state(11) + delta(7) + remote(11) | 状态 / 增量 / 远程对象 | §11,22 |
| **19** | surfaces(18) + web(7) + tui(8) + react(3) | 客户端面（浏览器/终端/React） | §23 |
| **20** | sqlite(6) + telemetry-sqlite(4) + telemetry-ingest(5) + context(2) + sync(8) | 存储后端 / 遥测 / 取消 / 同步 | §10,22,29 |

> 每篇沿用 5 段固定结构（Why/What/How/重新实现检查清单/Source References），逐符号 `path:Symbol+偏移` 引用，写完即 `sr_tools.py verify` 闭环。

## 重新实现检查清单（必须保持的客观行为）

1. **契约是运行时值**：`local`/`remote`/`method` 用 pi-schema 的构建器写 JSON Schema；object type = name + params + host + members + version。
2. **factory 只声明，Chord 激活**：`defineFacet((host) => { host.serve(Type, factory) })`；factory 同步、只返回实现。
3. **一律拿 reference，不拿对象**：`host.get(Type, params, ctx)` → live + hydrated 的 reference；`release()` 释放，最后一个 reference 释放则对象结束。
4. **对象按 principal key 保存**：每个 (type, params, principal key) 一个实例；`local` 按 (type, params) 一个。
5. **natives 只在对象里**：OS 级值用 `self.open`，只能经 owner 的方法/状态/registry 条目到其它插件。
6. **错误像断连**：无 request-id 框架；消费者把失败调用当断连处理；reference 自行重新持有。
7. **context 最后**：`self.tx(fn, ctx)`、`handle.change(key, fn, ctx)`、`chord(fn, context)`、`job.start(args, ctx, {key})`——参数、然后 ctx、然后可选参数。
8. **tagged union 一律 `kind`**：状态/结果/结果集按 `kind` 判别，每态只带自己的字段。
9. **reload 不重启**：插件新代码在运行中的 app 里接管；reload 显式（按钮/命令），绝不保存即重载；base code 重启 hosts。
10. **store 的适配器面 @internal**：`DecodedRow`/`OwnerTable`/`StoreOwnerTables`/`applyBatch`/`ChordStore`/`SeriesCommit`/`SeriesResult` 等只供适配器（Durable 的 `StoreStorage`）用，不对外。

## Source References

- `packages/chord/package.json` · `name`+0、`version`+0、`exports`+0、`dependencies`+0、`peerDependencies`+0（真实 26 子路径）
- `packages/chord/README.md` · 入口点表 + 快速开始（`createHost`/`defineFacet`/`local`/`method`/`obj`/`str`/`constant`/`BACKGROUND_CONTEXT`）
- `packages/chord/docs/design.md` · 全文 31 节（§1 目标、§2 概念表、§3 hosts+links、§4 principals、§5 object types、§6 objects、§7 references、§8 ctx、§9 documents、§10 store、§11 kinds of state、§12 derives、§13 natives、§14 routines、§15 jobs、§16 facet、§17 registries、§18 start data、§19 presence、§20 input、§21 reload、§22 wire、§23 optional components、§24 Durable integration、§25 apps、§26 decisions needed、§27 versions、§28 slices、§29 telemetry、§30 cost model、§31 rejected）
- `packages/chord/docs/decisions.md` · 决策日志（历史 + 理由）
- `packages/chord/docs/slices.md` · 构建计划 + carry-over
- `packages/chord/src/index.ts` · 根导出：`export * from contracts/data/documents/host/jobs/link/registries/state/surfaces`；`@internal` store 面（`DecodedRow`/`OwnerTable`/`StoreOwnerTables`/`applyBatch`/`Claimant`/`ChordStore`/`SeriesCommit`/`SeriesResult`/`EncodedRow`/`Order`/`StagedWrite`/`Step`，及 `store/engine.ts` 的 `DocumentAddress`…`writeContent`）；`CHORD_TELEMETRY_SCHEMA`+`ChordSpanName`（`telemetry.ts`）
- `packages/chord/src/telemetry.ts` · `CHORD_TELEMETRY_SCHEMA`+0、`ChordSpanName`+0

> 本篇是总览，不逐符号拆子目录；13–20 篇按上表把 369 个文件逐块函数级深潜。
