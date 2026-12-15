#!/bin/bash
# https://github.com/koalaman/shellcheck/wiki/directive#supported-directives
# https://www.shellcheck.net/wiki/
# shellcheck disable=SC1091
# shellcheck disable=SC1090
# shellcheck disable=SC2139
# shellcheck disable=SC2045
# shellcheck disable=SC2207

os_name=$(uname -o | tr '[:upper:]' '[:lower:]')
os_name_kernel_release=$(uname -r | awk '{print tolower($0)}')
declare -x myenv_path
declare current_shell="bash"
# if [[ $(ps -p $$ -o command | sed -e 1d) == *"bash"* ]]; 속도를 높이기 위해 매번 ps 실행을 피하자.
if [[ -n $ZSH_VERSION ]]; then
    current_shell="zsh"
    myenv_path=$(dirname "$0")
elif [[ -n $BASH_VERSION ]]; then
    shopt -s expand_aliases
    myenv_path=$(readlink -f "${BASH_SOURCE[0]}")
    myenv_path=${myenv_path%/*}
fi

function tidy_path {
    local temp_path=""
    for p in $(echo "$PATH" | tr : '\n' | uniq); do
        if [[ $p == '/opt/homebrew/bin' ]]; then
            continue
        elif [[ $p == '/usr/local/bin' ]]; then
            continue
        elif [[ $p == "${HOME}/.cargo/bin" ]]; then
            continue
        elif [[ $p == "${HOME}/.local/bin" ]]; then
            continue
        elif [[ $p == "${GOPATH}" ]]; then
            continue
        fi
        if [[ $temp_path == '' ]]; then
            temp_path=$p
            continue
        fi
        temp_path=$temp_path:$p
    done
    # bash, zsh 등에서 git-subcommand 를 현재 디렉토리에서 실행하기 위해
    # PATH 환경변수 처음이나 마지막에 구분자(:)가 있거나
    # PATH 중간에 :: 부분이 있어야 한다.
    # ./a.sh 대신 a.sh 실행 가능해야 한다.
    # 우선 실행되도록 할 것들의 경로를 먼저 설정한다.
    export PATH=$HOME/.cargo/bin:$HOME/.local/bin:$GOPATH/bin:/opt/homebrew/bin:/opt/homebrew/opt/curl/bin:/usr/local/go/bin:/usr/local/bin::$temp_path
}

function set_path_and_vars {
    # /etc/profile -> /usr/libexec/path_helper -> /etc/paths 까지 설정 확인시
    #echo $PATH | tr ':' '\n'
    export PATH=$myenv_path:$PATH
    echo "myenv_path=$myenv_path"

    export XDG_CONFIG_HOME="$HOME/.config"
    if [[ -z "$BROWSER" && "$OSTYPE" == darwin* ]]; then
        export BROWSER='open'
    fi
    export LESS='-g -i -M -R -S -w -X -z-4'
    export PAGER='less'
    export KUBE_EDITOR=nvim
    export EDITOR=nvim
    export VISUAL=nvim
    export ANSIBLE_NOCOWS=1 # disable cowsay message when using ansible
    # matplotlib on wsl
    export DISPLAY=localhost:0.0

    # 수동 nvim 설치경로
    export PATH=$HOME/nvim-linux64/bin:$PATH
    export PATH=$HOME/nvim-linux-x86_64/bin:$PATH

    # 수동 golang 설치경로
    export PATH=$HOME/go/bin:$PATH
    export GOPATH=$HOME/workspace/gopath
    if [[ $current_shell == "zsh" ]]; then
        export HISTFILE=~/.zsh_history
        export HISTSIZE=1000 # 메모리에 저장할 최대 명령어 수
        export SAVEHIST=1000 # 디스크에 저장할 최대 명령어 수

        # 중복 명령어 저장 방지
        setopt HIST_IGNORE_DUPS
        setopt HIST_EXPIRE_DUPS_FIRST

        # 새로운 명령어를 이전 명령어와 비교하여 중복 없이 기록
        setopt SHARE_HISTORY # 여러 터미널에서 히스토리 공유
        # setopt APPEND_HISTORY     # (기본) zsh 종료시 HISTFILE 에 추가
        setopt INC_APPEND_HISTORY # 명령어 실행시마다 HISTFILE 에 추가
    elif [[ $current_shell == "bash" ]]; then
        export HISTFILE=~/.bash_history
        export HISTSIZE=1000
        export HISTFILESIZE=1000

        # 중복 명령어를 히스토리에서 제외
        export HISTCONTROL=ignoreboth

        # 히스토리를 덮어쓰지 않고 추가
        shopt -s histappend
    fi

    # vim 등 터미널 메시지를 영어로 보기 위해서
    export LANG="en_US.UTF-8"
    export LC_ALL="en_US.UTF-8"
    # export LANG="ko_KR.UTF-8"
    # export LC_ALL="ko_KR.UTF-8"

    if [[ $TERM == *"alacritty"* ]]; then
        #"TERM=alacritty 에서는 마우스로 커서 이동이 안됨, 해결된것 같아 삭제
        #export TERM=xterm-256color
        # musikcube 등 실행시 terminfo 필요
        if [[ $os_name == *"darwin"* ]]; then
            export TERMINFO=/opt/homebrew/opt/ncurses/share/terminfo
        fi
    fi

    if [[ $os_name == *"darwin"* ]]; then
        export LSCOLORS='GxFxCxDxBxegedabagaced'
        export CLICOLOR=1
        if [[ $MACHTYPE == *"arm"* ]]; then
            export PATH="/opt/homebrew/opt/make/libexec/gnubin:$PATH"
            export PATH="/opt/homebrew/opt/llvm/bin:$PATH"
        fi
    elif [[ $os_name == *"linux"* ]]; then
        export LS_COLORS='no=00:fi=00:di=00;36:ln=00;36:pi=40;33:so=00;35:bd=40;33;01:cd=40;33;01:or=01;05;37;41:ow=01;36;40:*.sh=00;32'
    elif [[ $os_name == *"android"* ]]; then
        export LS_COLORS='no=00:fi=00:di=00;36:ln=00;36:pi=40;33:so=00;35:bd=40;33;01:cd=40;33;01:or=01;05;37;41:ow=01;36;40:*.sh=00;32'
    fi

    # WSL(Windows Subsystem for Linux)
    if [[ $os_name_kernel_release == *"wsl"* ]]; then
        if ! wslvar userprofile >/dev/null 2>&1; then
            # wslvar reg.exe 등의 에러 발생시 업데이트
            echo "need to install wslu(Windows Subsystem for Linux Utilities) for wslvar(reg.exe...)"

            local os_id
            os_id=$(cat /etc/os-release | grep -E '^ID=' | sed 's/ID=//')
            if [[ $os_id == "debian" ]]; then
                sudo apt update
                sudo apt install -y git make
                git clone --depth 1 --branch v4.1.3 https://github.com/wslutilities/wslu.git
                cd wslu
                make
                sudo make install
                cd ..
                rm -rf wslu
            elif [[ $os_id == "ubuntu" ]]; then
                sudo apt update
                sudo apt install -y wslu
            fi
        fi
        # wsl.conf appendWindowsPath=false 인경우 vscode 경로 추가 필요
        # export PATH=$PATH:"/mnt/c/Program Files/Microsoft VS Code/bin:"
        username=$(wslvar userprofile | tr '\\' ' ' | awk '{print $NF}')
        export PATH=$PATH:"/mnt/c/Users/${username}/AppData/Local/Programs/Microsoft VS Code/bin"
        # 윈도우 netstat.exe 사용해야 실제 네트워크 상태를 알 수 있다.
        alias netstat='/mnt/c/Windows/System32/netstat.exe'
        # clip.exe 는 neovim 클립보드 연동이 안 돼 win32yank.exe(복사/붙여넣기, --crlf 변환, neovim 자동 감지)로 대체
        # alias pbcopy='/mnt/c/Windows/System32/clip.exe'
        if ! command -v win32yank.exe >/dev/null 2>&1; then
            echo "install win32yank.exe to $HOME/.local/bin"
            curl -sL https://github.com/equalsraf/win32yank/releases/latest/download/win32yank-x64.zip -o /tmp/win32yank.zip
            unzip -o -q /tmp/win32yank.zip win32yank.exe -d $HOME/.local/bin && chmod +x $HOME/.local/bin/win32yank.exe
        fi
        alias pbcopy='win32yank.exe -i --crlf'
        alias pbpaste='win32yank.exe -o --lf'
        # wsl+terminal 앱에서 less(git diff, man ls...)페이지 처음/끝에서 더 이동시 beep 발생 방지를 위해 기존 옵션에 -R -Q 을 추가해야 한다.
        export LESS="$LESS -R -Q"
    fi
    tidy_path
    set_alias
}

function launch_neovide {
    if ! command -v neovide >/dev/null 2>&1; then
        echo "can't find neovide, run nvim" "$@"
        nvim "$@"
        return
    fi
    echo "launch(and disown) neovide" "$@"
    neovide "$@" &
    disown
}

# cowsay 종류 계속 보이기
function infinite_cowsay {
    for (( ; ; )); do for i in $(cowsay -l); do
        echo $i
        cowsay -f $i "$(fortune)" | lolcat
        sleep 0.2
    done; done
}

function set_alias {
    if [[ $os_name == *"android"* ]]; then
        unalias ls 2>/dev/null
    fi
    # replacement for ls
    alias ll='ls -ahl'
    if [[ $os_name == *"darwin"* ]]; then
        alias ll='ls -ahlG'
        alias sn='pmset displaysleepnow'
        # scope-tui (Galaxy Buds2 Pro 용)
        # Background Music 가상 장치는 실제 출력 장치의 샘플레이트를 따라간다.
        # Buds2 Pro(블루투스 A2DP)는 44100Hz 라 scope-tui 기본값(48000)으로 열면
        # StreamConfigNotSupported 에러가 나서 -r 44100 을 지정한다. 모니터/스피커 출력시엔 기본(48000)
        alias scope-tui-buds2pro='scope-tui -r 44100 audio "Background Music"'
    fi
    if which colorls >/dev/null 2>&1; then
        alias ll='colorls -ahl'
    fi
    if which eza >/dev/null 2>&1; then
        alias ll='eza -ahl'
    fi
    if which lsd >/dev/null 2>&1; then
        alias ll='lsd -ahl'
    fi
    # Phase foo | less -R 와 같이 ansi color 유지해서 파이프라인으로 보낼때
    # redirection, pipe 등에서 컬러 값이 포함돼 에러가 발생해서 사용하지 않음.
    # -p, --pretty (--color=always --heading --line-number)
    # --color=auto (default), redirection, pip --> suppress color
    #if type rg > /dev/null 2>&1; then
    #    alias rg='rg -p'
    #fi

    # zsh 에서 rsync='noglob rsync' 등 glob(*)을 사용 못하게 alias 하고 있어 해제한다.
    unalias bower 2>/dev/null
    unalias fc 2>/dev/null
    unalias find 2>/dev/null
    unalias ftp 2>/dev/null
    unalias globurl 2>/dev/null
    unalias history 2>/dev/null
    unalias locate 2>/dev/null
    unalias rake 2>/dev/null
    unalias rsync 2>/dev/null
    unalias scp 2>/dev/null
    unalias sftp 2>/dev/null

    alias vi='vim'
    alias nv='launch_neovide'
    alias vimlastfile='vim `(ls -1tr | tail -1)`'
    alias nvimdiff="nvim -d"
    alias gopath="cd $GOPATH"
    alias myenv="cd ${myenv_path}"
    alias work="cd ${HOME}/workspace"
    alias testcode="cd ${HOME}/workspace/test_code"
    alias tig='tig --all'
    # gh command - 깃헙 호스트별 최초 로그인 필요(gh auth login)
    alias ghauthstatus='gh auth status'
    alias ghissueme='gh issue list --assignee @me'
    alias ghissueview='gh issue view' # 뒤에 이슈번호 아규먼트 명시
    alias k='kubectl'
    alias duf="duf -theme dark"
    alias shfmt='shfmt -i 4 -ci'
    # ssh 원격 접속시 clear 실행하면 'alacritty': unknown terminal type. 메시지 발생 방지
    alias ssh='TERM=xterm-256color ssh'

    # apple silicon(arm64)용으로 zsh 실행
    alias arm_zsh='arch -arm64 /bin/zsh'
    alias x86_zsh='arch -x86_64 /bin/zsh'
    alias arm_brew='arch -x86_64 /opt/homebrew/bin/brew'
    alias x86_brew='arch -x86_64 /usr/local/bin/brew'

    # zellij layout 띄우기
    # alias는 텍스트를 그대로 다른 텍스트로 바꾸는 것이기 때문에, == (-z -eq 등은 된다.) 등의 조건부 로직을 alias 자체에 직접 포함시키면
    # 쉘이 이를 올바르게 해석하고 구문 강조를 적용하는 데 어려움을 있어 syntax-highlighting 등이 되지 않는다.
    # 제어문이 필요하면 function 으로 구현해서 사용하는게 좋다.
    # alias zellij0='if [[ $os_name == *"darwin"* ]]; then zellij --layout ${myenv_path}/zellij/layouts/mac.kdl; else zellij; fi'
    alias zellijmac='zellij --layout ${myenv_path}/zellij/layouts/mac.kdl'
    alias zellij1='zellij --layout ${myenv_path}/zellij/layouts/layout1.kdl'
    alias zellij2='zellij --layout ${myenv_path}/zellij/layouts/layout2.kdl'
    # 현재 zellij layout 저장
    alias zellij_dump='zellij setup --dump-layout default >! ${myenv_path}/zellij/layouts/current.kdl'

    # 모델이 너무 커서 M1 MAX 32G RAM 100% 사용(스왑 발생으로 CPU 100% 로 느려서 사용하기 힘들다.)
    # alias mlxserver='mlx_lm.server --port 8080 --model lmstudio-community/Qwen3-Coder-30B-A3B-Instruct-MLX-4bit'
    # tool_call(LLM 은 텍스트만 생성, 파일을 쓰거나 명령을 실행하는 건 못 하는데 그 간극을 메우는 약속)지원 안된다.
    # alias mlxserver='mlx_lm.server --port 8080 --model lmstudio-community/Qwen2.5-Coder-7B-Instruct-MLX-4bit'
    # alias mlxserver='mlx_lm.server --port 8080 --model mlx-community/Qwen3-8B-4bit'
    alias mlxserver='mlx_lm.server --port 8080 --model Qwen/Qwen2.5-Coder-7B'
    alias aiusage="${myenv_path}/ai_usage.py"
}

# kube prompt 사용
function set_kube_prompt {
    if [[ $PS1 == *"\$(kube_ps1)"* ]]; then
        echo "duplicate \$(kube_ps1) in \$PS1"
        return
    fi
    kube_ps1_path="${HOMEBREW_PREFIX:-$(brew --prefix 2>/dev/null)}/opt/kube-ps1/share/kube-ps1.sh"
    if [ -f "${kube_ps1_path}" ]; then
        source "${kube_ps1_path}"
        export KUBE_PS1_SYMBOL_CUSTOM=img
        # ohmyzsh 'bira' prompt 사용시 첫 glyph 문자로 시작하는 경우 자리 유지하기
        if [[ $PS1 == "╭─"* ]]; then
            PS1=${PS1//╭─/}
            PS1='╭─$(kube_ps1) '$PS1
            return
        fi
        # PS1='$(kube_ps1)'$'\n'$PS1  # 2 줄로 표시할때
        PS1='$(kube_ps1) '$PS1
        # kube-ps1 off/on command(function in script)
        # kubeoff -g
        # kubeon -g
    fi
}

function fzf-rg-widget {
    local RG_HIDDEN="rg --hidden --column --line-number --no-heading --color=always --smart-case"
    local RG_NOHIDDEN="rg --column --line-number --no-heading --color=always --smart-case"
    local FZF_INITIAL_QUERY="${*:-}"
    # fzf의 become(...)이나 execute(...) 명령은 별도 셸 프로세스(서브셸)에서 실행
    # 현재 셸에 정의된 함수(my_func)는 서브셸로 전파되지 않아 "command not found: my_func" 오류 발생.
    # alt-d 로 hidden 파일(.git 등) 포함/제외 토글.
    # 상태 표시는 헤더에만 두고(프롬프트와 중복 X), 현재 상태는 마커 파일 존재 여부로 판별한다(있으면 hidden ON).
    local marker="${TMPDIR:-/tmp}/fzf-rg-hidden.$$"
    rm -f "$marker"
    fzf --ansi --query "$FZF_INITIAL_QUERY" \
        --bind "start:reload:$RG_NOHIDDEN {q}" \
        --bind "alt-d:transform:if [ -e '$marker' ]; then rm -f '$marker'; echo \"change-header([alt-d] hidden: OFF (.git 등 제외))+reload($RG_NOHIDDEN {q})\"; else touch '$marker'; echo \"change-header([alt-d] hidden: ON  (.git 등 포함))+reload($RG_HIDDEN {q})\"; fi" \
        --header "[alt-d] hidden: OFF (.git 등 제외)" \
        --color "hl:underline,hl+:underline:reverse" \
        --prompt 'rg+fzf> ' \
        --delimiter : \
        --preview 'bat --color=always {1} --highlight-line {2}' \
        --preview-window 'up,60%,border-bottom,+{2}+3/3,~3' \
        --bind 'enter:become(nvim {1} +{2})'
    rm -f "$marker"
    zle reset-prompt
}

# fzf 설치 후 ssh **<tab>하면 /etc/hosts, ~/.ssh/config, ~/.ssh/known_hosts 등을 참고해 호스트명을 나열해준다.
# ssh **<tab> 외 ssh ysoftman@등에서 fzf 화면으로 호스트를 선택할 수 있는 함수를 만들어 사용하면 편할것 같아서...
function fzf-hosts-widget {
    local hosts=""
    if [[ -f /etc/hosts ]]; then
        hosts+=$(cat /etc/hosts | rg -v '^#' | rg -v '^$' | tr -s ' ' | cut -d ' ' -f 2)
    fi
    if [[ -f ~/.ssh/config ]]; then
        hosts+=$(awk '/^[Hh]ost / {print $2}' ~/.ssh/config)
    fi
    if [[ -f ~/.ssh/known_hosts ]]; then
        hosts+=$(cut -f 1 -d ' ' ~/.ssh/known_hosts | cut -f 1 -d ',')
    fi
    hosts=$(echo ${hosts} | sort -u)

    # branches 위젯과 동일하게 tmux 팝업으로 표시한다.
    # zellij 에서는 tmux 팝업이 실패하므로 --tmux 를 빼고 인라인(--height)으로 동작시킨다.
    local fzf_opts=()
    [[ -z "$ZELLIJ" ]] && fzf_opts+=(--tmux "80%,70%")

    local selected
    selected=$(printf '%s\n' "${hosts}" | fzf "${fzf_opts[@]}" --prompt="host: ") || return 1

    LBUFFER="${LBUFFER}${selected}"
    zle reset-prompt
}

# fzf 설정
function set_fzf {
    # fzf 가 설치되어 있다면 kubectx 실행시 fzf 선택 메뉴가 나타난다.
    # fzf 메뉴 없이 kubectx 로 리스트만 보려면
    # KUBECTX_IGNORE_FZF=1 kubectx
    # 또는
    # kubectx | cat

    if [[ $current_shell == "zsh" ]]; then
        # fzf-rg-widget 함수 등록(https://zsh.sourceforge.io/Doc/Release/Zsh-Line-Editor.html)
        zle -N fzf-rg-widget
        bindkey "^f" fzf-rg-widget

        # zellij 에서 ctrl-t 가 tab 명령 단축키라 FZF_CTRL_T_COMMAND(ctrl-t)와 중복된다.(tmux 에서도 ctrl-t tab 선택으로 사용중이다)
        # alt-t 로도 FZF_CTRL_T_COMMAND(fzf-file-widget) 사용할 수 있도록 등록한다.
        bindkey "^[t" fzf-file-widget

        # ohmyzsh 의 자체 ctrl-r(history)를 fzf-history-widget 사용하기 위해 키 바인딩
        bindkey "^r" fzf-history-widget

        source "${myenv_path}/fzf-git.sh"
        # zellij 환경에서 fzf-tmux 가 tmux popup 을 시도하면 실패하므로 fzf 를 직접 사용
        if [[ -n "$ZELLIJ" ]]; then
            _fzf_git_fzf() {
                fzf --layout=reverse --multi --height=50% --min-height=20 --border \
                    --border-label-pos=2 \
                    --color='header:italic:underline,label:blue' \
                    --preview-window='right,50%,border-left' \
                    --bind='ctrl-/:change-preview-window(down,50%,border-top|hidden|)' "$@"
            }
        fi
        # fzf-git.sh 에선 ctrl-g ctrl-b 로 사용하는데, tmux(c-b : prefix) / zellij(c-g : lock) 와 중복되어 alt-B 로도 바인딩함
        # alt-b 는 alt-left(showkey 로 확인)라 alt-B 로 사용하자
        # bindkey "^[B" fzf-git-files-widget
        # bindkey "^[B" fzf-git-tags-widget
        # bindkey "^[B" fzf-git-remote-widget
        # bindkey "^[B" fzf-git-hashes-widget
        # bindkey "^[B" fzf-git-stashes-widget
        bindkey "^[B" fzf-git-branches-widget

        zle -N fzf-hosts-widget
        bindkey "^[H" fzf-hosts-widget

        # 전체 바인디키 목록 확인
        # bindkey
        # bindkey | rg -i fzf
    fi

    ## fzf default options
    # --multi(-m) : tab(select/deselect forward) shift-tab(select/deselect backward)
    # https://github.com/junegunn/fzf/wiki/Color-schemes
    export FZF_DEFAULT_OPTS='--multi --height 40% --layout=reverse --border --exact
--color=dark
--color=fg:-1,bg:-1,hl:#c678dd,fg+:#ffffff,bg+:#4b5263,hl+:#d858fe
--color=info:#98c379,prompt:#61afef,pointer:#be5046,marker:#e5c07b,spinner:#61afef,header:#61afef
--bind "alt-a:toggle-all"
'
    # fzf ctrl-t(파일찾기)시
    # 숨김파일도 보기
    findcmd='find'
    local FD_HIDDEN="find . -type f"
    local FD_NOHIDDEN="find . -type f -not -path '*/.*'"
    if which fd >/dev/null 2>&1; then
        findcmd='fd'
        FD_HIDDEN="fd --hidden --no-ignore"
        FD_NOHIDDEN="fd"
    fi
    export FZF_CTRL_T_COMMAND="$FD_NOHIDDEN"
    # fzf vim 에서 FZF_DEFAULT_COMMAND 를 사용함
    export FZF_DEFAULT_COMMAND=$FZF_CTRL_T_COMMAND

    # fzf preview window
    catcmd='cat {}'
    if which bat >/dev/null 2>&1; then
        export BAT_THEME="TwoDark" # vim fzf preview
        batcmd="bat --plain --color always"
        catcmd="${batcmd} {}"
        alias bat="${batcmd}"
    fi
    # alt-d 로 hidden 파일(.git 등) 포함/제외 토글 (fzf-rg-widget 과 동일 패턴)
    # 상태 표시는 헤더에만 두고, 현재 상태는 마커 파일 존재 여부로 판별한다(있으면 hidden ON).
    local fzf_ctrl_t_marker="${TMPDIR:-/tmp}/fzf-ctrl-t-hidden.$$"
    rm -f "$fzf_ctrl_t_marker"
    export FZF_CTRL_T_OPTS="--prompt '$findcmd+fzf> ' \
--header '[alt-d] hidden: OFF (.git 등 제외)' \
--bind 'start:execute-silent(rm -f $fzf_ctrl_t_marker)' \
--bind 'alt-d:transform:if [ -e $fzf_ctrl_t_marker ]; then rm -f $fzf_ctrl_t_marker; echo \"change-header([alt-d] hidden: OFF (.git 등 제외))+reload($FD_NOHIDDEN)\"; else touch $fzf_ctrl_t_marker; echo \"change-header([alt-d] hidden: ON  (.git 등 포함))+reload($FD_HIDDEN)\"; fi' \
--preview '($catcmd || tree -C {}) 2> /dev/null | head -200'
"
    # fzf ctrl-r(히스토리)시
    export FZF_CTRL_R_OPTS="--prompt 'fzf history> '"
    unset catcmd
    unset findcmd

    # export FORGIT_PAGER="less"
    export FORGIT_PAGER="delta --paging=never --width=${FZF_PREVIEW_COLUMNS:-$COLUMNS}"

    # $(brew --prefix)/opt/fzf/install 실행하면 .fzf.bash .fzf.zsh 파일이 생긴다.
    # .bashrc .zshrc 에 맞게 다음이 자동으로 추가됨
    # [ -f ~/.fzf.bash ] && source ~/.fzf.bash
    # [ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
    # termux에서 pkg instal fzf 등 fzf.zsh 파일을 생성하지 못하는 경우를 위해 다음과 같이 로딩
    source <(fzf --zsh)
}

function set_zsh_plugin {
    if [ -d "$HOME/.zsh/zsh-completions/src" ]; then
        fpath+=("$HOME/.zsh/zsh-completions/src")
    fi
    # brew git 이 설치한 /opt/homebrew/share/zsh/site-functions/_git 이 먼저 로딩되는데,
    # 이건 bash completion 래퍼라 브랜치/ref 이름을 자체적으로 prefix 필터링해서 zsh 의 matcher-list (대소문자 무시 매칭)가 먹지 않는다.
    # zsh 가 직접 제공하는 네이티브 _git (compadd 기반) 이 들어있는 디렉터리를 fpath 맨 앞에 두어 이쪽을 먼저 쓰도록 하여
    # git checkout <TAB> 등에서도 대소문자 구분 없이 후보가 뜨도록 한다.
    if [ -d "/opt/homebrew/opt/zsh/share/zsh/functions" ]; then
        fpath=("/opt/homebrew/opt/zsh/share/zsh/functions" "${fpath[@]}")
    fi
    if [ -f "$HOME/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh" ]; then
        source "$HOME/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh"
    fi
    if [ -f "$HOME/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]; then
        source "$HOME/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
    fi
    # prezto completion 은 탭과 방향키로 선택할 수 있는 기능이 있다.
    # oh-my-zsh 로딩전(또는 위 zsh-plugin 로딩전) 사용하면 *.zsh 같은 glob 커맨드에서 에러가 발생하니 oh-my-zsh 로딩 후에 사용해야 한다.
    if [ -f "$HOME/.zprezto/modules/completion/init.zsh" ]; then
        source "$HOME/.zprezto/modules/completion/init.zsh"
    else
        # 자동완성 기능 활성화, compdef 등 사용을 위해서 필요(oh-my-zsh, Prezto 에서는 자동 사용)
        autoload -Uz compinit
        compinit
    fi
    # brew 로 tig 를 설치하면 /opt/homebrew/share/zsh/site-functions/_tig (tig 의 contrib/tig-completion.zsh) 가 등록되는데,
    # 이건 brew git 의 bash 래퍼 _git 전용이라 네이티브 _git 에서는 tig <TAB> 후보가 안 나오고,
    # 이 _tig 가 등록돼 있으면 네이티브 _git 파일의 (( $+functions[_tig] )) || _tig () { _git-log } 정의도 건너뛰게 된다.
    # compinit 이 등록한 이 _tig 를 unfunction 하면 네이티브 _git 파일의 _tig () { _git-log } 가 사용된다.
    unfunction _tig 2>/dev/null
}

# oh-my-posh 훅제거
function delete_ohmyposh_hooks {
    # echo $precmd_functions
    # echo $preexec_functions
    # oh-my-posh 가 실행되면 prompt 표시직전(precmd) 명령 실행 직전(preexec) 훅을 추가해 계속 프롬프트가 oh-my-posh 스타일로 유지기 때문에 다른 프롬프트 사용시 해당 훅들을 제거한다.
    autoload -U add-zsh-hook
    add-zsh-hook -d precmd _omp_precmd
    add-zsh-hook -d preexec _omp_preexec
}

# oh-my-posh 사용
function source_ohmyposh {
    # 필요시 oh-my-posh font install 로 폰트 설치
    # https://ohmyposh.dev/docs/themes
    # local ohmyposhconfig="https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes/jandedobbeleer.omp.json"
    # local ohmyposhconfig="https://github.com/JanDeDobbeleer/oh-my-posh/blob/main/themes/tokyo.omp.json"
    # local ohmyposhconfig="https://github.com/JanDeDobbeleer/oh-my-posh/blob/main/themes/montys.omp.json"
    # json -> toml
    # oh-my-posh config export --config ysoftman.omp.json --format toml -o ysoftman.omp.toml
    local ohmyposhconfig=~/.config/ysoftman.omp.toml
    eval "$(oh-my-posh init zsh --config $ohmyposhconfig)"
    set_zsh_plugin
    set_path_and_vars
    # ohmyposh kubectl type 설정으로 kube prompt 설정할 필요가 없다.
    # set_kube_prompt
    set_fzf
}

# starship 사용
function source_starship {
    delete_ohmyposh_hooks
    export STARSHIP_CONFIG=~/.config/starship.toml
    export STARSHIP_CACHE=~/.cache/starship
    eval "$(starship init zsh)"
    # preset 적용시
    # python node go 등 프롬프트에 버전 표시로 느려질 수 있다.(특히 python 표시가 느려서 필요하면 format > $python 설정을 빼자)
    # starship preset --list
    # starship preset tokyo-night -o $STARSHIP_CONFIG
    # starship preset pastel-powerline -o $STARSHIP_CONFIG
    # starship preset gruvbox-rainbow -o $STARSHIP_CONFIG
    # starship preset catppuccin-powerline -o $STARSHIP_CONFIG
    set_zsh_plugin
    set_path_and_vars
    # starship kubernetes format 설정으로 kube prompt 설정할 필요가 없다.
    # set_kube_prompt
    set_fzf
}

# prezto 사용
function source_prezto {
    delete_ohmyposh_hooks
    source "$HOME/.zprezto/init.zsh"
    prompt sorin_ysoftman
    set_zsh_plugin
    set_path_and_vars
    set_kube_prompt
    set_fzf
}

# oh-my-zsh 사용
function source_ohmyzsh {
    delete_ohmyposh_hooks
    # termux 에서 prezto 사용시 pmodload: no such module: prompt git ... 등 모듈로딩 에러 발생
    # zsh-template 파일을 커스텀하게 관리하는 대신 여기서 커스텀 설정하자.
    # source "$HOME/.oh-my-zsh/templates/zshrc.zsh-template"
    export ZSH="$HOME/.oh-my-zsh"
    plugins=(git)
    # See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
    # ZSH_THEME="robbyrussell"
    # ZSH_THEME="agnoster"
    ZSH_THEME="bira"
    # ZSH_THEME="fino-time"
    source $ZSH/oh-my-zsh.sh
    set_zsh_plugin
    set_path_and_vars
    set_kube_prompt
    set_fzf
}

if [[ $current_shell == "zsh" ]]; then
    # mac builtin 설명 보기
    # bash 에서 help cd 로 설명을 볼 수 있다.
    # zsh 에서 builtin 설명을 보기 위해서 run-help=man alias 설정을 제거하고,
    # run-help 함수를 다시 로딩하면, run-help cd 로 설명을 볼 수 있다.
    unalias run-help 2>/dev/null
    autoload run-help

    # WSL 터미널에서 ESC 입력시 터미널에서 소리가 난다.
    # bash 라면
    # echo "set bell-style none | sudo tee -a /etc/inputrc"
    # Disable zsh terminal beep
    unsetopt beep

    if [[ $os_name == *"android"* ]]; then
        source_ohmyzsh
    else
        export PATH=$HOME/.local/bin:$PATH # ~/.local/bin/oh-my-posh 를 찾을 수 있도록
        if command -v oh-my-posh >/dev/null 2>&1; then
            source_ohmyposh
        elif command -v starship >/dev/null 2>&1; then
            source_starship
        else
            source_prezto
        fi
    fi
else
    set_path_and_vars
    set_kube_prompt
    set_fzf
fi

# load my functions
source "${myenv_path}/cnt_src.sh"
source "${myenv_path}/colors.sh"
source "${myenv_path}/download_ysoftman_youtube_music.sh"
source "${myenv_path}/find_duplicated_packages.sh"
source "${myenv_path}/git_grep_repo.sh"
source "${myenv_path}/golang_tools.sh"
source "${myenv_path}/grep_and_sed.sh"
source "${myenv_path}/k8s_info.sh"
source "${myenv_path}/rename_files.sh"
source "${myenv_path}/sysinfo.sh"

# zsh 환경에서 kubectl 자동 완성
if [[ $current_shell == "zsh" ]]; then
    source <(kubectl completion zsh)
    # kubecolor (brew install hidetatz/tap/kubecolor)
    # kubecolor internally calls kubectl command
    if type kubecolor >/dev/null 2>&1; then
        alias kubectl='kubecolor'
        # kubecolor 로 kubectl 자동 완성
        compdef kubecolor=kubectl
    fi
fi

# set kubeconfig path
if [ -d "${HOME}/.kube" ]; then
    export KUBECONFIG="${HOME}/.kube/config"
    for i in $(ls "${HOME}"/.kube/*.yaml); do
        KUBECONFIG+=":"$i
    done 2>/dev/null
    #for i in "${HOME}"/.kube/*.yml; do # 파일이 없어 에러발생하면 스크립트가  끝나버리는 문제가 있어 ls 커맨드를 별도로 실행
    for i in $(ls "${HOME}"/.kube/*.yml); do
        KUBECONFIG+=":"$i
    done 2>/dev/null
    # KUBECONFIG 파일들 하나로 합칠때
    # kubectl config view --flatten > ${HOME}/.kube/z
fi

# zoxide 사용
if [[ $current_shell == "zsh" ]]; then
    if which zoxide >/dev/null 2>&1; then
        eval "$(zoxide init zsh)"
    fi
fi

# pyenv 사용
if which pyenv >/dev/null 2>&1; then
    # PATH 앞에 ~/.pyenv/shims 를 설정해서 pyenv 를 우선 사용하도록 한다.
    export PYENV_ROOT="$HOME/.pyenv"
    eval "$(pyenv init - --no-rehash $current_shell)"
    # .pyenv-shiim(stake lock file) 이 남아 있어 에러가 발생하는 경우 삭제
    # rm -f /Users/ysoftman/.pyenv/shims/.pyenv-shim
fi

# virtualenv 설정
if which virtualenv >/dev/null 2>&1; then
    # precmd_function 에 _pyenv_virtualenv_hook() 를 추가 시키고
    # 이 함수는 pyenv sh-activate 를 실행하는게 이게 느림(400ms 정도)
    # pyenv sh-activate 내용 https://github.com/pyenv/pyenv-virtualenv/blob/master/bin/pyenv-sh-activate
    # prompt 속도가 느려지니 필요없으면 제외시키자.
    #eval "$(pyenv virtualenv-init -)"
    export PYENV_VIRTUALENV_DISABLE_PROMPT=1
fi

# emoji-cli 사용
if [ -d "$myenv_path/emoji-cli" ]; then
    if [[ $current_shell == "zsh" ]]; then
        # 실제 이모지로 출력(이게 꺼져 있으면 실제 이모지가 표시되지 않고 :fire: 처럼 표시된다.)
        export EMOJI_CLI_USE_EMOJI=1
        # 기본 ctrl-s 단축키가 zellij 와 겹쳐서 alt-e 로 변경
        export EMOJI_CLI_KEYBIND="^[e"
        source "$myenv_path/emoji-cli/emoji-cli.zsh"
    fi
fi

function welcome_message() {
    local term_program_name=""
    term_program_name=$(echo "$TERM_PROGRAM" | tr "[:upper:]" "[:lower:]")
    if [[ $term_program_name == "" ]]; then
        # check kitty
        term_program_name=$(echo "$TERM" | tr "[:upper:]" "[:lower:]")
    elif [[ $term_program_name == "tmux" ]]; then # tmux 사용중일때
        if [[ $GHOSTTY_RESOURCES_DIR == *"Ghostty.app"* ]]; then
            term_program_name="ghostty"
        fi
    fi

    if which xfetch >/dev/null 2>&1; then
        # xfetch 수행시 kitty 지원 여부 질의에 대한 터미널 응답이 화면에 echo 되지 않게 한다.
        local stty_saved
        stty_saved=$(stty -g)
        stty -echo
        if [[ $term_program_name == "ghostty" ]]; then
            # xfetch 는 KITTY_WINDOW_ID 존재 여부로 kitty 이미지 프로토콜 사용을 판단한다.
            KITTY_WINDOW_ID=${KITTY_WINDOW_ID:-1} xfetch
        else
            xfetch
        fi
        stty "$stty_saved"
    elif which fastfetch >/dev/null 2>&1; then
        logo_args=""
        if [[ $term_program_name == *"iterm"* || $term_program_name == *"wezterm"* ]]; then
            # --logo 는 --logo-type 이 있어야 에러가 발생하지 않는다.
            logo_args="--logo-type iterm"
        elif [[ $term_program_name == *"kitty"* || $term_program_name == "ghostty" ]]; then
            logo_args="--logo-type kitty"
        fi
        eval fastfetch "${logo_args} --logo ${myenv_path}/xelloss.jpg"
        unset logo_args
    # neofetch 는 공식적으로 중단(archived)
    # elif which neofetch >/dev/null 2>&1; then
    #     backend_arg=""
    #     if [[ $term_program_name == *"iterm"* || $term_program_name == *"wezterm"* ]]; then
    #         backend_arg="--backend iterm2"
    #     elif [[ $term_program_name == *"kitty"* || $term_program_name == "ghostty" ]]; then
    #         backend_arg="--backend kitty"
    #     fi
    #     eval neofetch "${backend_arg} --size auto --source ${myenv_path}/xelloss.jpg"
    #     unset backend_arg
    elif which screenfetch >/dev/null 2>&1; then
        screenfetch -E
    fi

    local msg="ysoftman"
    if which fortune >/dev/null 2>&1; then
        msg=$(fortune -s 2>/dev/null)
        if [[ $msg == '' ]]; then
            msg=$(fortune)
        fi
    fi

    if command -v cfonts >/dev/null 2>&1; then
        # cfonts 는 cowsay msg 로 담으려면 색상없고 박스모양 없는 console, simple, 3d, simple3d 만 사용해야 한다.
        local banner
        # banner=$(cfonts ysoftman -s -f block -g red,green 2>/dev/null)
        banner=$(cfonts ysoftman -s -f simple3d 2>/dev/null)
        msg="${banner}"$'\n'"${msg}"
    elif command -v figlet >/dev/null 2>&1; then
        local banner
        banner=$(figlet ysoftman 2>/dev/null)
        msg="${banner}"$'\n'"${msg}"
    fi

    if which cowsay >/dev/null 2>&1; then
        # print cowsay list number
        # cowsay -l 을 | 나 $()로 출력하면 헤더 표시 제거해서 sed 1d 등으로 지울 필요 없다.
        # cnt=0; for i in $(cowsay -l); do echo "$((cnt++)) $i"; done;
        # cowfile 랜덤으로 선택
        local cowfile=""
        local cnt=0
        local cowfiles=($(cowsay -l))
        local random=$((RANDOM % ${#cowfiles[@]}))
        # zsh 배열 인덱스는 1-based 라서 ${arr[0]} 이 빈 값이 되는 버그가 있었다.
        # ${arr[*]:offset:1} 슬라이스의 offset 은 bash/zsh 모두 0-based 라 이 문법으로 해결.
        cowfile=${cowfiles[*]:$random:1}
        if [[ $cowfile == "sodomized" ]] || [[ $cowfile == "telebears" ]]; then
            printf "change rude coway type to cheese!\n"
            cowfile="cheese"
        fi
        # echo "$cowfiles"
        # echo "$cowfile"

        # figlet 을 메시지로 사용할 경우 -n 이 필요하다.
        # echo -e 는 배너 아트의 \ 를 escape 로 해석해 지워버리므로 printf '%s\n' 사용
        if which lolcat >/dev/null 2>&1; then
            printf '%s\n' "$msg" | cowsay -n -f "$cowfile" | lolcat
        else
            printf '%s\n' "$msg" | cowsay -n -f "$cowfile"
        fi
    fi

    if which emojify >/dev/null 2>&1; then
        echo ":four_leaf_clover: Sentimental programmer ysoftman :smile:" | emojify
    fi
}
welcome_message
unset -f welcome_message

# prezto .zlogin fortune 을 실행하고 있어 .zlogin 에서 fortune 실행을 주석처리했다.
