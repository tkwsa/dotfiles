---
name: code-review
description: "コードレビューを実行。PRレビューやコード品質チェックを依頼されたときに使用"
---

# Code Review Skill

## 前提: 自動レビューは止まっている

2026-09-14 にコスト削減で Copilot Review と Claude Code Action が止まった
（両リポジトリの branch ruleset から `copilot_code_review` ルールが削除され、
Claude 系 workflow の run は全部 skipped）。**PR に対する第三者レビューはゼロ**で、
このスキルが唯一のチェックになる。見落としはそのまま本番に出る。

## Use when

- PRのコードレビューを依頼されたとき
- 実装したコードの品質チェックを求められたとき
- リファクタリングの提案を求められたとき
- push する差分を自分でレビューするとき（`/finish` Step 2 から必ず通る）

## 実行手順

### Step 1: 決定論チェック (preflight)

```bash
~/.config/claude/hooks/require-code-review.sh --preflight <repo-dir>
```

変更された**行**に対して actionlint / shellcheck と実測ベースの自前ルールを当てる。
既存コードの警告は巻き込まない。ツールが無い環境では skip する（fail-open）。

ここで落ちたら先に直す。**この層に期待しすぎないこと**: 実測（自動レビューが実際に出していた
workflow 16 件 + shell 6 件）で、汎用 linter の再現率は **0/22 件**だった。
自動レビューの指摘は「意味・リポジトリ内整合」の話で、静的 linter の守備範囲外にある。
検出力の本体は Step 2。

### Step 2: subagent による第三者レビュー（本体）

**自分でレビューしない**。`code-reviewer` subagent に投げる。実装したセッションが
そのままレビューすると、自分の実装意図を前提にしてしまい盲点がそのまま残る。
subagent は会話履歴を持たないので、差分とリポジトリの現物だけから判断する。

```bash
# 起点は gate と同じものを使う。別実装にすると「レビューした範囲」と
# 「push される範囲」がズレて、見ていない差分が記録済みとして通る
BASE=$(~/.config/claude/hooks/require-code-review.sh --base <repo>) || { echo "起点を解決できない" >&2; exit 1; }
git -C <repo> -c core.quotePath=false diff "$BASE" HEAD > <scratchpad>/review-diff.patch
git -C <repo> log --format='%s%n%n%b' "$BASE"..HEAD > <scratchpad>/review-intent.txt

# 空の diff を渡すと subagent は当然「指摘ゼロ」を返す。そこで止める (echo だけだと続行してしまう)
[ -s <scratchpad>/review-diff.patch ] || { echo "diff が空。起点の解決を確認する" >&2; exit 1; }
```

そのうえで Agent tool を `subagent_type: "code-reviewer"` で 1 回だけ起動し、次を渡す:

- `diff`: `<scratchpad>/review-diff.patch`
- `repo`: リポジトリのルートパス
- `intent`: `<scratchpad>/review-intent.txt`
- `checklist`: `~/.config/claude/skills/code-review/review-checklist.md`
  （**この SKILL.md は渡さない**。手順書なので、読ませると subagent がさらに subagent を起動しにいく）

**1 つの差分につき起動は 1 回**。指摘を直したあとの再レビューは最大 1 回まで
（Copilot 時代に 12 ラウンド回して収束しなかった前例がある）。
`fork` は使わない（会話文脈を継ぐと第三者性が消える）。

### Step 3: 指摘の処理

- Critical（バグ・セキュリティ）は必ず潰す
- Warning は原則直す。直さないなら理由を残す
- Info / 好みの範囲は無理に潰さない
- 直したら **同じ push にまとめる**。「1 件直して push」を繰り返さない

### Step 4: 記録

指摘の修正をコミットしてから、下の「レビュー完了の記録」に従って記録する。

## レビュー観点

観点の本体は [`review-checklist.md`](review-checklist.md) に置いてある。
subagent には**そのファイルのパスを渡す**（この SKILL.md は手順書なので渡さない）。

観点の見出しだけ再掲する:

1. コード品質 / 2. TypeScript・型安全性 / 3. React・Next.js / 4. GraphQL・Backend /
5. パフォーマンス / 6. テスト / 7. 自動レビューが頻出で指摘していた観点

## 出力フォーマット

```markdown
## コードレビュー結果

### 必須対応
- [ファイル:行番号] 問題の説明
  - 修正提案

### 推奨対応
- [ファイル:行番号] 改善点
  - 改善案

### 良い点
- [具体的に良かった実装や設計]

### 質問・確認事項
- [意図が不明な箇所への質問]
```

## レビュー完了の記録 (push gate)

`git push` は PreToolUse hook (`~/.config/claude/hooks/require-code-review.sh`) が捕まえていて、
レビュー記録が無い差分は **deny される**。これから push する自分の差分をレビューし終えたら、
指摘の修正をコミットしたあとに記録する:

```bash
~/.config/claude/hooks/require-code-review.sh --record <repo-dir>
```

- `--record` は内部で `review-preflight.sh` を走らせる。決定論チェックに指摘が残っていると記録できない。
  偽陽性だと判断したときだけ `--record --force <repo-dir>` で通す（**判断した理由をその場で言葉にすること**）
- 記録は **HEAD の sha に紐づく**。記録後にコミットを積むと再び deny されるので、再レビューして記録し直す
- 記録するのは「自分がこれから push する差分をレビューしたとき」だけ。
  他人の PR を読んだだけのときは記録しない
- md / txt / docs 配下だけの差分は gate の対象外（記録不要）
- 現在の状態は `--status <repo-dir>` で見られる

## チェックリストの更新

自動レビューが止まったので、上の「観点」は**放っておくと古びるだけ**になった。
供給源を自分に切り替える。次のどれかが起きたら、その型を観点節に 1 行足す:

- レビューを通したのに後からバグが見つかった（**最優先**。レビューの穴がそこにある）
- CI / 本番で落ちて、差分を見れば気付けたはずだった
- 同じ指摘を自分で 2 回以上書いた（型になっている証拠）

書くのは「どう壊れるか」まで。「〜に注意」だけの行は次に読んでも判断に使えないので足さない。

## レビューの姿勢

- 批判ではなく改善提案を心がける
- コードの意図を理解しようとする
- 過度な指摘は避け、重要な点に集中する
- 良い実装は積極的に褒める
