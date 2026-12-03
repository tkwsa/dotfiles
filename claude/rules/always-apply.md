# 常時適用ルール

## 回答言語

- 日本語で回答すること

## ブランチルール

- mainブランチおよびdevelopブランチで直接コミットしないこと

## 命名規則

- ファイル名: kebab-case（`header-menu.tsx`, `user-service.ts`）
- 変数/関数: camelCase（`getUserData`, `isValidEmail`）
- コンポーネント/クラス/型: PascalCase（`HeaderMenu`, `UserService`）
- 定数: SCREAMING_SNAKE_CASE（`API_BASE_URL`）
- 未使用変数: アンダースコアプレフィックス（`_unusedVar`）

## パッケージマネージャ

- pnpmのみを使用すること（npm, yarnは使用禁止）
- `npx` / `pnpx` / `npm exec` / `pnpm dlx` / `pnpm exec` は使用禁止。package.json の scripts に定義されたものだけを `pnpm <script>` / `pnpm run <script>` で実行すること
- scripts に該当が無い場合は実行せずユーザーに確認する（script の追加を提案する）。`pnpm <bin>` や `node_modules/.bin` の直接実行で回避しないこと

## タスク番号の扱い

- `~/tasks` で管理しているタスク番号（4桁連番: `#0123`, `0123-slug` 等）は個人管理用の識別子であり、PRタイトル・PR本文・コミットメッセージ・コード内コメントに記載しないこと
- 外部リポジトリでチケット参照が必要な場合は JIRA 等のチーム共有のチケット番号を使うこと

## コマンド実行

- コマンドは必ずカレントワーキングディレクトリで実行すること
- git worktreeで作業している場合、ルートリポジトリのパスに `cd` して実行しないこと
- `gh` などのCLIツールもworktreeのディレクトリ内で実行すること

## コード品質

- `any`, `unknown`, `never`型は可能な限り避け、明示的な型を使用すること
- デフォルトエクスポートは避け、名前付きエクスポートを優先すること
- コード変更後は必ず format, lint, typecheck を実行すること
- **push 前に必ずコードレビューを通すこと**。`/code-review` で差分を見て、直す分は同じ push に含める。
  レビュー後は `~/.config/claude/hooks/require-code-review.sh --record <repo-dir>` で記録する
  (未記録の `git push` は PreToolUse hook が deny する)
