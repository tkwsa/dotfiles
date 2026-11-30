# Headroom 導入検証メモ (#0023)

- 検証日: 2026-06-23
- 対象バージョン: headroom-ai v0.27.0 (2026-06-22)
- リポジトリ: https://github.com/chopratejas/headroom (PyPI: `headroom-ai`)
- 公式 llms.txt: https://headroom-docs.vercel.app/llms.txt

## 4形態の整理

| 形態 | 起動 | 介入レイヤ | 採用条件 |
|---|---|---|---|
| Library | `from headroom import compress` を自前コードに埋め込み | アプリ内部 | 自作のLLM呼び出しコードがある場合のみ |
| Proxy | `headroom proxy --port 8787` + `ANTHROPIC_BASE_URL=http://127.0.0.1:8787` | HTTPプロキシ | 全LLMクライアントに割込みたい時。env を恒久 export すると Claude Code 以外も巻き込む |
| MCP | `headroom_compress` / `headroom_retrieve` / `headroom_stats` を MCP host に登録 | LLM が tool として呼ぶ | LLM側で「これ圧縮したい」と判断させたい場合。proxy より遅延気味 |
| wrap | `headroom wrap claude` (codex / aider / copilot 等) | wrap 子プロセスにだけ env を渡す | Claude Code 単発起動。env が他CLIに漏れない。**今回採用** |

`headroom init claude --global` = wrap を恒久化する durable installer (settings.json に hooks と provider routing を書込)。
強いが副作用が読みづらいので、まずは alias による wrap で導入し、安定したら init に昇格する方針が安全。

## CCR (Compress-Cache-Retrieve) と KV cache 整合性

- 圧縮はリバーシブル: 原本はローカル(`~/.headroom/`)にキャッシュされ、LLMが `headroom_retrieve` で復元呼び可能
- `CacheAligner` が prefix を安定化させ、Anthropic / OpenAI の KV cache がヒットするよう保つ
- Claude Code 固有の問題 (`ANTHROPIC_BASE_URL` を変更すると tool deferral が解除され全 tool schema が prompt に乗ってしまう / Issue #746) は `--tool-search true` (デフォルト) で対策済み
- 結論: prompt cache を壊さない設計。`/finish` 等の自前 skill にも干渉しない

## HEADROOM_OUTPUT_SHAPER

- 既定 OFF。`export HEADROOM_OUTPUT_SHAPER=1` で有効化
- 効果: (1) verbosity steering = system prompt 末尾に "be terse" 注記を付与 (cache hit 維持のため末尾), (2) effort routing = tool結果再開ターンで thinking effort を下げる
- 計測: `headroom output-savings` で counterfactual 推定 + 95% CI。`HEADROOM_OUTPUT_HOLDOUT=0.1` で 10% を未圧縮 control に回せば measured 値に
- 出力課金は Opus で input の 5倍なので、ON にする価値は十分ある

## 実測値 (本マシン / 過去294セッション)

`headroom audit-reads` 結果 (Claude Code の `~/.claude/projects` 全 transcript):

```
sessions analyzed:           294
total tool_result bytes:     約24.4MB
  Read tool:                 12.9MB  (52.7%)  ← 最大の標的
  Bash:                       7.1MB  (29.2%)
  その他 (MCP/Agent 含む):    約2.4MB  (10.0%)

Read 内訳:
  stale (edit後の再読込):     2.9MB  (Read の22.2%)
  line-number scaffolding:    1.1MB  (Read の 8.4%)
  identical repeat:          415KB   (Read の 3.2%)
  subset containment:         63KB   (Read の 0.5%)
  -- 計: Read の約34%が削減対象 ≒ 全tool出力の約18% --

cache-death windows:
  gaps >5min:                557回 (88/294 sessions)
  gaps >1h:                  112回
```

- "stale" は edit 後に同じファイルを読み直しているケース。Headroom CCR で「直前の Read結果は無効化、必要なら retrieve」に置換できる
- "line-number scaffolding" は Read tool の行番号プレフィックス。圧縮可能
- これだけで全 tool 出力の18%、Read だけ見れば34%の圧縮余地が実測値で見えた

ベンチマーク値 (公式): Code search 92% / SRE debugging 92% / GitHub triage 73% / Codebase exploration 47%。
本マシンの workload は実装作業中心なので、Codebase exploration の 47% に近いプロファイルになると推測 (推測です)。

## 採用判断: B案 (wrap claude を alias 化)

A案(proxy 単独 + env 恒久 export), C案(MCP), D案(見送り) と比較した結果:

- A: env を `.zshrc` で恒久 export すると codex / aider / 他 CLI も巻き込む。dotfiles に書くなら scope を制御したい
- C: MCP host で動くが LLM が tool として呼ぶ必要があり遅延が出る
- B: alias `claude` を `headroom wrap claude --no-mcp --no-serena` に差し替え。env が wrap プロセスにだけ閉じる。Claude Code 専用に効く
- D: 過去ログ実測で Read 52.7% × stale 22.2% を見てしまった以上、見送るには根拠が弱い

採用時の副作用抑制:
- `--no-mcp`: 既定で headroom MCP server を Claude Code に登録するのを抑止 (compression markers が unactionable になるが、まず計測だけしたい)
- `--no-serena`: serena MCP の自動登録を抑止 (こちらは自分で別途管理する想定)
- `HEADROOM_OUTPUT_SHAPER=1` を併用 (出力課金削減狙い)
- `HEADROOM_TELEMETRY=off` を既定で設定: Headroom は匿名テレメトリが既定ONなので明示的に切る (llms.txt 記載の opt-out 仕様)

## 計測方針 (cost per accepted change との合流)

claude-code改善 Epic の Verifier ファースト方針に合わせて:

1. wrap 経由で 1週間 Claude Code を運用
2. `headroom perf` と `headroom output-savings` を毎日確認 (`~/.headroom/logs/` に蓄積)
3. 入力削減率 (実測) と 出力削減率 (counterfactual 推定 + CI) を Epic の loop コスト指標に統合
4. `--no-mcp` を外して headroom_retrieve が有効になった時の挙動も後日比較

ループ評価のpass/fail判定材料として、`/stats` エンドポイント (proxy 経由) を `headroom doctor` から拾える ようにしておくと verifier が組みやすい。

## ロールバック手順

- `claude/zsh/aliases.zsh` の alias を削除して shell 再起動
- 必要なら `uv tool uninstall headroom-ai`
- `~/.headroom/` ディレクトリを削除すれば CCR キャッシュも消える
- `settings.json` は触らないので Claude Code 側に残骸なし
