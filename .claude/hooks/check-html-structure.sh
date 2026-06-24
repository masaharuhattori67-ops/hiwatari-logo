#!/usr/bin/env bash
# 陽わたりロゴHTMLの構造インバリアントを検査する PostToolUse フック。
# Edit/Write が *.html を変更した後に発火し、壊れていたら非ゼロで終了して知らせる。
# 入力: stdin に Claude Code のフックJSON（tool_input.file_path を参照）。
set -euo pipefail

# フックJSONから対象ファイルパスを取り出す（jq が無くても動くよう grep フォールバック）。
payload="$(cat)"
if command -v jq >/dev/null 2>&1; then
  file="$(printf '%s' "$payload" | jq -r '.tool_input.file_path // empty')"
else
  file="$(printf '%s' "$payload" | grep -oE '"file_path"[[:space:]]*:[[:space:]]*"[^"]+"' | head -1 | sed -E 's/.*"file_path"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/')"
fi

# HTML以外は対象外（正常終了）。
case "$file" in
  *.html) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0

errors=()
grep -qi '<!DOCTYPE html>' "$file" || errors+=("DOCTYPE 宣言が消えています")
grep -qi '<html lang="ja"' "$file" || errors+=('<html lang="ja"> が壊れています')
grep -qi 'charset="UTF-8"' "$file" || errors+=("charset=UTF-8 が消えています")
grep -qi '</html>' "$file" || errors+=("</html> 終了タグがありません")

# デザイントークンを介さない色の直書き混入を警告（:root 定義行は除外）。
hardcoded="$(grep -nE '#[0-9a-fA-F]{6}' "$file" | grep -vE -- '--[A-Z]+:#' || true)"

if [ "${#errors[@]}" -gt 0 ]; then
  printf 'HTML構造の不変条件が壊れています（%s）:\n' "$file" >&2
  printf '  - %s\n' "${errors[@]}" >&2
  echo "→ 修正してから完了にしてください。" >&2
  exit 2   # exit 2 = Claude に修正を促すブロッキングエラー
fi

if [ -n "$hardcoded" ]; then
  echo "注意: デザイントークン外の16進カラー直書きの可能性があります（design-conventions スキル参照）:" >&2
  printf '%s\n' "$hardcoded" | head -5 >&2
fi
exit 0
