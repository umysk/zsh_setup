# Oh My Zsh! theme - partly inspired by https://github.com/ohmyzsh/ohmyzsh/blob/master/themes/robbyrussell.zsh-theme
__zsh_prompt() {
    local prompt_username
    if [ ! -z "${GITHUB_USER}" ]; then
        prompt_username="@${GITHUB_USER}"
    else
        prompt_username="%n"
    fi
    PROMPT="%{$fg[green]%}${prompt_username}@%m %(?:%{$reset_color%}%1{➜%} :%{$fg_bold[red]%}%1{➜%} )" # User@Host/exit code arrow
    PROMPT+='%{$fg_bold[blue]%}%(5~|%-1~/…/%3~|%4~)%{$reset_color%} ' # cwd
    PROMPT+='`\
        if [ "$(git config --get devcontainers-theme.hide-status 2>/dev/null)" != 1 ] && [ "$(git config --get codespaces-theme.hide-status 2>/dev/null)" != 1 ]; then \
            export BRANCH=$(git --no-optional-locks symbolic-ref --short HEAD 2>/dev/null || git --no-optional-locks rev-parse --short HEAD 2>/dev/null); \
            if [ "${BRANCH}" != "" ]; then \
                echo -n "%{$fg_bold[cyan]%}(%{$fg_bold[red]%}${BRANCH}" \
                && if [ "$(git config --get devcontainers-theme.show-dirty 2>/dev/null)" = 1 ] && \
                    git --no-optional-locks ls-files --error-unmatch -m --directory --no-empty-directory -o --exclude-standard ":/*" > /dev/null 2>&1; then \
                        echo -n " %{$fg_bold[yellow]%}%1{✗%}"; \
                fi \
                && echo -n "%{$fg_bold[cyan]%})%{$reset_color%} "; \
            fi; \
        fi`'
    PROMPT+='%{$fg[white]%}$ %{$reset_color%}'
    unset -f __zsh_prompt
}
__zsh_prompt

# 端末のタイトルを「ユーザー@ホスト: 実行中のコマンド」にする (xterm 系の端末: xterm, xterm-256color など)
if [[ "$TERM" == xterm* ]]; then
    # コマンドの実行前: 実行するコマンドを表示
    # printf の %s はコマンドの文字列をそのまま入れる (echo -e と違い \ を解釈しない)
    # 改行などの制御文字はタイトルを壊すので空白にする
    _devcon_title_preexec() {
        printf '\033]0;%s@%s: %s\007' "$USERNAME" "$HOST" "${1//[[:cntrl:]]/ }"
    }

    # プロンプトの表示前: シェルを表示
    _devcon_title_precmd() {
        printf '\033]0;%s@%s: %s\007' "$USERNAME" "$HOST" "$SHELL"
    }

    # hook だけで登録する ($HOST / $USERNAME は zsh が設定する。bash の $HOSTNAME は zsh では空)
    # (関数名を preexec / precmd にすると zsh が自動でも呼ぶため2回実行され、
    #  ほかで定義した preexec / precmd も上書きしてしまう)
    autoload -Uz add-zsh-hook
    add-zsh-hook preexec _devcon_title_preexec
    add-zsh-hook precmd _devcon_title_precmd
fi
