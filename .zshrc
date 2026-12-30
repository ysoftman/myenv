# zsh 프로파일링할때 사용
#zmodload zsh/zprof

# zellij 에서 SHELL 값으로 쉘을 시작한다.
# apple silicon(arm64) zsh 가 있다면 이걸 사용한다.
# 그리고 arm64 bin 들을 우선 사용하도록 한다.
if [ -x /opt/homebrew/bin/zsh ]; then
    export SHELL=/opt/homebrew/bin/zsh
    export PATH=/opt/homebrew/bin:"$PATH"
fi

# tmux, zellij, herdr 가 실행중인지 체크
if [ ! -z $TMUX ]; then
    multiplexer_already_started="tmux"
elif [ ! -z $ZELLIJ_SESSION_NAME ]; then
    multiplexer_already_started="zellij"
elif [ ! -z $HERDR_ENV ]; then
    multiplexer_already_started="herdr"
fi

os_name=$(uname -o | tr '[:upper:]' '[:lower:]')
# export: exec 되는 zellij server 가 상속해 zjstatus 명령(mac.kdl)에서 참조한다.
export myenv_path="$HOME/workspace/myenv"

if [ -z $multiplexer_already_started ] && [ -z $multiplexer_asked ]; then
    # 터미널 시작시 바로 tmux 전환하면 signal 6(abort) 되는 환경도 있어 물어본다.
    # t=tmux, z=zellij, n=실행 안 함. 빈 입력은 default(tmux).
    echo "start multiplexer? (t=tmux / z=zellij / h=herdr / n=no, default:zellij)"
    read answer
    case "$(echo $answer | tr '[:upper:]' '[:lower:]')" in
        t|tmux)  multiplexer="tmux" ;;
        ""|z|zellij)   multiplexer="zellij" ;;
        h|herdr)    multiplexer="herdr" ;;
        *)          multiplexer="" ;;
    esac

    if [ -n "$multiplexer" ]; then
        eval "type ${multiplexer}" > /dev/null
        if [[ $? == 0 ]]; then
            if [[ $multiplexer == "zellij" && $os_name == *"darwin"* ]]; then
                multiplexer_args="--layout $myenv_path/zellij/layouts/mac.kdl"
            fi
            # exec 로 현재 프로세스를 ${multiplexer} 프로세스로 대체(replace)한다.
            # 변수 사용시 변수에 포함된 공백이 문자열로 취급하기 때문에 eval 로 쉘 규칙대 수행하도록 해야 한다.
            eval "exec ${multiplexer} ${multiplexer_args}"
            # 또는 다음과 같이 배열 변수로 구분될 수 있도록 한다.
            # cmd=(zellij --layout $myenv_path/zellij/layouts/mac.kdl); exec ${cmd[@]}
        fi
    fi
    # 아래 atuin pty-proxy, iris 가 exec 로 .zshrc 를 처음부터 다시 읽을 때 또 묻지 않게 한다.
    export multiplexer_asked=1
fi

# pty: 소프트웨어가 흉내 낸 가상 터미널. zellij 패널, iris, atuin pty-proxy 는 각자 새 pty 를 만들고 그 안에 셸을 띄우므로 tty 번호가 달라진다.
# iris(추천 메뉴 표시)와 atuin pty-proxy(명령 출력 저장)는 현재 tty 가 자기가 만든 것이 아니면 아직 실행 전으로 보고 exec 로 자신을 띄운다.
# 둘을 그냥 같이 쓰면 상대가 만든 새 tty 를 보고 서로를 끝없이 다시 띄운다. (순서를 바꿔도 같다)
# 그래서 다음 순서로 한 번씩만 띄운다.
#   zellij 패널 tty -> atuin pty-proxy -> 새 tty -> iris -> 새 tty -> zsh
# $TTY 가 $IRIS_TTY 와 같으면 iris 안쪽 셸이므로, 이미 proxy 안(1)이거나 proxy 없음(-1)으로 알려 아래쪽 atuin init 이 proxy 를 다시 띄우지 않게 한다.
if command -v atuin >/dev/null 2>&1; then
    if [[ -n $IRIS_TTY && $TTY == $IRIS_TTY ]]; then
        __atuin_pty_proxy_owns_tty=${${ATUIN_PTY_PROXY_ACTIVE:+1}:--1}
    elif [[ $(atuin config get pty_proxy.enabled 2>/dev/null) == true ]]; then
        eval "$(atuin pty-proxy init zsh)"
    fi
fi

# iris 자동완성 사용하기
# 첫 실행 때 exec iris 로 .zshrc 를 처음부터 다시 읽으므로, 두 번 로딩되지 않게 multiplexer 블록 바로 다음에 둔다.
# iris 기본 키(tab, up, ctrl-r 등)는 zsh/fzf 키를 가리므로, ~/.config/iris/config.toml 에서 선택(ctrl-o), 위아래 이동(ctrl-k/ctrl-j)만 쓰고 나머지는 끈다. (iris 는 f1~f12 를 지원하지 않는다)
if command -v iris >/dev/null 2>&1; then
    eval "$(iris init zsh)"
    # 위젯(alt-t, ctrl-g ctrl-b 등)에서 띄운 fzf 는 셸과 같은 프로세스 그룹이라 iris 가 프롬프트 입력으로 보고 fzf 입력 중에도 메뉴를 띄운다.
    # fzf 실행 동안 iris 가 기준으로 삼는 셸 프로세스 그룹을 다른 값(1)으로 알려 실행 중으로 보게 하고, 끝나면 되돌린다. (--height 레이아웃 유지)
    if [ -n "$IRIS_FD" ]; then
        fzf() {
            print -u $IRIS_FD -N -r -- "IRIS_SHELL:zsh:1" 2>/dev/null
            command fzf "$@"
            local ret=$?
            print -u $IRIS_FD -N -r -- "IRIS_SHELL:zsh:$$" 2>/dev/null
            return $ret
        }
        # atuin 검색 화면도 같은 이유로 iris 가 커서 위치 응답(ESC[6n 의 답)을 가로채 "cursor position could not be read" 오류로 닫힌다.
        # 화면을 띄우는 호출(search -i, threads)만 감싸고, 히스토리 기록 등 나머지는 그대로 실행한다.
        if command -v atuin >/dev/null 2>&1; then
            atuin() {
                if [[ $1 != threads && ( $1 != search || ${@[-1]} != -i ) ]]; then
                    command atuin "$@"
                    return
                fi
                print -u $IRIS_FD -N -r -- "IRIS_SHELL:zsh:1" 2>/dev/null
                command atuin "$@"
                local ret=$?
                print -u $IRIS_FD -N -r -- "IRIS_SHELL:zsh:$$" 2>/dev/null
                return $ret
            }
        fi
        # tab 완성 목록도 iris 메뉴와 같은 자리에 그려지므로, 완성 전에 메뉴를 지우고(20ms 대기) 끝날 때까지 그리지 않게 한다.
        # 버퍼가 그대로면 목록이 떠 있는 상태라 줄 내용만 맞춰 두고, 바뀌었으면 iris 메뉴를 다시 띄운다.
        zmodload zsh/zselect
        iris-expand-or-complete() {
            local before=$BUFFER
            print -u $IRIS_FD -N -r -- "IRIS_CMD_START" "IRIS_SHELL:zsh:1" 2>/dev/null
            zselect -t 2
            {
                zle expand-or-complete
            } always {
                if [[ "$BUFFER" == "$before" ]]; then
                    _iris_send_lbuffer
                else
                    print -u $IRIS_FD -N -r -- "IRIS_CMD_START" 2>/dev/null
                fi
                print -u $IRIS_FD -N -r -- "IRIS_SHELL:zsh:$$" 2>/dev/null
            }
        }
        zle -N iris-expand-or-complete
        fzf_default_completion=iris-expand-or-complete
        # atuin pty-proxy 는 안에서 실행 중인 프로세스 이름을 터미널 제목으로 내보내는데, 그 프로세스가 항상 iris 라 zellij 제목이 iris 로 고정된다.
        # 그래서 iris 안쪽 셸이 제목을 직접 내보낸다. (프롬프트: 현재 디렉터리 이름, 명령 실행 중: 명령 이름)
        # 명령 앞의 변수 지정(FOO=bar cmd)은 값이 제목에 노출되지 않게 뺀다.
        _title_precmd() { print -Pn '\e]0;%1~\a' }
        _title_preexec() {
            local -a words=(${(z)1})
            words=(${words:#*=*})
            print -rn -- $'\e]0;'"${${words[1]:t}:-zsh}"$'\a'
        }
        add-zsh-hook precmd _title_precmd
        add-zsh-hook preexec _title_preexec
        # 첫 프롬프트가 뜰 때까지(약 3초) iris 로 보이지 않게, 나머지 로딩 전에 한 번 먼저 내보낸다.
        _title_precmd
    fi
fi

# zsh main 키맵을 emacs 로 고정한다.
#
# zsh 의 자동 키맵 결정 규칙 (셸 시작 시 단 1회):
#   1) $VISUAL 에 "vi" 포함 → viins(vi insert mode)
#   2) 아니면 $EDITOR 에 "vi" 포함 → viins(vi insert mode)
#   3) 둘 다 아님 → emacs
#   ※ 부분 문자열 매칭 → "vim", "nvim", "view" 모두 vi 로 잡힘.
#   ※ 한 번 잡히면 .zshrc 에서 EDITOR 를 바꿔도 키맵은 안 바뀜. bindkey -e/-v 로만 변경 가능.
#
# 사용자 환경은 myenv.sh 가 EDITOR=nvim 을 export 하므로,
# - WezTerm 직접: zsh 시작 시점에 EDITOR 미존재 → emacs
# - WezTerm → tmux: 안쪽 zsh 가 EDITOR=nvim 상속 상태로 시작 → viins(vi insert mode) → ^[f 가 word-jump 안 됨
# 두 환경을 일치시키기 위해 myenv.sh 소스 전에 emacs 키맵을 강제한다.
# (myenv.sh 의 bindkey '^[t' 등 커스텀 매핑도 emacs 키맵에 들어가야 하므로 위치 중요)
bindkey -e

[ -f ${myenv_path}/myenv.sh ] && source ${myenv_path}/myenv.sh
[ -f ~/workspace/bill-ysoftman/env.sh ] && source ~/workspace/bill-ysoftman/env.sh

### Added by Zplugin's installer
#source '/Users/ysoftman/.zplugin/bin/zplugin.zsh'
#autoload -Uz _zplugin
#(( ${+_comps} )) && _comps[zplugin]=_zplugin
### End of Zplugin's installer chunk

[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
command -v atuin >/dev/null 2>&1 && eval "$(atuin init zsh)"

# fzf 등의 화면이 계속 갱신되어 사라지는 문제가 있어 사용하지 않음
# 1초마다 프롬프트 리셋하여, 프롬프트내의 현재시간을 업데이트한다.
# TMOUT=1
# TRAPALRM() { zle reset-prompt }

# nvm -> mise 로 대체
# export NVM_DIR="$HOME/.config/nvm"
# nmv.sh 로딩 속도가 느려서 사용하지 않기로 함
# https://github.com/nvm-sh/nvm/issues/2724
#[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"  # This loads nvm
# --no-use 를 옵션을 사용해 로딩하면 nvm 명령은 사용할 수 있지만 새로운 쉘 시작시 항상 system node 가 되어
# 특정 node 버전이 필요한 경우 nvm use v{버전} 으로 변경해야 하는 수고가 있다.
# [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh" --no-use
# [ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
# mise
[ -f ~/.local/bin/mise ] && eval "$(~/.local/bin/mise activate zsh)"
[ -f /opt/homebrew/bin/mise ] && eval "$(/opt/homebrew/bin/mise activate zsh)"

# --alias : prints alias for current shell, fuck() 함수 내용 출력
# eval $(thefuck --alias)

# deno
if [ -d "${HOME}/.deno" ]; then
    export DENO_INSTALL="${HOME}/.deno"
    export PATH="$DENO_INSTALL/bin:$PATH"
fi

# bun completions
[ -s "/Users/ysoftman/.bun/_bun" ] && source "/Users/ysoftman/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# The next line updates PATH for the Google Cloud SDK.
if [ -f '/Users/ysoftman/workspace/google-cloud-sdk/path.zsh.inc' ]; then . '/Users/ysoftman/workspace/google-cloud-sdk/path.zsh.inc'; fi
if [ -x "$(command -v brew)" ] && [ -f "$(brew --prefix)/share/google-cloud-sdk/path.zsh.inc" ]; then source "$(brew --prefix)/share/google-cloud-sdk/path.zsh.inc"; fi

# The next line enables shell command completion for gcloud.
if [ -f '/Users/ysoftman/workspace/google-cloud-sdk/completion.zsh.inc' ]; then . '/Users/ysoftman/workspace/google-cloud-sdk/completion.zsh.inc'; fi
if [ -x "$(command -v brew)" ] && [ -f "$(brew --prefix)/share/google-cloud-sdk/completion.zsh.inc" ]; then source "$(brew --prefix)/share/google-cloud-sdk/completion.zsh.inc"; fi

test -e "${HOME}/.iterm2_shell_integration.zsh" && source "${HOME}/.iterm2_shell_integration.zsh"

# zsh 프로파일링할때 사용
#zprof


# ego lite 프로세스가 뜰떄 .zshrc 파일에 아래 경로가 없으면 추가한다.
export PATH="$HOME/.local/bin:$PATH"


# Added by Kiri: its docker and kiri commands (kiri setup --uninstall removes this)
case ":$PATH:" in *":$HOME/.kiri/bin:"*) ;; *) export PATH="$PATH:$HOME/.kiri/bin" ;; esac

