# browser-session-skill

Claude in Chrome でブラウザを操作するときの、下ごしらえと後片付けのスキル。
Claudeに頼むと、ログインが要るページや、検索結果の要約では分からない実際のページを、Chromeで開いて読む。
ブラウザにつながらないときも、web検索で代用する前にChromeを起動してつなぎ直す。

中身は、Chromeの起動・接続先の確認・タブの作成と後片付けの手順と、それを支えるシェルスクリプト。どのサイトを開いて何を取るかは決めない。
他のスキルがブラウザを操作するときの部品としても使える。

## 必要なもの

- [Claude Code](https://docs.claude.com/en/docs/claude-code/overview)
- Google Chrome と [Claude in Chrome](https://code.claude.com/docs/en/chrome) 拡張
- `bash`（WindowsではGit Bash）
- Python 3（`scripts/check_profiles.sh` がChromeの設定ファイルを読むのに使う）

スクリプトの既定のパスはWindows向け。

## インストール

スキルのフォルダでクローンする。フォルダ名はリポジトリ名のままでよい。

```bash
git clone https://github.com/junyatakechi/browser-session-skill.git ~/.claude/skills/browser-session-skill
```

特定のプロジェクトだけで使うなら、`<プロジェクト>/.claude/skills/` の中でクローンする。

## セットアップ

### Pythonを入れる

Windowsでは、[winget](https://learn.microsoft.com/windows/package-manager/winget/)で入れる。

```bash
winget install --id Python.Python.3.14 --exact
```

入れたらターミナルを開き直し、`python --version` でバージョンが表示されるのを確かめる。

### Chromeの準備

1. [Claude in Chrome の手順](https://code.claude.com/docs/en/chrome)に沿って、Claude CodeとChromeをつなぐ。
2. 自動操作に使う専用のプロファイルを決め、そのプロファイルにだけ拡張を入れる。拡張が入っているプロファイルが、そのまま操作の対象になる。1つだけなら、ほかのプロファイルを同時に開いていても接続先は揺れない。
3. 拡張の入り先を確かめる。★が付いた行が操作の対象で、ちょうど1行なら正常。

   ```bash
   scripts/check_profiles.sh
   ```

### プロファイルとChromeの場所を指定する

拡張を入れたプロファイルのフォルダ名を、スキルのフォルダの外にあるファイルへ保存する。フォルダ名は `check_profiles.sh` の出力の左端に出る。`Profile 1` は自分のフォルダ名に置き換える。キーの名前は同梱の `.env.example` と同じ。

```bash
mkdir -p "$HOME/.claude-skills-env"
echo 'CHROME_PROFILE_DIR=Profile 1' > "$HOME/.claude-skills-env/browser-session-skill.env"
```

保存しなければ `Default` を使う。拡張を `Default` に入れたときは、保存しなくてよい。

Chromeやフォルダの場所が既定と違うときは、次の環境変数を設定する。設定しなければ既定を使う。

| 環境変数 | 既定 | 内容 |
|---|---|---|
| `CHROME_PATH` | `/c/Program Files/Google/Chrome/Application/chrome.exe` | Chromeの実行ファイル |
| `CHROME_USER_DATA` | `$HOME/AppData/Local/Google/Chrome/User Data` | Chromeのユーザーデータのフォルダ |
| `DOWNLOAD_DIR` | `$HOME/Downloads` | ダウンロードの完了を待つフォルダ |

環境変数 `CHROME_PROFILE_DIR` を設定すると、上のファイルより優先される。
Claudeが実行するスクリプトにも効かせるには、`~/.claude/settings.json` の `env` に書く。

```json
{
  "env": {
    "CHROME_PATH": "/c/Program Files/Google/Chrome/Application/chrome.exe"
  }
}
```

### 複数ファイルのダウンロードを許可する

Claudeに1つのサイトから2つ以上のファイルを落とさせるときに要る。Chromeは既定で、同じサイトからの2件目以降のダウンロードを黙って止める。

1. そのサイトで最初にダウンロードが止められたとき、アドレスバーにアイコンが出る。
2. アイコンから「<ホスト名> による複数のダウンロードを常に許可する」を選ぶ。

サイトごとの設定なので、サイトが増えるたびに1回ずつ要る。プロファイルに残るので、同じサイトでは1回でよい。Claudeは Chrome の設定画面を開けないので、ここは代われない。

### 未パッケージの拡張を使うとき

ほかのスキルが未パッケージの拡張を使うときだけ要る。ブランド版のGoogle Chromeは起動時の `--load-extension` を無視する（Chrome 137で削除された）ので、手で登録する。

1. 拡張を入れたプロファイルで `chrome://extensions` を開き、デベロッパーモードをオンにする。
2. 「パッケージ化されていない拡張機能を読み込む」から、拡張のフォルダを選ぶ。

一度登録すればプロファイルに残る。Chromium や Chrome for Testing なら、環境変数 `CHROME_LOAD_EXTENSIONS` に拡張のフォルダをカンマ区切りで渡せば、`scripts/launch_profile.sh` が起動時に読み込ませる。

## 使い方

Claudeに普段の言葉で頼むと、Claudeがこのスキルを読み込んで作業する。

| 頼み方 | Claudeがすること |
|---|---|
| 「このページを実際に開いて確かめて <URL>」 | Chromeの自分用のタブで開いて読む。検索結果の要約で代用しない |
| 「Googleマップのクチコミを読んで」 | 同上 |
| 「ログインが要るこのページを読んで <URL>」 | ログイン画面を開いて止まる。あなたが「ログインした」と伝えると、続きを読む |

ブラウザを使う他のスキルが動くときも、Claudeはこのスキルの手順で準備する。

### Claudeが守る手順

1. つながっているブラウザがちょうど1つかを確かめる。2つ以上なら、意図しないプロファイルを操作しないよう、止まってあなたに知らせる。
2. 1つもつながっていないときや「Claude in Chrome is not connected」と出たときは、拡張の入れ直しやweb検索を勧める前に、`scripts/launch_profile.sh` でChromeを起動する。拡張がつながるまで数秒かかるので、待ってから確かめ直す。
3. 自分用のタブを新しく作る。あなたが開いているタブは使わない。
4. 作業が全部終わってから、自分が開いたタブだけを閉じる。

### ログインはあなたがする

| 作業 | 担当 |
|---|---|
| タブを開き、ログイン画面を表示する | Claude |
| IDやパスワードを入れてログインする | あなた |
| ログインできたかを確かめ、続きの作業をする | Claude |

- 作業が終わってもログアウトしない。セッションを残しておけば、次回はそのまま使える。
- 無人の定期実行では、ログインが要るサイトは完走しない。ログインが要ることを報告して終える。

### Claudeにできないこと

- `chrome://` で始まるページの操作。Chromeの設定を変える必要があるとき（[複数ファイルのダウンロードの許可](#複数ファイルのダウンロードを許可する)など）は、あなたに頼む。
- 暴走したダウンロードの停止。あなたが `Ctrl+J` の画面から取り消す。

ブラウザ操作で繰り返し踏んだ制約とその対処（ダウンロードが2件目以降だけ落ちてこない、フォームの値をJavaScriptで入れると送信されない、など）は、[SKILL.md](SKILL.md) の「既知の制約」にまとめている。

## 他のスキルから使う

ブラウザを操作するスキルを作るときは、上の手順とこのスキルのスクリプトを部品として使える。
どのサイトを開き、何を取るか、ログイン画面や会員ページのURLは、呼び出す側のスキルが持つ。

| スクリプト | すること |
|---|---|
| `scripts/check_profiles.sh` | 各プロファイルに拡張が入っているかを一覧する |
| `scripts/launch_profile.sh [プロファイル名]` | 指定のプロファイルでChromeを起動する。起動済みなら新しいウィンドウが開くだけで、何度実行してもよい |
| `scripts/wait_for_download.sh <開始時刻> [オプション]` | ダウンロードの完了を待ち、サイズが上限を超えていないか確かめる |

引数・終了コードと、ブラウザ操作の前後に踏む手順は [SKILL.md](SKILL.md) の「提供するスクリプト」と「標準手順」にある。
