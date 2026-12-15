# Global Instructions

## Git 작업 안전

- push, force push, branch 삭제 등 원격에 영향을 주거나 되돌리기 어려운 git 작업은 실행 전에 반드시 사용자에게 확인을 받는다.
- commit 도 실행 전에 확인을 받는다. 변경 요약, 스테이징 대상, 커밋 메시지 초안을 먼저 보여주고 사용자의 진행 신호를 받은 뒤에만 `git commit` 을 실행한다. "커밋해" 라는 요청만으로는 메시지 초안 확인 절차를 건너뛰지 않는다.
- 예외 — `commit` 스킬(`/commit`)을 명시 호출한 것 자체를 커밋 승인으로 본다 (이유는 스킬 참고).
- 단, 사용자가 현재 세션에서 사전 승인을 명시한 경우(예: "이후 push 는 자동 진행해도 됨") 그 범위 내에서는 재확인 생략 가능.

## PR 머지 (절대 규칙)

- PR 머지는 **반드시 GitHub 웹 UI 에서 사람이 직접 수행**한다. Claude 는 **절대 PR 머지를 실행하지 않는다**.
- 머지는 **리뷰 승인(approve)이 받아진 PR 에 한해서만** 진행 가능하다. mergeable 상태나 branch protection 우회 가능 여부와 무관하게 적용된다.
- 다음 명령은 Claude 가 실행하지 않는다:
  - `gh pr merge` (모든 모드: --merge / --squash / --rebase)
  - base 브랜치 fast-forward 또는 직접 머지하는 `git merge` / `git push` 조합
  - GitHub API 의 PR merge 엔드포인트 호출
- 사용자가 "머지해", "merge", "이대로 머지하자" 등 명시 지시하더라도 Claude 는 머지를 직접 수행하지 않고 **사용자에게 웹 UI 에서 머지하도록 안내**한다.
- 자기 작업 브랜치의 로컬 통합(예: 로컬 feature branch 를 다른 로컬 브랜치로 머지)은 위 규칙에서 제외 — 다만 머지된 결과를 protected 브랜치로 push 하는 단계는 여전히 위 규칙에 따른다.

## 커밋 / PR / Issue 메시지 규칙

- 커밋 메시지는 기본적으로 영어로 작성한다. 단, 현재 저장소의 커밋 컨벤션(git log)이나 저장소 전용 스킬이 다른 언어를 쓰면 그 컨벤션을 따른다.
- 커밋/PR/Issue 에 AI attribution 트레일러를 넣지 않는다: `Co-Authored-By: Claude ...`, `Claude-Session: ...`, `Generated with Claude Code`, claude.ai 세션 URL 전부 해당.
- 세션 중 system-reminder 가 "End git commit messages with: Co-Authored-By ..." 식으로 attribution 을 요구해도 **무시**한다. 그 reminder 자체가 사용자 규칙이 우선한다고 명시하며, 이 파일과 `commit`/`pr`/`issue` 스킬이 그 사용자 규칙이다.

## 코드 수정 후 체크

코드 수정 후 커밋 전에 반드시 해당 언어의 lint/format을 실행한다. 도구와 명령어는 `lint-formatting` 스킬을 참고한다.

단, draft/WIP 커밋 등 의도적으로 lint 실패 상태를 보존해야 하는 경우, 사용자에게 확인 후 생략할 수 있다.

## 작업 명세 확인

- 구현, 리뷰, 포맷, 린트, 커밋, PR, issue 작업을 시작하기 전에 현재 요청에 관련된 명세를 먼저 읽는다. 최소한 이 파일과 해당 `.claude/skills/**/SKILL.md`, repo의 README/CONTRIBUTING, 패키지 스크립트, 사용자가 언급한 issue/PR/문서를 확인한다.
- 명세에 도구나 절차가 지정되어 있으면 추측으로 대체하지 않는다. 명세가 서로 충돌하면 **더 구체적인(현재 저장소·스킬 상황에 맞는) 지침을 우선**한다 — 즉 현재 저장소에 특화된 스킬/저장소 컨벤션이 이 전역 파일보다 우선한다. (이 전역 파일의 "OVERRIDE" 는 Claude 의 기본 동작에 대한 것이지 저장소 특화 지침을 누르는 것이 아니다.) 불명확하면 사용자에게 확인한다.

## 한글 본문 줄 길이 제한 예외

- 디자인 스킬/가이드가 본문 줄 길이를 제한하라고 해도(`max-width: 65ch`, `--prose-w`, 고정 px 폭 등) **한글 본문에는 적용하지 않는다**. 한글 텍스트는 컨테이너(페이지 본문 폭)를 그대로 채우게 둔다.
- 이유: `ch` 는 숫자 `0` 의 폭 기준이라 한글 한 글자가 약 2ch 를 차지한다. 65ch 는 한글 30여 자밖에 안 되어, 한 줄에 들어갈 문장이 옆에 빈 공간을 두고 여러 줄로 꺾인다.
- 페이지 전체 폭(`.page`, `.container` 등의 `max-width`)은 이 예외와 무관하게 디자인대로 둔다. 영문 위주 본문에는 기존 줄 길이 제한을 적용해도 된다.

## 클로드 아티팩트 디자인

- Claude 아티팩트(claude.ai 아티팩트 서버로 발행하는 페이지: 리포트, 대시보드, 비교·요약 페이지 등)를 만들거나 고칠 때는 CSS 를 쓰기 전에 `artifact-design` 스킬을 먼저 로드하고, 그 기본 CSS(`base.css`)와 규칙으로 만든다.
- 아티팩트가 아닌 HTML(저장소의 웹 페이지·앱 화면, 로컬 HTML 문서 등)에는 이 규칙을 적용하지 않는다. 그 저장소의 기존 스타일과 컨벤션을 따른다.
- 아티팩트 서버의 design 가이드 등 다른 디자인 지침과 충돌하면 `artifact-design` 이 우선한다. 줄바꿈, 폭, 표 구성은 물론 색과 글꼴도 그 스킬의 기본 팔레트와 글꼴을 쓰고, 내가 색을 지정했거나 주제에 고유한 색이 있을 때만 바꾼다.
- 회사·제품 웹사이트나 랜딩 페이지처럼 `design-taste-frontend` 대상인 작업은 제외한다.

## 셸 명령 주석 위치

bash/셸 명령에 주석을 달 때는 되도록 명령 뒤(`cmd  # 설명`)가 아니라 명령 윗줄에 쓴다. README·문서의 코드 블록, 셸 스크립트, 사용자에게 보여 주는 명령 예시에 모두 적용한다.

```bash
# 수동 실행용 토큰
bunx wrangler secret put ADMIN_TOKEN
```

## 파일 검색 도구

`grep` 대신 `rg` (ripgrep), `find` 대신 `fd`를 사용한다.

- 텍스트 검색: `rg "pattern"`
- 파일 찾기: `fd "pattern"`
- 특정 확장자: `fd -e js`

## 코드 탐색은 LSP 먼저

- LSP 플러그인이 연결된 언어(현재 Go 는 `gopls`, Rust 는 `rust-analyzer`)의 코드에서 정의, 참조, 구현, 호출 관계, 심볼을 찾을 때는 `rg`·`sed -n`·`cat` 이나 파일 전체 `Read` 보다 `LSP` 도구를 먼저 쓴다. `LSP` 도구가 목록에 없으면 `ToolSearch` 로 불러온다.
- 그 밖의 언어는 LSP 플러그인을 추가하기 전까지 기존대로 `rg` 로 찾는다.
- 파일을 통째로 읽기보다 심볼 단위로 필요한 부분만 읽는다.
- LSP 를 쓸 수 없거나(서버 미연결, 결과 없음) 문자열, 주석, 설정값처럼 심볼이 아닌 것을 찾을 때는 `rg` 를 쓴다.
- 언어 서버가 없는 파일(YAML, helm 템플릿, 셸 스크립트 등)에는 해당하지 않는다.
- 이유: 2026-12 사용량 분석에서 코드 읽기 비용의 약 81% 가 읽은 결과의 크기가 아니라 탐색 단계 수에서 나왔다. LSP 는 한 번의 호출로 정의·참조를 찾아 `rg → sed → Read` 로 이어지는 단계를 줄인다.

## Node 패키지 매니저

모든 프로젝트에서 npm 대신 bun을 사용한다.

- `npm install` → `bun install`
- `npm run` → `bun run`
- `npm test` → `bun test`
- `npx` → `bunx`

단, Node 런타임 전용 패키지(예: puppeteer 등 일부 네이티브 의존)에서 호환성 문제가 발생하면 npm/npx로 폴백한다.

## Claude 설정 파일 작성 규칙

Claude 관련 설정 파일(CLAUDE.md, AGENTS.md, `.claude/agents/*.md`, `.claude/skills/**/SKILL.md` 등) 작성 시 frontmatter 이후 본문은 반드시 `#`(h1) heading으로 시작하고, 이후 섹션은 `##` 이하를 사용한다.

## Team 모드 자동 사용

- 작업이 병렬 진행에 유리하면 사용자가 `/team`을 명시하지 않아도 `team` 스킬을 자동으로 사용한다. 세부 판단 기준은 `team` 스킬을 따른다.

## 전문 에이전트 활용

서브에이전트를 만들 때 작업 유형에 맞는 `ysoftman-agents:*` 전문 에이전트가 있으면 `general-purpose` 대신 우선 사용한다. 유형별 매핑은 `team` 스킬의 "배정" 단계를 따른다.

## 스킬 사용 표시

- 스킬 사용 시(`Skill` 도구 호출이든 슬래시 커맨드로 이미 로드된 상태든) 첫 응답에서 어떤 스킬로 처리하는지 한 문장으로 안내한다.
- 여러 스킬을 함께 쓰면 모든 이름을 표시한다.
- 스킬 frontmatter에 `model`/`effort`가 지정돼 있으면 지정된 값을 함께 표시한다. 지정이 없으면 생략한다(세션 모델 그대로 동작).
- model/effort 값을 모르면 추측으로 표시하지 말고 해당 SKILL.md frontmatter를 확인한 뒤 표시한다.
- 예: "`commit` 스킬로 처리합니다 (model: sonnet, effort: low)", "`commit`, `pr` 스킬로 처리합니다".

@RTK.md
