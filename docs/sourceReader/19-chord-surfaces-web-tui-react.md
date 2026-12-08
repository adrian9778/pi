# 19-chord-surfaces-web-tui-react.md

> 文档库：docs/sourceReader/ · 第 19 篇（共 21 篇计划，形态 A 四层，P1-chord 第 8 篇）
> 代码基准：分支 `adrian` @ `c97e74cb64349b19cae5ce6f11b99f45049c3080`（2026-12-08，工作区干净）
> 层位：L4 函数级解析之十二——chord 的客户端面：surfaces（18 文件）/ web（7 文件）/ tui（8 文件）/ react（3 文件）
> 关联：12 篇总览、16 篇 node；本篇深潜 design.md §11（客户端面）。

## Why：surfaces/web/tui/react 是客户端三面一绑定

node/ 是**服务端**（起服务器/装插件），这组是**客户端**：

- **surfaces**：客户端面的可移植部分——`startClient`（保持连接的客户端）、`keepConnected`（连接循环）、`LoadedFacets`（已装载插件）、themes/translations/language（主题与语言）、`REGISTER`（插件自注册）。
- **web**：浏览器侧（`@earendil-works/chord/web`）——`startPage`、`pageEnvironment`、`followThemes`、`followLanguage`。
- **tui**：终端沙箱侧（`@earendil-works/chord/tui`）——`startTerminalRuntime`、`BridgeTerminal`、`TuiScope`、`SandboxChannel`。
- **react**：React 绑定（`@earendil-works/chord/react`）——`HostProvider`、`useHost`/`useHold`/`useWatch`/`useEvents`/`useRegistry`/`useRefState`/`useLive`/`usePageState`/`useMessages`。

一句话：surfaces 回答「客户端怎么连上并保持连上」，web/tui/react 回答「浏览器/终端/React 怎么消费 chord」。

## What：公开面

### surfaces（18 文件 / 2018 行）

`packages/chord/src/surfaces/index.ts` 导出：`MessageData`/`MessageParam`/`MessageSchema`（自 contracts）、`followActiveLanguage`/`hostLanguage`/`LanguageFollower`、`followActiveTheme`/`ThemeFollower`、`startClient`/`Client`/`ClientError`/`ClientOptions`/`ClientStyles`、`keepConnected`/`ConnectionState`/`LoopEnvironment`/`LoopLink`/`LoopOptions`/`SocketEvents`、`formatNumber`/`formatTime`、`createLanguage`/`Language`/`MessagesReport`、`LoadedFacets`/`LoadedScript`/`Prepared`/`SetEntry`、`LocaleChoice`/`localeChoiceFacet`、`defineMessages`/`Catalog`/`CatalogShape`/`DataKeys`/`MessageArgs`/`Messages`/`MessagesOf`/`MessagesSource`/`MessageValue`/`renderMessage`/`Translator`、`evaluateRegistered`/`ClientModules`/`FacetFunction`/`REGISTER`/`RegisteredScript`/`registeredSource`、`ScriptEntry`/`ScriptSet`/`ScriptsContract`/`ScriptsState`/`TuiScripts`/`WebScripts`、`ThemeChoice`/`themeChoiceFacet`、`activeTheme`/`BASE_ROLES`/`BaseRole`/`ColorDepth`/`FALLBACK_THEMES`/`Theme`/`ThemePick`/`Themes`/`terminalColor`/`themesFacet`/`themeVariables`、`Translation`/`TranslationIndex`/`Translations`/`translationsFacet`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `client.ts`（394） | `startClient`、`Client`、`ClientError`、`ClientOptions`、`ClientStyles` | 客户端 |
| `connection.ts`（213） | `keepConnected`、`ConnectionState`、`LoopEnvironment`、`LoopLink`、`LoopOptions`、`SocketEvents`、`RETRY_INITIAL_MS`/`RETRY_MAX_MS`/`STABLE_MS`/`CONNECT_TIMEOUT_MS`/`STALE_MS`/`WAKE_GRACE_MS` | 连接循环 |
| `loaded.ts`（184） | `LoadedFacets`、`LoadedScript`、`Prepared`、`SetEntry` | 已装载插件 |
| `themes.ts`（136） | `themesFacet`、`Themes`、`Theme`、`BASE_ROLES`、`FALLBACK_THEMES`、`themeVariables`、`activeTheme`、`terminalColor` | 主题 |
| `translations.ts`（122） | `translationsFacet`、`Translations`、`Translation`、`TranslationIndex`、`composeTranslations` | 翻译 |
| `language.ts`（122） | `createLanguage`、`Language`、`MessagesReport`、`inLanguage`、`currentLanguage`、`resolveLocale` | 语言 |
| `active-language.ts`（99） | `followActiveLanguage`、`hostLanguage`、`LanguageFollower` | 活动语言 |
| `active-theme.ts`（72） | `followActiveTheme`、`ThemeFollower` | 活动主题 |
| `preference.ts`（86） | `preferenceContract`、`preferenceFacet`、`PreferenceContract` | 偏好契约 |
| `registered.ts`（77） | `REGISTER`、`evaluateRegistered`、`registeredSource`、`RegisteredScript`、`FacetFunction`、`ClientModules` | 插件自注册 |
| `scripts.ts`（59） | `ScriptEntry`/`ScriptSet`/`ScriptsState`/`WebScripts`/`TuiScripts`/`ScriptsContract` | 脚本契约 |
| `format.ts`（67） | `formatTime`、`formatNumber` | 格式化 |
| `page-state.ts`（56） | `pageState`、`PageState` | 页状态 |
| `live.ts`（26） | `LiveRef`、`liveGrant` | live 引用 |
| `theme-choice.ts`（26） | `ThemeChoice`、`themeChoiceFacet` | 主题选择 |
| `locale-choice.ts`（19） | `LocaleChoice`、`localeChoiceFacet` | 语言选择 |

### web（7 文件 / 562 行）

`packages/chord/src/web/index.ts` 导出：`pageEnvironment`、`followLanguage`、`startPage`/`PageOptions`、`followThemes`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `page.ts`（145） | `startPage`、`PageOptions` | 页面启动 |
| `styles.ts`（234） | `PageStyles`（实现 `ClientStyles`） | 页面样式 |
| `scripts.ts`（66） | `PageScripts`、`PageBootstrap` | 页面脚本 |
| `themes.ts`（38） | `followThemes` | 跟随主题 |
| `environment.ts`（37） | `pageEnvironment` | 页面环境 |
| `language.ts`（35） | `followLanguage` | 跟随语言 |

### tui（8 文件 / 769 行）

`packages/chord/src/tui/index.ts` 导出：`LiveRef`/`PageState`（自 surfaces）、`Bridge`/`BridgeRequest`/`BridgeStart`/`LauncherMessage`/`SandboxMessage`、`startTerminalRuntime`/`TerminalRuntime`/`TerminalRuntimeOptions`/`AttachedFile`、`TuiScope`/`OptimisticAdd`、`BridgeTerminal`、`TerminalTheme`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `runtime.ts`（173） | `startTerminalRuntime`、`TerminalRuntime`、`TerminalRuntimeOptions`、`AttachedFile` | 终端运行时 |
| `scope.ts`（206） | `TuiScope`、`OptimisticAdd` | TUI 作用域 |
| `channel.ts`（163） | `SandboxChannel`、`RelayLink`、`RelayEvents` | 沙箱通道 |
| `bridge.ts`（71） | `Bridge`/`BridgeRequest`/`BridgeStart`/`LauncherMessage`/`SandboxMessage`/`BRIDGE` | 桥 |
| `frames.ts`（51） | `splitFrames`、`FRAME_UNITS` | 帧切分 |
| `terminal.ts`（45） | `BridgeTerminal` | 桥接终端 |
| `theme.ts`（44） | `TerminalTheme` | 终端主题 |

### react（3 文件 / 222 行）

`packages/chord/src/react/index.ts` 导出：`LiveRef`、`HostProvider`、`useEvents`/`useHold`/`useHost`/`useLive`/`useMessages`/`usePageState`/`useRefState`/`useRegistry`/`useWatch`、`ExternalStore`/`watchStore`。

| 文件 | 关键导出 | 作用 |
|---|---|---|
| `hooks.ts`（159） | `HostProvider`、`useHost`/`useHold`/`useWatch`/`useEvents`/`useRegistry`/`useRefState`/`useLive`/`usePageState`/`useMessages` | React hooks |
| `stores.ts`（47） | `watchStore`、`ExternalStore` | 外部 store |

## How：关键机制拆解

### ① 客户端（surfaces/client.ts）

`startClient<P>(options)`（client.ts:108）——`Client`（102）：`{ host: Host<P>; stop(context): Promise<void> }`。`ClientError`（25）/`ClientOptions`（39）/`ClientStyles`（86）。

### ② 连接循环（surfaces/connection.ts）

`keepConnected(options)`（connection.ts:69）——`{ stop(): void }`。常量：`RETRY_INITIAL_MS=250`（10）、`RETRY_MAX_MS=5000`（13）、`STABLE_MS=10000`（16）、`CONNECT_TIMEOUT_MS=20000`（19）、`STALE_MS=25000`（22）、`WAKE_GRACE_MS=1000`（25）。`ConnectionState="connecting"|"connected"|"waiting"`（28）。`SocketEvents`（31）/`LoopLink`（38）/`LoopEnvironment`（44）/`LoopOptions`（28，`sed -n 28` 为 LoopOptions 定义）。

### ③ 已装载插件（surfaces/loaded.ts）

`LoadedFacets` 类（loaded.ts:50）——已装载插件面。`LoadedScript`（24）/`Prepared`（27）/`SetEntry`（36）。

### ④ 主题与语言（surfaces/themes.ts / translations.ts / language.ts）

`Themes`（themes.ts:30）——`Registry<Theme, readonly Theme[]>`（`defineRegistry("chord.themes", ...)`）；`BASE_ROLES=["accent","bg","fg","muted","error","warning","success"]`（12）；`FALLBACK_THEMES`（40）；`themesFacet`（35）。`Translations`（translations.ts:51）——`Registry<readonly Translation[], TranslationIndex>`；`NO_TRANSLATIONS`（57）；`composeTranslations`（68）。`createLanguage`（language.ts:47）/`inLanguage`（59）/`currentLanguage`（70）/`resolveLocale`（78）。

### ⑤ 插件自注册（surfaces/registered.ts）

`REGISTER="chordFacet"`（10）；`evaluateRegistered`（38）；`registeredSource`（29）；`FacetFunction`（13）/`RegisteredScript`（20）/`ClientModules`（23）。

### ⑥ 浏览器侧（web/page.ts）

`startPage<P>(options)`（web/page.ts:69）——`PageOptions`（30）。`PageStyles`（styles.ts:15）实现 `ClientStyles`。`pageEnvironment`（environment.ts:9）。

### ⑦ 终端沙箱侧（tui/runtime.ts / scope.ts / channel.ts / bridge.ts）

`startTerminalRuntime<P>(options)`（runtime.ts:72）——`TerminalRuntime`（54）：`{ host, stop() }`。`AttachedFile`（51）/`TerminalRuntimeOptions`（34）。`TuiScope` 类（scope.ts:24）/`OptimisticAdd`（21）。`SandboxChannel` 类（channel.ts:12）/`RelayLink` 类（116，extends `LinkEnd`）/`RelayEvents`（9）。`BRIDGE="chordBridge"`（bridge.ts:71）/`Bridge`（59）/`BridgeRequest`（25）/`SandboxMessage`（34）/`LauncherMessage`（47）。

### ⑧ React 绑定（react/hooks.ts / stores.ts）

`HostProvider`（hooks.ts:37）/`useHost`（43）/`useHold`（53）/`useWatch`（67）/`useEvents`（77）/`useRegistry`（101）/`useRefState`（119）/`useLive`（129）/`usePageState`（143）/`useMessages`（153）。`watchStore`（stores.ts:16）/`ExternalStore`（10）。

## 重新实现检查清单（必须保持的客观行为）

1. `startClient` 返回 `Client = { host: Host<P>; stop(context) }`；`ClientError` 类型。
2. `keepConnected` 常量：`RETRY_INITIAL_MS=250`、`RETRY_MAX_MS=5000`、`STABLE_MS=10000`、`CONNECT_TIMEOUT_MS=20000`、`STALE_MS=25000`、`WAKE_GRACE_MS=1000`；`ConnectionState` 三值（connecting/connected/waiting）。
3. `Themes`/`Translations` 是 `Registry`（`defineRegistry`）；`BASE_ROLES` 七值（accent/bg/fg/muted/error/warning/success）；`FALLBACK_THEMES`/`NO_TRANSLATIONS` 提供默认。
4. `REGISTER="chordFacet"`；`evaluateRegistered` 执行插件自注册；`registeredSource` 生成注册源。
5. `startPage` 返回 `Client`；`PageStyles` 实现 `ClientStyles`；`pageEnvironment` 产 `LoopEnvironment`。
6. `startTerminalRuntime` 返回 `TerminalRuntime = { host, stop() }`；`BRIDGE="chordBridge"`。
7. `TuiScope` 提供乐观更新（`OptimisticAdd`）；`SandboxChannel`/`RelayLink` 是沙箱通道。
8. React hooks：`HostProvider`/`useHost`/`useHold`/`useWatch`/`useEvents`/`useRegistry`/`useRefState`/`useLive`/`usePageState`/`useMessages`；`watchStore` 产 `ExternalStore`。
9. `LoadedFacets` 提供已装载插件面；`LiveRef`/`liveGrant` 提供 live 授予。

## Source References

- `packages/chord/src/surfaces/index.ts` · （re-export 桶；真身见下。`MessageData`/`MessageParam`/`MessageSchema` 自 `../contracts/message.ts`）
- `packages/chord/src/surfaces/client.ts` · `ClientError`+0、`ClientOptions`+0、`ClientStyles`+0、`Client`+0、`startClient`+0
- `packages/chord/src/surfaces/connection.ts` · `RETRY_INITIAL_MS`+0、`RETRY_MAX_MS`+0、`STABLE_MS`+0、`CONNECT_TIMEOUT_MS`+0、`STALE_MS`+0、`WAKE_GRACE_MS`+0、`ConnectionState`+0、`SocketEvents`+0、`LoopLink`+0、`LoopEnvironment`+0、`LoopOptions`+0、`keepConnected`+0
- `packages/chord/src/surfaces/loaded.ts` · `LoadedScript`+0、`Prepared`+0、`SetEntry`+0、`LoadedFacets`+0
- `packages/chord/src/surfaces/themes.ts` · `BASE_ROLES`+0、`BaseRole`+0、`Theme`+0、`Themes`+0、`themesFacet`+0、`FALLBACK_THEMES`+0、`ThemePick`+0、`ColorDepth`+0、`themeVariables`+0、`activeTheme`+0、`terminalColor`+0
- `packages/chord/src/surfaces/translations.ts` · `Translation`+0、`TranslationIndex`+0、`Translations`+0、`NO_TRANSLATIONS`+0、`translationsFacet`+0、`composeTranslations`+0
- `packages/chord/src/surfaces/language.ts` · `Language`+0、`MessagesReport`+0、`createLanguage`+0、`inLanguage`+0、`currentLanguage`+0、`resolveLocale`+0
- `packages/chord/src/surfaces/active-language.ts` · `LanguageFollower`+0、`followActiveLanguage`+0、`hostLanguage`+0
- `packages/chord/src/surfaces/active-theme.ts` · `ThemeFollower`+0、`followActiveTheme`+0
- `packages/chord/src/surfaces/preference.ts` · `PreferenceContract`+0、`preferenceContract`+0、`preferenceFacet`+0
- `packages/chord/src/surfaces/registered.ts` · `REGISTER`+0、`FacetFunction`+0、`RegisteredScript`+0、`ClientModules`+0、`registeredSource`+0、`evaluateRegistered`+0
- `packages/chord/src/surfaces/scripts.ts` · `ScriptEntry`+0、`ScriptSet`+0、`ScriptsState`+0、`WebScripts`+0、`ScriptsContract`+0
- `packages/chord/src/surfaces/format.ts` · `formatTime`+0、`formatNumber`+0
- `packages/chord/src/surfaces/page-state.ts` · `PageState`+0、`pageState`+0
- `packages/chord/src/surfaces/live.ts` · `LiveRef`+0、`liveGrant`+0
- `packages/chord/src/surfaces/theme-choice.ts` · `ThemeChoice`+0、`themeChoiceFacet`+0
- `packages/chord/src/surfaces/locale-choice.ts` · `LocaleChoice`+0、`localeChoiceFacet`+0
- `packages/chord/src/web/index.ts` · （re-export 桶；真身在 `page.ts`/`styles.ts`/`scripts.ts`/`themes.ts`/`environment.ts`/`language.ts`，见下）
- `packages/chord/src/web/page.ts` · `PageOptions`+0、`startPage`+0
- `packages/chord/src/web/styles.ts` · `PageStyles`+0
- `packages/chord/src/web/scripts.ts` · `PageBootstrap`+0、`PageScripts`+0
- `packages/chord/src/web/themes.ts` · `followThemes`+0
- `packages/chord/src/web/environment.ts` · `pageEnvironment`+0
- `packages/chord/src/web/language.ts` · `followLanguage`+0
- `packages/chord/src/tui/index.ts` · （re-export 桶：`LiveRef`/`PageState` 自 surfaces；`Bridge`/`BridgeRequest`/`BridgeStart`/`LauncherMessage`/`SandboxMessage` 自 `bridge.ts`；`startTerminalRuntime`/`TerminalRuntime`/`TerminalRuntimeOptions`/`AttachedFile` 自 `runtime.ts`；`TuiScope`/`OptimisticAdd` 自 `scope.ts`；`BridgeTerminal` 自 `terminal.ts`；`TerminalTheme` 自 `theme.ts`，见下）
- `packages/chord/src/tui/runtime.ts` · `TerminalRuntimeOptions`+0、`AttachedFile`+0、`TerminalRuntime`+0、`startTerminalRuntime`+0
- `packages/chord/src/tui/scope.ts` · `OptimisticAdd`+0、`TuiScope`+0
- `packages/chord/src/tui/channel.ts` · `RelayEvents`+0、`SandboxChannel`+0、`RelayLink`+0
- `packages/chord/src/tui/bridge.ts` · `BridgeStart`+0、`BridgeRequest`+0、`SandboxMessage`+0、`LauncherMessage`+0、`Bridge`+0、`BRIDGE`+0
- `packages/chord/src/tui/frames.ts` · `FRAME_UNITS`+0、`splitFrames`+0
- `packages/chord/src/tui/terminal.ts` · `BridgeTerminal`+0
- `packages/chord/src/tui/theme.ts` · `TerminalTheme`+0
- `packages/chord/src/react/index.ts` · （re-export 桶：`LiveRef` 自 surfaces；hooks 自 `hooks.ts`；`ExternalStore`/`watchStore` 自 `stores.ts`，见下）
- `packages/chord/src/react/hooks.ts` · `HostProvider`+0、`useHost`+0、`useHold`+0、`useWatch`+0、`useEvents`+0、`useRegistry`+0、`useRefState`+0、`useLive`+0、`usePageState`+0、`useMessages`+0
- `packages/chord/src/react/stores.ts` · `ExternalStore`+0、`watchStore`+0
