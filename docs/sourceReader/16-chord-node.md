# 16-chord-node.md

> 文档库：docs/sourceReader/ · 第 16 篇（共 21 篇计划，形态 A 四层，P1-chord 第 5 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之九——chord 的 node（Node 运行时，含 app/http/plugins/surfaces/tui/workers 六子目录）
> 关联：12 篇总览、14 篇 host；本篇深潜 design.md §13（app 套件）、§11/§12（terminal/plugins）、§14（workers）。

## Why：node 是 chord 的 Node.js 宿主层

chord 的核心（contracts/data/documents/host/store）是**纯 TypeScript**，与平台无关。`node/` 把核心接到 **Node.js 运行时**：

- **app**：`startServer`/`startWorker`——用套件（app kit）起服务器/工作进程。
- **http**：HTTP 服务器（`createHttp`/`HttpListener`/`Router`）、认证、cookie、文件响应、WebSocket 升级。
- **plugins**：插件发现（`discoverPlugins`）、构建（`buildFacet`）、装载（`createPlugins`）、测试（`testPlugin`）、watcher。
- **surfaces**：`webSurface`/`tuiSurface`/`surface-build`——面向 web/tui 的装载面。
- **tui**：`startTerminal`/`filterOutput`/`requireSandboxNode`——可信终端启动器。
- **workers**：`createWorkers`——多工作进程编排（含 lock/control/process）。

一句话：node 回答「chord 在 Node 上怎么起服务器、装插件、起工作进程」。

## What：node 的公开面

各子目录 `index.ts` 是 re-export 桶。**顶层只有 `esbuild.ts`/`compression.ts` 两个文件**（28+25 行）。

| 子目录 | 文件数 | 总行数 | 关键导出 |
|---|---|---|---|
| `app/` | 24 | 4348 | `startServer`、`Server`、`App`、`AppOptions`、`AppApi`、`AppKind`、`AppError`、`startWorker`、`AppInfo`/`WorkerInfo`、`filesFacet`、`Files`/`FilesFolder`、`SignIns`、`Users`、`inviteFacet`、`ARCHIVE_FORMAT` |
| `http/` | 13 | 2725 | `createHttp`、`HttpListener`、`HttpOptions`、`Router`、`HttpRoute`、`HttpSocket`、`HttpRelay`、`HttpContribution`、`HttpFailure`、`HttpRequest`、`HttpResponse`、`nodeRequest`、`cookie`/`readCookie`/`readSignedCookie`、`fileResponse`、`Authenticator`/`Authenticators`、`admit` |
| `plugins/` | 14 | 5362 | `discoverPlugins`、`buildFacet`、`createPlugins`、`testPlugin`、`createPluginRuntime`、`installPlugin`、`PluginError`、`PluginWatcher`、`esbuildBuild` |
| `surfaces/` | 11 | 1161 | `webSurface`、`tuiSurface`、`pageBootstrap`/`pageScripts`、`buildBase`、`SurfaceBuild`、`PublishedScripts`、`served`、`nodeBaseInputs`、`scriptsFacet` |
| `tui/` | 6 | 1431 | `startTerminal`、`filterOutput`、`requireSandboxNode`、`PromptTerminal`、`TerminalCredentials`、`RunningTerminal` |
| `workers/` | 7 | 2292 | `createWorkers`、`Workers`、`WorkersOptions`、`WorkerState`、`WorkersError`、`WorkersBuilt` |

### 顶层文件

- `esbuild.ts`（28 行）：`esbuildBuild`——esbuild 构建适配（Node 运行时提供）。
- `compression.ts`（25 行）：`nodeCompression`——压缩适配。

## How：关键机制拆解

### ① app 套件（app/app.ts）

`Server = hostKind("server")`（app.ts:79）——server 是 hostKind。`startServer(options, context)`（app.ts:335）：
1. `checkOwner(options.principal.owner, options.principal.server, context)`。
2. `openServer(resolve(dataDir), context)`——`layout`/`cookieSecret`/`store`/`lock`。
3. `createSignIns(cookieSecret, {maxEphemeral})`。
4. `createHost({address: Server(), principal: principal.server, store, telemetry, principalAttributes, ...timeouts})`。
5. 装配 `api` 与 facets，`Server` 对象就位。

`AppOptions`（app.ts:136）：`name`/`principal`/`store`/`dataDir`/`api`/`plugins`/`layout`/`limits`/`timeouts`/`onError`/`telemetry`。`AppKind`（95）：`{platform:"node"|"browser", packages?}`。`AppError`（124）。`AppLimits`（211）/`AppTimeouts`（224）/`AppWeb`（231，`Pick<WebSurfaceOptions,"entry"|"conditions"> & Omit<WebRoutesOptions,"routes">`）/`AppPlugins`（234）。

`startWorker(options)`（app/worker.ts）：worker 入口模块调用——`workerMain` + 套件 API/kinds。

### ② 用户/文件/登录（app/users.ts / files.ts / sign-ins.ts）

- `Users`：`local("chord.app.users", ...)`（users.ts:17）。
- `Files`（files.ts:93）/`FilesFolder`（157）：`local("chord.app.files", ...)`——`filesFacet` 聚合。
- `SignIns`（sign-ins.ts:43）：`local("chord.app.sign-ins", ...)`；`SIGN_IN_COOKIE`、`SignInKind`、`SignInInfo`。
- `inviteFacet`（invite.ts）/`ephemeralLoginFacet`（ephemeral.ts）/`appInfoFacet`/`workerInfoFacet`（info.ts）。

### ③ HTTP（http/http.ts）

`createHttp<P>(options, context)`（http.ts:110）——`HttpListener`（`local("chord.http.listener", {version:1, params:{}, members:{}})`，http.ts:119）。`HttpOptions`（44）/`LinksOptions`（60）/`HttpError`（72）/`HookName="authenticate"|"relay"|"links.options"|"links.opened"`（82）/`HttpComponent`（85）。

`router.ts`：`HttpRoute`（13，`(req, ctx) => Promise<HttpResponse>`）、`HttpRouteOptions`（20）、`WrapPhase="observe"|"headers"|"transform"`（28）、`HttpWrap`（31）、`HttpSocket`（49）、`WebSocketHandle=WebSocket`（55）、`HttpRelay`（61）、`HttpContribution`（67）、`Router`（92）。

`node.ts`：`ListenAddress`（16）/`NodeListener` 类（31）/`NodeIncoming` 类（83）/`NodeRequest`（146）/`nodeRequest`（157）/`connectionOf`（189）。

### ④ 认证与准入（http/admission.ts / authenticate.ts / cookies.ts）

`admit`（admission.ts:46）——`Admitted`/`Refused`（24/36）、`Provenance`（11）、`Connection`（17）、`refused`（84，type guard）、`isForeign`（92）、`isNavigation`（102）、`originAccepted`（113）。

`Authenticator`（authenticate.ts:12）/`Authenticators = defineRegistry<...>`（21）。`cookie`（cookies.ts:25）/`readCookie`（44）/`readSignedCookie`（52）/`CookieOptions`（9）。

### ⑤ 插件（plugins/）

- **发现**：`discoverPlugins`（discover.ts:96）、`installedRoot`（29）、`PluginRoot`（26）、`Plugin`（49）、`DiscoveryProblem`（72）、`Discovery`（80）、`discoveryIo`（126）、`listPluginRoot`（157）、`mergeRootListings`（183）、`discoverRepository`（207）、`facetKey`（232）、`samePlugin`（250）、`pluginListing`（499）。
- **构建**：`buildFacet`（build.ts，`AppApi` 27/`BuildOptions` 30/`BuildInput` 47/`BuiltFacet` 50）、`inside`（709）。
- **装载**：`createPlugins`（plugins.ts:222，`Plugins` 接口 125、`PluginsOptions` 41、`KindDefinition` 75、`PluginsError` 78、`Built` 92、`RolloutHost` 103、`RolloutStep` 109、`RolloutResult` 116、`AppliedChanges` 122）。
- **测试**：`testPlugin`（testing.ts，`TestPluginOptions` 37/`TestedPlugin` 62）。
- **运行时**：`createPluginRuntime`（runtime.ts:97，`PluginRuntime` 63/`PluginScript` 19/`RuntimeLoad` 55/`PluginError` 27）。
- **安装**：`installPlugin`/`installDependencies`（install.ts，`InstallOptions` 24/`InstallPluginOptions` 27/`PluginSource` 33）。
- **watcher**：`PluginWatcher` 类（watcher.ts:114，`PluginsState` 63/`WatcherOptions` 86）。
- **指纹**：`fingerprints.ts`——`FileLook`（13）/`Listed`（20）/`DirectoryState`（30）/`MISSING`/`UNLISTED`（33/36）。
- **内容读取**：`ContentReads` 类（content-reads.ts:53）、`ContentRead`（17）、`Listing`（29）、`entriesNow`（203）、`identityOf`（229）。
- **CSS 模块**：`ScopedCss`（css-modules.ts:16）/`SCOPED_CSS`（19）。
- **求值**：`evaluateFacet`（evaluate.ts:33）、`BuiltScript`（27）、`pluginFile`（66）、`PLUGINS_SPECIFIER`（71）、`HostPackages`（21）。

### ⑥ 面（surfaces/）

- **web**：`webSurface`（web.ts:94）、`WEB_PREFIX="/_chord/web/"`（86）、`pageBootstrap`（181）、`pageScripts`（192）、`PageAssets`、`WebSurface`、`WebSurfaceOptions`、`WebRoutesOptions`。
- **tui**：`tuiSurface`（tui.ts:59）、`TUI_PREFIX="/_chord/tui/"`（51）、`TuiStart`、`TuiSurface`、`TuiSurfaceOptions`。
- **构建**：`SurfaceBuild` 类（surface-build.ts:39）、`SurfaceBuilt`、`buildBase`（bundle.ts:47）、`processConditions`（122）、`conditionsOf`（127）、`BaseBundle`/`BasePlatform`/`BaseResolution`。
- **发布**：`PublishedScripts` 类（published.ts:43）。
- **服务**：`served`（served.ts:11）、`JAVASCRIPT`（25）/`CSS`（28）/`ASSET_EXTENSIONS`（36）、`ServedFile`。
- **基础**：`nodeBaseInputs`（node-base.ts:27）、`editedSince`（59）、`scanHere`（76）、`GONE`（43）/`EDITED`（46）。
- **当前**：`scriptsFacet`（current.ts:33）。

### ⑦ 终端（tui/）

- `startTerminal(options)`（launcher.ts:101）——可信启动器：签名入、拉终端。`TerminalOptions`（24）、`RunningTerminal`（42，`{exited: Promise<number>, stop()}`）、`terminalFile`（52）。
- `filterOutput`（filter.ts）。
- `requireSandboxNode`（sandbox.ts）。
- `PromptTerminal`（actions.ts）、`TerminalCredentials`（credentials.ts）。

### ⑧ 工作进程（workers/）

`createWorkers<P,N,Q>(options)`（workers.ts:183）——`Workers` 接口（139）、`WorkersOptions`（41）、`WorkerState`（95）、`WorkersError`（105）、`WorkersBuilt`（134）。子文件：`main.ts`（310，入口）、`base.ts`（234）、`lock.ts`（186）、`control.ts`（128）、`process.ts`（116）、`runs.ts`（61）、`child.ts`（24）。

## 重新实现检查清单（必须保持的客观行为）

1. `startServer`：先 `checkOwner`、`openServer`（layout/cookieSecret/store/lock），再 `createSignIns`、`createHost`，最后装配 api/facets。
2. `Server = hostKind("server")`；`AppKind.platform` 只能是 `"node"|"browser"`。
3. `createHttp` 建 `HttpListener`（`local("chord.http.listener", {version:1, params:{}, members:{}})`）；`HookName` 四值。
4. `admit` 返回 `Admitted|Refused`；`refused` 是 type guard；`originAccepted` 决定跨域请求准入。
5. `discoverPlugins` 产 `Discovery`（plugins+problems）；`buildFacet` 产 `BuiltFacet`；`createPlugins` 产 `Plugins`（含 rollout）。
6. `webSurface`/`tuiSurface` 产对应 surface；`WEB_PREFIX="/_chord/web/"`、`TUI_PREFIX="/_chord/tui/"`。
7. `startTerminal` 返回 `RunningTerminal`（`exited: Promise<number>`、`stop()`）。
8. `createWorkers` 产 `Workers`（`WorkerState`/`WorkersError`/`WorkersBuilt`）。
9. `esbuildBuild`/`nodeCompression` 是 Node 平台适配（核心层不依赖平台）。

## Source References

- `packages/chord/src/node/esbuild.ts` · `esbuildBuild`+0
- `packages/chord/src/node/compression.ts` · `nodeCompression`+0
- `packages/chord/src/node/app/app.ts` · `Server`+0、`AppApi`+0、`AppKind`+0、`AppWorkerKind`+0、`AppError`+0、`AppOptions`+0、`AppLimits`+0、`AppTimeouts`+0、`AppWeb`+0、`AppPlugins`+0、`startServer`+0
- `packages/chord/src/node/app/worker.ts` · `startWorker`+0、`WorkerOptions`+0
- `packages/chord/src/node/app/users.ts` · `defineUsers`+0
- `packages/chord/src/node/app/files.ts` · `Files`+0、`FilesFolder`+0、`filesFacet`+0、`FilesCaps`+0（`FileInfo`/`FileWrite`/`FolderEntry`/`FolderInfo`/`SpaceSummary` re-export 自 `files-index.ts`，`FolderListing` 自 `folder-views.ts`，见下）
- `packages/chord/src/node/app/sign-ins.ts` · `SIGN_IN_COOKIE`+0、`SignInInfo`+0、`SignInKind`+0、`SignIns`+0
- `packages/chord/src/node/app/invite.ts` · `inviteFacet`+0
- `packages/chord/src/node/app/ephemeral.ts` · `EphemeralUser`+0、`ephemeralLoginFacet`+0
- `packages/chord/src/node/app/info.ts` · `AppInfo`+0、`appInfoFacet`+0、`WorkerInfo`+0、`workerInfoFacet`+0
- `packages/chord/src/node/app/layout.ts` · `privateDirectory`+0、`privateStore`+0
- `packages/chord/src/node/app/archive.ts` · `ARCHIVE_FORMAT`+0、`ArchiveManifest`+0
- `packages/chord/src/node/app/blobs.ts` · `Blobs`+0
- `packages/chord/src/node/app/pairing.ts` · `PairingStarter`+0、`PairingLimits`+0、`Pairings`+0、`PAIR_PATH`+0
- `packages/chord/src/node/app/uploads.ts` · `Finished`+0、`Uploads`+0
- `packages/chord/src/node/app/sync-directory.ts` · `flushDir`+0
- `packages/chord/src/node/app/tar.ts` · `TarEntry`+0、`TarRead`+0（`writeTar`/`readTar` 均为 `async function*`，verify 不解析生成器，此处省略；真身在 18/91 行）
- `packages/chord/src/node/app/owner.ts` · `OwnerLink`+0、`OWNER_PATH`+0、`ownerFacet`+0、`fragmentPage`+0
- `packages/chord/src/node/app/secrets.ts` · `newToken`+0、`hashToken`+0、`matchesHash`+0、`secretFile`+0
- `packages/chord/src/node/app/folder-views.ts` · `FolderListing`+0、`ListingReader`+0、`FolderViews`+0
- `packages/chord/src/node/app/files-index.ts` · `FileInfo`+0、`FolderInfo`+0、`FolderEntry`+0、`SpaceSummary`+0
- `packages/chord/src/node/app/files-copy.ts` · `copyFiles`+0
- `packages/chord/src/node/app/data.ts` · `HostData`+0、`addressParam`+0、`hostDataFacet`+0
- `packages/chord/src/node/app/ephemeral-sign-ins.ts` · `EPHEMERAL_GRACE_MS`+0、`EphemeralSignIns`+0
- `packages/chord/src/node/app/files-entry.ts` · （re-export 桶：`Files`/`FilesFolder`/`filesFacet`/`copyFiles`/`privateDirectory`/`privateStore`/`flushDir`，真身见各子文件）
- `packages/chord/src/node/http/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/node/http/http.ts` · `HttpOptions`+0、`LinksOptions`+0、`HttpError`+0、`HookName`+0、`HttpComponent`+0、`createHttp`+0、`HttpListener`+0
- `packages/chord/src/node/http/router.ts` · `HttpRoute`+0、`HttpRouteOptions`+0、`WrapPhase`+0、`HttpWrap`+0、`HttpSocket`+0、`HttpSocketOptions`+0、`WebSocketHandle`+0、`HttpRelay`+0、`HttpContribution`+0、`Router`+0
- `packages/chord/src/node/http/node.ts` · `ListenAddress`+0、`Served`+0、`Handler`+0、`NodeListener`+0、`NodeIncoming`+0、`WireRefusal`+0、`NodeRequest`+0、`nodeRequest`+0、`connectionOf`+0
- `packages/chord/src/node/http/admission.ts` · `Provenance`+0、`Connection`+0、`Admitted`+0、`Refused`+0、`admit`+0、`HeaderSource`+0、`refused`+0、`isForeign`+0、`isNavigation`+0、`originAccepted`+0
- `packages/chord/src/node/http/authenticate.ts` · `Authenticator`+0、`AuthenticatorEntry`+0、`Authenticators`+0
- `packages/chord/src/node/http/cookies.ts` · `CookieOptions`+0、`cookie`+0、`readCookie`+0、`readSignedCookie`+0
- `packages/chord/src/node/http/file.ts` · `FileResponseOptions`+0、`fileResponse`+0
- `packages/chord/src/node/http/headers.ts` · `AnswerHeaders`+0、`Nonces`+0、`DefaultHeaders`+0
- `packages/chord/src/node/http/incoming.ts` · `Incoming`+0、`webIncoming`+0、`isForwarding`+0
- `packages/chord/src/node/http/request.ts` · `HttpRequest`+0、`HttpFailure`+0、`WebRequest`+0、`splitUrl`+0
- `packages/chord/src/node/http/response.ts` · `HttpResponse`+0、`Answer`+0、`ResponseFailure`+0、`answerOf`+0、`errorAnswer`+0、`webResponse`+0
- `packages/chord/src/node/http/upgrades.ts` · `Admission`+0、`LinkOptions`+0
- `packages/chord/src/node/plugins/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/node/plugins/discover.ts` · `PluginRoot`+0、`installedRoot`+0、`PluginPackage`+0、`Plugin`+0、`DiscoveryProblem`+0、`Discovery`+0、`discoverPlugins`+0、`discoveryIo`+0、`listPluginRoot`+0、`mergeRootListings`+0、`discoverRepository`+0、`facetKey`+0、`facetKeys`+0、`samePlugin`+0、`pluginListing`+0
- `packages/chord/src/node/plugins/build.ts` · `AppApi`+0、`BuildOptions`+0、`BuildInput`+0、`BuiltFacet`+0、`inside`+0
- `packages/chord/src/node/plugins/plugins.ts` · `PluginsOptions`+0、`KindDefinition`+0、`PluginsError`+0、`Built`+0、`RolloutHost`+0、`RolloutStep`+0、`RolloutResult`+0、`AppliedChanges`+0、`Plugins`+0、`createPlugins`+0
- `packages/chord/src/node/plugins/testing.ts` · `TestPluginOptions`+0、`TestedPlugin`+0、`testPlugin`+0
- `packages/chord/src/node/plugins/runtime.ts` · `PluginScript`+0、`PluginError`+0、`RuntimeLoad`+0、`PluginRuntime`+0、`createPluginRuntime`+0
- `packages/chord/src/node/plugins/install.ts` · `InstallOptions`+0、`InstallPluginOptions`+0、`PluginSource`+0、`installDependencies`+0、`installPlugin`+0
- `packages/chord/src/node/plugins/watcher.ts` · `PluginsState`+0、`MarkSnapshot`+0、`DiscoverySnapshot`+0、`WatcherOptions`+0、`PluginWatcher`+0
- `packages/chord/src/node/plugins/fingerprints.ts` · `FileLook`+0、`Listed`+0、`Omitted`+0、`DirectoryState`+0、`MISSING`+0、`UNLISTED`+0
- `packages/chord/src/node/plugins/content-reads.ts` · `ContentRead`+0、`Listing`+0、`ContentReads`+0、`entriesNow`+0、`identityOf`+0、`outOfDescriptors`+0
- `packages/chord/src/node/plugins/css-modules.ts` · `ScopedCss`+0、`SCOPED_CSS`+0
- `packages/chord/src/node/plugins/evaluate.ts` · `HostPackages`+0、`EvaluateOptions`+0、`BuiltScript`+0、`evaluateFacet`+0、`pluginFile`+0、`PLUGINS_SPECIFIER`+0
- `packages/chord/src/node/plugins/stack.ts` · `mapStack`+0
- `packages/chord/src/node/plugins/base-inputs.ts` · `BaseInputs`+0
- `packages/chord/src/node/surfaces/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/node/surfaces/web.ts` · `WEB_PREFIX`+0、`webSurface`+0、`pageBootstrap`+0、`pageScripts`+0、`PageAssets`+0、`WebRoutesOptions`+0、`WebSurface`+0、`WebSurfaceOptions`+0
- `packages/chord/src/node/surfaces/tui.ts` · `TUI_PREFIX`+0、`tuiSurface`+0、`TuiStart`+0、`TuiSurface`+0、`TuiSurfaceOptions`+0
- `packages/chord/src/node/surfaces/surface-build.ts` · `SurfaceBuild`+0、`SurfaceBuilt`+0
- `packages/chord/src/node/surfaces/bundle.ts` · `BaseBundle`+0、`BasePlatform`+0、`BaseResolution`+0、`buildBase`+0、`buildHere`+0、`processConditions`+0、`conditionsOf`+0
- `packages/chord/src/node/surfaces/published.ts` · `PublishedScripts`+0
- `packages/chord/src/node/surfaces/served.ts` · `served`+0、`ServedFile`+0、`JAVASCRIPT`+0、`CSS`+0、`mimeOf`+0、`ASSET_EXTENSIONS`+0
- `packages/chord/src/node/surfaces/node-base.ts` · `nodeBaseInputs`+0、`GONE`+0、`EDITED`+0、`editedSince`+0、`scanHere`+0
- `packages/chord/src/node/surfaces/base-process.ts` · `inBaseChild`+0、`failureOf`+0
- `packages/chord/src/node/surfaces/base-child.ts` · （无导出——它是 `base-process.ts` 的 IPC 子进程入口，`process.once("message")` 自执行；`BaseChild` 不存在）
- `packages/chord/src/node/surfaces/current.ts` · `scriptsFacet`+0
- `packages/chord/src/node/tui/index.ts` · （re-export 桶；真身在各子文件，见下）
- `packages/chord/src/node/tui/launcher.ts` · `TerminalOptions`+0、`RunningTerminal`+0、`terminalFile`+0、`startTerminal`+0
- `packages/chord/src/node/tui/sandbox.ts` · `requireSandboxNode`+0
- `packages/chord/src/node/tui/actions.ts` · `PromptTerminal`+0
- `packages/chord/src/node/tui/credentials.ts` · `TerminalCredentials`+0
- `packages/chord/src/node/tui/filter.ts` · `filterOutput`+0
- `packages/chord/src/node/tui/pipe.ts` · `MAX_PIPE_FRAME`+0、`launcherFrame`+0、`startFrame`+0、`FrameReader`+0
- `packages/chord/src/node/workers/index.ts` · （re-export 桶；真身在 `workers.ts`/`child.ts`，见下）
- `packages/chord/src/node/workers/workers.ts` · `WorkersOptions`+0、`WorkerState`+0、`WorkersError`+0、`WorkersBuilt`+0、`Workers`+0、`createWorkers`+0
- `packages/chord/src/node/workers/main.ts` · `WorkerStart`+0、`WorkerPlugins`+0、`WorkerResult`+0、`WorkerMainOptions`+0、`workerMain`+0
- `packages/chord/src/node/workers/base.ts` · `WorkerBase`+0、`buildWorkerBase`+0
- `packages/chord/src/node/workers/lock.ts` · `ProcessLock`+0、`LockAddress`+0、`processLock`+0、`clearStaleLock`+0
- `packages/chord/src/node/workers/control.ts` · `CrossedError`+0、`CrossedReport`+0、`ToWorker`+0、`Runs`+0、`crossed`+0、`crossedReport`+0、`uncrossed`+0、`uncrossedReport`+0
- `packages/chord/src/node/workers/process.ts` · `WorkerProcess`+0
- `packages/chord/src/node/workers/runs.ts` · `StartSet`+0、`startSetOf`+0、`sameStart`+0、`runsAll`+0
- `packages/chord/src/node/workers/child.ts` · （re-export 桶：`workerMain`/`processLock`/`crossed`/`crossedReport`/`uncrossed`/`uncrossedReport`/`sameStart`/`runsAll`，真身见各子文件）
