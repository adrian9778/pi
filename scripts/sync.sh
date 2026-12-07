#!/usr/bin/env bash
# sync.sh: 用 GitHub「Sync fork」API 把 fork 的 main 对齐上游，再把工作分支对齐到最新 main 并保留其独有提交。
set -euo pipefail

MAIN_REMOTE="${MAIN_REMOTE:-origin}"
MAIN_BRANCH="${MAIN_BRANCH:-main}"
DOCS_BRANCH="${DOCS_BRANCH:-adrian}"
SYNC_MODE="${SYNC_MODE:-merge}"
FORK_SLUG="${FORK_SLUG:-}"

DRY_RUN=0
SELF_SRC="${BASH_SOURCE[0]}"
SELF_PATH=""
STASHED=0
STASH_SHA=""
BACKUP_BRANCH=""

log() { printf '\033[1;34m[sync]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[sync]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[sync]\033[0m %s\n' "$*" >&2; exit 1; }

run() {
  if (( DRY_RUN )); then
    log "(dry-run) $*"
  else
    log "$*"
    "$@"
  fi
}

usage() {
  cat <<'EOF'
sync.sh — 把 fork 的 main 通过 GitHub「Sync fork」API 对齐上游（纯远程，本地不 fetch 上游），
再把工作分支对齐到最新 main、逐个保留其独有提交。

SYNC_MODE 两种取值:
  merge  (默认) git merge origin/main  → 原有提交 SHA 不变、不重写历史、普通推送；代价是多一个 merge commit
  rebase        git rebase origin/main → 历史线性；但每个独有提交 SHA 被重写、需 --force-with-lease
两种模式都不丢独有提交。绝不用 squash（squash 等于丢提交）。

用法:
  scripts/sync.sh --dry-run              # 先看将做什么，零改动
  scripts/sync.sh                        # 默认 merge
  SYNC_MODE=rebase scripts/sync.sh       # 切 rebase
  FORK_SLUG=owner/repo scripts/sync.sh   # 覆盖从 remote URL 解析出的 owner/repo

可调变量（环境变量或改本文件顶部）:
  MAIN_REMOTE=origin  MAIN_BRANCH=main  DOCS_BRANCH=adrian  SYNC_MODE=merge|rebase  FORK_SLUG=owner/repo

安全边界:
  - 上游零写入：main 对齐在 GitHub 服务端完成；脚本不 fetch 上游、不 push 上游
  - 所有写操作只落自己的 fork（MAIN_REMOTE）
  - 未提交改动（含未跟踪文件）只 stash，对齐完弹回，不 commit 不 push；只还原本次压入的那一条
  - 失败自动恢复：工作分支回到同步前提交、本次 stash 弹回、backup 分支保留作回滚锚点
  - 本地 main 只有在「没有独有提交」时才快进；有独有提交就不动它
  - 无论起步在哪个分支，成功或失败都停在 DOCS_BRANCH

前置条件: gh CLI 已 gh auth login（账号对 fork 有写权限），或导出 GITHUB_TOKEN / GH_TOKEN。
EOF
}

case "${1:-}" in
  --help | -h) usage; exit 0 ;;
  --dry-run | -n) DRY_RUN=1 ;;
esac

cd_to_git_root() {
  local toplevel self_dir self_abs
  toplevel="$(git rev-parse --show-toplevel 2>/dev/null)" || die "不在 git 仓库里"
  self_dir="$(cd "$(dirname "$SELF_SRC")" 2>/dev/null && pwd)"
  self_abs="${self_dir:-}/$(basename "$SELF_SRC")"
  cd "$toplevel"
  if [[ "$self_abs" == "$toplevel/"* ]]; then
    SELF_PATH="${self_abs#"$toplevel"/}"
  fi
}

ls_remote_sha() { # remote branch -> sha (空=没有该分支/读不到)
  local out
  out="$(git ls-remote --heads "$1" "$2")" || return 0
  printf '%s\n' "$out" | awk -v r="refs/heads/$2" '$2 == r { print $1; exit }'
}

fork_slug() {
  if [[ -n "$FORK_SLUG" ]]; then
    printf '%s\n' "$FORK_SLUG"
    return
  fi
  local url slug
  url="$(git remote get-url "$MAIN_REMOTE" 2>/dev/null)" || die "remote ${MAIN_REMOTE} 不存在：设置 MAIN_REMOTE 或 FORK_SLUG"
  url="${url%/}"
  url="${url%.git}"
  if [[ "$url" == *"://"* ]]; then
    url="${url#*://}"
    url="${url#*/}"
  else
    url="${url#*:}"
  fi
  slug="$url"
  if [[ "$slug" != */* || "$slug" == */*/* ]]; then
    die "无法从 remote URL（$(git remote get-url "$MAIN_REMOTE")）解析 owner/repo：设置 FORK_SLUG=owner/repo"
  fi
  printf '%s\n' "$slug"
}

stash_workdir() {
  if [[ -z "$(git status --porcelain)" ]]; then
    STASHED=0
    return
  fi
  if (( DRY_RUN )); then
    log "(dry-run) git stash push --include-untracked（本次 WIP）"
    STASHED=0
    return
  fi
  local out
  out="$(git stash push --include-untracked -m "sync auto-stash $(date '+%F %T')")" || die "git stash push 失败"
  log "$out"
  STASHED=1
  STASH_SHA="$(git rev-parse 'stash@{0}' 2>/dev/null || true)"
}

# 按 SHA 定位本次压入的那一条；裸 git stash pop 弹的是栈顶，会把用户跑脚本前自己的 stash 弹出来
restore_one_stash() {
  if (( ! STASHED )); then
    return
  fi
  if [[ -z "$STASH_SHA" ]]; then
    warn "没记到本次 stash 的 SHA，跳过自动还原：请 git stash list 自查"
    return
  fi
  local match
  match="$(git stash list --format='%H %gd' | awk -v s="$STASH_SHA" '$1 == s { print $2; exit }')"
  if [[ -z "$match" ]]; then
    warn "本次 stash 已不在栈中，跳过还原"
    STASHED=0
    return
  fi
  if git stash apply --index "$match"; then
    git stash drop "$match" >/dev/null 2>&1 || true
    STASHED=0
  else
    warn "stash 还原遇到冲突：本次改动完整保留在 ${match}，手动处理（不要 git stash clear，那会连用户原有 stash 一起清）"
  fi
}

cleanup_backup() {
  if [[ -n "$BACKUP_BRANCH" ]] && git show-ref --verify -q "refs/heads/$BACKUP_BRANCH"; then
    run git branch -D "$BACKUP_BRANCH"
  fi
}

# 顺序是硬约束：checkout → abort 清冲突中间态 → reset 复原工作分支 → 最后才弹 stash。
# 中间态没清就弹 stash 会报 could not write index / needs merge，改动等于被困在 stash 里。
restore_on_failure() {
  local rc=$?
  trap - EXIT
  if (( DRY_RUN )); then
    log "(dry-run) 失败(rc=${rc})，未做任何改动"
    exit "$rc"
  fi
  git checkout -f "$DOCS_BRANCH" >/dev/null 2>&1 || true
  git rebase --abort >/dev/null 2>&1 || true
  git merge --abort >/dev/null 2>&1 || true
  if [[ -n "$BACKUP_BRANCH" ]] && git show-ref --verify -q "refs/heads/$BACKUP_BRANCH"; then
    if [[ "$(git branch --show-current)" == "$DOCS_BRANCH" ]]; then
      git reset --hard "$BACKUP_BRANCH" >/dev/null 2>&1 || true
    else
      git branch -f "$DOCS_BRANCH" "$BACKUP_BRANCH" >/dev/null 2>&1 || true
    fi
    warn "${DOCS_BRANCH} 已恢复到同步前状态；${BACKUP_BRANCH} 保留作回滚锚点，确认后 git branch -D ${BACKUP_BRANCH}"
  else
    git reset --hard >/dev/null 2>&1 || true
  fi
  if (( STASHED )); then
    warn "恢复本次 stash 的改动"
    restore_one_stash
  fi
  exit "$rc"
}

merge_upstream() { # slug expected_head_sha -> merge_type
  local slug="$1" expected="$2" api="repos/${slug}/merge-upstream"
  local token="${GITHUB_TOKEN:-${GH_TOKEN:-}}" gh_err=""

  if command -v gh >/dev/null 2>&1; then
    local out
    if ! out="$(gh api "$api" -X POST -f "branch=${MAIN_BRANCH}" -f "expected_head_sha=${expected}" --jq '.merge_type // "none"' 2>&1)"; then
      gh_err="$out"
      if [[ -z "$token" ]]; then
        printf '%s\n' "gh api 失败: ${gh_err}"
        return 1
      fi
      warn "gh api 失败（${gh_err%%$'\n'*}），改用 GITHUB_TOKEN 直连"
    else
      printf '%s\n' "$out"
      return 0
    fi
  fi

  if [[ -z "$token" ]]; then
    printf '%s\n' "没有 gh CLI 也没有 GITHUB_TOKEN/GH_TOKEN：先 gh auth login，或导出 token 后重跑"
    return 1
  fi
  local body_file status body merge_type
  body_file="$(mktemp)"
  if ! status="$(curl -sS -o "$body_file" -w '%{http_code}' -X POST \
    -H "Authorization: Bearer ${token}" \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/${api}" \
    -d "{\"branch\":\"${MAIN_BRANCH}\",\"expected_head_sha\":\"${expected}\"}")"; then
    rm -f "$body_file"
    printf '%s\n' "curl 请求 api.github.com 失败"
    return 1
  fi
  body="$(cat "$body_file")"
  rm -f "$body_file"
  if [[ "$status" != 2* ]]; then
    printf '%s\n' "HTTP ${status}: ${body}"
    return 1
  fi
  merge_type="$(printf '%s' "$body" | sed -n 's/.*"merge_type"[[:space:]]*:[[:space:]]*"\([a-z-]*\)".*/\1/p')"
  printf '%s\n' "${merge_type:-none}"
}

# 本地 main 只是副本：没有独有提交才快进它，有独有提交就绝不覆盖
fast_forward_local_main() {
  local remote_sha local_main
  remote_sha="$(ls_remote_sha "$MAIN_REMOTE" "$MAIN_BRANCH")"
  local_main="$(git rev-parse "$MAIN_BRANCH" 2>/dev/null || true)"
  if [[ -z "$remote_sha" || -z "$local_main" || "$remote_sha" == "$local_main" ]]; then
    return
  fi
  if ! git merge-base --is-ancestor "$local_main" "$remote_sha"; then
    warn "本地 ${MAIN_BRANCH} 有自己的提交（不在 ${MAIN_REMOTE}/${MAIN_BRANCH} 上），未动它"
    return
  fi
  if [[ "$(git branch --show-current)" == "$MAIN_BRANCH" ]]; then
    run git merge --ff-only "$MAIN_REMOTE/$MAIN_BRANCH"
  else
    run git branch -f "$MAIN_BRANCH" "$MAIN_REMOTE/$MAIN_BRANCH"
  fi
  log "本地 ${MAIN_BRANCH} 已快进到 ${MAIN_REMOTE}/${MAIN_BRANCH}"
}

sync_main_remote() {
  local slug
  slug="$(fork_slug)"
  if (( DRY_RUN )); then
    log "(dry-run) gh api repos/${slug}/merge-upstream -X POST -f branch=${MAIN_BRANCH} -f expected_head_sha=<${MAIN_REMOTE}/${MAIN_BRANCH} 当前 SHA>"
    log "(dry-run) git fetch ${MAIN_REMOTE} --prune；本地 ${MAIN_BRANCH} 仅在无独有提交时快进"
    return
  fi
  local expected merge_type
  expected="$(ls_remote_sha "$MAIN_REMOTE" "$MAIN_BRANCH")"
  if [[ -z "$expected" ]]; then
    die "${MAIN_REMOTE} 上没有分支 ${MAIN_BRANCH}，或 git ls-remote 读不到（先查网络/权限）"
  fi
  log "GitHub Sync fork: ${slug} 的 ${MAIN_BRANCH} ← 上游"
  if ! merge_type="$(merge_upstream "$slug" "$expected")"; then
    die "merge-upstream 失败: ${merge_type}"
  fi
  case "$merge_type" in
    fast-forward) log "fork ${MAIN_BRANCH} 已快进到上游" ;;
    merge) log "fork ${MAIN_BRANCH} 与上游分叉，GitHub 已建 merge commit（${MAIN_BRANCH} 上的独有提交没丢）" ;;
    none) log "fork ${MAIN_BRANCH} 已与上游一致" ;;
    *) log "merge-upstream 返回 merge_type=${merge_type}" ;;
  esac
  run git fetch "$MAIN_REMOTE" --prune
  fast_forward_local_main
}

# 新建 / 快进 / 落后 / 真分叉：只有真分叉才 die，另三种都不会覆盖任何人的提交
reconcile_docs_vs_remote() { # local_ref remote_sha -> 0 可继续 1 需人工
  local local_sha="$1" remote_docs="$2"
  if [[ -z "$remote_docs" ]]; then
    run git push -u "$MAIN_REMOTE" "$DOCS_BRANCH"
    log "${MAIN_REMOTE} 上没有 ${DOCS_BRANCH}，已推上去"
    return 0
  fi
  if [[ "$local_sha" == "$remote_docs" ]]; then
    return 0
  fi
  if git merge-base --is-ancestor "$remote_docs" "$local_sha"; then
    log "${DOCS_BRANCH} 本地领先 ${MAIN_REMOTE}/${DOCS_BRANCH}，先推上去再对齐"
    run git push "$MAIN_REMOTE" "$DOCS_BRANCH"
    return 0
  fi
  if git merge-base --is-ancestor "$local_sha" "$remote_docs"; then
    log "${DOCS_BRANCH} 本地落后于 ${MAIN_REMOTE}/${DOCS_BRANCH}，先快进到远端"
    if [[ "$(git branch --show-current)" == "$DOCS_BRANCH" ]]; then
      run git merge --ff-only "$remote_docs"
    else
      run git branch -f "$DOCS_BRANCH" "$remote_docs"
    fi
    return 0
  fi
  if (( DRY_RUN )); then
    warn "(dry-run) ${DOCS_BRANCH} 本地与 ${MAIN_REMOTE}/${DOCS_BRANCH} 真分叉，真跑会在此中止"
    return 0
  fi
  die "${DOCS_BRANCH} 本地（${local_sha}）与 ${MAIN_REMOTE}/${DOCS_BRANCH}（${remote_docs}）真分叉：先手动处理（git log --left-right --graph adrian...origin/adrian）再同步"
}

sync_work() {
  local remote_main remote_docs local_docs base unique backup
  remote_main="$(ls_remote_sha "$MAIN_REMOTE" "$MAIN_BRANCH")"
  if [[ -z "$remote_main" ]]; then
    die "${MAIN_REMOTE} 上没有分支 ${MAIN_BRANCH}，或 git ls-remote 读不到（先查网络/权限）"
  fi

  if ! git show-ref --verify -q "refs/heads/${DOCS_BRANCH}"; then
    remote_docs="$(ls_remote_sha "$MAIN_REMOTE" "$DOCS_BRANCH")"
    if [[ -n "$remote_docs" ]]; then
      run git branch "$DOCS_BRANCH" "$MAIN_REMOTE/$DOCS_BRANCH"
      log "本地没有 ${DOCS_BRANCH}，已从 ${MAIN_REMOTE}/${DOCS_BRANCH} 建出"
      return
    fi
    run git checkout -b "$DOCS_BRANCH" "$MAIN_REMOTE/$MAIN_BRANCH"
    run git push -u "$MAIN_REMOTE" "$DOCS_BRANCH"
    log "已新建 ${DOCS_BRANCH}（基于 ${MAIN_REMOTE}/${MAIN_BRANCH}）并推到 ${MAIN_REMOTE}"
    return
  fi

  run git checkout "$DOCS_BRANCH"
  run git fetch "$MAIN_REMOTE" --prune
  local_docs="$(git rev-parse "$DOCS_BRANCH")"
  remote_docs="$(ls_remote_sha "$MAIN_REMOTE" "$DOCS_BRANCH")"
  reconcile_docs_vs_remote "$local_docs" "$remote_docs"

  if [[ -n "$remote_docs" && "$remote_docs" == "$remote_main" ]]; then
    log "${DOCS_BRANCH} 已与 ${MAIN_REMOTE}/${MAIN_BRANCH} 一致"
    return
  fi

  if (( DRY_RUN )); then
    log "(dry-run) git branch -f ${DOCS_BRANCH}-backup ${DOCS_BRANCH}"
    if [[ "$SYNC_MODE" == "rebase" ]]; then
      log "(dry-run) git rebase ${remote_main}  # 逐个重放独有提交，SHA 重写"
      log "(dry-run) git push --force-with-lease ${MAIN_REMOTE} ${DOCS_BRANCH}"
    else
      log "(dry-run) git merge ${remote_main} --no-edit  # 原有提交 SHA 不变"
      log "(dry-run) git push ${MAIN_REMOTE} ${DOCS_BRANCH}"
    fi
    log "(dry-run) git branch -D ${DOCS_BRANCH}-backup"
    return
  fi

  backup="${DOCS_BRANCH}-backup"
  run git branch -f "$backup" "$DOCS_BRANCH"
  BACKUP_BRANCH="$backup"

  base="$(git merge-base "$DOCS_BRANCH" "$remote_main")" || die "git merge-base ${DOCS_BRANCH} ${remote_main} 失败（对象缺失？先 git fetch ${MAIN_REMOTE}）"
  unique="$(git rev-list --count "${base}..${DOCS_BRANCH}")"

  if [[ "$unique" -eq 0 ]]; then
    log "${DOCS_BRANCH} 没有独有提交，快进到 ${MAIN_REMOTE}/${MAIN_BRANCH}"
    run git reset --hard "$remote_main"
    run git push "$MAIN_REMOTE" "$DOCS_BRANCH"
    cleanup_backup
    return
  fi

  if [[ "$SYNC_MODE" == "rebase" ]]; then
    log "${DOCS_BRANCH} 有 ${unique} 个独有提交，[rebase] 重放到 ${remote_main} 之后（SHA 重写，需 --force-with-lease）"
    run git rebase "$remote_main"
    run git push --force-with-lease "$MAIN_REMOTE" "$DOCS_BRANCH"
    run git fetch "$MAIN_REMOTE" --prune
    run git reset --hard "$MAIN_REMOTE/$DOCS_BRANCH"
  else
    log "${DOCS_BRANCH} 有 ${unique} 个独有提交，[merge] 把 ${MAIN_REMOTE}/${MAIN_BRANCH} 合进来（原有提交 SHA 不变，普通推送）"
    if git merge-base --is-ancestor "$remote_main" "$DOCS_BRANCH"; then
      log "${MAIN_REMOTE}/${MAIN_BRANCH} 已包含在 ${DOCS_BRANCH} 中，无需合并"
    else
      run git merge "$remote_main" --no-edit -m "merge: ${MAIN_REMOTE}/${MAIN_BRANCH} → ${DOCS_BRANCH}"
    fi
    run git push "$MAIN_REMOTE" "$DOCS_BRANCH"
  fi
  cleanup_backup
}

main() {
  cd_to_git_root
  if [[ -z "$(git branch --show-current)" ]]; then
    die "当前是 detached HEAD，先切到分支再同步"
  fi
  case "$SYNC_MODE" in
    merge | rebase) ;;
    *) die "SYNC_MODE 只允许 merge 或 rebase（当前: ${SYNC_MODE}）：绝不用 squash，squash 会丢独有提交" ;;
  esac
  if ! git show-ref --verify -q "refs/heads/${MAIN_BRANCH}"; then
    die "本地分支 ${MAIN_BRANCH} 不存在"
  fi

  if [[ -n "$SELF_PATH" && "$(git status --porcelain -- "$SELF_PATH" 2>/dev/null || true)" == "?? "* ]]; then
    warn "脚本自身未提交（${SELF_PATH}），本次会被 stash 收起再弹回；建议把它提交到 ${DOCS_BRANCH}"
  fi

  trap restore_on_failure EXIT
  stash_workdir
  sync_main_remote
  sync_work
  trap - EXIT
  restore_one_stash
  log "完成：${MAIN_REMOTE}/${MAIN_BRANCH} 已对齐上游；${DOCS_BRANCH} 已对齐到 ${MAIN_REMOTE}/${MAIN_BRANCH}（模式 ${SYNC_MODE}）"
}

main "$@"
