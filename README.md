# zsh 開発環境セットアップ

Debian/Ubuntu 系環境向けの zsh 開発環境を自動構築するインストーラーです。

**動作対象:** Ubuntu 22.04 以降 (同時にインストールするカスタムスクリプトが ripgrep 13 以降を必要とするため)

## インストール内容

| コンポーネント | 内容 |
|---|---|
| apt パッケージ | `zsh` `curl` `git` `openssh-client` `bat` `ripgrep` `fd-find` `tree` `jq` `zip` `less` |
| [Oh My Zsh](https://ohmyz.sh/) | zsh フレームワーク |
| デフォルトシェル | zsh に変更 |
| zsh プラグイン | `zsh-autosuggestions` `zsh-syntax-highlighting` `extract`（Oh My Zsh 既定の `git` プラグインは外すため、`gst` などの git のエイリアスは使えなくなります） |
| [fzf](https://github.com/junegunn/fzf) | ファジーファインダー（Ctrl+T / Alt+C カスタム設定付き） |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | スマートディレクトリジャンプ（`cd` を置き換え） |
| テーマ | `devcontainers` カスタムテーマ |
| カスタムスクリプト | SSH git clone で `~/.local/scripts/` に配置（下記「事前準備」が必要） |

インストール後は `~/.zshrc.local` が生成され、PATH・エイリアス・fzf/zoxide の初期化設定が書き込まれます。

## 使い方

### 事前準備（GitLab への SSH 接続）

install.sh はカスタムスクリプトを GitLab から **SSH で** clone します（zsh_setup 自体を HTTPS で clone した場合も同じです）。
また、スクリプトのうち `fclone`・`devcon_add`・`devcon_update` も GitLab に SSH で接続します。
インストールの前に、GitLab に SSH で接続できるようにしておいてください。

```bash
# git と ssh が必要です (ない場合: sudo apt-get install -y git openssh-client)
# 1. SSH キーを作成 (既にあれば不要)
ssh-keygen -t ed25519
# 2. 公開鍵を表示し、GitLab の User Settings > SSH Keys に登録
cat ~/.ssh/id_ed25519.pub
# 3. 接続を確認 (コミット ID とブランチ名が表示されれば OK。初回はホスト鍵の確認に yes と答える)
git ls-remote ssh://git@gitlab.example.com:2222/mygroup/scripts.git
```

SSH で接続できないと、スクリプトは入りません（ローカルコピーを置いた場合を除く。下記「接続が制限された環境」を参照）。
インストールは最後まで進み、完了表示の下に警告が出ます。

### 初回インストール

```bash
# HTTPS (ユーザー名とパスワードを聞かれます)
# GitLab で2段階認証を有効にしている場合は、パスワードの代わりに個人アクセストークン (read_repository) を入力します
git clone https://gitlab.example.com/mygroup/zsh_setup.git ~/zsh_setup
# SSH (SSH キーを GitLab に登録済みの場合)
git clone ssh://git@gitlab.example.com:2222/mygroup/zsh_setup.git ~/zsh_setup

cd ~/zsh_setup && ./install.sh
exec zsh   # シェルを再起動
```

> **再実行した場合:** Oh My Zsh・プラグイン・zoxide はスキップされます。fzf は 0.48 未満の場合のみ更新されます。
> カスタムスクリプトは常に再クローンされ、テーマと `~/.zshrc.local` は手元の zsh_setup のファイルから常に作り直されます。バージョンアップには `--update` を使用してください。

### 更新

zsh_setup 自身を `git pull` で最新にしてから、`--update` を付けて実行します。
（テーマと `~/.zshrc.local` は手元の zsh_setup のファイルから作られるため、`git pull` しないと古いままになります）

```bash
cd ~/zsh_setup && git pull && ./install.sh --update
exec zsh
```

| コンポーネント | `./install.sh` | `./install.sh --update` |
|---|---|---|
| apt パッケージ | 常に `apt-get install`（新しい版があれば更新） | 同左 |
| Oh My Zsh | 未インストール時のみ | `git pull` |
| zsh プラグイン | 未インストール時のみ | `git pull` |
| fzf | 未インストール時、または 0.48 未満の場合 | `git pull` + 再セットアップ |
| zoxide | 未インストール時のみ | インストーラー再実行 |
| テーマ・`~/.zshrc.local` | 常に手元の zsh_setup のファイルから作り直し | 同左 |
| カスタムスクリプト | 常に再クローン | 同左 |

### アンインストール

```bash
cd ~/zsh_setup && ./uninstall.sh
```

対話形式で各コンポーネント（Oh My Zsh 本体・fzf・zoxide・カスタムスクリプト）を個別に削除できます。

次のものは元に戻りません。

- デフォルトシェル: zsh のままです（戻す場合: `chsh -s /bin/bash` など）
- install.sh が外した `git` プラグイン: 必要なら `~/.zshrc` の `plugins=(...)` に書き足してください
- テーマ: install.sh を実行する前の値ではなく、Oh My Zsh 既定の `robbyrussell` になります（Oh My Zsh 本体を削除した場合は、テーマの行ごと削除します）

## ファイル構成

```
zsh_setup/
├── install.sh                   # インストーラー
├── uninstall.sh                 # アンインストーラー
├── devcontainers.zsh-theme      # カスタムテーマ
├── zoxide_install.sh            # zoxide 公式インストーラーのコピー（raw.githubusercontent.com にアクセスできない場合用）
├── replace_gitlab_url.sh        # GitLab の URL 置換（公開用・別環境用を作る。REPLACE_GITLAB_URL.md 参照）
├── REPLACE_GITLAB_URL.md        # replace_gitlab_url.sh の使い方
└── scripts/                     # （任意・リポジトリには含まれない）カスタムスクリプトのローカルコピー。置いた場合のみ clone 失敗時に使用
```

## 接続が制限された環境

Docker コンテナなど、`raw.githubusercontent.com` に接続できない環境や、GitLab の SSH キーがない環境向けに、次の代わりの手段があります。
ただし、apt のミラーと `github.com`（Oh My Zsh・zsh プラグイン・fzf・zoxide の取得）には接続できる必要があります。

| コンポーネント | 通常 | フォールバック |
|---|---|---|
| Oh My Zsh | `raw.githubusercontent.com` からダウンロード | `https://install.ohmyz.sh/` |
| zoxide | `raw.githubusercontent.com` からインストーラーを取得 | ローカルの `zoxide_install.sh`（どちらも失敗した場合、未インストールならエラー終了・インストール済みなら警告のみ） |
| カスタムスクリプト | SSH git clone | `./scripts/` ローカルコピー（自分で置いた場合のみ）→ どちらもなければ警告のみ |

## GitLab のアクセストークン (fclone / devcon_add)

`fclone` と `devcon_add` は GitLab の API を使うため、インストール後に以下のファイルを配置してください。
トークンの作成方法は [scripts の README](https://gitlab.example.com/mygroup/scripts) を参照してください。

```
~/.ssh/gitlab_access_token
```

```bash
GITLAB_URL="https://gitlab.example.com"
GITLAB_TOKEN="your-personal-access-token"
```

```bash
chmod 600 ~/.ssh/gitlab_access_token
```

## 設定ファイル

| ファイル | 説明 |
|---|---|
| `~/.zshrc.local` | install.sh が生成。PATH・エイリアス・fzf/zoxide 設定を管理 |
| `~/.zshrc` | install.sh が `ZSH_THEME` と `plugins` を書き換え、`source ~/.zshrc.local` 行を追記する（`export ZSH` がなければ追加）。スクリプトの PATH は scripts の setup.sh が追記する（`~/.bashrc` にも） |

`~/.zshrc.local` は `install.sh` 再実行で再生成されます。直接編集した内容は上書きされます。
