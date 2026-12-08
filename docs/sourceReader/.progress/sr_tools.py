#!/usr/bin/env python3
"""sr_tools.py — 源码锚定文档工具（文档生成侧 offset/verify；探查侧 locate/outline）。

文档生成侧（本 skill 主用）：
  offset FILE SYM   输出符号定义行号（用于计算函数内偏移）
  verify DOC...     校验文档引用，把失效路径分四档

探查侧（仅 codegraph 不可用时作 L0 回落）：
  locate SYM...     全库定位符号定义（两遍扫描：生产树/根级源码，再 tests/ 与 scripts/）
  outline FILE [--top]  输出文件符号骨架与 docstring 首行
"""
import os
import re
import sys

REPO = os.getcwd()

EXT_DEF = {
    ".py":  re.compile(r"^\s*(?:async\s+def|def|class)\s+(\w+)"),
    ".rs":  re.compile(r"^\s*(?:pub\s+)?(?:async\s+)?(?:fn|struct|enum|trait|mod|type|const|static)\s+(\w+)"
                       r"|^\s*impl(?:<[^>]*>)?\s+(?:\w+\s+for\s+)?(\w+)"),
    ".go":  re.compile(r"^func\s+(?:\([^)]*\)\s*)?(\w+)"),
    ".ts":  re.compile(r"^\s*(?:export\s+)?(?:abstract\s+)?(?:async\s+)?(?:function|class|const|let|interface|type|enum)\s+(\w+)"),
    ".tsx": re.compile(r"^\s*(?:export\s+)?(?:abstract\s+)?(?:async\s+)?(?:function|class|const|let|interface|type|enum)\s+(\w+)"),
    ".ts2": re.compile(r"^\s*(?:export\s+)?(?:async\s+)?function\s+(\w+)"),
    ".js":  re.compile(r"^\s*(?:export\s+)?(?:async\s+)?(?:function|class|const|let)\s+(\w+)"),
    ".json": None,
    ".md":  None,
    ".mjs": re.compile(r"^\s*(?:export\s+)?(?:async\s+)?(?:function|class|const|let)\s+(\w+)"),
}

# 引用记法 1：`path.ext` · `sym` 或 `path.ext` · `sym`+N
REF = re.compile(
    r"`([A-Za-z0-9_][A-Za-z0-9_./-]*\.(?:tsx|ts|py|rs|go|js|mjs|java|kt))`\s*·\s*"
    r"`(?:class\s+|async\s+def\s+|def\s+|impl\s+|Const:|Module:|Var:)?"
    r"([A-Za-z_][A-Za-z0-9_.]*)"
)
# Source-References 行锚点：`path.ext` · （后面跟一串 `sym`+N、`sym2`+N...）
REF_ANCHOR = re.compile(
    r"`([A-Za-z0-9_][A-Za-z0-9_./-]*\.(?:tsx|ts|py|rs|go|js|mjs|java|kt))`\s*·\s*"
)
# 锚点行上的单个符号 token：`sym` 或 `sym`+N（含 class/def 等前缀）。
# 必须紧跟锚点（`· ` 后第一个）或前有「、」分隔符——避免误匹配正文里的 `package.json` 之类裸文件名。
REF_SYM = re.compile(
    r"(?:^|\、)\s*`(?:class\s+|async\s+def\s+|def\s+|impl\s+|Const:|Module:|Var:)?"
    r"([A-Za-z_][A-Za-z0-9_.]*)(?:\+([0-9]+))?`"
)
# 引用记法 2：path:sym 或 path:sym+N（00 篇早期记法，形如 packages/coding-agent/src/cli.ts:main+12）
REF2 = re.compile(
    r"`([A-Za-z0-9_][A-Za-z0-9_./-]*\.(?:tsx|ts|py|rs|go|js|mjs))"
    r":([A-Za-z_][A-Za-z0-9_.]*)(?:\+([0-9]+))?`"
)
# 引用记法 3：裸路径（`packages/xxx/src/index.ts` 无符号）
REF_PATH = re.compile(r"`([A-Za-z0-9_][A-Za-z0-9_./-]*\.(?:tsx|ts|py|rs|go|js|mjs|json))`")

NEG = re.compile(r"不存在|已删除|无此|没有|未找到|缺失")


def resolve(path, doc_dir=None):
    """按 . 与文档自身目录链依次尝试解析仓库相对路径。返回绝对路径或 None。"""
    if os.path.isabs(path):
        return path if os.path.exists(path) else None
    bases = [REPO]
    if doc_dir:
        d = doc_dir
        while True:
            bases.append(d)
            parent = os.path.dirname(d)
            if parent == d:
                break
            d = parent
    for base in bases:
        cand = os.path.join(base, path)
        if os.path.exists(cand):
            return cand
    return None


def read_lines(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.readlines()
    except OSError:
        return []


def def_lines(path, sym):
    """返回符号 sym 在 path 中的定义行号列表（1 基）。支持 Foo.bar（类方法）。"""
    ext = os.path.splitext(path)[1]
    pat = EXT_DEF.get(ext)
    if pat is None:
        return []
    lines = read_lines(path)
    if not lines:
        return []
    parts = sym.split(".")
    if len(parts) == 2 and parts[0] and parts[0][0].isupper():
        # 类方法：先在文件里找 class <First>，再在该类体内找 <method>
        cls, method = parts[0], parts[1]
        start = None
        depth = 0
        for i, ln in enumerate(lines):
            if re.match(r"^\s*(?:export\s+)?(?:abstract\s+)?class\s+" + re.escape(cls) + r"\b", ln):
                start = i
                depth = 0
                break
        if start is None:
            return []
        # 找方法名（TS 方法可带 public/private/async/static/get/set；修饰符序列每个可选；方法可带泛型 <T>）
        mpat = re.compile(
            r"^\s*(?:(?:public|private|protected|async|static|override|get|set|\*)\s+)*"
            + re.escape(method) + r"(?:\s*<[^>]*>)?\s*\("
        )
        for i in range(start, min(start + 4000, len(lines))):
            ln = lines[i]
            if mpat.match(ln):
                return [i + 1]
            # 粗粒度：遇到下一个同级 class 结束（缩进回到列 0 且非注释）则停
            if i > start and re.match(r"^\S", ln) and not ln.lstrip().startswith("//"):
                break
        return []
    # 顶层符号
    out = []
    for i, ln in enumerate(lines):
        m = pat.search(ln) if ext != ".rs" else (pat.match(ln) or pat.search(ln))
        if m:
            names = m.groups()
            if sym in names or (names and sym == names[0]) or (names and len(names) > 1 and sym == names[1]):
                out.append(i + 1)
    return out


def cmd_offset(args):
    if len(args) < 2:
        print("usage: sr_tools.py offset FILE SYM", file=sys.stderr)
        return 2
    path = resolve(args[0])
    if not path:
        print(f"文件不存在: {args[0]}", file=sys.stderr)
        return 1
    sym = args[1]
    lines = def_lines(path, sym)
    if not lines:
        print(f"符号未找到: {args[0]} {sym}", file=sys.stderr)
        return 1
    for ln in lines:
        print(ln)


def find_same_basename(path):
    """全库（排除 node_modules/dist）找同名文件，返回相对路径或 None。"""
    base = os.path.basename(path)
    for dirpath, dirnames, filenames in os.walk(REPO):
        dirnames[:] = [d for d in dirnames if d not in ("node_modules", "dist", "build", ".git")]
        if base in filenames:
            return os.path.relpath(os.path.join(dirpath, base), REPO)
    return None


def classify_ref(path, sym, lineno, doc_dir):
    """四档分类：✗疑似失效 / ·说明性 / ·非仓库文件名 / ·裸名缩写。"""
    if path.startswith(("~", "/")) or not path:
        return "bare", "home/abs/相对路径"
    if "/" not in path and not os.path.splitext(path)[1]:
        return "bare", "裸名（无扩展名/无斜杠）"
    # 构建产物（package.json bin 目标，gitignored）
    if "/dist/" in path or path.startswith("dist/"):
        return "build", f"构建产物（gitignored，bin 目标）: {path}"
    if "/build/" in path or path.startswith("build/"):
        return "build", f"构建产物（gitignored，bin 目标）: {path}"
    # 生成目录（model-data，gitignored）：存在则 OK，不存在则视为生成产物
    if path == "packages/ai/src/providers/data/.manifest.json":
        return "build", f"生成产物（gitignored，hydrate-model-catalog 生成）: {path}"
    if "/" not in path and "." in path:
        # 裸名缩写：存在同名文件则说明性，否则硬失败
        same = find_same_basename(path)
        if same:
            return "bare", f"裸名缩写（存在同名: {same}）: {path}"
        return "missing", f"裸名缩写但全库无同名文件: {path}"
    resolved = resolve(path, doc_dir)
    if not resolved:
        return "missing", f"路径不可解析: {path}"
    if sym:
        lines = def_lines(resolved, sym)
        if not lines:
            return "sym_missing", f"符号未找到: {path} {sym}"
    return "ok", ""


def cmd_verify(args):
    docs = [a for a in args if not a.startswith("-")]
    if not docs:
        print("usage: sr_tools.py verify DOC...", file=sys.stderr)
        return 2
    total = 0
    miss = 0
    for doc in docs:
        resolved = resolve(doc)
        if not resolved:
            print(f"[!] 文档不存在: {doc}")
            miss += 1
            continue
        doc_dir = os.path.dirname(resolved)
        lines = read_lines(resolved)
        for i, ln in enumerate(lines, 1):
            # 记法 2（path:sym+N）优先
            for m in REF2.finditer(ln):
                path, sym, off = m.group(1), m.group(2), m.group(3)
                total += 1
                kind, why = classify_ref(path, sym, i, doc_dir)
                if kind == "ok":
                    continue
                miss += 1
                tag = "✗" if kind in ("missing", "sym_missing") else "·"
                print(f"{tag} {os.path.relpath(resolved, REPO)}:{i}  {why}")
            # 记法 1（`path` · `sym`）：锚点行上可能有多个 `sym`+N token，逐个校验
            # 先找锚点（path ·），再对锚点之后的整行扫 `sym` token；非锚点行退化为只查锚点
            anchors = list(REF_ANCHOR.finditer(ln))
            if anchors:
                for a in anchors:
                    path = a.group(1)
                    # 本锚点之后、下一个锚点之前（或行尾）的符号 token
                    tail = ln[a.end():]
                    nxt = REF_ANCHOR.search(tail)
                    if nxt:
                        tail = tail[:nxt.start()]
                    syms = list(REF_SYM.finditer(tail))
                    if not syms:
                        # 锚点后无 token（记法退化：`path` · 说明句）→ 只校验路径
                        total += 1
                        kind, why = classify_ref(path, "", i, doc_dir)
                        if kind != "ok":
                            miss += 1
                            tag = "✗" if kind == "missing" else "·"
                            print(f"{tag} {os.path.relpath(resolved, REPO)}:{i}  {why}")
                    # 注解方法 token（`+N（`method`）`里的 method）由类/函数 token 归一验证，单独跳过
                    # 先找出注解块里 method 的 backtick 起始位置
                    ann_skip = set()
                    for ann in re.finditer(r"\+[0-9]+\s*（\s*`([A-Za-z_][A-Za-z0-9_]*)`\s*）", tail):
                        ann_skip.add(ann.start(1) - 1)
                    for s in syms:
                        if s.start() in ann_skip:
                            continue
                        sym = s.group(1)
                        total += 1
                        # 方法注解记法：`X`+N（`method`）→ X 是类则验 X.method，否则验 method 顶层
                        tail_after = tail[s.end():]
                        mm = re.match(
                            r"\s*\+[0-9]+\s*（\s*`([A-Za-z_][A-Za-z0-9_]*)`\s*）",
                            tail_after,
                        )
                        if mm:
                            method = mm.group(1)
                            rp = resolve(path, doc_dir)
                            cand1 = def_lines(rp, f"{sym}.{method}") if rp else []
                            cand2 = def_lines(rp, method) if rp else []
                            if cand1 or cand2:
                                continue
                            miss += 1
                            tag = "✗"
                            print(f"{tag} {os.path.relpath(resolved, REPO)}:{i}  符号未找到: {path} {sym}.{method}/{method}")
                            continue
                        kind, why = classify_ref(path, sym, i, doc_dir)
                        if kind == "ok":
                            continue
                        miss += 1
                        tag = "✗" if kind in ("missing", "sym_missing") else "·"
                        print(f"{tag} {os.path.relpath(resolved, REPO)}:{i}  {why}")
            else:
                for m in REF.finditer(ln):
                    path, sym = m.group(1), m.group(2)
                    total += 1
                    kind, why = classify_ref(path, sym, i, doc_dir)
                    if kind == "ok":
                        continue
                    miss += 1
                    tag = "✗" if kind in ("missing", "sym_missing") else "·"
                    print(f"{tag} {os.path.relpath(resolved, REPO)}:{i}  {why}")
            # 记法 3：裸路径（仅当整行不含 · 与 path: 记法时）
            has_dot_ref = "·" in ln or bool(REF2.search(ln))
            if not has_dot_ref and "`" in ln:
                for m in REF_PATH.finditer(ln):
                    path = m.group(1)
                    total += 1
                    kind, why = classify_ref(path, "", i, doc_dir)
                    if kind == "ok":
                        continue
                    miss += 1
                    tag = "✗" if kind == "missing" else "·"
                    print(f"{tag} {os.path.relpath(resolved, REPO)}:{i}  {why}")
    print(f"\n引用总数={total} 失效/需判读={miss}")
    return 0


def cmd_locate(args):
    if not args:
        print("usage: sr_tools.py locate SYM...", file=sys.stderr)
        return 2
    syms = set(args)
    found = {}
    # 第一遍：生产树与根级源码（排除 tests/ scripts/ 与 node_modules）
    skip = ("node_modules", "/tests/", "/test/", "/scripts/", "/.progress/", "/dist/", "/build/")
    roots = ["packages", "apps", "."]
    for root in roots:
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in ("node_modules", "dist", "build", ".git")]
            if any(s in dirpath for s in skip):
                continue
            for fn in filenames:
                if not fn.endswith((".ts", ".tsx", ".py", ".rs", ".go", ".js")):
                    continue
                full = os.path.join(dirpath, fn)
                for sym in list(syms):
                    if sym in found:
                        continue
                    if def_lines(full, sym):
                        found[sym] = full
                        syms.discard(sym)
    # 第二遍：tests/ 与 scripts/
    for root in ("packages",):
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in ("node_modules", "dist", "build")]
            if not (dirpath.endswith("/tests") or dirpath.endswith("/test") or "/scripts/" in dirpath or dirpath.endswith("/scripts")):
                continue
            for fn in filenames:
                if not fn.endswith((".ts", ".tsx", ".py", ".rs", ".go")):
                    continue
                full = os.path.join(dirpath, fn)
                for sym in list(syms):
                    if sym in found:
                        continue
                    if def_lines(full, sym):
                        found[sym] = full + "  [测试/脚本]"
                        syms.discard(sym)
    for sym in args:
        if sym in found:
            print(f"{sym}\t{os.path.relpath(found[sym], REPO)}")
        else:
            print(f"{sym}\t[未找到]")
    return 0


def cmd_outline(args):
    if not args:
        print("usage: sr_tools.py outline FILE [--top]", file=sys.stderr)
        return 2
    path = args[0]
    top = "--top" in args
    resolved = resolve(path)
    if not resolved:
        print(f"文件不存在: {path}", file=sys.stderr)
        return 1
    lines = read_lines(resolved)
    ext = os.path.splitext(resolved)[1]
    pat = EXT_DEF.get(ext)
    if pat is None:
        print(f"不支持的类型: {ext}")
        return 1
    depth_limit = 1 if top else 3
    for i, ln in enumerate(lines):
        stripped = ln.lstrip()
        indent = len(ln) - len(stripped)
        level = indent // 4
        if level > depth_limit:
            continue
        m = pat.search(ln) if ext != ".rs" else (pat.match(ln) or pat.search(ln))
        if m:
            names = [g for g in m.groups() if g]
            name = names[0] if names else ""
            print(f"{i+1}\t{ln.rstrip()[:90]}")
    return 0


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    cmd = sys.argv[1]
    args = sys.argv[2:]
    if cmd == "offset":
        return cmd_offset(args)
    if cmd == "verify":
        return cmd_verify(args)
    if cmd == "locate":
        return cmd_locate(args)
    if cmd == "outline":
        return cmd_outline(args)
    print(f"未知命令: {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
