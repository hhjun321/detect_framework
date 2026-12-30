#!/usr/bin/env bash
# B 계층: herdr 자식 세션으로 sub-agent를 띄운다. main-agent가 실행한다.
# usage: spawn.sh <작업> <역할> <위임ID> [--worktree] [--visible] [--outlive] [--dry-run]
#   <역할>       .claude/agents/<역할>.md 가 있어야 한다 (claude --agent <역할>)
#   --worktree  .worktrees/<작업>-<위임ID> 에 git worktree(브랜치 <작업>/<위임ID>)를 만들고 거기서 띄운다
#   --visible   hc 자식 대신 herdr-app 새 탭으로 띄운다(사용자 화면에 보임, focus 옮기지 않음, 내 자식이 아님)
#   --outlive   hc run --outlive-parent: main 세션이 끝나도 자식 세션을 유지한다(CHILD_LIFETIME 규칙, 사용자 승인 후)
#   --dry-run   실행할 명령만 출력한다
# 사전 조건: work/<작업>/handoff/<위임ID>/brief.md, $HC_TERMINAL_ID
set -euo pipefail
export MSYS_NO_PATHCONV=1

[ $# -ge 3 ] || { echo "usage: spawn.sh <작업> <역할> <위임ID> [--worktree] [--visible] [--outlive] [--dry-run]" >&2; exit 2; }
task=$1 role=$2 did=$3; shift 3
wt=0 visible=0 dry=0 outlive=0
for a in "$@"; do
  case "$a" in
    --worktree) wt=1 ;; --visible) visible=1 ;; --outlive) outlive=1 ;; --dry-run) dry=1 ;;
    *) echo "알 수 없는 옵션: $a" >&2; exit 2 ;;
  esac
done

root=$(cd "$(dirname "$0")/../.." && { pwd -W 2>/dev/null || pwd; })
cd "$root"
# hc 이름 규칙: 1~32자, a-z 0-9 - _ . , 영문 소문자나 숫자로 시작, t7 같은 ID 모양 금지 (이 PC에서 확인)
name=$(printf '%s-%s' "$task" "$did" | tr 'A-Z' 'a-z')
printf '%s' "$name" | grep -qE '^[a-z0-9][a-z0-9._-]{0,31}$' || { echo "거부: hc 이름 규칙 위반 '$name' (1~32자, a-z 0-9 - _ .)" >&2; exit 1; }
printf '%s' "$name" | grep -qE '^t[0-9a-z]+$' && ! printf '%s' "$name" | grep -q -- '-' && { echo "거부: '$name'은 터미널 ID 모양" >&2; exit 1; }
hdir="work/${task}/handoff/${did}"

[ -f ".claude/agents/${role}.md" ] || { echo "거부: .claude/agents/${role}.md 없음" >&2; exit 1; }
if [ "$role" = "implementer" ]; then
  bash .harness/scripts/gate.sh "$task" implement >/dev/null || { bash .harness/scripts/gate.sh "$task" implement; exit 1; }
fi
[ -f "${hdir}/brief.md" ] || { echo "거부: ${hdir}/brief.md 를 먼저 쓰세요" >&2; exit 1; }
[ -n "${HC_TERMINAL_ID:-}" ] || { echo "거부: herdr(hc) 터미널 안이 아닙니다(HC_TERMINAL_ID 없음). A 계층(Agent 도구)을 쓰세요" >&2; exit 1; }
command -v hc >/dev/null || { echo "거부: hc 없음" >&2; exit 1; }

[ -f "${hdir}/status.json" ] || sed -e "s|<작업>-<위임ID>|${name}|; s|<작업 ID>|${task}|; s|<위임ID>|${did}|; s|<역할>|${role}|" \
  .harness/handoff/status.json > "${hdir}/status.json"

cwd="$root"
if [ "$wt" = 1 ]; then
  cwd="${root}/.worktrees/${name}"
  if [ ! -d "$cwd" ]; then
    if [ "$dry" = 1 ]; then echo "+ git worktree add -b ${task}/${did} .worktrees/${name}"
    else git worktree add -b "${task}/${did}" ".worktrees/${name}"; fi
  fi
fi

brief_abs="${root}/${hdir}/brief.md"
msg="${brief_abs} 를 읽고 지시대로 진행해. 결과는 같은 폴더의 result.md, status.json에 쓰고, 끝나거나 막히면 hc send ${HC_TERMINAL_ID} 로 경로와 한 줄 요약만 보내. 다른 agent나 세션을 띄우지 마. 상태 기억 기록합시다"

# model: agent 파일 frontmatter의 model을 --model로 명시한다(--agent만으로는 settings.json "model"이 쓰일 수 있음).
model=$(sed -n '/^---$/,/^---$/{s/^model:[[:space:]]*//p}' ".claude/agents/${role}.md" | head -n 1 | tr -d '\r')
claude_args=(claude --agent "$role" -n "$name")
[ -n "$model" ] && claude_args+=(--model "$model")
# plugin(.claude/rules/plugins.md): ponytail은 implementer만. 같은 폴더 세션은 ponytail 모드를 공유하므로
# 다른 역할은 plugin을 끄고 띄운다(SessionStart 훅이 돌지 않아 main의 모드를 건드리지 않음).
# 역할별 쓰기 경로 제한(.harness/hooks/guard.sh)이 읽는 값. hc run에 env 옵션이 없어 --settings env로 넘긴다.
# 끌 plugin: implementer 외 역할은 ponytail, 모든 역할은 .harness/config의 CHILD_DISABLED_PLUGINS (설치된 것만).
CHILD_DISABLED_PLUGINS=""
[ -f .harness/config ] && . ./.harness/config
off="$CHILD_DISABLED_PLUGINS"
[ "$role" != "implementer" ] && off="$off ponytail@ponytail"
# installed_plugins.json 경로는 node가 계산한다(MSYS_NO_PATHCONV=1이라 Git Bash의 /c/... 경로를 node가 못 읽음).
settings=$(node -e 'const fs=require("fs"),os=require("os"),path=require("path");const [r,root,h,w,off]=process.argv.slice(1);
const inst=path.join(process.env.CLAUDE_CONFIG_DIR||path.join(os.homedir(),".claude"),"plugins","installed_plugins.json");
const s={env:{HARNESS_ROLE:r,HARNESS_ROOT:root,HARNESS_HANDOFF:h,HARNESS_WORKDIR:w}};
let txt="";try{txt=fs.readFileSync(inst,"utf8")}catch(e){process.stderr.write("주의: "+inst+" 를 읽지 못해 끌 plugin을 건너뜁니다\n")}
const ids=off.split(/\s+/).filter(p=>p&&txt.includes(JSON.stringify(p)));
if(ids.length)s.enabledPlugins=Object.fromEntries(ids.map(p=>[p,false]));
console.log(JSON.stringify(s))' \
  "$role" "$root" "${root}/${hdir}" "$cwd" "$off")
claude_args+=(--settings "$settings")

if [ "$visible" = 1 ]; then
  spec=$(node -e 'const [n,f,m,...a]=process.argv.slice(1);console.log(JSON.stringify({name:n,folder:f,argv:a,task:m,focus:false}))' "$name" "$cwd" "$msg" "${claude_args[@]}")
  cmd=(herdr-app do tab.new "$spec")
else
  hc_opts=(--bg --name "$name" --cwd "$cwd")
  [ "$outlive" = 1 ] && hc_opts+=(--outlive-parent)
  cmd=(hc run "${hc_opts[@]}" "${claude_args[@]}" "$msg")
fi

if [ "$dry" = 1 ]; then printf '+'; printf ' "%s"' "${cmd[@]}"; echo; exit 0; fi
"${cmd[@]}"
# 새 폴더에서는 "Trust this folder?" 창 때문에 blocked가 된다 (사용자 결정 2026-12-29: 사용자가 승인).
if [ "$visible" = 0 ]; then
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    st=$(hc get "$name" 2>/dev/null || true)
    if printf '%s' "$st" | grep -q '"state":"blocked"'; then
      echo "주의: ${name} 이 blocked 입니다. 새 폴더라면 신뢰 확인 창일 수 있습니다. hc read ${name} 로 화면을 보고 사용자에게 승인을 요청하세요(--force 금지)."
      break
    fi
    printf '%s' "$st" | grep -q '"sent":true' && break
  done
fi
echo "확인: hc get ${name} 의 first_message.sent 가 true 인지 본다. 기다리기: hc wait ${name} --timeout 110"
