---
task: "<작업 ID>"
delegation: "<위임ID>"
role: "<investigator | implementer | reviewer | reporter | ...>"
parent: "<보낸 세션 이름 또는 hc 주소>"
created_at: "<date -Iseconds 출력>"
result: "work/<작업>/handoff/<위임ID>/result.md"
status: "work/<작업>/handoff/<위임ID>/status.json"
---

# 작업 지시서: <한 줄 제목>

## 1. 목표
- <이 위임으로 얻을 결과 하나, 1~2문장>

## 2. 사전 확인 (어긋나면 아무것도 바꾸지 않고 status.json에 blocked를 쓰고 종료)
- [ ] `git branch --show-current` = `<브랜치>`
- [ ] `<기대값 확인 명령>` = `<기대값>`

## 3. 입력
- `<경로>` — 참조 이유
- 결정된 사항: <하위가 알아야 할 제약>

## 4. 범위
- 허용: `<파일 또는 디렉터리>` (줄 범위가 있으면 적는다)
- 하지 말 것:
  - 범위 밖 파일 수정
  - `git add/commit/push/checkout/stash` (역할 정의에서 허용한 경우 제외)
  - 보호 파일, 원장, 사용자 홈 설정 수정
  - 다른 agent·세션 띄우기
  - 외부 전송

## 5. 완료 기준
- [ ] <검증할 수 있는 조건>
- [ ] <검증 명령> 결과가 <기대>

## 6. 보고
- 상세 결과는 `result.md`, 상태는 `status.json`에 쓴다(`.harness/handoff/` 형식).
- 시각과 브랜치는 `date -Iseconds`, `git branch --show-current` 출력을 그대로 적는다(status.json의 started_at·finished_at도 같은 형식).
- 끝나거나 막히면 `parent`로 **경로와 한 줄 요약만** 보낸다.
- 상태 기억 기록합시다.
