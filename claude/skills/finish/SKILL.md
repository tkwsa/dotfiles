---
name: finish
description: "実装一段落の掃除→レビュー→検証→PR作成を一発で回す。「PR作成して」「PR作って」「修正してPR作成して」「終わった」「finish」と言われたら起動。PR 作成の依頼はこのスキルが入口"
---

# Finish Skill

実装が一段落したときの定型ルーチン (simplify → code-review → verify → PR作成) を順番に回す。

## Use when

- ユーザーが「PR作成して」「PR作って」「修正してPR作成して」と言ったとき
  （**PR 作成の依頼はこのスキルが入口**。`/create-pr` を直接呼ぶのは下記の例外時のみ）
- ユーザーが「終わった」「finish」「実装完了」「仕上げて」と言ったとき
- 実装後に毎回手で `/simplify` `/code-review` `/verify` `/create-pr` を順に叩いていた人の代替
- `/next` のサブフェーズとして呼ばれたとき

### `/create-pr` を直接呼ぶ例外

- 既存 PR の CI 監視・レビュー指摘修正だけをしたいとき（`--watch-only`）
  例:「copilot のレビュー指摘あるから修正して」「<PR番号> のレビュー指摘は修正した？」「CI直して」
- ユーザーが掃除・レビュー・検証を飛ばすと**明示した**とき（「そのまま出して」「レビューいらないからPR作って」）
- 対象が PR 作成の実行部そのものを差し替える作業のとき

## 起動前チェック

`git status` を実行し、以下を判定する:

- **未コミット変更も `git log main..HEAD` も無い** → 「掃除対象が無い」と報告して終了
- **`main` / `develop` ブランチで作業中** → ブランチ規約違反。ユーザーに作業ブランチ作成を提案して停止
- それ以外 → 続行

## 実行フロー

### Step 1: simplify (掃除フェーズ)

組み込みの `/simplify` を呼び出す。`/simplify` は変更コードに対して reuse / simplification / efficiency / altitude のクリーンアップ系レビューを実行し、修正まで適用する (bug-hunting は行わない)。

- `/simplify` が修正を入れたら、そのまま Step 2 に進む
- 何も指摘が無ければ「掃除事項なし」とログだけ残して Step 2 に進む

### Step 2: code-review (バグ探しフェーズ)

`/code-review` skill を呼び出す。simplify では拾わないバグ・ロジック誤り・抜け漏れを検出する。

**2026-09-14 以降、Copilot Review / Claude Code Action は停止していて PR に自動レビューは付かない。
この Step が唯一の第三者チェック**なので飛ばさない。skill 側の手順どおり
(a) `review-preflight.sh` の決定論チェック → (b) `code-reviewer` subagent による第三者レビュー、
の順で回す。**自分でレビューして済ませない** (自分の実装意図を前提にすると盲点が残る)。

- 指摘ゼロ → Step 3 へ
- 指摘あり → 内容を読んで修正を適用する。**致命的指摘 (バグ・セキュリティ) は必ず潰す**。スタイル/好み系で判断に迷うものはユーザーに確認
- 修正を入れたら、Step 1 で既に simplify 済みなので**再 simplify はしない** (やり過ぎループ防止)。そのまま Step 3 へ
- 再レビューは最大 1 回まで。それ以上は回さず、残りは判断して閉じる
- 修正のコミットまで終えたら `~/.config/claude/hooks/require-code-review.sh --record <repo-dir>` で
  レビュー完了を記録する。**未記録だと Step 4 の push が PreToolUse hook に deny される**。
  記録時に preflight が再実行されるので、決定論チェックの指摘が残っていると記録できない

### Step 3: verify (検証フェーズ)

`/verify` skill を呼び出す。変更ファイル (Step 2 の修正反映後) から種別を判定し、format / lint / typecheck / test を実行する。

- 全項目グリーン → Step 4 へ
- verify の修正でコミットを積んだ場合は、その分をレビューしてから `--record` を取り直す
  (記録は HEAD の sha に紐づくため、積んだ時点で Step 2 の記録は無効になる)
- 失敗があれば原因を直してから再 verify。直せない場合は **PR 作成に進まず** ユーザーに報告して停止する (中途半端な PR を作らない)

### Step 4: create-pr (PR フェーズ)

`/create-pr` skill を呼び出す。内部で `/commit` 経由で未コミット分をまとめ、PR を作成する。

- 引数 `--wait` が `/finish` に渡されていればそのまま透過する (`/finish --wait` → `/create-pr --wait`)
- Step 2 の `/code-review` 以降にコードを直していなければ `--skip-prepush-review` を渡す (二重レビュー防止)。
  Step 3 の verify で直した場合は渡さず、`/create-pr` 側で push 前レビューを回させる
- マージは絶対にしない (人間の仕事)

## 引数

- `--wait`: `/create-pr --wait` を呼んで CI 完了まで監視する
- `--skip-simplify`: simplify をスキップ (細かい WIP コミット時など)
- `--skip-review`: code-review をスキップ (急ぎでドラフト出したいとき)
- `--skip-verify`: verify をスキップ (急ぎでドラフト出したいときのみ。通常は必ず verify)
- `--security`: Step 2 と並行して `/security-review` も実行する (認証/権限/外部入力を触ったとき)

## 完了報告

最後に1〜2行でまとめる:

```
finish 完了。simplify=<件数 or なし>、review=<指摘N件・修正済>、verify=OK、PR=<URL>
```

途中で詰まった場合は PR URL の代わりに `<step> failed: <内容>` と報告する。

## 注意

- このスキルは **PR 作成までで止まる**。マージはしない。
- `/next` から呼ばれた場合は、知識昇格 (`_epic.md` 更新) はこのスキルの責務ではなく `/next` 側で行う。
- `refine-test` や `codex review` は人によっては定型に入れているが、このスキルでは扱わない (本人のスキル/CLIに依存するため)。必要なら別途呼ぶ。
- Step 2 で `/code-review` を通しているので、Step 4 の `/create-pr` には `--skip-prepush-review` を渡す
  (`/create-pr` の push 前ローカルレビューと二重に走るのを防ぐ)。ただし **Step 3 の verify 後にコードを直した場合は渡さない** (直した分が未レビューになるため)。
- code-review でレビュアー (Claude) が**修正をやり過ぎる**傾向があるので、致命的でない指摘は無理に潰さなくてよい。判断に迷うものは確認を取る。
