#!/usr/bin/env bash
# PreToolUse(Bash) hook: git push の前にコードレビューを通したことを強制する。
#
# skill (/finish Step 2, /create-pr の push 前ローカルレビュー) は文章の約束でしかなく、
# `git push` を直接叩けば素通りする。ここで hard gate にする。
#
# 判定: これから push する差分 (base..HEAD) にコード相当のファイルが含まれるなら、
#       `<git-dir>/claude-code-review-mark` の中身が HEAD の sha と一致していなければ deny。
#
# 使い方:
#   （hook として）    stdin に PreToolUse の JSON
#   （レビュー記録）    require-code-review.sh --record [--force] [repo-dir]
#   （決定論チェック）  require-code-review.sh --preflight [repo-dir]
#   （起点の確認）      require-code-review.sh --base [repo-dir]
#   （状態確認）        require-code-review.sh --status [repo-dir]

set -uo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# 起点解決は lib と共有する。読めないまま進むと resolve_review_base が未定義になり、
# 「起点を解決できない」という誤った理由で全 push が deny されるので fail-closed にする。
if [ ! -f "$SCRIPT_DIR/lib/git-review-range.sh" ]; then
  echo "require-code-review: $SCRIPT_DIR/lib/git-review-range.sh が無い" >&2
  exit 2
fi
# shellcheck source=lib/git-review-range.sh
. "$SCRIPT_DIR/lib/git-review-range.sh"

MARK_NAME="claude-code-review-mark"

# repo-dir の位置にオプションらしき文字列が来たら止める。
# 黙って飲み込むと存在しないディレクトリ扱いになり、チェックを飛ばしたまま合格に見える。
reject_option_arg() {
  case "${1:-}" in
    -?*)
      echo "require-code-review: 不明なオプション $1" >&2
      exit 2
      ;;
  esac
}

mark_path() {
  local dir=$1 gitdir
  gitdir=$(git -C "$dir" rev-parse --absolute-git-dir 2>/dev/null) || return 1
  printf '%s/%s' "$gitdir" "$MARK_NAME"
}

# --- 明示モード -------------------------------------------------------------

case "${1:-}" in
  --record)
    force=0
    dir=""
    shift
    for arg in "$@"; do
      case "$arg" in
        --force) force=1 ;;
        -*)
          echo "require-code-review: 不明なオプション $arg" >&2
          exit 2
          ;;
        *) dir=$arg ;;
      esac
    done
    dir=${dir:-$PWD}
    sha=$(git -C "$dir" rev-parse HEAD 2>/dev/null) || {
      echo "require-code-review: $dir は git リポジトリではない" >&2
      exit 1
    }
    # 決定論チェック (linter / 実測ベースのルール) を通っていない差分は記録させない。
    # AI レビューの検出力とは別腹で、機械が確実に言える分だけここで止める。
    if [ "$force" -eq 0 ]; then
      if [ -x "$SCRIPT_DIR/review-preflight.sh" ]; then
        if ! "$SCRIPT_DIR/review-preflight.sh" "$dir"; then
          echo "require-code-review: preflight の指摘が残っているため記録しない" >&2
          exit 1
        fi
      else
        # 黙って no-op にすると決定論チェックが恒久的に外れたことに誰も気づけない
        echo "require-code-review: review-preflight.sh を実行できないので決定論チェックを飛ばした" >&2
      fi
    fi
    mark=$(mark_path "$dir") || exit 1
    printf '%s %s\n' "$sha" "$(date '+%Y-%m-%dT%H:%M:%S%z')" > "$mark"
    echo "require-code-review: reviewed ${sha:0:7} を記録 ($mark)"
    exit 0
    ;;
  --preflight)
    # 決定論チェックだけを単体で実行する。
    # `review-preflight.sh` を直接叩いてもいいが、そちらは allowlist に無く承認プロンプトが出るため、
    # レビュー手順からはこのサブコマンド経由で呼ぶ。
    # 引数はそのまま透過する ([repo-dir] [base-sha])。
    shift
    exec "$SCRIPT_DIR/review-preflight.sh" "$@"
    ;;
  --base)
    # skill / 手作業が gate と同じ起点を使えるようにする。
    # ここを別実装にすると「レビューした範囲」と「push される範囲」がズレる。
    reject_option_arg "${2:-}"
    resolve_review_base "${2:-$PWD}" || {
      echo "require-code-review: 起点を解決できない" >&2
      exit 1
    }
    exit 0
    ;;
  --status)
    reject_option_arg "${2:-}"
    dir=${2:-$PWD}
    sha=$(git -C "$dir" rev-parse HEAD 2>/dev/null) || exit 1
    mark=$(mark_path "$dir") || exit 1
    if [ -f "$mark" ]; then
      echo "HEAD=${sha:0:7} mark=$(cut -d' ' -f1 "$mark" | cut -c1-7) at=$(cut -d' ' -f2 "$mark")"
    else
      echo "HEAD=${sha:0:7} mark=(なし)"
    fi
    exit 0
    ;;
esac

# --- hook モード ------------------------------------------------------------

INPUT=$(cat)

deny() {
  local reason=$1
  jq -n --arg r "$reason" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

# jq が無いと判定できない。gate なので fail-closed にする。
if ! command -v jq >/dev/null 2>&1; then
  echo "require-code-review: jq が無いため push 前レビューの判定ができない" >&2
  exit 2
fi

TOOL=$(printf '%s' "$INPUT" | jq -r '.tool_name // ""')
[ "$TOOL" = "Bash" ] || exit 0

COMMAND=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // ""')
CWD_FROM_INPUT=$(printf '%s' "$INPUT" | jq -r '.tool_input.cwd // ""')

# git push か。
# 行頭 / `&&` `||` `;` `|` `(` の直後だけを起点として見る (heredoc 中の説明文や
# 引用符の中の "git push" で誤爆させないため)。env 代入と git のオプションは読み飛ばす。
GIT_PUSH_RE='(^|[&;|(])[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git([[:space:]]+-{1,2}[A-Za-z][^[:space:]]*([[:space:]]+[^-][^[:space:]]*)?)*[[:space:]]+push([[:space:]]|$|&|;|\|)'
printf '%s' "$COMMAND" | grep -qE "$GIT_PUSH_RE" || exit 0

# 判定は「実際にマッチした push のセグメント」に対して行う (説明文の中の文字列を拾わないため)
PUSH_SEG=$(printf '%s' "$COMMAND" | grep -oE "${GIT_PUSH_RE}[^|;&]*" | tail -1)
PUSH_SEG=${PUSH_SEG%% #*}   # 行末コメントは引数として扱わない

# 副作用の無い push / ブランチ削除は対象外
printf '%s' "$PUSH_SEG" \
  | grep -qE -- '[[:space:]](--dry-run|--delete|-d)([[:space:]]|$)' \
  && exit 0

# 明示バイパス（ユーザーの指示があるときだけ使う。skill 側に手順を書いてある）
# push コマンドの env 前置きとして書かれている場合だけ有効にする
if printf '%s' "$COMMAND" \
  | grep -qE 'CLAUDE_REVIEW_BYPASS=1[[:space:]]+([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*git[[:space:]]'; then
  echo "require-code-review: CLAUDE_REVIEW_BYPASS=1 のため gate をスキップ" >&2
  exit 0
fi

# 対象リポジトリ: コマンド内の `git -C <path>` → 最後の `cd <path>` → tool_input.cwd → $PWD
detect_dir() {
  local p
  p=$(printf '%s' "$COMMAND" \
    | grep -oE '(^|[[:space:]&;|(])git[[:space:]]+-C[[:space:]]+("[^"]+"|'"'"'[^'"'"']+'"'"'|[^[:space:]&;|]+)' \
    | tail -1 | sed -E "s/^[[:space:]&;|(]*git[[:space:]]+-C[[:space:]]+//; s/^[\"']//; s/[\"']$//")
  if [ -n "$p" ]; then printf '%s' "$p"; return; fi
  p=$(printf '%s' "$COMMAND" \
    | grep -oE '(^|[[:space:]&;|(])cd[[:space:]]+("[^"]+"|'"'"'[^'"'"']+'"'"'|[^[:space:]&;|]+)' \
    | tail -1 | sed -E "s/^[[:space:]&;|(]*cd[[:space:]]+//; s/^[\"']//; s/[\"']$//")
  if [ -n "$p" ]; then printf '%s' "$p"; return; fi
  if [ -n "$CWD_FROM_INPUT" ]; then printf '%s' "$CWD_FROM_INPUT"; return; fi
  printf '%s' "$PWD"
}

DIR=$(detect_dir)
# shellcheck disable=SC2088  # case パターンとしてのリテラル ~ を意図している
case "$DIR" in
  '~') DIR=$HOME ;;
  '~/'*) DIR="$HOME/${DIR#\~/}" ;;
esac
[ -d "$DIR" ] || exit 0
git -C "$DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

HEAD_SHA=$(git -C "$DIR" rev-parse HEAD 2>/dev/null) || exit 0

# push される範囲の起点を決める (lib/git-review-range.sh: upstream → origin の既定ブランチ)
BASE=$(resolve_review_base "$DIR") || BASE=""

if [ -z "$BASE" ]; then
  deny "push 範囲の起点 (upstream / origin の既定ブランチ) を解決できないため、レビュー要否を判定できない。
先に \`git fetch origin\` してから push するか、レビュー済みなら次を実行して記録する:
  ~/.config/claude/hooks/require-code-review.sh --record $DIR"
fi

[ "$BASE" = "$HEAD_SHA" ] && exit 0  # 新しいコミットが無い

# core.quotePath=false: 非 ASCII パスがエスケープされて実ファイルと突き合わなくなるのを防ぐ
FILES=$(git -C "$DIR" -c core.quotePath=false diff --name-only "$BASE" HEAD 2>/dev/null)
[ -n "$FILES" ] || exit 0

# md / txt / docs だけの差分はコードレビュー対象外
CODE_FILES=""
COUNT=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "$f" in
    *.md|*.mdx|*.txt|docs/*|*/docs/*) continue ;;
  esac
  CODE_FILES="${CODE_FILES}${f}"$'\n'
  COUNT=$((COUNT + 1))
done <<< "$FILES"

[ "$COUNT" -gt 0 ] || exit 0

MARK=$(mark_path "$DIR") || exit 0
MARKED=""
[ -f "$MARK" ] && MARKED=$(cut -d' ' -f1 < "$MARK")

if [ "$MARKED" = "$HEAD_SHA" ]; then
  echo "require-code-review: reviewed ${HEAD_SHA:0:7} を確認、push を許可" >&2
  exit 0
fi

SAMPLE=$(printf '%s' "$CODE_FILES" | grep . | head -5 | sed 's/^/  - /')

if [ -n "$MARKED" ]; then
  STATE="レビュー済みは ${MARKED:0:7} で、HEAD ${HEAD_SHA:0:7} はその後のコミットを含む"
else
  STATE="このリポジトリでレビュー記録が無い"
fi

deny "push 前のコードレビューが未実施 ($STATE)。

対象: $COUNT ファイル (${BASE:0:7}..${HEAD_SHA:0:7})
$SAMPLE

1. \`/code-review\` で上記の差分をレビューし、直す分は同じ push に含める
2. 完了したら記録する:
   ~/.config/claude/hooks/require-code-review.sh --record $DIR
3. もう一度 push する"
