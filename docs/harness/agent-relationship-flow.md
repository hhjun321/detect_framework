# 01. 사용자 · main-agent · sub-agent 관계 흐름

근거 자료와 이 문서의 관계:
- `CWPP 에이전트 개발 방식 하네스·루프·그래프.pptx`(2026-12-18 기준, 13장): 아래 1~4장의 출처
- `config-tc`(`CLAUDE.md`, `.claude/rules/`, `.claude/agents/`, `sop/arch_template.md`): 아래 5장 공통안의 출처
- `patch-flow`, `popcon`: 아래 5장 공통안의 출처

## 1. CWPP 자료 요약: 세 관점

| 관점 | 한 줄 정의 | 핵심 장치 |
|---|---|---|
| 하네스 | 에이전트가 할 수 있는 일을 **저장소가** 정한다 | worktree와 작성자 이름 고정, git 훅, 보호 파일, 게이트와 승인 원장 |
| 루프 | 단계마다 멈추고, 구현은 리뷰를 돌며 반복한다 | 바깥: spec → plan → tasks → implement, 단계마다 승인. 안쪽: 워커 → 리뷰 → (수정 → 2차 확인) → 병합 → CI → VM |
| 그래프 | 역할은 lead를 중심으로, 기능은 의존 순서로 연결된다 | approver·lead·워커·리뷰어·웹 lead가 정해진 길로만 주고받는다. 계약은 버전 태그로 맞춘다 |

### 1.1 하네스 다섯 겹 (슬라이드 3)

| 층 | 무엇으로 | 하는 일 |
|---|---|---|
| 실행 환경 | Claude Code + Spec Kit 스킬, auto 모드 검사 | 단계별 명령으로 산출물을 만든다. 승인·게시 스크립트, 강제 push, 훅 우회는 실행 자체를 막는다 |
| 작업 공간 | `agent-worktree.sh`, 역할표 `team.tsv` | 에이전트 하나에 worktree 하나. 커밋 작성자는 에이전트 이름으로 고정 |
| git 훅 | commit-msg, pre-commit, pre-push | 키(`LOCAL-NNN`) 없는 커밋, 역할에 맞지 않는 파일 수정, 사람 이름으로 된 커밋을 거부. push마다 전체 CI 실행 |
| 보호 파일 | settings deny + 패치 흐름 | 훅·CI·게이트·ROADMAP은 에이전트가 직접 고치지 못한다. 에이전트가 패치를 제안하면 사람이 적용한다 |
| 게이트와 원장 | `sdd-gate.sh`, `sdd-approve.sh` → `.sdd/ledger` | 앞 단계가 승인되지 않으면 다음 단계가 열리지 않는다. 승인자는 사람이며 산출물 작성자가 아니어야 한다. 승인 뒤 파일이 바뀌면 다시 막힌다 |

원칙 (슬라이드 4): **지켜야 할 규칙은 문서가 아니라 훅·권한·게이트로 건다.**

### 1.2 에이전트가 할 수 없는 일 / 사람이 푸는 방법 (슬라이드 4)

| 에이전트가 할 수 없는 일 | 사람(approver)이 푸는 방법 |
|---|---|
| 단계 승인, 승인 원장 쓰기 | `sdd-approve.sh`로 승인 → 원장 커밋 |
| main 병합, 태그 | 사람이 병합하고 계약 태그를 붙인다 |
| 보호 파일 직접 수정 | `sdd-apply-patch.sh`로 패치 적용 (지금까지 9건) |
| 커밋 작성자 변경, `--no-verify`, 강제 push | — (항상 금지) |
| 워커의 `specs/` 수정 | 스펙은 lead만 고친다 |
| VM 시작·중지, 보안 그룹 | 기능마다 허락 범위를 지정한다 (예: 004는 읽기 전용 커널 확인만) |

### 1.3 루프 (슬라이드 5·6)

바깥 루프 (기능 단위):

```
spec ─승인→ plan ─승인→ tasks ─승인→ implement ─승인→ main 병합(사람)
  ↑                                                  │
  └── 리뷰·검증 결과가 spec·plan·계약과 어긋나면 lead가 정정 목록을 모아 한 번에 고치고 재승인 ──┘
```

안쪽 루프 (구현):

| 순서 | 주체 | 하는 일 |
|---|---|---|
| ① 배정 | lead | 스토리마다 worktree와 워커를 정한다 |
| ② 구현 | 워커 | ff-only로 맞춘 뒤 테스트를 먼저 쓰고, 일부러 깨뜨려 실패하는지 확인한다 |
| ③ 리뷰 | 리뷰어 | 중요한 장치를 다시 깨뜨려 본다. 결과는 `.sdd/reviews/`에 남긴다 |
| ④ 병합 | lead | `merge --no-ff`, tasks 체크, push |
| ⑤ CI | pre-push 훅 | 전체 CI |
| ⑥ 실환경 검증 | lead (허락이 있을 때) | VM 시나리오 |

리뷰 판정:

| 판정 | 다음 |
|---|---|
| 통과 | ④ 병합으로 |
| 조건부 | 같은 워커가 중간 이상 항목을 고친다(테스트 커밋 먼저) → 같은 리뷰어가 "2차 확인" → 통과하면 병합 |
| 불가 | 병합하지 않는다. 설계를 바꿔야 하면 lead가 사용자에게 결정을 요청 |

### 1.4 그래프: 역할 사이의 간선 (슬라이드 7·9)

```
approver(사람) ⇄ agent-lead      ① 승인 요청 ⇄ 승인 (원장에 기록)
agent-lead → agent-impl-*        ② 배정
agent-lead → agent-review        ③ 리뷰 요청
agent-review → agent-lead        ④ 판정 회수 → 병합
agent-lead → 실환경               ⑤ 검증 (허락 시)
agent-lead ⇄ 웹 lead(별도 세션)   ⑥ 계약 알림·협의 → 결론은 각자 자기 approver에게 보고
```

여러 세션이 함께 일할 때의 규칙 (슬라이드 9):
- 상대 저장소의 승인과 보호 파일은 그쪽 approver의 몫이다.
- 자기 세션에서 막힌 일을 상대 세션에 대신 해 달라고 하지 않는다.

### 1.5 운영에서 배운 점 (슬라이드 11·12)

| 상황 | 그 뒤로 정한 규칙 |
|---|---|
| "승인했다"는 말과 실제 상태가 달랐다 | lead는 원장과 커밋을 직접 확인한 뒤에만 진행한다. **기준은 말이 아니라 기록이다** |
| `plan.md`는 그대로인데 research·계약만 바뀌어서 게이트가 놓쳤다 (001 plan 재승인 7/7건) | 패치 0010: 게이트가 단계의 **모든 산출물**(research, data-model, quickstart, contracts)을 본다 |
| 근거 없이 "알려진 한계"를 정했다 | approver가 질문해서 외부 도구와 비교했고, 한계마다 근거를 남긴다 |
| 설계 가정이 실제 환경과 달랐다 | 허락받은 범위 안에서 읽기 전용으로 사실을 확인한 뒤 조사 문서를 고친다 |

측정 (슬라이드 11): 승인 지연 중앙값 4분(40건, 재승인 25건), 최대 17.9시간. 가장 긴 단계는 구현(tasks → implement)으로 1~5일이 걸렸다.

## 2. 관계 모델: 세 주체의 책임

| 주체 | 누구 | 하는 일 | 하지 않는 일 |
|---|---|---|---|
| 사용자 (approver) | 사람 | 단계 승인, 판정 확정, 보호 파일 패치 적용, 병합·태그, 실환경 허락 범위 지정, 예외를 한 번씩 허락 | 실행 세부 작업 |
| main-agent (lead / Director) | Claude Code 본 세션 | 사용자 결정을 해석하고 sub-agent에 위임, 게이트 확인, 반환 회수, 정정 목록 관리, 승인 요청 | 승인·원장 쓰기, 보호 파일 수정, (Director형에서는) 직접 실행 |
| sub-agent | `.claude/agents/*.md` | 맡은 한 가지(조회, 구현, 리뷰, 기록, 대상별 변경)만 하고 정해진 형식으로 반환 | 다른 sub-agent 호출, 사용자에게 직접 질문, 승인 범위 밖 변경 |

Claude Code 구조에서 sub-agent는 다른 sub-agent를 부를 수 없습니다. 그래서 **모든 넘김은 main-agent를 거칩니다.** config-tc의 "agent 간 넘김은 항상 Director를 거친다"와 CWPP의 "lead 중심 그래프"가 같은 구조입니다.

## 3. 공통 흐름도

```mermaid
flowchart TD
    U["사용자 (approver)"]
    M["main-agent (lead)"]
    L[("승인 원장<br/>.harness/ledger.jsonl<br/>추가 전용")]
    G{{"gate.sh<br/>앞 단계 승인 + 산출물 해시 일치?"}}
    INV["investigator<br/>읽기 전용"]
    IMP["implementer<br/>worktree, 테스트 먼저"]
    REV["reviewer<br/>읽기 전용, 깨뜨려 보기"]
    REP["reporter<br/>기록"]
    X["대상별 변경 agent<br/>(배포·형상 등, 프로젝트마다)"]

    U -- "요청 · 결정" --> M
    M -- "승인 요청 (산출물·범위)" --> U
    U -- "! approve.sh (사람만)" --> L
    M --> G
    G -- "열림" --> M
    G -- "막힘 → 재승인 요청" --> U
    L -.-> G

    M -- "조사 위임" --> INV --> M
    M -- "구현 위임" --> IMP --> M
    M -- "리뷰 위임" --> REV
    REV -- "통과 / 조건부 / 불가" --> M
    M -- "조건부: 같은 implementer 수정 → 같은 reviewer 2차 확인" --> IMP
    M -- "승인 항목 있을 때만" --> X --> M
    M -- "기록 위임" --> REP --> M
    M -- "결과 · 필요한 결정만" --> U
```

### 3.1 단계 (바깥 루프)

| 단계 | 산출물 | 열리는 조건 | 승인 |
|---|---|---|---|
| spec | `work/<작업>/spec.md` | — | 사용자 |
| plan | `plan.md` + 조사·계약·데이터 모델 **전부** | spec 승인 + 해시 일치 | 사용자 |
| tasks | `tasks.md` | plan 승인 + 해시 일치 | 사용자 |
| implement | 코드, 테스트, 리뷰 파일 | tasks 승인 + 해시 일치 | 사용자 |
| 병합·배포 | main 병합, 태그 | implement 승인 | **사람이 직접** |

작은 작업은 spec·plan·tasks를 문서 하나로 합치고 승인도 한 번만 받을 수 있습니다. CWPP 슬라이드 13에서 "결정 대기"로 남은 항목입니다. 합칠지는 프로젝트마다 `CLAUDE.md`에 적습니다.

### 3.2 멈추는 조건

main-agent가 사용자에게 돌아오는 경우는 아래뿐입니다. config-tc에서 사용자가 2026-11-26에 결정한 규칙입니다.

- 게이트가 막혔을 때 (승인이 없거나 산출물이 바뀌었을 때)
- FAIL, 또는 리뷰 판정이 "불가"이고 설계를 바꿔야 할 때
- 입력·기대값에 없는 값, 또는 범위 밖 작업이 필요할 때
- 보호 파일을 바꿔야 할 때 (패치를 제안하고, 적용은 사람이 한다)

그 밖에 PASS나 "통과"면 다음 단계로 바로 넘어갑니다.

### 3.3 넘김 형식

sub-agent는 아래 형식으로만 반환합니다. 로그 원문은 넣지 않고 경로만 적습니다. config-tc의 `conventions.md` 형식을 그대로 썼습니다.

```
[역할] 작업: <작업 ID> | 단계: <단계> | 회차: <YYYYMMDD>_<NN>
상태: 완료 | 실패 | 중단(사유)
결과: 핵심 1~3줄
산출물: <경로> | 없음
필요한 결정: 없음 | 한 줄
```

main-agent가 사용자에게 보고할 때는 결과(PASS/FAIL, 판정)와 필요한 결정만 전합니다.

## 4. 원칙 대조: 같은 생각이 두 곳에 어떻게 나타나는가

| 원칙 | CWPP | config-tc | 공통안 |
|---|---|---|---|
| 승인은 사람만 한다 | `sdd-approve.sh` → `.sdd/ledger`, 승인자 ≠ 작성자 | 승인은 Director가 `approvals.json`에 기록하고 agent는 쓰지 못함, 회차 시작 때 일괄 승인 | 원장은 사람이 `! approve.sh`로만 쓴다. 회차 단위 일괄 승인도 허용 |
| 승인 뒤 변경을 막는다 | 게이트가 산출물 해시를 확인, 0010에서 범위 확대 | `scope` 밖은 승인으로 보지 않음 | 승인할 때 산출물 **전부**의 sha256을 기록하고, 게이트가 다시 계산해 비교 |
| 규칙은 장치로 건다 | 훅·권한·게이트 | `settings.json` deny, `disallowedTools` | deny + PreToolUse 훅으로 원장·보호 파일 쓰기 차단 |
| 바꾸는 대상마다 agent 하나 | 워커는 worktree 하나, 스펙은 lead만 | "승인 경계 = agent 경계" | 대상별 변경 agent는 프로젝트 SOP로 추가 |
| 읽기와 쓰기를 나눈다 | 리뷰어는 판정만 | tc·investigator는 읽기 전용 | investigator·reviewer는 `disallowedTools: Edit, Write` |
| 기록이 기준이다 | "말이 아니라 기록" | 반환은 경로만, `evidence/<회차>/` | `evidence/<회차>/`, 리뷰 파일, 원장 |
| 모델은 일의 난이도로 | — | 조율 opus, 판정·변경 sonnet, 대조·기록 haiku | 같음 |

## 5. 세 프로젝트에서 가져온 것

| 출처 | 가져온 것 | 템플릿 위치 |
|---|---|---|
| config-tc | Director 지침, agent 매칭 표, 승인 게이트, 10줄 반환 형식, 자격증명 규칙, settings deny, `sop_template.md`, `arch_template.md` ①~⑧ 순서 | `CLAUDE.md`, `.claude/rules/*`, `.claude/settings.json`, `sop/` |
| patch-flow | `llm-guidelines.md`(코딩 전에 생각하기, 단순성, 외과적 변경, 목표 기반 실행, 언어 혼용 기준), README 구성(배경·목표·문서 구성·진행 순서·이해관계자·용어), 번호 붙인 SOP 문서 | `.claude/rules/coding.md`, `README.md` |
| popcon | 세션 기록(`.claude/session-logs/<프로젝트>-<날짜>.md`). agent·rules 구성은 없음 | `CLAUDE.md`의 "기록" 절 (선택) |
| CWPP | 단계 게이트, 해시로 재승인 강제, 리뷰 판정 3단계와 2차 확인, 보호 파일 패치 흐름, 여러 세션 협업 규칙 | `.harness/`, `.claude/agents/reviewer.md`, `.claude/rules/approval.md` |
