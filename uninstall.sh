#!/usr/bin/env bash
# zsh 開発環境 アンインストーラー
#
# install.sh によって行われた変更を元に戻す

set -euo pipefail

ZSHRC="$HOME/.zshrc"
ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
ZSH_SETUP_CONFIG="$HOME/.zshrc.local"
SCRIPTS_DIR="$HOME/.local/scripts"

# ── カラー出力 ────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[0;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'

ok()   { echo -e "${GREEN}[ OK ]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
info() { echo -e "${BLUE}[INFO]${NC} $*"; }
ask()  { read -p "$(echo -e "${YELLOW}[?]${NC} $* (y/N): ")" -n 1 -r; echo ""; }

# ── ヘッダー ──────────────────────────────────────────
echo ""
echo -e "${BOLD}╔══════════════════════════════════╗${NC}"
echo -e "${BOLD}║  zsh 開発環境 アンインストール    ║${NC}"
echo -e "${BOLD}╚══════════════════════════════════╝${NC}"
echo ""
echo "以下を削除します:"
echo "  - ~/.zshrc.local"
echo "  - .zshrc の source 行、テーマ設定、プラグイン設定"
echo "  - Oh My Zsh カスタムプラグイン (autosuggestions, syntax-highlighting)"
echo "  - Oh My Zsh カスタムテーマ (devcontainers)"
echo ""
echo "以下はオプションで削除できます:"
echo "  - ~/.local/scripts/ (カスタムスクリプト)"
echo "  - Oh My Zsh 本体"
echo "  - fzf"
echo "  - zoxide"
echo "  - bat・fd (Amazon Linux 2023 などで install.sh が ~/.local/bin に置いたもの)"
echo ""

ask "続行しますか?"
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "アンインストールを中止しました"
    exit 0
fi
echo ""

# ── .zshrc のバックアップ ─────────────────────────────
if [ -f "$ZSHRC" ]; then
    BACKUP="${ZSHRC}.bak.$(date +%Y%m%d_%H%M%S)"
    cp "$ZSHRC" "$BACKUP"
    info ".zshrc をバックアップ: $BACKUP"
fi

# ── ~/.zshrc.local を削除 ───────────────────────────
if [ -f "$ZSH_SETUP_CONFIG" ]; then
    rm "$ZSH_SETUP_CONFIG"
    ok "~/.zshrc.local を削除"
else
    warn "~/.zshrc.local が見つかりません (スキップ)"
fi

# ── .zshrc の変更を元に戻す ───────────────────────────
if [ -f "$ZSHRC" ]; then
    # source 行を削除
    sed -i '/^# zsh_setup$/d' "$ZSHRC"
    sed -i '/\[ -f ~\/.zshrc.local \]/d' "$ZSHRC"

    # ZSH_THEME を robbyrussell (Oh My Zsh デフォルト) に戻す
    if grep -q "^ZSH_THEME=" "$ZSHRC"; then
        sed -i 's|^ZSH_THEME=.*|ZSH_THEME="robbyrussell"|' "$ZSHRC"
    fi

    # plugins から追加したプラグインを削除
    for p in zsh-autosuggestions zsh-syntax-highlighting extract; do
        sed -i "s/ $p\b//g" "$ZSHRC"   # 末尾・中間（先頭スペースあり）
        sed -i "s/\b$p //g" "$ZSHRC"   # 先頭・中間（末尾スペースあり）
        sed -i "s/($p)/()/g" "$ZSHRC"  # 唯一のプラグインの場合
    done

    ok ".zshrc を元に戻しました"
fi

# ── Oh My Zsh カスタムプラグインを削除 ───────────────
for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    if [ -d "${ZSH_CUSTOM}/plugins/$plugin" ]; then
        rm -rf "${ZSH_CUSTOM}/plugins/$plugin"
        ok "$plugin を削除"
    fi
done

# ── カスタムテーマを削除 ──────────────────────────────
THEME="${ZSH_CUSTOM}/themes/devcontainers.zsh-theme"
if [ -f "$THEME" ]; then
    rm "$THEME"
    ok "devcontainers テーマを削除"
fi

# ── オプション: カスタムスクリプト ───────────────────
# scripts/.install/setup.sh uninstall に委譲 (PATH削除＋ディレクトリ削除を管理)
echo ""
if [ -f "$SCRIPTS_DIR/.install/setup.sh" ]; then
    ask "カスタムスクリプトをアンインストールしますか? ($SCRIPTS_DIR)"
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        # ここで確認済みなので --yes で setup.sh 側の削除確認を省く
        # (失敗しても set -e で全体を止めず、残りの項目に進む)
        if bash "$SCRIPTS_DIR/.install/setup.sh" uninstall --yes; then
            ok "カスタムスクリプトのアンインストール完了"
        else
            warn "カスタムスクリプトのアンインストールに失敗しました (続行します)"
        fi
    fi
elif [ -d "$SCRIPTS_DIR" ]; then
    ask "カスタムスクリプトディレクトリを削除しますか? ($SCRIPTS_DIR)"
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm -rf "$SCRIPTS_DIR"
        ok "カスタムスクリプトを削除: $SCRIPTS_DIR"
    fi
fi

# ── オプション: Oh My Zsh 本体 ────────────────────────
ask "Oh My Zsh 本体を削除しますか?"
if [[ $REPLY =~ ^[Yy]$ ]]; then
    if [ -d "$HOME/.oh-my-zsh" ]; then
        rm -rf "$HOME/.oh-my-zsh"
        # .zshrc の Oh My Zsh 関連設定を削除
        if [ -f "$ZSHRC" ]; then
            sed -i '/^export ZSH=/d' "$ZSHRC"
            sed -i '/source \$ZSH\/oh-my-zsh.sh/d' "$ZSHRC"
            sed -i '/^ZSH_THEME=/d' "$ZSHRC"
            sed -i '/^plugins=/d' "$ZSHRC"
        fi
        ok "Oh My Zsh を削除"
    else
        warn "Oh My Zsh が見つかりません"
    fi
fi

# ── オプション: fzf ───────────────────────────────────
ask "fzf を削除しますか?"
if [[ $REPLY =~ ^[Yy]$ ]]; then
    # ~/.fzf/install が生成するファイル (install.sh は --no-update-rc で実行するため rc ファイルは変更していない)
    FZF_GENERATED=("$HOME/.fzf.zsh" "$HOME/.fzf.bash")
    if [ -d "$HOME/.fzf" ]; then
        rm -rf "$HOME/.fzf"
        rm -f "${FZF_GENERATED[@]}"
        # .zshrc の fzf source 行を削除
        if [ -f "$ZSHRC" ]; then
            sed -i '/\.fzf\.zsh/d' "$ZSHRC"
        fi
        ok "fzf を削除"
    elif [ -f "${FZF_GENERATED[0]}" ] || [ -f "${FZF_GENERATED[1]}" ]; then
        # 本体は既にないが、生成ファイルだけ残っている場合
        rm -f "${FZF_GENERATED[@]}"
        ok "fzf の残りのファイルを削除 (~/.fzf.zsh, ~/.fzf.bash)"
    else
        warn "fzf が見つかりません"
    fi
fi

# ── オプション: zoxide ────────────────────────────────
ask "zoxide を削除しますか?"
if [[ $REPLY =~ ^[Yy]$ ]]; then
    if [ -f "$HOME/.local/bin/zoxide" ]; then
        rm "$HOME/.local/bin/zoxide"
        ok "zoxide を削除"
    else
        warn "zoxide が見つかりません"
    fi
fi

# ── オプション: bat・fd (dnf の環境で install.sh が GitHub から取得したもの) ──
# apt でインストールしたもの (/usr/bin の batcat・fdfind) は対象外。~/.local/bin にあるときだけ確認する
LOCAL_BIN="$HOME/.local/bin"
if [ -f "$LOCAL_BIN/bat" ] || [ -f "$LOCAL_BIN/fd" ] || [ -L "$LOCAL_BIN/batcat" ] || [ -L "$LOCAL_BIN/fdfind" ]; then
    ask "bat・fd を削除しますか? ($LOCAL_BIN)"
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        for pair in bat:batcat fd:fdfind; do
            name="${pair%%:*}"; deb_name="${pair##*:}"
            # Debian/Ubuntu での名前は、install.sh が作ったリンク (bat・fd を指す) のときだけ消す
            if [ -L "$LOCAL_BIN/$deb_name" ] && [ "$(readlink "$LOCAL_BIN/$deb_name")" = "$name" ]; then
                rm "$LOCAL_BIN/$deb_name"
            fi
            if [ -f "$LOCAL_BIN/$name" ]; then
                rm "$LOCAL_BIN/$name"
                ok "$name を削除"
            fi
        done
    fi
fi

# ── 完了メッセージ ────────────────────────────────────
echo ""
echo -e "${BOLD}╔══════════════════════════════════╗${NC}"
echo -e "${BOLD}║    アンインストール完了！         ║${NC}"
echo -e "${BOLD}╚══════════════════════════════════╝${NC}"
echo ""
echo "変更を反映するには:"
echo "  exec bash   または 新しいターミナルを開く"
echo ""
# install.sh が変更したデフォルトシェルは戻さない (元のシェルを記録していないため)
echo "デフォルトシェルは zsh のままです。戻す場合: chsh -s /bin/bash など"
echo ""
# バックアップを作ったとき (.zshrc があったとき) だけ案内する
# (.bak.* としているのは、setup.sh uninstall も .zshrc のバックアップを作るため)
if [ -n "${BACKUP:-}" ]; then
    echo "バックアップ: $ZSHRC.bak.* (不要なら削除してください)"
    echo ""
fi
