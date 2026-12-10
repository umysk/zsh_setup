#!/usr/bin/env bash
# zsh 開発環境 インストーラー
# 対応: Ubuntu 22.04 以降 (apt-get)・Amazon Linux 2023 (dnf)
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

# ── 管理者権限・パッケージ管理 ────────────────────────
# root なら sudo なしで実行する (コンテナなどでは sudo がないことがある)
as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    else
        sudo "$@"
    fi
}
if [ "$(id -u)" -ne 0 ] && ! command -v sudo &>/dev/null; then
    fail "sudo がありません (root で実行するか、sudo をインストールしてから実行してください)"
fi
# apt-get: Debian/Ubuntu / dnf: Amazon Linux 2023
if command -v apt-get &>/dev/null; then
    PKG=apt
elif command -v dnf &>/dev/null; then
    PKG=dnf
else
    fail "apt-get も dnf も見つかりません (対応: Ubuntu 22.04 以降・Amazon Linux 2023)"
fi

# ── 1. システムパッケージ ─────────────────────────────
step "1/8 システムパッケージ"
if [ "$PKG" = apt ]; then
    log "apt-get update..."
    as_root apt-get update -qq
    # openssh-client: 手順8のスクリプトの clone (SSH) と fssh などに必要 (Docker の最小イメージなどには入っていない)
    APT_PACKAGES="zsh curl git openssh-client bat ripgrep fd-find tree jq zip less"
    log "インストール: $APT_PACKAGES"
    # shellcheck disable=SC2086  # パッケージ名を 1 つずつの引数にするため、クォートしない
    as_root apt-get install -y -qq $APT_PACKAGES
else
    # bat・fd はリポジトリにないため、下で GitHub から取得する
    # util-linux-user: chsh / tar・gzip: fzf・zoxide・bat・fd の展開 / findutils: find
    # (どれも最小構成のイメージには入っていない)
    DNF_PACKAGES="zsh git openssh-clients ripgrep tree jq zip less util-linux-user tar gzip findutils"
    # curl: 最初から入っている curl-minimal と curl パッケージは衝突するため、コマンドがないときだけ入れる
    command -v curl &>/dev/null || DNF_PACKAGES="$DNF_PACKAGES curl-minimal"
    log "インストール: $DNF_PACKAGES"
    # shellcheck disable=SC2086
    as_root dnf install -y -q $DNF_PACKAGES
    # dnf install は入っているパッケージを更新しないため、apt-get install と同じく新しい版があれば更新する
    # shellcheck disable=SC2086
    as_root dnf upgrade -y -q $DNF_PACKAGES
fi
ok "システムパッケージのインストール完了"

# bat・fd (dnf のとき): GitHub の公式リリースの静的リンク版を ~/.local/bin に置き、
# Debian/Ubuntu と同じ名前 (batcat・fdfind) のリンクも作る (カスタムスクリプトと ~/.zshrc.local はその名前を使う)
# 成功で 0、失敗で 1 を返す (if 条件内で呼ぶため set -e は効かない点に注意)
# $1: コマンド名 (bat / fd)  $2: GitHub のリポジトリ
_install_from_github() {
    local name="$1" repo="$2" arch tag url
    case "$(uname -m)" in
        x86_64)        arch=x86_64 ;;
        aarch64|arm64) arch=aarch64 ;;
        *) warn "$name: 対応していない CPU です: $(uname -m)"; return 1 ;;
    esac
    # 最新版: /releases/latest の転送先 (…/releases/tag/v1.2.3) から取り出す (API の回数制限を避ける)
    tag=$(curl -fsSLI --proto '=https' -o /dev/null -w '%{url_effective}' \
              "https://github.com/$repo/releases/latest" 2>/dev/null) || tag=""
    tag="${tag##*/}"
    if [[ ! "$tag" =~ ^v[0-9][0-9A-Za-z.+-]*$ ]]; then
        warn "$name: 最新版を github.com から調べられませんでした"
        return 1
    fi
    url="https://github.com/$repo/releases/download/$tag/$name-$tag-$arch-unknown-linux-musl.tar.gz"
    # 取得・展開は一時ディレクトリで行い、成功したときだけ置き換える (途中で失敗しても既存のものは壊さない)
    _GH_TMP=$(mktemp -d)
    if ! curl -fsSL --proto '=https' "$url" 2>/dev/null \
            | tar -xzf - -C "$_GH_TMP" --strip-components=1 "$name-$tag-$arch-unknown-linux-musl/$name" 2>/dev/null \
        || ! "$_GH_TMP/$name" --version &>/dev/null; then
        warn "$name: 取得できませんでした: $url"
        rm -rf "$_GH_TMP"; _GH_TMP=""
        return 1
    fi
    # (if 条件内で呼ばれると set -e が効かないため、失敗は自分で確かめる)
    local rc=0
    mkdir -p "$HOME/.local/bin" && chmod 755 "$_GH_TMP/$name" && mv -f "$_GH_TMP/$name" "$HOME/.local/bin/$name" || rc=1
    rm -rf "$_GH_TMP"; _GH_TMP=""
    [ "$rc" -eq 0 ] || warn "$name: $HOME/.local/bin に置けませんでした"
    return "$rc"
}
# $1: コマンド名  $2: GitHub のリポジトリ  $3: Debian/Ubuntu での名前
_setup_github_tool() {
    local name="$1" repo="$2" deb_name="$3" bin="$HOME/.local/bin/$1"
    if [ ! -x "$bin" ]; then
        # 未インストール: インストールできなければエラー終了 (zoxide と同じ)
        if _install_from_github "$name" "$repo"; then
            ok "$name のインストール完了: $("$bin" --version | head -n 1)"
        else
            fail "$name のインストールに失敗しました"
        fi
    elif [ "$UPDATE" = true ]; then
        # インストール済み: 更新に失敗しても既存のものがあるので警告のみ
        if _install_from_github "$name" "$repo"; then
            ok "$name の更新完了: $("$bin" --version | head -n 1)"
        else
            warn "$name の更新に失敗 (既存の $name をそのまま使用)"
        fi
    else
        ok "$name は既にインストール済み: $("$bin" --version | head -n 1)"
    fi
    # Debian/Ubuntu での名前のリンク (消されていても作り直す。同じ名前のリンクでないファイルがあれば触らない)
    if [ -L "$HOME/.local/bin/$deb_name" ] || [ ! -e "$HOME/.local/bin/$deb_name" ]; then
        ln -sfn "$name" "$HOME/.local/bin/$deb_name"
    else
        warn "$HOME/.local/bin/$deb_name がリンクではないため、そのままにします"
    fi
}
if [ "$PKG" = dnf ]; then
    _GH_TMP=""
    trap 'rm -rf "${_GH_TMP:-}"' EXIT   # 途中で終了しても一時ディレクトリを残さない
    _setup_github_tool bat sharkdp/bat batcat
    _setup_github_tool fd  sharkdp/fd  fdfind
fi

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
# 今のログインシェルはユーザー情報から調べる ($SHELL は未設定のことや、chsh の前の値のことがある)
LOGIN_SHELL=$(getent passwd "$USER" 2>/dev/null | cut -d: -f7) || LOGIN_SHELL=""
LOGIN_SHELL="${LOGIN_SHELL:-${SHELL:-}}"
if [ "$(basename "${LOGIN_SHELL:-sh}")" != "zsh" ]; then
    # which は最小構成のイメージには入っていないことがあるため command -v を使う
    ZSH_PATH=$(command -v zsh)
    as_root chsh -s "$ZSH_PATH" "$USER"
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
_run_zoxide_installer() {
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
# zoxide のインストーラー (公式・同梱のコピーとも) は作業用の /tmp/zoxide_XXXXXX を消さない
# (場所は決め打ちで、TMPDIR を指定しても変わらない) ため、後片付けする。
# このユーザーが持ち主で、名前が mktemp の形 "zoxide_XXXXXX" に完全一致するディレクトリだけを消す
# (前回までの残りも消える。手順8の .scripts.XXXXXX と同じ考え方)
_cleanup_zoxide_tmp() {
    find /tmp -mindepth 1 -maxdepth 1 -type d -user "$(id -u)" \
        -regextype posix-extended -regex '/tmp/zoxide_[A-Za-z0-9]{6}' -exec rm -rf -- {} + 2>/dev/null || true
}
# インストーラーを実行し、成功・失敗にかかわらず後片付けする (失敗時は fail で終わるため、その前に消す)
_install_zoxide() {
    local rc=0
    _run_zoxide_installer || rc=1
    _cleanup_zoxide_tmp
    return "$rc"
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
    # インストーラーを実行しない場合も、前回までの残りを消す
    _cleanup_zoxide_tmp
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
# (Amazon Linux 2023 では install.sh が ~/.local/bin に bat と batcat のリンクを置く。fd も同じ)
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
    # PATH に ~/.local/bin を足す: ~/.zshrc.local と同じにし、そこに置いた batcat・fdfind (dnf のとき) を
    # 依存チェックが「ない」と誤らないように
    if PATH="$HOME/.local/bin:$PATH" bash "$SCRIPTS_DIR/.install/setup.sh" install; then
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
