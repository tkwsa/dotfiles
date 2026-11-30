---
name: create-pr
description: "PR作成の実行部 (push → PR作成 → CI監視 → 指摘の自動修正)。通常の PR 作成は /finish が入口。単独起動は「copilotのレビュー指摘あるから修正して」「レビュー指摘は修正した？」「CI直して」「pushして」など既存PRへの対応 (--watch-only) のとき"
---

# Create PR Skill

## Use when

- `/finish` の Step 4 から呼ばれたとき（**通常の PR 作成はこの経路**）
- 既存 PR の自動レビュー指摘を修正したいとき（`--watch-only`）
  - 「copilot のレビュー指摘あるから修正して」「copilot のレビュー指摘あるから修正必要であれば修正して」
  - 「<PR番号> のレビュー指摘は修正した？」「レビュー指摘は全て修正した？」
    → **確認の問いかけでも Step 6 の収集は必ず実行する**。行コメントだけ見て「指摘なし」と答えない
- 既存PRのCIを監視・修正したいとき（「CI直して」「CIこけてる」など）
- 修正済みの内容を push したいとき（「pushして」）→ Step 6-5 として扱い、push 前のローカルレビューを通す
- ユーザーが掃除・レビュー・検証を飛ばすと明示したとき（「そのまま出して」「レビューいらないからPR作って」）

**「PR作成して」「PR作って」と言われた場合は `/finish` を起動する**。掃除・レビュー・検証を通してから
PR を作るのが既定で、このスキルはその実行部にあたる。

## 引数

- `--wait`: CI完了まで監視し、失敗時は自動修正を試行（最大3回）。自動レビューの指摘も自動修正対象に含む
- `--skip-prepush-review`: Step 2 の push 前ローカルレビューをスキップ（`/finish` 経由で直前に `/code-review` を
  通している場合のみ。それ以外では使わない）
- `--draft`: ドラフトPRとして作成
- `--base <branch>`: ベースブランチ指定（デフォルト: main）
- `--watch-only <PR番号 or URL>`: 既存PRに対してCI監視+自動修正のみ実行（PR作成をスキップ）
- `--skip-review-fix`: ClaudeAutoReviewの指摘自動修正をスキップ（CI修正のみ実行）

## 実行モード

このスキルには2つのモードがある:

### 通常モード（デフォルト）

PR作成からCI監視までの全フローを実行する。

### watch-onlyモード（`--watch-only` 指定時）

既存PRに対してCI監視+自動修正のみを実行する。Step 1・Step 2をスキップし、Step 3から開始する。

**PR番号の解決:**
1. `--watch-only` に PR番号またはURLが指定されていればそれを使用
2. 引数なしの場合、現在のブランチに紐づくPRを `gh pr view --json number` で自動検出
3. PRが見つからない場合はエラーとしてユーザーに報告

## 実行フロー

### Step 1: 事前チェック（通常モードのみ）

1. `git status` で未コミットの変更がないか確認
2. 未コミット変更があれば `/commit` スキルを実行
3. `git log main..HEAD` で含まれるコミットを確認
4. `git diff main...HEAD` で全体の差分を把握

### Step 2: PR作成（通常モードのみ）

0. **push 前のローカルレビューを実行**（後述の「push 前のローカルレビュー」節）
   - `--skip-prepush-review` が渡されていればスキップする（`/finish` が直前に `/code-review` を通した場合）
   - Step 6-5 の修正 push では**常に実行する**（スキップ不可）
   - レビュー後に `~/.config/claude/hooks/require-code-review.sh --record <repo-dir>` を実行する
     （**未記録だと次の `git push` が hook に deny される**）
1. リモートにpush: `git push -u origin <current-branch>`
2. コミット履歴から変更内容を分析
3. PRタイトル（70文字以内）とサマリーを生成
4. `gh pr create` で作成

```bash
gh pr create --title "<title>" --body "$(cat <<'EOF'
## Summary
<箇条書き 1-3個>

## Changes
<変更ファイルと概要>

## Test plan
- [ ] テスト項目...

🤖 Generated with [Claude Code](https://claude.com/claude-code)
EOF
)"
```

### Step 3: CI監視（通常モードでは `--wait` 指定時、watch-onlyモードでは常時実行）

1. `gh pr checks <pr-number> --watch` でCI状態を監視
   - `Claude Auto Review` ジョブも監視対象に含まれる（GitHub Actionsジョブとしてchecksに表示される）
2. 全チェックがpassしたら Step 5（マージブロッカーの切り分け）へ進む
3. 失敗した場合は Step 4 へ

### Step 4: CI自動修正（最大3回）

1. `gh pr checks <pr-number>` で失敗チェックを特定
2. 失敗原因を分析：
   - lint失敗 -> `pnpm lintfix` 実行
   - typecheck失敗 -> 型エラーを修正
   - test失敗 -> テストを修正
   - build失敗 -> ビルドエラーを修正
3. 修正をコミット&push
4. CIを再監視（Step 3へ戻る）
5. 3回失敗したら諦めてユーザーに報告

### Step 5: マージブロッカーの切り分け（レビュー対応より先に必ず）

「マージできない」原因を先に確定させる。**Copilot の指摘は多くの場合ブロッカーではない。**

```bash
# 1. 今この PR は何でブロックされているか
gh pr view <pr> -R <owner>/<repo> --json mergeStateStatus,mergeable,reviewDecision,isDraft

# 2. レビューが「必須」かどうかは ruleset を見る（PR 個別の表示では分からない）
gh api repos/<owner>/<repo>/rulesets -q '.[]|select(.target=="branch")|"\(.id) \(.name)"'
gh api repos/<owner>/<repo>/rulesets/<id> -q '.rules[]|"\(.type) \(.parameters//{}|tostring)"'
```

| `mergeStateStatus` | 意味 | やること |
| --- | --- | --- |
| `CLEAN` | **今すぐマージできる** | Copilot の指摘が残っていてもマージ可。ユーザーに「マージできる」と報告する |
| `BEHIND` | main に追いついていない（`strict_required_status_checks_policy: true` のとき発生） | main を取り込んで push。**実測でこれが最頻のブロッカー** |
| `DIRTY` | コンフリクト | 解消する |
| `BLOCKED` | 必須チェック / 必須レビュー未達 | 上の ruleset コマンドで required の中身を特定して潰す |

**`pull_request` ルールの `required_approving_review_count: 0` かつ
`required_review_thread_resolution: false` なら、Copilot のレビューはマージ要件ではない。**
この場合 Copilot が green になるのを完了条件にしない（Step 6-0 のとおり green は原理的に来ない）。

`reviewDecision` が空文字なのは「レビュー未実施」ではなく「レビューが要求されていない」ことが多い。
ここを取り違えると、要らない往復を延々続けることになる。

### Step 6: 自動レビューの収集と仕分け（`--skip-review-fix` 未指定時）

> **2026-09-14 以降、この Step は通常空振りする。** コスト削減で Copilot Review / Claude Code Action が
> 停止し、新規 PR に自動レビューは付かない（ruleset から `copilot_code_review` が削除、Claude 系 workflow の
> run は全部 skipped）。**収集結果が空でも異常ではない**ので、原因調査に時間を使わない。
> この節を残してあるのは (a) 停止前に作られた PR にはまだ指摘が残っているため (b) 設定が戻れば再び効くため。
> 以下の「収束しない」「往復が増える」という記述は `review_on_push: true` だった頃の前提で、
> 現在は成立しない。

レビュアーは2系統あるので**両方**見る。

- **Copilot**（通常のPR。ruleset の `copilot_code_review` で自動起動）: `copilot-pull-request-reviewer[bot]`
- **ClaudeAutoReview**（`daily-improvement` ラベル or `hotfix/` ブランチのみ）: `claude[bot]`

#### 6-0. 前提: Copilot の指摘は収束しない

`review_on_push: true` の下では push のたびに全体が再レビューされ、Copilot は
**その push で変更していないコードにも新規指摘を出す**
（review 本文に `Previously missed (N) — in code that hasn't changed since the last review` と出る）。

実測（`.github/workflows` を変更した PR）: 12ラウンド回して green にならなかった。
7ラウンド目で一度 `Approval recommended` が出たが、次の修正 push で新しい指摘が付いて戻った。
同じ PR 群でもアプリコードの PR は1〜3ラウンドで、workflow / シェルの PR だけが跳ね上がる
（`.github/copilot-instructions.md` に workflow の観点が無く、Copilot が自由連想するため）。

したがって:

- **「Copilot の指摘ゼロ」を完了条件にしない。** ゼロにはならない
- 1件直して push、を繰り返さない。1ラウンドで**全部**畳んで push は1回だけ

#### 6-1. 指摘内容の収集

**review 本文**から全体像を把握（Copilot の `Suppressed comments` はここにしか出ない）:
```bash
gh api repos/{owner}/{repo}/pulls/{pr}/reviews --paginate \
  --jq '.[] | select(.user.login | test("copilot|claude"; "i")) | "=== \(.submitted_at)\n\(.body)"'
```

**インラインコメント**（review comment）から具体的な修正箇所を特定:
```bash
gh api repos/{owner}/{repo}/pulls/{pr}/comments --paginate \
  --jq '[.[] | select(.user.login | test("copilot|claude"; "i")) | {path, line, side, body, created_at, in_reply_to_id}]'
```
- ClaudeAutoReview は `**[CRITICAL]**` / `**[WARNING]**` ラベルで重要度を判別できる
- 対応済みかは `in_reply_to_id` で見る。`in_reply_to_id == null` はスレッドの起点なので「未対応」ではない。
  起点に対する返信の有無で判定する
- stacked PR にしている場合は**関係する PR 全部**に対してこの収集を回す（PR ごとに別スレッドで残る）

#### 6-2. 指摘の仕分け（修正に入る前に必ず）

集めた指摘を3つに分ける。**全部直すのではない。**

| 区分 | 判定基準 | 対応 |
| --- | --- | --- |
| 直す | この PR の差分が原因。バグ / セキュリティ / データ破壊 / 差分が壊した挙動 | この push で直す |
| 別タスク | `Previously missed`（未変更コードへの指摘）、既存実装の設計論、この PR の目的外 | 直さない。`/add-task` でタスク化し、PR のスレッドに1行返信して閉じる |
| 直さない | 意図的な選択、指摘が事実誤認、`INFO` レベル | 理由を1行でスレッドに返信して閉じる |

`Previously missed` をこの PR で直すと差分が増え、**増えた差分が次ラウンドの新規指摘を生む**。
往復が終わらない最大の原因なのでここは機械的に切る。

#### 6-3. 同一観点の兄弟箇所を全部潰す

1件の指摘は**その観点の1例**であって全件ではない。1箇所だけ直して push すると、
Copilot は次のラウンドで残りを出してくる。

実測（同じ workflow 変更の PR）:
- 「`$(jq ...)` の exit code を見ていない」→ round 4 で1箇所 → round 11 で同一ファイルの3箇所を追加で指摘
- 「`path` の正規化漏れ」→ round 9 / 10 / 12 に分割で出た

指摘を受けたら、行ではなく**観点**に変換して差分全体を grep する:

```bash
# 例:「$(jq ...) の exit code を見ていない」→ 同じ書き方を全部出す
git diff origin/main...HEAD --name-only | xargs grep -n '\$(jq'
```

観点ごとに「全出現箇所を直した」を確認してから push する。
grep で全件を確認できない観点は、残っている箇所を PR に列挙して返信する（相手に探させない）。

#### 6-4. 修正の実行

1. インラインコメントがある場合、それを優先的に修正（ファイルパスと行番号が明確なため）
2. インラインコメントがない指摘はサマリーから内容を読み取り、該当コードを特定して修正
3. **修正で新しく追加したコードにも、6-3 の観点を自分で当てる**
   （実測で `Approval recommended` の次に指摘が付いたのは、修正で足したコードが原因）

#### 6-5. 修正のコミット&push

1. **push 前のローカルレビューを実行**（後述。スキップ不可）。レビュー後に
   `~/.config/claude/hooks/require-code-review.sh --record <repo-dir>` で記録する
2. 修正内容をコミット（コミットメッセージ例: `fix(<scope>): address review feedback`、scopeは変更ファイルに応じて `ec` / `backend` / `deps` から選択）
3. `git push` でリモートに反映
4. pushにより `synchronize` イベントが発火し、Copilot / ClaudeAutoReview が自動で再実行される
5. Step 3 に戻ってCIを再監視 → Step 5 の判定表でマージ可否を見る

#### 6-6. 打ち切り基準

- **ラウンド数ではなく「今回の差分が原因の未修正指摘が残っているか」で打ち切る。**
  そのラウンドの指摘が全部「別タスク」「直さない」に分類されたら、そこで終了してマージへ進む
- 保険としての上限は CI 修正（Step 4）と合わせて **3ラウンド**。超えたら打ち切り、
  ユーザーに「残っている指摘の一覧 + 仕分け結果 + Step 5 の判定表（マージ可否）」を報告する
- **Copilot が green にならないことを理由にマージを止めない**（Step 5 で required でないと確認済みなら）

## push 前のローカルレビュー

**目的**: 2026-09-14 にコスト削減で Copilot Review / Claude Code Action が停止し、
**PR に自動レビューは付かなくなった**（ruleset から `copilot_code_review` ルールが削除済み）。
以前この節の目的は「自動レビューとの往復を減らす」ことだったが、いまは
**ここで見落とした分は誰も見ないまま本番に出る**。唯一の検出機会として通す。

**強制のされ方**: PreToolUse hook `~/.config/claude/hooks/require-code-review.sh` が `git push` を捕まえ、
`<git-dir>/claude-code-review-mark` の sha が HEAD と一致しなければ deny する。
つまりこの節は「守るべき手順」ではなく**通らないと push できないゲート**になっている。

**手順**（初回 push・修正 push のどちらでも実行する）: `/code-review` skill の「実行手順」に従う。

1. これから push する差分を確定させる（未コミット分は先にコミットする）
2. 決定論チェック: `~/.config/claude/hooks/require-code-review.sh --preflight <repo-dir>`
3. **第三者レビュー**: `code-reviewer` subagent を 1 回起動して差分を渡す
   （自分でチェックリストを当てて済ませない。実装した本人がレビュアーを兼ねると盲点が残る）
4. 見つかった分は**この push に含めて**直す。直さないと判断したものは理由を1行で控えておく
5. `/verify` が未実行なら実行してから push する
6. レビュー完了を記録する: `~/.config/claude/hooks/require-code-review.sh --record <repo-dir>`
   （記録時に preflight が再実行される。偽陽性のときだけ `--record --force`）

**deny されたときの復帰**: hook のメッセージにある差分範囲を `/code-review` に当て、直す分を同じ push に
含めてから `--record` して再 push する。**記録だけ先に取ってレビューを飛ばさない**（ゲートの意味が消える）。

**バイパス**: ユーザーが明示的に「レビューいらないから push して」と言った場合に限り、
`CLAUDE_REVIEW_BYPASS=1 git push ...` で 1 回だけ迂回できる。こちらの判断では使わない。

**差分の種類で見る観点を切り替える**:

停止前の実測（インライン指摘 194 件）では **64% が ts/tsx** に出ていた。重心はアプリコードのロジック。
`.github/workflows/**` やシェルは合計 11% で、そこは `review-preflight.sh` が一部を機械的に拾う
（ただし汎用 linter の再現率は 0/22 なので、拾えなかった分は subagent 側で見る）。

**やらないこと**:

- 指摘を1件ずつ直して1件ずつ push する（まとめて直して1回で push する）
- subagent を 2 回を超えて回す（収束しないときは回数ではなく判断で閉じる）
- 記録だけ先に取ってレビューを飛ばす（ゲートの意味が消える）
- 自動レビューが付いていないことを理由に PR を止める
  （そもそも付かなくなった。マージ要件は Step 5 で ruleset を見て判定する）

## PRテンプレート

### タイトル規則

- `feat(scope): 説明` - 新機能
- `fix(scope): 説明` - バグ修正
- `refactor(scope): 説明` - リファクタリング
- `chore(scope): 説明` - メンテナンス

### スコープ

- `ec`: フロントエンド
- `backend`: バックエンド
- `deps`: 依存関係

## 注意事項

- mainブランチから直接PRを作らないこと
- 機密情報が含まれていないことを確認
- `~/tasks` のタスク番号（`#0123` 等）を PR タイトル・本文に記載しないこと（個人管理用のため。チケット参照は JIRA 番号を使う）
- 大きな変更は分割PRを検討
- PRのURLを必ずユーザーに報告すること
- ClaudeAutoReviewはドラフトPR・renovateラベル・tagprラベル付きPRではスキップされる。
  通常のPRのレビュアーは Copilot（`copilot-pull-request-reviewer[bot]`）で、ClaudeAutoReview は
  `daily-improvement` ラベル or `hotfix/` ブランチに絞り込み済み
- レビュー修正のpushで `synchronize` イベントが発火し、auto-reviewが再実行される（古いコメントはワークフロー側で自動最小化される）。
  Copilot も ruleset の `review_on_push: true` により push ごとに再レビューされるため、
  **push 前のローカルレビューで指摘を先回りして潰す**（後述の節）
- CI修正とレビュー修正のリトライ回数は合算でカウントする（合計最大3ラウンド）
- **Copilot は必須レビュアーとは限らない。** ruleset の `pull_request` ルールが
  `required_approving_review_count: 0` / `required_review_thread_resolution: false` なら、
  required は status check だけで、Copilot が green にならなくてもマージできる。
  「マージできない」と感じたら Step 5 の切り分けを先にやる（実測では原因の大半が `BEHIND`）
