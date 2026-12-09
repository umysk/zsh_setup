#!/usr/bin/env bash
# replace_gitlab_url.sh: ファイル中の GitLab の URL を、目印 (example) と環境の URL の間で置換する
#
# 使い方は REPLACE_GITLAB_URL.md を参照 (-h / --help でも表示)
set -euo pipefail

# ── 環境の URL (引数で指定しなかった場合に使う) ─────────────
# 実際の GitLab のホスト名と、リポジトリ (scripts・zsh_setup・devcontainer) があるグループまでを書く
# (サブグループにあるときは <グループ>/<サブグループ> と続けて書く。例: https://gitlab.mycompany.com/team/sub)
# GitLab のサーバーの URL (gitlab_access_token の GITLAB_URL) は、REAL_HTTPS のホストまでを使う
# よく使う環境は、このファイルをリポジトリの外にコピーして、ここに値を書いて使う
# (値を書いたファイルはリポジトリに入れないこと。本物の URL が公開されてしまう)
REAL_HTTPS=""    # 形: https://<ホスト名>/<グループ>               例: https://gitlab.mycompany.com/team
REAL_SSH=""      # 形: ssh://git@<ホスト名>:<ポート>/<グループ>    例: ssh://git@gitlab.mycompany.com:2022/team

# ── 目印の URL (リポジトリの公開用 (example) 版に書かれている値。変更しない) ──
EXAMPLE_HTTPS="https://gitlab.example.com/mygroup"
EXAMPLE_SSH="ssh://git@gitlab.example.com:2222/mygroup"
EXAMPLE_SERVER="https://gitlab.example.com"   # サーバーの URL (GITLAB_URL)

# 置換しないファイル (名前で判定。置換スクリプト自身と説明は目印の値をそのまま含むため)
SKIP_NAMES=("replace_gitlab_url.sh" "REPLACE_GITLAB_URL.md")

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"

show_usage() {
    cat << EOF
Usage: $SCRIPT_NAME [options] [dir...]

ファイル中の GitLab の URL を置換します。
  既定        : 目印 (example) → 環境の URL   (別の GitLab 用を作る)
  --to-example: 環境の URL → 目印 (example)   (公開用を作る)
置換するのは、グループの URL (HTTPS・SSH) と、サーバーの URL (gitlab_access_token の GITLAB_URL) です。

dir を省略すると、このスクリプトがあるディレクトリ以下を置換します:
  $SCRIPT_DIR
(.git の中・バイナリファイル・${SKIP_NAMES[*]} は置換しません)

Options:
  --to-example   環境の URL を目印 (example) に戻す
  --https URL    環境の HTTPS のグループ URL
                   形: https://<ホスト名>/<グループ>              例: https://gitlab.mycompany.com/team
  --ssh URL      環境の SSH のグループ URL
                   形: ssh://git@<ホスト名>:<ポート>/<グループ>   例: ssh://git@gitlab.mycompany.com:2022/team
                 (実際のホスト名を書く。サブグループは <グループ>/<サブグループ> と続けて書く。
                  サーバーの URL は --https のホストまでを使う)
  -n, --dry-run  置換する箇所を表示するだけで、書き換えない
  --yes          確認せずに置換する
  -h, --help     この使い方を表示する

--https / --ssh を省略した場合は、スクリプト上部の設定を使います:
  REAL_HTTPS = ${REAL_HTTPS:-(未設定)}
  REAL_SSH   = ${REAL_SSH:-(未設定)}
目印 (example):
  HTTPS    = $EXAMPLE_HTTPS
  SSH      = $EXAMPLE_SSH
  サーバー = $EXAMPLE_SERVER

終了コード: 0 = 完了 (中止を含む) / 1 = 引数などのエラー / 2 = 置換後も置換元のホスト名が残っている等の警告あり
EOF
}

die() { echo "Error: $*" >&2; echo "(使い方: $SCRIPT_NAME --help)" >&2; exit 1; }

# ── 引数の解析 (何かを変更する前にすべて確認する) ──
TO_EXAMPLE=false
DRY_RUN=false
ASSUME_YES=false
ARG_HTTPS=""
ARG_SSH=""
DIRS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --to-example) TO_EXAMPLE=true ;;
        --https)      [ $# -ge 2 ] || die "--https には URL が必要です"; ARG_HTTPS="$2"; shift ;;
        --ssh)        [ $# -ge 2 ] || die "--ssh には URL が必要です"; ARG_SSH="$2"; shift ;;
        -n|--dry-run) DRY_RUN=true ;;
        --yes)        ASSUME_YES=true ;;
        -h|--help)    show_usage; exit 0 ;;
        --)           shift; DIRS+=("$@"); break ;;
        -*)           die "不明なオプション: $1" ;;
        *)            DIRS+=("$1") ;;
    esac
    shift
done

HTTPS="${ARG_HTTPS:-$REAL_HTTPS}"
SSH="${ARG_SSH:-$REAL_SSH}"
# 末尾の / は取り除く (https://host/group/ と https://host/group を同じに扱う)
HTTPS="${HTTPS%/}"
SSH="${SSH%/}"

FORM_HTTPS="https://<ホスト名>/<グループ>  例: https://gitlab.mycompany.com/team"
FORM_SSH="ssh://git@<ホスト名>:<ポート>/<グループ>  例: ssh://git@gitlab.mycompany.com:2022/team"
[ -n "$HTTPS" ] || die "環境の HTTPS の URL がありません (--https で指定するか、スクリプト上部の REAL_HTTPS に書いてください。形: $FORM_HTTPS)"
[ -n "$SSH" ]   || die "環境の SSH の URL がありません (--ssh で指定するか、スクリプト上部の REAL_SSH に書いてください。形: $FORM_SSH)"
# 空白・制御文字を含まない https://ホスト/グループ[/サブグループ...], ssh://ホスト/グループ[/サブグループ...] の形だけ受け付ける
SEG='[^/[:space:][:cntrl:]]+'   # URL の / で区切られた 1 つ分 (空は不可)
[[ "$HTTPS" =~ ^https://$SEG(/$SEG)+$ ]] \
    || die "HTTPS の URL の形が正しくありません: $HTTPS (形: $FORM_HTTPS。ホスト名だけでなく、リポジトリがあるグループまで書いてください。サーバーの URL (GITLAB_URL) は、ここからホストまでを使います)"
[[ "$SSH" =~ ^ssh://$SEG(/$SEG)+$ ]] \
    || die "SSH の URL の形が正しくありません: $SSH (形: $FORM_SSH。リポジトリがあるグループまで書いてください。git@host:group の形は使えません)"

# URL からホスト名だけを取り出す (ssh://git@host:2022/x → host)
url_host() { local h="${1#*://}"; h="${h%%/*}"; h="${h##*@}"; echo "${h%%:*}"; }
# 目印と同じホスト名では、置換しても意味がない (大文字・小文字は区別しない)
for h in "$(url_host "$HTTPS")" "$(url_host "$SSH")"; do
    for e in "$(url_host "$EXAMPLE_HTTPS")" "$(url_host "$EXAMPLE_SSH")"; do
        [ "${h,,}" != "${e,,}" ] \
            || die "環境の URL のホスト名が、目印 (example) のホスト名 ($e) と同じです。実際の GitLab のホスト名を書いてください (形: $FORM_HTTPS)"
    done
done
# サーバーの URL (GITLAB_URL) は、HTTPS の URL のホスト (とポート) まで (https://host/team/sub → https://host)
rest="${HTTPS#https://}"
SERVER="https://${rest%%/*}"

[ ${#DIRS[@]} -gt 0 ] || DIRS=("$SCRIPT_DIR")
for d in "${DIRS[@]}"; do
    [ -d "$d" ] || die "ディレクトリではありません: $d"
done

# 置換の向き
# 順番が大事: 先にグループの URL (HTTPS・SSH) を置換し、残った https://ホスト をサーバーの URL として置換する
# (sed は -e を書いた順に行ごとに適用する。…/mygroup/scripts はグループの URL として置換される)
if [ "$TO_EXAMPLE" = true ]; then
    FROM=("$HTTPS" "$SSH" "$SERVER");                         TO=("$EXAMPLE_HTTPS" "$EXAMPLE_SSH" "$EXAMPLE_SERVER")
else
    FROM=("$EXAMPLE_HTTPS" "$EXAMPLE_SSH" "$EXAMPLE_SERVER"); TO=("$HTTPS" "$SSH" "$SERVER")
fi

# 置換元のホスト名 (サーバーの URL のホストは HTTPS と同じ)
FROM_HOSTS=("$(url_host "${FROM[0]}")")
[ "$(url_host "${FROM[1]}")" = "${FROM_HOSTS[0]}" ] || FROM_HOSTS+=("$(url_host "${FROM[1]}")")
# URL から最上位のグループ名を取り出す (ssh://git@host:2022/team/sub → team)
# (サブグループのパス team/sub も、単語として team を含むため、これで見つかる)
url_group() { local p="${1#*://}"; p="${p#*/}"; echo "${p%%/*}"; }
FROM_GROUPS=("$(url_group "${FROM[0]}")")
[ "$(url_group "${FROM[1]}")" = "${FROM_GROUPS[0]}" ] || FROM_GROUPS+=("$(url_group "${FROM[1]}")")

# 正規表現 (ERE) の特殊文字をエスケープ / sed の置換文字列の特殊文字をエスケープ
ere_escape() { printf '%s' "$1" | sed 's/[][\.*^$?+(){}|]/\\&/g'; }
rep_escape() { printf '%s' "$1" | sed 's/[\&]/\\&/g'; }
# URL の直後が URL の続きの文字なら一致させない (…/mygroup が …/mygroup2 に一致しないように)
TAIL='([^A-Za-z0-9._~-]|$)'
D=$'\001'   # sed の区切り文字 (URL に含まれない制御文字)
PAT_E=(); SED_ARGS=()
for i in "${!FROM[@]}"; do
    PAT_E+=(-e "$(ere_escape "${FROM[$i]}")$TAIL")
    SED_ARGS+=(-e "s${D}$(ere_escape "${FROM[$i]}")${TAIL}${D}$(rep_escape "${TO[$i]}")\\1${D}g")
done

# 対象ファイル一覧 (.git は除外、通常ファイルのみ。シンボリックリンクは辿らない)
list_files() {
    local skip=() n
    for n in "${SKIP_NAMES[@]}"; do skip+=(! -name "$n"); done
    find "$1" -name .git -prune -o -type f "${skip[@]}" -print0
}

# ── 置換する箇所を調べる ──
echo "置換の向き:"
echo "  HTTPS   : ${FROM[0]}  →  ${TO[0]}"
echo "  SSH     : ${FROM[1]}  →  ${TO[1]}"
echo "  サーバー: ${FROM[2]}  →  ${TO[2]}"
echo ""

CHANGED=()     # 置換するファイル
WARN=0
total=0
for d in "${DIRS[@]}"; do
    echo "対象: $d"
    while IFS= read -r -d '' f; do
        # -I: バイナリファイルは対象外
        grep -qIE "${PAT_E[@]}" -- "$f" 2>/dev/null || continue
        c=$(grep -oIE "${PAT_E[@]}" -- "$f" | wc -l)
        echo "  $c 件: ${f#"$d"/}"
        CHANGED+=("$f")
        total=$((total + c))
    done < <(list_files "$d")
done
echo ""
echo "合計: ${#CHANGED[@]} ファイル / $total 件"

# 置換後に、置換元のホスト名・グループ名が残る箇所 (URL 以外の書き方・コメントの例など) を調べる
# (書き換えずに sed の出力で確認。グループ名は単語として一致するものだけ)
HOST_E=("${FROM_HOSTS[@]/#/-e}")
GROUP_E=("${FROM_GROUPS[@]/#/-e}")
echo ""
leftover=0
for d in "${DIRS[@]}"; do
    while IFS= read -r -d '' f; do
        grep -qIF "${HOST_E[@]}" -- "$f" 2>/dev/null || grep -qIwF "${GROUP_E[@]}" -- "$f" 2>/dev/null || continue
        while IFS= read -r line; do
            [ $leftover -eq 0 ] && echo "Warning: 置換後も置換元のホスト名・グループ名 (${FROM_HOSTS[*]} ${FROM_GROUPS[*]}) が残ります:" >&2
            echo "  ${f#"$d"/}:$line" >&2
            leftover=$((leftover + 1))
        done < <({ sed -E "${SED_ARGS[@]}" -- "$f" | grep -nF "${HOST_E[@]}"
                   sed -E "${SED_ARGS[@]}" -- "$f" | grep -nwF "${GROUP_E[@]}"; } | sort -t: -k1,1n -u || true)
    done < <(list_files "$d")
done
[ $leftover -eq 0 ] || WARN=1

# 公開用を作る場合は、git の履歴に環境のホスト名が残っていないかも調べる
if [ "$TO_EXAMPLE" = true ]; then
    for d in "${DIRS[@]}"; do
        git -C "$d" rev-parse --git-dir >/dev/null 2>&1 || continue
        for h in "${FROM_HOSTS[@]}"; do
            n=$(git -C "$d" log --all --oneline -S"$h" 2>/dev/null | wc -l)
            if [ "$n" -gt 0 ]; then
                echo "Warning: $d の git の履歴に '$h' を含むコミットが $n 件あります。" >&2
                echo "  このリポジトリをそのまま push すると、履歴から見えてしまいます (履歴を持ち込まない新しいリポジトリに入れてください)" >&2
                WARN=1
            fi
        done
    done
fi

if [ ${#CHANGED[@]} -eq 0 ]; then
    echo "置換する箇所はありません"
    exit $((WARN * 2))
fi
if [ "$DRY_RUN" = true ]; then
    echo "(-n のため書き換えていません)"
    exit $((WARN * 2))
fi

if [ "$ASSUME_YES" != true ]; then
    echo ""
    reply=""
    read -r -p "上記のファイルを置換しますか? [y/N] " reply || true
    if [[ ! "$reply" =~ ^[Yy]$ ]]; then
        echo "中止しました (何も変更していません)"
        exit 0
    fi
fi

# 途中で失敗して一部だけ置換された状態にならないよう、先に全ファイルが書き込めるか確認する
for f in "${CHANGED[@]}"; do
    [ -w "$f" ] && [ -w "$(dirname "$f")" ] || die "書き込めないため中止しました (何も変更していません): $f"
done
for f in "${CHANGED[@]}"; do
    sed -i -E "${SED_ARGS[@]}" -- "$f"
done
echo "置換しました: ${#CHANGED[@]} ファイル / $total 件"
exit $((WARN * 2))
