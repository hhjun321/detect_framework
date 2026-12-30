# 승인 게이트

## 원장
`.harness/ledger.jsonl` — 추가만 하고 고치거나 지우지 않는다. 한 줄이 승인 하나다.

```json
{"task":"DETFW-001","item":"plan","approver":"<이름>","at":"2026-12-29T14:00:00+09:00","scope":"<범위>","files":"work/DETFW-001/plan.md work/DETFW-001/research.md","sha256":"<산출물 전체 해시>"}
```

## 누가 쓰는가
- **사용자만** 쓴다: `! bash .harness/scripts/approve.sh <작업> <항목> <승인자> "<범위>" <산출물...>`
- main-agent와 sub-agent는 원장을 쓰지 않는다. `settings.json` deny와 `.harness/hooks/guard.sh`가 막는다.
- 승인자는 `agent-`로 시작할 수 없다. 산출물을 만든 agent는 승인자가 아니다.

## 항목
| 항목 | 여는 것 | 산출물 |
|---|---|---|
| `spec` | plan 작성 | `spec.md` |
| `plan` | tasks 작성 | `plan.md`와 조사·계약·데이터 모델 **전부** |
| `tasks` | 구현 | `tasks.md` |
| `implement` | 병합 요청 | 리뷰 파일 전부 |
<!-- 예: | `deploy` | 실환경 변경 | 대상·범위 | / | `force` | 예외 조치 1회 | — | -->

## 게이트
- `bash .harness/scripts/gate.sh <작업> <단계>`: 앞 단계 항목이 원장에 있고, 기록된 산출물의 sha256이 지금과 같으면 rc 0이다.
- 승인 뒤 산출물이 하나라도 바뀌면 rc 1이 되고 재승인이 필요하다. 산출물 일부만 보는 게이트는 변경을 놓친다(CWPP 001 plan 재승인 7/7건).
- 회차 단위 일괄 승인: 반복 회차(검증·배포 등)는 회차 시작 때 사용자가 항목 여러 개를 `scope`에 회차를 적어 한 번에 승인할 수 있다. `scope` 밖(다른 대상·다른 파일)은 승인이 아니다.
- 이전 회차의 승인은 쓰지 않는다.
- **단계를 합친 작업**(CLAUDE.md "작은 작업 합치기"): `spec.md` 하나를 산출물로 `tasks` 항목 하나만 승인한다. `gate.sh <작업> implement`는 `tasks` 항목만 보기 때문이다. `spec`·`plan` 항목은 만들지 않는다.
