# GitLab の URL 置換 (replace_gitlab_url.sh)

zsh_setup と scripts のファイルに書かれた GitLab の URL を、**目印 (example) の URL** と **環境の URL** の間で置換するスクリプトです。

- 公開用 (GitHub など) には、環境の URL を目印に置き換えたものを入れる
- 別の GitLab 環境には、目印をその環境の URL に置き換えたものを入れる

## 置換する URL

環境ごとに次の 2 つを指定します (どちらもグループまでの URL。末尾にリポジトリ名は付けない)。

| 種類 | 使われている場所 | 目印 (example) |
|---|---|---|
| HTTPS | README のリンク・clone の例 | `https://gitlab.example.org/mygroup` |
| SSH | スクリプト内の clone 元・案内 (scripts・zsh_setup・devcontainer)、README の clone の例と接続確認 (`git ls-remote`) | `ssh://git@gitlab.example.org:2222/mygroup` |

URL は文字列の完全一致で置換します。URL の直後に英数字などが続く場合 (例: `…/mygroup2`) は一致しません。
トークン設定の記入例 `GITLAB_URL="https://gitlab.example.com"` は目印とは別の値なので置換されません。

## 使い方

```bash
./replace_gitlab_url.sh [options] [dir...]
```

| オプション | 説明 |
|---|---|
| (なし) | 目印 (example) → 環境の URL |
| `--to-example` | 環境の URL → 目印 (example) |
| `--https URL` | 環境の HTTPS の URL |
| `--ssh URL` | 環境の SSH の URL (`ssh://` の形。`git@host:group` の形は使えません) |
| `-n`, `--dry-run` | 置換する箇所を表示するだけで、書き換えない |
| `--yes` | 確認せずに置換する |
| `-h`, `--help` | 使い方と、スクリプト上部に設定されている URL を表示する |

- `dir` を省略すると、**スクリプトがあるディレクトリ以下**を置換します。
- `.git` の中・バイナリファイル・`replace_gitlab_url.sh` と `REPLACE_GITLAB_URL.md` (目印の値をそのまま含むため) は置換しません。
- 置換の前に、ファイルごとの件数を表示して確認します。
- 置換後も置換元のホスト名・グループ名が残る箇所 (URL 以外の書き方・コメントの例など) があれば警告します (グループ名は単語として一致するもののみ)。
- `--to-example` のときは、対象が git リポジトリなら履歴に環境のホスト名が残っていないかも調べて警告します。
- 終了コード: `0` 完了 (中止を含む) / `1` 引数などのエラー / `2` 警告あり

### URL の指定方法

`--https` / `--ssh` で指定するか、スクリプト上部の設定に書きます (両方あれば引数を優先)。

```bash
REAL_HTTPS=""    # 例: https://gitlab.example.net/team
REAL_SSH=""      # 例: ssh://git@gitlab.example.net:2022/team
```

よく使う環境は、このスクリプトを**リポジトリの外に**コピーして上部に値を書けば、その環境専用のスクリプトとして使い回せます。
同じ専用スクリプトで、引数なしなら「目印 → その環境」、`--to-example` なら「その環境 → 目印」になります。

## 作業の流れ

必ず**作業用のコピー**で実行してください (原本のリポジトリで実行すると、その場で置換されます)。

### 公開用 (example 版) を作る

```bash
# 作業用のコピーを用意 (原本の履歴は持ち込まない。下記「注意」参照)
cd <作業用の zsh_setup>
./replace_gitlab_url.sh --to-example --https <今の環境の HTTPS> --ssh <今の環境の SSH>

# scripts は、置換スクリプトをコピーして同じように置換し、終わったら削除する
cp replace_gitlab_url.sh <作業用の scripts>/
<作業用の scripts>/replace_gitlab_url.sh --to-example --https <今の環境の HTTPS> --ssh <今の環境の SSH>
rm <作業用の scripts>/replace_gitlab_url.sh
```

### 別の GitLab 環境用を作る

公開用 (example 版) のコピーから、同じ手順で `--to-example` を付けずに実行します。

```bash
./replace_gitlab_url.sh --https <その環境の HTTPS> --ssh <その環境の SSH>
```

### 置換できているかの確認

置換後に `-n` で同じ向きをもう一度実行し、「置換する箇所はありません」と表示され、警告が出ないことを確認します。

## 注意

- **本物の URL を書いた専用スクリプトは、zsh_setup の中に置いたり commit したりしないでください。** 公開用に本物の URL が入ってしまいます。
- **git の履歴**: 原本のリポジトリの履歴には環境の URL が含まれています。公開用や別の環境には、置換したファイルを**履歴を持ち込まない新しいリポジトリ** (または公開用リポジトリの clone) にコピーしてから commit・push してください。`--to-example` で対象に `.git` がある場合は、履歴に残っていれば警告します。
