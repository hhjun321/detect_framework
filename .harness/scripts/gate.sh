#!/usr/bin/env bash
# 단계를 열어도 되는지 확인한다. 읽기만 한다.
# usage: gate.sh <작업> <단계>
#   spec → 항상 열림 / plan ← spec / tasks ← plan / implement ← tasks / merge ← implement
#   그 밖의 단계(deploy, force 등)는 같은 이름의 승인 항목이 있어야 열린다.
# rc: 0 열림, 1 막힘(사유 출력), 2 사용법 오류
set -uo pipefail
# worktree 안에서 실행해도 main worktree의 원장·산출물을 본다
here=$(cd "$(dirname "$0")/../.." && pwd)
common=$(git -C "$here" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
prefix=$(git -C "$here" rev-parse --show-prefix 2>/dev/null || true)
main="${common%/.git}/${prefix}"
if [ -n "$common" ] && [ -f "${main}.harness/scripts/gate.sh" ]; then cd "$main"; else cd "$here"; fi

[ $# -eq 2 ] || { echo "usage: gate.sh <작업> <단계>" >&2; exit 2; }
task=$1 stage=$2

case "$stage" in
  spec)      echo "열림: spec은 선행 승인이 없습니다"; exit 0 ;;
  plan)      need=spec ;;
  tasks)     need=plan ;;
  implement) need=tasks ;;
  merge)     need=implement ;;
  *)         need=$stage ;;
esac

ledger=.harness/ledger.jsonl
line=$(grep -F "\"task\":\"$task\"" "$ledger" 2>/dev/null | grep -F "\"item\":\"$need\"" | tail -n 1 || true)
if [ -z "$line" ]; then
  echo "막힘: $task 의 '$need' 승인이 원장에 없습니다"
  exit 1
fi

field() { printf '%s' "$line" | sed -n "s/.*\"$1\":\"\([^\"]*\)\".*/\1/p"; }
files=$(field files)
want=$(field sha256)
who=$(field approver)
at=$(field at)

if [ -n "$files" ]; then
  for f in $files; do
    [ -f "$f" ] || { echo "막힘: 승인된 산출물 $f 이(가) 없습니다 (재승인 필요)"; exit 1; }
  done
  # shellcheck disable=SC2086
  now=$(sha256sum $files | sha256sum | cut -d' ' -f1)
  if [ "$now" != "$want" ]; then
    echo "막힘: '$need' 승인($who, $at) 뒤 산출물이 바뀌었습니다 (재승인 필요)"
    # shellcheck disable=SC2086
    echo "  대상: $files"
    exit 1
  fi
fi

echo "열림: $task $stage ← '$need' 승인($who, $at)"
exit 0
