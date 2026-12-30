# 03. plugin 적용 검증 (ponytail · attention-span · grill-me)

검증 일자 2026-12-29. 대상은 이 PC에 설치된 plugin 소스입니다.
- `~/.claude/plugins/cache/ponytail/ponytail/5.3.3`
- `attention-span/attention-span/0.12.0`
- `mattpocock/mattpocock-skills/1.3.2`

## 1. 결론

| 항목 | 반영 전 | 반영 후 |
|---|---|---|
| 템플릿·문서에 언급 | 0건 (`grep -rn -iE 'ponytail\|attention\|grill'`) | `.claude/rules/plugins.md`, `settings.json`, `spawn.sh`, `CLAUDE.md`, `conventions.md` |
| 충돌 1 | B 자식 세션에 ponytail이 그대로 주입되고, 같은 폴더의 모드 공유 때문에 main의 모드까지 바뀔 수 있음 | `spawn.sh`가 implementer가 아닌 역할은 `--settings`로 ponytail을 끄고 띄움 |
| 충돌 2 | grilling은 모델이 스스로 호출할 수 있는데, 자식 세션은 사용자와 대화하지 않음 | grilling은 main 전용으로 정함. 자식 세션은 `blocked`로 돌려줌 |

## 2. 근거

### 2.1 ponytail 5.3.3
- `hooks/claude-codex-hooks.json`이 거는 훅:
  - `SessionStart`(matcher `startup|resume|clear|compact`) → `ponytail-activate.js`
  - `SubagentStart` → `ponytail-subagent.js`
  - `UserPromptSubmit` → `ponytail-mode-tracker.js`
- `PONYTAIL_SUBAGENT_MATCHER`는 **`SubagentStart`에서만** 읽는다(`ponytail-subagent.js`). `claude --agent <역할>`로 띄운 B 자식 세션은 sub-agent가 아니라 독립 세션이라서 `SessionStart`로 기본 모드(`full`)가 주입된다. matcher로는 막을 수 없다.
- 모드 상태는 `CLAUDE_PROJECT_DIR`의 sha256을 키로 한 파일에 저장된다(`ponytail-runtime.js` 40~74행). 주석에 "sessions in the SAME repo still share one mode … last write wins"라고 적혀 있다. 그래서 같은 폴더의 자식 세션이 모드를 바꾸면, main의 `SubagentStart`가 읽는 모드도 바뀐다.
- 기본 모드를 정하는 순서: `PONYTAIL_DEFAULT_MODE` 환경변수 → `config.json`의 `defaultMode` → `full`(`ponytail-config.js`). hc는 호출한 쪽의 환경변수를 자식에게 넘기지 않는다(hc 매뉴얼 "The caller's identity is not forwarded"). 그래서 환경변수 대신 `claude --settings '{"enabledPlugins":{"ponytail@ponytail":false}}'`로 plugin을 끄는 방식을 골랐다. plugin이 꺼지면 훅이 돌지 않으므로 모드 파일도 쓰지 않는다.
- 주입되는 규칙(`full`, 2859자)은 "답의 끝에 건너뛴 것·위험 한두 줄을 붙인다"를 요구한다. 그래서 5줄 반환 형식과의 우선순위를 정해 둘 필요가 있다. config-tc `conventions.md` "간소화 plugin" 절에서 정한 규칙을 그대로 가져왔다.

### 2.2 attention-span 0.12.0
- 구성: `output-styles/` 3개, `skills/` 4개(`attention-kind`, `rundown`, `spartan`, `tldr`), `commands/style.md`. 훅과 MCP는 없다.
- skill 4개 모두 `disable-model-invocation: true`라서 agent가 스스로 호출할 수 없다. 사용자에게 보고하는 형식에만 영향을 준다.
- 사용자 전역 `~/.claude/settings.json`에 `"outputStyle": "Technical Brief"`가 있다. B 자식 세션도 같은 출력 스타일로 뜬다. 자식은 결과를 파일에 쓰고 한 줄만 보고하므로 영향이 작다.

### 2.3 grill-me (mattpocock-skills 1.3.2, upstream)
- `grill-me`: `disable-model-invocation: true`. 본문은 "Call the Skill tool with "grilling"" 한 줄이다.
- `grilling`: 모델이 호출할 수 있다("Use when … uses any 'grill' trigger phrases").
  - 설계 결정을 트리(design tree)로 보고 라운드마다 질문하며, 질문마다 추천 답을 붙인다.
  - "Finding facts is your job … dispatch a sub-agent", "Do not act on it until the user confirms".
  - 하네스와 맞는 점: 사실 확인은 investigator에게 맡기고, 결정은 사용자에게 묻고, 확인을 받은 뒤 spec 승인으로 넘어간다.
- 출처: `mattpocock-skills@mattpocock`(사용자 결정 2026-12-29). 이 PC에 이미 설치되어 있으므로(`~/.claude/plugins/cache/mattpocock/mattpocock-skills/1.3.2`, 사용자 전역 활성) 프로젝트 `enabledPlugins`에 같은 이름으로 켠다.

## 3. model 관점 (사용자 결정 2026-12-29: reviewer = sonnet, opus에서 되돌림)

| agent | model | ponytail | grilling | 비고 |
|---|---|---|---|---|
| main-agent | opus | 적용 | 적용 | 사용자와 대화하는 유일한 세션 |
| investigator | sonnet | — | 사실 확인 담당 | grilling의 "dispatch a sub-agent"를 받는 곳. 일반 agent로 보내면 opus를 물려받음 |
| implementer | sonnet | 적용 | — | |
| reviewer | sonnet | — | — | 한때 opus로 정했다가 sonnet으로 되돌림 |
| reporter | haiku | — | — | |

- `claude --agent`의 설명은 "Agent for the current session"뿐이라 frontmatter의 `model`이 세션에 쓰이는지 확인되지 않았다. 그래서 `spawn.sh`가 `--model <frontmatter model>`을 명시한다.
- `claude --effort <level>`도 있으나 지금은 지정하지 않는다.

## 4. 계층별 적용 흐름

```
사용자 ──(grill-me / grilling 라운드)──▶ main-agent ──▶ spec.md "결정" 절 ──▶ ! approve.sh spec
                                           │
                                           ├─ A: Agent(investigator)   사실 확인 (ponytail 없음)
                                           ├─ A: Agent(implementer)    ponytail 주입 (matcher)
                                           ├─ A: Agent(reviewer=sonnet, reporter=haiku) ponytail 없음
                                           ├─ B: spawn implementer --worktree   ponytail 켜짐 (폴더가 달라 모드 분리)
                                           └─ B: spawn reviewer 등   --model(frontmatter) + --settings로 ponytail 끔
main-agent ──(Technical Brief, 5줄 반환을 모아 판정·결정만)──▶ 사용자   (/attention-span:tldr은 사용자가 선택)
```

## 5. 확인 안 함

- `claude --settings '{"enabledPlugins":{…:false}}'`가 프로젝트 `settings.json`의 `true`보다 우선하는지 실제로 확인하지 않았다. 문서상 우선순위는 명령줄 인자 > 프로젝트 설정이다(추정). 자식 세션을 처음 띄울 때 `/plugin` 목록이나 ponytail 상태줄로 확인한다.
- worktree를 쓰지 않는 B implementer는 main과 같은 폴더라서 모드 파일을 공유한다. 둘 다 `full`이면 문제가 없다. 사용자가 main에서 모드를 바꾸면 자식의 모드도 바뀐다.
