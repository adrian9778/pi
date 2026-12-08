# UPDATE-SPEC — 源码阅读文档库规范（docs/sourceReader）

## 0. 任务与基准

- 任务：按 `source-doc-4layer` / `source-doc-refresh` 生成 Pi monorepo 的源码阅读文档库（形态 A，四层）。
- 基准：分支 `adrian` @ `feb07207f3221981a4b3864e1e8016c88f27e072`（2026-12-07 16:13:36 +0800）。
- 工作区状态：`?? docs/sourceReader/`（本库全部未跟踪，属首次完整生成）；其余工作区干净。
- 库目录：`docs/sourceReader/`；进度目录：`docs/sourceReader/.progress/`。
- 覆盖范围：`packages/*` 下的一手包（12 个：chord、telemetry、ai、durable、agent、coding-agent、tui、mcp、env、codemode、evals、schema）+ 根 `package.json`/`README.md`/`AGENTS.md`。`apps/*` 与 `packages/coding-agent/examples/extensions/` 仅作示例提及，不深入拆解。
- 文档数量：12 篇（00–11），沿用既有编号，不重新编号。

> 说明：00 篇正文称「10 个一手包」，实际 `packages/` 下有 12 个（evals、schema 也是 `@earendil-works/*` 包）。此漂移待 00 篇收尾时修正。

## 1. 定位记法（与 00 篇约定一致）

- **禁止绝对行号**。一律用「符号 + 偏移」：
  - 函数/方法（TS）：`path/file.ts` · `functionName` `+0`（`+0` = 函数签名行）。
  - 类：`path/file.ts` · `class Xxx` `+0`；类方法：`path/file.ts` · `Xxx.method` `+0`。
  - 常量/变量：`path/file.ts` · `Const:NAME`；模块级：`path/file.ts` · `Module:name`。
  - 调用关系标双方：`caller.ts` · `A.foo` `+N` ↓ `callee.ts` · `B.bar` `+0`。
- 行号/偏移由 `.progress/sr_tools.py offset` 实时获取，写盘前必核。
- 索引类文档只给「符号 → 文件」映射，不给行号。
- 两个路径并列用 `、` 或表格分列，不用 `·`。

## 2. 成稿总结构（每篇统一）

先代码基准与结论速览 → 完整生产视角 → 完整开发视角。每篇固定章节：

1. **Why**：存在原因，解决什么问题。
2. **What**：职责、边界、依赖、输入、输出与行为契约。
3. **How**：真实调用、参数转换、状态变化、错误处理与副作用（多用表格、流程图、Mermaid）。
4. **重新实现检查清单**：必须保持的客观行为。
5. **Source References**：源码、测试、配置、Schema 相对路径列表。

生产视角整体位于开发视角之前；每层先小结后细节；实质性专题至少一张生产流程图 + 一张开发实现图 + 三张表/清单。

## 3. 内容红线

- 禁臆测、禁空洞：`TODO`/`TBD`/`FIXME`/「待补充」/「同上」/「略」/省略号一律不出现在正文；「相关、按需、诸如此类」不得替代具体对象。
- 当前态优先：正文描述当前实现，迁移/删除背景放变更记录或关联文档。
- 结论须可回核到当前工作区源码锚点；无法证实用四标记：`[源码未确认]` / `[源码未找到]` / `[推断]` / `[待运行验证]`。
- 冲突以当前工作区代码为准：README/注释/旧文档与实现不一致时，以实际源码为准，把差异写出来。
- 生产实测带实例名 + 日期；未实测标 `[待运行验证]`，不把代码默认值当线上事实。

## 4. 八条质量门禁（每篇成稿必过）

① 每篇/每节开头 3~7 行小结；② 由浅入深（现象/用法→流程/机制→代码/字段）；③ 内容穷尽禁空洞收尾；④ 3+ 并列项必须列表/表格；⑤ 必画图（生产流程图 + 开发实现图，节点真实，图下配文字）；⑥ 至少一个完整例子（含失败表现，无占位符）；⑦ 关键机制写清「为什么这样、不这样会怎样、失效条件、影响面」；⑧ 加深门禁四维（新手能学会/高手能参考/业务讲得细/技术讲得细）每维一句佐证。

## 5. 已确认的架构事实（探查结论，写作时直接用）

- **CLI 入口链**：`packages/coding-agent/bin` → `dist/bundle/cli.js`；`cli.ts` 仅 `import { setupCli }` + `import { main }`，L6 `main(process.argv.slice(2))`；真正的 `main` 在 `packages/coding-agent/src/main.ts:606`（`export async function main(cliArgs: string[], options?: MainOptions)`）。
- **agent-loop 归属**：`agent/agent-loop.ts` 实际在 `packages/agent/src/agent-loop.ts`（不在 coding-agent 下）。
- **包清单**：12 个一手包（含 evals、schema），全部 `@earendil-works/*`。
- **无 codegraph 索引**：仓库无 `.codegraph/`，L1 结构化检索不可用，探查回落 L0（Grep/Read）+ L2（sr_tools.py）。

## 6. 执行顺序

串行，逐篇闭环：00（修正漂移）→ 01 系统骨架 → 02 真实最小案例 → 03 启动与配置 → 04 会话与运行时 → 05 Agent 循环与工具调用 → 06 TUI 渲染与交互 → 07 ai 包 → 08 agent 包 → 09 coding-agent 包 → 10 tui 包 → 11 支撑包 → 全库终验。

## 7. 验收命令

```bash
python3 docs/sourceReader/.progress/sr_tools.py verify docs/sourceReader/*.md
```

必须达标：`@行号` 引用总数 = 0；疑似失效路径 = 0；剩余项逐条解释为通配式写法/配置名/合法说明性引用；导航链接零断链；覆盖清单无遗漏；每篇有代码基准 + 结论速览 + 生产流程图 + 开发实现图 + 三表。
