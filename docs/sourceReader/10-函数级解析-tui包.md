# 10-函数级解析-tui包.md

> 文档库：docs/sourceReader/ · 第 10 篇（共 12 篇，形态 A 四层）
> 代码基准：分支 `adrian` @ `feb07207f3221981a4b3864e1e8016c88f27e072`（2026-12-07）
> 层位：L4 函数级解析之四——`@earendil-works/pi-tui` 终端 UI
> 关联：06 篇讲 TUI 渲染循环与用户输入（coding-agent 视角）；本篇讲 **pi-tui 包自身的组件树、输入解码与渲染生命周期**。

## Why：一套「组件即函数」的终端 UI，不是命令式渲染

pi-tui 是零依赖渲染层（deps：`get-east-asian-width`、`marked@18`、`marked-cjk-friendly`）。核心模型：

- **`Component`**（tui.ts:124）= `render(width) → readonly string[]`（纯函数式：每帧从零渲染，可缓存）。不是命令式 paint。
- **`Container`**（tui.ts:434）= 组件容器：持有 `children`，`render` 时按布局树递归渲染子组件（HStack/VStack/ScrollView 等）。
- **`TUI`**（tui.ts:547）= 顶层：拥有 `Terminal`，管理 focus/overlay/input listener/render 调度。
- **`TuiBase`**（tui.ts:595）= TUI 抽象基类（doRender 抽象）；`TuiMainScreen`（tui-main-screen.ts:127，`TUI`）与 `TuiAltScreen`（tui-alt-screen.ts:212，`ViewportTUI`）两个实现。
- **输入**：raw 字节串 → `keys.ts` 解码（Kitty 协议 / 普通序列）→ `Key` 常量 → `matchesKey` → 绑到 keybinding（keybindings.ts）。

渲染是**节流帧调度**（`MIN_RENDER_INTERVAL_MS=16`）：`requestRender()` 置脏 + `process.nextTick(scheduleRender)`，`scheduleRender` 用 `setTimeout` 补足 16ms 帧；输入路径走 `requestImmediateRender()`（避免 Windows 上 16ms 节流延迟）。

## What：关键类型与入口

| 类型 / 入口 | 位置 | 说明 |
|---|---|---|
| `Component` | tui.ts:124 | `render(width): readonly string[]` + 可选 `handleInput`/`handleMouse`/`wantsKeyRelease`/`capturesViewportInput`/`invalidate` |
| `Container` | tui.ts:434 | children 容器，递归渲染 |
| `TUI` | tui.ts:547 | 顶层接口（mode/children/terminal/addChild/removeChild/clear/focus/overlay/start/stop/renderNow/requestRender/input listener/terminal colors） |
| `TuiBase` | tui.ts:595 | 抽象基类（实现帧调度、focus、overlay、input 分发、颜色查询） |
| `ViewportTUI` | tui.ts:586 | `TUI` + `setLayoutRoot`（symbol 标记 `VIEWPORT_TUI`） |
| `TuiAltScreen` | tui-alt-screen.ts:212 | 全屏 alt-screen 实现（`ViewportTUI`） |
| `TuiMainScreen` | tui-main-screen.ts:127 | 主屏实现（`TUI`） |
| `Terminal` | terminal.ts:86 | 终端抽象（start/stop/write/columns/rows/kittyProtocolActive/moveBy/hideCursor/showCursor/clearLine/clearScreen/setTitle/setProgress/setProgramStatus/restoreOnExit?/drainInput） |
| `ProcessTerminal` | terminal.ts:164 | 真实终端（process.stdin/stdout） |
| `Key` | keys.ts:163 | 键常量（`Key.CtrlC` 等） |
| `matchesKey`/`parseKey` | keys.ts:909/1344 | 输入→键判定 |
| `KeybindingsManager` | keybindings.ts:231 | 绑定管理器（getKeybindings/setKeybindings 全局） |
| `TUI_KEYBINDINGS` | keybindings.ts:71 | 默认绑定表 |

## How：逐段拆解

### ① 入口与导出（`index.ts`，206 行）

`@earendil-works/pi-tui` 的 `main = dist/index.js`（无 bin，无 exports 字段——整包直出）。index.ts 按域 re-export：

- `marked`（Marked/Token/Tokens，供 Markdown 组件用）
- `autocomplete.ts`（AutocompleteProvider/SlashCommand/CombinedAutocompleteProvider）
- `colors.ts`（Color/parseColor/styleText/mixColors/ColorMixSpace...）
- `components/`（Box/Editor/HStack/Image/Input/Loader/CancellableLoader/Markdown/MouseRegion/ScrollView/SelectList/SettingsList/Spacer/Text/TruncatedText/VStack）
- `fuzzy.ts`、`keybindings.ts`、`keys.ts`、`latex.ts`、`native-platform.ts`、`oklab.ts`
- `program-resume.ts`（OSC 7577）、`program-status.ts`（OSC 7501）
- `stdin-buffer.ts`、`terminal.ts`、`terminal-colors.ts`、`terminal-image.ts`
- `tui.ts`（Component/Container/TUI/ViewportTUI/focus/overlay）、`tui-alt-screen.ts`、`tui-main-screen.ts`
- `utils.ts`（width/truncate/strip/control chars）、`wheel-scroll.ts`

**不导出**（内部）：`packages/tui/src/layout.ts`/`layout-node.ts`（`LAYOUT_NODE` Symbol 键——`ScrollView` 等通过 `getLayoutNode(component)` 读布局节点，是包内协议）、`packages/tui/src/components/alt-screen-flash.ts`、`stdin-buffer` 的细节、`tui.ts` 的 `TuiBase`。

### ② 渲染生命周期（`TuiBase`）

- `start()`（:1051）：注册 `process.on("exit", exitRestoreHandler)`（**直退兜底**，见 #11170）→ `ownsTerminal=true` → `beforeTerminalStart()` → `terminal.start(onInput=handleTerminalInput, onResize=requestRender)` → `afterTerminalStart()` → `hideCursor()` → 颜色通知 `\x1b[?2031h` → `queryCellSize()`（支持图时 `\x1b[16t`）→ `requestRender()`。
- `requestRender(force=false)`（:1152）：`force`→`resetRenderState`+`requestImmediateRender`（`process.nextTick`，preempt 节流）；否则 `contentChanged=true` + `requestViewRender()`（`renderRequested` 守卫 + `process.nextTick(scheduleRender)`）。
- `scheduleRender()`（:1193）：`setTimeout` 补足 `MIN_RENDER_INTERVAL_MS(16)`；`doRender()` 后若又 `renderRequested` 再调度（**粘性渲染**）。
- `renderNow(force=false)`（:1143）：立即（取消定时器）`doRender()`。
- `stop(options)`（:1126）：`stopped=true`；`process.off("exit", ...)`；`cancelRenderTimer`；颜色通知 `\x1b[?2031l`；`beforeTerminalStop`；`showCursor`；`terminal.stop`；`afterTerminalStop`；最后 `ownsTerminal=false`（**SIGTSTP 在恢复期间被捕获丢弃**）。
- 输入分发 `handleTerminalInput`（:1212）：先 `consumeTerminalColorResponse`（DA1/OSC 10/11/4 应答，**终端按序应答，最老的查询先收**）/ `consumeTerminalColorSchemeReport` → input listener 链（可 `consume`/改 `data`）→ `consumeCellSizeResponse` → debug key `shift+ctrl+d` → overlay focus 恢复 → `focusedComponent.handleInput`（**key release 除非 `wantsKeyRelease` 否则过滤**）→ `requestImmediateRender`。

### ③ 输入解码（`keys.ts`）

- 普通键：`decodePrintableKey`（:1513，ASCII/UTF-8 可打印字节）+ `decodeKittyPrintable`（:1460，Kitty CSI-u 编码）。
- `parseKey(data)`（:1344）：序列 → 键 id（`KeyId`=BaseKey | ModifiedKeyId）。
- `matchesKey(data, keyId)`（:909）：把输入与目标键比对（含 modifier 顺序）。
- Kitty 协议：`setKittyProtocolActive`/`isKittyProtocolActive`（:31/38），`isKeyRelease`/`isKeyRepeat`（:559/592）。
- `Key` 常量（:163）：`Key.CtrlC`/`Key.Enter`/`Key.Escape`...；`KeyEventType`（:537）= press/repeat/release。

### ④ 键绑定（`keybindings.ts`）

- `TUI_KEYBINDINGS`（:71）默认绑定表；`KeybindingDefinition`（:63）= `{key, description, category?}`；`KeybindingsConfig`（:69）= `Record<string, KeyId | KeyId[] | undefined>`（`undefined` 表示**未绑定**）。
- `KeybindingsManager`（:231）：构造 + `getSelectPageIndex`（:327）；`setKeybindings`/`getKeybindings`（:311/315）全局单例。
- `KeybindingConflict`（:212）：两键绑定同一 action 的冲突诊断。

### ⑤ 布局（`layout.ts` / `layout-node.ts`）

- `LAYOUT_NODE = Symbol.for("@earendil-works/pi-tui/layout-node")`（layout-node.ts:3）；`LayoutComponent`（:44）= Component + 可选的 `[LAYOUT_NODE]`；`getLayoutNode(component)`（:48）。
- `StackLayoutNode`/`ScrollLayoutNode`（layout-node.ts:20/36）是**布局树**（HStack/VStack/ScrollView 各自注册节点）。
- `renderLayoutFrame`（layout.ts:398）算每个组件的盒（`LayoutBox`）；`getLayoutBoxesAt`（:438）/`getScrollViewsAt`（:462）命中测试（鼠标）；`getScrollbarGeometry`（:287）。
- `LayoutFrame`（layout.ts:39）= `{layout, boxes, renderCache}`，`LayoutRenderCache`（:37）= `Map<Component, Map<width, lines>>`（**按宽度缓存渲染结果**）。

### ⑥ 颜色（`colors.ts` / `oklab.ts` / `terminal-colors.ts`）

- `Color`（colors.ts:24）= IndexedColor | RgbColorValue | OklchColorValue（三种表示）；`TerminalColorMode`（:25）= `"256color"|"truecolor"`。
- `parseColor(value: string|number)`（:121）；`colorToRgb`/`colorToOklch`/`colorToHex`（:218/229/235）；`mixColors(first,second,amount,space="oklch")`（:241，默认 **oklch 空间**混色）。
- `styleText(text, options, mode)`（:317）/`styleTextWithAnsi`（:330）；`foregroundAnsi`/`backgroundAnsi`（:309/313）；`indexedColor`/`rgbColor`/`oklchColor`/`okhslColor`（:62-107）。
- `parseTerminalColorSchemeReport(data)`（terminal-colors.ts:85）→ `"dark"|"light"|undefined`（OSC 10/11 亮度判断）。
- `oklabToOkhslLightness`（oklab.ts，导出）——oklab 库的亮度转换。

### ⑦ 终端图片（`terminal-image.ts`）

- `TerminalCapabilities`（:10）：`{images: bool, colorMode, hyperlinks, kitty...}`；`ImageProtocol`（:8）= `"kitty"|"iterm2"|null`。
- `detectCapabilities(tmuxForwardsHyperlink?)`（:163）；`getCapabilities`/`setCapabilities`/`setCapabilityOverrides`/`resetCapabilitiesCache`（:184/217/204/199）——**能力缓存**（`resetCapabilitiesCache` 在 resize/重连时清）。
- `encodeKitty`（:293）/`encodeITerm2`（:360）；`renderImage`（:746）；`imageFallback`（:835，不支持图时的降级文案）；`hyperlink(text,url)`（:814）；`allocateImageId`（:287）；`deleteKittyImage`/`deleteAllKittyImages`（:343/351）。
- 尺寸：`getCellDimensions`/`setCellDimensions`（:42/46，`\x1b[16t` 查询）；`calculateImageRows`（:597）；`getPngDimensions`/`getJpegDimensions`/`getGifDimensions`/`getWebpDimensions`（:605/626/669/691）；`getImageDimensions(base64,mime)`（:730）；`getTerminalColorMode`（:195）。

### ⑧ 组件库（`components/`）

- 布局容器：`Stack`（packages/tui/src/components/stack.ts，`HStack`/`VStack` 子类）、`Box`（box.ts:21）、`Spacer`（spacer.ts:6）。
- 文本：`Text`（text.ts:7）、`TruncatedText`（truncated-text.ts:7）、`Markdown`（markdown.ts:314，marked 渲染 + 主题 `MarkdownTheme`/`DefaultTextStyle`）。
- 输入：`Input`（input.ts:32，Focusable）、`Editor`（editor.ts:297，Focusable + `EditorOptions`/`EditorTheme` + `wordWrapLine`）、`EditorComponent`（editor-component.ts:11，自定义编辑器接口）。
- 滚动：`ScrollView`（scroll-view.ts:22，extends Container，`ScrollViewScrollbar`=hidden/auto/always）。
- 列表：`SelectList`（select-list.ts:40，`SelectItem`/`SelectListTheme`/`SelectListLayoutOptions`）、`SettingsList`（settings-list.ts:38）。
- 反馈：`Loader`（loader.ts:17，extends Text）、`CancellableLoader`（cancellable-loader.ts:13）、`Image`（image.ts:55 + `setImageTranscoder`）、`MouseRegion`（mouse-region.ts:12，`MouseRegionHandler`）。
- 内部（不导出）：`AltScreenFlashContainer`（alt-screen-flash.ts:13）。

### ⑨ 其它工具

- `utils.ts`：`visibleWidth`（:326）、`stripTerminalSequences`（:389）、`replaceControlCharacters`（:451）、`getOsc8LinkAtColumn`（:493）、`truncateToWidth`（:1270）、`sliceByColumn`（:1412）、`wrapTextWithAnsi`（:1037）、`flattenLines`（:1033）、`applyBackgroundToLine`（:1248）、`getGraphemeSegmenter`/`getWordSegmenter`（:10/17）。
- `fuzzy.ts`：`fuzzyMatch(query,text)`（:88）/`fuzzyFilter(items,query,getText)`（:121）。
- `latex.ts`：`renderLatex(source, options)`（:1488）——KaTeX 渲染（无 katex 依赖时 undefined）。
- `native-platform.ts`：`getNativeClipboard()`（:61，`NativeClipboard`，原生剪贴板接入）。
- `program-resume.ts`（OSC 7577 `takeProgramResumeToken`/`formatProgramResume`/`formatProgramResumeClear`）；`program-status.ts`（OSC 7501 `formatProgramStatus`）。
- `stdin-buffer.ts`：`StdinBuffer`（:305，EventEmitter，批量拆分粘包输入）。

## 重新实现检查清单（必须保持的客观行为）

1. `Component.render(width)` 纯函数式返回 `readonly string[]`；容器可返回缓存数组，调用方不得修改。
2. `TUI.start` 必须在 `process` 上注册 `exit` 兜底（`restoreOnExit`），`stop` 注销；直退（`process.exit`）也能恢复终端。
3. `requestRender` 节流 16ms（`MIN_RENDER_INTERVAL_MS`），输入路径走 `requestImmediateRender` 绕过节流；渲染后若又置脏必须再调度（粘性）。
4. `stop` 中 `ownsTerminal=false` 必须最后执行（SIGTSTP 恢复窗口）。
5. key release 事件默认过滤，除非组件 `wantsKeyRelease`。
6. 颜色应答按序消费（DA1 标记结束）；`resetCapabilitiesCache` 在 resize/重连时调用。
7. 布局节点用 `Symbol.for("@earendil-works/pi-tui/layout-node")` 注册，**跨包稳定**；布局渲染缓存按宽度（`LayoutRenderCache`）。
8. `getKeybindings`/`setKeybindings` 是全局单例（`KeybindingsManager`）；`TUI_KEYBINDINGS` 为默认表。
9. `mixColors` 默认在 oklch 空间混色；`TerminalColorMode` 只两档。
10. `@earendil-works/pi-tui` 无 bin、无 exports 字段，`main=dist/index.js`；deps 只有 get-east-asian-width/marked/marked-cjk-friendly。

## Source References

- `packages/tui/src/tui.ts` · `Component`+0、`Container`+0、`TUI`+0、`ViewportTUI`+0、`TuiBase`+0、`Focusable`+0、`isFocusable`+0、`TuiMode`+0、`TuiInputListener`+0、`TuiInputListenerResult`+0、`TuiMouseEvent`+0、`TuiMouseEventResult`+0、`TuiMouseEventType`+0、`TuiStopOptions`+0、`OverlayOptions`+0、`OverlayHandle`+0、`OverlayBounds`+0、`OverlayAnchor`+0、`OverlayMargin`+0、`CURSOR_MARKER`+0、`renderFakeCursor`+0、`compositeTuiLine`+0、`SizeValue`+0、`isViewportTUI`+0
- `packages/tui/src/tui-alt-screen.ts` · `TuiAltScreen`+0、`TuiAltScreenOptions`+0
- `packages/tui/src/tui-main-screen.ts` · `TuiMainScreen`+0、`TuiMainScreenRenderState`+0
- `packages/tui/src/terminal.ts` · `Terminal`+0、`ProcessTerminal`+0、`isAppleTerminalSession`+0、`resolveEscapeTimeoutMs`+0
- `packages/tui/src/keys.ts` · `Key`+0、`KeyId`+0、`KeyEventType`+0、`parseKey`+0、`matchesKey`+0、`decodePrintableKey`+0、`decodeKittyPrintable`+0、`isKeyRepeat`+0、`isKeyRelease`+0、`isKittyProtocolActive`+0、`setKittyProtocolActive`+0
- `packages/tui/src/keybindings.ts` · `TUI_KEYBINDINGS`+0、`Keybindings`+0、`Keybinding`+0、`KeybindingDefinition`+0、`KeybindingDefinitions`+0、`KeybindingsConfig`+0、`KeybindingConflict`+0、`KeybindingsManager`+0、`getKeybindings`+0、`setKeybindings`+0、`getSelectPageIndex`+0
- `packages/tui/src/colors.ts` · `Color`+0、`TerminalColorMode`+0、`ColorMixSpace`+0、`TextStyle`+0、`TextAttributes`+0、`IndexedColor`+0、`RgbColorValue`+0、`OklchColorValue`+0、`OklchChannels`+0、`OkhslChannels`+0、`indexedColor`+0、`rgbColor`+0、`oklchColor`+0、`okhslColor`+0、`parseColor`+0、`colorToRgb`+0、`colorToOklch`+0、`colorToHex`+0、`colorToOkhsl`+0、`mixColors`+0、`styleText`+0、`styleTextWithAnsi`+0、`foregroundAnsi`+0、`backgroundAnsi`+0
- `packages/tui/src/terminal-image.ts` · `TerminalCapabilities`+0、`ImageProtocol`+0、`ImageDimensions`+0、`CellDimensions`+0、`ImageRenderOptions`+0、`detectCapabilities`+0、`getCapabilities`+0、`setCapabilities`+0、`setCapabilityOverrides`+0、`resetCapabilitiesCache`+0、`getCellDimensions`+0、`setCellDimensions`+0、`calculateImageRows`+0、`allocateImageId`+0、`encodeKitty`+0、`encodeITerm2`+0、`renderImage`+0、`imageFallback`+0、`hyperlink`+0、`deleteKittyImage`+0、`deleteAllKittyImages`+0、`getImageDimensions`+0、`getPngDimensions`+0、`getJpegDimensions`+0、`getGifDimensions`+0、`getWebpDimensions`+0、`getTerminalColorMode`+0
- `packages/tui/src/terminal-colors.ts` · `RgbColor`+0、`TerminalColorScheme`+0、`TerminalColors`+0、`parseTerminalColorSchemeReport`+0
- `packages/tui/src/layout.ts` · `LayoutBox`+0、`LayoutFrame`+0、`LayoutRenderCache`+0、`ScrollbarGeometry`+0、`renderLayoutFrame`+0、`getLayoutBoxesAt`+0、`getScrollViewBox`+0、`getScrollViewsAt`+0、`getScrollbarGeometry`+0
- `packages/tui/src/layout-node.ts` · `LAYOUT_NODE`+0、`LayoutNode`+0、`LayoutComponent`+0、`LayoutViewport`+0、`StackLayoutNode`+0、`ScrollLayoutNode`+0、`getLayoutNode`+0
- `packages/tui/src/components/box.ts` · `Box`+0
- `packages/tui/src/components/editor.ts` · `Editor`+0、`EditorOptions`+0、`EditorTheme`+0、`TextChunk`+0、`wordWrapLine`+0
- `packages/tui/src/components/input.ts` · `Input`+0、`InputOptions`+0
- `packages/tui/src/components/markdown.ts` · `Markdown`+0、`MarkdownOptions`+0、`MarkdownTheme`+0、`DefaultTextStyle`+0
- `packages/tui/src/components/scroll-view.ts` · `ScrollView`+0、`ScrollViewOptions`+0、`ScrollViewScrollbar`+0、`ScrollViewScrollToOptions`+0
- `packages/tui/src/components/select-list.ts` · `SelectList`+0、`SelectItem`+0、`SelectListTheme`+0、`SelectListLayoutOptions`+0、`SelectListTruncatePrimaryContext`+0
- `packages/tui/src/components/settings-list.ts` · `SettingsList`+0、`SettingsListOptions`+0、`SettingsListTheme`+0
- `packages/tui/src/components/text.ts` · `Text`+0
- `packages/tui/src/components/truncated-text.ts` · `TruncatedText`+0
- `packages/tui/src/components/stack.ts` · `Stack`+0、`StackOptions`+0、`StackEntry`+0、`StackEntryOptions`+0、`StackChild`+0、`visibleStackEntries`+0、`allocateStackSizes`+0
- `packages/tui/src/components/h-stack.ts` · `HStack`+0
- `packages/tui/src/components/v-stack.ts` · `VStack`+0
- `packages/tui/src/components/image.ts` · `Image`+0、`ImageOptions`+0、`ImageTheme`+0、`ImageTranscoder`+0、`setImageTranscoder`+0
- `packages/tui/src/components/loader.ts` · `Loader`+0、`LoaderIndicatorOptions`+0
- `packages/tui/src/components/cancellable-loader.ts` · `CancellableLoader`+0
- `packages/tui/src/components/mouse-region.ts` · `MouseRegion`+0、`MouseRegionHandler`+0
- `packages/tui/src/components/spacer.ts` · `Spacer`+0
- `packages/tui/src/utils.ts` · `visibleWidth`+0、`stripTerminalSequences`+0、`replaceControlCharacters`+0、`getOsc8LinkAtColumn`+0、`truncateToWidth`+0、`sliceByColumn`+0、`wrapTextWithAnsi`+0、`flattenLines`+0、`applyBackgroundToLine`+0、`getGraphemeSegmenter`+0、`getWordSegmenter`+0
- `packages/tui/src/fuzzy.ts` · `FuzzyMatch`+0、`fuzzyMatch`+0、`fuzzyFilter`+0
- `packages/tui/src/latex.ts` · `renderLatex`+0、`RenderLatexOptions`+0
- `packages/tui/src/native-platform.ts` · `NativeClipboard`+0、`getNativeClipboard`+0
- `packages/tui/src/program-resume.ts` · `ProgramResumeCommand`+0、`ProgramResumeSender`+0、`takeProgramResumeToken`+0、`formatProgramResume`+0、`formatProgramResumeClear`+0
- `packages/tui/src/program-status.ts` · `ProgramStatus`+0、`formatProgramStatus`+0
- `packages/tui/src/stdin-buffer.ts` · `StdinBuffer`+0、`StdinBufferOptions`+0、`StdinBufferEventMap`+0
- `packages/tui/src/autocomplete.ts` · `AutocompleteItem`+0、`AutocompleteProvider`+0、`AutocompleteSuggestions`+0、`CombinedAutocompleteProvider`+0、`SlashCommand`+0
- `packages/tui/src/editor-component.ts` · `EditorComponent`+0
- `packages/tui/src/index.ts` · 入口文件，re-export 全部公开符号（见上文 ①）；包 `main=dist/index.js`、无 bin、无 exports 字段、deps 仅 get-east-asian-width/marked/marked-cjk-friendly（见 `packages/tui/package.json`）。
