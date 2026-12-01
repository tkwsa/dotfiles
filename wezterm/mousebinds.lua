-- マウス操作は WezTerm のデフォルト（選択・クリックでリンクを開く）を使う
-- 以前は左クリックでタイトルバーを表示していたが、選択開始を奪い、config override の
-- 再読み込みで選択も解除されるうえ、tmux の mouse on 下ではそもそも発火しないため外した
return {
  mouse_bindings = {},
}
