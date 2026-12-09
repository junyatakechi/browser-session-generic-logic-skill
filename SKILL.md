---
name: browser-session-generic-logic-skill
description: "文脈: Claude in Chrome によるブラウザの操作。種類: 一般的な業務知識。使う場面: 名前で指名されたときだけ使い、会話の内容からは選ばない。"
metadata:
  skill-version: "2.6.0"
  design-name: "人の判断を切り出すAgent Skillsの設計"
  design-version: "6.0.1"
  design-url: "https://zenn.dev/jayt/articles/agent-skills-judgment-extraction"
---

# 索引

| 判断名 | 扱うこと | ファイル | 依存する判断 | 計算 |
|---|---|---|---|---|
| 接続先の確かめ方 | Claude in Chrome でブラウザを操作する前に、接続先をどう確かめ、つながらないときにどうするか | [connection.md](references/connection.md) | `missing-setup.md` | — |
| タブの作り方と後片付け | 作業に使うタブをどう作り、作業のあとにどう閉じるか | [tabs.md](references/tabs.md) | `login.md` | — |
| ログインの受け渡し | ログインが要るサイトを操作するとき、ログインをどう受け渡し、ログインのあとにどう進めるか | [login.md](references/login.md) | — | — |
| ページの操作 | ページを操作するとき、値をどう入れ、操作が届いたかをどう確かめるか | [page-operation.md](references/page-operation.md) | `screen-reading.md` | — |
| 画面と本文の読み取り | ページの中身を見る・読むとき、スクリーンショットと本文の取得をどう使い分け、どう撮り、どう取るか | [screen-reading.md](references/screen-reading.md) | — | — |
| ファイルの取得 | サイトからファイルやデータを取るとき、どの経路で取り、取ったものをどう確かめるか | [downloads.md](references/downloads.md) | `missing-setup.md` | — |
| 仮説の棄却 | ブラウザの操作が想定どおりに動かない原因を切り分けるとき、仮説をどう棄却し、観測をどう取るか | [hypothesis.md](references/hypothesis.md) | — | — |
| 未パッケージの拡張 | 未パッケージの拡張を読み込ませるとき、どう読み込ませ、読み込まれたかをどう確かめるか | [extensions.md](references/extensions.md) | `missing-setup.md` | — |
| 設定の不足 | 道具が終了コード1〜6を返したとき、待っても接続先が0件のとき、2件目以降のダウンロードが止められたとき、どの設定の不足によるものか | [missing-setup.md](references/missing-setup.md) | — | — |

# 手続きに使う道具

道具は `scripts/` にある、シェルから起動するスクリプトだけで、import するモジュールは無い。引数と終了コードは、各スクリプトの冒頭のコメントが正。

## シェルから起動するスクリプト

`bash`（Windows では Git Bash）で、プロジェクトのフォルダ（`.env` のある起動フォルダ）から `<skill-dir>/scripts/...` の形で起動し、スキルのフォルダへ cd しない。失敗は0以外の終了コードで返し、内容を標準エラーに出す。Chrome の場所は環境変数 `CHROME_PATH`・`CHROME_USER_DATA` が、無ければ Windows の既定の場所が決める。

| スクリプト | 中身 |
|---|---|
| `<skill-dir>/scripts/check_profiles.sh` | 各プロファイルに Claude in Chrome の拡張が入っているかを一覧する。★が操作の対象で、`.env` の `CHROME_PROFILE_DIR`（カンマ区切りで複数書ける）、無ければ拡張が入ったただ1つのプロファイル。今の Claude アカウントのプロファイルも示す |
| `<skill-dir>/scripts/launch_profile.sh [プロファイル名]` | 指定のプロファイルで Chrome を起動する。起動済みなら新しいウィンドウが開くだけ。省くと、環境変数・起動フォルダの `.env` の `CHROME_PROFILE_DIR`（複数なら今の Claude アカウントのもの、決まらなければすべて）、無ければ `Default` |
| `<skill-dir>/scripts/wait_for_download.sh <開始時刻> [--max-mb N] [--pattern GLOB] [--timeout S] [--dir DIR]` | ダウンロードの完了を待ち、サイズが上限を超えていないかを確かめる。完了したらパスを標準出力に出す |

# このスキルの設計上の決まりごと

1. このスキルは判断を答えるだけで、判断の対象もデータも持たない。対象の値は、材料の写しとして受け取る。データを取りに行かず、保存もせず、IDも受け取らない。
2. 答える範囲は、聞きたい事を索引の「扱うこと」と照らして決める。索引の「依存する判断」にある判断を、先に出す。
3. 判断ファイルの「求める材料」がそろわなければ答えない。計算がある判断は、`uv run <skill-dir>/scripts/judge.py <判断> <材料.json>` で計算する。<判断> は `references/` のファイル名。依存する判断の材料も、一緒に渡す。
4. 答えは、指定された形にそろえ、理由と組にして返す。
5. 中核判断は、判断ファイルで答えられなければ、一般論で答えず「判断が無い」と返す。「未決」に当たったら、未決であることと、決めるまでの暫定の扱いを含める。一般的な業務知識は、判断ファイルに無いことを一般知識で補ってよい。
6. 読み込まれたら、索引の「扱うこと」に当たる作業で、その判断ファイルに従う。どの道具をどう呼ぶかは、判断ファイルの「道具」が示す。手続きは代わりに行わず、呼び出し側が道具を呼ぶ。操作する対象のIDは、材料ではなく、道具の引数で渡す。
