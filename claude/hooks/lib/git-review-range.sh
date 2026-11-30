#!/usr/bin/env bash
# push 前レビュー系スクリプトの共通処理。
# `require-code-review.sh` と `review-preflight.sh` が同じ範囲を見るように、
# 起点の解決をここ 1 箇所に置く。source して使う。

# これから push する差分の起点を解決する。
#   1. upstream があればその merge-base
#   2. 無ければ origin の既定ブランチ (解決できなければ origin/main) の merge-base
# 解決できなければ非 0 を返す (呼び出し側がどう扱うかを決める)。
resolve_review_base() {
  local dir=$1 ref
  ref=$(git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null)
  if [ -n "$ref" ] && git -C "$dir" rev-parse --verify --quiet "$ref" >/dev/null 2>&1; then
    git -C "$dir" merge-base HEAD "$ref" 2>/dev/null && return 0
  fi
  ref=$(git -C "$dir" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)
  [ -n "$ref" ] || ref=origin/main
  if git -C "$dir" rev-parse --verify --quiet "$ref" >/dev/null 2>&1; then
    git -C "$dir" merge-base HEAD "$ref" 2>/dev/null && return 0
  fi
  return 1
}

# base..HEAD で変更されたファイルのうち、今も存在するものだけを列挙する
# (削除されたファイルに linter を当てても意味が無い)。
# NOTE: core.quotePath は既定 true で、日本語などの非 ASCII パスを
# `"owner/repo\347..."` の形にエスケープして返す。そのままだと実ファイルと突き合わず、
# 対象が黙って母集団から落ちるので必ず false を指定する。
changed_files() {
  local dir=$1 base=$2 f
  git -C "$dir" -c core.quotePath=false diff --name-only --diff-filter=d "$base" HEAD 2>/dev/null | while IFS= read -r f; do
    [ -n "$f" ] || continue
    [ -f "$dir/$f" ] && printf '%s\n' "$f"
  done
}
