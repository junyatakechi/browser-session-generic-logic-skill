#!/usr/bin/env bash
# 各Chromeプロファイルに Claude 拡張が入っているかを一覧し、操作の対象のプロファイルを示す。
#
# 拡張は Claude のアカウントごとに1つのプロファイルに入れ、それぞれの拡張に、
# そのアカウントでサインインしておく。接続先に出るのは、セッションと同じアカウントで
# サインインした拡張だけなので、アカウントが違えば、拡張が入ったプロファイルが
# 2つ以上あっても接続先は揺れない。
# 出力の★が操作の対象。CHROME_PROFILE_DIR があればそのプロファイル(カンマ区切りで
# 複数書ける。1つのプロジェクトで複数の Claude アカウントを使うとき)、無ければ
# 拡張が入ったただ1つのプロファイル。
#
# 使い方:
#   scripts/check_profiles.sh
#
# 対象のプロファイルは、環境変数 CHROME_PROFILE_DIR、起動フォルダ(プロジェクトのフォルダ直下)の
# .env の CHROME_PROFILE_DIR の順に決まる(launch_profile.sh と同じ)。
#   例: CHROME_PROFILE_DIR="Profile 9, Profile 13"(値全体を " で囲む。項目ごとには囲まない)
# 項目は「Claudeアカウントのメールアドレス=プロファイル名」とも書ける。今の Claude Code の
# アカウントに当たる項目があれば、そのプロファイルを示す。今のアカウントは、環境変数
# CLAUDE_CODE_USER_EMAIL(Claude Desktop が入れる)、無ければ `claude auth status` の email で決まる
# (ターミナルの claude は CLAUDE_CODE_USER_EMAIL を入れない)。`claude auth status` を読むのは、
# Claude Desktop 以外(CLAUDE_CODE_ENTRYPOINT が claude-desktop でない)のときだけ。
#   例: CHROME_PROFILE_DIR="a@example.com=Profile 12, b@example.com=Profile 9"
# 環境変数 CHROME_USER_DATA があれば、それをChromeのユーザーデータのフォルダにする。
#
# 終了コード:
#   0 = ★のプロファイルすべてに拡張が入っている(正常)
#   1 = ChromeのUser Dataフォルダが見つからない
#   2 = どのプロファイルにも入っていない(Pythonが無いときも、拡張の名前を読めずにこれになる)
#   3 = 2つ以上に入っていて、CHROME_PROFILE_DIR が無い(どれが対象か決められない)
#   6 = CHROME_PROFILE_DIR のプロファイルのどれかに拡張が入っていない(無いプロファイル名も含む)
set -uo pipefail

USER_DATA="${CHROME_USER_DATA:-$HOME/AppData/Local/Google/Chrome/User Data}"
LOCAL_STATE="$USER_DATA/Local State"

ENV_FILE="$PWD/.env"
ENV_PROFILE_DIR=""
if [ -f "$ENV_FILE" ]; then
  # 値に空白が入る(例: Profile 1)ので source せず、キーの行から値だけを取る。最後の行を採る。
  ENV_PROFILE_DIR=$(sed -n 's/^[[:space:]]*CHROME_PROFILE_DIR[[:space:]]*=[[:space:]]*//p' "$ENV_FILE" \
    | tail -n 1 | tr -d '\r' | sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/")
fi
TARGET="${CHROME_PROFILE_DIR:-$ENV_PROFILE_DIR}"

# カンマで分け、前後の空白を落とす。macOS標準のbash 3.2 の set -u では空の配列の展開が
# エラーになるので、件数は TARGET_COUNT で持ち、展開は件数が1以上のときだけ行う。
# 「アカウント=プロファイル」の項目は、今のアカウントに当たれば CURRENT_PROFILE にする。
CURRENT_ACCOUNT="${CLAUDE_CODE_USER_EMAIL:-}"
# claude の起動は数秒かかるので、「アカウント=プロファイル」の項目があるときだけ聞く。
# claude auth status はターミナルの claude のアカウントを返すので、Claude Desktop のセッション
# (CLAUDE_CODE_ENTRYPOINT=claude-desktop)では聞かない。Desktop と CLI で別のアカウントを使うことがある。
case "$TARGET" in
  *=*)
    if [ -z "$CURRENT_ACCOUNT" ] && [ "${CLAUDE_CODE_ENTRYPOINT:-}" != "claude-desktop" ] \
       && command -v claude >/dev/null 2>&1; then
      CURRENT_ACCOUNT=$(claude auth status </dev/null 2>/dev/null \
        | sed -n 's/^[[:space:]]*"email":[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
    fi
    ;;
esac
CURRENT_ACCOUNT=$(printf '%s' "$CURRENT_ACCOUNT" | tr '[:upper:]' '[:lower:]')
CURRENT_PROFILE=""
TARGETS=()
TARGET_COUNT=0
if [ -n "$TARGET" ]; then
  IFS=',' read -ra RAW_TARGETS <<< "$TARGET"
  for t in "${RAW_TARGETS[@]}"; do
    acct=""
    case "$t" in
      *=*) acct="${t%%=*}"; t="${t#*=}" ;;
    esac
    t=$(printf '%s' "$t" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    acct=$(printf '%s' "$acct" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | tr '[:upper:]' '[:lower:]')
    [ -n "$t" ] || continue
    TARGETS+=("$t")
    TARGET_COUNT=$((TARGET_COUNT + 1))
    if [ -n "$acct" ] && [ -n "$CURRENT_ACCOUNT" ] && [ "$acct" = "$CURRENT_ACCOUNT" ]; then
      CURRENT_PROFILE="$t"
    fi
  done
fi

# $1 が CHROME_PROFILE_DIR のどれかなら真
is_target() {
  [ "$TARGET_COUNT" -gt 0 ] || return 1
  for t in "${TARGETS[@]}"; do
    [ "$t" = "$1" ] && return 0
  done
  return 1
}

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
only_ext=""
target_ext_count=0
EXT_PROFILES=","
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
  mark=" "
  is_target "$prof" && mark="★"
  if [ -n "$hits" ]; then
    printf '%s %-12s %-46s Claude拡張:%s\n' "$mark" "$prof" "$label" "$hits"
    found_any=$((found_any + 1))
    [ -n "$only_ext" ] || only_ext="$prof"
    EXT_PROFILES="$EXT_PROFILES$prof,"
    is_target "$prof" && target_ext_count=$((target_ext_count + 1))
  else
    printf '%s %-12s %-46s -\n' "$mark" "$prof" "$label"
  fi
done

echo
if [ "$found_any" -eq 0 ]; then
  echo "警告: Claude拡張が入ったプロファイルがありません。自動操作はできません。" >&2
  exit 2
fi
if [ "$TARGET_COUNT" -eq 0 ]; then
  if [ "$found_any" -gt 1 ]; then
    echo "警告: Claude拡張が $found_any 個のプロファイルに入っていて、CHROME_PROFILE_DIR がありません。" >&2
    echo "このプロジェクトで使う Claude アカウントの拡張が入ったプロファイルを、.env の CHROME_PROFILE_DIR に書いてください(複数ならカンマ区切り)。" >&2
    exit 3
  fi
  echo "対象: $only_ext (Claude拡張が入っているプロファイルは1つだけです。CHROME_PROFILE_DIR はありません)"
  exit 0
fi
missing=""
for t in "${TARGETS[@]}"; do
  case "$EXT_PROFILES" in
    *",$t,"*) ;;
    *) missing="${missing:+$missing, }$t" ;;
  esac
done
if [ -n "$missing" ]; then
  echo "警告: CHROME_PROFILE_DIR のプロファイル '$missing' に Claude拡張が入っていません(プロファイル名の誤りを含む)。" >&2
  exit 6
fi
joined=$(printf '%s, ' "${TARGETS[@]}")
echo "対象: ${joined%, } (CHROME_PROFILE_DIR)"
if [ -n "$CURRENT_PROFILE" ]; then
  echo "今の Claude アカウント: $CURRENT_ACCOUNT → $CURRENT_PROFILE"
elif [ -n "$CURRENT_ACCOUNT" ]; then
  echo "今の Claude アカウント: $CURRENT_ACCOUNT (CHROME_PROFILE_DIR に対応が無いので、対象をすべて起動する)"
else
  echo "今の Claude アカウントが読めません(CLAUDE_CODE_USER_EMAIL が無く、claude auth status も使えない)。対象をすべて起動する"
fi
others=$((found_any - target_ext_count))
if [ "$others" -gt 0 ]; then
  echo "Claude拡張はほかに $others 個のプロファイルにも入っています。それぞれ別の Claude アカウントでサインインしていれば、接続先は揺れません。"
fi
