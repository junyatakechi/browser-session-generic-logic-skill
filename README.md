# browser-session-generic-logic-skill

Claude in Chrome でブラウザを操作するときの、一般的な判断を持つロジックスキル。
接続先の確かめ方・タブの後片付け・ログインの受け渡し・ブラウザ操作で繰り返し踏んだ落とし穴とその避け方を答え、Chrome を起動するスクリプトなどを部品として渡す。

## 必要なもの

- [Claude Code](https://docs.claude.com/en/docs/claude-code/overview)
- Google Chrome と [Claude in Chrome](https://code.claude.com/docs/en/chrome) 拡張
- `bash`（WindowsではGit Bash）
- Python 3（`scripts/check_profiles.sh` がChromeの設定ファイルを読むのに使う）

スクリプトの既定のパスはWindows向け。

## インストール

プロジェクトのフォルダで、`.claude/skills/` にクローンする。

```bash
git clone https://github.com/junyatakechi/browser-session-generic-logic-skill.git .claude/skills/browser-session-generic-logic-skill
```

## セットアップ

### Pythonを入れる

Windowsでは、[winget](https://learn.microsoft.com/windows/package-manager/winget/)で入れる。

```bash
winget install --id Python.Python.3.14 --exact
```

入れたらターミナルを開き直し、`python --version` でバージョンが表示されるのを確かめる。

### Chromeの準備

1. [Claude in Chrome の手順](https://code.claude.com/docs/en/chrome)に沿って、Claude CodeとChromeをつなぐ。
2. 自動操作に使う専用のプロファイルを、Claude のアカウントごとに1つ決め、そのプロファイルに拡張を入れて、そのアカウントでサインインする。拡張は、Claude Code（Claude Desktop）と同じ Claude アカウントと組織でサインインしていないとつながらない。同じアカウントの拡張を、2つのプロファイルに入れない。Claude のアカウントが1つなら、拡張を入れるプロファイルも1つでよい。
3. 拡張の入り先を確かめる。★が付いた行が操作の対象で、終了コードが0なら正常。拡張を2つ以上のプロファイルに入れたときは、次の「プロファイルとChromeの場所を指定する」で対象を決めてから確かめる。

   ```bash
   scripts/check_profiles.sh
   ```

### プロファイルとChromeの場所を指定する

`.env.example` のキーを、プロジェクトのフォルダ直下（Claude Code を起動するフォルダ）の `.env` に足し、そのプロジェクトで使う Claude アカウントの拡張を入れたプロファイルのフォルダ名を書く。フォルダ名は `check_profiles.sh` の出力の左端に出る。キーの中身は `.env.example` のコメントにある。`.env` はプロジェクトのスキルで共有する。拡張を `Default` だけに入れたときは、書かなくてよい。拡張を2つ以上のプロファイルに入れたときは、必ず書く。

1つのプロジェクトで複数の Claude アカウントを使うときは、それぞれのアカウントのメールアドレスとプロファイルを `=` でつないで、カンマで区切り、値全体を `"` で囲んで書く。項目ごとに `"` で囲まない（`"a@example.com=Profile 12","b@example.com=Profile 9"`）。python-dotenv や Node の dotenv など、ほかの道具が `.env` を正しく読めなくなる。カンマと `=` の前後の空白は、あっても無くてもよい。

```
CHROME_PROFILE_DIR="a@example.com=Profile 12, b@example.com=Profile 9"
```

`launch_profile.sh` を引数なしで実行すると、今の Claude Code のアカウントのプロファイルだけを起動する。今のアカウントは、Claude Desktop では環境変数 `CLAUDE_CODE_USER_EMAIL`、ターミナルの `claude` では `claude auth status` の `email` で決まる。Claude Desktop で `CLAUDE_CODE_USER_EMAIL` が無いときは、`claude auth status` を読まず（ターミナルの `claude` と別のアカウントのことがあるため）、すべて起動する。今のアカウントが読めないときや、対応が書いてないときは、書いたプロファイルをすべて起動する。つながるのは、そのときの Claude Code と同じアカウントでサインインした拡張だけ。メールアドレスを省いて `"Profile 12, Profile 9"` と書いてもよく、そのときはすべて起動する。

Chromeやフォルダの場所が既定と違うときは、次の環境変数を設定する。設定しなければ既定を使う。

| 環境変数 | 既定 | 内容 |
|---|---|---|
| `CHROME_PATH` | `/c/Program Files/Google/Chrome/Application/chrome.exe` | Chromeの実行ファイル |
| `CHROME_USER_DATA` | `$HOME/AppData/Local/Google/Chrome/User Data` | Chromeのユーザーデータのフォルダ |
| `DOWNLOAD_DIR` | `$HOME/Downloads` | ダウンロードの完了を待つフォルダ |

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

ほかのスキルが未パッケージの拡張を使うときだけ要る。ブランド版のGoogle Chromeは起動時の `--load-extension` を無視するので、手で登録する。

1. 拡張を入れたプロファイルで `chrome://extensions` を開き、デベロッパーモードをオンにする。
2. 「パッケージ化されていない拡張機能を読み込む」から、拡張のフォルダを選ぶ。

一度登録すればプロファイルに残る。

## 使い方

主に、アプリケーションスキルから呼ばれる。
直接頼むときも、`/browser-session-generic-logic-skill` で名前を指名する。指名しないと、このスキルは読み込まれない。

- 「/browser-session-generic-logic-skill このページを実際に開いて確かめて <URL>」
- 「/browser-session-generic-logic-skill ログインが要るこのページを読んで <URL>」
- 「/browser-session-generic-logic-skill Chromeにつながらない」
