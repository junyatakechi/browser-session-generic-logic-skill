#!/usr/bin/env bash
# ダウンロードの完了を待ち、サイズの妥当性を検証する。
#
# ブラウザ経由のダウンロードは、パラメータ不正などでサーバーがエラー応答を返すと、
# それを延々と受信し続けて巨大なファイルになることがある（あるサイトで実際に発生し、
# 1KBのはずのCSVが1GBを超えた）。想定サイズの上限を必ず渡し、超えたら即座に
# 異常として扱うこと。
#
# 使い方:
#   SINCE=$(date +%s)          # ← ダウンロードをトリガーする直前に取る
#   ...ブラウザでダウンロードをクリック...
#   scripts/wait_for_download.sh "$SINCE" --max-mb 10 --pattern '*.csv'
#
# オプション:
#   --max-mb   サイズの上限(MB。既定10)
#   --pattern  待つファイルの形(既定 *)
#   --timeout  待つ秒数(既定60)
#   --dir      待つフォルダ(既定は環境変数 DOWNLOAD_DIR、無ければ $HOME/Downloads)
#
# 終了コード:
#   0 = 完了したファイルを1つ見つけた（パスを標準出力に出す）
#   1 = タイムアウト（新しいファイルが現れなかった）
#   2 = 不明な引数
#   3 = サイズが上限を超えた（暴走ダウンロード。ユーザーにキャンセルを依頼すること）
set -uo pipefail

SINCE="${1:?使い方: wait_for_download.sh <since_epoch> [--max-mb N] [--timeout S] [--pattern GLOB]}"
shift

DOWNLOAD_DIR="${DOWNLOAD_DIR:-$HOME/Downloads}"
MAX_MB=10
TIMEOUT=60
PATTERN='*'

while [ $# -gt 0 ]; do
  case "$1" in
    --max-mb)   MAX_MB="$2"; shift 2 ;;
    --timeout)  TIMEOUT="$2"; shift 2 ;;
    --pattern)  PATTERN="$2"; shift 2 ;;
    --dir)      DOWNLOAD_DIR="$2"; shift 2 ;;
    *) echo "不明な引数: $1" >&2; exit 2 ;;
  esac
done

MAX_BYTES=$((MAX_MB * 1024 * 1024))
elapsed=0

while [ "$elapsed" -lt "$TIMEOUT" ]; do
  # 進行中のダウンロードが上限を超えていないか先に見る
  while IFS= read -r part; do
    [ -n "$part" ] || continue
    size=$(stat -c%s "$part" 2>/dev/null || echo 0)
    if [ "$size" -gt "$MAX_BYTES" ]; then
      echo "暴走ダウンロードを検出しました: $(basename "$part")" >&2
      echo "  現在サイズ $((size / 1024 / 1024)) MB > 上限 ${MAX_MB} MB" >&2
      echo "  Chromeのダウンロードは chrome:// を操作できないため停止できません。" >&2
      echo "  ユーザーに Ctrl+J からキャンセルを依頼してください。" >&2
      exit 3
    fi
  done < <(find "$DOWNLOAD_DIR" -maxdepth 1 -name '*.crdownload' -newermt "@$SINCE" 2>/dev/null)

  # 完了したファイルを探す
  found=$(find "$DOWNLOAD_DIR" -maxdepth 1 -type f -name "$PATTERN" \
            ! -name '*.crdownload' -newermt "@$SINCE" 2>/dev/null | head -1)
  if [ -n "$found" ]; then
    size=$(stat -c%s "$found")
    if [ "$size" -gt "$MAX_BYTES" ]; then
      echo "ダウンロードは完了しましたが、サイズが上限を超えています: $((size / 1024 / 1024)) MB > ${MAX_MB} MB" >&2
      echo "$found" >&2
      exit 3
    fi
    echo "$found"
    exit 0
  fi

  sleep 1
  elapsed=$((elapsed + 1))
done

echo "タイムアウト: ${TIMEOUT}秒以内に新しいファイルが現れませんでした（$DOWNLOAD_DIR / $PATTERN）" >&2
echo "ダウンロードがトリガーされていないか、ページがエラーになっている可能性があります。" >&2
exit 1
