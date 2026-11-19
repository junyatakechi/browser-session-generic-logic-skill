#!/usr/bin/env bash
# 各Chromeプロファイルに Claude 拡張が入っているかを一覧する。
#
# ブラウザ自動操作の接続先は「拡張が入っているプロファイル」で決まるため、
# 想定外のプロファイルに拡張が入っていないかをここで確認する。
# 出力の★が付いたプロファイルが自動操作の対象になりうる。
#
# 使い方:
#   scripts/check_profiles.sh
#
# 環境変数 CHROME_USER_DATA があれば、それをChromeのユーザーデータのフォルダにする。
#
# 終了コード:
#   0 = 拡張が入ったプロファイルがちょうど1つ(正常)
#   1 = ChromeのUser Dataフォルダが見つからない
#   2 = どのプロファイルにも入っていない(Pythonが無いときも、拡張の名前を読めずにこれになる)
#   3 = 2つ以上に入っている(接続先が揺れる恐れ)
set -uo pipefail

USER_DATA="${CHROME_USER_DATA:-$HOME/AppData/Local/Google/Chrome/User Data}"
LOCAL_STATE="$USER_DATA/Local State"

if [ ! -d "$USER_DATA" ]; then
  echo "Chrome の User Data ディレクトリが見つかりません: $USER_DATA" >&2
  exit 1
fi

# プロファイルディレクトリ名 -> 表示名/アカウント の対応を Local State から読む。
# macOS標準のbashは3.2で連想配列(declare -A)が使えないため、TSVを1つの変数に持ち、
# 引くときに舐める。件数はプロファイル数(数個)なので線形探索で足りる。
TAB=$(printf '\t')
PROFILE_TSV=""
if [ -f "$LOCAL_STATE" ]; then
  PROFILE_TSV=$(PYTHONIOENCODING=utf-8 python -c "
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
for k, v in d.get('profile', {}).get('info_cache', {}).items():
    print('\t'.join([k, v.get('name', ''), v.get('user_name', '(未ログイン)')]))
" "$LOCAL_STATE" 2>/dev/null)
fi

# $1 のプロファイル名に対応する「表示名 / アカウント」を返す(無ければ何も返さない)
lookup_label() {
  [ -n "$PROFILE_TSV" ] || return 0
  printf '%s\n' "$PROFILE_TSV" | while IFS="$TAB" read -r dir name mail; do
    if [ "$dir" = "$1" ]; then
      printf '%s / %s' "$name" "$mail"
      break
    fi
  done
}

found_any=0
for prof_path in "$USER_DATA"/*/; do
  prof=$(basename "$prof_path")
  case "$prof" in
    Default|Profile\ *) ;;
    *) continue ;;
  esac

  hits=""
  ext_dir="$prof_path/Extensions"
  if [ -d "$ext_dir" ]; then
    for id_dir in "$ext_dir"/*/; do
      [ -d "$id_dir" ] || continue
      manifest=$(find "$id_dir" -maxdepth 2 -name manifest.json 2>/dev/null | head -1)
      [ -n "$manifest" ] || continue
      ext_name=$(PYTHONIOENCODING=utf-8 python -c "
import json, sys
try: print(json.load(open(sys.argv[1], encoding='utf-8')).get('name', ''))
except Exception: print('')
" "$manifest" 2>/dev/null)
      case "$ext_name" in
        *laude*|*Anthropic*) hits="$hits $(basename "$id_dir")" ;;
      esac
    done
  fi

  label=$(lookup_label "$prof")
  [ -n "$label" ] || label="(不明)"
  if [ -n "$hits" ]; then
    printf '★ %-12s %-46s Claude拡張:%s\n' "$prof" "$label" "$hits"
    found_any=$((found_any + 1))
  else
    printf '  %-12s %-46s -\n' "$prof" "$label"
  fi
done

echo
if [ "$found_any" -eq 0 ]; then
  echo "警告: Claude拡張が入ったプロファイルがありません。自動操作はできません。" >&2
  exit 2
elif [ "$found_any" -gt 1 ]; then
  echo "警告: Claude拡張が $found_any 個のプロファイルに入っています。" >&2
  echo "接続先が意図せず切り替わる恐れがあるため、1つに絞ることを推奨します。" >&2
  exit 3
fi
echo "Claude拡張が入っているプロファイルは1つだけです。"
