# plugin 적용 범위 (ponytail · attention-span · grill-me)

근거: `docs/harness/plugin-application.md`. 프로젝트 `.claude/settings.json`의 `enabledPlugins`로 켠다. 사용자 전역 설정은 바꾸지 않는다.

## agent별 model
| agent | model | ponytail | grilling |
|---|---|---|---|
| main-agent | opus (`settings.json` `"model"`) | 적용 | 적용 |
| investigator | sonnet | — | 사실 확인 담당 |
| implementer | sonnet | 적용 | — |
| reviewer | sonnet (사용자 결정 2026-12-29: opus에서 되돌림) | — | — |
| reporter | haiku | — | — |

- B 자식 세션은 `spawn.sh`가 agent 파일의 `model:`을 `--model`로 넘긴다. `--agent`만으로는 `settings.json`의 `"model": "opus"`가 쓰일 수 있다.
- grilling 라운드 중 사실 확인은 investigator(sonnet)에 위임한다. 일반 agent로 위임하면 main의 opus를 물려받는다.

## 적용 표
| plugin | 구성 | main-agent | A 내부 sub-agent | B 자식 세션 | 사용자 보고 |
|---|---|---|---|---|---|
| `ponytail@ponytail` 5.3.3 | hook: SessionStart, SubagentStart, UserPromptSubmit / skill `ponytail*` | 적용(코드·설정 변경 시) | `implementer`만(`PONYTAIL_SUBAGENT_MATCHER=^implementer$`) | `implementer`만. 다른 역할은 `spawn.sh`가 `--settings`로 끔 | 끝의 "건너뛴 것·위험" 한두 줄은 "필요한 결정"이나 결과 마지막 줄에 넣는다 |
| `attention-span@attention-span` 0.12.0 | output style 3개, skill `attention-kind`·`rundown`·`spartan`·`tldr`, command `/style`. 모두 사용자만 호출(`disable-model-invocation`) | 사용자가 부를 때만 | 해당 없음 | 해당 없음 | 출력 스타일은 사용자 전역 설정(Technical Brief)을 그대로 쓴다. `/style`로 바꾸지 않는다. 사용자는 `/attention-span:tldr`로 `result.md`나 리뷰 파일을 줄여 볼 수 있다 |
| grill-me (`mattpocock-skills@mattpocock` 1.3.2, 이 PC에 설치된 것을 씀) | `grill-me`(사용자만 호출) → `grilling`(모델 호출 가능) | spec 단계의 clarify, 리뷰 "불가" 뒤 재설계 | **사용하지 않음** | **사용하지 않음** | 질문 라운드 형식(❓ Q번호 + ➡️ 추천)으로 묻는다 |

## ponytail
- 반환 형식이 우선한다. ponytail의 마무리 줄은 5줄 반환의 "결과"나 "필요한 결정" 줄에 넣고, 형식 밖에 덧붙이지 않는다.
- 간소화는 코드·설정 변경에만 적용한다. 버전·해시·경로·오류 문구, 판정, 승인 범위는 줄이거나 생략하지 않는다.
- 승인된 tasks 범위를 넓히지도 좁히지도 않는다. 범위 밖 정리·리팩터링은 하지 않는다.
- **같은 프로젝트 폴더의 세션은 ponytail 모드를 하나만 공유한다**(마지막에 쓴 값이 이김). B 자식 세션이 같은 폴더에서 모드를 바꾸면 main과 A 계층 implementer의 모드도 함께 바뀐다. 그래서 같은 폴더에서 띄우는 자식 세션은 ponytail을 끄고 띄운다. worktree 세션은 폴더가 달라 모드를 따로 가진다.
- "stop ponytail", "normal mode", `/ponytail <단계>`는 사용자만 쓴다. agent는 모드를 바꾸지 않는다.
- ledger(`~/.config/ponytail/band/<project>.csv`)는 프로젝트 밖에 쓰인다. `webhookUrl`은 설정하지 않는다(외부 전송 없음).

## grill-me / grilling
- **main-agent만** 쓴다. 자식·동료 세션은 사용자와 직접 대화하지 않으므로 grilling을 시작하지 않는다. 모호하면 `status.json`에 `blocked`를 쓰고 main에 돌려준다.
- 쓰는 때:
  - spec 단계에서 모호한 점을 결정할 때(CWPP의 "specify → clarify")
  - 리뷰가 "불가"이고 설계를 바꿔야 할 때
  - 사용자가 "grill"을 요청할 때
- 사실 확인은 사용자에게 묻지 않고 investigator(A 계층)에 위임한다. 결정만 사용자에게 묻는다.
- 결정된 내용은 `work/<작업>/spec.md`의 "결정" 절에 적는다. frontier가 비고 사용자가 확인하면 spec 승인을 요청한다. grilling 중에는 다음 단계로 가지 않는다.
