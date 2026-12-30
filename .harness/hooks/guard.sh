#!/usr/bin/env bash
# PreToolUse 훅. 원장 쓰기·승인 스크립트 실행·보호 파일 수정을 막는다(exit 2 = 차단, stderr가 Claude에 전달됨).
# 완전한 차단이 아니다: 문자열 검사라 우회 경로가 있다. 최종 기준은 gate.sh의 해시 대조와 사람의 원장 확인이다.
input=$(cat)

tool=$(printf '%s' "$input" | sed -n 's/.*"tool_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)

block() { echo "차단(하네스): $1. 사용자에게 요청하세요." >&2; exit 2; }

# 역할별 쓰기 경로 제한 (사용자 결정 2026-12-29). B 계층 자식 세션에만 적용된다:
# spawn.sh가 --settings env로 HARNESS_ROLE/HARNESS_ROOT/HARNESS_HANDOFF/HARNESS_WORKDIR를 넘긴다.
# main-agent와 A 계층(Agent 도구) sub-agent에는 HARNESS_ROLE이 없어 이 제한이 걸리지 않는다.
role=${HARNESS_ROLE:-}
hcwd=$(printf '%s' "$input" | sed -n 's/.*"cwd"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
# 경로 정규화: 역슬래시→/, 중복 / 제거, /d/… → d:/…, 상대경로는 cwd 기준, 소문자(Windows는 대소문자 무시)
norm() {
  local p; p=$(printf '%s' "$1" | tr '\\' '/' | sed -e 's#//*#/#g' -e 's#^/\([A-Za-z]\)/#\1:/#')
  case "$p" in [A-Za-z]:/*|/*) ;; *) p="$(norm "$hcwd")/$p" ;; esac
  printf '%s' "$p" | tr 'A-Z' 'a-z'
}
# 역할이 쓸 수 있는 경로인지. 0 = 허용
role_may_write() {
  local p=$1 root handoff work
  case "$p" in */../*|*/..) return 1 ;; esac
  root=$(norm "${HARNESS_ROOT:-}"); handoff=$(norm "${HARNESS_HANDOFF:-}"); work=$(norm "${HARNESS_WORKDIR:-${HARNESS_ROOT:-}}")
  [ -n "${HARNESS_HANDOFF:-}" ] && { [ "$p" = "$handoff/result.md" ] || [ "$p" = "$handoff/status.json" ]; } && return 0
  case "$role" in
    investigator) return 1 ;;
    reviewer)     [ -n "${HARNESS_ROOT:-}" ] && case "$p" in "$root"/evidence/*/reviews/*.md) return 0 ;; esac; return 1 ;;
    reporter)     [ -n "${HARNESS_ROOT:-}" ] && case "$p" in "$root"/evidence/*/readme.md) return 0 ;; esac; return 1 ;;
    implementer)  [ -n "$work" ] && case "$p" in "$work"/*) return 0 ;; esac; return 1 ;;
    *)            return 1 ;;
  esac
}

case "$tool" in
  Edit|Write|MultiEdit|NotebookEdit)
    path=$(printf '%s' "$input" | sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 | tr '\\' '/' | sed 's#//*#/#g')
    case "$path" in
      *.harness/*|*/.claude/settings*.json|*/.claude/rules/*|*/.claude/agents/*|*/CLAUDE.md|CLAUDE.md)
        block "보호 파일 수정($path). work/patches/에 패치로 제안" ;;
    esac
    if [ -n "$role" ] && ! role_may_write "$(norm "$path")"; then
      block "역할 '$role'의 쓰기 범위 밖($path). handoff result.md·status.json과 agent 정의의 파일만 쓸 수 있습니다"
    fi
    ;;
  Bash)
    cmd=$(printf '%s' "$input" | sed -n 's/.*"command"[[:space:]]*:[[:space:]]*"\(.*\)".*/\1/p' | head -n 1)
    case "$cmd" in
      *approve.sh*) block "승인 스크립트는 사용자만 실행합니다" ;;
    esac
    # /dev/null 리다이렉트와 2>&1 같은 fd 복제는 쓰기로 보지 않는다
    stripped=$(printf '%s' "$cmd" | sed -E 's#[0-9]*>&[0-9]##g; s#[0-9]*>>?[[:space:]]*/dev/null##g')
    if printf '%s' "$stripped" | grep -q 'ledger\.jsonl'; then
      if printf '%s' "$stripped" | grep -qE '>|tee|sed -i|perl -i|mv |cp |rm |truncate|dd '; then
        block "원장 쓰기"
      fi
    fi
    if printf '%s' "$cmd" | grep -qE -- '--no-verify|push (-f|--force)|commit --author'; then
      block "훅 우회·강제 push·작성자 변경"
    fi
    if printf '%s' "$cmd" | grep -qE -- 'hc +send +(.* )?--force|hc +server +(stop|restart)|dangerously-skip-permissions|bypassPermissions'; then
      block "blocked 우회·사용자 코어 정지·자동 승인 세션"
    fi
    # 읽기 전용 역할(implementer 외)의 Bash 쓰기. 문자열 검사라 완전하지 않다(테스트가 만드는 파일 등은 못 막음).
    if [ -n "$role" ] && [ "$role" != "implementer" ]; then
      if printf '%s' "$stripped" | grep -qE '>|(^|[;&|[:space:]])(tee|cp|mv|rm|mkdir|touch|truncate|dd|install|ln)([[:space:]]|$)|sed +(-[a-zA-Z]*i|--in-place)|perl +-[a-zA-Z]*i|git +(add|commit|checkout|switch|reset|restore|rm|mv|stash|merge|rebase|cherry-pick|apply|am|push|tag|branch +-[dDmM])'; then
        block "역할 '$role'은 Bash로 파일·git 상태를 바꾸지 않습니다. handoff 파일은 Write 도구로 쓰세요"
      fi
    fi
    ;;
esac
exit 0
