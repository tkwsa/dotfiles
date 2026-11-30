#!/usr/bin/env bash
# push 前ローカルレビューの「決定論チェック」層。
#
# 位置づけ:
#   Copilot Review / Claude Code Action が停止し、PR への自動レビューがゼロになった。
#   代わりの本体は code-reviewer subagent による別コンテキストレビュー (`/code-review`) で、
#   ここはその前段で「機械が確実に言えること」だけを潰す補助層。
#
#   実測 (2026-09-14 / 業務リポの Copilot inline 指摘 194 件):
#   workflow 16 件 + shell 6 件に actionlint / shellcheck を当てても **再現は 0 件**だった。
#   汎用 linter は意味・リポ内整合の指摘を出さないので、ここを厚くしても AI レビューの
#   代わりにはならない。その前提で、実測で実際に出ていた型のうち機械で確実に言える 2 つだけ
#   自前ルールとして足してある。
#
# 判定範囲: base..HEAD で**変更された行**のみ。既存コードの指摘で毎回止まると
#           bypass が常用になるため、巻き添えを出さない。未コミットの変更は見ない。
#
# 使い方:
#   review-preflight.sh [repo-dir] [base-sha]
#     exit 0 = 指摘なし / チェック実行不能 (ツール未導入)
#     exit 1 = 指摘あり (呼び出し側がレビュー記録を止める)

set -uo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LIB="$SCRIPT_DIR/lib/git-review-range.sh"
if [ ! -f "$LIB" ]; then
  echo "review-preflight: $LIB が無いのでチェックできない" >&2
  exit 2
fi
# shellcheck source=lib/git-review-range.sh
. "$LIB"
command -v resolve_review_base >/dev/null 2>&1 || {
  echo "review-preflight: $LIB を読めたが関数が定義されていない" >&2
  exit 2
}

# 入口でリポジトリのルートに正規化する。ここを怠ると 2 通りに壊れる:
#   相対パス → 後段で cd したときに git -C が二重解決して指摘が消える
#   サブディレクトリ → git diff --name-only はルート相対を返すので存在確認が全部外れ、
#                      変更ファイル 0 件として静かに exit 0 する (モノレポで --record を
#                      引数なしで叩くとこれを踏む)
# どちらも gate が「静かに通る」側に倒れる。
DIR=${1:-$PWD}
# オプションを repo-dir として飲み込むと、存在しないディレクトリ扱いで
# チェックを飛ばしたまま exit 0 になり「合格」に見える
case "$DIR" in
  -?*)
    echo "review-preflight: 不明なオプション $DIR" >&2
    exit 2
    ;;
esac
[ -d "$DIR" ] || {
  echo "review-preflight: $DIR が見つからない" >&2
  exit 2
}
DIR=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || {
  echo "review-preflight: ${1:-$PWD} は git リポジトリではない" >&2
  exit 0
}
BASE=${2:-}

if [ -z "$BASE" ]; then
  BASE=$(resolve_review_base "$DIR") || {
    echo "review-preflight: 起点を解決できないのでチェックを skip" >&2
    exit 0
  }
fi

HEAD_SHA=$(git -C "$DIR" rev-parse HEAD)
[ "$BASE" = "$HEAD_SHA" ] && exit 0

FINDINGS=0       # record を止める指摘の件数
PIN_WARNINGS=0   # 警告のみ (record は止めない)
SKIPPED=""

note_skip() { SKIPPED="${SKIPPED}${SKIPPED:+, }$1"; }

# base..HEAD で追加/変更された行番号を返す (現在の内容側の行番号)
added_lines() {
  git -C "$DIR" diff -U0 "$BASE" HEAD -- "$1" 2>/dev/null \
    | awk '/^@@/ {
        match($0, /\+[0-9]+(,[0-9]+)?/)
        spec = substr($0, RSTART + 1, RLENGTH - 1)
        split(spec, a, ",")
        start = a[1] + 0
        count = (a[2] == "" ? 1 : a[2] + 0)
        for (i = 0; i < count; i++) print start + i
      }'
}

# linter の `path:line:...` 出力を、変更行のものだけに絞って出す
# $1: 対象ファイル (リポジトリ相対), stdin: linter 出力
filter_to_changed_lines() {
  local file=$1 lines
  # BSD awk の -v は改行を含む値を受け取れないので空白区切りで渡す
  lines=$(added_lines "$file" | tr '\n' ' ')
  [ -n "${lines// /}" ] || { cat >/dev/null; return; }
  awk -v keep="$lines" '
    BEGIN { n = split(keep, arr, " "); for (i = 1; i <= n; i++) if (arr[i] != "") want[arr[i] + 0] = 1 }
    {
      # <path>:<line>:... の line を取る
      if (match($0, /:[0-9]+:/)) {
        ln = substr($0, RSTART + 1, RLENGTH - 2) + 0
        if (ln in want) print
      }
    }'
}

# $1: ラベル, $2: 指摘 (1 行 1 件)
# NOTE: パイプの右側で呼ぶと subshell になって FINDINGS の加算が親に残らず、
#       指摘があるのに exit 0 で静かに通る。必ず変数で受けてから呼ぶこと。
report() {
  local label=$1 text=$2 line n=0
  [ -n "$text" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    printf '[%s] %s\n' "$label" "$line"
    n=$((n + 1))
  done <<< "$text"
  FINDINGS=$((FINDINGS + n))
}

CHANGED=$(changed_files "$DIR" "$BASE")
[ -n "$CHANGED" ] || exit 0

WORKFLOWS=$(printf '%s\n' "$CHANGED" | grep -E '^\.github/workflows/.*\.ya?ml$' || true)
# NOTE: bash 3.2 (macOS 同梱) は `$(...)` の中に `case` があるとパターンの `)` を
# コマンド置換の終端と誤認して落ちる。ここでは case を使わない。
SHELLS=$(printf '%s\n' "$CHANGED" | while IFS= read -r f; do
  [ -n "$f" ] || continue
  if printf '%s' "$f" | grep -qE '\.(sh|bash)$'; then
    printf '%s\n' "$f"
  elif ! printf '%s' "${f##*/}" | grep -q '\.'; then
    # 拡張子が無いものは shebang で判定する。
    # `.*sh` だと `#!/bin/zsh` や `env fish` まで拾うので、直前が `/` かスペースであることを要求する
    if head -1 "$DIR/$f" 2>/dev/null | grep -qE '^#!.*[ /](ba)?sh([[:space:]]|$)'; then
      printf '%s\n' "$f"
    fi
  fi
done)

# --- 1. actionlint ----------------------------------------------------------
if [ -n "$WORKFLOWS" ]; then
  if command -v actionlint >/dev/null 2>&1; then
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      out=$( (cd "$DIR" && actionlint -oneline "$f" 2>/dev/null) | filter_to_changed_lines "$f" )
      report actionlint "$out"
    done <<< "$WORKFLOWS"
  else
    note_skip "actionlint 未導入"
  fi
fi

# --- 2. shellcheck ----------------------------------------------------------
# severity は info まで見る。チェックリストに挙げているクォート漏れ (SC2086) は
# info 相当で、warning 止まりだと落ちるため。
# SC1091 (source 先を追えない) だけは除外する: source パスが実行時にしか決まらないのは
# 正常で、-x を付けても解決できない。gate に載せると source を使う全スクリプトで鳴り続ける。
if [ -n "$SHELLS" ]; then
  if command -v shellcheck >/dev/null 2>&1; then
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      out=$( (cd "$DIR" && shellcheck -f gcc -S info -e SC1091 "$f" 2>/dev/null) | filter_to_changed_lines "$f" )
      report shellcheck "$out"
    done <<< "$SHELLS"
  else
    note_skip "shellcheck 未導入"
  fi
fi

# --- 3. upload-artifact のドット始まりパス -----------------------------------
# 実測で Copilot が出していた型。`actions/upload-artifact` は既定でパス構成要素が
# ドットで始まるものを除外するため、`path: .lighthouseci/` は artifact が黙って空になる。
# `./dist` のような単なる相対パスは対象外 (`dist` に解決されて普通に上がる)。
if [ -n "$WORKFLOWS" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    out=$(awk -v file="$f" '
      function is_hidden(v) {
        sub(/^[[:space:]]+/, "", v); sub(/[[:space:]]+$/, "", v)
        gsub(/^["'"'"']|["'"'"']$/, "", v)
        # 先頭の ./ ../ は剥がしてから判定する
        while (v ~ /^\.\.?\//) sub(/^\.\.?\//, "", v)
        # 単独の `.` / `..` はカレントを指すだけで、隠しディレクトリの指定ではない
        if (v == "." || v == "..") return 0
        return (v ~ /^\./)
      }
      function flush() {
        if (in_step && dot_line && !hidden) {
          print file ":" dot_line ": artifact の path がドット始まりだが include-hidden-files が無い (アップロードが空になる)"
        }
        in_step = 0; hidden = 0; dot_line = 0; in_block = 0
      }
      # step の切れ目で 1 つ前の step を判定する (upload-artifact の行自体も切れ目になる)
      # `uses: '"'"'actions/upload-artifact@v4'"'"'` のようにクォートされていても拾う
      /uses:[[:space:]]*["'"'"']?actions\/upload-artifact@/ { flush(); in_step = 1; next }
      /^[[:space:]]*-[[:space:]]/ { flush() }
      in_step && /include-hidden-files:[[:space:]]*true/ { hidden = 1; next }
      # path: | / path: > のブロックスカラー。値は次行以降のインデント行にある
      in_step && /path:[[:space:]]*[|>]/ {
        in_block = 1
        match($0, /^[[:space:]]*/)
        block_indent = RLENGTH
        next
      }
      in_block {
        match($0, /^[[:space:]]*/)
        if ($0 ~ /^[[:space:]]*$/) next
        if (RLENGTH <= block_indent) { in_block = 0 }
        else if (is_hidden($0) && !dot_line) { dot_line = NR; next }
        else next
      }
      in_step && /path:[[:space:]]*[^[:space:]]/ {
        v = $0
        sub(/^.*path:/, "", v)
        if (is_hidden(v)) dot_line = NR
      }
      END { flush() }
    ' "$DIR/$f" | filter_to_changed_lines "$f")
    report artifact "$out"
  done <<< "$WORKFLOWS"
fi

# --- 4. action の pin がリポジトリ内で不揃い (警告のみ) -----------------------
# 実測で Copilot が出していた型。意図的に別バージョンを使うこともあるので記録は止めない。
# 他のチェックと同じく変更行だけを見る (触っていない既存 pin で毎回鳴らさない)。
if [ -n "$WORKFLOWS" ]; then
  ALL_USES=$(git -C "$DIR" grep -h -oE 'uses:[[:space:]]*[A-Za-z0-9._-]+/[A-Za-z0-9._/-]+@[A-Za-z0-9._-]+' \
    -- '.github/workflows' '.github/actions' 2>/dev/null \
    | sed -E 's/uses:[[:space:]]*//')
  if [ -n "$ALL_USES" ]; then
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      pin_out=$(grep -nE 'uses:[[:space:]]*[A-Za-z0-9._-]+/[A-Za-z0-9._/-]+@[A-Za-z0-9._-]+' "$DIR/$f" \
        | sed -E 's/uses:[[:space:]]*//' \
        | while IFS= read -r hit; do
            lineno=${hit%%:*}
            u=$(printf '%s' "${hit#*:}" | grep -oE '[A-Za-z0-9._-]+/[A-Za-z0-9._/-]+@[A-Za-z0-9._-]+' | head -1)
            [ -n "$u" ] || continue
            action=${u%@*}
            ref=${u##*@}
            # 完全一致で数える (grep -F の部分一致だと my-org/actions/checkout@ まで拾う)
            top=$(printf '%s\n' "$ALL_USES" \
              | awk -v a="$action" 'index($0, a "@") == 1' \
              | sort | uniq -c | sort -rn | head -1 | sed -E 's/^ *[0-9]+ //')
            [ -n "$top" ] || continue
            if [ "$top" != "$u" ]; then
              printf '%s:%s: WARN: %s は %s だが、リポジトリ内の多数派は %s\n' \
                "$f" "$lineno" "$action" "$ref" "${top##*@}"
            fi
          done | filter_to_changed_lines "$f")
      if [ -n "$pin_out" ]; then
        printf '%s\n' "$pin_out" | sed 's/^/[pin] /'
        PIN_WARNINGS=$((PIN_WARNINGS + $(printf '%s\n' "$pin_out" | grep -c .)))
      fi
    done <<< "$WORKFLOWS"
  fi
fi

# --- まとめ -----------------------------------------------------------------
[ -n "$SKIPPED" ] && echo "review-preflight: skip ($SKIPPED)" >&2
[ "$PIN_WARNINGS" -gt 0 ] && echo "review-preflight: pin の警告 $PIN_WARNINGS 件 (記録は止めない)" >&2

if [ "$FINDINGS" -gt 0 ]; then
  echo "review-preflight: $FINDINGS 件の指摘。直してからレビュー記録を取り直す (偽陽性なら --record --force)" >&2
  exit 1
fi
exit 0
