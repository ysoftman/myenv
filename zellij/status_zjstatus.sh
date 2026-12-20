#!/usr/bin/env bash
# zjstatus command_status 위젯(rendermode dynamic). AI 세션(claude/codex/gemini/agy/crush/opencode)과 cpu/mem/disk/user 를 색 태그와 함께 출력한다.
# zjstatus 는 탭마다 따로 돌고 결과가 오기 전까지 render 마다 명령을 다시 띄워, 탭 전환이 몰리면 보안 에이전트(exec 검사) CPU 가 폭주한다.
# 그래서 실제 계산은 every 초마다 백그라운드에서 lock 으로 하나만 돌리고(느려져도 겹치거나 쌓이지 않는다), 호출은 기다리지 않고 캐시를 builtin 으로만 출력한다.
# 캐시의 working 아이콘 색은 fg=@색 으로 남겨 두고, 출력할 때 현재 초로 $surface1 과 번갈아 바꿔 깜박인다(계산이 늦어도 깜박임은 멈추지 않는다).
# mac.kdl 에서 source(.) 로 불러 bash 하나만 띄운다.
# shellcheck disable=SC2016  # $bg0 등은 zjstatus 색 변수라 리터럴로 출력한다.
shopt -s extglob
d=${BASH_SOURCE[0]%/*}
out=/tmp/status-zjstatus.out
stamp=/tmp/status-zjstatus.t
lock=/tmp/status-zjstatus.lock
every=3
now=${EPOCHSECONDS:-$(date +%s)}
read -r t 2>/dev/null <"$stamp"
if ((now - ${t:-0} >= every)); then
    if [[ ! -e $lock ]] && (set -C && echo "$now" >"$lock") 2>/dev/null; then
        echo "$now" >"$stamp"
        (
            # top 은 1초 이상 걸려 즉시 끝나는 ps %cpu 합산을 코어 수로 나눈다.
            cpu=$(ps -A -o %cpu= | awk -v n="$(sysctl -n hw.ncpu)" '{s+=$1} END {print int(s/n+0.5) "%"}')
            # mac_used_mem: cache/buffer 를 제외한 사용 메모리. "...Gi used (NN%)" 에서 NN% 만 남긴다.
            mem=$(source "$d/../sysinfo.sh" && mac_used_mem)
            mem=${mem##*\(}
            mem=${mem%)*}
            # df 는 purgeable(정리 가능) 공간을 사용 가능 용량에 넣지 않아 Stats/Finder 보다 사용률이 약 3% 높게 나온다.
            disk=$(df -k / | awk 'NR==2 {print int(($2-$4)/$2*100+0.5) "%"}')
            {
                "$d"/claude_zjstatus_hook.sh render
                "$d"/codex_zjstatus_hook.sh render
                "$d"/gemini_zjstatus.sh
                "$d"/agy_zjstatus.sh
                "$d"/crush_zjstatus.sh
                "$d"/opencode_zjstatus.sh
                printf '%s' '#[bg=$bg0,fg=$red]#[bg=$red,fg=$crust] '"${cpu:--}"'#[bg=$bg0,fg=$red]'
                printf '%s' '#[bg=$bg0,fg=$green]#[bg=$green,fg=$crust] '"${mem:--}"'#[bg=$bg0,fg=$green]'
                printf '%s' '#[bg=$bg0,fg=$sky]#[bg=$sky,fg=$crust]󰋊 '"${disk:--}"'#[bg=$bg0,fg=$sky]'
                printf '%s' '#[bg=$bg0,fg=$flamingo]#[bg=$flamingo,fg=$crust]󰀄 '"${USER:--}"'#[bg=$bg0,fg=$flamingo]'
            } >"$out.$$" && mv -f "$out.$$" "$out"
            rm -f "$lock"
        ) </dev/null >/dev/null 2>&1 &
    else
        # 계산이 죽어 lock 이 남았으면 30초 뒤 치운다.
        read -r l 2>/dev/null <"$lock"
        [[ -n $l ]] && ((now - l >= 30)) && rm -f "$lock"
    fi
fi
IFS= read -r s 2>/dev/null <"$out"
on='fg=$'
dim='fg=$surface1'
if ((now % 2)); then
    s=${s//fg=@+([a-z0-9])/$dim}
else
    s=${s//fg=@/$on}
fi
printf '%s' "$s"
