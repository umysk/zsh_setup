#!/usr/bin/env bash
# zsh 開発環境 インストーラー
#
# 使い方:
#   git clone ssh://git@gitlab.example.com:2222/mygroup/zsh_setup.git ~/zsh_setup
#   cd ~/zsh_setup && ./install.sh           # 初回インストール
#   cd ~/zsh_setup && git pull && ./install.sh --update  # 更新 (テーマ・~/.zshrc.local は手元のファイルから作るので先に pull する)
set -euo pipefail

# ── カラー出力 ────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'

log()  { echo -e "${BLUE}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[ OK ]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
fail() { echo -e "${RED}[ERR ]${NC} $*" >&2; exit 1; }
step() { echo ""; echo -e "${BOLD}── $* ──${NC}"; }

# エラー時に行番号とメッセージを表示
trap 'fail "スクリプトがエラーで終了しました (行: $LINENO)"' ERR

INSTALL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER="${USER:-$(logname 2>/dev/null || id -un)}"
ZSHRC="$HOME/.zshrc"
ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
ZSH_SETUP_CONFIG="$HOME/.zshrc.local"
SOURCE_LINE='[ -f ~/.zshrc.local ] && source ~/.zshrc.local'

# カスタムスクリプトのリポジトリと配置先
SCRIPTS_REPO="ssh://git@gitlab.example.com:2222/mygroup/scripts.git"
SCRIPTS_DIR="$HOME/.local/scripts"

# fzf の最低バージョン (~/.fzf.zsh の `fzf --zsh` に 0.48 以上が必要)
FZF_MIN_VERSION="0.48"

# バージョン比較: $1 >= $2 なら成功 (例: version_ge 0.75.0 0.48)
version_ge() {
    [ "$(printf '%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]
}

# ── フラグのパース ─────────────────────────────────────
UPDATE=false
for arg in "$@"; do
    case "$arg" in
        --update) UPDATE=true ;;
        *) fail "不明なオプション: $arg" ;;
    esac
done

# ── ヘッダー ──────────────────────────────────────────
echo ""
if [ "$UPDATE" = true ]; then
    echo -e "${BOLD}╔══════════════════════════════════╗${NC}"
    echo -e "${BOLD}║    zsh 開発環境 更新             ║${NC}"
    echo -e "${BOLD}╚══════════════════════════════════╝${NC}"
else
    echo -e "${BOLD}╔══════════════════════════════════╗${NC}"
    echo -e "${BOLD}║    zsh 開発環境 インストール     ║${NC}"
    echo -e "${BOLD}╚══════════════════════════════════╝${NC}"
fi
echo ""

# ── 1. apt パッケージ ─────────────────────────────────
step "1/8 システムパッケージ"
log "apt-get update..."
sudo apt-get update -qq
# openssh-client: 手順8のスクリプトの clone (SSH) と fssh などに必要 (Docker の最小イメージなどには入っていない)
log "インストール: zsh curl git openssh-client bat ripgrep fd-find tree jq zip less"
sudo apt-get install -y -qq zsh curl git openssh-client bat ripgrep fd-find tree jq zip less
ok "システムパッケージのインストール完了"

# ── 2. Oh My Zsh ──────────────────────────────────────
step "2/8 Oh My Zsh"
if [ ! -d "$HOME/.oh-my-zsh" ]; then
    log "Oh My Zsh をインストール中..."
    _omz_script=$(mktemp)
    trap 'rm -f "$_omz_script"' RETURN EXIT
    # --proto '=https': https 以外 (http へのリダイレクト含む) を拒否し、改ざんされたスクリプトの実行を防ぐ
    if curl -fsSL --proto '=https' "https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh" \
            -o "$_omz_script" 2>/dev/null; then
        log "ダウンロード元: raw.githubusercontent.com"
    else
        warn "raw.githubusercontent.com に接続できません。install.ohmyz.sh にフォールバック..."
        curl -fsSL --proto '=https' "https://install.ohmyz.sh/" -o "$_omz_script"
    fi
    RUNZSH=no CHSH=no sh "$_omz_script" --unattended
    ok "Oh My Zsh のインストール完了"
elif [ "$UPDATE" = true ]; then
    log "Oh My Zsh を更新中..."
    git -C "$HOME/.oh-my-zsh" pull --quiet
    ok "Oh My Zsh の更新完了"
else
    ok "Oh My Zsh は既にインストール済み"
fi

# ── 3. デフォルトシェルを zsh に変更 ─────────────────
step "3/8 デフォルトシェル"
if [ "$(basename "$SHELL")" != "zsh" ]; then
    ZSH_PATH=$(which zsh)
    sudo chsh -s "$ZSH_PATH" "$USER"
    ok "デフォルトシェルを zsh に変更しました (次回ログイン時に反映)"
else
    ok "デフォルトシェルは既に zsh"
fi

# ── 4. zsh プラグイン ─────────────────────────────────
step "4/8 zsh プラグイン"
if [ ! -d "${ZSH_CUSTOM}/plugins/zsh-autosuggestions" ]; then
    git clone --quiet https://github.com/zsh-users/zsh-autosuggestions \
        "${ZSH_CUSTOM}/plugins/zsh-autosuggestions"
    ok "zsh-autosuggestions をインストール"
elif [ "$UPDATE" = true ]; then
    git -C "${ZSH_CUSTOM}/plugins/zsh-autosuggestions" pull --quiet
    ok "zsh-autosuggestions を更新"
else
    ok "zsh-autosuggestions は既にインストール済み"
fi
if [ ! -d "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting" ]; then
    git clone --quiet https://github.com/zsh-users/zsh-syntax-highlighting.git \
        "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting"
    ok "zsh-syntax-highlighting をインストール"
elif [ "$UPDATE" = true ]; then
    git -C "${ZSH_CUSTOM}/plugins/zsh-syntax-highlighting" pull --quiet
    ok "zsh-syntax-highlighting を更新"
else
    ok "zsh-syntax-highlighting は既にインストール済み"
fi

# ── 5. fzf ────────────────────────────────────────────
step "5/8 fzf"
if [ ! -d "$HOME/.fzf" ]; then
    git clone --quiet --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
    # --no-update-rc: .zshrc は ~/.zshrc.local で管理するため自動追記しない
    ~/.fzf/install --key-bindings --completion --no-update-rc
    ok "fzf のインストール完了"
else
    FZF_CUR_VERSION=$("$HOME/.fzf/bin/fzf" --version 2>/dev/null | awk '{print $1}') || true
    if [ "$UPDATE" = true ] || [ -z "$FZF_CUR_VERSION" ] || ! version_ge "$FZF_CUR_VERSION" "$FZF_MIN_VERSION"; then
        # --update 指定がなくても、古い (または壊れている) 場合は更新する
        if [ "$UPDATE" != true ]; then
            log "fzf ${FZF_CUR_VERSION:-(バージョン不明)} は古いため更新します (必要: $FZF_MIN_VERSION 以上)"
        fi
        git -C "$HOME/.fzf" pull --quiet
        "$HOME/.fzf/install" --key-bindings --completion --no-update-rc
        ok "fzf の更新完了: $("$HOME/.fzf/bin/fzf" --version | awk '{print $1}')"
    else
        ok "fzf は既にインストール済み: $FZF_CUR_VERSION"
    fi
fi

# ── 6. zoxide ─────────────────────────────────────────
step "6/8 zoxide"
# raw.githubusercontent.com の公式インストーラーを試し、失敗したら同梱の
# zoxide_install.sh (上流 install.sh のコピー) にフォールバックする。
# どちらのインストーラーも api.github.com から最新リリースを取得する。
# 成功で 0、両方失敗で 1 を返す (if 条件内で呼ぶため set -e は効かない点に注意)
_install_zoxide() {
    local local_installer="$INSTALL_DIR/zoxide_install.sh"
    if curl -fsSL --proto '=https' "https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh" \
            2>/dev/null | sh; then
        return 0
    fi
    warn "raw.githubusercontent.com からのインストールに失敗。ローカルファイルにフォールバック..."
    if [ ! -f "$local_installer" ]; then
        warn "ローカルインストーラーが見つかりません: $local_installer"
        return 1
    fi
    sh "$local_installer"
}
if ! command -v zoxide &>/dev/null && [ ! -x "$HOME/.local/bin/zoxide" ]; then
    # 未インストール: インストールできなければエラー終了
    if _install_zoxide; then
        ok "zoxide のインストール完了"
    else
        fail "zoxide のインストールに失敗しました"
    fi
elif [ "$UPDATE" = true ]; then
    # インストール済み: 更新に失敗しても既存の zoxide があるので警告のみ
    if _install_zoxide; then
        ok "zoxide の更新完了"
    else
        warn "zoxide の更新に失敗 (既存の zoxide をそのまま使用)"
    fi
else
    ok "zoxide は既にインストール済み"
fi

# ── 7. カスタムテーマ ─────────────────────────────────
step "7/8 カスタムテーマ"
THEME_SRC="$INSTALL_DIR/devcontainers.zsh-theme"
THEME_DEST="${ZSH_CUSTOM}/themes/devcontainers.zsh-theme"
if [ -f "$THEME_SRC" ]; then
    mkdir -p "${ZSH_CUSTOM}/themes"
    cp "$THEME_SRC" "$THEME_DEST"
    ok "devcontainers テーマをインストール"
else
    warn "devcontainers.zsh-theme が見つかりません (スキップ)"
fi

# ── 8. カスタムスクリプト ─────────────────────────────
step "8/8 カスタムスクリプト"
LOCAL_SCRIPTS="$INSTALL_DIR/scripts"
mkdir -p "$HOME/.local"

# --updateフラグによらず, 常に最新版インストールを試みる (失敗したらローカルファイルにフォールバック)
# 一時ディレクトリに取得し、成功した場合のみ既存のスクリプトと入れ替える
# (先に削除すると、取得に失敗したときに既存のスクリプトが失われるため)
# 一時ディレクトリは ~/.local 配下に作る (同じファイルシステム上なので mv が名前の変更だけで済む)
# 前回が強制終了 (kill -9・電源断など) で trap が動かず残った一時ディレクトリを先に掃除する
# (mktemp の名前の形 ".scripts.XXXXXX" に完全一致するものだけ。scripts/.install/setup.sh と同じ規則)
while IFS= read -r -d '' _stale; do
    log "前回の一時ディレクトリを削除: $_stale"
    rm -rf -- "$_stale"
done < <(find "$HOME/.local" -mindepth 1 -maxdepth 1 -type d \
             -regextype posix-extended -regex '.*/\.scripts\.[A-Za-z0-9]{6}' -print0)
SCRIPTS_TMP=$(mktemp -d "$HOME/.local/.scripts.XXXXXX")
# 途中でエラー終了しても一時ディレクトリを残さない (Oh My Zsh の一時ファイルの後片付けも引き継ぐ)
trap 'rm -f "${_omz_script:-}"; [ -n "${SCRIPTS_TMP:-}" ] && rm -rf "$SCRIPTS_TMP"' EXIT
# スクリプトの取得元: gitlab / local (ローカルコピー) / none (取得できず)。完了時の警告にも使う
SCRIPTS_SOURCE=none
log "スクリプトリポジトリをクローン中: $SCRIPTS_REPO"
if git clone --quiet --depth 1 "$SCRIPTS_REPO" "$SCRIPTS_TMP" 2>/dev/null; then
    ok "スクリプトのクローン完了"
    SCRIPTS_SOURCE=gitlab
elif [ -d "$LOCAL_SCRIPTS" ]; then
    warn "クローン失敗 (SSH キーが未設定の可能性あり)"
    log "ローカルファイルからインストール: $LOCAL_SCRIPTS"
    cp -r "$LOCAL_SCRIPTS/." "$SCRIPTS_TMP/"
    SCRIPTS_SOURCE=local
fi

if [ "$SCRIPTS_SOURCE" != none ]; then
    chmod 755 "$SCRIPTS_TMP"   # mktemp -d は 700 で作成するため、通常のディレクトリの権限に合わせる
    if [ -d "$SCRIPTS_DIR" ]; then
        log "既存のスクリプトを置き換え中..."
        rm -rf "$SCRIPTS_DIR"
    fi
    mv "$SCRIPTS_TMP" "$SCRIPTS_DIR"
    SCRIPTS_TMP=""
    ok "スクリプトを配置: $SCRIPTS_DIR"
else
    rm -rf "$SCRIPTS_TMP"
    SCRIPTS_TMP=""
    warn "クローン失敗 (SSH キーが未設定の可能性あり)"
    warn "ローカルフォールバックも見つかりません: $LOCAL_SCRIPTS"
    if [ -d "$SCRIPTS_DIR" ]; then
        warn "既存のスクリプトをそのまま使用します: $SCRIPTS_DIR"
    else
        warn "後から手動で実行してください:"
        warn "  git clone --depth 1 $SCRIPTS_REPO $SCRIPTS_DIR"
        warn "  $SCRIPTS_DIR/.install/setup.sh install"
    fi
fi
# PATHの追加と依存チェックは scripts/.install/setup.sh に委譲
# (setup.sh は対話 zsh の PATH で fzf を確認するため、~/.zshrc.local 生成後に実行する: 末尾を参照)

# ── .zshrc 設定 ───────────────────────────────────────
touch "$ZSHRC"

# ZSH_THEME を設定
if grep -q "^ZSH_THEME=" "$ZSHRC" 2>/dev/null; then
    sed -i 's|^ZSH_THEME=.*|ZSH_THEME="devcontainers"|' "$ZSHRC"
    ok "ZSH_THEME を devcontainers に変更"
else
    if grep -q 'source \$ZSH/oh-my-zsh.sh' "$ZSHRC" 2>/dev/null; then
        sed -i '/source \$ZSH\/oh-my-zsh.sh/i ZSH_THEME="devcontainers"' "$ZSHRC"
        ok "ZSH_THEME 行を devcontainers に追加"
    else
        echo 'ZSH_THEME="devcontainers"' >> "$ZSHRC"
        echo 'source $ZSH/oh-my-zsh.sh' >> "$ZSHRC"
        ok "ZSH_THEME 行を devcontainers に追加 (oh-my-zsh の source 行も追加)"
    fi
fi

# plugins を更新 (既存を維持しつつ必須プラグインを追加、不要プラグインは除外)
REQUIRED_PLUGINS="zsh-autosuggestions zsh-syntax-highlighting extract"
EXCLUDED_PLUGINS="git"
if grep -q "^plugins=" "$ZSHRC" 2>/dev/null; then
    CURRENT=$(grep "^plugins=" "$ZSHRC" | head -n 1 | sed 's/plugins=(//; s/).*//')
    log "現在の plugins: $CURRENT"
    # 1行1プラグインに分解して処理する
    # (以前の不具合で書き込まれた "$REQUIRED_PLUGINS" という文字列はここで取り除く)
    WORDS=$(printf '%s\n' "$CURRENT" | tr -s ' \t' '\n\n' | grep -v '^$' | grep -vxF '$REQUIRED_PLUGINS') || true
    for p in $EXCLUDED_PLUGINS; do
        WORDS=$(printf '%s\n' "$WORDS" | grep -vxF "$p") || true
    done
    for p in $REQUIRED_PLUGINS; do
        # パイプではなく here-string で渡す (pipefail 下で grep -q の早期終了による SIGPIPE を誤判定しないため)
        if ! grep -qxF "$p" <<< "$WORDS"; then
            WORDS=$(printf '%s\n%s' "$WORDS" "$p")
        fi
    done
    # 空白1つ区切りに整える (先頭・末尾・連続する空白を除去)
    NEW=$(printf '%s\n' "$WORDS" | grep -v '^$' | paste -sd ' ' -) || true
    sed -i "s|^plugins=.*|plugins=($NEW)|" "$ZSHRC"
    ok "plugins を更新: $NEW"
else
    if grep -q 'source \$ZSH/oh-my-zsh.sh' "$ZSHRC" 2>/dev/null; then
        # ダブルクォートで $REQUIRED_PLUGINS を展開する (.zshrc に書く $ZSH は \$ で展開を防ぐ)
        sed -i "/source \\\$ZSH\/oh-my-zsh.sh/i plugins=($REQUIRED_PLUGINS)" "$ZSHRC"
        ok "plugins 行を追加: $REQUIRED_PLUGINS"
    else
        echo "plugins=($REQUIRED_PLUGINS)" >> "$ZSHRC"
        echo 'source $ZSH/oh-my-zsh.sh' >> "$ZSHRC"
        ok "plugins 行を追加: $REQUIRED_PLUGINS (oh-my-zsh の source 行も追加)"
    fi
fi

# export ZSH を設定 (source $ZSH/oh-my-zsh.sh より前に必要。未定義だと /oh-my-zsh.sh を読もうとしてエラーになる)
# 既にあれば何もしない (再実行しても重複しない)。最初の source 行の直前に1行だけ追加する
if ! grep -q '^export ZSH=' "$ZSHRC" && grep -q 'source \$ZSH/oh-my-zsh.sh' "$ZSHRC"; then
    sed -i '0,/source \$ZSH\/oh-my-zsh.sh/{/source \$ZSH\/oh-my-zsh.sh/i export ZSH="$HOME/.oh-my-zsh"
}' "$ZSHRC"
    ok "export ZSH 行を追加"
fi

# ── ~/.zshrc.local を生成 ────────────────────────────
# SCRIPTS_DIR はインストール時に展開して埋め込む
# その他の $ 変数はランタイムで評価されるよう \$ でエスケープ
cat > "$ZSH_SETUP_CONFIG" << SETUP_EOF
# zsh_setup/install.sh によって生成 - 直接編集しないでください
# 再生成: zsh_setup/install.sh を再実行
# アンインストール: zsh_setup/uninstall.sh を実行

# ── PATH ──────────────────────────────────────────────
export PATH="\$HOME/.local/bin:\$PATH"     # zoxide インストール先
# カスタムスクリプトの PATH は scripts/.install/setup.sh が .zshrc に直接追記

# ── fzf 初期化 ────────────────────────────────────────
# apt の /usr/bin/fzf より ~/.fzf/bin を優先する (重複は除去)
# ~/.fzf.zsh 内の \`fzf --zsh\` も新しい fzf で実行されるよう、source より前に設定する
[ -d "\$HOME/.fzf/bin" ] && path=("\$HOME/.fzf/bin" \${path:#\$HOME/.fzf/bin})
[ -f "\$HOME/.fzf.zsh" ] && source "\$HOME/.fzf.zsh"

# ── zoxide 初期化 (cd をスマートジャンプに置き換え) ───
if [[ \$- == *i* ]]; then
    eval "\$(zoxide init zsh --cmd cd)"
fi

# ── エイリアス ────────────────────────────────────────
# bat: シンタックスハイライト付き cat (Debian/Ubuntu では batcat)
alias bat='batcat --theme="Visual Studio Dark+" --style="full"'

# fd: 高速 find (Debian/Ubuntu では fdfind)
alias fd='fdfind'

# ── fzf 設定 ──────────────────────────────────────────
# デフォルトコマンド: fd でファイル一覧
export FZF_DEFAULT_COMMAND='fdfind --type f --exclude .git'
export FZF_CTRL_T_COMMAND="\$FZF_DEFAULT_COMMAND"
export FZF_ALT_C_COMMAND='fdfind --type d --exclude .git'

# Ctrl+T: ファイル/ディレクトリをプレビュー付きで選択
$(cat << 'SET_FZF_CTRL_T_EOF'
export FZF_CTRL_T_OPTS=$(cat << 'FZF_CTRL_T_EOF'
    --preview '
        if [ -d {} ]; then
            ls -lAh --color=always {};
        else
            batcat --theme="Visual Studio Dark+" \
            --style=grid,header,header-filesize,numbers \
            --color=always {};
        fi
    '
    --preview-window=right:60%:wrap
    --bind 'ctrl-/:toggle-preview'
    --prompt 'File> '
    --bind 'ctrl-d:transform:
        # 表示対象 (File/Dir/All) と隠しファイル表示の状態はプロンプトで保持 (/tmp を使わない)
        case "$FZF_PROMPT" in
            *hidden*) echo "change-prompt[Dir (hidden)> ]+reload:fdfind --type d --hidden --exclude .git" ;;
            *)        echo "change-prompt[Dir> ]+reload:fdfind --type d --exclude .git" ;;
        esac'
    --bind 'ctrl-t:transform:
        case "$FZF_PROMPT" in
            *hidden*) echo "change-prompt[File (hidden)> ]+reload:fdfind --type f --hidden --exclude .git" ;;
            *)        echo "change-prompt[File> ]+reload:fdfind --type f --exclude .git" ;;
        esac'
    --bind 'ctrl-a:transform:
        case "$FZF_PROMPT" in
            *hidden*) echo "change-prompt[All (hidden)> ]+reload:fdfind --hidden --exclude .git" ;;
            *)        echo "change-prompt[All> ]+reload:fdfind --exclude .git" ;;
        esac'
    --bind 'ctrl-h:transform:
        case "$FZF_PROMPT" in
            Dir*) m=Dir  t="--type d" ;;
            All*) m=All  t= ;;
            *)    m=File t="--type f" ;;
        esac
        case "$FZF_PROMPT" in
            *hidden*) echo "change-prompt[$m> ]+reload:fdfind $t --exclude .git" ;;
            *)        echo "change-prompt[$m (hidden)> ]+reload:fdfind $t --hidden --exclude .git" ;;
        esac'
    --header 'Ctrl-D:Dir | Ctrl-T:File | Ctrl-A:All
Ctrl-H:Toggle Hidden | Ctrl-/:Preview'
    --ansi
FZF_CTRL_T_EOF
)
SET_FZF_CTRL_T_EOF
)

# Alt+C: ディレクトリを tree プレビュー付きで選択
$(cat << 'SET_FZF_ALT_C_EOF'
export FZF_ALT_C_OPTS=$(cat << 'FZF_ALT_C_EOF'
    --preview 'realpath {}; echo ""; tree -C -L 4 {}'
    --preview-window=right:60%:wrap
    --bind 'ctrl-/:toggle-preview'
    --prompt '> '
    --bind 'ctrl-h:transform:
        # 隠しファイル表示の状態はプロンプトで保持 (/tmp を使わない)
        case "$FZF_PROMPT" in
            *hidden*) echo "change-prompt[> ]+reload:fdfind --type d --exclude .git" ;;
            *)        echo "change-prompt[(hidden) > ]+reload:fdfind --type d --hidden --exclude .git" ;;
        esac'
    --header 'Ctrl-H:Toggle Hidden | Ctrl-/:Preview'
FZF_ALT_C_EOF
)
SET_FZF_ALT_C_EOF
)
SETUP_EOF
ok "設定ファイルを生成: $ZSH_SETUP_CONFIG"

# .zshrc に source 行を追加 (べき等: 既存なら追加しない)
if ! grep -qF "$SOURCE_LINE" "$ZSHRC"; then
    {
        echo ""
        echo "# zsh_setup"
        echo "$SOURCE_LINE"
    } >> "$ZSHRC"
fi

# ── カスタムスクリプトの PATH 設定・依存チェック ───────
# scripts/.install/setup.sh に委譲。setup.sh は `zsh -i` で実際の PATH の fzf を確認するため、
# ~/.zshrc と ~/.zshrc.local の生成後に実行する
if [ -f "$SCRIPTS_DIR/.install/setup.sh" ]; then
    log "スクリプトの PATH 設定と依存チェック: $SCRIPTS_DIR/.install/setup.sh"
    # 失敗しても set -e で全体を止めず、完了表示まで進める (uninstall.sh と同じ扱い)
    # (例: ~/.local/scripts がシンボリックリンクのとき、setup.sh は何も変更せずにエラーで止まる)
    if bash "$SCRIPTS_DIR/.install/setup.sh" install; then
        ok "スクリプトの PATH 設定完了"
    else
        SCRIPTS_SETUP_FAILED=true
        warn "スクリプトの PATH 設定に失敗しました (上のエラーを参照)"
    fi
fi

# ── 完了メッセージ ────────────────────────────────────
echo ""
if [ "$UPDATE" = true ]; then
    echo -e "${BOLD}╔══════════════════════════════════╗${NC}"
    echo -e "${BOLD}║       更新完了！                 ║${NC}"
    echo -e "${BOLD}╚══════════════════════════════════╝${NC}"
else
    echo -e "${BOLD}╔══════════════════════════════════╗${NC}"
    echo -e "${BOLD}║       インストール完了！         ║${NC}"
    echo -e "${BOLD}╚══════════════════════════════════╝${NC}"
fi
echo ""
# スクリプトを GitLab から取得できなかった場合は、途中の警告を見落とさないよう完了表示の直後にも出す
case "$SCRIPTS_SOURCE" in
    local)
        warn "スクリプトは GitLab から取得できなかったため、ローカルコピー ($LOCAL_SCRIPTS) を入れました (GitLab の最新とは限りません)"
        echo "" ;;
    none)
        warn "スクリプトを GitLab から取得できなかったため、$SCRIPTS_DIR は変更していません"
        warn "  GitLab に SSH で接続できるか確認して、もう一度 install.sh を実行してください (README の「事前準備」を参照)"
        echo "" ;;
esac
if [ "${SCRIPTS_SETUP_FAILED:-}" = true ]; then
    warn "スクリプトの PATH 設定 ($SCRIPTS_DIR/.install/setup.sh install) に失敗しました。完了表示の上のエラーを確認してください"
    echo ""
fi
echo "次のステップ:"
echo "  exec zsh   # シェルを再起動"
echo ""
echo "設定ファイル: ~/.zshrc.local"
echo "スクリプト:   $SCRIPTS_DIR"
echo ""
if [ -d "$SCRIPTS_DIR" ] && [ -n "$(ls -A "$SCRIPTS_DIR" 2>/dev/null)" ]; then
    echo "利用可能なカスタムスクリプト:"
    for s in "$SCRIPTS_DIR"/*; do
        if [ -x "$s" ] && [ -f "$s" ] && [[ "$(basename "$s")" != *.sh ]] && [[ "$(basename "$s")" != *.md ]]; then
            echo "  $(basename "$s")"
        fi
    done
    if [ ! -f "$HOME/.ssh/gitlab_access_token" ]; then
        echo ""
        echo "注意点:"
        echo " ~/.ssh ディレクトリに gitlab_access_token ファイルを配置し、パーミッションを600に設定してください。"
        echo "  gitlab_access_tokenの内容:"
        echo "    GITLAB_URL=\"https://gitlab.example.com\""
        echo "    GITLAB_TOKEN=\"your-personal-access-token\""
        echo "  パーミッション変更:"
        echo "    chmod 600 ~/.ssh/gitlab_access_token"
    fi
fi
