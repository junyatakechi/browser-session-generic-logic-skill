#!/usr/bin/env bash
# 指定のChromeプロファイルでChromeを起動する。
#
# 既に同じプロファイルで起動済みの場合、Chromeは新しいウィンドウを開くだけで
# 二重起動にはならないため、このスクリプトは何度実行しても安全（冪等）。
#
# 使い方:
#   scripts/launch_profile.sh              # 既定のプロファイルで起動
#   scripts/launch_profile.sh "Profile 1"  # プロファイルを指定して起動
#
# 既定のプロファイルは、環境変数 CHROME_PROFILE_DIR、環境ファイル
# 起動フォルダ(プロジェクトのフォルダ直下)の .env の CHROME_PROFILE_DIR、Default の順に決まる。
# 拡張を入れたプロファイル名は利用者ごとに違うので、スキルには書かず .env が持つ。
# CHROME_PROFILE_DIR にカンマ区切りで複数書いたとき(1つのプロジェクトで複数の Claude
# アカウントを使うとき)は、引数を省くと、書いたプロファイルをすべて起動する。
# つながるのは、セッションと同じ Claude アカウントでサインインした拡張だけ。
# 項目を「Claudeアカウントのメールアドレス=プロファイル名」と書き、今の Claude Code の
# アカウントに当たる項目があれば、そのプロファイルだけを起動する。今のアカウントは、環境変数
# CLAUDE_CODE_USER_EMAIL(Claude Desktop が入れる)、無ければ `claude auth status` の email で決まる
# (ターミナルの claude は CLAUDE_CODE_USER_EMAIL を入れない)。`claude auth status` を読むのは、
# Claude Desktop 以外(CLAUDE_CODE_ENTRYPOINT が claude-desktop でない)のときだけ。
#   例: CHROME_PROFILE_DIR="a@example.com=Profile 12, b@example.com=Profile 9"
#
# 未パッケージ拡張を読み込ませたい場合は CHROME_LOAD_EXTENSIONS にディレクトリを
# カンマ区切りで渡す。どのサイト向けの拡張かはここでは関知しない(それは呼び出し元の
# 責務)。このスキルが持つのは「読み込ませる機構」だけ。
#
#   CHROME_LOAD_EXTENSIONS=<skill-dir>/extensions/foo \
#     scripts/launch_profile.sh
#
# 【重要】--load-extension はChromeのプロセス起動時にしか効かない。同じ
# user-data-dir のChromeが既に動いていると、このスクリプトは新しいウィンドウを
# 開くだけで拡張は読み込まれない。拡張を反映するにはChromeを完全終了させてから
# 実行すること。
#
# 環境変数 CHROME_PATH / CHROME_USER_DATA で、Chromeの実行ファイルとユーザーデータのフォルダを上書きできる。
#
# 終了コード:
#   0 = 起動した
#   1 = Chrome・プロファイル・拡張の manifest.json が見つからない
#   4 = CHROME_LOAD_EXTENSIONS を渡したが、Chromeが既に起動している(完全に終了してから再実行)
#   5 = ブランド版のGoogle Chromeに CHROME_LOAD_EXTENSIONS を渡した
set -uo pipefail

ENV_FILE="$PWD/.env"
ENV_PROFILE_DIR=""
if [ -f "$ENV_FILE" ]; then
  # 値に空白が入る(例: Profile 1)ので source せず、キーの行から値だけを取る。最後の行を採る。
  ENV_PROFILE_DIR=$(sed -n 's/^[[:space:]]*CHROME_PROFILE_DIR[[:space:]]*=[[:space:]]*//p' "$ENV_FILE" \
    | tail -n 1 | tr -d '\r' | sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/")
fi
if [ -n "${1:-}" ]; then
  PROFILE_SPEC="$1"
else
  PROFILE_SPEC="${CHROME_PROFILE_DIR:-${ENV_PROFILE_DIR:-Default}}"
fi
CHROME="${CHROME_PATH:-/c/Program Files/Google/Chrome/Application/chrome.exe}"
USER_DATA="${CHROME_USER_DATA:-$HOME/AppData/Local/Google/Chrome/User Data}"

# カンマで分け、前後の空白を落とす。引数で渡したときも同じ。
# 「アカウント=プロファイル」の項目が今のアカウントに当たれば、そのプロファイルだけにする。
CURRENT_ACCOUNT="${CLAUDE_CODE_USER_EMAIL:-}"
# claude の起動は数秒かかるので、「アカウント=プロファイル」の項目があるときだけ聞く。
# claude auth status はターミナルの claude のアカウントを返すので、Claude Desktop のセッション
# (CLAUDE_CODE_ENTRYPOINT=claude-desktop)では聞かない。Desktop と CLI で別のアカウントを使うことがある。
case "$PROFILE_SPEC" in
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
PROFILES=()
IFS=',' read -ra RAW_PROFILES <<< "$PROFILE_SPEC"
for p in "${RAW_PROFILES[@]}"; do
  acct=""
  case "$p" in
    *=*) acct="${p%%=*}"; p="${p#*=}" ;;
  esac
  p=$(printf '%s' "$p" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
  acct=$(printf '%s' "$acct" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | tr '[:upper:]' '[:lower:]')
  [ -n "$p" ] || continue
  PROFILES+=("$p")
  if [ -n "$acct" ] && [ -n "$CURRENT_ACCOUNT" ] && [ "$acct" = "$CURRENT_ACCOUNT" ]; then
    CURRENT_PROFILE="$p"
  fi
done
[ "${#PROFILES[@]}" -gt 0 ] || PROFILES=(Default)
if [ -n "$CURRENT_PROFILE" ]; then
  echo "今の Claude アカウント $CURRENT_ACCOUNT のプロファイルだけを起動します"
  PROFILES=("$CURRENT_PROFILE")
fi

if [ ! -f "$CHROME" ]; then
  echo "chrome.exe が見つかりません: $CHROME" >&2
  echo "CHROME_PATH 環境変数で明示してください。" >&2
  exit 1
fi

for PROFILE_DIR in "${PROFILES[@]}"; do
  if [ ! -d "$USER_DATA/$PROFILE_DIR" ]; then
    echo "プロファイルディレクトリが見つかりません: $USER_DATA/$PROFILE_DIR" >&2
    echo "利用可能なプロファイル:" >&2
    for d in "$USER_DATA"/Default "$USER_DATA"/Profile\ *; do
      [ -d "$d" ] && basename "$d" >&2
    done
    exit 1
  fi
done

ARGS=()

# 【重要】ブランド版のGoogle Chromeは 137 以降 --load-extension を削除した。
# 渡してもエラーにならず黙って無視されるだけなので、ここで明示的に落とす。
# (2026-08-09にChrome 151で実測。拡張が読み込まれず、原因の切り分けに時間を使った)
if [ -n "${CHROME_LOAD_EXTENSIONS:-}" ] && [[ "$CHROME" == *"Google/Chrome"* ]]; then
  echo "ブランド版のGoogle Chromeは --load-extension をサポートしていません" >&2
  echo "(Chrome 137で削除。Chromium / Chrome for Testing では今も使える)。" >&2
  echo >&2
  echo "未パッケージ拡張は chrome://extensions で手動登録してください:" >&2
  echo "  1. デベロッパーモードをONにする" >&2
  echo "  2.「パッケージ化されていない拡張機能を読み込む」で下のディレクトリを指定" >&2
  for d in ${CHROME_LOAD_EXTENSIONS//,/ }; do
    echo "     $(cygpath -w "${d/#\~/$HOME}" 2>/dev/null || echo "$d")" >&2
  done
  echo >&2
  echo "一度登録すればプロファイルに永続するので、以降この変数は不要です。" >&2
  exit 5
fi

# 未パッケージ拡張の読み込み。Chromeに渡すのはWindows形式のパスなので変換する。
if [ -n "${CHROME_LOAD_EXTENSIONS:-}" ]; then
  WINPATHS=""
  IFS=',' read -ra EXT_DIRS <<< "$CHROME_LOAD_EXTENSIONS"
  for d in "${EXT_DIRS[@]}"; do
    d="${d/#\~/$HOME}"
    if [ ! -f "$d/manifest.json" ]; then
      echo "拡張のディレクトリに manifest.json がありません: $d" >&2
      exit 1
    fi
    w="$(cygpath -w "$d" 2>/dev/null || echo "$d")"
    WINPATHS="${WINPATHS:+$WINPATHS,}$w"
  done
  ARGS+=(--load-extension="$WINPATHS")
  echo "読み込む拡張: $WINPATHS"
fi

# 既にChromeが動いていると --load-extension は無視される(新しいウィンドウが開くだけ)
if [ -n "${CHROME_LOAD_EXTENSIONS:-}" ] \
   && tasklist 2>/dev/null | grep -qi '^chrome\.exe'; then
  echo >&2
  echo "警告: Chromeが既に起動しています。--load-extension はプロセス起動時にしか" >&2
  echo "効かないため、このまま実行しても拡張は読み込まれません。" >&2
  echo "Chromeを完全に終了してから再実行してください。" >&2
  exit 4
fi

# Chromeは起動直後に自分をデーモン化するため、ここでのバックグラウンド起動で問題ない
# ARGS が空のとき、macOS標準のbash 3.2 の set -u で "${ARGS[@]}" がエラーにならないよう、+ で展開する。
for PROFILE_DIR in "${PROFILES[@]}"; do
  "$CHROME" --profile-directory="$PROFILE_DIR" ${ARGS[@]+"${ARGS[@]}"} >/dev/null 2>&1 &
  disown 2>/dev/null || true
  echo "起動しました: プロファイル '$PROFILE_DIR'"
  echo "パス: $USER_DATA/$PROFILE_DIR"
done
echo
echo "次に list_connected_browsers を呼び、エントリが1件であることを確認すること。"
