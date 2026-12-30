#!/usr/bin/env bash
# 승인 원장에 한 줄을 추가한다. 사용자만 실행한다(Claude Code에서는 `! bash .harness/scripts/approve.sh ...`).
# usage: approve.sh <작업> <항목> <승인자> "<범위>" <산출물>...
#   산출물 경로에는 공백이 없어야 한다. 항목에 속한 산출물을 "전부" 넘긴다.
set -euo pipefail
# worktree 안에서 실행해도 main worktree의 원장에 기록한다
here=$(cd "$(dirname "$0")/../.." && pwd)
common=$(git -C "$here" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
prefix=$(git -C "$here" rev-parse --show-prefix 2>/dev/null || true)
main="${common%/.git}/${prefix}"
if [ -n "$common" ] && [ -f "${main}.harness/scripts/approve.sh" ]; then cd "$main"; else cd "$here"; fi

if [ $# -lt 4 ]; then
  echo "usage: approve.sh <작업> <항목> <승인자> \"<범위>\" <산출물>..." >&2
  exit 2
fi
task=$1 item=$2 approver=$3 scope=$4
shift 4

case "$approver" in
  agent-*|claude*|Claude*) echo "거부: 승인자는 사람이어야 합니다 ($approver)" >&2; exit 1 ;;
esac

for f in "$@"; do
  [ -f "$f" ] || { echo "거부: 없는 파일 $f" >&2; exit 1; }
done

files=$(printf '%s\n' "$@" | sort | tr '\n' ' ' | sed 's/ $//')
sha=""
if [ $# -gt 0 ]; then
  # shellcheck disable=SC2086
  sha=$(sha256sum $files | sha256sum | cut -d' ' -f1)
fi

esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
at=$(date +%Y-%m-%dT%H:%M:%S%z)
mkdir -p .harness
printf '{"task":"%s","item":"%s","approver":"%s","at":"%s","scope":"%s","files":"%s","sha256":"%s"}\n' \
  "$(esc "$task")" "$(esc "$item")" "$(esc "$approver")" "$at" "$(esc "$scope")" "$files" "$sha" \
  >> .harness/ledger.jsonl

echo "승인 기록: $task $item ($approver, $at) sha256=$sha"
