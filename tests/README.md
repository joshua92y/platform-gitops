# tests/ — validate 검사 스크립트와 자기검사 (T033)

required check `validate`가 부르는 검사 본체와 그 자기검사(무엇이 어떤 순서로 도는지는 아래 「CI 배선 상태」). 정본은 모노레포 `specs/003-platform-foundation/contracts/gitops-repo.md`(§validate.yml · §validate.yml ExternalSecret 검사 · §sync-wave 단일 표 · §ClusterSecretStore 5개 · §이름·인증 규약 · §이미지·승격)와 `contracts/network-policy.md`(네임스페이스 표 14개 · 정책 세트 · 외부 egress 규칙 형식 · 포트 출처 각주)다. 계약과 스크립트가 어긋나면 계약을 먼저 고친다.

## CI 배선 상태 — `validate.yml`이 이 검사들을 부른다(T047 G2 · G3 · G5)

`.github/workflows/validate.yml`의 job `validate`(= ruleset `main`의 required check 이름)가 **main을 향한 PR**과 main push에서 아래 순서로 돈다(다른 브랜치를 base로 한 PR에서는 돌지 않는다 — 아래 「base는 봇이 고른다」). 스텝 하나라도 실패하면 check가 실패하고 머지가 막힌다. 순서의 이유와 입력 규칙(`${{ }}` 값은 `env:`로만 넘긴다 · `VALIDATE_SKIP_TOOLS` 등 스위치 변수는 어디에도 두지 않는다)의 정본은 워크플로 머리 주석이다. 같은 워크플로의 job `render-diff` · `render-comment`는 required check가 아니다(아래 「렌더링 diff PR 코멘트」). job `classify` · `gate` · `prod-approval`은 승인 관문이고 그중 `prod-approval`이 두 번째 required check다(아래 「승인 관문」). 승격 PR을 여는 `.github/workflows/promote.yml`도 이 절에 적는다(아래 「prod 승격」).

| 순서 | 스텝 | 이벤트 | 실행되는 코드 |
|---|---|---|---|
| 1 | checkout(`fetch-depth: 0` · `persist-credentials: false`) | PR · push | 액션(SHA 고정) |
| 2 | 경로 lint — `bash tests/validate.base.sh --only-author`(검사 6만) | PR만 | **main의 스크립트** — 러너가 가져온 `origin/main`의 끝에 있는 `tests/validate.sh`를 `git show`로 꺼낸 사본(`pull_request.base.sha`가 아니다 — PR이 말하는 base는 확인에만 쓴다: base ref가 `main`이 아니거나 base 커밋이 main의 이력 위에 없으면 실패). diff 기준도 `origin/main`의 끝이다. PR 쪽 코드가 한 줄도 돌기 전에, 러너에 원래 있는 git · bash · coreutils만으로 돈다 |
| 2b | 자기검사 대상 판정 | PR · push | 워크플로 파일 안의 인라인 스크립트(git · bash만 · PR 쪽 코드를 실행하기 전). main push는 항상 돌리고, PR은 `origin/main`의 끝과 head의 merge-base ↔ head에서 `tests/` 또는 `.github/` 아래가 바뀐 경우에만 돌린다(출력 `selftest=run|skip` — 숫자로 읽히지 않는 낱말이다. 식에서 없는 출력은 0으로 읽히므로 `0`·`1`을 쓰면 출력이 없을 때 자기검사가 조용히 꺼진다). 판정에 실패하면(merge-base를 못 구함 · 둘 이상) 돌리는 쪽으로 넘어진다 |
| 3 | 도구 설치 — kustomize v5.8.1 · yq v4.53.6 · gitleaks 8.30.1 · kubeconform v0.8.0 · helm v4.3.0(linux arm64) | PR · push | 워크플로 파일 안의 인라인 스크립트(저장소의 스크립트를 부르지 않는다). 받은 파일마다 sha256 대조, 설치 뒤 버전 대조 — 어긋나면 실패 |
| 4 | 전체 검사 — `bash tests/validate.sh`(검사 0–17) | PR · push | PR 쪽 스크립트. PR 이벤트에서는 `PR_AUTHOR`·`PR_AUTHOR_ID`·`PR_SENDER`·`PR_SENDER_ID`·`VALIDATE_HEAD_SHA`를 넘기고, 기준 커밋 `VALIDATE_BASE_SHA`는 본문이 `origin/main`의 끝에서 정한다(스텝 2와 같은 기준 — 검사 6이 한 번 더 돈다 · 무해). push에서는 작성자와 발신자가 모두 비어 검사 6은 대상 없음이다 — push 이벤트에도 `sender`는 있지만 넘기지 않는다(작성자 없이 발신자만 가면 검사 6이 입력이 어긋났다고 보고 FAIL한다) |
| 5 | 자기검사 — `bash tests/validate.tests.sh` | **main push는 항상 · PR은 2b가 고른 경우만** | PR 쪽 스크립트. 러너가 넣는 `CI=true`로 부분 실행을 거부하고 도구 누락(helm 포함)을 실패로 본다. 4 **뒤에** 둔다 — 자기검사가 픽스처 아래 `charts/`에 풀어 둔 차트를 4의 검사 8(gitleaks 파일 스캔)이 훑지 않게. (T075 보정 2026-11-18) 케이스가 약 300개로 늘어 job `validate`의 `timeout-minutes`를 15에서 30으로 올렸다(GP-1 리뷰 G1A-6 — 첫 CI에서 시간 초과로 한 바퀴를 버리지 않게 · 실측이 쌓이면 다시 줄인다) |
| 6 | gitleaks 액션 — 커밋 히스토리 스캔 | PR · push | 액션(SHA 고정 — 액션이 자기 gitleaks를 받아 쓴다) |

- **main 쪽 스크립트로 도는 것은 스텝 2 하나다.** 4·5는 PR 쪽 스크립트라 PR이 검사를 고치면 그 PR에서는 고친 검사가 돈다 — 사람 PR은 리뷰가, 봇 PR은 스텝 2가 막는다(봇이 `apps/*/overlays/dev/kustomization.yaml`의 digest 줄 밖을 건드리면 — `tests/`·`.github/` 포함 — main의 규칙으로 FAIL). 스텝 2가 첫 검사 스텝인 이유도 같다: PR 쪽 코드가 `.git`이나 작업 트리를 먼저 바꿀 수 없게.
- 스텝 2의 사본(`tests/validate.base.sh`)은 저장소 루트 판정 때문에 `tests/` 안에 둔다(아래 「T047 필수 조건」). 자리에 이미 있는 파일·심볼릭 링크를 먼저 지우고(`tests/` 자체가 링크면 실패 — PR이 그 이름으로 `/dev/null` 링크를 넣어 두면 사본이 거기로 쓰이고 빈 스크립트가 exit 0으로 끝난다), 끝나면 성공·실패와 무관하게 지운다(남으면 4의 검사 8이 훑는다 — 못 지우면 실패). base SHA가 전체 커밋 ID가 아니거나, base 커밋에 스크립트가 없거나(`git show` 실패), 사본이 비었으면 실패다 — 조용히 건너뛰지 않는다. base 커밋의 스크립트가 `--only-author`를 모르면(T047 G1 이전의 main) 인자 오류(exit 2)로 실패한다.
- 설치한 도구는 `$RUNNER_TEMP/bin`에 두고 PATH 맨 앞에 붙인다. 4는 시작할 때 다섯 도구가 그 경로로 풀리는지 확인한다(러너 이미지의 다른 `yq` 등이 먼저 잡히면 실패). kubeconform 스키마 캐시는 `$RUNNER_TEMP/kubeconform-cache`다(4·5가 공유 — 실행 사이에는 보존하지 않는다).
- **base는 봇이 고른다**(T047 G2 리뷰 — 실험으로 재현): 봇은 `bump/**`에 임의 내용을 쓸 수 있으므로, 검사 스크립트를 무력화한 브랜치를 **base로** 잡은 PR을 열 수 있다. 워크플로가 `pull_request.base.sha`의 스크립트를 쓰던 때에는 그 PR에서 봇의 스크립트가 "base 스크립트"로 돌아 통과했고, 성공한 check는 head 커밋에 붙으므로 같은 head를 main으로 향하게 하면 required check가 채워졌다. 지금은 ①워크플로가 main을 향한 PR에서만 돌고 ②스텝 2가 base ref를 한 번 더 확인하며 ③스크립트와 diff 기준을 `origin/main`의 끝에서 가져온다. ruleset의 required check는 출처를 GitHub Actions로 고정한다(`integration_id`).
- **동시 실행**: PR은 같은 PR의 옛 실행을 취소한다(취소된 실행은 check를 채우지 못한다). **main push 실행은 서로 취소하지 않는다** — "봇 PR의 검사 스크립트는 main push에서 검증한다"가 성립하려면 main의 실행이 끝까지 돌아야 한다. main 실행의 실패는 머지를 막지 못한다(이미 머지된 뒤다) — 커밋의 상태 표시로 드러나므로 머지한 사람이 확인한다(알림은 관측 태스크에서 다룬다).
- **사람 PR의 check가 봇 때문에 실패했을 때**: 봇이 사람의 PR을 닫았다 다시 열면 이벤트 발신자가 봇이라 스텝 2가 FAIL하고 그 커밋의 check가 실패로 남는다(의도한 동작이다 — 봇이 건드린 PR을 통과시키지 않는다). 복구는 **사람이** 그 PR을 다시 열거나 새 커밋을 push하는 것이다(재실행은 같은 이벤트로 돌므로 결과가 같다).
- **봇은 값만 바꾼다 — 첫 `images` 항목은 사람 PR이 만든다**: 스텝 2는 제자리 교체만 허용하므로, dev overlay에 `images` 항목이 아직 없을 때 봇이 그 블록을 **추가**하는 PR은 FAIL한다. pod의 overlay를 처음 만드는 PR(사람)이 첫 digest까지 넣는다.
- **렌더링 diff PR 코멘트(T047 G3 · 계약 §validate.yml 7) — required check가 아니다.** 같은 워크플로의 job 둘이 PR 이벤트에서 `validate`가 **성공한 뒤에만** 돈다(실패해도 머지를 막지 않는다 — 판정은 `validate`가 한다). 운영자가 머지 전에 "이 PR이 클러스터에 무엇을 바꾸는가"를 보는 수단이고, prod 승격 PR은 이 코멘트를 확인한 뒤 머지한다 — 코멘트가 없거나 · `render-diff`가 실패했거나 · 코멘트 머리의 PR head가 PR의 최신 커밋이 아니면 머지하지 않는다. 로직은 모두 워크플로 파일 안의 인라인 스크립트다(봇은 `.github/workflows/`를 못 바꾸지만 `tests/` · `.github/actions/` · `.github/scripts/`는 바꿀 수 있다).

  | job | 조건 · 권한 | 스텝 | 실행되는 코드 |
  |---|---|---|---|
  | `render-diff` | `needs: validate` · PR 이벤트만 · job 권한 `contents: read`뿐 | 1 checkout(`fetch-depth: 0` · `persist-credentials: false`) → 2 도구 설치(kustomize · yq · helm — `validate` 스텝 3과 같은 버전 · sha256) → 2b 두 job의 도구 값 대조(워크플로 파일에서 읽어 어긋나면 실패) → 3 렌더와 비교 → 4 아티팩트 `render-diff`(`body.md` · `full.diff` · 7일 보존) → 5 job 요약 | 인라인 스크립트 + 액션(SHA 고정). PR의 매니페스트를 `kustomize build --enable-helm`으로 렌더한다 — 쓰기 권한이 없는 job이다 |
  | `render-comment` | `needs: render-diff` · 같은 저장소 브랜치의 PR만 · job 권한 `pull-requests: write`뿐(`contents`도 없다) | 1 아티팩트 `render-diff` 받기 → 2 코멘트 달기 | 인라인 스크립트 + 액션(SHA 고정). **체크아웃하지 않고 PR의 내용을 처리하지 않는다** — 쓰기 토큰을 가진 job이 PR이 고른 내용을 렌더하지 않게 권한을 나눴다(`pull_request_target`은 쓰지 않는다) |

  - **비교의 두 쪽**: main = 러너가 가져온 `origin/main`의 끝(`git worktree`로 꺼낸다 — 스텝 2와 같은 기준이고 `pull_request.base.sha`가 아니다), PR = 체크아웃된 merge ref.
  - **대상**: 두 쪽 kustomization 디렉터리의 합집합(`tests/validate.sh`의 열거와 같은 규칙 — 세 파일 이름 · 루트 `tests/` · `.git/` · 경로에 `/charts/`가 든 곳 제외. 한쪽에만 있으면 빈 렌더와 비교해 새 디렉터리 · 디렉터리 삭제로 나온다) + directory source 경로(두 쪽 Application — `clusters/**/apps/*.yaml` · `bootstrap/root-app.yaml` — 의 `spec.source.path` 중 kustomization이 없는 곳 — 오늘은 `clusters/oci-k3s/apps`). directory source는 그 디렉터리 바로 아래의 `*.yaml` · `*.yml` · `*.json`(Argo CD가 읽는 파일 — README는 뺀다)을 파일마다 `diff -uN`과 같은 방식으로 비교한다. 경로는 실제 경로(`realpath`)로 풀어 저장소 루트 아래가 아니면(경로 중간의 심볼릭 링크가 루트 밖을 가리키면) 읽지 않고 렌더 실패로 적는다 — 경로 끝이 심볼릭 링크이거나 디렉터리가 아닌 경우도 같다. 그 디렉터리 안의 파일이 심볼릭 링크면 따라가지 않고 링크라는 사실만 적는다. 한쪽에만 kustomization이 있는 `source.path`(directory source ↔ kustomization 전환)는 없는 쪽을 directory source로 읽어 kustomization 렌더와 비교하고, 표에 `(directory source → kustomization)` · `(kustomization → directory source)`로 적는다 — 두 형식의 diff에는 서식 차이(kustomize가 키를 정렬한다 · 파일 이름 주석 줄)가 섞이므로 무엇이 바뀌었는지는 객체 목록으로 본다.
  - **본문(`body.md`)의 모양**: 첫 줄 표식 `<!-- render-diff:validate -->` → 머리(비교한 main 끝 · PR head · 렌더한 merge ref의 짧은 SHA, 실행 기록 링크, 대상 · 바뀐 · 렌더 실패 디렉터리 수) → 변경이 없으면 `렌더 변경 없음` 한 줄(문서만 바꾼 PR), 있으면 요약 표(디렉터리 · 추가 · 삭제 · 변경 객체 수 · diff 줄 수(+/−) · 렌더 상태 — 정상 · 새 디렉터리 · 디렉터리 삭제 · main 쪽 실패 · PR 쪽 실패 · 양쪽 실패 · 경로 없음(양쪽))와 디렉터리별 `<details>`(바뀐 객체 목록과 unified diff). `경로 없음(양쪽)`은 Application의 `source.path`가 두 쪽 어디에도 없는 경우다 — 머리의 대상 수에 들어가므로 표에도 행으로 싣는다(머리에 그 수를 따로 적는다). diff를 싣지 못한 행(Secret이 든 YAML을 읽지 못함 · diff 오류)은 줄 수를 `—`로 적는다. 객체 비교는 렌더를 문서로 나눠 `apiVersion` · `kind/namespace/name`과 문서 내용(JSON)을 맞추고, 목록에는 `` `kind/namespace/name` (`apiVersion`) ``로 적는다(같은 식별자가 여럿이면 나온 순서로 `#2` · `#3` — apiVersion만 다른 두 객체는 따로 맞추고, apiVersion이 바뀐 객체는 삭제 + 추가로 나온다). 렌더가 실패한 디렉터리는 오류 앞 5줄을 싣고 넘어간다(스텝은 경고만 남기고 통과한다 — 렌더 실패의 판정은 `validate`의 검사 1).
  - **PR이 고른 글자**: diff와 렌더 오류는 코드 울타리 안에만 둔다 — 울타리는 내용의 가장 긴 백틱 연속보다 길다(내용 안의 백틱 3개 줄 · `</details>` · 표식이 울타리를 닫거나 해석되지 않는다). 울타리 밖에 두는 디렉터리 · 객체 이름은 `[A-Za-z0-9_.:@+=,~-]`(경로와 apiVersion은 `/`도) 밖의 바이트를 `%XX`로 바꿔 인라인 코드로 싣는다(백틱 · 개행 · `<` · `|` 포함 — 객체 이름도 YAML에서 풀린 원래 바이트 기준이라 개행은 `%0A`다). 탭 · 개행 밖의 제어 문자는 지운다. 렌더 스텝은 PR이 고른 글자를 표준 출력에 찍지 않는다(워크플로 명령 해석 방지).
  - **크기 한도**: 본문이 60000바이트를 넘으면 디렉터리별 diff 전문을 빼고 요약 표 + 바뀐 객체 목록만 남기며 "전문은 이 실행의 아티팩트 `render-diff`에 있다"를 적는다. 그래도 넘으면 객체 목록을 디렉터리마다 앞의 N개(1000 · 500 · 200 · …)로 자르고 자른 사실을 적고, 그래도 넘으면 요약 표만, 마지막으로 머리만 남긴다(조용히 자르지 않는다). 전문 `full.diff`는 객체 목록 · 렌더 오류 · diff를 전부 담는다.
  - **Secret**: 렌더(또는 directory source 파일)에 `data` · `stringData` · `metadata.annotations`가 있는 `kind: Secret` 맵(List 안 포함)이 있으면 그 디렉터리는 두 쪽 모두 그 값(어노테이션은 전부 — `kubectl.kubernetes.io/last-applied-configuration`에는 값이 통째로 들어간다)을 `Secret 객체 — 값 생략`으로 바꾼 뒤(키는 남긴다) 비교해 본문 · 전문 어디에도 값이 실리지 않는다. 그 디렉터리의 diff는 yq가 다시 쓴 사본끼리의 diff다(원문과 서식 · 따옴표 · 들여쓰기가 다를 수 있다). 값만 바뀐 Secret은 객체 목록에 "값만 바뀌었다"로 나온다(값은 싣지 않는다). **Secret이 아닌 kind에 든 값(ConfigMap에 넣은 Secret 문서 · ExternalSecret의 `template.data` 등)은 가리지 않는다** — 그런 값이 저장소에 들어오지 않게 하는 것은 gitleaks(검사 8 · 스텝 6)다.
  - **코멘트 달기**: 받은 `body.md`를 믿지 않는다 — 일반 파일(심볼릭 링크 아님) · 1–65000바이트 · 첫 줄이 표식이 아니면 코멘트를 달지 않고 실패한다. 본문은 `jq -n --rawfile`로 JSON을 만들어 `gh api --input`으로 보낸다(명령줄 인자로 넘기지 않는다). PR 번호 · 저장소 이름은 `env:`로 받고 형식을 확인한다. 그 PR의 이슈 코멘트를 전부(페이지 넘김 포함) 읽어 **작성자가 `github-actions[bot]`이고 본문이 표식으로 시작하는** 것 중 가장 오래된 하나를 PATCH로 갱신하고, 없으면 POST로 만든다 — PR마다 코멘트 하나다. 다른 계정이 표식을 넣은 코멘트는 건드리지 않고, 조건에 맞는 것이 둘 이상이면 하나만 갱신하고 경고를 남긴다(지우지 않는다). `GH_TOKEN`은 이 스텝의 env에만 있다.
  - **포크 PR**: 토큰이 읽기 전용이라 `render-comment`가 돌지 않는다 — `render-diff`가 job 요약에 본문 전체를 남긴다(같은 저장소 PR의 job 요약에는 머리와 요약 표만).
  - **도구 값**: `render-diff` 스텝 2의 버전 · sha256은 `validate` 스텝 3의 값을 그대로 옮긴 것이다 — 두 job의 값을 함께 바꾼다(스텝 2b가 워크플로 파일에서 두 값을 읽어 어긋나면 실패한다).
  - **한계**
    - 코멘트는 `validate`가 **성공한 뒤에만** 달린다 — 검사가 실패한 PR에는 렌더 비교가 없다. `render-diff`가 실패하면 코멘트가 갱신되지 않아 **이전 커밋의 코멘트가 남는다** — 코멘트 머리의 PR head SHA가 PR의 최신 커밋과 같은지 본다.
    - main 쪽 기준은 **실행 시점의** `origin/main` 끝이다. PR 브랜치가 뒤처져 있으면 PR 쪽(merge ref)에 main의 새 변경이 없어 그 변경이 diff에 거꾸로 섞여 보인다 — ruleset이 브랜치를 main 최신으로 요구하므로(strict) 머지 직전에는 같다.
    - 렌더는 `kustomize build`이지 Argo CD가 실제로 적용한 결과가 아니다 — Application이 source를 덮어쓰지 않는다는 검사 7.4(`spec.source`의 kustomize · helm · directory 설정 · multi-source · hydrator 금지)가 둘을 같게 만든다. 클러스터의 라이브 상태와의 차이(수동 변경 · drift)는 보이지 않는다.
    - 포크 PR에는 코멘트가 없다(job 요약만).
- helm 차트를 쓰는 컴포넌트는 렌더에 네트워크가 필요하다(차트 저장소). 렌더 한도는 디렉터리마다 60초(+ 정리 10초)이고 job 한도는 25분이다 — 네트워크를 쓰는 helm 디렉터리가 PR 쪽 · main 쪽 모두 한도에 걸려도 (PR 쪽 수 + main 쪽 수) × 70초 + 여유 ≥ 3분 안에 끝나도록 정한 값이라(T082 뒤 8 + 8 = 18분 40초 · SP-1 끝 예상 9 + 9 = 21분) job이 끝까지 돌고, 내려받기가 실패한 디렉터리는 렌더 실패 행으로 코멘트에 실린다. **차트 저장소 장애가 그보다 길게 job을 붙잡아 job 한도를 넘기거나 `render-diff`가 다른 까닭으로 실패하면 코멘트가 갱신되지 않고 이전 커밋의 코멘트가 남는다** — 코멘트 머리의 PR head SHA를 본다. helm 디렉터리를 더하는 PR이 이 한도를 다시 계산한다(워크플로의 `render-diff` `timeout-minutes` 주석).
    - **kustomization 디렉터리도 directory source 경로도 아닌 파일의 변경은 보이지 않는다** — `bootstrap/root-app.yaml` · `tests/` · `.github/` · 문서 등(그런 파일만 바꾼 PR은 "렌더 변경 없음"이다 — Application의 `source.path`를 바꿔 대상 경로가 달라지는 경우만 그 경로가 표에 나온다). 그 변경은 PR의 파일 diff로 본다.
    - **비결정 렌더는 감지하지 않는다** — 차트가 렌더마다 난수 · 시각 · 새 인증서를 넣으면 파일이 그대로여도 그 디렉터리가 바뀐 것으로 나온다(오늘의 차트 넷은 결정적이다).
    - Secret 값은 어디에도 싣지 않으므로 값의 **내용**이 어떻게 바뀌었는지는 보이지 않는다(바뀌었다는 사실만). directory source는 `*.yaml` · `*.yml` · `*.json`만 본다(`.jsonnet`은 평가하지 않는다).
  - **실측**: 로컬(Windows · Git Bash) 렌더와 비교 스텝 약 40–70초(대상 30개 × 두 쪽 · helm 차트 네 개 내려받기 포함). 러너 실측(2026-09-30 · PR #38): `render-diff` 14초(렌더·비교 8초 — 로컬의 약 1/5) · `render-comment` 5초 · 코멘트 「렌더 변경 없음」(대상 30 · kustomization 29 · directory source 1).
- **승인 관문 `prod-approval`(T047 G5 · 계약 §validate.yml 8 · 결정 D7 · T075 넓힘 — 사용자 결정 UD-14 2026-11-17과 그 보완) — 두 번째 required check.** 운영 렌더를 건드린 PR은 운영자가 승인해야 머지된다. 경로 성분 단위로 다섯 갈래다(`<pod>` · `<이름>`은 성분 하나, 「자체와 그 아래」는 어느 깊이든): `apps/<pod>/overlays/prod` · `apps/<pod>/base`(자체와 그 아래) · `clusters/oci-k3s/apps/<이름>-prod.yaml`(`.yml` 포함 — 파일 이름 = Application 이름은 validate 14.0이 강제한다) · `clusters/oci-k3s/projects` · `bootstrap/argocd`(자체와 그 아래 — AppProject 정의와 그것을 base로 포함해 적용하는 Argo CD 부트스트랩). 보완(T075 보정 2026-11-18 — GP-1 리뷰 G1B-2): `clusters/oci-k3s/apps` 아래의 경로 가운데 바로 아래의 `*.yaml` · `*.yml` 파일도 `README.md`도 아닌 것(kustomization 파일 — 세 이름 · 대소문자 무관 · 다른 확장자 · 하위 디렉터리 — validate 11.6과 같은 집합)도 `need`다(그런 파일이 root의 directory source를 kustomize 렌더로 바꾸거나 `.json` Application으로 `*-prod.yaml` 판정을 비켜 간다). T075 이전에는 `apps/<pod>/overlays/prod` 하나였다. ruleset(main)은 승인 수 0 · bypass 없음이므로, Environment `production`(필수 검토자 = 운영자 · `prevent_self_review: false` · `can_admins_bypass: false`(관리자 우회 없음 — 운영자가 UI에서 끈다: 「Allow administrators to bypass configured protection rules」 해제. 2026-09-30 원격 값은 아직 기본값 `true`) · 배포 브랜치 정책 없음 · 시크릿 없음)의 승인이 봇(App) 토큰이 스스로 채울 수 없는 조건이다. 로직은 워크플로 파일 안의 인라인 스크립트다.

  | job | 조건 · 권한 | 하는 일 |
  |---|---|---|
  | `classify` | PR 이벤트만 · job 권한 `contents: read`뿐 · 5분 | checkout(`fetch-depth: 0` · `persist-credentials: false`)만 하고 **PR 쪽 코드를 실행하지 않는다**(러너의 git · bash만). `origin/main`의 끝과 PR head의 merge-base ↔ head의 변경 경로(`git diff --name-only -z --no-renames --no-ext-diff --no-textconv --ignore-submodules=none` — `-z`라 경로 글자를 인용하지 않고 그대로 받는다)에 위 다섯 갈래 중 하나가 있으면 `need`, 없으면 `skip`(판정 함수 `is_gated` — 자기 시험은 `validate.tests.sh`의 `classify-*` 케이스가 이 스텝의 `run:` 글자를 yq로 꺼내 임시 git 저장소에서 그대로 돌린다). main 끝을 못 구하거나 · head가 체크아웃에 없거나 · merge-base가 정확히 하나가 아니거나(교차 이력) · diff가 실패하면 `need`(fail-closed). 판정 · 이유 · 걸린 경로(허용 글자 밖의 바이트는 `%XX` — 파일 이름은 PR이 고른 글자다)를 job 요약에 남긴다 |
  | `gate` | `needs: [validate, classify]` · `approval != 'skip'` · `environment: production` · 권한 없음 · 5분 | Environment의 검토자가 승인해야 시작되는 빈 job(`echo` 한 줄). `if`에 상태 함수가 없어 `validate`가 성공한 뒤에만 승인을 요청한다(`validate` · `classify`가 실패 · 취소되면 돌지 않는다). 출력이 비어도 `!= 'skip'`은 참이다(fail-closed) |
  | `prod-approval` | `needs: [validate, classify, gate]` · `always()` · PR 이벤트만 · 권한 없음 · 5분 | `validate`와 `classify`가 `success`이고, `need`면 `gate`가 `success`, `skip`이면 `gate`가 `skipped`일 때만 exit 0 — 그 밖(빈 값 · `failure` · `cancelled` · 알 수 없는 값)은 `::error::` 한 줄과 exit 1. 판정을 job 요약에 남긴다 |

  - **머지가 막히는 모양**: 승인 전에는 `gate`가 `waiting`이고 `prod-approval` job이 만들어지지 않아 check가 보고되지 않는다 → 머지가 막힌다. 거절하면 `gate`가 실패하고 `prod-approval`이 실패한다(2026-09-29 시험 워크플로 실측 PR #35–#37 — 거절 = 실패 · 승인 = 성공 · 운영 경로를 건드리지 않으면 승인 없이 성공. 시험 워크플로는 약 20초였고, 실제 배선에서는 `validate`가 끝난 뒤에 판정한다). 승인 · 거절은 실행 · 사람 · 코멘트와 함께 이력으로 남는다.
  - **push 이벤트(main)에서는 셋 다 돌지 않는다** — `classify` · `prod-approval`은 `if`가 PR 이벤트만 받고, `gate`는 `classify`가 건너뛰어 건너뛴다.
  - **`classify`를 `validate`와 나눈 이유**: `validate`는 PR 쪽 코드(`tests/validate.sh` · `validate.tests.sh`)를 실행한다 — 같은 job에서 판정하면 그 코드가 판정의 재료(`.git` · 작업 트리 · `GITHUB_ENV`로 뒤 스텝에 넘기는 환경 변수)를 바꿀 수 있다. `classify`는 PR 쪽 코드가 한 줄도 돌지 않는 러너에서 판정한다.
  - **ruleset**: `.github/ruleset-main.json`의 required check에 `{context: prod-approval, integration_id: 15368}`을 더했다(선언은 PR, 적용은 운영자). 적용 뒤 운영 렌더를 건드린 PR의 「승인 전 머지 거부 · 승인 뒤 머지」는 T075 GP-1 #62(2026-11-19)에서 관찰 — 승인 전 PR BLOCKED · `gate` WAITING → 운영자 `pending_deployments` 승인 → `prod-approval` 성공 → 머지(`permissions: {}` + `environment: production` — #63 · #64도 같다). (T075 정정 2026-11-20 — 이전 문구 「(선언은 PR, 적용은 운영자 — 적용 뒤 운영 렌더를 건드린 PR로 「승인 전 머지 거부 · 승인 뒤 머지」를 한 번 잰다)」)
  - **에이전트 규칙**: 승인 API(`…/actions/runs/<id>/pending_deployments` · `…/actions/runs/<id>/approve`)는 `gh pr merge`와 같은 운영자 전용 명령이다.
  - **한계**
    - 관문 범위는 위 다섯 갈래와 보완 하나다(T075 — 사용자 결정 UD-14와 그 보완: base 사본 · prod Application이 운영 렌더를 바꾸고, `projects/kustomization.yaml`의 patch · 다른 프로젝트 파일 · `bootstrap/argocd`가 prod AppProject를 바꿀 수 있어 넓혔다 · 2026-11-18 GP-1 리뷰 G1B-2: `clusters/oci-k3s/apps`에 kustomization 파일 · 비-YAML 파일 · 하위 디렉터리를 더하는 PR이 `*-prod.yaml` 판정을 비켜 갈 수 있어 보완했다. 대가 = base 사본 · 프로젝트 · Argo CD 부트스트랩 PR마다 승인 한 번 · 봇 dev bump는 그대로 `skip`). **남는 관문 밖**(받아들인 위험 — 계약 §validate.yml 8과 같은 글): `platform/**` · `platform-*` Application · `tests/` · `.github/` · 문서 · dev overlay · dev Application 변경 PR(받아들인 위험). `platform/**` · `platform-*` Application은 admin 등가다(argocd ns · AppProject · ClusterRoleBinding · jt-prod) — D7로 관문 밖이다. 이 길을 좁히는 검사(7.1 · 7.5 · 13.7 · 14.0 파일 결합)는 PR 코드라, 같은 PR에서 검사 코드를 고치면 지나간다(`tests/` · `.github/` 관문 밖). 예: 14.0의 파일 결합을 끄고 prod Application을 `-prod`가 아닌 파일에 두는 PR · 7.1 · 7.5 · 13.7을 끄고 `platform-argocd`의 path를 `platform/argocd`로 돌리는 PR. 그 변화는 렌더링 diff 코멘트로 본다.
    - 판정은 대소문자를 구분한다(`overlays/PROD` · `-PROD.yaml`은 관문 밖 — 단 `clusters/oci-k3s/apps`의 kustomization 파일 이름은 대소문자 무관으로 need) — 그런 경로가 운영 렌더가 되지 못하게 하는 것은 검사다: 앱 Application의 `source.path`는 7.1이 소문자 `apps/<pod>/overlays/<env>`로, 파일 이름은 14.0이 `metadata.name`(소문자 `<pod>-<env>`)과 같게 묶고, 14.0 끝(T075 보정 2026-11-18)이 project `dev` · `prod` Application의 이름을 `^(.+)-<project>$`로 묶는다(이름과 무관하게 — `evil.yaml`에 project prod · 이름 evil이면 FAIL). prod Application 파일은 T075 GP-2(#63 · 2026-11-19)가 만들었다 — `clusters/oci-k3s/apps/<pod>-prod.yaml`(지금 `identity-admin-prod.yaml` 하나 · T075 정정 2026-11-20 — 이전 문구 「prod Application 파일은 T075가 만든다」).
    - App이 Environment의 검토자가 될 수 없어 승인할 수 없다는 것은 **문서 근거**다 — App 토큰으로 승인 API를 부르는 실측은 T115.
    - `gate`의 `permissions: {}` + `environment: production` 조합은 T075 GP-1 #62(2026-11-19)에서 관찰 — 승인 전 PR BLOCKED · `gate` WAITING → 운영자 `pending_deployments` 승인 → `prod-approval` 성공 → 머지(#63 · #64도 같다 — 계약이 요구하는 「승인 전 머지 거부 · 승인 뒤 머지」 · 2026-09-29 시험 워크플로는 권한 설정 없이 쟀다). (T075 정정 2026-11-20 — 이전 문구 「러너에서 아직 재지 않았다(2026-09-29 시험 워크플로는 권한 설정 없이 쟀다) — ruleset 적용 뒤 첫 측정(계약이 요구하는 「승인 전 머지 거부 · 승인 뒤 머지」)에서 함께 확인한다」)
- **prod 승격 `promote.yml`(T047 G5 · 계약 §이미지·승격 · 결정 D8)** — `workflow_dispatch`(입력 `pod`) · job `promote` 하나(`ubuntu-24.04-arm` · 10분 · job 권한 `contents: write` + `pull-requests: write`뿐 · 같은 pod의 실행은 한 번에 하나 — 뒤 실행은 기다린다(기다리는 실행은 하나까지 — 아래 「한계」)). 운영자가 main에서 실행한다(main이 아닌 ref에서 dispatch하면 스텝 3이 실패한다). 스텝: 1 checkout(`ref: main` · `fetch-depth: 0` · **`persist-credentials: true`** — push에 job 토큰을 쓴다. PR 쪽 코드를 실행하지 않는 job이다) → 2 yq 설치(`validate` 스텝 3과 같은 버전 · sha256 — 함께 바꾼다. 이 값은 `render-diff` 스텝 2b의 대조 밖이다) → 3 승격(인라인 스크립트):
  ① 입력 검증(`^[a-z][a-z0-9-]{0,62}$` · `apps/<pod>/overlays/{dev,prod}/kustomization.yaml`이 저장소 안의 일반 파일 — 경로 중간의 심볼릭 링크는 실제 경로 대조로 거부) ② dev overlay에서 `newName: ghcr.io/joshua92y/<pod>` 항목의 digest(정확히 하나 · `sha256:<64hex>`) ③ **`gh attestation verify oci://ghcr.io/joshua92y/<pod>@<digest> --owner joshua92y`를 먼저** 한다 — 실패하면 끝(브랜치 · PR 없음 · 출력 앞 40줄을 job 요약에) ④ prod overlay의 같은 항목: 없으면 실패(첫 항목은 사람 PR이 만든다) · 같으면 `::notice::`와 exit 0(브랜치 · PR 없음) · 다르면 `digest: sha256:<old>`가 든 줄이 정확히 하나이고 경로 lint의 digest 줄 형식인지 본 뒤 그 줄의 64자리 hex만 바꾸고 확인한다(`git diff --numstat`이 그 파일 하나 `1 1` · `-`/`+` 줄이 hex 밖에서 같음 · 다시 읽은 digest가 새 값 하나) ⑤ 커밋(작성자 · 커미터 `github-actions[bot]` · 메시지 `promote(<pod>): <old 앞 12자> → <new 앞 12자>` · 본문에 dev digest와 실행 기록 링크) → 브랜치 `promote/prod-<pod>-<sha7>`이 원격에 없으면 push ⑥ `gh pr create`(제목 `promote(<pod>): <new 앞 12자>` · 본문은 파일 — dev digest · attestation 요지 · 실행 기록 · 운영자 할 일) — **auto-merge를 걸지 않는다** ⑦ PR을 연 직후 `git ls-remote`로 브랜치 끝이 자기 커밋인지 확인한다 — 다르면 PR을 닫고(코멘트를 달지 못하면 코멘트 없이 닫고, 그것도 실패하면 경고) 브랜치를 지운 뒤(`git push origin --delete` — 실패하면 경고하고 계속한다) 실패한다. 닫기 코멘트와 job 요약에 「브랜치 끝이 워크플로가 올린 커밋이 아니다 — 이 PR을 다시 열지 말고, 이 PR의 대기 중인 검사 실행을 승인하지 않는다」와 닫기 · 삭제 결과를 남긴다.
  - **토큰**: 전부 워크플로 토큰(`GITHUB_TOKEN`)이다 — App 토큰을 쓰지 않는다(App으로 열면 작성자가 봇이라 검사 6에 걸리고, lint를 넓히면 토큰 탈취 시 prod가 사람 없이 머지된다). PR 작성자는 `github-actions[bot]`(ID 41898282)이고 검사 6의 봇 목록 밖이다.
  - **승인 대기**: 워크플로 토큰이 연 PR의 검사 실행은 `action_required`로 만들어지고 check가 0개다 — 운영자가 실행을 승인하면 같은 실행의 attempt 2로 돈다(2026-09-30 실측 PR #40). 워크플로 토큰이 PR을 만들려면 저장소 설정 "Allow GitHub Actions to create and approve pull requests"가 켜져 있어야 한다(2026-09-30 운영자 적용). 승격마다 사람이 하는 일: 승격 실행 · 검사 실행 승인 · 렌더링 diff 코멘트 확인 · 관문 승인 · 머지.
  - **남는 틈**: `promote/**`는 App도 쓸 수 있다(루트 `README.md` 「ruleset 근거」). ⑦ · 발신자 판정 · 관문이 좁히고, 워크플로가 브랜치를 올리고 PR을 열어 ⑦로 확인하기까지 몇 초 사이에 App 토큰으로 커밋을 끼워 넣는 것이 남는다(받아들인 위험). 승격 PR에 다른 커밋이 들어오면(발신자가 App이라 `validate`가 실패한다) PR을 닫고 다시 열지 말고 브랜치를 지운다 — 다시 열면 발신자가 사람이 되어 App의 커밋이 사람 규칙으로 검사된다.
  - **한계**
    - PR 생성이 실패하면 올린 브랜치가 남는다 — 다시 돌리려면 운영자가 그 브랜치를 지운다.
    - prod overlay의 digest 줄은 경로 lint 형식(`digest: sha256:<64hex>` — 따옴표 · 줄 끝 주석 없음)이어야 한다 — 아니면 ④에서 실패한다. 검사 4a는 digest **값**만 보므로 따옴표 · 줄 끝 주석이 든 prod overlay도 `validate`를 통과한다(후속에서 validate가 digest 줄 형식을 검사한다).
    - 같은 digest가 prod overlay의 두 항목(다른 `newName`)에 있으면 `digest: sha256:<old>`가 든 줄이 둘이라 승격이 실패한다 — 정당한 배치여도 그렇다(후속: 고른 항목의 줄로 좁힌 교체).
    - `newName` 없이 `name`만 쓴 images 항목은 승격 대상이 아니다 — ② · ④는 `newName: ghcr.io/joshua92y/<pod>`로 항목을 고르므로 「항목 없음」으로 실패한다(검사 4a는 통과한다).
    - 같은 pod의 대기 실행은 하나까지다 — 실행이 도는 동안 dispatch가 둘 더 오면 셋째가 기다리던 둘째를 취소한다(`cancel-in-progress: false`는 도는 실행만 지킨다).
    - 승격을 **끝까지 돌려 본 것은 아니다**(identity-admin dev의 첫 이미지는 T074 봇 bump(#60 — 그 전제인 첫 `images` 항목은 T074 사람 seed #59) · prod의 첫 항목은 T075 사람 seed(GP-3 #64 — 그때의 dev digest)라 GP-3 머지 시점(dev digest = prod digest인 동안)에 돌리면 ②가 통과하고, ③이 통과하면(러너에서 job 토큰으로 도는지는 T115가 처음 확인한다) ④가 「할 일 없음」(exit 0)으로 끝난다 · 첫 실제 승격 PR은 다음 dev bump 뒤 · 승격 실연은 T115 · T075 정정 2026-11-20 — 이전 문구 「오늘 pod의 overlay는 빈 뼈대 — 첫 이미지는 T074, 승격 실연은 T115」). 이 워크플로는 로컬 사본(가짜 `gh` · bare 원격)으로만 검증했다 — `gh attestation verify`가 이 job의 토큰 · 권한으로 러너에서 도는지, ⑦의 브랜치 삭제가 GitHub에서 워크플로 토큰으로 되는지(이미 없는 브랜치의 삭제를 서버가 받는지 포함)도 T115에서 처음 확인한다.
- **아직 CI가 하지 않는 것**
  - 스키마 캐시 보존(`actions/cache`) — 넣지 않았다. 캐시 없이도 전체 검사가 35초라 얻을 것이 적다.
- **러너 실측(ubuntu-24.04-arm · 캐시 없음)**: 2026-09-29(검사 0–10 · 자기검사 122 케이스) — 경로 lint 1초 · 도구 설치 2초 · 전체 검사 **35초** · 자기검사 **184초** · gitleaks 히스토리 3초 · job 전체 약 3분 48초. 2026-09-30(검사 0–13 · 자기검사 164 케이스 · PR #42) — 전체 검사 **37초** · 자기검사 **278초** · job 전체 약 5분 20초. 자기검사를 건너뛰는 PR(스텝 2b가 `skip`)의 `validate` job은 **41초**다(2026-09-30 PR #40). 같은 검사가 Windows · Git Bash에서는 전체 검사 약 10분 · 자기검사 약 1시간이다(프로세스 생성 비용) — **로컬은 영향 받는 케이스만 돌리고(`VALIDATE_TESTS_ONLY`) 전체 판정은 CI가 맡는다.** 각 run 스텝은 스텝 이름 · 시작·종료 시각(UTC) · 초 · exit를 job 요약에 한 줄씩 남긴다.
- **자기검사를 PR마다 돌리지 않는 이유**: 봇의 dev bump PR은 required check가 끝나야 자동 머지되므로 검사 시간이 그대로 배포 지연이다(dev bump → sync 5분 이내가 목표다). 봇은 `tests/`를 고칠 수 없으므로(스텝 2) 봇 PR의 검사 스크립트는 main의 것과 같고, 그것은 main push에서 이미 검증됐다. 검사를 고치는 PR(`tests/` · `.github/`)은 항상 자기검사를 거친다.
- 로컬 실행(아래 「실행」)은 여전히 PR 전 1차 확인 수단이다 — CI는 같은 스크립트를 부를 뿐이다.
- 이 사실은 **여기 한 곳에만** 적는다. 다른 README·주석은 이 절을 가리킨다. 그중 배선 전 상태("CI가 아직 보지 않는다 · 실행 수단은 PR 전 로컬 실행뿐")를 적은 문장(예: `bootstrap/argocd/argocd-cm.yaml` 머리 주석의 「통제 현황(실측 2026-09-09)」)은 G2 이전의 기록이다 — 이 절이 우선한다.

| 파일 | 역할 |
|---|---|
| `validate.sh` | 검사 본체. 검사 순서·코드는 파일 머리 주석(tasks.md T033 문면 순서). sync-wave·네임스페이스·정책 세트·포트 각주·ClusterSecretStore 표 · 차트 저장소 허용 목록(`HELM_CHART_TABLE`) · 권한 경계 기준선(`RBAC_*`) · images 항목의 허용 키(`IMG_ENTRY_KEYS`) · 앱 렌더 검사의 pod 표와 딸린 표 · 금지 env · AppProject 허용 · 금지 목록 · 앱 Application 꼴(`APP_*` — T075)은 이 파일 안의 단일 사본이 유일한 정본 사본이다 |
| `validate.tests.sh` | 자기검사. `fixtures/<case>/`마다 `validate.sh --root`를 돌려 기대 exit·메시지를 단언한다. 검사 6의 SHA 경로(merge-base ↔ HEAD · 교차 이력 · 이름 변경 · hunk 모양 · 제자리 교체 · submodule · textconv · git 밖 `--root`)와 도구 없는 PATH 케이스는 `tests/.tmp/`에 임시 git 저장소·심 디렉터리를 만들고 시작·종료 때 지운다(`.gitignore` 대상 — `--root`가 저장소 안이어야 해서 저장소 안에 둔다). T075의 앱 렌더 · 7.1 · 7.5 · 13.7 케이스(부정 픽스처 이름 = 설계 D9 표의 이름)도 `tests/.tmp/<케이스>`에 positive의 부분 사본 + 변이(JSON6902 패치 하나 · `yq -i` · 파일 하나)로 만든다(아래 「검사 3.9 · 13.7 · 14」). 승인 관문 `classify`의 자기 시험(`classify-*`)은 워크플로의 `run:` 글자를 yq로 꺼내 `tests/.tmp/classify`의 임시 git 저장소에서 돌린다. (T080) 검사 15.0 받기의 함수 하네스(`ak-tgz-*`)는 `validate.sh`의 함수를 글자 그대로 떼어 `tests/.tmp/ak-tgz-driver.sh`로 만들고 가짜 `curl`(`tests/.tmp/ak-tgz-bin/`)로 돌린다 |
| `fixtures/positive/` | 계약을 만족하는 최소 완전 트리(exit 0) — 새 검사를 추가하면 이 트리도 통과해야 한다. (T075) `clusters/oci-k3s/apps`는 Application 파일마다 하나(파일 24개 · 이름 = 파일 이름 — 14.0) · `apps/identity-admin/base`는 모노레포 `apps/identity-admin/deploy/base` 9파일의 바이트 사본(pod 표 정확 일치 — 3.9 · 14.1–14.4)이고 overlays dev · prod는 꼴만 맞는 저엔트로피 자리 값(dev `0`… · prod `1`… · prod `ACCESS_AUD_ADMIN` `2`… — 14.4 dev ≠ prod)을 JSON6902로 넣는다 · `clusters/oci-k3s/projects`(AppProject dev · prod — 13.7 통과 갈래) |
| `fixtures/<code>/` | 검사 항목별 부정 픽스처(각 항목이 실제로 FAIL 코드를 내는 최소 예시). 비밀처럼 보이는 값은 넣지 않는다(gitleaks 실패 케이스는 "대상 0개"로 만든다) |
| `fixtures/author/*.diff` | 검사 6(봇 작성자 경로 lint) 입력 |

## 실행

```bash
bash tests/validate.sh                 # 실제 트리(tests/ 제외). 도구 없으면 fail-closed(설치 안내 후 exit 1)
VALIDATE_SKIP_TOOLS=1 bash tests/validate.sh   # 로컬 부분 검증: 없는 도구가 필요한 검사만 SKIP(요약에 "불완전" 표시)
bash tests/validate.tests.sh           # 픽스처 자기검사(도구가 없으면 자동으로 SKIP 모드; yq는 필수)
VALIDATE_TESTS_REQUIRE_TOOLS=1 bash tests/validate.tests.sh   # CI(CI=true도 동일): 도구 누락 시 SKIP 모드로 내려가지 않고 exit 1
VALIDATE_TESTS_ONLY='^(positive|app-source-)' bash tests/validate.tests.sh   # 부분 실행: 케이스 이름이 bash 확장 정규식에 맞는 것만
PR_AUTHOR='<login>' PR_AUTHOR_ID=<id> PR_SENDER='<login>' PR_SENDER_ID=<id> VALIDATE_BASE_SHA=<base> VALIDATE_HEAD_SHA=<head> bash tests/validate.sh --only-author   # 작성자 검사(검사 6)만: 봇 판정은 작성자와 이벤트 발신자 둘 다, 도구 불필요, diff는 merge-base ↔ head, 요약 「결과(작성자 검사만 실행): …」
```

**부분 실행(`VALIDATE_TESTS_ONLY`)은 반복 작업용이다 — PR·과제 마무리 판정은 필터 없는 전체 실행으로 한다.** 필터를 주면 이름이 맞지 않는
케이스는 validate를 돌리지 않고 건너뛰며(마지막 `root-outside-repo-rejected`도 같다. 임시 git 저장소를 만드는 블록을 통째로 건너뛸 때도
그 케이스들을 건너뜀으로 센다 — 어떤 필터든 건너뜀 N + 실행 M = 전체 케이스 수), 요약 줄이
`== 자기검사 요약(부분 실행 — 필터 '<정규식>' · 건너뜀 N): M 케이스, 실패 K ==`로 바뀌어 부분 실행임을 드러낸다. 맞는 케이스가 0개이거나
정규식이 틀리면 exit 1이다(빈 실행을 통과로 읽지 않는다). 필터가 비어 있으면 출력·종료 코드는 필터가 없던 때와 같다. 케이스 이름은
`validate.tests.sh`의 `run_case` 첫 인자다(검사 코드가 아니다 — 예: `app-source-`·`rel-scoped-`·`pol-webhook-src-`·`author-`). 바꾼 검사에
걸리는 케이스와 `positive`를 함께 고르면 된다.

필요 도구: `yq`(mikefarah v4) · `kustomize` · `kubeconform` · `gitleaks` (+ `helm`은 helmCharts가 있는 kustomization에만 — 자기검사의 `fixtures/pol-port`·`fixtures/rel-scoped/{typo-key,typo-parent,cloudflared,env-vars}`는 helm과 **네트워크**(차트 pull)가 필요하다. 풀린 차트는 픽스처 아래 `charts/`에 남고 `.gitignore` 대상이다. 검사 12의 `helm-src-{repo,version,legacy,block}`은 helm도 네트워크도 쓰지 않고(걸린 kustomization은 렌더하지 않는다), 임시 트리 케이스 `helm-src-argocd-*`·`helm-src-root-no-argocd`·`helm-src-chartsdir`은 helm만 쓴다 — 로컬 차트를 인플레이트 캐시 자리에 미리 둔다. 검사 13의 `rbac-*`는 kustomize만 쓴다 — helm도 네트워크도 쓰지 않는다. (T080) 검사 15의 `ak-*` 사례는 kustomize만 쓰는 렌더 사본이고, helm 사례 다섯
`ak-helm-guard` · `ak-chart-pin` · `ak-chart-pin-nover`(변이 사례 — `ak-chart-pin` 트리) · `helm-src-authentik-allow` · `pol-port-authentik`은 helm과 **네트워크**(차트 pull —
픽스처 아래 `charts/`에 풀어 두면 pull은 건너뛴다)가 필요하며, 그중 렌더가 되고 기록값 행이 있는 셋(`ak-chart-pin` · `helm-src-authentik-allow` · `pol-port-authentik`)은
검사 15.0이 `curl`로 `https://charts.goauthentik.io/index.yaml`과 그 판의 tgz(오늘 `github.com` → `release-assets.githubusercontent.com` 리다이렉트)를 받는다
(`ak-chart-pin-nover`는 기록값 행이 없어 받기 전에 FAIL) — `curl`은 머리의 도구 줄에 싣지 않고 15.0이 그때 찾는다). 15.0 차트 캐시 사례 `ak-chart-cache-tracked` ·
`ak-chart-cache-untracked`도 helm과 네트워크를 쓴다 — `tests/.tmp/ak-cache/`의 사본 트리에는 원본 픽스처의 `charts/`를 옮기지 않으므로 늘 pull하고, `untracked`는
15.0 tgz 대조까지 받는다(`tracked`는 받기 전에 FAIL · `ak-chart-cache-unreadable`은 kustomize만). 15.0 받기의 함수 하네스 `ak-tgz-*`는 helm ·
kustomize · 네트워크를 쓰지 않는다 — `validate.sh`의 함수를 글자 그대로 떼어 `tests/.tmp/ak-tgz-bin/curl`(가짜 — 시나리오의 index · tgz 파일을 돌려준다)로 부른다(도구는
yq · `sha256sum`(없으면 `shasum`)과 기본 셸 도구뿐). CI(`validate.yml` — 「CI 배선 상태」)는 helm을 포함한 다섯 도구를 sha256 핀으로 설치하고, PR 이벤트에서 `PR_AUTHOR`·`PR_AUTHOR_ID`·`PR_SENDER`·`PR_SENDER_ID`·`VALIDATE_BASE_SHA`·`VALIDATE_HEAD_SHA`를 넘긴다. 자기검사를 `CI=true`(또는 `VALIDATE_TESTS_REQUIRE_TOOLS=1`)로 돌리면 helm도 도구 게이트에 들어간다 — 없으면 케이스를 돌리기 전에 exit 1이다(로컬에서 두 스위치 없이 돌리면 helm 케이스만 "도구 없음" 단언으로 바뀐다). kubeconform 스키마 캐시는 `${TMPDIR:-/tmp}/kubeconform-cache`(`VALIDATE_KUBECONFORM_CACHE`로 변경 — CI는 `$RUNNER_TEMP/kubeconform-cache`) — 저장소 밖 임시 경로이며 저장소에 파일을 남기지 않는다. 검사 1의 CRD 스키마는 **저장소 렌더에 나온 `CustomResourceDefinition`에서 파생한 스키마가 1순위**이고 렌더에 없는 kind만 datreeio 카탈로그로 폴백한다(T053 · 계약 §validate.yml 1 · 2026-10-13 개정 — 스키마 출처가 라이브에 적용되는 차트 버전과 항상 같다). 파생 파일(`<group>/<kind 소문자>_<version>.json` — datreeio 카탈로그와 같은 배치)은 `${TMPDIR:-/tmp}/validate-crd-schemas.*`(mktemp · 저장소 밖 · 실행 뒤 EXIT trap으로 삭제)에 둔다 — 바꾸는 환경변수는 없다.

## 규칙

- `validate.sh`는 `--root` 트리와 명시적으로 넘긴 diff 파일을 검사한다. 저장소 밖에는 kubeconform 스키마 캐시, 검사 1의 CRD 파생 스키마, 15.0 · 16.0 · 17.0의 차트 대조용 임시 파일을 둔다. CRD 파생 스키마는 실행이 끝날 때, `index.yaml`과 tgz는 대조가 끝날 때 지운다. kustomize의 `--enable-helm`은 `<kustomization>/charts/`에 차트를 풀며 이 캐시는 `.gitignore` 대상이다. 검사에는 클러스터 자격이나 비밀 값이 필요하지 않다.
- 검사를 추가·변경하면: 부정 픽스처 1개 + `validate.tests.sh` 단언 + `fixtures/positive/` 통과를 함께 갱신한다. **예외(T075)**: 검사 3.9 · 7.1 · 7.5 · 11.6 · 11.7 · 13.7 · 14.x(와 검사 1 「네트워크 없는 렌더」의 심 케이스)의 부정 사례는 커밋하는 픽스처 디렉터리 대신 `validate.tests.sh`가 `tests/.tmp/<케이스>`에 만든다(positive의 앱 부분 사본 · 빈 트리 + 변이 하나 — 결함이 변이 한두 줄이라 디렉터리 100개를 커밋하지 않는다). 케이스 이름 = 설계 D9 표의 부정 픽스처 이름 · 리뷰 재현 이름이고, 단언 규칙(고유 `+[FAIL]` · `-[PASS] <코드>` · 다른 새 코드의 `-[FAIL]` — `AP_ALL`)은 위와 같다. (T080) 검사 15.0의 받기 판정(URL · 응답 갈래)도 픽스처 디렉터리 대신 함수 하네스(`ak-tgz-*` — `tests/.tmp/ak-tgz/<케이스>`의 시나리오 파일 + 가짜 `curl`)로 본다. (T098) 검사 17의 부정 사례도 `tests/.tmp/mon/<사례>`에 렌더 사본(`fixtures/mon-render/ok`) + 변이로 만든다(아래 「검사 17」).
- **부분 트리 픽스처의 exit 1은 판정 근거가 아니다.** 부정 픽스처는 대개 최소 트리라 무관한 검사(5.1 POL-ns · 5.2 POL-set 등)도 FAIL해 결함이
  없어도 exit 1이다. 근거는 그 하위 검사에 **고유한** `+[FAIL] <코드> — …` 단언과, 그 그룹의 PASS 줄이 없다는 `-[PASS] <코드>` 음성 단언이다
  (검사 7.4·10의 픽스처는 모두 이 음성 단언을 건다 — 2026-09-28 검증 V-A7). 분기 하나를 지웠을 때 어떤 픽스처가 깨지는지로 단언의 고유성을 확인한다.
- 계약 표(sync-wave·네임스페이스·정책 세트·포트·ClusterSecretStore·차트 저장소 허용 목록 `HELM_CHART_TABLE`·권한 경계 기준선 `RBAC_*`·images 항목의 허용 키 `IMG_ENTRY_KEYS`·(T075) 앱 렌더 검사의 pod 표와 딸린 표 · 금지 env · AppProject 허용 · 금지 목록 · 앱 Application 꼴 · 앱 kustomization 허용 키 `APP_*`)를 바꾸면 `validate.sh`의 해당 표만 바꾼다 — 다른 곳에 중복 기재하지 않는다. kustomization 필드 정본 철자 `KUST_FIELDS`와 경로를 받는 구조체 항목의 정본 필드 `KUST_NESTED`(11.7)는 계약 표가 아니라 kustomize 소스(그 판의 `api/types/kustomization.go` · `patch.go` · `replacement*.go` · `*args.go` · `kvpairsources.go` · `helmchartargs.go`)에서 정한다 — kustomize를 올리면 그 판의 소스로 다시 정한다.
- 검사 9가 쓰는 상수(`CSS_TABLE`·`CSS_SA_NS`·`CSS_VAULT_*`·`CSS_K8S_REMOTE_NS`·`CSS_COND_TABLE`·`CSS_COND_PLATFORM_EXCLUDE`)는 5.6의 노드 주소와 **성격이 다르다.** 노드 주소는 재이미지·재조인으로 바뀌는 런타임 값이라 다섯 곳을 함께 고쳐야 하지만, 검사 9의 값은 **계약 문면**(§ClusterSecretStore 5개 표 · §이름·인증 규약)이라 계약을 고칠 때만 함께 바꾼다. 복제본은 `validate.sh`의 그 블록 하나뿐이다(store 매니페스트 자체는 검사 대상이지 사본이 아니다).
- 검사 5.6이 쓰는 노드 A 주소 2개(private `/32` · flannel 터널 장치 `/32`)는 여러 곳에 복제돼 있다. 노드 재이미지·재조인으로 값이 바뀌면 **아래 다섯 곳을 한 PR에서 함께** 바꾼다 — 아무것도 고치지 않으면 검사는 통과하면서 정책만 조용히 무력해지고, 일부만 고치면 5.6·자기검사가 FAIL한다. 이 목록은 **검사 5.6 관련 복제본**이다(private IP는 그 밖에 `allow-kube-api` 11장(`identity`는 operator 파드만, 16.14도 같은 상수를 사용)과 `policies-external.yaml`의 노드 IP 규칙에도 있다 — 전체는 `platform/policies/README.md` 상수 표의 "쓰이는 곳" 열을 따른다): ① `platform/policies/policies-common.yaml`의 `allow-apiserver-webhook` 4장 ② `tests/validate.sh`의 상수 `NODE_A_PRIVATE_CIDR`·`NODE_A_FLANNEL_CIDR` ③ `tests/fixtures/positive/platform/policies/policies-common.yaml`의 webhook 4장 ④ `tests/fixtures/pol-webhook-src/**`의 정책 픽스처 ⑤ `tests/validate.tests.sh`의 5.6 단언 문자열(빠짐·여분 목록).
- 계약 `network-policy.md`에는 값이 없다(자리표시자뿐) — 값이 바뀌어도 계약은 고칠 것이 없고, **메커니즘이 바뀔 때만** 모노레포에서 별도 커밋으로 고친다. 모노레포 쪽 리터럴은 private IP가 `infra/oci/instances.tf`·`infra/oci/network.tf`·`infra/bootstrap/k3s-*.sh`·`infra/cloudflare/variables.tf` 등에 있고(별도 저장소·별도 커밋 — **전수는 모노레포에서 grep**한다), flannel 값은 런북·빌드 노트의 실측 기록뿐이다(`np-set-5`는 노드 객체에서 유도하므로 바꿀 상수가 없다).
- **T047 필수 조건**(구현: `validate.yml` 스텝 2·4 — 「CI 배선 상태」): 작성자 lint(검사 6)는 PR head가 아니라 **base ref의 `tests/validate.sh`**를 **`--only-author`**로 실행한다 — `git show "<base>:tests/validate.sh" > tests/validate.base.sh && bash tests/validate.base.sh --only-author`(`<base>`는 base ref(main) 쪽 커밋 — 예: `$VALIDATE_BASE_SHA`. 같은 `tests/` 안에 두어야 저장소 루트 판정이 유지된다).
  - base 스크립트로 돌리므로 App이 같은 PR에서 스크립트를 고쳐 검사를 무력화할 수 없다(main의 규칙으로 판정한다).
  - `--only-author`라서 base 쪽 표(sync-wave 표 등)가 head 트리 전체를 판정하지 않는다 — 표와 트리를 함께 바꾸는 정상 PR이 base 표에서 FAIL하지 않는다. 이 모드는 도구를 확인하지 않고(쓰는 외부 명령은 git · bash · coreutils의 `dirname`·`tr` — `--changed-files` 인자를 쓰면 `cat`) 머리에 `모드: --only-author`, 끝에 `결과(작성자 검사만 실행): …`를 찍는다. **그 exit 0은 전체 통과가 아니다** — 전체 검사(head의 `bash tests/validate.sh`)를 따로 돌린다. `VALIDATE_ONLY_AUTHOR`는 `0`·`1`만 받고(그 밖의 값은 exit 2) 빈 문자열은 `0`(꺼짐)으로 읽는다.
  - 변경 파일 목록과 diff는 `VALIDATE_BASE_SHA`·`VALIDATE_HEAD_SHA`의 **merge-base ↔ head**로 계산한다(두 점 diff가 아니다 — PR 브랜치가 main 끝보다 뒤처져 있어도 main 쪽 변경이 섞이지 않는다). 두 값이 커밋으로 풀리지 않거나(객체 없음 · 얕은 체크아웃 · `-`로 시작) `--root`가 git 작업 트리가 아니거나 공통 조상이 없거나 **merge-base가 둘 이상이거나**(`git merge-base --all` — 교차 이력) `git diff`가 실패하면 요약 없이 끝나지 않고 `6 AUTHOR-input` FAIL(exit 1)이다 — 체크아웃은 두 커밋과 merge-base를 모두 가져와야 한다. 이 FAIL은 **봇 PR(작성자 또는 이벤트 발신자가 봇)일 때만** 난다 — 사람 작성자 + 사람 발신자는 SHA를 읽지 않고 PASS다(잘못된 SHA여도).
  - 입력 우선순위: `CHANGED_DIFF`가 있으면 SHA는 쓰이지 않는다(diff = 그 파일, 파일 목록 = `CHANGED_FILES`). `CHANGED_DIFF` 없이 `CHANGED_FILES`만 있으면 파일 목록은 그 값을 쓰고 diff만 SHA로 계산한다. **CI는 `CHANGED_FILES`·`CHANGED_DIFF`를 설정하지 않는다(빈 값으로 명시한다)** — 러너 환경에 남은 값이 SHA 계산을 대신하지 못하게.
  - 작성자는 `PR_AUTHOR`(= `pull_request.user.login`)와 `PR_AUTHOR_ID`(= `pull_request.user.id`, 인자 `--author-id`)를 함께 넘긴다. 봇 판정 = 로그인이 `VALIDATE_BOT_AUTHORS`에 있음(**대소문자 무시**) **또는** ID가 `VALIDATE_BOT_IDS`에 있음 — App 이름을 바꾸면 로그인은 바뀌지만 ID(`joshuatech-gitapp-1[bot]` = `323873425`)는 그대로다. 봇 로그인 목록의 정본은 `VALIDATE_BOT_AUTHORS` 기본값, ID 목록은 `VALIDATE_BOT_IDS` 기본값이다(둘 다 빈 값이면 기본값). `PR_AUTHOR_ID`가 숫자가 아니거나 `PR_AUTHOR` 없이 ID만 오면 `6 AUTHOR-input` FAIL, `VALIDATE_BOT_IDS`에 숫자가 아닌 원소가 있으면 인자 오류(exit 2)다.
  - **봇 판정의 대상은 작성자와 이벤트 발신자 둘 다다**(계약 gitops-repo.md): 워크플로는 `PR_SENDER`(= `sender.login`, 인자 `--sender`)와 `PR_SENDER_ID`(= `sender.id`, 인자 `--sender-id`)도 넘긴다. App은 저장소 쓰기 권한으로 **사람이 연 PR의 브랜치에 push하고 머지할 수 있다**(승인 수 0) — 작성자만 보면 그 PR은 사람 PR이라 제한 없이 통과한다. 그래서 작성자가 사람이어도 그 이벤트를 일으킨 계정(push한 쪽 · 다시 연 쪽)이 봇이면(정의는 작성자와 같다 — 로그인 대소문자 무시 또는 ID) 봇 PR로 보고, `봇 판정: 작성자 '…'는 봇 아님 · 이벤트 발신자 '…'는 봇(…)` 줄을 찍은 뒤 **봇 작성자 PR과 똑같이** PR 전체(merge-base ↔ head)가 dev digest 제자리 교체뿐이어야 한다. 사람 작성자 + 사람 발신자의 PASS 줄은 `이벤트 발신자 '…'도 봇 아님`을 적는다. `PR_SENDER_ID`가 숫자가 아니거나 `PR_SENDER` 없이 ID만 오거나, `PR_AUTHOR` 없이 발신자만 오면 `6 AUTHOR-input` FAIL이다.
  - PR 이벤트(`GITHUB_EVENT_NAME=pull_request`·`pull_request_target`, 또는 `VALIDATE_REQUIRE_AUTHOR=1`)에서 `PR_AUTHOR`가 비거나 **`PR_SENDER`가 비면** 검사 6이 FAIL이므로(메시지는 서로 다르고, 둘 다 비면 둘 다 찍는다) 반드시 넘긴다. PR 이벤트가 아니면(push 등) 발신자가 없어도 되고, PASS 줄이 `이벤트 발신자 미지정(PR 이벤트 아님) — 작성자로만 판정`으로 드러낸다.
  - **전체 검사 전에 `tests/validate.base.sh`를 지운다** — 검사 8(gitleaks 파일 스캔)은 `--root` 트리 전체(`tests/` 포함)를 훑으므로 남겨 두면 스캔 대상에 섞인다.

## 한계(명시)

- 검사 1(kubeconform)의 datreeio 폴백은 **렌더에 없는 CRD에만** 쓰인다 — 카탈로그 사본이 오래됐을 수 있다(2026-10-13: ObjectStore 사본이 2025-06-17자여서 라이브 CRD가 받는 `lz4`를 거부한 거짓 음성 — 이 개정의 계기). 렌더에 있는 CRD는 라이브에 적용되는 차트 버전과 같은 스키마로 판정된다(T116 차트 bump 때 자동 추종). 보지 않는 것: 파생 스키마와 **라이브 CRD**가 같은지(최종 판정자는 API 서버 · admission) · 렌더에도 datreeio에도 없는 kind(`-ignore-missing-schemas`로 건너뛴다) · 같은 CRD를 두 렌더가 다르게 내놓는 경우의 어느 쪽이 맞는지(먼저 나온 렌더의 것을 쓰고 `[WARN] 1 KUST`로 드러낸다).
- 검사 3(ES 규약)이 **보지 않는 것**: `target.creationPolicy`/`deletionPolicy` · `refreshInterval`/`refreshPolicy` · 어노테이션(`argocd.argoproj.io/sync-options` 포함) · `target.template` · `data[].secretKey`. 즉 인수형 ES가 `Orphan`에서 `Owner`로 뒤집혀도 검사 3은 PASS다 — 머지 전 방어선은 `platform/secrets/README.md` §2의 yq 렌더 체크, 라이브 방어선은 모노레포 하네스 `eso-4`(적용된 뒤에만 보인다)다. (T075) `apps/**`의 ES는 3.9가 이 중 `creationPolicy` · `refreshInterval` · `refreshPolicy` · `target.template` · `data[]`를 본다(아래 「검사 3.9 · 13.7 · 14」) — `secrets/**` · `platform/**`의 ES는 그대로 이 문단의 범위다.
- 검사 3.8(`CNPG-retain` — T054 · 계약 §validate.yml 3 하위 항목 「(2026-10-14 T054) CNPG 데이터 보존」)이 **보는 것**: 모든 원본 YAML과 kustomize 렌더에서 `apiVersion`이 `postgresql.cnpg.io/`로 시작하는 `Database`(`spec.ensure ≠ absent` — 생략은 present로 허용 · `spec.databaseReclaimPolicy: retain` **명시**)와 `DatabaseRole`(`spec.databaseRoleReclaimPolicy: retain` **명시**). 생략 · 다른 값(`delete` · `Retain` · null · 불리언 — 문자열 `retain`만) · `spec` 없음·맵 아님은 FAIL(fail-closed)이고, 문서는 `explode(.)`로 풀어 보므로 별칭(`ensure: *x`)·병합 키(`<<`)로 숨긴 값도 같다(픽스처 `cnpg-retain/alias` — 풀지 않으면 통과한다: 2026-10-15 실측). 렌더까지 보는 이유는 원본은 retain인데 `patches`가 렌더에서만 `delete`·`absent`로 바꾸는 경로다(픽스처 `cnpg-retain/render` — 렌더 라벨로만 FAIL). 대상 0이면 "대상 없음" PASS, 있으면 PASS 줄에 kind별 원본·렌더 수(2026-10-15 실측 — 실제 트리 = Database 8개(원본 4 · 렌더 4) · DatabaseRole 12개(원본 6 · 렌더 6); `platform/cnpg-databases`의 두 파일과 그 렌더 하나 — pod가 늘면 수가 바뀐다). 이유: CNPG 1.30의 `ensure: absent`는 reclaim과 무관하게 DROP DATABASE를 조정마다 재시도하고 reclaim `delete`는 CR 삭제 = DROP인데 Application이 automated + selfHeal이라 머지가 곧 삭제다 — **의도된 삭제는 계약 행과 이 검사를 같은 PR에서 고치는 것으로만** 연다. **보지 않는 것**: `DatabaseRole`의 `ensure`(CEL·인스턴스 매니저가 `absent`를 거부한다) · `extensions[].ensure`(DROP EXTENSION — 확장이지 데이터가 아니다) · 라이브에 적용된 값(라이브 대조는 모노레포 하네스 `data` 계열) · 두 필드 밖의 미지·오타 필드(검사 1의 파생 스키마 한계 — 계약 §validate.yml 1) · CR 삭제 자체(revert PR의 렌더 0은 `prune: false`가 막는다 — `platform/cnpg-databases/README.md` §5) · **원본 파일에서 `!!binary` 등 태그로 적은 값**(`ensure: !!binary YWJzZW50` = absent): 원본 라벨에서는 잡지 못하고(yq `tostring`이 base64 글자 그대로 `YWJzZW50`를 내므로 ≠ absent) **렌더 라벨에서 잡는다** — kustomize가 평문 `ensure: absent`로 직렬화한다(2026-10-15 실측 · r5 K1). CI는 kustomize 필수라 PR에서는 잡히지만 kustomize 없는 로컬 실행에서는 통과한다(따옴표 문자열 안의 유니코드 이스케이프 표기는 yq가 해석해 원본 수준에서 FAIL — 태그만 예외).
- 검사 4a(kustomization `images`)가 **보는 것**: 모든 kustomization 파일(파일 열거와 같다 — `tests/`·`charts/`·`.git/` 제외)의 `images[]` 항목.
  계약 문장(§이미지·승격)은 `apps/<pod>/overlays/<env>`를 말하지만, 기존 `newTag` 금지가 처음부터 모든 kustomization에 걸려 있어 새 판정도 같은 범위로
  맞췄다(`bootstrap/argocd`·`platform/**`도 본다 — 넓게 잡는 쪽이다). 실제 트리에서 `images:`를 쓰는 곳은 지금(T075 GP-3 뒤 · 2026-11-20) 셋이다 —
  `bootstrap/argocd`(항목 2개 · `name` + `digest`) · `apps/identity-admin/overlays/dev`(T074 사람 seed #59부터) · `apps/identity-admin/overlays/prod`(T075 GP-3 #64부터)
  (둘 다 항목 1개 · `name` + `newName` + `digest`)(T075 정정 2026-11-20 — 이전 문구 「`images:`를 쓰는 곳은 오늘 `bootstrap/argocd` 하나다(항목 2개 · `name` + `digest`)」).
  - `4a IMG-newTag`(T033): `newTag` 금지 · 비어 있지 않은 `digest`의 형식(`sha256:` + 64자리 소문자 hex — 따옴표 없는 숫자처럼 문자열이 아닌 값도 형식 오류다).
    줄 · 개수 · PASS 줄은 T047 이전과 같다(그 추출식은 글자 그대로 남겼다 — `validate.sh` `YQ_IMAGES`의 O 행. 새 판정은 같은 yq 호출의 D·E 행을 읽는다).
  - (T047 G4c · 계약 「항목마다 `name`과 `digest`」) `4a IMG-name` 항목마다 `name`(비어 있지 않은 문자열) · `4a IMG-digest` 항목마다 `digest`(없음 · null ·
    `""`이면 FAIL — digest 줄을 지운 항목은 빌드가 성공하고 이미지는 고정 없는 이름이 된다) · `4a IMG-keys` 키 ⊆ `{name, newName, digest}`(`validate.sh`의
    `IMG_ENTRY_KEYS` — 계약의 유일한 코드 사본 · `tagSuffix`·오타 `digset` 등) · 키 중복 금지(yq와 kustomize는 뒤의 값을 쓴다 — 앞의 값을 읽은 리뷰어와 다르게
    읽힌다) · `4a IMG-shape` fail-closed(`images`가 목록이 아님 — `images:` 뒤가 비었으면(null) `images`가 없는 것과 같이 읽는다 · 항목이 맵이 아님 · 문서가
    맵이 아님 — 빈 문서는 제외 · yq 추출 실패 · 추출 행 모양 이상). 그룹 PASS 줄은 `4a IMG-entry`(항목 0개면 "대상 없음")이고, `4a IMG-newTag`의 PASS 줄과
    서로 독립이다(한쪽의 FAIL이 다른 쪽 PASS 줄을 지우지 않는다).
  - **같은 결함을 두 번 찍지 않는다**: `newTag`와 비어 있지 않은 digest의 형식 오류는 `4a IMG-newTag`가 찍는다. 단 그 추출은 없는 값을 `-`로 채워 읽어서
    "없음"과 "값이 `-`"를 구분하지 못했고(`digest: "-"`·`digest: false`·`newTag: ~`는 없는 것으로 읽혀 통과했다), `name`이 빈 항목(`name: ""` · 목록·맵
    `name`)은 **통째로 건너뛰었다**(그 항목의 `newTag`와 틀린 digest도 통과했다). 그 값과 항목은 새 코드가 찍는다. `digest: ""`는 두 코드가 함께 찍는다
    (기존 줄은 바꾸지 않는다 — 새 코드는 "빈 값"을 찍는다).
  - 픽스처: 부정 `fixtures/img-entry/{digest,name,keys,shape,mixed,skipped}` · 경계(통과) `fixtures/img-entry/{pass,none}`(`pass`는 PASS 줄을 개수까지
    단언한다). 경계 분기는 분기를 바꾼 사본으로 변이 시험을 했다(2026-09-30 — 키 허용 목록에서 `newName` 제외 · null `images` 예외 제거 · 빈 문서 예외 제거 ·
    `name` 값 `-`를 없음으로 읽기 · 중복 방지 둘 제거 · 새 판정을 기존 PASS 줄 앞으로 · `name` 빈 항목의 건너뜀 무시 — 모두 해당 케이스가 깨졌다).
- 검사 4a가 **보지 않는 것**:
  - `images` 항목의 `name`이 실제 렌더의 이미지와 **맞는지** — 맞지 않으면 kustomize는 조용히 아무것도 바꾸지 않아 렌더에 고정 없는 이미지가 남는다(검사는
    통과한다). `name`의 오타 · 레지스트리 접두 차이(`ghcr.io/…` 유무)가 이 경우다(kustomize 5.8.1 — 빌드는 성공하고 이미지는 그대로다: 2026-09-30 실측).
  - `images:`를 쓰지 않고 매니페스트의 `image:`에 직접 적은 이미지 — `platform/**`에는 4b의 경고(WARN)가 있지만 `apps/**`에는 그런 경고도 없다.
  - digest가 **가리키는 이미지**(진위 · 서명 · 그 저장소의 이미지인지 — 형식만 본다. 검사 6과 같다) · `newName`의 값(계약은 `ghcr.io/joshua92y/<pod>`를
    말하지만 값은 보지 않는다).
  - 앵커·별칭·병합 키(`<<`)로 만든 항목의 **내용** — kustomize 5.8.1은 풀어서 읽지만(2026-09-30 실측) 검사는 풀지 않고 FAIL로 둔다(별칭 항목은 `IMG-shape`,
    `<<` 키는 `IMG-keys` — 엄격한 쪽이다).
- 4b(platform 이미지 digest 경고)는 `image:` **스칼라 줄만** 검사한다 — helm values의 분리형 `image.repository` / `image.tag`는 보지 않는다(Renovate `pinDigests`와 컴포넌트 태스크의 수동 병기에 맡긴다).
- 검사 5.6(`allow-apiserver-webhook`)이 **보는 것**: `platform/policies/` 아래 원본 YAML **과 그 디렉터리의 `kustomize build` 렌더 결과**, 출발 `ipBlock` cidr 집합(값 단위 정확 일치 · 중복 금지 · 형식 검사 · `except` 금지 · ipBlock 아닌 peer와 혼합 peer 금지), 계약 포트 집합(정확 일치 · 정수 · `endPort` 금지) · `protocol`(TCP만). 렌더 쪽은 세 가지를 더 본다: `patches`·merge key로 **넓어지는** 경우, 표 밖 ns에 같은 이름이 **나타나는** 경우(`kind: List` 풀림 · ns 변경 — 5.2의 EXCLUSIVE는 원본 파일만 본다), 표의 4개 ns에서 정책이 **사라지는** 경우(이름·ns 변경).
- 검사 5.6이 **보지 않는 것**: 그 주소가 **오늘의 노드 실물과 같은지**(리스가 바뀌면 정책은 조용히 무력해진다 — 라이브 대조는 모노레포 하네스 `np-set-5`가 노드 객체 InternalIP · `.spec.podCIDR`에서 유도해 본다), `spec.policyTypes`·`spec.podSelector`(16.14는 `identity/allow-kube-api`의 두 필드를 함께 본다), 그리고 정책이 실제로 클러스터에 적용됐는지. kustomize가 없어 검사 1이 SKIP되면 **렌더 소스가 아예 없다** — 그 사실은 5.6 PASS 줄의 "webhook 정책을 담은 소스: 원본 N · 렌더 M"에서 `M = 0`으로 드러난다.
- 검사 5.0–5.6이 **보지 않는 것(T098 G-PR1 기록 2026-12-14)**: 허용 매트릭스 **행의 존재** — 계약 §validate.yml 4의 정책 검사는 ns 목록 ·
  공통 세트 · egress `ipBlock`의 꼴(5.3) · 각주 포트 ↔ 도착 ingress(5.4 ⓐ) · webhook 출발 집합(5.6)뿐이라, 매트릭스 행 하나(예: `monitoring` →
  `kube-system`(traefik) 9100 · `monitoring` → 노드 A·B 9100)를 지우거나 다른 행에 합쳐도 validate는 통과한다. 도착 ingress가 없는 그 두 행의
  9100은 5.4 ⓐ의 대상도 아니다(계약 §포트 출처 각주). 행의 도달은 라이브 하네스(모노레포 np-* · mon-1)가 본다. 5.3의 노드 `/32` 꼴(ports
  필수 · except 예외는 prefix 32에만)은 픽스처 `pol-egress-node32`가, `secrets/**` 위치의 store 판정(3.2)은 `es-2-secrets-store`가 고정한다
  (둘 다 T098 G-PR1 — 그 전에는 각각 0.0.0.0/0 규칙 · overlays/dev 위치로만 고정돼 있었다).
- 7.1의 이름 ↔ 경로 대응 예외는 `platform-tests` ↔ `platform/policies/tests` 하나다(계약 §Application 규약 이름 행 · 2026-10-29 T059). `platform-argocd`의
  경로는 `bootstrap/argocd` **하나**다(T075 · 계약 §validate.yml 6 「Argo CD 자기 관리 경로」 — 7.1의 별도 분기이고 FAIL 코드는 `7.1 WAVE-path` 그대로. 이전에는
  `platform/argocd`도 받았다: 승인 관문 밖인 `platform-argocd.yaml` · `platform/argocd/**`만 바꿔 `../../clusters/oci-k3s/projects`나 `bootstrap/argocd` + AppProject
  patch를 끌어오면 검사 코드를 고치지 않고 AppProject · Argo CD 본체를 승인 없이 바꿀 수 있었다). 예외 경로는 7.1이 받지만 7.2는 `platform/*/`
  한 단계만 세므로 `platform/tests/` 디렉터리는 필요 없다. 7.2는 `platform/tests/` 디렉터리를 **금지**한다 — 표의 `tests` 행은 `platform/policies/tests`(검증 Job
  Application `platform-tests`)를 뜻하는데 그 키가 `WAVE_OF`에 있어, 실수로 만든 `platform/tests/`가 7.2를 통과하던 사각을 막는다(T059 리뷰 r1 A3 · C6).
  픽스처: 음성 `wave-and-app`(경로 `platform/tests` → `7.1 WAVE-path` · 디렉터리 `platform/tests/` → `7.2 WAVE-dir`) · `argocd-path-platform`(`platform-argocd`의
  경로 `platform/argocd` → `7.1 WAVE-path` — 임시 트리) · 양성 `positive`(올바른 경로 1문서).
- 검사 7.5(`WAVE-argocd-placeholder` — T075 · 계약 §validate.yml 6 「Argo CD 자기 관리 경로」)가 **보는 것**: `platform/argocd`의 kustomization(`kustomization.yaml` ·
  `.yml` · `Kustomization` 중 있는 것)이 자리표시인지 — 최상위 키 정확히 `{apiVersion, kind, resources}` · `resources: []`(별칭 · 병합 키는 풀어서 본다 ·
  읽지 못하면 fail-closed). 파일이 없으면 대상 없음. 7.1(경로 하나)과 함께 관문 밖 두 파일로 AppProject를 바꾸는 길을 닫는다 — 이 디렉터리를 쓰려면 계약을
  먼저 고친다. 그 디렉터리의 다른 파일은 보지 않는다(kustomization이 자리표시면 렌더되지 않는다). 픽스처(임시 트리): `argocd-placeholder-projects`(`resources:
  [../../clusters/oci-k3s/projects]` — 렌더의 AppProject는 13.7에도 걸린다) · `argocd-placeholder-patch`(`resources: []` + `patches`).
  `fmt/appset`의 `platform/argocd`(ApplicationSetList를 렌더하는 kustomization)도 7.5에 걸린다 — 그 케이스의 단언은 자기 코드(11.x)만 본다.
- 검사 7.3(`WAVE-secrets-base`)이 **보는 것**(다섯 갈래):
  - ⓐ **base 참조**: 모든 `kustomization.yaml`의 `resources`·`bases`·`components` 항목을 경로로 정규화해 `secrets/` 아래를 가리키는 항목이 `platform/secrets/kustomization.yaml`에만 있는지 본다. YAML 별칭으로 적은 항목(`- *b`)도 풀어서 본다(kustomize 5.8.1은 풀어서 빌드한다 — 2026-09-30 G4 수정 · 픽스처 `secrets-base-owner`의 `platform/kafka`). 항목을 yq로 풀어 읽지 못하는 kustomization은 판정할 수 없어 FAIL이다(fail-closed). **배달자 자신(`platform/secrets`)을 base로 끌어가는 전이 참조도 위반**이다(소비자 렌더에 ES가 들어간다). `secrets/<ns>/kustomization.yaml`이 자기 디렉터리 안의 파일을 가리키는 것은 위반이 아니고, 다른 ns를 가리키면 위반이다. **절대 경로(`/…`)와 저장소 밖으로 나가는 상대 경로는 위치 판정 불가로 FAIL**한다(fail-closed — 로컬에서만 렌더되고 Argo repo-server의 체크아웃 경로에서는 실패한다).
  - ⓑ **소유자 대조(렌더 기준)**: `secrets/**` **파일**의 ExternalSecret과 **같은 이름**이 배달자 밖 소스(파일·렌더)에도 있으면 FAIL — 파일 복사본 · 전이 base · helm 렌더로 두 Application이 같은 ES를 각자 적용하는 경로를 잡는다. 이름으로 맞추는 이유는 `secrets/<ns>/kustomization.yaml`의 `namespace:` 변환기가 원본에 없던 ns를 렌더에서 채울 수 있어서다(그래서 **같은 이름을 다른 ns에 두는 트리는 구분하지 못한다**).
  - ⓒ **죽은 선언(파일 단위)**: `secrets/**` 파일의 ES가 `platform/secrets` **렌더**에 없으면 FAIL — `secrets/` 바로 아래 파일 · `secrets/<ns>/sub/` 하위 · ns kustomization에 등록하지 않은 파일이 전부 걸린다. kustomize가 없으면 이 갈래는 돌지 않고, 그 사실은 PASS 줄의 "배달자 렌더 0"으로 드러난다(5.6의 "원본 N · 렌더 M" 관례와 같다). 디렉터리 단위 완전성(YAML을 담은 `secrets/<ns>/`가 배달자에 포함됐는지)도 함께 보며, **실제 저장소 루트(`--root`가 저장소 루트)에서는 항상** 본다. 부분 트리 예외(배달자 구조를 쓰지 않는 픽스처)는 픽스처 실행에만 적용된다.
  - ⓓ **적용 주체**: `secrets` 또는 `secrets/*`를 가리키는 Application은 금지다(`.spec.source.path`와 **multi-source `.spec.sources[].path` 전부** — 7.1은 첫 source만 본다). 배달자 파일이 있으면 `source.path == platform/secrets`인 Application이 하나는 있어야 한다.
  - ⓔ **변환 키 금지(T045 G4 · 계약 §validate.yml 4)**: `platform/secrets/kustomization.yaml`의 최상위 키는 `{apiVersion, kind, resources}`, `secrets/**`의 `kustomization.yaml`은 거기에 `namespace`까지만이다. `patches`·`replacements`·`transformers`·`namePrefix`·`helmCharts` 등이 있으면 **벗어난 키 이름을 적어** FAIL한다(YAML 맵으로 읽히지 않으면 fail-closed로 FAIL). 이유는 ⓐ–ⓓ가 **원본 파일의 경로**로 판정하기 때문이다 — 변환 키는 원본을 그대로 둔 채 **Argo가 실제로 적용하는 배달자 렌더에서만** store·`remoteRef`·`creationPolicy`를 바꾼다. 같은 PR에서 3.2(scope↔위치)의 대상에 배달자 렌더(`platform/secrets`)를 더해 결과도 함께 본다.
  - **보지 않는 것**: 원격(URL) base, 배달자가 `secrets/` 밖에서 끌어오는 리소스, ES **이름이 같고 ns만 다른** 경우, 라이브에서 실제로 어느 Application이 그 ES를 적용했는지(그것은 ES의 Argo tracking 어노테이션 — `platform/secrets/README.md` §3). 그리고 **Windows 로컬 실행은 경로 대소문자 오기를 잡지 못한다**(대소문자 무시 파일시스템 — Linux의 검사 1이 빌드 실패로 잡는 일반 문제다).
  - **닫힌 구멍(기록)**: G3까지 **3.2는 `platform/secrets` 렌더를 위치로 보지 않았다**(트리거가 원본 경로 `^secrets/`였다) — 배달자에 `patches:`를 넣으면 원본은 그대로인 채 렌더에서만 `creationPolicy: Owner`·`remoteRef.key`가 바뀌어도 전 검사 PASS였다. T045 G4에서 **변환 키 금지(ⓔ)** + **3.2 대상에 배달자 렌더 포함**으로 닫았다(픽스처 `secrets-owner/deliverer-patch`·`secrets-owner/ns-transform`).
- 검사 7.4(`APP-source` — T046 · 계약 §validate.yml 4 「(T046)」 둘째 줄)가 **보는 것**: 7.1과 같은 파일 열거(실제 트리에서는
  `clusters/oci-k3s/apps/*.yaml` 22개 + `bootstrap/root-app.yaml`)에 kustomize 렌더를 더한 모든 `kind: Application`에서 `spec.source`의 키 집합이
  **정확히** `{repoURL, targetRevision, path}`(`kustomize`·`helm`·`directory`·`plugin` 등은 FAIL — `7.4 APP-source`) · `repoURL` = 이 저장소 ·
  `targetRevision: main`(`7.4 APP-source-ref`) · `spec.sources`(multi-source) 없음(`7.4 APP-source-multi`) · `spec.sourceHydrator` 없음
  (`7.4 APP-source-hydrator`) · 문서 최상위 `operation` 없음(`7.4 APP-source-operation`), 그리고 `--root` 트리(`tests/`·`charts/`·`.git/` 제외)에 `.argocd-source.yaml`·`.argocd-source-*.yaml` 파일 0개
  (`7.4 APP-source-file` — 파일 이름만 보므로 yq 없이도 돈다). 이유: 렌더를 보는 검사(3 · 5.6 · 9 · 10)는
  전부 `kustomize build <디렉터리>`를 보는데, Argo는 Application의 source로 렌더한다 — `spec.source.kustomize.patches` 한 줄이면 **적용되는 렌더 ≠
  검사한 렌더**가 되고, 그 PR은 오버라이드가 없는 트리와 똑같이 PASS했다(2026-09-28 검증 V-A2). `spec.source`를 건드리지 않는 두 경로도 같다
  (2026-09-28 재검증 RB-1 — Argo CD v3.5.2 소스 판독, 라이브 미실측): repo-server는 source 경로 안의 `.argocd-source.yaml`·`.argocd-source-<앱 이름>.yaml`을
  매 렌더마다 source 파라미터에 합치고(`kustomize`·`helm`·`directory`·`plugin`이 남는다), `spec.sourceHydrator`가 있으면 `spec.source`보다
  hydrator의 syncSource(다른 브랜치·경로)를 먼저 쓴다. Application 최상위 `operation`도 같다(2026-09-28 범위 검증 DV-1 — 같은 소스 판독,
  라이브 미실측): `operation.sync`의 `source`·`revision`·`manifests`는 **그 한 번의 동기화**가 쓰는 source를 바꾸고(`types.go`
  `SyncOperation.Source` — "overrides the source definition set in the application"), `spec` 아래만 보던 7.4는 그 트리를 PASS시켰다.
  `operation`은 Git에 선언하는 필드가 아니므로(동기화를 요청하는 쪽이 쓰고 컨트롤러가 처리한 뒤 지운다) 키가 **있기만 하면** FAIL한다.
  픽스처 `fixtures/app-source/{kustomize-patches,multi-source,ref,source-file,hydrator,operation}`.
- 검사 7.4는 **우회 경로를 전부 덮는다고 주장하지 않는다** — 아는 경로를 하나씩 막은 목록이다(검증을 돌릴 때마다 새 경로가 나왔다:
  `.argocd-source*.yaml` → `sourceHydrator` → `operation`). Argo가 읽을 수 있는 **형식**의 정책은 검사 11 · 12.5가 맡는다(T047 G4a — 아래).
- 검사 7.4가 **보지 않는 것**: `spec.source.path`의 값(7.1이 이름 규약으로 본다), `project`·`destination`·`syncPolicy`(2가 SSA만 본다), 그리고 클러스터에
  이미 있는 Application이 Git과 같은지(root가 selfHeal로 되돌리지만, root 밖에서 `kubectl`로 만든 Application은 Git에 없으므로 이 검사 밖이다).
- 7.4 혼자서는 보지 못하던 사각(코드로 확인)은 **검사 11 · 12.5가 막는다**(T047 G4a): kustomization이 없는 디렉터리(root가 읽는
  `clusters/oci-k3s/apps` 등)의 **`kind: List`로 감싼 Application**(파일 단위 추출은 최상위 문서의 kind만 본다 — 11.1이 목록 객체를, 11.4가
  "directory source 경로에는 Application만"을 건다) · **`.json`·`.jsonnet` 파일의 Application**(11.3이 directory source 경로에서 금지한다) ·
  ApplicationSet의 template(11.2가 ApplicationSet 자체를 금지한다) · 7.1·2의 파일 단위 추출이 kustomize 디렉터리에서도 놓치던 `kind: List`(11.1이
  `--root` 트리의 모든 YAML에서 금지한다) · **경로에 `/charts/`가 든 곳의 `.argocd-source*.yaml`**(2026-09-28 DV-5 — 파일 찾기가 `*/charts/*`를
  통째로 건너뛰므로 이름이 `charts`인 pod `apps/charts/overlays/<env>`의 source 경로가 빠졌다. 12.5가 이름이 `charts`인 디렉터리를 helmCharts를
  쓰는 kustomization 바로 아래의 인플레이트 캐시 자리로만 제한한다 — 제외 규칙은 그대로 두고, 제외되는 곳이 캐시뿐임을 보장한다).
- 검사 6(봇 PR — 작성자 또는 이벤트 발신자가 봇)이 **막는 것**(계약 판정 규칙 ①–④):
  - 사람이 연 PR의 브랜치에 봇이 push한 경우(그 `pull_request` 이벤트의 발신자가 봇) — 작성자가 사람이어도 아래 규칙을 PR 전체(merge-base ↔ head)에 적용한다
  - 허용 파일(`apps/*/overlays/dev/kustomization.yaml`) 밖의 변경 · 파일 추가·삭제·이름/모드 변경(이름 변경 감지를 끄므로 옛 경로도 파일 목록에 나온다)
  - digest 줄 형식(`digest: sha256:<64hex>`, 목록 항목 `- digest:` 포함) 밖의 줄 변경 — `@@` 뒤 hunk 구간에서는 `+++ `·`--- `로 시작하는 줄도 내용으로 본다(내용이 `++ `·`-- `로 시작하는 줄)
  - 제자리 교체가 아닌 변경: `-` 줄 하나 바로 뒤에 `+` 줄 하나가 오는 쌍만 허용한다 — digest 줄 삭제만 · 다른 images 항목으로 옮김 · 끼워 넣기(`- digest:` 목록 항목 삽입 · 중복 키)는 줄 형식이 맞아도 FAIL. 쌍의 두 줄이 모두 digest 줄이면 64hex 밖(들여쓰기·`- `·공백)이 같아야 한다(`    digest:`를 `  - digest:`로 바꾸면 새 images 항목이 되어 원래 항목의 고정이 풀린다). `\ No newline at end of file`은 쌍 판정에서 건너뛴다
  - 교차 이력(merge-base 둘 이상 — 하나를 골라 본 diff가 실제 머지 결과와 다를 수 있다)
  - 저장소 내용·설정으로 diff 모양 바꾸기: `--no-ext-diff`(외부 diff) · `--no-textconv`(`.gitattributes` + textconv) · `--no-renames` · `--ignore-submodules=none`(`.gitmodules`의 `ignore = all`이 gitlink 변경을 숨김) · `--no-color`
- 검사 6이 **여전히 보지 않는 것**: digest 값의 진위·서명(attestation) · 교체된 digest가 어떤 이미지인지(형식이 맞는 다른 이미지의 digest로 바꿔도 PASS) · images 항목에 digest가 아예 없는 경우 — 이것은 트리 검사 4a의 몫이다(T047 G4c부터 `4a IMG-digest`가 항목마다 digest를 요구한다 — 위 「검사 4a」. 그 전의 4a는 digest가 있을 때 형식만 봤고, `name`이 빈 항목은 통째로 건너뛰었다). 보증은 이 줄 검사와 **트리 검사(4a·kustomize build·②)의 결합**이며(CI에서는 base 스크립트의 `--only-author` 실행과 head 스크립트의 전체 실행 — 봇 PR이 `tests/validate.sh`를 고치면 base 실행이 FAIL하므로, 통과한 봇 PR에서는 두 실행의 규칙이 같다), 위 base ref 실행 조건이 함께 있어야 성립한다.
- 발신자 판정이 **여전히 막지 못하는 것**(검사 6은 이벤트 하나의 발신자만 본다 — 브랜치에 쌓인 커밋을 누가 넣었는지는 모른다):
  - **PR이 열리기 전에** 봇이 그 브랜치에 넣은 커밋 — 사람이 나중에 PR을 열면 그 이벤트(`opened`)의 발신자는 사람이라 제한 없이 통과한다. 이것은 저장소의 **브랜치 쓰기 제한 ruleset**(선언 `.github/ruleset-branches.json` — main과 `bump/**` · `promote/**` 밖의 브랜치는 관리자만 만들고 고칠 수 있다. main은 ruleset(main)이 따로 맡는다)이 막는다. 계약이 이 빈틈을 그 ruleset에 맡긴다. App 토큰의 push가 실제로 거부되는지는 계약 「실측 범위」대로 T115(승격 실연)에서 실측한다 — T074의 첫 dev bump는 발신자 값만 보았다(그때까지 "설정으로 확인 · 거부는 미실측").
  - 봇이 push한 **뒤에** 사람이 그 위에 다시 push하면 새 이벤트(`synchronize`)의 발신자는 사람이다 — 사람이 봇의 커밋을 받아서 자기 이름으로 올린 것으로 본다(그 커밋을 검토하는 책임은 사람에게 있다). 사람의 작업 브랜치(`bump/**` 밖)에서는 같은 브랜치 쓰기 제한이 봇의 첫 push부터 막는다.
- 검사 9(ClusterSecretStore)가 **보는 것**: 원본 YAML과 `kustomize build` 렌더 결과 양쪽의 **선언된 값**.
  - 9.1 위치(`platform/secret-stores/`) · `metadata.namespace` 금지 · 이름/provider 집합 = 계약 표 5개
  - 9.2 vault 4장의 `auth` 키 · `serviceAccountRef.namespace`(referent auth 차단) · `audiences` · `mountPath` · `server`/`path`/`version` · store↔SA·role 매핑
  - 9.3 kubernetes 1장의 `auth` 키 1개 · SA ns · `audiences` 금지 · CRD 기본값 3필드 명시 · `remoteNamespace`가 **정확히 `data`**(생략뿐 아니라 `default` 같은 오기도 잡는다)
  - 9.4 `conditions`가 **정확히 1항목**이고 그 키가 `namespaces` **하나**이며(`namespaceSelector`·`namespaceRegexes` 금지) 그 집합이 계약 표와 정확 일치(중복 ns도 FAIL). `vault-platform`의 12개는 `NS_TABLE`에서 `jt-dev`·`jt-prod`를 빼서 **기계 유도**하므로 목록이 두 곳에 복제되지 않는다
  - 이름 집합의 완전성은 `platform/secret-stores/` 디렉터리가 있는 트리에서만 요구한다(부분 트리 픽스처를 오탐하지 않기 위해).
- 검사 9가 **보지 않는 것**: 라이브 store의 `status`(`Ready`/`reason`/`message`), Vault role·정책의 실제 존재(그쪽은 모노레포 `infra/vault/`와 하네스 `eso-1`), `caProvider`의 `type`/`name`/`key` 값, `conditions`가 **실제로** 어느 ExternalSecret을 막았는지(라이브 `denied by spec.condition`). 특히 vault store에서 `serviceAccountRef.namespace`를 빠뜨리면 라이브는 로그인 없이 `Ready=True/reason=Valid`가 되어 **status로는 절대 드러나지 않는다** — 그 한 가지를 잡는 것이 9.2 `CSS-auth-referent`의 존재 이유이고, CRD 스키마에 필수 필드가 아니라 kubeconform으로는 잡히지 않는다.
- 검사 10(`REL` — T046 · 계약 §validate.yml 4 「(T046)」 첫째 줄)이 **보는 것**: `platform/reloader`의 `kustomize build` **렌더 하나**(경로 정확 일치).
  - 10.1 `ClusterRole`·`ClusterRoleBinding` **0**(scoped 모드의 증거)
  - 10.2 `REL-args-exact` Deployment `reloader`(ns `reloader`) 첫 컨테이너 `args`가 **정확히** `[--log-level=info, --namespaces=<REL_WATCH_NS + 릴리스 ns 사전순 쉼표 목록>, --reload-strategy=annotations]` — 원소 수·순서·값 모두(집합 비교가 아니다). 비교는 yq가 낸 **JSON 한 줄**(`to_json` — 개행·탭도 `\n` 등으로 이스케이프된다)로 하므로 개행이 든 인자 뒤의 인자도 놓치지 않는다. 정확 일치인 이유(2026-09-28 검증 — pflag v1.0.10 + Reloader v1.4.21 플래그 정의 하네스 실측): **값 없는 플래그**(`--log-format`·`--pprof-addr` 등)가 앞에 오면 pflag가 뒤의 `--namespaces=…`·`--reload-strategy=…`를 그 값으로 **삼켜** 감시 목록이 비고(전역 모드) 전략이 기본값이 되며, 같은 플래그를 반복하면 `--namespaces`는 목록이 **합쳐지고**(StringSlice) `--reload-strategy`는 마지막 값이 이긴다(StringVar). `$(VAR)`는 kubelet이 펼친 뒤 `--namespaces`를 하나 더 만들 수 있고, `--auto-reload-all=true` 같은 여분 플래그는 어노테이션 없는 워크로드까지 재시작한다 — 인자를 하나씩 세던 예전 10.2·10.3은 넷 다 PASS시켰다
  - 10.2의 **단서**: 불일치면 실제·기대 목록(JSON)을 한 줄에 찍고, 해당할 때만 같은 코드로 단서 줄을 더한다 — `'=' 없는 플래그`(다음 인자 삼킴) · `같은 플래그 2개 이상`(목록 합침 · 마지막 값) · `'$(' 든 인자`(kubelet 치환) · `cloudflared가 든 인자`(계약 위반) · `--namespaces`·`--reload-strategy` 인자 없음(전역 모드 · 기본 전략). 제어 문자가 든 인자는 **10.0 `REL-args`**로도 FAIL한다
  - 10.3 `REL-kinds` 렌더 전체의 kind별 개수 = `REL_KINDS`(ServiceAccount 1 · Deployment 1 · Role 5 · RoleBinding 5 = 12) · 그 밖의 kind 0. 감시 ns 안의 추가 Role·RoleBinding, 이름 바꾼 이미지의 두 번째 Reloader, K3s `HelmChart` CR처럼 10.2·10.4의 시야 밖에 있는 여분 객체를 개수로 잡는다
  - 10.4 `REL-rbac-ns` 렌더 전체의 `Role`·`RoleBinding`(이름 무관) ns 집합이 kind마다 `REL_WATCH_NS` + 릴리스 ns와 정확 일치 — 모노레포 하네스 `reloader-2`가 라이브 `status.resources`에서 보는 것과 같은 불변식이다(하네스는 Role `reloader-role`만 본다)
  - 10.4 `REL-rbac-bind` 모든 RoleBinding이 `roleRef.kind: Role`이고 그 이름의 Role이 **같은 ns에 렌더돼** 있으며, `subjects`가 정확히 `[ServiceAccount reloader/reloader]`(원소마다 키를 정렬한 JSON 비교). ClusterRole(예: `cluster-admin`)을 가리키거나 다른 주체를 넣는 경로는 ns 집합이 그대로라 `REL-rbac-ns`로는 보이지 않는다
  - 10.4 `REL-rbac-rules` Role `reloader-role`이 감시 ns + 릴리스 ns마다 있고 그 `rules`가 서로 같으며(다수 규칙과 다른 장만 짚는다), 렌더의 어떤 Role에도 `apiGroups`·`resources`·`verbs`에 `*`가 든 값이 없다
  - 10.4 `REL-image` 렌더 전체의 모든 `image` 키에서 저장소(태그·digest를 뗀 값)가 `…/stakater/reloader`(레지스트리 무관)인 컨테이너가 **정확히 1개**이고, 그것이 Deployment `reloader/reloader`의 `containers[0]`(10.2가 보는 자리 — 그 자리의 미끼 컨테이너가 기대 args를 가져도 여기서 걸린다)이며, 저장소가 `ghcr.io/stakater/reloader`이고 `command`가 없다(이름이 다른 두 번째 Reloader · 두 번째 컨테이너 · `command` 안의 `--namespaces=` — 2026-09-22 독립 리뷰 실측)
  - 10.0 fail-closed: 렌더 없음(kustomize build 실패 — 차트의 `fail` 가드 포함) · Deployment 부재·중복 · yq 추출 실패·형식 이상 · 저장소 루트에서 `platform/reloader` 부재. 부분 트리 픽스처에 `platform/reloader`가 없으면 "대상 없음" PASS다. Deployment가 없거나 렌더가 없으면 10.2–10.4는 돌지 않는다
  - 원본 values가 아니라 렌더를 보는 이유: 차트 기본값이 `watchGlobally: true`이고 values 스키마가 키 오타를 막지 않는다. `watchGlobaly` 한 키 오타는 차트 가드가 렌더를 멈추지만(→ 10.0), 부모 키 `reloader:` 오타처럼 두 키가 함께 빠지면 렌더는 **성공한 채** 전역 모드가 된다(→ 10.1 · 10.2 · 10.3 · 10.4 `REL-rbac-ns`·`REL-rbac-rules`).
  - 픽스처: `fixtures/rel-scoped/{typo-key,typo-parent,cloudflared,env-vars}`는 values 갈래를 실제 차트 렌더로 재현하고(helm·네트워크 필요), 나머지는 긍정 트리의 사본(`deployment.yaml`·`rbac.yaml` — `fixtures/positive/platform/reloader/`에서 `cp`)에 결함 하나를 더한 순수 매니페스트다(helm 불필요): 2026-09-22 리뷰의 `{second-deploy,command,second-container,args-newline}`, 2026-09-28 검증의 `{swallow-ns,swallow-strategy,extra-arg,var-expansion,args-order}`(10.2) · `{decoy-container,image-registry}`(10.4 REL-image의 위치·저장소 분기 — 전에는 단언이 없어 분기를 지워도 자기검사가 통과했다) · `{rb-subject,role-wildcard}`(10.4 REL-rbac-bind·rules) · `extra-kind`(10.3). 긍정 트리의 두 파일을 고치면 사본도 다시 복사한다.
- 검사 10이 **보지 않는 것**:
  - **다른 컴포넌트 렌더가 ServiceAccount `reloader/reloader`에 주는 RoleBinding·ClusterRoleBinding** — 검사 10은 `platform/reloader` 렌더만 보므로, 예컨대 `platform/cloudflared` 렌더에 그 SA를 주체로 하는 RoleBinding을 두면 Reloader가 그 ns의 Secret을 읽을 권한을 얻어도 검사 10은 PASS다(감시 목록은 10.2가 고정하므로 이 경로만으로 감시가 넓어지지는 않는다). **검사 13이 본다**(13.5 `RBAC-reloader-subject` — 전 렌더(모든 kustomization) 교차 검사: subjects에 `ServiceAccount reloader/reloader`가 든 RoleBinding·ClusterRoleBinding은 `platform/reloader` 렌더에만 있을 수 있다).
  - 다른 컴포넌트 렌더에 든 Reloader 이미지, `stakater/reloader`가 아닌 이름으로 다시 올린 이미지를 **같은 파드의 두 번째 컨테이너**로 넣는 경우(두 번째 Deployment로 올리면 10.3이 잡는다), 소비자 Deployment의 `reloader.stakater.com/auto` 어노테이션 유무·위치.
  - `reloader-role`의 `rules`는 **4장이 서로 같은지만** 본다(기대 규칙 상수와 대조하지 않는다) — 4장을 **똑같이** 넓힌 경우(예: 네 장 모두에 `pods/exec` create 추가)는 PASS다. 그 경우는 `platform/reloader/README.md` §1의 20줄 대조(규칙 줄 · `uniq -c`)가 잡는다.
  - 이름이 `reloader-role`이 아닌 Role의 규칙 **내용**(`reloader-metadata-role` 포함 — 와일드카드만 본다). kind별 개수와 Role·RoleBinding ns 집합을 유지한 채 `reloader-metadata-role` 한 쌍을 다른 이름의 넓은 Role·RoleBinding(주체 `reloader/reloader`)으로 바꿔 넣는 경우도 PASS다(2026-09-28 재검증 RB-4 실측). README §1의 RoleBinding 줄 대조가 잡는다.
  - 라이브: Application `status.resources`의 ClusterRole·ClusterRoleBinding 0과 Role `reloader-role` ns 집합, Deployment 인자는 모노레포 하네스 `reloader-2`가 본다. kind별 개수와 Reloader 시작 로그(실제로 감시하는 ns)는 상시 라이브 가드가 없다 — VD-9 판정 ⑥에서 한 번 실측했다(`platform/reloader/README.md` §3 판정 기록 · `reloader-2`는 개수와 로그를 보지 않는다). Argo와의 드리프트(VD-9)는 README §3. Argo가 적용하는 렌더를 validate가 빌드한 렌더와 갈라놓는 Application 쪽 경로(`spec.source` 오버라이드 키 · 다른 리비전 · multi-source · `spec.sourceHydrator` · `.argocd-source*.yaml` · 최상위 `operation`)는 7.4가 막는다 — 전부 덮는다는 주장은 아니며, 그 사각은 「검사 7.4가 보지 않는 것」.
- 검사 11(`FMT` — T047 G4a · 계약 §validate.yml 4 「(T047) 형식별 정책」)이 **보는 것**: Argo가 읽을 수 있는 형식마다 "검사한다" 또는 "금지한다"를 정한 계약 표의 금지 행.
  - **앵커·별칭·병합 키(`<<`)는 풀어서 본다**(2026-09-30 G4 리뷰 A1 · 계약 「목록 객체」 행 — `items: *anchor`로 참조한 목록도 목록 객체다): yq v4.53.6은
    별칭 노드의 종류를 `alias`로 보고하고 `has()`는 병합으로 들어온 키를 보지 못하지만, Argo의 디코더(sigs.k8s.io/yaml — go-yaml v2)는 풀어서 읽는다
    (어노테이션 값에 앵커를 둔 `items: *seq`는 11.1 · 11.4를 지나 안의 Namespace가 적용됐다 — 리뷰가 실행으로 재현). 그래서 11.x는 문서를 `explode(.)`로 푼 뒤
    판정하고, 같은 문서를 보는 2 · 7.1 · 7.3 · 7.4와 12.1–12.3의 추출도 푼다(11.4가 `kind: *k` Application을 받아들이는데 2 · 7.x가 풀지 않으면 그 문서를
    통째로 지나친다). 병합 키의 우선순위(명시 키와 병합은 문서 순서로 뒤의 것이 이긴다 · `<<: [*a, *b]`는 앞 원소가 이긴다)는 yq 기본값이 go-yaml v2와 같다
    (실측 — `fixtures/fmt/list/misc/merge-order-carrier.yaml`이 고정한다. yq를 올려 기본값이 바뀌면 이 단언이 깨진다).
  - 11.0 `FMT-alias` fail-closed: 문서를 풀어 읽지 못한다(맵이 아닌 값을 가리키는 병합 키 등 — go-yaml v2와 kustomize도 거부한다) · 풀었는데 최상위 `items`가
    별칭으로 남았다 — 목록 객체인지 판정할 수 없으므로 FAIL이고 11.1 PASS 줄이 없다. 같은 문서를 푸는 다른 검사도 조용히 넘어가지 않는다(2 · 7.1 · 7.4 · 11.3의
    "yq 추출 실패" · 7.3 ⓐ · 12.1 · 12.3 — 픽스처 `fixtures/fmt/alias-unresolvable`).
  - 11.1 `FMT-list` 목록 객체 — 파일 열거(`--root` 트리의 `*.yaml`·`*.yml` · `tests/`·`charts/`·`.git/` 제외)의 모든 문서와 모든 kustomize 렌더에서
    `kind: List`(items 유무 무관)와 **최상위 `items`가 목록(시퀀스)인 문서**(kind 무관)를 금지한다. 뒤쪽은 계약 문면(`<Kind>List` + items)보다 넓은
    **보강**이다(2026-09-29 소스 판독 · 실측): Argo CD v3.5.2는 kind와 무관하게 최상위 `items`가 목록이면 원소를 풀어 적용하고 감싼 문서는 버린다
    (`reposerver/repository/repository.go` GenerateManifests `case obj.IsList():` — apimachinery `Unstructured.IsList`는 items가 목록인지만 본다.
    directory source와 kustomize 렌더에 똑같이 걸린다). kustomize 5.8.1은 `<Kind>List`만 풀고 그 밖의 kind는 items를 그대로 내보내므로
    `kind: ConfigMap` + `items: [Role]`은 렌더에서도 ConfigMap으로 보이는데 Argo는 Role을 적용한다(픽스처 `fmt/list`의 `misc/items-carrier.yaml`과,
    원본은 멀쩡하고 패치가 렌더에서만 items를 더하는 `platform/cloudflared`). kind가 `List`로 끝나도 items가 없거나 맵이면 통과다(`fmt/pass`).
  - 11.2 `FMT-appset` `kind: ApplicationSet`(apiVersion `argoproj.io/…`) — 파일 + 렌더(List가 풀린 렌더에만 나타나는 것 포함). API 그룹이 다른 같은 이름의 kind는 통과다.
  - 11.3 `FMT-dirsource` directory source 경로 = Application(파일 + 렌더 — 7.4와 같은 집합)의 `spec.source.path`(와 `spec.sources[].path`)를 저장소 루트
    기준으로 정규화해, 트리에 없으면 건너뛰고(부분 트리) kustomization 파일(`kustomization.yaml`·`kustomization.yml`·`Kustomization` — Argo의 판정과 같은
    이름)이 있으면 kustomize source(렌더 쪽 검사의 몫)로, 그 밖을 directory source로 본다. 그 경로 **바로 아래**의 **심볼릭 링크**(파일 · 디렉터리 ·
    대상 없는 링크 — 계약 「심볼릭 링크」 행 중 이 경로의 몫. 트리 어디든의 판정은 11.5가 따로 해서 같은 링크가 두 코드로 찍힌다:
    파일 열거(`find -type f`)는 링크를 세지 않는데 Argo는 저장소 안을 가리키는 링크를 따라 읽는다. 링크된 Application은 kind 판정만 받고
    2 · 7.1 · 7.4의 판정 — SSA · 이름↔경로 · `spec.source` — 을 지나 적용된다: 2026-09-30 G4 리뷰 A2 재현), `*.json`·`*.jsonnet`·`*.libsonnet`, 하위 디렉터리가 FAIL이다(링크는 링크로만 찍는다 — 디렉터리 링크를 하위 디렉터리로, `.json` 링크를
    확장자로 다시 찍지 않는다). 절대 경로와 저장소 밖으로 나가는 경로는 판정할 수 없어 FAIL이다(fail-closed). 실제 트리의 directory
    source 경로는 root가 읽는 `clusters/oci-k3s/apps` 하나다.
  - 11.4 `FMT-dirsource-kind` directory source 경로 바로 아래 `*.yaml`·`*.yml` **일반 파일**의 모든 문서가 `kind: Application`(apiVersion `argoproj.io/…`)이어야 한다 —
    빈 문서(주석만 · `---`만)는 건너뛰고, kind가 없거나 맵이 아닌 문서는 FAIL(fail-closed), Application이어도 최상위 `items` 목록이 있으면 FAIL(보강 —
    11.1과 같은 이유). 심볼릭 링크는 따라가지 않는다(`find -type f`) — 링크는 11.3이 금지하고, 따라가서 Application으로 세면 2 · 7.1 · 7.4가 보지 않은 문서를
    받아들이는 셈이다. 이 경로의 파일은 Argo가 렌더 없이 그대로 적용하므로, 렌더를 보는 검사(10 · 13)가 이 경로를 보지 않아도 되는 근거가 이 판정이다.
  - 11.5 `FMT-symlink` **심볼릭 링크 — `--root` 트리 어디든 금지**(계약 「심볼릭 링크」 행 — `.git/` 제외 · 파일 · 디렉터리 · 깨진 링크 · 루트의 `tests/`도
    본다): 파일 열거(`find -type f`)와 kustomization 열거는 링크를 세지 않는데 Argo와 kustomize는 저장소 안 링크를 따라 읽는다 — 컴포넌트 디렉터리 자체가
    링크(`platform/<comp>` → 다른 곳)면 그 렌더는 **모든 검사의 시야 밖**이다(2026-09-30 실측: `cluster-admin` 바인딩이 든 링크된 컴포넌트가 exit 0).
    ① 작업 트리 — `find -type l`(링크 자신의 종류를 본다 · 링크된 디렉터리 안으로 내려가지 않는다)이 찾은 링크마다 FAIL(대상 문자열과 "대상 없음"을
    함께 찍는다 · 트리를 다 훑지 못하면 fail-closed). ② git 인덱스 — Windows 체크아웃(`core.symlinks=false`)은 링크를 일반 파일로 풀어 ①이 보지 못한다.
    `--root`가 git 작업 트리 안이면 `git ls-files -s`(`--root` 아래)의 모드 `120000` 항목마다 FAIL. git이 없거나 작업 트리가 아니거나 읽지 못하면
    그 사실을 한 줄(`11.5 git 인덱스를 보지 않았다(…)`)로 적고 ①로만 판정한다(fail-open이 아니다 — ①은 항상 돈다). yq 없이 돈다. Linux에서 커밋된
    링크는 ①과 ②가 둘 다 찍는다. 오늘 저장소의 링크는 0개다(git 모드 120000 기준). 루트의 `tests/`도 보므로 자기검사가 `tests/.tmp/`에 만든 링크가
    남아 있으면 실제 트리 검사가 FAIL한다 — CI는 4 전체 검사 뒤에 5 자기검사를 돌리고, 로컬에서도 둘을 같은 작업 트리에서 동시에 돌리지 않는다.
  - PASS 줄은 본 것의 수를 적는다(문서 수 · directory source 경로 수와 이름 · 그 경로의 YAML 파일·Application 문서 수 · 건너뛴 빈 문서 수 ·
    11.5는 작업 트리 항목 수(`.git` 제외)와 git 인덱스 항목 수).
    픽스처: 부정 `fixtures/fmt/{list,appset,dirsource,dirsource-kind,alias-unresolvable}` · 경계(통과) `fixtures/fmt/pass`(11.1–11.4의 PASS 줄을 개수까지
    단언한다) · 심볼릭 링크는 임시 트리 케이스 `fmt-dirsource-link`(원본 `fixtures/fmt/link/`를 `tests/.tmp/`에 복사하고 링크 셋을 만든다 — 링크는 체크아웃 설정
    `core.symlinks`에 따라 일반 파일로 풀릴 수 있어 커밋하지 않는다)와 `fmt-symlink` · `fmt-symlink-nogit`(원본 `fixtures/fmt/symlink/` — 파일 링크 ·
    컴포넌트 디렉터리 링크(안에 `cluster-admin` 바인딩) · 깨진 링크. nogit은 같은 트리를 `GIT_CEILING_DIRECTORIES`로 git 밖에 두고 ①이 도는지 본다),
    인덱스 판정은 임시 git 저장소 케이스 `fmt-symlink-index`(작업 트리에는 일반 파일 · 인덱스에만 모드 `120000` — 링크를 만들지 않으므로 어느 환경에서나
    돈다). 링크를 만들 수 없는 환경(권한 없는 Windows 등)에서는 링크 케이스가 이유를 적은
    `[SKIP]`이고, 필터 없는 실행의 요약이 「환경 SKIP N」으로 드러낸다 — CI(`CI=true`)·`VALIDATE_TESTS_REQUIRE_TOOLS=1`에서는 SKIP하지 않고 실패한다.
- 검사 11이 **보지 않는 것**:
  - kustomization의 `resources`가 가리키는 **원격 URL의 내용**(렌더에 나타난 것은 11.1·11.2가 렌더 쪽에서 보지만, 원격 내용 자체의 형식은 보지 않는다).
  - Argo가 `spec.source.directory.include`/`exclude`로 읽는 범위 — 7.4가 `directory` 키를 금지하므로 없다고 본다.
  - 클러스터에 손으로 만든 Application(Git에 없다 — 7.4와 같다).
  - Argo의 소스 판정 중 kustomization 말고 다른 것: directory source 경로에 **이름이 `Chart.yaml`로 끝나는 파일**이 있으면 Argo는 그 경로를 Helm
    소스로 본다(argo-cd v3.5.2 `util/app/discovery/discovery.go`). 보통의 `Chart.yaml`은 kind가 없어 11.4에 걸리지만, kind·apiVersion을 Application으로
    적은 Chart.yaml은 11.4를 지난다. config management plugin의 발견 규칙도 보지 않는다(이 클러스터에는 CMP가 없다).
  - 파일에 `+argocd:skip-file-rendering`이 있으면 Argo는 그 파일을 건너뛴다 — 검사는 그 파일도 본다(더 엄격한 쪽이다).
  - 링크의 **대상** — 파일 열거를 쓰는 다른 검사(2 · 3 · 5 · 7 등)와 kustomization 열거(검사 1)는 `find -type f`라 링크를 보지 않고 링크된 디렉터리
    안으로도 내려가지 않는다. 컴포넌트 디렉터리(`platform/<x>`)나 directory source 경로 자신 · 그 상위가 링크인 경우(Argo와 kustomize는 저장소 안 링크를
    따라 읽는다)는 **11.5가 막는다** — 링크 자체를 금지할 뿐 링크를 따라가 대상을 판정하지 않는다. 링크가 필요해지면 열거를 고치는 계약 변경으로 시작한다.
  - git 인덱스를 읽을 수 없는 실행(git 밖 · git 없음)에서 `core.symlinks=false` 체크아웃이 일반 파일로 푼 링크 — ①에는 일반 파일이다. 그 실행은
    `11.5 git 인덱스를 보지 않았다(…)` 줄로 드러난다(CI의 체크아웃은 git 작업 트리다).
- 검사 12(`HELM` — T047 G4a · 계약 §validate.yml 4 「(T047) 차트 저장소 허용 목록」·「charts/」·「--enable-helm」)가 **보는 것**:
  - 12.1–12.3의 대상은 모든 kustomization(파일 열거)과, 그것들이 `resources`·`bases`·`components`·`generators`·`transformers`로 끌어오는 **로컬**
    kustomization이다(파일 열거 밖 — `tests/`·`charts/` 아래 — 도 포함한다: `kustomize build --enable-helm`은 끌려온 kustomization의 helmCharts도 같은
    빌드에서 인플레이트한다 — 보강). PASS 줄이 "열거 밖 base N개"를 적는다. kustomization은 앵커·별칭·병합 키를 풀어 읽는다(검사 11의 「풀어서 본다」 —
    별칭으로 적은 base 항목 `- *b`와 병합으로 들인 `helmGlobals`도 보인다. 픽스처 `helm-src/block`의 `platform/vault`). 풀어 읽지 못하는 kustomization은
    12.1 FAIL(fail-closed — 검사 1은 렌더하지 않는다).
  - 12.1 `HELM-repo` `helmCharts[]` 항목마다 (`name`, `repo`)가 허용 목록(`validate.sh`의 `HELM_CHART_TABLE` — 계약 표의 유일한 코드 사본)의 한 행과
    **글자 단위로** 같다(대소문자 · 끝의 `/` 포함 — kustomize는 `oci://` 끝의 `/`를 떼고 받지만 표와 같은 글자만 인정한다). `name`·`repo`가 없으면
    FAIL이다(repo 없는 항목은 `<kustomization>/charts/` 아래의 로컬 차트를 그대로 쓴다). 표의 "쓰는 곳" 열은 검사하지 않는다(PASS 줄이 실제 사용처를
    적는다). kustomize helmCharts 인플레이트는 AppProject `sourceRepos`의 통제 밖이라 이 표가 차트 출처의 유일한 통제다.
  - 12.2 `HELM-version` 항목마다 `version`이 비어 있지 않다(없으면 kustomize가 받는 시점의 최신 차트를 쓴다 — 값은 표로 고정하지 않는다).
  - 12.3 `HELM-legacy` kustomization 최상위 `helmGlobals`·`helmChartInflationGenerator`, `generators`·`transformers`가 부르는 로컬 파일의
    `kind: HelmChartInflationGenerator`(파일을 풀어 **문서 안의 모든 맵**에서 찾는다 — `kind: List`로 감싼 생성기도 kustomize는 풀어서 돌린다: 2026-09-30 G4
    리뷰 A3 · 그 파일을 풀어 읽지 못하면 FAIL — fail-closed), 파일 열거의 YAML에 든 `kind: HelmChartInflationGenerator` 문서.
  - **검사 1보다 먼저 판정한다**(`helm_src_scan` — 줄은 검사 12 자리에서 찍는다): 12.1–12.3에 걸린 kustomization과 그것을 base로 끌어오는
    kustomization은 검사 1이 렌더하지 않고 `1 KUST — kustomize build 건너뜀: <디렉터리> — 차트 출처 판정(<사유>)에 걸렸다`로 남긴다 — 허용하지 않은
    출처에서 차트를 받아 오는 것 자체가 막아야 할 일이다. 그래서 검사 1의 출력이 바뀌는 것은 걸린 kustomization뿐이고, 12.1–12.3 픽스처
    (`fixtures/helm-src/{repo,version,legacy,block}`)는 helm·네트워크 없이 돈다.
  - 12.4 `HELM-argocd` helmCharts를 쓰는 kustomization이 하나라도 있으면 `bootstrap/argocd` **렌더**의 ConfigMap `argocd/argocd-cm`의
    `data."kustomize.buildOptions"`를 공백으로 나눈 **낱말** 중 `--enable-helm` · `--enable-helm=<값>`을 pflag처럼 읽어 참이어야 한다. Argo CD는 이 값을
    `strings.Fields`로 나눠 kustomize 인자로 붙이므로 공백은 Go `unicode.IsSpace`의 전 집합이다(줄바꿈 · U+2028 · NBSP 포함 — 정규식 `\s`는 그중 일부라
    그 글자로 붙여 쓴 `--enable-helm=false`를 한 낱말 안에 숨긴다: 픽스처 `eq-space`). `--enable-helmfoo`는 낱말이 아니다. 값은 pflag의 불리언 플래그 규칙을
    따른다(2026-09-30 G4 리뷰 B1 — 전에는 `=true`를 낱말로 보지 않아 동작하는 설정을 FAIL시켰다): 맨 `--enable-helm`은 참, `=<값>`은 strconv.ParseBool의
    참(`1`·`t`·`T`·`TRUE`·`true`·`True`)·거짓(`0`·`f`·`F`·`FALSE`·`false`·`False`)이며, 같은 플래그가 여럿이면 **마지막 값**이 이긴다. 그 밖의 값이 하나라도
    있으면 pflag가 그 자리에서 멈춰 kustomize build가 실패하므로 FAIL이다. 검사 1은 kustomization마다 `--enable-helm`을 스스로 붙이므로 이 키가 사라져도
    로컬·CI 렌더는 통과하고 라이브 repo-server만 멈춘다 — 그 틈을 이 판정이 막는다. `bootstrap/argocd`가 없으면 저장소 루트에서는 FAIL, 부분 트리
    (픽스처)에서는 대상 없음이다. 렌더가 없으면(검사 1 실패 · 건너뜀) fail-closed.
  - 12.5 `HELM-chartsdir` `--root` 트리(`.git` · 루트 `tests/` 제외)에서 이름이 `charts`인 디렉터리(심볼릭 링크 포함)는 helmCharts를 쓰는 kustomization
    **바로 아래**(kustomize의 인플레이트 캐시 자리 — `.gitignore` 대상)에만 있을 수 있다. 캐시 안(받은 차트의 하위 차트 `charts/`)은 보지 않는다. 파일
    열거와 7.4의 파일 찾기는 경로에 `/charts/`가 든 곳을 통째로 건너뛰는데(`-not -path '*/charts/*'` — 그대로 둔다), 이 판정이 "건너뛰는 곳은 인플레이트
    캐시뿐"을 보장한다. 캐시 자리는 허용이고 그 안은 보지 않으므로 검사 1이 캐시를 만들기 전후 결과가 같다.
  - 12.4·12.5 픽스처는 `tests/.tmp/`에 만드는 임시 트리다(`.gitignore`의 앵커 없는 `charts/` 때문에 이름이 `charts`인 디렉터리 아래의 파일은 커밋되는
    픽스처로 만들 수 없다 — 원본 `fixtures/helm-src/tree/` + argocd-cm 변형 `fixtures/helm-src/argocd-cm/`). helmCharts 인플레이트는 네트워크를 쓰지
    않는다: kustomize는 `<kustomization>/charts/<name>-<version>/<name>/`에 차트가 이미 있으면 받지 않고 그것을 쓰므로(v5.8.1 `chartExistsLocally`)
    자기검사가 그 자리에 작은 차트(ConfigMap 1장)를 둔다(helm은 필요하다). 12.4의 PASS 경로는 실제 트리 실행이 확인한다(임시 트리 `ok` 변형도 본다).
    argocd-cm 변형: `no-flag`·`helmfoo`·`no-key`(낱말·키 없음) · `ok`·`eq-true`(통과 — 앞의 `=false`를 뒤의 `=true`가 이긴다) · `eq-false`(앞의 맨 플래그를
    뒤의 `=false`가 이긴다) · `eq-invalid`(`=yes` — 읽지 못하는 값) · `eq-space`(U+2028로 붙인 `=false`). 저장소 루트에서 `bootstrap/argocd`가 없는 분기는
    `helm-src-root-no-argocd`(임시 트리의 `tests/`에 `validate.sh` 사본 — 검사 13의 `rbac-root-*`와 같은 방식)가 본다.
- 검사 12가 **보지 않는 것**:
  - **원격 base**(URL · `git@`)의 helmCharts — 따라가지 않는다(kustomize는 빌드 때 받아 그 helmCharts도 인플레이트한다). 지금 원격 base는
    `bootstrap/argocd`의 install.yaml(파일 — kustomization이 아니다) 하나다.
  - 인플레이트 캐시 자리에 **커밋된** 차트: kustomize는 캐시 자리에 차트가 있으면 저장소에서 받지 않고 그것을 쓴다 — `.gitignore`의 `charts/`를
    `git add -f`로 넘겨 차트를 커밋하면 허용 목록의 저장소가 아닌 내용이 렌더된다(렌더를 보는 검사는 그 렌더를 본다 — 출처만 통제 밖이다). 12.5는
    캐시 안을 보지 않는다.
  - 차트 **내용**과 버전 태그의 가변성(kustomize helmCharts에는 digest 필드가 없다), `valuesFile`·`additionalValuesFiles`의 내용(렌더를 보는 검사가 결과를 본다).
  - Argo CD 쪽의 다른 설정: 버전별 옵션 `kustomize.buildOptions.<버전>`·`kustomize.path.<버전>`, 라이브 argocd-cm(12.4는 Git의 렌더만 본다).
  - 12.4의 낱말 해석 중 `--enable-helm` 밖의 pflag 규칙: 값을 받는 플래그 뒤에 `=` 없이 오는 낱말은 그 플래그의 값으로 삼켜지고(`--helm-command --enable-helm`이면
    helm은 켜지지 않는다) `--` 뒤의 낱말은 플래그가 아니다 — 판정은 `--enable-helm` 낱말들만 보고 다른 플래그의 문법은 보지 않는다(그런 설정은 helm을 켜지
    못하거나 인자 오류로 kustomize build를 멈춰 Argo의 렌더 실패로 드러나지만, 이 판정은 PASS로 볼 수 있다).
- 검사 13(`RBAC` — T047 G4b · 계약 §validate.yml 4 「(T047) 권한 경계 — 문자열이 아니라 규칙 구조로 본다」)이 **보는 것**: kustomize **렌더 전부**(모든
  kustomization — Argo가 적용하지 않는 pod의 `base` 등도 합친다: 넓게 잡는 쪽이다)의 RBAC 객체(apiVersion `rbac.authorization.k8s.io/…` · kind
  `Role`·`ClusterRole`·`RoleBinding`·`ClusterRoleBinding`). 검사 10이 `platform/reloader` 렌더 하나의 안만 보던 것을 넘어, 다른 컴포넌트의 렌더가 같은 계정에
  권한을 주거나 토큰 발급 규칙을 새로 넣는 경로를 본다. 판정은 문자열 찾기가 아니라 **규칙의 구조**(목록의 원소)다 — 와일드카드와 주체 표기의 여러 형태가 같은
  권한을 준다. 렌더마다 yq 한 번으로 역할·토큰 발급 규칙·바인딩·주체를 행으로 뽑아 **모든 렌더를 모은 뒤** 판정한다. 기준선은 2026-09-29 main `82dd85e`
  실측값이고, `validate.sh`의 `RBAC_*` 표가 계약의 유일한 코드 사본이다.
  - **렌더만 봐도 되는 전제**: Argo가 적용하는 것은 kustomization의 렌더이거나 directory source 경로(`clusters/oci-k3s/apps`)의 파일이다. 뒤쪽은 11.4가
    "문서는 Application(`argoproj.io/…`)뿐"으로 닫는다 — 그 경로에 RBAC를 두면 11.4가 FAIL한다. 렌더 안에 숨는 목록 객체(items 안의 RBAC)는 11.1이,
    Application 수준에서 렌더를 바꾸는 경로(source 오버라이드 등)는 7.4가, kustomization 열거 밖에서 렌더되는 링크된 컴포넌트는 11.5가 막는다.
  - 13.1 `RBAC-token` **토큰 발급 규칙** — 규칙 **하나 안에서** `apiGroups` ∋ `""`·`*` 그리고 `verbs` ∋ `create`·`*` 그리고 `resources` ∋
    `serviceaccounts/token`·`*`·`*/token`(Kubernetes RBAC의 `ResourceMatches`는 `*`와 `*/<subresource>`만 와일드카드로 읽는다 — `*/token`은 모든 리소스의
    token 하위 리소스라 `serviceaccounts/token`이 맞는다: 2026-09-30 계약에 더했다 · 코드 판독, 라이브 미실측) · 초판의 `serviceaccounts/*`·`*/*`(아무것도 뜻하지 않는 문자열이지만 계약대로
    엄격한 쪽으로 잡는다)(목록이 아니거나 없는 필드는 빈 목록 · `apiGroups`의 원소 `null`은 `""`로 읽는다 — Go의 JSON
    해석은 문자열 자리의 null을 빈 문자열로 남긴다: 코드 판독, 라이브 미실측) — 을 가진 역할은 기준선 둘뿐이다: ① ClusterRole `argocd-application-controller`(이름만 본다 — 와일드카드 규칙 · GitOps 컨트롤러의
    고유 권한) ② Role `external-secrets/eso-token-create` — 토큰 발급 규칙이 **하나**이고 `apiGroups`·`resources`·`verbs`가 정확히 `[""]`·`[serviceaccounts/token]`·
    `[create]`이며 `resourceNames`가 `eso-platform`·`eso-dev`·`eso-prod`·`eso-data`·`eso-ca-reader`와 집합으로 같다(없음 · 빈 목록 · 여분 이름 FAIL). 같은 이름이
    여러 렌더에 나타나면 **나타난 것마다** 판정한다(다른 컴포넌트가 같은 이름으로 넓은 규칙을 정의하는 경로). 규칙 A가 조건 하나를, 규칙 B가 다른 조건을 채우는
    역할은 해당 없다(`rbac/pass`의 `split`).
  - 13.2 `RBAC-extref` `roleRef`가 ClusterRole이고 그 이름의 ClusterRole이 **어느 렌더에도 없는** 바인딩(내장 역할 등 — validate가 규칙을 볼 수 없다)은
    기준선 둘(`ClusterRoleBinding agent-view-view → view` · `ClusterRoleBinding vault-server-binding → system:auth-delegator` — 바인딩 kind·이름·대상 이름의 세
    값으로 대조)뿐이다. RoleBinding → Role은 **같은 ns**의 그 Role이 어느 렌더에 있어야 하고, ClusterRoleBinding → Role과 `roleRef.kind`가 둘 밖인 것은 FAIL.
    다른 컴포넌트의 렌더가 정의한 ClusterRole을 가리키는 것은 통과다("렌더에 있는 ClusterRole"은 모든 렌더를 합친 이름 집합이다).
  - 13.3 `RBAC-builtin-name` 렌더된 ClusterRole의 이름이 `cluster-admin`·`admin`·`edit`·`view`이거나 `system:`으로 시작하면 FAIL — 13.2가 "그 이름이 렌더에
    있는가"로 내장 역할을 가려내므로, 같은 이름을 함께 렌더해 내장 역할에 거는 바인딩을 "렌더된 역할"로 보이게 하는 경로를 닫는다(그 바인딩은 13.2가 아니라
    여기서 걸린다).
  - 13.4 `RBAC-subject` 모든 바인딩의 주체는 `kind: ServiceAccount`이고 `name`·`namespace`가 비어 있지 않다. `User`·`Group`(계정을 포함하는 그룹
    `system:serviceaccounts[:<ns>]`·`system:authenticated`, 계정의 사용자 이름 표기 `system:serviceaccount:<ns>:<name>`) · ns 없는 ServiceAccount(RoleBinding에서는
    API 서버가 바인딩의 ns로 채워 읽는다) · 이름 없는 ServiceAccount · 맵이 아닌 주체 · 목록이 아닌 `subjects`는 FAIL. 사람·그룹 주체가 필요해지면(OIDC 관리자
    등 — T084) 계약에 행을 더한다.
  - 13.5 `RBAC-reloader-subject` 주체 `ServiceAccount reloader/reloader`를 가진 바인딩은 `platform/reloader` 렌더에만 있을 수 있다(다른 컴포넌트 렌더가 Reloader에게
    Secret 읽기 권한을 주는 경로). 그 렌더 안의 장수·모양은 검사 10이 본다 — PASS 줄은 그 렌더 안의 장수를 참고로 적는다.
  - 13.6 `RBAC-aggregation` `aggregationRule` 키를 가진 ClusterRole 금지(합쳐진 결과 규칙은 렌더에 없다) · `rbac.authorization.k8s.io/aggregate-to-`로 시작하는
    라벨(값은 보지 않는다 — `"false"`도 센다)을 가진 ClusterRole은 기준선 다섯(`cert-manager-cluster-view`·`cert-manager-edit`·`cert-manager-view`·
    `external-secrets-edit`·`external-secrets-view`)뿐이다. `agent-view-view`가 내장 `view`에 걸려 있으므로, 새 ClusterRole이 `aggregate-to-view`로 Secret 읽기를
    더하면 에이전트의 읽기 전용 자격이 Secret을 읽게 된다.
  - 13.0 `RBAC-render` fail-closed: yq 추출 실패 · 추출 행의 모양 이상(종류·구분자 수·수 필드) · **렌더가 없는 kustomization**(빌드 실패 · 검사 12의 사전
    판정으로 건너뜀) — 합친 집합이 불완전하므로 그룹 PASS 줄을 찍지 않는다. kustomize가 없으면(helmCharts를 쓰는 kustomization이 있는데 helm이 없어도)
    `need_tool`로 SKIP(또는 CI에서 fail-closed)이다.
  - **완전성**: "기준선의 것이 있는가"(역할 2 · 바인딩 2 · 라벨 ClusterRole 5)는 `--root`가 저장소 루트일 때만 요구한다(13.0이 나면 보지 않는다 — 빠진 렌더에
    있을 수 있다). 부분 트리(픽스처)에서는 기준선 **밖의 것**만 FAIL이고, RBAC 객체가 하나도 없으면 "대상 없음" PASS다.
  - PASS 줄(`13 RBAC` 한 줄)은 본 것의 수를 적는다: 렌더 수 · Role · ClusterRole · 바인딩(RoleBinding · ClusterRoleBinding) · 주체 · 토큰 발급 규칙을 가진 역할 ·
    렌더되지 않은 ClusterRole을 가리키는 바인딩 · Role을 가리키는 RoleBinding · aggregate-to-* 라벨 ClusterRole · `platform/reloader` 렌더 안의 Reloader 주체
    바인딩. 실제 트리(2026-09-30): 렌더 29 · Role 20 · ClusterRole 23 · 바인딩 40 · 주체 40 · 토큰 발급 역할 2 · 렌더되지 않은 역할을 가리키는 바인딩 2 ·
    라벨 ClusterRole 5 · Reloader 주체 바인딩 5(계약의 실측 기준선과 같다).
  - 픽스처: 부정 `fixtures/rbac/{token,extref,builtin-name,subject,reloader-subject,aggregation,render-fail}` · 경계(통과) `fixtures/rbac/pass`(PASS 줄을 개수까지
    단언한다 — 토큰이 아닌 규칙 셋 · 기준선 ①·② · 다른 렌더의 ClusterRole을 가리키는 바인딩 · 기준선 바인딩 2 · 기준선 라벨 ClusterRole 5). 저장소 루트 분기는
    `tests/.tmp/`의 임시 트리로 돈다 — 트리의 `tests/`에 `validate.sh` 사본을 넣으면 스크립트가 그 트리를 저장소 루트로 삼는다: `rbac-root-ok`(= `rbac/pass`) ·
    `rbac-root-missing`(빈 트리 — 기준선 9개가 모두 없다고 FAIL). 경계 케이스는 분기를 바꾼 사본으로 변이 시험을 했다(2026-09-30 — 조건 셋을 하나씩 뺀 판정 ·
    규칙을 합쳐 본 판정 · 렌더된 ClusterRole 집합 무시 · 기준선 표 무시 · resourceNames 순서 비교 · ①의 모양 고정 · Reloader 렌더 제외 없음 — 모두 해당 케이스가 깨졌다).
- 검사 13이 **보지 않는 것**(계약 「보지 않는 것」):
  - 기준선의 다섯 ClusterRole(aggregate-to-* 라벨)을 통해 내장 `view`·`edit`·`admin`이 **얼마나** 넓어졌는지 — 토큰 발급 규칙(13.1) 밖의 규칙 내용은 보지
    않는다(차트 올림으로 그 규칙이 바뀌는 것 포함).
  - **`secrets` 생성 권한으로 `kubernetes.io/service-account-token` 형식의 Secret을 만들어 토큰을 얻는 경로** — 2026-09-29 실측으로 그 권한을 가진 규칙은
    8개다(Argo CD · cert-manager · external-secrets 컨트롤러). Secret을 만드는 것이 이 컨트롤러들의 본업이라, 기준선으로 고정하면 차트를 올릴 때마다(규칙이
    바뀌거나 늘 때마다) 계약을 고쳐야 한다 — 고정하지 않았다. 후속은 모노레포 설계 문서(`specs/003-platform-foundation/design/t047-design.md`) §6 H8-1(converge).
  - `escalate`·`bind`·`impersonate` 동사를 통한 권한 상승(오늘은 `argocd-application-controller`의 `*`뿐).
  - 차트가 **런타임에** 만드는 RBAC(렌더에 없다) · 클러스터에 손으로 만든 객체.
  - 네임스페이스가 없는 Role·RoleBinding의 ns — 렌더의 글자(`-`)로 맞춘다(Argo는 둘 다 Application의 destination ns에 만든다). 실제 트리의 RBAC는 모두
    ns를 적는다.
- 검사 3.9 · 13.7 · 14(T075 · 계약 §validate.yml 3 「(T075 보정 2026-11-17) 앱 렌더 검사 — 3.9 · 14.0–14.8」 · §validate.yml 4 「AppProject」 — 검사 번호 · 이름 ·
  FAIL 조건의 정본은 설계 `design/t075-design.md` D9와 그 계약 줄이다. `validate.sh`의 `APP_*` 표가 pod 표 · 딸린 표(ConfigMap 키 · 값 · ExternalSecret `data[]` ·
  컨테이너 `env[]`) · 금지 env · AppProject 허용 · 금지 목록 · 앱 Application 꼴의 유일한 코드 사본이다)가 **보는 것** — 관문 밖 dev overlay와 관문 안 prod overlay ·
  base의 렌더가 pod 표를 벗어나지 못하게 하고, 앱 Application · AppProject의 꼴로 dev/prod 경계를 묶는다. "overlay 렌더" = `apps/<pod>/overlays/<env>`의 kustomize 렌더:
  - 3.9 `ES-app` — `apps/**`의 ExternalSecret(원본 + 렌더): `dataFrom` · `templateFrom`(어느 자리든) 금지 · `target.template` 필수 · `mergePolicy: Merge` 금지 ·
    `refreshInterval` `5m` · `refreshPolicy` `Periodic` · `creationPolicy` `Owner`(명시 — 생략도 FAIL). overlay 렌더의 ES마다 pod 표: 이름 ∈ {`<pod>-env`,
    `<pod>-migrate`} · `secretStoreRef` = {ClusterSecretStore, `vault-<env>`} · `data[]` = 표(순서 · 개수 · secretKey · key · property — `<env>/dragonfly/admin` ·
    다른 pod 경로 · 순번 바꿔치기) · 항목 키 = {secretKey, remoteRef}(항목별 `sourceRef` 금지) · remoteRef 키 = {key, property} · `target.template` = 같은 트리
    `apps/<pod>/base` 렌더의 같은 이름 ES의 것(sort_keys JSON 글자 그대로 — 호스트 · `sslmode` · 키를 바꾸는 dev 패치).
  - 13.7 `RBAC-appproject` — kind AppProject(argoproj.io/…)는 `clusters/oci-k3s/projects` · `bootstrap/argocd`의 렌더와 그 두 디렉터리의 원본 파일에만(파일 + 렌더 —
    11.x의 문서 행을 쓴다). 그 두 렌더의 `dev` · `prod` = 허용 목록 정확히 8종(group 포함 · 순서 무관 · 중복 금지) · 금지 목록 ⊇ 6종 · `destinations` 정확히 하나
    {server, namespace `jt-<env>`}(`name` 금지 — sort_keys JSON) · `clusterResourceWhitelist: []`. 부분 트리에서도 그대로 본다(13의 완전성 예외 — 계약 S-2).
    렌더가 빠진 kustomization이 있으면(13.0) 13.7 그룹 PASS 줄을 찍지 않는다.
  - 14.0 `APP-app` — `clusters/oci-k3s/apps/` 바로 아래 `*.yaml` · `*.yml`마다 문서 정확히 1개(빈 문서 제외) · kind Application · `metadata.name` = 파일 이름. 이름
    `^(.+)-(dev|prod)$` Application(literal — `platform-x-prod`도 앱 꼴을 받는다): `metadata.namespace` argocd · project = env · destination = {server, `jt-<env>`} ·
    `destination.name` 금지 · spec 키 넷 · syncPolicy = 앱 꼴(sort_keys JSON 정확 일치 — `managedNamespaceMetadata` · `CreateNamespace` · `retry`는 따로 짚는다) ·
    finalizers = `[resources-finalizer.argocd.argoproj.io]` · `source.path` 렌더의 namespaced 객체 ns = `jt-<env>` · cluster 범위 객체 0(kind 표 = 내장 목록
    `APP_CLUSTER_KINDS` + 렌더 CRD의 `spec.scope: Cluster`). `source.path`가 트리에 없으면(부분 트리) 렌더 판정은 건너뛰고 PASS 줄에 센다. (T075 보정 2026-11-18 —
    GP-1 리뷰 G1B-2) 이름과 무관하게 모든 Application 문서: `spec.project` ∈ {`dev`, `prod`}이면 이름 = `^(.+)-<project>$` — dev/prod 프로젝트는 `<pod>-<env>` 꼴
    이름(= 파일 이름 · 관문이 `*-prod.yaml`로 알아본다)만 쓸 수 있다.
  - 14.1 `APP-env` — overlay 렌더의 pod 템플릿 컨테이너(init 포함): ① 실효 env 이름(env[] ∪ envFrom 접두 + ConfigMap data 키 · ES target 키(template.data — Merge거나
    template이 없으면 data[].secretKey도)) 금지 목록 ② envFrom · valueFrom이 같은 렌더 밖 ConfigMap · Secret(그 밖의 valueFrom 키도 금지) ③ Secret `<pod>-migrate`
    참조(envFrom · secretKeyRef · volumes secret · projected)가 PreSync hook Job `<pod>-migrate` 밖(kind 무관 — 3.5는 projected · Pod를 보지 않는다) ④ (pod 표)
    envFrom 항목 JSON 목록 정확 일치 · env[] 이름 ⊆ 표(표에 없는 (워크로드, 컨테이너)는 ∅) · env[] 이름 ∩ ConfigMap · ES template.data 키 = ∅ · ConfigMap 키 ∩
    ES(`<pod>-env`) template.data 키 = ∅.
  - 14.2 `APP-cm` · 14.4 `APP-values` — **대상 없음 규칙은 이 둘에만**: 그 overlay 렌더에 pod 템플릿 객체(Deployment · Job · CronJob · Pod · StatefulSet · DaemonSet)가 0개면
    대상 0(PASS 줄의 「대상 없음 N개(대상 0)」). 하나라도 있으면 ConfigMap `<pod>-config` 하나 · 키 집합(data + binaryData) · 값 꼴 · env별 값(`=` 글자 · `~aud` ·
    `~cn` · `@` 원소 집합) · 면제 상한 · dev = prod 복사(두 overlay가 모두 대상일 때). 14.4는 ConfigMap이 없으면 fail-closed로 함께 FAIL한다. **표에 없는 pod(또는
    dev · prod 밖의 env)의 overlay 렌더가 객체를 하나라도 가지면 14.2 FAIL** — 계약은 이 문장의 코드를 정하지 않았고 그 항(「대상 없음 — 14.2 · 14.4에만」)의 첫
    검사에 둔다(그 렌더의 3.9 표 부분 · 14.1 ④ · 14.3 · 14.4는 돌지 않는다 — 14.1 ①–③ · 14.6 · 14.7은 돈다).
  - 14.3 `APP-ingress` · 14.6 `APP-image` · 14.7 `APP-kinds` — 있는 객체마다(대상 0은 그 객체가 0개일 때뿐): Ingress 이름 분류 · 공통 조건 · m2m · admin · Middleware /
    image = `ghcr.io/joshua92y/<pod>@sha256:<64 hex>` / kind ∈ 허용 목록 8종 · Secret 0 · Service ClusterIP(externalIPs · loadBalancerIP · nodePort 0). pod 템플릿
    객체 없이 Ingress만 있는 overlay(base를 뺀 dev)도 14.3을 받는다 — host는 ConfigMap이 없어 대조할 수 없으면 FAIL(fail-closed).
  - 14.5 `APP-hook` — `apps/**` · `platform/policies/tests/**`(원본 + 렌더): `helm.sh/hook`으로 시작하는 키 금지 · `argocd.argoproj.io/hook` 쉼표 토큰(공백 제거)
    집합 = 정확히 {PreSync}(빈 토큰 · 끝 쉼표 · 다른 값 · 대소문자 변형 FAIL) · PreSync는 ExternalSecret · Job `<pod>-migrate`만 · tests 경로의 hook은 0.
  - 14.8 `APP-remote` — `apps/**` · `platform/policies/tests/**`의 kustomization(원본) 경로 항목(`resources` · `components` · `bases` · `crds` · `generators` ·
    `transformers` · `validators` · `configurations` · `patchesStrategicMerge` · `patches[].path` · `patchesJson6902[].path` · `replacements[].path` ·
    `configMapGenerator`/`secretGenerator`의 `files` · `envs` · `env` · `openapi.path`). (T075 보정 2026-11-18 — GP-1 리뷰 G1A-1 · G1A-2 · G1B-3) FAIL: ① kustomize
    5.8.1이 원격으로 읽는 꼴(소스 `api/internal/git/repospec.go` · `loader/fileloader.go` — 대소문자 무시 `git::` 접두 · `ssh/https/http/file://` · `<user>@`(scp 꼴) ·
    `github.com/` · `github.com:`) · `://` · `git@` · 절대 경로 · `:` 이나 `@`가 든 항목 ② 역슬래시 · 제어 문자 · 따옴표(JSON 이스케이프 — 역슬래시는 Windows에서
    경로 구분자다: `'../dev/x\n'`이 Windows 렌더에서 `overlays/dev/x/n`이 됐다) ③ **저장소 안의 실재 경로가 아님**(원격 꼴 열거에 기대지 않는다 — kustomize는
    파일로 읽지 못한 항목을 원격 ref로 다시 읽어 `git fetch`한다) ④ **인라인** `generators` · `transformers` · `validators` 항목(항목 문자열을 YAML로 읽어
    스칼라가 아니면 — 줄바꿈 여부로 가르지 않는다: 인라인 PatchTransformer의 `path: http://…`가 원격 내용을 끌어온다). 인라인 `patchesStrategicMerge`(맵)는
    경로가 아니라 건너뛴다 · generator `files`의 `key=`는 떼고 본다. `apps/**`는 경로 가둠: `apps/<pod>/` 밖 · overlay 항목이 같은 디렉터리의 파일도 정확히
    `../../base`도 아님 · base 항목이 같은 디렉터리의 파일이 아님(둘 다 하위 디렉터리 금지 — 중첩 kustomization · Component가 관문 밖 `overlays/dev/**`를 끌어오는
    길) · `helmCharts` · `secretGenerator` FAIL. kustomize의 기본 load restrictor(RootOnly — root 밖 파일 금지)는 **로컬 경로만** 막는다: http(s) URL은
    restrictor보다 먼저 내려받는다(kustomize 5.8.1 `api/internal/loader/fileloader.go`의 `Load` — `IsRemoteFile`이면 GET · 리뷰 A G1A-7 · 리뷰 B 실측: overlay
    `patches: [{Path: <URL>}]`의 내용이 렌더에 들어갔다). 그래서 이 검사가 렌더 전에 항목을 보고, 디렉터리 항목까지 본다. 읽는 키는 소문자 정본 철자뿐이다 —
    `Components:` · `patches[].Path` 같은 철자 변형(최상위 · 중첩)은 11.7이 건다. (T075 보정 2026-11-18 — 재검토 G1A-8) `platform/policies/tests/**`는 최상위
    키 ⊆ {`apiVersion`, `kind`, `namespace`, `resources`} · `resources[]` 문자열 · 그 밖 자리의 맵 · 목록 FAIL(같은 디렉터리 transformer 설정 **파일** 안의
    `path: https://…` · `helmCharts[].valuesFile` · 중첩 철자 변형이 원격을 끌어왔다 — 항목 판정으로 닫히지 않는 자리를 없앤다 · 새 키는 계약 14.8 줄을 먼저
    고친다) · (마지막 재검토 G1B-6) 항목 = 그 kustomization과 **같은 디렉터리의 파일**뿐(apps base와 같은 판정 — 하위 디렉터리 · 디렉터리 항목 · 그 밖으로
    풀리는 항목 FAIL: `-e`만 보던 판정은 디렉터리 항목을 통과시켜, 키 검사가 열지 않는 루트 `tests/` 아래 kustomization을 tests 렌더가 끌어올 수 있었다).
    없는 항목은 「저장소 안의 실재 경로가 아니다」로 먼저 드러난다. PASS 줄의 「helmCharts · secretGenerator 0」은 `apps/**`의 말이다 — tests 범위는 키
    집합이 helmCharts를 막는다. 픽스처: `tests-res-{subdir,roottests,parent}`.
  - 14.9 `APP-kust-keys`(T075 보정 2026-11-18 — 계약 「표 밖 새 검사 셋」) — `apps/<pod>/base`의 kustomization(세 이름) 최상위 키 = 정확히 {`apiVersion`, `kind`,
    `resources`} · `apps/<pod>/overlays/<env>`의 것 ⊆ {`apiVersion`, `kind`, `namespace`, `resources`, `images`, `patches`}(키 글자 그대로). (재검토 G1B-4) **모든
    깊이**: `resources[]` 항목 = 문자열 · `images[]` 항목 키 ⊆ {`name`, `newName`, `digest`} · `patches[]` 항목 키 ⊆ {`target`, `patch`}(인라인 패치만 — 패치 파일
    `path`와 `options`는 없다: 앱에서 경로를 받는 중첩 자리를 아예 없앤다) · `patches[].target` 키 ⊆ {`group`, `version`, `kind`, `name`, `namespace`,
    `labelSelector`, `annotationSelector`}(철자 정확히) · 그 밖 자리의 맵 · 목록 · 같은 맵의 중복 키 FAIL. 새 키는 계약 14.9 줄을 먼저 고친다.
- 검사 1 **네트워크 없는 렌더**(T075 보정 2026-11-18 — 계약 「표 밖 새 검사 셋」 · 재검토 G1B-4 · 방어 겹): `apps/**` · `platform/policies/tests/**`(경로 성분
  단위 — `platform/policies/testsx`는 밖)의 `kustomize build`는 그 서브셸에서만 HTTP(S) · ALL 프록시(대문자 · 소문자) = 닫힌 로컬 포트 `127.0.0.1:9` · `NO_PROXY`
  비움 · `GIT_ALLOW_PROTOCOL=none`(git 전송 전부 금지 — kustomize의 원격 ref는 `git fetch`이고 이 렌더는 git이 필요 없다. `file`로 두면 `file://` 로컬
  저장소의 다른 ref가 렌더됐다 — 마지막 재검토 G1B-5 실측 · `none`이면 `transport 'file' not allowed`) · `GIT_SSH_COMMAND=false` · 묻지 않음
  (`GIT_TERMINAL_PROMPT=0` · `GCM_INTERACTIVE=never`)으로 돈다. 원격을 끌어오는 항목이 키 검사(11.7 · 14.8 · 14.9)를 어떻게든 지나가도 렌더 실패(1 KUST)로
  떨어진다. `platform/**` 렌더(helmCharts 차트 pull)와 kubeconform(스키마 내려받기)에는 걸지 않는다. **한계**: Go net/http는 루프백(`127.0.0.1` ·
  `localhost`) 주소를 프록시하지 않는다 — 러너 안의 로컬 HTTP 서버는 이 겹이 막지 못한다(외부 네트워크만 막는다 · 그 길은 키 검사가 닫는다). 그래서 자기검사
  (`nonet-render-env`)는 로컬 서버가 아니라 kustomize 심으로 렌더 프로세스의 env를 본다(심이 build마다 env를 한 줄로 찍고 실패한다 — 앱 · tests 렌더 = 차단
  값 · `platform/vault` · `platform/policies/testsx` = 바깥의 감시 값 그대로). PASS 줄 끝에 `네트워크 없는 렌더 N개`를 적는다.
- 검사 11.7 `FMT-kust-keys`(T075 보정 2026-11-18 — 계약 「표 밖 새 검사 셋」 · GP-1 리뷰 G1B-1 · 번호 정정: 처음 적은 11.5는 기존 `11.5 FMT-symlink`와 겹쳤다)가
  **보는 것**: 모든 kustomization 파일(세 이름 · `KUST_FILES`)의 최상위 키. kustomize 5.8.1은 이 파일을 `sigs.k8s.io/yaml` → `encoding/json`
  (`DisallowUnknownFields`)으로 읽는다 — 필드 이름을 대소문자 무시 · 유니코드 단순 접기(`ſ` → `s` · 켈빈 `K` → `k`)로 맞추고 같은 필드가 둘이면 뒤의 것이 이긴다.
  그래서 `Components:` · `RESOURCES:` · `reſources:`는 kustomize에는 정본 필드인데 소문자 키만 골라 읽는 검사(7.3 · 12.x · 14.8)에는 보이지 않았다(리뷰 B 재현 —
  prod overlay의 `Components:`가 관문 밖 `overlays/dev/**` Component로 prod Deployment에 인자를 넣었고 1 KUST · 14.0–14.8이 모두 PASS였다). FAIL: ① 키에 ASCII 밖
  글자 ② ASCII 소문자로 접으면 정본(`KUST_FIELDS` — kustomize 5.8.1 `api/types/kustomization.go` JSON 태그 32 + TypeMeta 2)과 같은데 철자가 다름 ③ 정본 밖
  ④ 같은 문서 안의 중복 키 · 앵커 · 별칭 · 병합 키(`<<`) · 명시 태그(문서 어디든 — 키 노드 포함) · 맵이 아닌 문서(빈 문서는 건너뛴다). yq v4.53.6은 중복 키를
  둘 다 열거하고(`keys`) 값은 뒤의 것을 준다(실측) — 그래서 키를 `keys[]`로 열거해 센다(`to_entries`는 별칭 키를 풀어 버린다). 픽스처: `kust-keys-{case,fold,
  unknown,dup,anchor,merge,tag}`(case = 리뷰 B cik-comp · fold = `reſources`).
  - (재검토 G1B-4) **중첩**: 경로를 받는 구조체 항목(`KUST_NESTED` — `patches[]` · `patchesJson6902[]`(Patch) · `replacements[]`(ReplacementField) ·
    `configMapGenerator[]`(ConfigMapArgs) · `secretGenerator[]`(SecretArgs) · `helmCharts[]`(HelmChart) · `helmGlobals`(HelmGlobals) · `openapi`)의 **직속 키**도
    ① ASCII 밖 글자 ② 그 구조체 정본 필드(5.8.1 소스 JSON 태그 — `json:",inline"` 끼운 구조체는 펼친다)와 대소문자만 다름 ③ 같은 항목 안의 중복(접기 전 —
    같은 키 둘 · 접은 뒤 — `path`와 `Path`: encoding/json은 마지막 값을 쓴다) FAIL. kustomize는 중첩 구조체 필드도 대소문자 무시 · 유니코드 접기로 받는다(리뷰 B ·
    리뷰 A 실측: overlay `patches: [{Path: <URL>}]`를 가져와 렌더에 넣었고, 소문자 `path`만 보던 14.8은 PASS였다). 최상위 키를 ASCII 소문자로 접어 자리를
    고른다(철자 변형 최상위 키 아래도 본다). 보지 않는 것: 임의 키 맵(`commonLabels` · `labels[].pairs` · `*.options.labels` · `generatorOptions` ·
    `helmCharts[].valuesInline`)과 하위 구조체(`target` · `options` · `source` · `targets`)의 키 — 경로를 받지 않는다(앱은 14.9가 모든 깊이를 본다).
    정본 밖 중첩 키는 FAIL하지 않는다 — kustomize가 `DisallowUnknownFields`로 거부해 렌더가 실패한다(1 KUST). PASS 줄은 본 항목 수와 직속 키 수를 적는다.
    픽스처: `nested-path-{url,case,local,tests}`(url = 리뷰 B nested-path-url(dev) · case = 리뷰 A probe-nested-path(prod) — 둘 다 `AP_NONET` · local = 같은
    디렉터리 파일 · tests = tests 범위(14.8 키 집합도)) · `nested-patch-target-case` · `nested-fold-nonascii`(`fileſ` — 앱 · tests 밖) · `nested-dup`.
- 검사 11.6 `FMT-dirsource-files`(T075 보정 2026-11-18 · GP-1 리뷰 G1B-2)가 **보는 것**: `clusters/oci-k3s/apps/`(root Application의 directory source) 바로 아래 항목 =
  `*.yaml` · `*.yml` 파일과 `README.md`만 — kustomization 파일(세 이름 · 대소문자 무관) · 다른 확장자(`.json` · `.jsonnet` · `.txt` …) · 하위 디렉터리 · 링크 ·
  일반 파일이 아닌 항목 FAIL. 까닭: kustomization 파일이 하나 생기면 Argo가 이 디렉터리를 kustomize로 렌더하고(앱 종류 자동 판별), 그 렌더가 끌어오는 아무
  파일(예: `evil.txt` — project prod · 이름 evil)의 Application이 파일 기반 검사(7.1 · 14.0)와 관문(`*-prod.yaml`)을 모두 비켜 간다(리뷰 B kz-root 재현). 11.3은
  directory source로 판정된 경로만 보므로(kustomization 파일이 있으면 directory source가 아니다) 11.6은 이 디렉터리를 늘 본다. 승인 관문 `classify`가 같은 집합을
  PR 쪽 코드 없이 경로로 `need`로 본다. 픽스처: `dirsrc-{kustomization,json,subdir}` · 14.0 끝 `app-project-prod-name`.
  - PASS 줄은 대상 수를 적는다 — 실제 트리(T075 GP-1 · 2026-11-17)는 앱 overlay가 뼈대(렌더 0객체)라 3.9 · 14.1 · 14.3 · 14.6 · 14.7이 「— 대상 0」, 14.2 · 14.4가
    「대상 없음 2개(대상 0)」, 14.0이 「앱 Application 0개(대상 0)」를 적는다.
    GP-3(#64 · 2026-11-20) 뒤 실제 트리(`PASS 54 · FAIL 0 · WARN 4` — WARN은 기존 4b)는 대상이 있다: 14.0 앱 Application 2개 · source.path 렌더 2개의 객체 18개(dev 8 +
    prod 10) · 3.9 overlay 렌더 ES 4개(dev 2 + prod 2) · 14.1 · 14.6 컨테이너 10개 · 14.2 · 14.4 「대상 없음 0개(대상 0)」(14.4 dev ≠ prod 1쌍) · 14.3 Ingress 3개(m2m 2 ·
    admin 1) · Middleware 1개 · 14.7 객체 18개(Service 2개 ClusterIP).
  - 픽스처(임시 트리 — `validate.tests.sh` 「T075」 절 · 이름 = 설계 D9 표): 기준 `app-base-ok`(positive 앱 부분 — 새 코드 전부 PASS) · `app-skeleton`(대상 0 줄) ·
    `app-unknown-pod` · 3.9 `es-app-{datafrom,merge,refresh,admin-key,other-pod,extra-es,template-host,item-sourceref}` · 14.0 `app-{project-platform,dest-crossenv,
    overlay-clusterkind,file-name-mismatch,file-two-docs,ns-not-argocd}` · 14.1 `env-{forbidden,proxy,outside-ref,literal-override,sidecar-extra}` · `migrate-ref-
    {projected,pod}` · `envfrom-extra-cm` · `es-template-overrides-cm` · 14.2 `cm-{missing,placeholder,aud-form,cn-form,extra-key,second-configmap}` · 14.3 `ing-
    {host-alias,extra-path,admin-in-dev,priority,third-name,admin-entrypoint-web,only-foreign-host}` · `mw-extra-prefix` · 14.4 `val-{writes-prod-false,hosts-domain,
    exempt-extra,exempt-fga,env-same,team-domain,kafka-bootstrap}`(`exempt-fga` = T082 PR-2 — 이전 면제 값 셋은 dev · prod 값 FAIL · 상한 FAIL 0) · 14.5 `hook-{presync-postdelete,x-helm-postdelete,helm-predelete,tests-path}` · 14.6 `img-{no-entry,foreign,
    cronjob-no-deploy}` · 14.7 `kind-{tlsoption,secret}` · `svc-nodeport` · 14.8 `remote-{resource-https,git-ssh}` · `overlay-extra-dir` · `prod-{patch,cmgen}-from-dev` ·
    `base-component-outside` · `app-helmcharts` · `prod-nested-component-from-dev` · `base-nested-from-overlay` · 7.1 · 7.5 · 13.7 `argocd-path-platform` ·
    `argocd-placeholder-{projects,patch}` · `proj-in-platform` · `proj-prod-{whitelist-extra,dest-two,blacklist-short}`. (T075 보정 2026-11-18 — GP-1 리뷰) 11.7
    `kust-keys-*` · 14.9 `app-kust-{base,overlay}-extra` · 11.6 `dirsrc-*` · 14.0 `app-project-prod-name` · 14.8 `remote-tests-{forms,missing}`(tests 범위 —
    `remote-tests-forms`는 kustomize가 `git fetch`하므로 프록시를 `127.0.0.1:9`로 막은 환경으로 돌린다 · 네트워크에 나가지 않는다) · `inline-transformer`(리뷰 A
    probe-inline — URL은 `example.invalid`: 고정 포트에 기대지 않는다 · G1A-11) · `xform-backslash`(리뷰 B bsn-xform) · 사례 공백(G1A-5) `proj-file-only`(13.7 원본
    파일만) · `argocd-placeholder-{yml,kust}`(7.5 이름 변형). (재검토 G1B-4 · G1A-7 · G1A-8 · G1A-10) 11.7 중첩 `nested-*`(위 11.7) · 14.9 모든 깊이
    `nested-image-newname-case` · `app-kust-deep-extra`(`target.Kind`) · `app-patch-options` · `app-patch-path-local`(소문자 `path` · 같은 디렉터리 파일 — 14.8은
    받고 14.9가 막는다) · `app-image-newtag`(14.6에도) · `app-kust-base-missing`(빠짐 — `apiVersion` 없음: kustomize가 기본값을 채워 렌더는 같다) · 14.8 tests 키
    집합 `tests-{xform-file,helm-values,key-extra}`(리뷰 A probe-tests-xfile (a) · (b) · 키 여분) · `remote-configurations`(tests 범위 `configurations` 원격 ·
    비실재) · 검사 1 `nonet-render-env`(kustomize 심 — 위 「네트워크 없는 렌더」). (마지막 재검토 G1B-6) 14.8 tests 항목 = 같은 디렉터리 파일
    `tests-res-{subdir,roottests,parent}`(하위 디렉터리 kustomization · 루트 `tests/`의 디렉터리 · 상위 디렉터리 파일).
    단언 = 그 코드의 `+[FAIL] …` · `-[PASS] <코드>` · 다른 새 코드의 `-[FAIL]`(`AP_ALL` — 결함이 여러 코드에 걸리는 것이 정답이면 그 코드를 함께 준다 — 케이스 머리
    주석. 앱 kustomization의 허용 키 밖을 쓰는 14.8 변이 넷(`prod-cmgen-from-dev` · `base-component-outside` · `app-helmcharts` · `prod-nested-component-from-dev`)과
    `prod-patch-from-dev`(`patches[].path` — 재검토 G1B-4로 앱 `patches[]` 키가 {target, patch}가 됐다)는 14.9에도 걸린다).
  - 승인 관문 `classify`의 자기 시험(`classify-*` — 위 「CI 배선 상태」): need 다섯 갈래 + 깊은 경로 · `.yml` · 판정 실패(HEAD가 체크아웃에 없음) · (T075 보정
    2026-11-18) `clusters/oci-k3s/apps`의 `Kustomization` · `kustomization.yaml` · `evil.txt` · `x.json` · `sub/a.yaml` = need / skip = dev overlay · `<pod>-dev.yaml` ·
    `platform-*.yaml` · `platform/**` · `tests/**` · `.github/**` · 문서 · 성분이 다른 이름(`projects-x` · `argocd-x` · `prod-x` · `base-x`) · `clusters/oci-k3s/apps`의
    `platform-foo.yaml` · `x-dev.yaml` · `README.md`.
- 검사 3.9 · 13.7 · 14가 **보지 않는 것**:
  - probe · securityContext · command · args · 볼륨(③의 `<pod>-migrate` 참조 밖) — base는 모노레포 바이트 사본이고 그 모양은 모노레포(템플릿 렌더 단언 ·
    kubeconform-deploy · ia 시험)가 지킨다. overlay 패치로 바뀌는 command · args · 볼륨 · securityContext도 검사 밖이다 — prod overlay는 관문 안(운영자 승인),
    관문 밖 dev overlay는 dev 자격 범위의 임의 실행이라 받아들인 위험이다(jt-dev · jt-prod의 PSA enforce restricted가 securityContext 일부를 막는다).
  - env[] 의 **값**(이름만 본다 — `POD_NAMESPACE`를 리터럴로 바꾸는 것 등) · dev ↔ prod 값 맞바꿈(꼴이 같다 — 라이브 양성 탐침 `/session/check` 200이 잡는다 · T075 O-5c).
  - 렌더가 빠진 kustomization(검사 1이 FAIL한다 — 3.9 · 14.x의 PASS 줄은 렌더된 것만 센다 · 13.7은 PASS 줄을 찍지 않는다).
  - 저장소 루트의 AppProject 완전성(dev · prod가 **있어야** 한다는 것 — D9의 FAIL 조건에 없다. AppProject가 없는 트리는 대상 0이다 · 기존 `rbac-root-ok`의 `-[FAIL] 13.`
    단언과도 맞다). 그 둘을 지우는 PR은 승인 관문(`clusters/oci-k3s/projects/**`) 안이고, `platform-argocd`는 `prune: false`다.
  - 금지 env 목록과 템플릿 `_render.py`의 목록이 갈라진다(`FORWARDED_ALLOW_IPS` · `SCRIPT_NAME`은 이 검사에만 — 템플릿 쪽은 T116 후보 · 계약 C4).
  - 대소문자 변형 경로(`overlays/PROD`)와 directory source 경로의 하위 디렉터리 — 앞쪽은 7.1이 앱 Application의 경로를 소문자로 묶고, 뒤쪽은 11.3 · 11.6이 금지한다.
  - (T075 보정 2026-11-18 — 재검토 G1B-4 · G1A-7로 고침: 이 줄은 「11.5(→ 11.7)는 최상위 키만 본다 · 하위 필드가 가리키는 것은 파일이라 load restrictor가
    root 밖을 막는다」였다 — http(s) URL에는 틀린 전제였다: restrictor는 로컬 경로만 막고 원격 파일은 그 전에 내려받는다(fileloader.go `Load`)) `platform/**` 등
    앱 · tests 밖 kustomization의 **하위 구조체 키**(`patches[].target.Kind` · `replacements[].source` · `*.options` 같은 경로를 받지 않는 자리)의 철자 변형 —
    11.7 중첩은 경로를 받는 구조체 항목의 직속 키까지만 본다(앱은 14.9가 모든 깊이 · tests는 14.8이 최상위 키 집합으로 막는다). `platform/**`는 관문 밖
    admin 등가다(D7).
  - Application 문서가 `clusters/oci-k3s/apps` 밖(플랫폼 렌더 등)에 있는 경우 — 14.0 끝(project dev/prod 이름)은 그 디렉터리의 파일만 본다. `platform/**`의 렌더가
    Application을 만드는 길은 「남는 관문 밖」(admin 등가 — D7)이다.
- 검사 15(`AK` — T080 · 계약 §validate.yml 4 「(T080 보정 2026-12-03) platform/authentik 렌더(검사 15 AK)」 ⓪–⑬ — 검사 번호 · 이름 · FAIL 조건의 정본은 설계
  `design/t080-design.md` D5-2와 그 계약 줄이다. `validate.sh`의 `AK_*` 상수가 계약 줄의 유일한 코드 사본이고, 판 키 기록값 셋 `AK_CHART_PINS` · `AK_CHART_SECRET_KEYS` ·
  `AK_IMAGE_PINS`(`<판>=<값>` — 판 올림 PR이 **같은 대입 문자열 안에 공백으로** 새 판 행을 더한다)만 계약 밖이다)가 **보는 것** — Authentik 차트는 기본값이 PSA restricted ·
  최소 권한 · 비밀 분리와 어긋나고 `values.schema.json`이 없어 하위 키 오타가 조용히 무시되므로 values가 아니라 **렌더**(`platform/authentik`의 kustomize 렌더 하나)를 본다.
  판정 재료는 렌더를 yq로 한 번 풀어 낸 노드 행(노드마다 부모 경로 · 키 · 종류 · 값 JSON)이고 판정은 셸이 경로로 찾아 한다(값은 JSON 글자로 비교 — 문자열 `"1"` ↔ 수 `1` ·
  불리언 ↔ 문자열이 갈린다):
  - 15.0 `AK-render` — fail-closed(렌더 없음 · Deployment `authentik-server` · `authentik-worker`가 이름마다 정확히 하나가 아님 · yq 추출 실패 · 단계 표식 값 이상 ·
    저장소 루트에서 디렉터리 · Deployment 없음) · kustomization의 `helmCharts` `authentik` 항목이 있으면 그 판의 차트 tgz sha256 = `AK_CHART_PINS`. tgz는 그 repo의
    `index.yaml`에서 그 판 항목(정확히 하나)의 `urls[0]`을 읽어(상대 URL은 repo URL 기준 — 절대 경로 참조는 repo의 스킴 · 호스트) `https://`일 때만 받는다. 받는 명령은
    고정 인자 `curl -q -fsSL --proto =https --proto-redir =https --max-time 60 --max-filesize <상한>`(index · tgz 따로 1 MiB — 받은 뒤 크기도 본다)이고, 저장소 밖
    임시 디렉터리에 받아 대조 뒤 곧바로 지운다(helm 캐시를 쓰지 않는다). 받기 실패 · 판 행 없음 · 다름 = FAIL — 줄에는 URL까지만(`urls[0]` 값 — 상대면 푼 값 · 리다이렉트
    전 · 제어 문자는 `?` — 응답 본문 · curl 진단은 싣지 않고 종료 코드만). 12.1이 막은 repo에서는 받지 않는다(렌더가 없어 15.0이 먼저 FAIL).
    차트 캐시(T082 보정 2026-12-11 — 검사 16 ⓪과 같은 규칙): `platform/authentik/charts/` 아래에 Git 인덱스가 추적하는 파일이 하나라도 있거나, Git 작업 트리
    안에서 인덱스를 읽지 못하거나, Git 작업 트리 밖의 사본에서 `charts/`가 디스크에 있으면 FAIL이다(kustomize `--enable-helm`과 Argo repo-server는 그 캐시가
    있으면 받지 않고 그대로 렌더하므로 커밋된 캐시는 tgz 대조를 비켜 간다). 렌더가 만든 추적되지 않은 캐시는 대상 밖이다. 판정 함수는 16.0과 같은
    `chart_cache_ok`이고 tgz를 받기 전에 돈다. 사례 `ak-chart-cache-{tracked,untracked,unreadable}`(`tests/.tmp/ak-cache/<갈래>` 사본 트리 — `fga-chart-cache-*`와 같은 세 갈래).
  - 15.1 `AK-svc` — 렌더의 **모든** Service의 노출 필드(type ClusterIP · 빈 값만 · `externalIPs` · `loadBalancerIP` · `loadBalancerSourceRanges` · `externalTrafficPolicy` ·
    `nodePort` 0) · Service `authentik-server` 정확히 하나의 포트 = {`http` 9000→9000, `https` 443→9443}(이름 · port · targetPort).
  - 15.2 `AK-sa` · 15.3 `AK-psa` — SA · RBAC 0 · `automountServiceAccountToken: false`(줄 없음 = FAIL) · securityContext 4항목(파드 · 모든 컨테이너 — init 포함) ·
    `privileged` · `capabilities.add` · host 이름공간 · `hostPort` 0 · 컨테이너 꼴(주 컨테이너 하나 · init 0 · `command` 없음 — `command: []`도 있음 · `args` = [`server`] /
    [`worker`] · `lifecycle` 없음) · 프로브 셋의 처리기 = `AK_PROBES`(시간 값은 보지 않는다 — startupProbe 임계를 바꾸는 것은 계약 변경이 아니다).
  - 15.4 `AK-secret` — 차트 Secret 키 = 그 판 기록 행(판 = Deployment 라벨 `helm.sh/chart` — 두 Deployment의 판이 다르면 15.5가 잡으므로 server 라벨을 쓴다) · 금지 낱말 ·
    `stringData` 0 · 비밀 낱말 env = secretKeyRef만(`optional` ≠ true) · 참조 Secret = 렌더 ES target(`authentik` 아님) · 짝 = `AK_ENV_REFS` · 필수 둘 한 번씩 ·
    `envFrom` = [secretRef `authentik`] · ConfigMap 키 금지 낱말 0 · bootstrap 단계(`worker-only` = Secret `authentik-bootstrap` 참조 · `AUTHENTIK_BOOTSTRAP_*`는
    worker에만 — 정확히 EMAIL · PASSWORD · TOKEN / `none` = 0) · ES 내용 = `AK_ES_DATA`(`spec.target` 키 = {`creationPolicy`, `name`} · `Owner` · `dataFrom` 0 —
    `dataFrom: []`은 0으로 본다 · `data[]` 순서 · 개수 · 항목 키 · remoteRef 키 · 값).
  - 15.5 `AK-image` · 15.6 `AK-env` · 15.7 `AK-node` · 15.8 `AK-reload` · 15.9 `AK-bp` · 15.12 `AK-res` · 15.13 `AK-vol` — image(판 = 라벨 = kustomization version ·
    digest = `AK_IMAGE_PINS`) · env(SSLMODE `verify-full` · SSLROOTCERT `/etc/pg/ca.crt` · DISCOVER `false` 정확히 한 번 · `CONN_OPTIONS` 0 · `/etc/pg` ← `pg-main-ca`
    readOnly · 이름 집합) · nodeSelector · Deployment 어노테이션 · configMap 볼륨의 ConfigMap · replicas · requests · limits(문자열 정확 일치 · CPU limit 0) ·
    볼륨 · 마운트 = `AK_MOUNTS`(subPath 0).
  - 15.10 `AK-objects` — 객체 (group, kind, ns, 이름) = `AK_OBJECTS`(단계 표식별 — Ingress는 `g2`일 때만 · ES `authentik-bootstrap`은 `worker-only`일 때만) ·
    모든 객체 ns `identity` · 그 밖 0 · Ingress 꼴(spec 키 = {`ingressClassName`, `rules`} · class · host · 경로 `/` Prefix 하나 · 백엔드 포트 **이름** `http` ·
    어노테이션 키 정확히 둘).
  - 15.11 `AK-consumer` — **저장소의 모든 렌더**(부분 트리 포함 — 15.0의 대상 없음과 따로 돈다)에서 store `vault-platform` ExternalSecret의 키: 빈 마디 · `.` · `..`
    마디 0(위치 무관) · path.Clean으로 정규화한 키 `platform/authentik`(· 아래) = `platform/authentik` 렌더에만 · `platform/db/authentik/owner` =
    {`platform/cnpg-databases`, `platform/authentik`} 렌더에만 · 그 경로를 `dataFrom`(`extract` · path가 없거나 그 접두인 `find`)으로 잡기 0. 15.11 줄의 주어는 렌더
    출처 이름 `<디렉터리> (rendered) ExternalSecret/<ns>/<name>`이다.
  - 대상 없음: 부분 트리(픽스처)에서 `platform/authentik`이 없거나 그 렌더에 Deployment가 0개면 15.0–15.10 · 15.12 · 15.13은 「대상 없음」 PASS 줄에 담고 15.11만 돈다
    (기존 픽스처는 모두 이 갈래다 — `positive`의 `platform/authentik`은 ES만 · 15.11 허용 자리). 그룹 PASS 줄은 15.x FAIL이 하나도 없을 때만 찍는다.
  - 픽스처: 전용 트리 `fixtures/ak-render/<사례>/platform/authentik/`(G1 렌더의 Secret · Service · Deployment 둘 = `chart-render.yaml` + D4-2 · D4-3 그대로 + 사례별 변이
    하나 — helm 0 · 네트워크 0 · 차트 Secret 해시 어노테이션 두 곳은 저엔트로피 표식) · helm 사례 넷(`ak-helm-guard` · `ak-chart-pin` · `helm-src/authentik-allow` ·
    `pol-port-authentik`) + 변이 사례 `ak-chart-pin-nover`(`ak-chart-pin` 트리). (T081 보정 2026-12-30) 이 픽스처들의 `externalsecrets.yaml`은 대부분 G1 꼴이다(D4-2 그대로 —
    ES 3 · 머리 주석 「⚠ kv platform/authentik 세 키가 머지 전에 있어야 한다(README §0 P1)」). 그 주석이 없는 사례는 열이다 — ES 변이 사례 여덟(`ak-es-datafrom` ·
    `ak-es-gjson` · `ak-es-missing` · `ak-es-noprop` · `ak-es-noprop-none` · `ak-es-orphan` · `ak-es-rr-version` · `ak-es-target-manifest`) · `ak-ns-es` · `ak-ok-none`(그중
    `ak-es-missing` · `ak-es-noprop-none` · `ak-ok-none`은 ES 2). 정리 PR(PR-D) 뒤 실제 `platform/authentik/externalsecrets.yaml`은 ES 2 ·
    머리 주석 「⚠ kv platform/authentik 키 secret_key가 있어야 한다(README §0 P1)」라, 픽스처의 「세 키」 주석은 실제 트리의 시드 조건이 아니다(세 키는 G1 첫 배포 · 다시 설치의
    P1 — `platform/authentik/README.md` §0). 같은 까닭으로 `ak-ok-g2`의 `ingress.yaml` 사본 머리 주석에는 실제 파일이 고친(T081 정정 2026-12-30) 옛 Q6 · Q7 문구
    (「측정 뒤 결정까지」 · 「SPA 경로만」)가 남는다. 픽스처 바이트는 바꾸지 않는다 — 단계는 사례마다 아래 `validate.sh` 사본의 표식이 정한다(T080 PR-D 선례 — 사례 · 기대 · 픽스처
    변경 0). **모든 사례가 단계 표식을 명시한 `validate.sh` 사본**(`tests/.tmp/validate.ak-<조합>.sh`
    — 조합 여섯 + 변이 조합 둘)으로 돌아 실제 `validate.sh`의 표식
    (PR-B `g2` · PR-D `none`)이 사례 기대에 닿지 않는다(설계 C-9). 사례 표 · 조항 · 사본 열의 정본은 설계 D5-4(113사례)다. 설계 D5-5의 변이 검사에서 살아남은
    자리마다 사례를 더했다 — FAIL 줄을 하나씩 지운 사본에서 사례 18(`validate.tests.sh` 줄 끝 주석 「(변이)」 · 사본 조합 `bad` · `pinsnover` 포함), FAIL 줄 하나를
    나눠 쓰는 하위 판정(정확 키 집합 · 값 대조)만 끈 사본에서 사례 10(「(하위 변이)」 — 15.3 httpGet 키 · port 이름 · 15.4 `envFrom` 항목 키 · `binaryData` · `dataFrom` ·
    `remoteRef` 키 · 15.10 경로 값 · 15.11 `.` 마디 · 15.12 requests · limits 키). 저장소 루트 실행에서 찾은 15.11 결함(같은 렌더에 다른 store의 ES — 라이브
    `platform/cnpg-databases`의 `vault-data`)의 회귀 사례 `ak-consumer-other-store`(「(회귀)」)도 더했다 — 렌더 사례 모두 142(픽스처 트리) + 15.0 차트 캐시
    사례 셋(`ak-chart-cache-*` — `tests/.tmp` 사본 트리 · T082 보정 2026-12-11). 15.0의 URL · 응답 판정(`https://`만 ·
    제어 문자 — 끝 줄바꿈 · NUL 포함 · 상대 URL 풀이 · 판 항목 정확히 하나 · `urls[0]` 꼴 · 받기 종료 코드 · 받은 뒤 크기 · sha256 · 고정 인자 · 임시 디렉터리 정리)과
    kustomization `helmCharts` `authentik` 항목 수는 함수 하네스 `ak-tgz-*` 18사례가 네트워크 없이 본다(위 「필요 도구」). 사례를 두지 않은 FAIL 자리는 방어 갈래다 —
    환경 실패(mktemp · sha256 도구 · sha256 계산) · 설정 오류(`AK_PROBES` 빈 칸 · 모르는 처리기 · 기록값 꼴) · 12.1 · 12.2가 렌더 전에 막는 꼴(허용 목록 밖 repo ·
    version 없음) · 루트 모드 전용 fail-closed(디렉터리 · Deployment 없음) · kustomize가 만들지 않는 렌더(같은 객체 둘) · yq 추출 실패(`helmCharts` · 노드 행 · 15.11) ·
    15.11 판독 불가 키(이스케이프 · 문자열 아님 — 3.1 키 꼴이 같은 키를 FAIL한다) · `urls[0]` base64 판독 실패(yq가 만든 base64는 늘 풀린다), 그리고 kustomization
    version ≠ 라벨(helm 렌더는 라벨을 version에서 만든다 — kustomize 라벨 변환기로만 어긋난다). 다른 판정이 먼저 막는 하위 판정 넷(15.4 ⑧ `data[]` 항목 키 —
    3.0 · kubeconform strict · 15.5 init 컨테이너 image — 15.3 · 15.9 같은 ns — 15.10 · 15.10 백엔드 키 — API 서버 · 이름 판정)도 등가 변이라 사례를 두지 않는다.
- 검사 15가 **보지 않는 것**:
  - 값(차트 Secret 키를 늘리지 않는 `authentik.*` 값 변경 — 예: `log_level`) · 프로브 시간 값 · env 값(정확 값 셋 밖) — PR 리뷰 몫(설계 D5-2 (r2)).
  - 옛 `serviceAccount` 별칭(파드 `serviceAccount: <이름>`) — 15.2는 `serviceAccountName`만 본다. 효과는 없다: API 서버가 그 값을 `serviceAccountName`으로 옮기고 없는
    SA를 거부하며 SA 객체는 15.10이 막는다(설계 D5-2 (r3) — 기록만).
  - 라이브 상태(PSA 입장 · 실제 이미지 · ESO가 만든 Secret) — 라이브 대조는 모노레포 하네스 `identity` 계열. 15.0의 tgz 대조는 index가 가리키는 tgz가 기록값과 같은지를 보며
    서명(attestation)은 보지 않는다(운영자 `gh attestation verify` — `platform/authentik/README.md` §0 · §6).

## 검사 16 FGA — OpenFGA 렌더와 operator

`platform/openfga`의 kustomize 렌더에는 서버와 마이그레이션 operator Deployment가 있다. operator는 서버의 파드 spec과
`openfga.dev/*` 어노테이션을 읽어 클러스터에서 마이그레이션 Job을 만든다. 그래서 검사 16은 Job이 물려받을 이미지·권한·환경 변수·볼륨을
서버 Deployment에서 확인한다. 정본은 모노레포 `contracts/gitops-repo.md` §validate.yml 4의 「(T082) platform/openfga 렌더」 ⓪–⑮이고,
코드 사본은 `validate.sh`의 `FGA_*` 상수다. 정책 대상은 `contracts/network-policy.md`의 `allow-kube-api` 행을 따른다.

| 검사 | 렌더에서 확인하는 내용 | 자기검사 사례 (`fga-` 뒤 이름) |
|---|---|---|
| 16.0 `FGA-render` | 렌더·yq 판독이 성공하고 서버와 operator Deployment가 이름별로 정확히 하나여야 한다. chart 항목이 있으면 그 판의 tgz도 검증한다. Git 인덱스가 `platform/openfga/charts/` 아래 파일을 하나라도 추적하면 실패한다(kustomize와 Argo는 그 캐시가 있으면 받지 않고 렌더하므로 tgz 대조를 비켜 간다). 렌더가 만든 추적되지 않은 캐시는 대상 밖이다. Git 작업 트리 안에서 인덱스를 읽지 못하면 실패한다. Git 작업 트리 밖의 사본은 추적 여부를 증명할 수 없어 `charts/`가 디스크에 있으면 실패한다(검사 1의 렌더가 캐시를 만들므로 그런 사본은 `git init`으로 빈 인덱스를 둔 뒤 돌린다). | `ok`, `ok-helm`, `no-dir`, `no-deploy`, `deploy-dup`, `{operator,server}-missing`, `helm-schema-typo`, `role-test-upstream`, `yq-bad`, `chart-pin{,-nover}`, `chart-cache-{tracked,untracked,unreadable}`, `tgz-*`, `pin-form` |
| 16.1 `FGA-svc` | Service 하나의 이름·선택자·타입과 gRPC 8081, HTTP 8080의 이름·번호·대상 포트를 맞춘다. 외부 노출 필드도 검사한다. | `svc-{lb,externalips,lbfields,nodeport,port-playground,port-num,target,selector-extra,extra,missing}` |
| 16.2 `FGA-rbac` | SA 둘의 토큰 설정과 두 Deployment의 SA, operator Role 규칙 아홉과 이름 제한 넷, RoleBinding 주체·roleRef, 클러스터 범위 RBAC를 검사한다. 저장소 렌더에서 서버 SA의 바인딩도 찾는다. | `sa-automount-{true,missing}`, `opsa-automount-false`, `role-{extra-rule,verb-star,rn-missing,rn-extra,rule-merged,rule-missing}`, `rb-{subject-ns-empty,subject-user,roleref-clusterrole}`, `{clusterrole,crb}-present`, `dep-{sa-default,automount-missing}`, `opdep-automount-false`, `sa-openfga-bound` |
| 16.3 `FGA-psa` | 파드·컨테이너 securityContext, host 네임스페이스·포트, 컨테이너 개수·이름, 실행 인자, 프로브 처리기를 확인한다. Deployment spec·파드 spec·컨테이너의 키 집합을 검사해 operator가 Job에 복사할 추가 필드도 잡는다. | `pod-{runasnonroot-missing,seccomp-missing,hostaliases,dnsconfig,priorityclass,pullsecrets}`, `c-{ape-true,drop-missing,ro-false,privileged,cap-add,tty}`, `host-network`, `hostport`, `container-{extra,rename}`, `initc-present`, `command-present`, `args-extra`, `opargs-{watchns-missing,metrics-on}`, `lifecycle-present`, `cports-extra`, `probe-{startup-present,readiness-http}`, `opprobe-path`, `dep-spec-paused` |
| 16.4 `FGA-secret` | Secret·ConfigMap·envFrom을 금지한다. 서버의 두 secretKeyRef와 이를 공급하는 ExternalSecret 둘의 키·property·store·target·wave를 대조한다. | `{secret,configmap,envfrom}-present`, `ref-{uri-wrongkey,optional,extra}`, `uri-literal`, `es-{property-missing,datafrom,template,target-extra-key,creationpolicy-merge,store-other,wave-missing,data-two-items}` |
| 16.5 `FGA-image` | 서버·operator의 저장소, 태그, digest, IfNotPresent를 확인한다. 태그는 Deployment 판 라벨, 서버 차트 라벨은 차트 판과 기록 행, operator 차트 라벨은 하위 차트 이름·판과 대조한다. | `image-{tag-only,digest-wrong,repo-other}`, `opimage-{digest-wrong,latest}`, `pullpolicy-always`, `chart-label-{mismatch,form,helmver}`, `{image,chart}-pin-form` |
| 16.6 `FGA-env` | 서버 env 21개의 이름·개수와 리터럴 값을 확인한다. CORS의 별표도 한 글자의 값이다. operator에는 파드 네임스페이스를 읽는 fieldRef 하나만 허용한다. | `env-{extra,missing,value,dup,playground-true,cors-literal}`, `openv-extra` |
| 16.7 `FGA-nodesel` | 두 Deployment의 nodeSelector는 정확히 `role=platform`이고 추가 배치 제약은 없다. | `nodesel-{missing,extra}`, `affinity-present`, `tolerations-present`, `opnodesel-missing` |
| 16.8 `FGA-annot` | 서버 Deployment의 wave·Reloader·마이그레이션 어노테이션과 트리거 형식, 파드 어노테이션 키 집합을 검사한다. operator Deployment와 템플릿에는 어노테이션이 없어야 한다. | `annot-{reloader-missing,wave-missing,migration-volumes,migration-sa,trigger-form,migration-enabled-missing,container-name}`, `podannot-extra`, `opannot-present` |
| 16.9 `FGA-hook` | 객체와 파드 템플릿의 Helm·Argo 훅을 검사한다. 렌더에 Job·CronJob·Pod가 있으면 실패한다. | `hook-{helm,argocd}`, `{job,pod}-present` |
| 16.10 `FGA-objects` | 아홉 객체의 group·kind·이름·네임스페이스를 개수까지 맞춘다. 서버 Deployment와 Service는 네임스페이스를 생략할 수 있다. | `obj-{extra,ns-default,ns-other,dup-sa,missing-es}` |
| 16.11 `FGA-resources` | 둘 다 replicas 1. 서버 requests는 50m·128Mi, 메모리 limit은 256Mi다. operator는 10m·64Mi와 128Mi이며 둘 다 CPU limit이 없다. | `replicas-2`, `req-cpu`, `lim-cpu-present`, `oplim-mem` |
| 16.12 `FGA-volumes` | 서버는 `pg-main-ca` Secret을 `/etc/pg`에 읽기 전용으로 마운트한다. operator의 볼륨·마운트는 0개다. | `vol-{extra,optional}`, `mount-{subpath,rw}`, `opvol-present` |
| 16.13 `FGA-kv` | 모든 렌더·store의 ExternalSecret과 ClusterExternalSecret(`spec.externalSecretSpec`)에서 빈 마디·점 마디와 보호 경로에 걸치는 dataFrom을 검사한다. find 경로가 보호 경로의 상위 경로여도 걸린다. 플랫폼 키·DB owner 키·환경별 키는 각각의 소비 디렉터리에서만 읽을 수 있다. `apps/*/base`와 `apps/*/overlays/*`의 별표는 한 마디씩 대조한다. | `kv-{badseg,preshared-elsewhere,owner-elsewhere,env-elsewhere,find-root,find-prefix,find-prefix-env,find-other,extract,ok-cnpg,ok-apps,ok-base,glob-cwd,glob-deep}`, `kv-ces-{data,extract,find}` |
| 16.14 `FGA-np` | `platform/policies` 렌더에서 `identity/allow-kube-api` 한 장의 spec을 대조한다. operator 선택자 두 라벨, Egress 한 규칙, 노드 /32와 TCP 6443만 허용한다. 다른 identity 정책의 CIDR·except·포트 범위까지 보아 같은 목적지에 닿는지 확인한다. Kubernetes처럼 null은 키가 없는 것과 같다(`to` · `ports` = 전체, `protocol` = TCP, `port` = 전 포트, `endPort` = 단일 포트, `except` = 없음). `spec.egress`가 null이면 규칙 0이고, 목록도 null도 아니면 판독 실패다. 이름 포트와 판독할 수 없는 포트·목적지 꼴(정수가 아닌 포트, 목록·맵 자리의 다른 꼴, 읽을 수 없는 cidr)은 그 축에서 덮는다고 본다(fail-closed). cidr는 IPv4 CIDR(옥텟 ≤ 255 · 접두 ≤ 32)로 읽히면 노드를 담는지 비교하고, IPv6만 노드가 아니다 — 앞자리 0 옥텟, 세 자리 접두, IPv4 대응 IPv6(`::ffff:` 대역 — 점 · 16진 꼴), 꼴이 틀린 값은 닿는다고 본다. 판독 가능한 `to`가 노드를 담지 않으면 닿지 않는다. operator가 렌더되면 선택자가 그 파드 라벨과 같고 서버와 다른지도 본다. | `np-{missing,selector-extra-label,selector-expressions,selector-other-value,dup,egress-port-extra,egress-cidr-other,ingress-added,second-kubeapi,policytypes,except-present,endport,partial-ok,partial-bad}`, `op-label-drift`, `np-null-{to,to-tilde,ports,both,endport,protocol,port,except,endport-443,ports-other,egress,egress-item}`, `np-tilde-egress`, `np-bad-{to,peer,ipblock,ports,port-item,protocol,endport,egress,cidr,cidr-prefix,cidr-mapped,cidr-mapped-hex,cidr-v6}`, `np-ipv6-other`, `np-port-named{,-pods}`, `np-second-{no-to,no-ports,proto-absent,endport-range,wide-cidr,udp,except-node,port-443}` |
| 16.15 `FGA-xref` | 저장소 전체에서 operator SA에 권한을 주는 바인딩, 예약 이름을 쓰는 RBAC·SA·Secret·ExternalSecret target(ClusterExternalSecret이 만드는 ES 포함 — 빈 문자열 이름은 생략과 같다), operator의 감시 라벨·어노테이션 및 정책이 선택하는 파드 라벨(Deployment·StatefulSet·DaemonSet·ReplicaSet·ReplicationController·Job·CronJob·Pod)을 확인한다. 각 대상은 계약에서 지정한 객체에만 허용된다. | `xr-{rb-opsa,crb-opsa,role-elsewhere,sa-elsewhere,rb-name-elsewhere,es-target-preshared,es-name-default,es-target-empty,secret-preshared,deploy-optin,deploy-labels-only,deploy-one-label,annot-elsewhere,podlabels-npsel,cronjob-npsel,rc-npsel,none-ok}`, `xr-ces{,-target,-external-name,-name-default,-target-override,-external-name-empty,-target-empty}`, `xr-local-{es,rb}-ns`(부분 트리의 동명 객체) |

저장소 루트에서는 컴포넌트나 Deployment가 없으면 16.0이 실패한다. 부분 트리에서는 디렉터리가 없거나 Deployment가 0개면 로컬 렌더 검사가
‘대상 없음’을 표시한다. 16.13과 16.15는 이 경우에도 모든 렌더를 검사한다. 16.14는 정책 렌더가 있으면 spec과 다른 정책의 접근 범위를 검사한다.
실제 입장 정책, Secret 동기화, 데이터베이스 마이그레이션 결과는 모노레포의 라이브 하네스에서 확인한다.

### 자기검사와 판 올림

`VALIDATE_TESTS_ONLY=fga- bash tests/validate.tests.sh`로 표의 사례만 실행한다. `fixtures/fga-render/base/`에는 Role 패치가 적용된 Helm 렌더와
순수 매니페스트가 있고, `helm/`에는 실제 차트를 사용하는 kustomization이 있다. 하네스는 임시 트리에서 한 변이를 적용하고 기대 집합의
모든 16.n FAIL 줄과 그 밖 번호의 FAIL 0개를 확인한다. 기대 집합을 넓힐 때는 같은 변이에 직접 해당하는 계약 조항을 사례 표의 기대 번호에
더하고 그 줄 옆 주석에 조항과 이유를 적는다(넓힌 사례: `ref-extra` +16.6 · `deploy-dup` +16.15 · `job-present` +16.4 · `obj-ns-default` +16.15 ·
`chart-pin-nover` +16.5). 형제가 여럿인 배열 색인(Service 포트 · Role 규칙 · env · args · 주체 · 컨테이너 포트 · 볼륨)을 바꾸는 변이는 JSON6902
`test`로 그 색인의 대상을 먼저 확인한다 — base를 다시 뽑아 순서가 바뀌면 렌더 실패(16.0)로 사례가 빨개진다.
5.2와 16.14가 요구하는 identity 정책은 `positive`와 `pol-port-cnpg-8000` 픽스처에도 들어 있다. 16.14의 둘째 정책 사례(`np-null-*` · `np-bad-*` ·
`np-second-*`)는 그 정책의 노드 주소를 실행 때 읽어 쓴다(사례 파일에 주소를 적지 않는다 — 판독할 수 없는 cidr 꼴인 앞자리 0 옥텟 · `/032` ·
IPv4 대응 IPv6도 그 주소에서 만든다).

16.0은 허용된 저장소의 `index.yaml`에서 차트 판을 찾아 tgz의 SHA-256을 직접 계산한다. 상대 URL은 저장소 기준으로 풀고 다운로드와 리다이렉트 모두
HTTPS만 허용한다. index·tgz는 각각 최대 1 MiB, 요청당 최대 60초다. 기록 행 누락·받기 실패·digest 불일치는 FAIL이다.
`fga-tgz-{http,relative,redirect-http,big,no-version,urls-two,sha,fetch-fail,abspath,netpath,ctl,trailing-nl,nul,dup,notstr,index-rc,index-big,index-bad}`은
가짜 curl의 응답과 호출 횟수로 다운로드 분기를 확인하고, `fga-tgz-{pin-missing,kust-two}`는 받기 전에 실패하는지(curl 0회), `fga-pin-form`은
잘못된 기록값 형식을 확인한다. 실제 Helm 사례에서는 차트 pull이 필요할 수 있고, 렌더에 성공해 유효한 기록 행이 있으면
16.0이 별도로 curl로 차트를 받는다. `fga-chart-pin`은 실제로 받은 바이트의 해시 불일치까지 단언한다. `fga-chart-cache-tracked`는 실제 차트를 풀어
Service 템플릿을 고친 캐시로 렌더가 바뀌는 것을 준비 단계에서 확인한 뒤 그 파일을 Git 인덱스에 넣는다.

1. 차트 판을 올리면 `FGA_CHART_PINS`에 새 `판=64자리 소문자 hex` 행을 더한다. 서버와 operator 이미지는 각각
   `FGA_IMAGE_PINS`, `FGA_OP_IMAGE_PINS`에 `판=sha256:<64자리 소문자 hex>` 행을 더한다. 기존 행은 이전 판 픽스처가 참조할 수 있게 보존한다.
   운영자가 머지 전에 두 이미지 digest의 서명을 확인하는 절차는 `platform/openfga/README.md` §0에 있다.
2. kustomization의 판과 이미지 참조를 갱신한 뒤 차트 원래 Role 규칙과 JSON6902 `test`를 대조한다. 렌더가 계약의 권한·env·객체 집합 등을 바꾸면
   모노레포 계약을 먼저 고친다. D4-6에 기록한 0.4.3 렌더는 9개 객체, 10,762바이트, SHA-256 `343bd2b1…2d04`이다.
3. 새 렌더로 두 양성 픽스처와 해당 변이를 갱신한다. 필터 없는 `bash tests/validate.tests.sh`와 저장소 루트 `bash tests/validate.sh`의 요약을 따로 확인한다.

## 검사 17 MON — k8s-monitoring 렌더와 Alloy CR

- 검사 17(`MON` — T098 · 계약 §validate.yml 4 「(T098 보정 2026-12-14 · 2026-12-15 리뷰 r1 · r2) platform/monitoring 렌더(검사 17 MON)」 ⓪–⑭ — 검사 번호 · 이름 · FAIL 조건의
  정본은 그 계약 줄이다. `validate.sh`의 `MON_*` 상수가 계약 줄의 유일한 코드 사본이고, 판 올림 기록값 넷 `MON_CHART_PINS` · `MON_ALLOY_TAGS` · `MON_IMAGE_PINS`(`<차트 판>=…` ·
  `<차트 판>/<자리>=…` — 판 올림 PR이 **같은 대입 문자열 안에 공백으로** 새 판 행을 더한다) · `MON_CR_SPECS`(r1 — 줄마다 `<차트 판>/<CR 이름>=<spec JSON>`)와 r2 Alloy 설정
  기록(`MON_CFG_SHA` — 한 줄 대입 `<차트 판>/<ConfigMap>=<sha256>` · `MON_CFG_COMPONENTS` · `MON_CFG_RULES` · `MON_CFG_TOKEN_SRC` · `MON_CFG_FILES` · `MON_CFG_PATH_RULES` — 줄마다
  `<ConfigMap> <행>`)만 계약 밖이다)가
  **보는 것** — k8s-monitoring 4.x는 기본값이 최소 권한과
  어긋나고(Alloy 전역 `secrets` 읽기 · 자동 발견 SA 토큰 · operator 전역 `secrets` 쓰기 + `bind` · `escalate` · 제거 훅 Job · node-exporter `hostPID`) 수집기 워크로드는
  렌더가 아니라 alloy-operator가 런타임에 `Alloy` CR에서 만든다 — 그래서 **렌더**(`platform/monitoring`의 kustomize 렌더)와 CR `spec`을 계약으로 본다. 판정 재료는 검사 15의
  노드 행 표(`ak_load` · `ak_get` …)를 그대로 쓰고, CR `spec` 하위 맵은 yq `sort_keys(..) | to_json(0)` 글자로 통째 대조하며, Alloy 설정(ConfigMap `config.alloy`)은
  POSIX awk 스캐너(`MON_AWK_SCAN` — 문자열 · 주석 안의 괄호를 세지 않는 블록 · 속성 행)로 읽는다:
  - 17.0 `MON-render` — fail-closed(렌더 없음 · `Alloy` CR `k8s-monitoring-alloy-metrics` · `-logs`가 이름마다 정확히 하나가 아님 · yq 추출 실패 · release-info 판을
    못 읽음 · Alloy 설정 판독 실패 · 저장소 루트에서 디렉터리 · CR 없음) · 차트 캐시(`charts/` 아래 Git 추적 파일 · Git 작업 트리 안에서 인덱스를 못 읽음 = FAIL — 검사
    16 ⓪과 공용 `chart_cache_ok`) · kustomization `helmCharts` `k8s-monitoring` 항목이 있으면 그 판의 tgz sha256 = `MON_CHART_PINS`(받는 꼴은 15.0과 같다 — 상한만
    index 16 MiB · tgz 2 MiB: grafana 저장소 `index.yaml`은 2026-12-14 실측 ≈ 4.1 MB) · release-info `grafana_kubernetes_monitoring_build_info{version}` = 그 판.
  - 17.1 `MON-image` · 17.2 `MON-dest` · 17.3 `MON-token` · 17.4 `MON-rbac` · 17.5 `MON-host` · 17.6 `MON-sc` · 17.7 `MON-place` · 17.8 `MON-port` · 17.9 `MON-hook` ·
    17.10 `MON-crd` · 17.11 `MON-feature` · 17.12 `MON-objects` — 계약 ①–⑫ 그대로(이미지 digest = 기록값 — CR `spec.image` · `spec.configReloader.image` 포함 · Secret ·
    ExternalSecret 0 · `remote.kubernetes.secret` = `grafana-cloud-credentials`/`monitoring` · 비지 않은 `bearer_token_file`은 kubelet 계열 셋뿐 · ClusterRole 둘 ·
    규칙 = `MON_RBAC_RULES` · 바인딩 = `MON_BINDINGS` · `WATCH_NAMESPACE` · 호스트 자원은 node-exporter 하나 · 컨테이너 강화 · 배치 · OTLP 4317/4318 · 훅 0 · CRD 하나 +
    삭제 보호 · 기능 다섯 · 객체 23). values 문장(② ③ ④ ⑦ ⑨ ⑪)은 kustomization에 차트 항목이 있을 때만 대조한다(렌더 사본 픽스처의 PASS 줄은 「values 대조 0」 — 저장소
    루트에서는 차트 항목이 없으면 17.0 FAIL).
  - (T098 보정 2026-12-15 — 리뷰 r1) 더한 판정: ⑫ CR `spec` = 판별 기록값(`MON_CR_SPECS` 글자) · 키 집합(`MON_CR_KEYS`) · 고정 값(`MON_CR_FIXED` — `configMap` ·
    `crds` · `nameOverride`) — 그래서 extraContainers · initContainers · serviceAccount · service · envFrom · extraEnv · configMap 내용 · extraObjects가 렌더 검사를
    비켜 가지 못한다 / ② ConfigMap data 키(`MON_CM_KEYS`) · Alloy 설정의 내보내기 · 원격 컴포넌트(`MON_CFG_SENDERS`) · 목적지 주소(`MON_CFG_URLS`) · `headers`
    (`MON_CFG_HEADERS`) · `remote.kubernetes.secret` 참조 범위(`MON_CFG_SECREF`) / ③ 비지 않은 `bearer_token_file` · `ca_file` · SA 토큰 경로는 kubelet 계열 셋 자리뿐 ·
    `_file` 속성 · `http_headers` · `proxy_connect_header` · 글자 `bearer_token`(라벨 · 값 — `mon-token-literal`) · `local.file` · `oauth2` 0 · 플랫폼 스크레이프 `honor_labels = true` / ④ 모든 Role · ClusterRole 규칙 = 기록
    (KSM 열둘 · operator 다섯) · `impersonate` · `bind` · `escalate` · `nodes/proxy` · `pods/exec|attach|portforward` · `serviceaccounts/token` · `*` 0 · 파드
    `serviceAccountName`(`MON_POD_SAS`) / ⑥ 실효 seccomp RuntimeDefault / ⑧ extraPorts 항목 키 · Service spec 정확(`MON_SVC_SPECS`) / ⑪ OTLP 지표 끔 · receiver output =
    traces만 / ⑬ operator Role · RoleBinding · operator SA 주체. 스캐너는 줄마다 블록 머리 · 속성(여러 줄 값은 한 값으로) · 닫는 괄호 셋 가운데 하나만 받는다 —
    한 줄 블록(`x "y" { a = 1 }` — Alloy는 받는다) · 그 밖의 줄은 판독 실패(⓪).
  - (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ⑭) 17.14 `MON-cfg` — Alloy 설정 겹 방어(리뷰 rr1 N1–N4: 금지 목록 스캐너가 정규식 밖 컴포넌트를 보지 않았다 → 허용 기록).
    층마다 따로 판정한다: ⓐ 두 `config.alloy` sha256 = `MON_CFG_SHA`(설정 판독 실패에서도 돈다) · ⓑ 컴포넌트 자리 블록 경로 = `MON_CFG_COMPONENTS` · 이름 ∈ `MON_CFG_KINDS`
    (`remotecfg` · `discovery.http` · `remote.http` · `import.*` · `livedebugging` 0) · ⓒ 문자열 · 주석 밖 점 옆 공백 = 판독 실패(17.0 — `remote .kubernetes…` 같은 동치 꼴) ·
    url · endpoint 대조와 자격 참조(색인 꼴 0)는 모든 컴포넌트(17.2) · ⓓ 대상 재작성 rule(`__address__` · `__scheme__` · `__metrics_path__` · `__param_*` · `__scrape_*` ·
    `labelmap` · 글자 그대로가 아닌 target_label · action) = `MON_CFG_RULES` · kubelet 계열 셋의 대상 출처 = `MON_CFG_TOKEN_SRC` · 속성 경로 = `MON_CFG_TOKEN_ATTRS` ·
    `api_server` · `proxy_url` · `proxy_from_environment` · `no_proxy` 0 · ⓔ 파일 읽기 종류(`MON_CFG_FILE_KINDS_RE`)의 컴포넌트 · 속성 = `MON_CFG_FILES` · `__path__` rule =
    `MON_CFG_PATH_RULES` · 글자 `__path`는 그 rule 밖 0 · SA 토큰 경로는 해독(`\x` · 역슬래시-u · 8진) · 이어 붙임 · 정규화 · 글롭까지(`MON_AWK_SAPATH` — mawk · gawk 출력 같음).
    사례 `mon-n1` · `mon-n1-scheme` · `mon-n1-targets` · `mon-n1-transport` · `mon-n1-escape` · `mon-n2` · `mon-n2-nows` · `mon-n2-var` · `mon-n2-multiline` · `mon-n3` ·
    `mon-n3-var` · `mon-n3-live` · `mon-n4` · `mon-n4-rule` · `mon-n4-var`(리뷰 rr1 변이 그대로 + 변종 — Alloy v1.18.1 `validate`가 받는 꼴로 만들었다: 색인 꼴
    `remote.kubernetes.secret["…"]`만 Alloy가 거부하는 꼴이고 보수적으로 막는다) · `mon-cfg-legit`(정당한 keep 정규식 변경 = ⓐ만 FAIL) · `mon-cfg-legit-pinned`
    (기록값을 고친 사본 = PASS) · `mon-cfg-sha-norow`. 변이는 `mon_cfgsub`(글자 그대로 — 옛 글자가 정확히 한 번)로 만든다. 기록을 고치는 절차 = `platform/monitoring/README.md` §9.
  - (T098 보정 2026-12-15 — 리뷰 r3 · 계약 ② ⑭ 「r3」 · 재리뷰 rr2 R2-1 · R2-2) 17.14 ⓓ에 kubelet 계열 셋 `scheme` · `tls_config` 값(`MON_CFG_TOKEN_TLS`) ·
    `otelcol.processor.resourcedetection` 내용 전부(`MON_CFG_RESDET` — 디텍터 `openshift` · `consul`의 `address`로 SA 토큰 · 자기 토큰 반출) · 17.2 주소 속성 이름 꼴
    `MON_CFG_ADDR_RE`(`url` · `endpoint` · `address` · `addr` · `host` · `server` · 복수형). 사례 `mon-r3-*`는 ⓐ를 끈 사본(`MON_NOA_COPY` — `validate.mon-noa.sh`)으로 도는
    `-noa` 짝이 있다(새 판정이 ⓐ와 따로 잡는다 · `mon-r3-legit-noa` = 고정 밖 값 변경은 ⓐ만 → noA에서 17 통과). 허용 컴포넌트 안 그 밖의 값 변경은 ⓐ만 잡는다 — PR 본문 diff ·
    리뷰어 점검표 = `platform/monitoring/README.md` §9 step 3.
  - ② 뒤쪽 · 17.13 `MON-scope` — **저장소의 모든 렌더**(부분 트리 포함 — 17.0의 대상 없음과 따로 돈다): 실효 target 이름이 `grafana-cloud-credentials`인
    ExternalSecret은 `secrets/monitoring` · 배달자 `platform/secrets` 렌더에만 있고 꼴(ns · store · `Owner` · `data` 키 7 · `dataFrom` 0)이 계약 그대로다 — 저장소
    루트에서는 배달자 렌더에 정확히 하나(그래서 이 검사는 G-PR1(ES)이 먼저 머지된 트리에서만 루트 통과한다) · `Alloy` CR · CRD · 정적 RBAC 이름 · 두 Alloy SA를 주체로 가진
    바인딩은 `platform/monitoring` 렌더에만(r1 — operator Role · RoleBinding 이름 · operator SA 주체 포함).
  - 대상 없음: 부분 트리(픽스처)에서 `platform/monitoring`이 없거나 그 렌더에 `Alloy` CR이 0개면 17.0–17.12는 「대상 없음」 PASS 줄에 담고 ② 뒤쪽 · 17.13만 돈다
    (기존 픽스처는 모두 이 갈래다 — `positive`의 `platform/monitoring`은 `resources: []` · `ak-render/ak-consumer-*`의 `platform/monitoring`은 ES만).
  - 픽스처: `fixtures/mon-render/ok/platform/monitoring/`(실제 렌더 23 문서 그대로 — 2026-12-15 r1 · sha256 `a823d794…9282` · helm 0 · 네트워크 0) ·
    `fixtures/mon-render/es/`(② 뒤쪽 꼴 — `secrets/monitoring` ES + 배달자). 사례(`mon-*` 81 — r2 +18 · r3 +14)는 `tests/.tmp/mon/<사례>`에 그 사본 + 변이(`yq -i` · 문서 덧붙이기 · 다른
    디렉터리 파일)로 만들고, 한 사례에 서로 다른 객체 · 주제의 변이를 여럿 넣어 변이마다 자기 FAIL 줄을 단언한다(⓪–⑬마다 하나 이상 · 음성 단언 `-[PASS] 17 MON`).
    리뷰 r1의 변이(fo1–fo6 · mut1 · mut2)는 `mon-crspec` · `mon-cmkeys` · `mon-port2` · `mon-podsa` · `mon-rbac-r1` · `mon-exfil` · `mon-secref`로 고정했다. 저장소 루트
    사례(`mon-root-nodir` · `mon-root-noes` · `mon-root-nohelm` · helm `mon-root-helm-ok`)는 임시 트리의 `tests/`에 `validate.sh` 사본을 둔다. helm 사례(`mon-helm-ok` ·
    `mon-helm-values` · `mon-helm-oprbac` · `mon-ver-mismatch` · `mon-chart-pin` · `mon-chart-pin-norow` · `mon-root-helm-ok` — 실제 `platform/monitoring` 사본)는 helm과
    **네트워크**(차트 pull · 17.0 tgz 대조 — `https://grafana.github.io/helm-charts/index.yaml` → `github.com` 릴리스 자산)가 필요하다. 기록값 사본(`validate.mon-pins*.sh` ·
    `validate.mon-crspec.sh` · r2 `validate.mon-cfgsha*.sh`)은 `tests/.tmp`에 만든다. `platform/monitoring` 값을 바꾸면
    `kustomize build --enable-helm platform/monitoring > tests/fixtures/mon-render/ok/platform/monitoring/render.yaml`로 렌더 사본을 다시 만들고, CR spec이 바뀌었으면
    `MON_CR_SPECS`의 그 판 행도, Alloy 설정 글자가 바뀌었으면 `MON_CFG_SHA`(와 ⑭ 기록 행 — README §9)도 고친다.
- 검사 17이 **보지 않는 것**: Alloy 설정의 수집 대상 · 지표 목록 · 로그 drop 규칙의 내용(`extraConfig` · `extraLogProcessingStages` — PR 리뷰와 라이브 판정 몫: 모노레포
  T096 `observability` 하네스 · active series · 허용 목록 표는 `platform/monitoring/README.md` §2 — 플랫폼 스크레이프의 `honor_labels`만 본다 · r2 ⓐ는 글자를 고정해
  바뀌면 드러낼 뿐 내용의 옳고 그름은 판정하지 않는다) · requests · limits 값(CPU
  limit 500m은 preset `small`이 강제 — `platform/monitoring/README.md` §6 · CR spec 기록값이 글자로 고정할 뿐 범위 판정은 없다) · operator가 런타임에 만드는 StatefulSet ·
  DaemonSet · Service · SA의 실제 꼴(CR `spec`까지만 — 내장 alloy 차트 렌더는 판 올림 때 사람이 본다 · 라이브 대조는 모노레포 하네스) · 함수(`string.join` · `string.format` ·
  `sys.env`)로 만든 SA 토큰 경로 글자(r2 ⓔ는 이스케이프 · 이어 붙임 · 글롭까지 — 파일을 읽는 자리는 ⓔ · ③ 기록 정확 일치로 막는다) · 클러스터에 직접 만든 객체(VAP 백스톱은
  T111/T116 후보) · 이미지 서명. 17.0의 tgz 대조는 index가 가리키는 tgz가
  기록값과 같은지를 보며 서명은 보지 않는다.
