#!/usr/bin/env bash
# =============================================================================
# tests/validate.sh — platform-gitops required check `validate`의 검사 본체 (T033)
#   `.github/workflows/validate.yml`(T047 G2)이 부른다 — 무엇이 어떤 순서로 도는지(PR에서 먼저 base 커밋의 이 스크립트를
#     --only-author로 돌리는 것 포함)는 tests/README.md 「CI 배선 상태」 한 곳에 적는다.
#
# 정본(계약) — 이 스크립트는 아래 두 계약을 코드로 옮긴 것이며, 충돌 시 계약이 우선한다.
#   - 모노레포 specs/003-platform-foundation/contracts/gitops-repo.md
#       §validate.yml · §validate.yml ExternalSecret 검사 · §sync-wave 단일 표 · §이미지·승격
#   - 모노레포 specs/003-platform-foundation/contracts/network-policy.md
#       §네임스페이스 표(14개) · §정책 세트 · §외부 egress 규칙 형식 · §포트 출처 각주
#
# 검사 순서(= 모노레포 tasks.md T033 문면 순서) · 출력 코드:
#   0    TOOL / YAML        도구 존재(fail-closed) · YAML 파싱
#   1    KUST               모든 kustomization.yaml `kustomize build` + `kubeconform -strict -ignore-missing-schemas` — CRD 스키마 = 저장소 렌더 CRD 파생
#                           1순위 · datreeio 카탈로그 폴백(T053 · 계약 §validate.yml 1: 렌더의 CustomResourceDefinition → <임시 디렉터리>/<group>/<kind 소문자>_<version>.json)
#                           (T075 보정 2026-11-18 — 계약 「네트워크 없는 렌더」 · 재검토 G1B-4) apps/** · platform/policies/tests/**의 렌더는 외부 네트워크
#                           없이 돈다(NONET_*: HTTP(S) 프록시 = 닫힌 로컬 포트 · NO_PROXY 비움 · git 전송 전부 금지(GIT_ALLOW_PROTOCOL=none) · ssh 막음 —
#                           그 렌더의 서브셸에만).
#                           원격을 끌어오는 항목이 키 검사를 지나가도 렌더 실패로 떨어진다. platform/** 렌더(helmCharts 차트 pull)에는 걸지 않는다
#   1b   KUST-plain         (보강) kustomization 밖 매니페스트(clusters/**, bootstrap/root-app.yaml)도 kubeconform(같은 스키마 순서 — 검사 1 뒤에 돈다)
#   2    APP-SSA            Application마다 syncOptions에 ServerSideApply=true
#   3.0  ES-apiVersion/store/dataFrom/sourceRef   ExternalSecret 규약 보강(계약 §이름·인증 규약)
#   3.1  ES-①              remoteRef.key 정규식 ^(platform|dev|prod)/[a-z0-9_./-]+$ (k8s-data-ca 제외)
#   3.2  ES-②              scope ↔ 위치(overlays/dev → vault-dev+dev/, overlays/prod → vault-prod+prod/, secrets/** → vault-platform+platform/
#                           · T045 G4: 배달자 렌더 platform/secrets 도 secrets/** 와 같은 규칙으로 본다)
#   3.3  ES-③              platform/{cnpg-databases,kafka-topics,dragonfly,authentik,openfga}: vault-data(열거 접두) 또는 vault-platform(platform/)
#   3.4  ES-④              k8s-data-ca: key ∈ {pg-main-ca, jt-kafka-cluster-ca-cert} + property ca.crt, dataFrom 금지
#   3.5  ES-⑤              Deployment·StatefulSet·DaemonSet·CronJob의 `-migrate` Secret 참조 금지
#   3.6  ES-⑥              automountServiceAccountToken: false (apps/** · platform/cloudflared · platform/dragonfly)
#   3.7  ES-⑦              apps/** 의 key가 (dev|prod)/(access|web)/ 접두면 FAIL(Workers 전용)
#   3.8  CNPG-retain        (T054 · 계약 §validate.yml 3 하위 항목 「(2026-10-14 T054) CNPG 데이터 보존」) 모든 원본 파일 + kustomize 렌더에서
#                           apiVersion이 postgresql.cnpg.io/ 로 시작하는 Database: spec.ensure ≠ absent(생략 = present 허용) · spec.databaseReclaimPolicy ==
#                           retain **명시** / DatabaseRole: spec.databaseRoleReclaimPolicy == retain **명시**. 생략 · 다른 값(delete · Retain · null · 불리언 —
#                           문자열 retain만) · spec 없음·맵 아님은 FAIL(fail-closed). 문서는 explode(.)로 풀어 본다(별칭 `ensure: *x` · 병합 키 `<<`로 숨긴 absent).
#                           이유: CNPG 1.30에서 Database ensure: absent는 reclaim과 무관하게 DROP DATABASE를 조정마다 재시도하고, reclaim delete는 CR 삭제 =
#                           DROP — Application이 automated + selfHeal이라 그런 PR의 머지가 곧 데이터 삭제다(CRD 기본값도 retain이지만 생략을 허용하면 기본값
#                           변경·오타가 조용히 통과한다). 대상 0이면 PASS(대상 없음). PASS 줄에 kind별 원본·렌더 수. 의도된 삭제는 계약 행과 이 검사를
#                           같은 PR에서 고치는 것으로만(리뷰에 드러나게)
#   3.9  ES-app             (T075 · 계약 §validate.yml 3 「(T075 보정 2026-11-17) 앱 렌더 검사」 — 검사 번호 · 이름의 정본은 설계 design/t075-design.md D9)
#                           apps/** 의 ExternalSecret(원본 + 렌더): dataFrom · templateFrom(어느 자리든) 금지 · target.template 필수 · mergePolicy Merge 금지 ·
#                           refreshInterval "5m" · refreshPolicy "Periodic" · target.creationPolicy "Owner"(명시) / overlay 렌더(apps/<pod>/overlays/<env>)의
#                           ExternalSecret마다 pod 표(APP_ES_TABLE): 이름 ∈ {<pod>-env, <pod>-migrate} · secretStoreRef = {ClusterSecretStore, vault-<env>} ·
#                           data[] = 표(순서 · 개수 · secretKey · remoteRef.key · property) · 항목 키 = {secretKey, remoteRef} · remoteRef 키 = {key, property} ·
#                           target.template = 같은 트리 apps/<pod>/base 렌더의 같은 이름 ES의 것(키 · 값 글자 그대로 — base에 없으면 FAIL). 표에 없는 pod는 14.2가 건다
#   4a   IMG-newTag         kustomization images[].newTag 금지(digest 형식도 검사)
#   4a   IMG-name           (T047 · 계약 §이미지·승격 「항목마다 name과 digest」) images 항목마다 name — 없음 · 빈 값 · 문자열이 아님이면 FAIL
#   4a   IMG-digest         images 항목마다 digest — 없음 · 빈 값(null · "")이면 FAIL. 형식 오류는 IMG-newTag가 찍으므로 다시 찍지 않는다 —
#                           단 IMG-newTag가 보지 않는 값(그 추출이 '없음'으로 읽는 '-' · false, 그리고 IMG-newTag가 건너뛰는 name 빈 항목)은 여기서 본다
#   4a   IMG-keys           images 항목의 키 ⊆ IMG_ENTRY_KEYS({name, newName, digest}) · 키 중복 금지. newTag는 IMG-newTag가 그 항목에 찍었으면
#                           다시 찍지 않는다(null · false · '-' 값이나 name 빈 항목의 newTag는 여기서 찍는다)
#   4a   IMG-shape          fail-closed: images가 목록이 아님(null은 images 없음과 같다) · 항목이 맵이 아님(앵커 별칭 포함) · 문서가 맵이 아님 ·
#                           yq 추출 실패 · 추출 행 모양 이상. 대상 = IMG-newTag와 같은 모든 kustomization(KUST_FILES — 계약 문면은 apps/** overlay).
#                           그룹 PASS 줄 = 4a IMG-entry(항목 0개면 대상 없음). IMG-newTag의 줄·개수·PASS 줄은 T047 이전과 같다(YQ_IMAGES의 O 행)
#   4b   IMG-platform-digest platform/** 의 image: 줄에 @sha256 없으면 경고(WARN)
#                           한계: `image:` 스칼라 줄만 검사한다 — helm values의 분리형 image.repository / image.tag 는 보지 않는다
#   5.0  POL-location       Namespace·NetworkPolicy·ResourceQuota·LimitRange는 platform/policies/ 에만
#   5.1  POL-ns             platform/policies Namespace 목록 = 계약 표 14개(누락·초과·중복 FAIL)
#   5.2  POL-set            ns마다 공통 정책 세트 존재(deny-imds=kube-system 전용, allow-imds=vault 전용)
#   5.3  POL-egress         모든 egress ipBlock 규칙에 ports + except 4개(IMDS·RFC 1918 3종); IMDS /32는 vault만
#   5.4  POL-port           포트 출처 각주 ↔ 정책 포트 · helm values 포트 ↔ 정책 포트
#   5.5  POL-limitrange     LimitRange에 default.cpu·max.cpu 없음
#   5.6  POL-webhook-src    allow-apiserver-webhook(원본 + kustomize 렌더): 출발 ipBlock 집합·단일 TCP 포트 정확 일치
#                           (cert-manager·external-secrets·cnpg-system = 노드 A private+flannel /32, vault 8200 = private /32)
#   6    AUTHOR             봇 PR: 변경 파일 = apps/*/overlays/dev/kustomization.yaml, 변경 줄 = images[].digest 값의 제자리 교체뿐
#                           봇 판정: 로그인이 VALIDATE_BOT_AUTHORS에 있음(대소문자 무시) 또는 계정 ID(PR_AUTHOR_ID)가 VALIDATE_BOT_IDS에
#                           있음 — ID가 목록에 있으면 로그인이 무엇이든 봇이다(App 이름을 바꿔도 ID는 그대로)
#                           봇 PR = 작성자(PR_AUTHOR · pull_request.user)가 봇 **또는** 이벤트 발신자(PR_SENDER · PR_SENDER_ID = sender —
#                           push한 쪽 · 다시 연 쪽)가 봇(정의는 작성자와 같다). App은 사람이 연 PR의 브랜치에 push하고 머지할 수 있으므로
#                           작성자만 보면 그 PR이 제한 없이 통과한다(계약 「봇 판정의 대상은 PR 작성자와 이벤트 발신자 둘 다다」). 발신자
#                           때문에 봇이면 `봇 판정:` 줄(작성자·발신자)을 찍고, 그 뒤 판정은 봇 작성자 PR과 같다(PR 전체 = merge-base ↔ head).
#                           사람 작성자 + 사람 발신자의 PASS 줄은 발신자도 봇이 아님(또는 발신자 미지정 — PR 이벤트 아님)을 적는다
#                           판정 규칙(계약 gitops-repo.md): ① SHA 입력의 merge-base는 정확히 하나(`git merge-base --all`이 둘 이상이면
#                           6 AUTHOR-input FAIL) ② hunk 안의 변경은 제자리 교체뿐 — '-' 줄 하나 바로 뒤에 '+' 줄 하나가 오는 쌍만 허용하고
#                           (짝 없는 삭제·추가는 줄 형식이 맞아도 FAIL), 두 줄이 모두 digest 줄이면 64hex 밖이 같아야 한다
#                           ('\ No newline at end of file'은 건너뛴다) ③ '@@' 뒤 hunk 구간에서는 '+++ '·'--- '로 시작하는 줄도 내용이다
#                           ④ git diff 옵션 고정(--no-ext-diff · --no-textconv · --no-renames · --ignore-submodules=none · --no-color)
#                           한계: digest 값의 진위·서명과, 교체된 digest가 어떤 이미지인지는 보지 않는다. 보증은 이 줄 검사와
#                           트리 검사(4a·kustomize build)의 결합이며, PR head의 스크립트로 돌리면 같은 PR에서 무력화될 수 있으므로
#                           CI는 base ref의 tests/validate.sh 를 --only-author 로 실행해야 한다(tests/README.md 「T047 필수 조건」 —
#                           트리 검사는 head 스크립트의 전체 실행이 맡는다). SHA 입력의 diff는 merge-base ↔ HEAD(아래 「입력」).
#                           PR 이벤트에서 PR_AUTHOR 또는 PR_SENDER가 비면 FAIL(조용한 비활성 금지 — 둘의 메시지는 다르다. 둘 다 비면 둘 다 찍는다)
#                           한계: PR이 열리기 **전에** 봇이 그 브랜치에 넣은 커밋은 발신자 판정으로 보이지 않는다(브랜치 쓰기 제한
#                           ruleset — .github/ruleset-branches.json — 이 막는다). 봇이 push한 뒤 사람이 그 위에 다시 push하면 새 이벤트의
#                           발신자는 사람이다(사람이 봇의 커밋을 받아서 올린 것으로 본다)
#   7.1  WAVE               Application sync-wave = §sync-wave 단일 표(이름·경로 규약 포함) · 예외 platform-tests ↔ platform/policies/tests(T059)
#                           · platform-argocd의 source.path = bootstrap/argocd 하나(T075 · 계약 §validate.yml 6 「Argo CD 자기 관리 경로」 — 이전에는
#                           platform/argocd도 받았다: 관문 밖 두 파일만 바꿔 AppProject · Argo CD 본체를 바꾸는 길)
#   7.2  WAVE-dir           표에 없는 platform/<component>/ 디렉터리 금지 · platform/tests/ 금지(표의 tests 행 = platform/policies/tests · T059 r1)
#   7.3  WAVE-secrets-base  secrets/<ns>의 단일 소유·배달: (a) `secrets/` 아래와 배달자 자신(platform/secrets)을 base로
#                           가질 수 있는 kustomization은 platform/secrets/kustomization.yaml 하나뿐(절대·저장소 밖 경로는
#                           위치 판정 불가로 FAIL · 별칭으로 적은 항목은 풀어서 본다 · base 목록을 yq로 풀어 읽지 못하면 FAIL)
#                           · (b) `secrets/**` 파일의 ES와 같은 이름이 배달자 밖 소스에도 있으면 FAIL
#                           · (c) `secrets/**` 파일의 ES가 platform/secrets 렌더에 없으면 죽은 선언(kustomize 있을 때) ·
#                           (d) secrets/* 를 가리키는 Application 금지(multi-source 포함) + 배달자를 적용하는 Application 필요
#                           · (e) (T045 G4) 변환 키 금지 — 배달자 최상위 키 = {apiVersion,kind,resources}, secrets/** 의
#                           kustomization = 거기에 namespace 까지(그 밖의 키는 FAIL · YAML 맵으로 못 읽어도 FAIL)
#   7.4  APP-source         (T046 · 계약 §validate.yml 4 「(T046)」 둘째 줄) Application은 source를 덮어쓰지 않는다: `spec.source` 키 =
#                           {repoURL, targetRevision, path}뿐(kustomize·helm·directory·plugin 금지) · repoURL = 이 저장소 ·
#                           targetRevision = main(7.4 APP-source-ref) · `spec.sources`(multi-source) 금지(7.4 APP-source-multi)
#                           · `spec.sourceHydrator` 금지(7.4 APP-source-hydrator) · 최상위 `operation` 금지(7.4 APP-source-operation)
#                           · --root 트리(tests/·charts/ 제외)에
#                           `.argocd-source.yaml`·`.argocd-source-*.yaml` 파일 금지(7.4 APP-source-file).
#                           대상 = 7.1과 같은 파일 열거(clusters/**·bootstrap/root-app.yaml 등 모든 Application) + kustomize 렌더
#   7.5  WAVE-argocd-placeholder  (T075 · 계약 §validate.yml 6 「Argo CD 자기 관리 경로」) platform/argocd의 kustomization = 자리표시: 최상위 키 정확히
#                           {apiVersion, kind, resources} · resources = []. 파일이 없으면 대상 없음. 7.1과 함께 platform-argocd · platform/argocd(둘 다
#                           승인 관문 밖)만 바꿔 AppProject · Argo CD 본체를 바꾸는 길을 닫는다(같은 PR에서 검사 코드를 고치는 길은 남는다 — 계약 §validate.yml 8)
#   8    LEAK               gitleaks 파일 스캔 — 스캔 대상 0개(빈 트리)면 FAIL
#   9.1  CSS-set            ClusterSecretStore 이름 집합 = 계약 5개 · 위치 platform/secret-stores/ · metadata.namespace 금지
#   9.2  CSS-auth           vault provider: serviceAccountRef.namespace(referent auth 금지)·audiences·mountPath·server/path/version
#                           · store ↔ SA/role 매핑 = 계약 §ClusterSecretStore 표
#   9.3  CSS-k8s            kubernetes provider: auth 키 1개(serviceAccount) · audiences 금지 · CRD 기본값 3필드 명시
#                           · remoteNamespace = 계약 표의 값(생략뿐 아니라 오기도 잡는다)
#   9.4  CSS-conditions     conditions = 정확히 1항목 · 그 키는 namespaces 하나 · namespaces 집합 = 계약 §ClusterSecretStore 표
#                           (vault-platform은 §네임스페이스 표에서 jt-dev·jt-prod를 뺀 12개로 기계 유도). 중복 ns 금지
#                           한계: 검사 9는 **선언된 값만** 본다 — 라이브 store의 status(reason=Valid 등)는 보지 않는다
#   10   REL                (T046) platform/reloader **렌더**(Reloader scoped 모드 — 계약 §validate.yml 4 「(T046)」 첫째 줄):
#   10.1 REL-clusterrbac    ClusterRole·ClusterRoleBinding 0
#   10.2 REL-args-exact     Deployment reloader(ns reloader) 첫 컨테이너 args == [--log-level=info, --namespaces=<REL_WATCH_NS + 릴리스 ns
#                           사전순 쉼표 목록>, --reload-strategy=annotations] — 원소 수·순서·값 **정확 일치**(집합 비교가 아니다: 값 없는
#                           플래그가 앞에 오면 pflag가 뒤 인자를 값으로 삼키고, 같은 플래그를 반복하면 --namespaces 목록이 합쳐진다).
#                           불일치 시 실제·기대 목록(JSON — 제어 문자도 이스케이프된다)과 단서('=' 없는 플래그 · 같은 플래그 반복 ·
#                           `$(` 치환 · cloudflared · --namespaces/--reload-strategy 부재)를 같은 코드로 찍는다
#   10.3 REL-kinds          렌더 전체의 kind별 개수 = REL_KINDS(ServiceAccount 1 · Deployment 1 · Role 5 · RoleBinding 5 = 12) · 그 밖의 kind 0
#   10.4 REL-rbac-ns        렌더 전체의 Role·RoleBinding(이름 무관) ns 집합 = REL_WATCH_NS + 릴리스 ns 정확 일치(kind마다 —
#                           모노레포 하네스 reloader-2와 같은 불변식)
#   10.4 REL-rbac-bind      모든 RoleBinding: roleRef.kind = Role · 그 이름의 Role이 같은 ns에 렌더됨 · subjects = 정확히
#                           [ServiceAccount reloader/reloader]
#   10.4 REL-rbac-rules     Role `reloader-role`이 감시 ns + 릴리스 ns마다 있고 그 rules가 서로 같다 · 어떤 Role에도 apiGroups·
#                           resources·verbs에 `*`가 없다
#   10.4 REL-image          렌더 전체에서 이미지 저장소가 `…/stakater/reloader`(태그·digest 무관)인 컨테이너 정확히 1개 =
#                           Deployment reloader/reloader의 containers[0] · 저장소 = REL_IMAGE_REPO · `command` 없음
#   10.0 REL-render         fail-closed: 렌더 없음(kustomize build 실패 — 차트의 `fail` 가드 포함) · Deployment 부재·중복 ·
#                           yq 추출 실패 · 저장소 루트에서 platform/reloader 부재. 부분 트리 픽스처에 platform/reloader가 없으면 대상 없음
#   10.0 REL-args           fail-closed: 같은 args에 제어 문자(개행·CR·탭 등)가 든 인자(10.2는 JSON으로 비교하므로 그대로 판정한다)
#   11   FMT                (T047 · 계약 §validate.yml 4 「(T047) 형식별 정책」) Argo가 읽을 수 있는 형식마다 검사 또는 금지:
#   11.0 FMT-alias          fail-closed: 문서를 yq explode(.)로 풀어 읽지 못했다(맵이 아닌 값을 가리키는 병합 키 등) · 풀었는데 최상위 items가
#                           별칭으로 남았다 — 목록 객체인지 판정할 수 없다. 11.1–11.4는 앵커·별칭·병합 키(<<)를 푼 문서로 판정한다(아래 YQ_DOCS 주석 —
#                           `items: *anchor`도 목록이다)
#   11.1 FMT-list           목록 객체 금지 — 문서의 kind가 List(items 유무 무관)이거나 최상위 items가 목록(시퀀스)이면 FAIL. 대상 = 파일
#                           열거(tests/·charts/ 제외)의 모든 YAML + kustomize 렌더. 계약 문면(<Kind>List + items)보다 넓은 것은 보강이다:
#                           Argo는 kind와 무관하게 최상위 items 목록을 풀어 원소를 적용한다(check_11_formats 머리 주석)
#   11.2 FMT-appset         kind: ApplicationSet(apiVersion argoproj.io/…) 금지 — 파일 + 렌더
#   11.3 FMT-dirsource      directory source 경로(7.4와 같은 Application 집합의 source path 중 kustomization 파일이 없는 디렉터리 —
#                           Argo가 렌더 없이 디렉터리째 읽는다): 바로 아래 심볼릭 링크 금지(파일 · 디렉터리 · 대상 없는 링크 — 파일 열거는 링크를
#                           세지 않는데 Argo는 저장소 안 링크를 따라 읽는다) · *.json·*.jsonnet·*.libsonnet 금지 · 하위 디렉터리 금지 ·
#                           절대 경로·저장소 밖 경로 FAIL(fail-closed) · 트리에 없는 경로는 건너뜀(부분 트리)
#   11.4 FMT-dirsource-kind directory source 경로 바로 아래 *.yaml·*.yml **일반 파일**(링크는 따라가지 않는다 — 11.3이 건다)의 모든 문서 =
#                           kind: Application(argoproj.io/…) — 빈 문서는 건너뛰고 kind 없는 문서는 FAIL(fail-closed). Application에 최상위 items
#                           목록이 있어도 FAIL(보강 — 11.1과 같은 이유). 렌더를 보는 검사(10 · 13)가 이 경로를 보지 않아도 되는 근거다
#   11.5 FMT-symlink        (계약 형식별 정책 「심볼릭 링크」 행) --root 트리 어디든(.git/ 제외 · 루트의 tests/ 포함) 심볼릭 링크 금지 — 파일 열거와
#                           kustomization 열거는 링크를 세지 않는데 Argo와 kustomize는 따라 읽는다(컴포넌트 디렉터리가 링크면 모든 검사의 시야 밖에서
#                           렌더된다): ① 작업 트리의 링크(find -type l — 파일 · 디렉터리 · 깨진 링크)마다 FAIL(트리를 다 훑지 못하면 fail-closed)
#                           ② --root가 git 작업 트리 안이면 인덱스(git ls-files -s)의 모드 120000마다 FAIL(Windows 체크아웃 core.symlinks=false는 링크를
#                           일반 파일로 푼다). git이 없거나 작업 트리가 아니거나 읽지 못하면 그 사실을 한 줄로 적고 ①로만 판정(①은 항상 돈다 · yq 없이 돈다)
#   11.6 FMT-dirsource-files (T075 보정 2026-11-18) clusters/oci-k3s/apps/(root Application의 directory source — APP_APPS_DIR) 바로 아래 항목 =
#                           *.yaml · *.yml 파일과 README.md만: kustomization 파일(세 이름 · 대소문자 무관 — 하나라도 있으면 Argo가 이 디렉터리를
#                           kustomize로 렌더한다) · 다른 확장자(.json · .jsonnet · .txt …) · 하위 디렉터리 · 일반 파일이 아닌 항목 FAIL(11.3이
#                           directory source로 판정하지 않아도 늘 본다)
#   11.7 FMT-kust-keys      (T075 보정 2026-11-18 · 계약 §validate.yml 3 「표 밖 새 검사 셋」 — 번호 정정: 처음 적은 11.5는 위 FMT-symlink와 겹쳤다)
#                           모든 kustomization 파일(세 이름 — KUST_FILES)의 최상위 키: ① ASCII 밖 글자 ② ASCII 소문자로 접으면 정본(KUST_FIELDS)과
#                           같은데 철자가 다름(Components · RESOURCES) ③ 정본 밖 ④ 중복 키 · 앵커 · 별칭 · 병합 키(<<) · 명시 태그(문서 어디든) · 맵이
#                           아닌 문서 FAIL. kustomize 5.8.1은 이 파일을 sigs.k8s.io/yaml → encoding/json(DisallowUnknownFields)으로 읽어 필드 이름을
#                           대소문자 무시 · 유니코드 단순 접기(ſ → s · 켈빈 K → k)로 맞추고 중복 키는 뒤의 것이 이긴다 — 소문자 필드만 골라 읽는
#                           검사(7.3 · 12.x · 14.8)를 비켜 가는 길을 키 열거로 닫는다. (재검토 G1B-4) 중첩: 경로를 받는 구조체 항목(KUST_NESTED —
#                           patches[] · patchesJson6902[] · replacements[] · configMapGenerator[] · secretGenerator[] · helmCharts[] · helmGlobals · openapi)의
#                           직속 키도 ① ASCII 밖 글자 ② 그 구조체 정본 필드(5.8.1 소스)와 대소문자만 다름 ③ 같은 항목 안의 중복(접기 전 · 뒤) FAIL —
#                           kustomize는 중첩 구조체 필드도 같은 방식으로 접어 받는다(patches: [{Path: <URL>}]가 원격 내용을 렌더에 넣었다)
#   12   HELM              (T047 · 계약 §validate.yml 4 「(T047) 차트 저장소 허용 목록」·「charts/」·「--enable-helm」)
#   12.1 HELM-repo          helmCharts[] 항목마다 (name, repo) = HELM_CHART_TABLE의 한 행(글자 단위 정확 일치 — 대소문자·끝의 '/' 포함) ·
#                           name·repo 필수(repo 없는 로컬 차트 금지). 대상 = 모든 kustomization + 그것들이 base로 끌어오는 로컬
#                           kustomization(파일 열거 밖 — tests/·charts/ 아래 — 도 포함. 같은 빌드에서 인플레이트되기 때문이다)
#   12.2 HELM-version       helmCharts[] 항목마다 version이 비어 있지 않다(값은 표로 고정하지 않는다)
#   12.3 HELM-legacy        kustomization 최상위 helmGlobals·helmChartInflationGenerator 금지 · generators·transformers가 부르는 파일(문서 안
#                           어디든 — kind: List로 감싼 것 · 별칭 포함)과 파일 열거의 YAML에 kind: HelmChartInflationGenerator 금지 · 그 파일을
#                           yq로 풀어 읽지 못하면 FAIL(fail-closed)
#                           12.1–12.3은 검사 1 **전에** 판정한다(helm_src_scan) — 걸린 kustomization과 그것을 base로 끌어오는 kustomization은
#                           검사 1이 렌더하지 않고 `1 KUST` FAIL로 남긴다(허용하지 않은 출처에서 차트를 받아 오지 않는다). 줄은 검사 12가 찍는다
#   12.4 HELM-argocd        helmCharts를 쓰는 kustomization이 있으면 bootstrap/argocd **렌더**의 ConfigMap argocd/argocd-cm
#                           data."kustomize.buildOptions"를 공백(Go strings.Fields와 같은 집합)으로 나눈 낱말 중 --enable-helm · --enable-helm=<값>이
#                           pflag로 읽어 참이다: 낱말을 차례로 읽어 마지막 값이 이기고(=<참값> 1·t·T·TRUE·true·True / =<거짓값>), 참·거짓 낱말이 아닌
#                           값이 하나라도 있으면 FAIL(pflag가 그 자리에서 멈춘다). 저장소 루트에서 bootstrap/argocd가 없으면 FAIL, 부분 트리(픽스처)
#                           에서는 대상 없음
#   12.5 HELM-chartsdir     이름이 charts인 디렉터리(.git · 루트 tests/ 제외)는 helmCharts를 쓰는 kustomization 바로 아래(인플레이트 캐시)에만.
#                           캐시 안(받은 차트의 하위 차트 charts/)은 보지 않는다 — 파일 열거와 7.4의 파일 찾기가 */charts/*를 통째로
#                           건너뛰므로 그 밖의 charts(예: pod 이름이 charts)는 모든 검사의 시야 밖이 된다. 캐시가 생기기 전후 결과가 같다
#   13   RBAC               (T047 · 계약 §validate.yml 4 「(T047) 권한 경계 — 문자열이 아니라 규칙 구조로 본다」) kustomize **렌더 전부**를 합친 RBAC
#                           객체(apiVersion rbac.authorization.k8s.io/… · kind Role·ClusterRole·RoleBinding·ClusterRoleBinding). 기준선 = RBAC_* 표
#                           (2026-09-29 main 82dd85e 실측). 렌더만 보면 되는 전제 = 11.4(directory source 경로의 문서는 Application뿐) · 11.5(링크 금지 —
#                           링크된 컴포넌트는 kustomization 열거 밖에서 렌더된다)
#   13.1 RBAC-token         토큰 발급 규칙(규칙 하나 안에서 apiGroups ∋ ""|* · verbs ∋ create|* · resources ∋ serviceaccounts/token|serviceaccounts/*|*|*/*|*/token)을
#                           가진 역할 = 기준선 둘: ① ClusterRole argocd-application-controller(이름만) ② Role external-secrets/eso-token-create(토큰 발급
#                           규칙 1개 · apiGroups·resources·verbs 목록 정확 일치 · resourceNames 집합 정확 일치). 같은 이름은 나타난 것마다 판정
#   13.2 RBAC-extref        어느 렌더에도 없는 ClusterRole을 가리키는 바인딩 = 기준선 둘(바인딩 kind·이름·대상 이름) · RoleBinding → Role은 같은 ns에
#                           렌더된 Role만 · ClusterRoleBinding → Role 금지 · roleRef.kind는 Role·ClusterRole만
#   13.3 RBAC-builtin-name  렌더된 ClusterRole의 이름이 cluster-admin·admin·edit·view이거나 system:으로 시작하면 FAIL(13.2의 "렌더에 있는가" 판별을 지킨다)
#   13.4 RBAC-subject       모든 바인딩의 주체 = kind ServiceAccount + name·namespace 비어 있지 않음(User·Group 금지) · subjects는 목록
#   13.5 RBAC-reloader-subject  주체 ServiceAccount reloader/reloader를 가진 바인딩은 platform/reloader 렌더에만(그 렌더 안의 장수·모양은 검사 10)
#   13.6 RBAC-aggregation   aggregationRule을 가진 ClusterRole 금지 · aggregate-to-* 라벨(값 무관)을 가진 ClusterRole = 기준선 다섯
#   13.0 RBAC-render        fail-closed: yq 추출 실패 · 추출 행의 모양 이상 · 렌더가 없는 kustomization(빌드 실패·건너뜀 — 합친 집합이 불완전) — 그룹 PASS
#                           줄을 찍지 않는다. "기준선의 것이 있는가"(완전성)는 --root가 저장소 루트일 때만 보고(13.0이 나면 보지 않는다), 부분 트리에
#                           RBAC 객체가 없으면 대상 없음
#   13.7 RBAC-appproject    (T075 · 계약 §validate.yml 4 「AppProject」) kind AppProject(argoproj.io/…)는 clusters/oci-k3s/projects 렌더와 그것을 base로
#                           포함하는 bootstrap/argocd 렌더(와 그 두 디렉터리의 원본 파일)에만 — 그 밖의 파일 · 렌더는 FAIL. 그 두 렌더의 dev · prod =
#                           namespaceResourceWhitelist 정확히 APP_KIND_WHITELIST 8종(group 포함 · 순서 무관 · 중복 금지) · namespaceResourceBlacklist ⊇
#                           APP_PROJ_BLACKLIST 6종 · destinations 정확히 하나 {server, namespace jt-<env>}(name 금지) · clusterResourceWhitelist []. 부분 트리에서도
#                           그대로 본다(13의 「완전성은 저장소 루트에서만」의 예외 — 계약 S-2). AppProject가 없으면 대상 없음. 렌더가 빠진 kustomization이
#                           있으면(13.0) 그룹 PASS 줄을 찍지 않는다
#   14   APP                (T075 · 계약 §validate.yml 3 「(T075 보정 2026-11-17) 앱 렌더 검사 — 3.9 · 14.0–14.8」 — pod 표 = APP_POD_TABLE과 딸린 표들.
#                           검사 번호 · 이름 · FAIL 조건의 정본은 설계 D9와 그 계약 줄이고 아래는 요약이다). overlay 렌더 = apps/<pod>/overlays/<env>의
#                           kustomize 렌더. 대상 없음 규칙은 14.2 · 14.4에만 — 그 overlay 렌더에 pod 템플릿 객체(Deployment · Job · CronJob · Pod ·
#                           StatefulSet · DaemonSet)가 0개면 대상 0 PASS(PASS 줄에 적는다). 나머지는 있는 객체에 늘 적용한다
#   14.0 APP-app            clusters/oci-k3s/apps/ 바로 아래 *.yaml · *.yml 파일마다 문서 정확히 1개(빈 문서 제외) · kind Application · metadata.name = 파일
#                           이름(승인 관문이 파일 이름으로 prod Application을 알아본다) / 이름 ^(.+)-(dev|prod)$ Application: metadata.namespace argocd · project =
#                           env · destination = {server, namespace jt-<env>}(name 금지) · spec 키 = {destination, project, source, syncPolicy} · syncPolicy =
#                           APP_SYNC_<ENV>(그 밖의 키 · managedNamespaceMetadata · CreateNamespace · retry 금지) · finalizers = APP_FINALIZERS · source.path 렌더의
#                           namespaced 객체 ns = jt-<env> · cluster 범위 객체 0(kind 표 = APP_CLUSTER_KINDS + 저장소 렌더 CRD의 spec.scope: Cluster — ns로 판정하지 않는다)
#                           / (T075 보정 2026-11-18) 이름과 무관하게 모든 Application 문서: spec.project ∈ {dev, prod}이면 이름 = ^(.+)-<project>$
#   14.1 APP-env            overlay 렌더의 모든 pod 템플릿 컨테이너(init 포함): ① 실효 env 이름(env[] ∪ envFrom 접두 + ConfigMap · ES target 키)이 금지 목록
#                           (APP_ENV_FORBIDDEN · 접두 PG · 접미 _PROXY · 대소문자 무시) ② envFrom · valueFrom이 같은 렌더 밖 ConfigMap · Secret(fieldRef ·
#                           resourceFieldRef 예외 · 그 밖의 valueFrom 금지) ③ Secret <pod>-migrate 참조(envFrom · secretKeyRef · volumes secret · projected)가
#                           PreSync hook Job <pod>-migrate 밖 ④ (pod 표) envFrom ≠ 표(Job <pod>-migrate 안 = [Secret <pod>-migrate] · 밖 = [ConfigMap <pod>-config,
#                           Secret <pod>-env]) · env[] 이름 ∉ APP_ENV_TABLE(표에 없는 (워크로드, 컨테이너)는 ∅) · env[] 이름이 ConfigMap · ES template.data 키와
#                           겹침 · ConfigMap 키가 ES template.data 키와 겹침
#   14.2 APP-cm             (대상 없음 규칙) ConfigMap = 정확히 <pod>-config 하나 · 키 집합 = APP_CM_TABLE · 값에 PLACEHOLDER- · ENV ≠ env · ALLOWED_HOSTS
#                           원소에 * · .로 시작 · <pod>.jt-<env>.svc 없음 · KAFKA_USERNAME ≠ (dev-)<pod> · dev의 ADMIN_HOST · FORCE_SCRIPT_NAME 빈 값 아님 ·
#                           ACCESS_AUD_* ∉ ^$|^[0-9a-f]{64}$ · ACCESS_EXPECTED_CN ∉ ^[0-9a-f]{32}\.access$ · 문자열 아닌 값. 표에 없는 pod(또는 env)의 overlay
#                           렌더가 객체를 하나라도 가지면 FAIL(새 pod는 계약 pod 표에 행을 더하는 계약 변경으로 시작한다)
#   14.3 APP-ingress        overlay 렌더의 Ingress · Middleware: 이름 분류(m2m <pod> · admin <pod>-admin — prod · has_admin만) · ingressClassName traefik ·
#                           router.entrypoints websecure · router.tls "true" · backend = Service <pod> 포트 http · host 없는 rule · spec.defaultBackend · spec.tls ·
#                           router.tls.options · router.priority 금지 · host ⊆ ConfigMap ALLOWED_HOSTS / m2m host = <별칭>-m2m-<env>.joshuatech.dev · 경로 집합 =
#                           APP_M2M_PATHS / admin host admin.joshuatech.dev · 경로 ⊆ {/<pod>/admin, /<pod>/static}(Prefix) · router.middlewares =
#                           jt-prod-<pod>-strip@kubernetescrd · 같은 렌더의 Middleware <pod>-strip / Middleware 이름 <pod>-strip · prod만 · 하나 · spec 키
#                           {stripPrefix} · prefixes [/<pod>]
#   14.4 APP-values         (대상 없음 규칙) ConfigMap 값 = APP_CM_TABLE의 env별 값(`=` 글자 그대로 · `~aud` · `~cn` 꼴 · `@` 원소 집합) · JT_PLACEHOLDER_EXEMPT
#                           원소 ⊆ APP_EXEMPT_MAX · 두 overlay가 모두 렌더될 때 ACCESS_AUD_M2M · ACCESS_EXPECTED_CN의 dev = prod(같은 값 복사) FAIL
#   14.5 APP-hook           apps/** · platform/policies/tests/**(원본 + 렌더): helm.sh/hook으로 시작하는 어노테이션 키 금지 · argocd.argoproj.io/hook의 쉼표
#                           토큰(공백 제거) 집합 = 정확히 {PreSync} · PreSync는 ExternalSecret · Job <pod>-migrate만 · tests 경로의 hook 금지(허용 0)
#   14.6 APP-image          overlay 렌더의 모든 pod 템플릿 컨테이너(init 포함) image = 정확히 ghcr.io/joshua92y/<pod>@sha256:<64 hex>
#   14.7 APP-kinds          overlay 렌더의 객체 kind(group 포함) ∈ APP_KIND_WHITELIST · kind Secret 금지 · Service type ClusterIP(빈 값 포함)만 · externalIPs ·
#                           loadBalancerIP · nodePort 금지
#   14.8 APP-remote         apps/** · platform/policies/tests/**의 모든 kustomization(원본) 경로 항목(resources · components · bases · crds · generators ·
#                           transformers · validators · configurations · patchesStrategicMerge · patches/patchesJson6902/replacements[].path ·
#                           configMapGenerator/secretGenerator[].files · .envs · .env · openapi.path): ① kustomize 5.8.1이 원격으로 읽는 꼴(git:: · ssh/https/
#                           http/file:// · <user>@ · github.com/ · github.com: — 대소문자 무시 — 와 :// · git@ · 절대 경로) ② 역슬래시 · 제어 문자 ③ 저장소
#                           안의 실재 경로가 아님(원격 꼴 열거에 기대지 않는다 — T075 보정 2026-11-18) ④ 인라인 generator · transformer · validator
#                           (항목 문자열을 YAML로 읽어 스칼라가 아니면 — 줄바꿈 여부로 가르지 않는다) FAIL. 인라인 patchesStrategicMerge(맵)는 경로가
#                           아니다 / apps/** — 경로 가둠: apps/<pod>/ 밖 금지 · overlay(apps/<pod>/overlays/<env>) 항목 = 같은 디렉터리의 파일 또는 정확히
#                           ../../base · base 항목 = 같은 디렉터리의 파일(둘 다 하위 디렉터리 금지) · helmCharts · secretGenerator 금지 /
#                           platform/policies/tests/** — (T075 보정 2026-11-18 · 재검토 G1A-8) 최상위 키 ⊆ APP_TESTS_KUST_KEYS · resources[] 문자열 ·
#                           그 밖 자리의 맵 · 목록 금지(같은 디렉터리 transformer 설정 파일 안의 path · helmCharts[].valuesFile · 중첩 철자 변형이 원격을
#                           끌어왔다 — 그 자리를 없앤다) · (마지막 재검토 G1B-6) 항목 = 같은 디렉터리의 파일(하위 디렉터리 · 디렉터리 항목 · 그 밖으로
#                           풀리는 항목 FAIL — 디렉터리 항목은 KUST_FILES가 열지 않는 루트 tests/ 아래 kustomization을 끌어올 수 있었다)
#   14.9 APP-kust-keys      (T075 보정 2026-11-18) apps/<pod>/base의 kustomization 최상위 키 = 정확히 APP_KUST_BASE_KEYS · apps/<pod>/overlays/<env>의 것 ⊆
#                           APP_KUST_OVERLAY_KEYS(dev 뼈대는 images만일 수 있다 — 세 이름 모두 · 키 글자 그대로 비교) · (재검토 G1B-4) 모든 깊이:
#                           resources[] 문자열 · images[] 키 ⊆ APP_KUST_IMAGE_KEYS · patches[] 키 ⊆ APP_KUST_PATCH_KEYS(인라인 패치만 — 경로를 받는
#                           중첩 자리를 앱에서 없앤다) · patches[].target 키 ⊆ APP_KUST_TARGET_KEYS · 그 밖 자리의 맵 · 목록 · 같은 맵의 중복 키 FAIL
#   15   AK                 (T080 · 계약 §validate.yml 4 「(T080 보정 2026-12-03) platform/authentik 렌더(검사 15 AK)」 ⓪–⑬ — 검사 번호 · 이름 · FAIL 조건의 정본은
#                           설계 design/t080-design.md D5-2와 그 계약 줄이고 아래는 요약이다). 렌더 = platform/authentik의 kustomize 렌더(검사 1의 것). 상수 AK_*는
#                           계약 줄의 사본이고 판 키 기록값 셋(AK_CHART_PINS · AK_CHART_SECRET_KEYS · AK_IMAGE_PINS)만 계약 밖이다. 단계 표식 AK_INGRESS_PHASE
#                           (g1 → g2) · AK_BOOTSTRAP_PHASE(worker-only → none)가 기대 집합을 고른다. 부분 트리에서 디렉터리 · Deployment가 없으면 대상 없음(15.11은 돈다)
#   15.0 AK-render          fail-closed: 렌더 없음(kustomize build 실패 — 차트 가드 · 12.1 차단 포함) · Deployment authentik-server · authentik-worker 없음 · 둘 이상
#                           (이름으로 센다 — 다른 ns 포함) · yq 추출 실패 · 단계 표식 값 이상 · 저장소 루트에서 디렉터리 · Deployment 없음 / kustomization helmCharts에
#                           authentik 항목이 있으면 그 판의 차트 tgz sha256 = AK_CHART_PINS의 그 판 값 — repo index.yaml 그 판 항목의 urls[0](상대 URL은 repo 기준 ·
#                           https://만) · curl 고정 인자(-q -fsSL --proto =https --proto-redir =https --max-time 60 --max-filesize — index · tgz 상한 따로) · 저장소
#                           밖 임시 디렉터리 · 받기 실패 = FAIL(줄에는 URL까지만 — 본문 · curl 진단 0 · 제어 문자 ?) / Git이 추적하는 platform/authentik/charts/
#                           캐시 0 · Git 작업 트리 안에서 인덱스 판독 실패 = FAIL · 작업 트리 밖 사본은 charts/가 디스크에 있으면 FAIL(16.0과 같은 규칙 ·
#                           공용 chart_cache_ok — T082 보정 2026-12-11)
#   15.1 AK-svc            렌더의 모든 Service: spec.type ClusterIP(빈 값 포함) · externalIPs · loadBalancerIP · loadBalancerSourceRanges · externalTrafficPolicy ·
#                           포트 nodePort 0 / Service authentik-server 정확히 하나 · 포트 = 정확히 AK_SVC_PORTS(이름:port:targetPort)
#   15.2 AK-sa              ServiceAccount · Role · RoleBinding · ClusterRole · ClusterRoleBinding 0 · 두 Deployment automountServiceAccountToken: false(줄 없음 = FAIL) ·
#                           serviceAccountName 없음 또는 default
#   15.3 AK-psa             두 Deployment: 파드 runAsNonRoot true · seccompProfile RuntimeDefault · hostNetwork · hostPID · hostIPC 아님 / 모든 컨테이너(init 포함)
#                           allowPrivilegeEscalation false · capabilities.drop ∋ ALL · runAsNonRoot true · seccompProfile RuntimeDefault · privileged 아님 · capabilities.add
#                           없음 · hostPort 없음 / 컨테이너 꼴: containers 정확히 하나(AK_CONTAINERS) · initContainers 0(키 없음 · 빈 목록) · command 없음(`command: []`도
#                           있음) · args = [server] / [worker] · lifecycle 없음 · 프로브 셋의 처리기 = AK_PROBES(시간 값은 보지 않는다)
#   15.4 AK-secret          ① 차트 Secret authentik 키 집합 = AK_CHART_SECRET_KEYS의 그 판 행(판 = Deployment 라벨 helm.sh/chart) · 키에 금지 낱말 0 · stringData 없음
#                           ② env 이름에 SECRET_KEY · PASSWORD · TOKEN → secretKeyRef만 · optional ≠ true ③ secretKeyRef 이름 = 렌더 ES target.name(authentik 아님) ·
#                           짝 = AK_ENV_REFS ④ AUTHENTIK_SECRET_KEY · AUTHENTIK_POSTGRESQL__PASSWORD 주 컨테이너마다 정확히 한 번 ⑤ envFrom = 정확히 [secretRef
#                           authentik] ⑥ 렌더 ConfigMap 키에 금지 낱말 0 ⑦ bootstrap 단계(worker-only = authentik-bootstrap 참조 · AUTHENTIK_BOOTSTRAP_*는 worker에만 ·
#                           none = 0) ⑧ ES 내용 = AK_ES_DATA(spec.target 키 = {creationPolicy, name} · Owner · dataFrom 0 — `dataFrom: []`은 0)
#   15.5 AK-image           모든 컨테이너 image = ghcr.io/goauthentik/server:<판>@sha256:<64 hex> · 판 = Deployment 라벨(둘이 같다) = kustomization version ·
#                           digest = AK_IMAGE_PINS
#   15.6 AK-env             주 컨테이너 env: AK_ENV_EXACT 셋 정확히 한 번(리터럴 값) · CONN_OPTIONS 0(env · 차트 Secret) · /etc/pg ← Secret pg-main-ca readOnly 정확히
#                           하나 · env 이름 집합 = AK_ENV_NAMES(+ worker AK_BOOTSTRAP_ENV — worker-only)
#   15.7 AK-node            nodeSelector = 정확히 AK_NODE_SELECTOR
#   15.8 AK-reload          Deployment 어노테이션 AK_DEPLOY_ANNOT(reloader auto "true" · sync-wave "1")
#   15.9 AK-bp              configMap 볼륨이 가리키는 ConfigMap이 같은 렌더 · 같은 ns에
#   15.10 AK-objects        객체 (group, kind, ns, 이름) = AK_OBJECTS(단계 표식별) · 모든 객체 ns = identity · 같은 객체 한 번 · 그 밖 0 · Ingress 꼴(G2 — spec 키 ·
#                           class · host · 경로 · 백엔드 포트 이름 · 어노테이션 키 정확히 둘)
#   15.11 AK-consumer       저장소 렌더 전체(부분 트리 포함): store vault-platform ES의 키 마디(빈 · . · ..) 0 · 정규화 키 platform/authentik(· 아래) =
#                           platform/authentik 렌더에만 · platform/db/authentik/owner = AK_KV_OWNER_DIRS 렌더에만 · dataFrom(extract · find)으로 잡기 0
#   15.12 AK-res            replicas 1 · requests = {cpu 100m, memory 512Mi} · limits = {memory 1Gi | 1536Mi} · CPU limit 0(문자열 정확 일치)
#   15.13 AK-vol            볼륨 · 마운트 = AK_MOUNTS(순서 무관 · 정확히 한 번 · subPath · subPathExpr 0 · 볼륨마다 출처 종류 하나)
# 16 FGA (T082)             platform/openfga 렌더와 차트 tgz · Git이 추적하는 charts/ 캐시 0(16.0), Service · RBAC · 파드 보안 · 비밀 ·
#                           이미지 · env · 배치 · 어노테이션 · 훅 · 객체 집합 · 리소스 · 볼륨(16.1–12). 모든 렌더의 ExternalSecret ·
#                           ClusterExternalSecret 소비자와 operator 전용 객체(16.13 · 16.15), identity의 kube API 정책(16.14 — null은
#                           키 없음과 같고 판독할 수 없는 꼴은 닿는다고 본다)은 부분 트리에서도 확인한다.
#   17   MON                (T098 · 계약 §validate.yml 4 「(T098 보정 2026-12-14 · 2026-12-15 리뷰 r1 · r2 · r3) platform/monitoring 렌더(검사 17 MON)」 ⓪–⑭ — 검사 번호 · 이름 ·
#                           FAIL 조건의 정본은 그 계약 줄이고 아래는 요약이다). 렌더 = platform/monitoring의 kustomize 렌더(검사 1의 것). 상수 MON_*는 계약 줄의 사본이고
#                           판 올림 기록값 넷(MON_CHART_PINS · MON_ALLOY_TAGS · MON_IMAGE_PINS · MON_CR_SPECS)과 (r2) Alloy 설정 기록(MON_CFG_SHA · MON_CFG_COMPONENTS ·
#                           MON_CFG_RULES · MON_CFG_TOKEN_SRC · MON_CFG_FILES · MON_CFG_PATH_RULES · r3 MON_CFG_TOKEN_TLS · MON_CFG_RESDET)만 계약 밖이다. values 문장은 kustomization에 차트 항목이 있을
#                           때만 대조한다(저장소 루트에서는 항목이 필수 — 17.0). 부분 트리에서 디렉터리 · Alloy CR이 없으면 대상 없음(② 뒤쪽 · 17.13은 돈다).
#   17.0 MON-render         fail-closed: 렌더 없음 · Alloy CR k8s-monitoring-alloy-metrics · -logs가 이름마다 정확히 하나가 아님 · yq 추출 실패 · release-info 판 판독 실패 ·
#                           Alloy 설정 판독 실패(MON_AWK_SCAN — POSIX awk · r1: 줄마다 블록 머리 · 속성 · 닫는 괄호 셋 가운데 하나 — 한 줄 블록 · 그 밖의 줄 = 실패 ·
#                           r2 ⑭ ⓒ: 문자열 · 주석 밖 점 옆 공백 · 점으로 시작하거나 끝나는 줄 = 실패) ·
#                           저장소 루트에서 디렉터리 · CR · helmCharts 항목(r1) 없음 / charts/ 캐시(chart_cache_ok — 16.0과 공용) / helmCharts 항목이 있으면 그 판의 차트
#                           tgz sha256 = MON_CHART_PINS(15.0과 같은 받는 꼴 — 상한만 다르다) · release-info build_info version = 그 판
#   17.1 MON-image          렌더 파드 컨테이너 image @sha256 · = MON_IMAGE_PINS '<판>/<컨테이너>'(글자 그대로) · helm-chart-toolbox-kubectl 0 / Alloy CR spec.image = 정확히
#                           {tag: MON_ALLOY_TAGS, digest: 기록값} · spec.configReloader.image = 정확히 {digest: 기록값}(4b가 못 보는 자리)
#   17.2 MON-dest           Secret · ExternalSecret 0 · values destinations 셋 · Alloy 설정 remote.kubernetes.secret = grafana-cloud-credentials/monitoring(설정마다 ≥ 1) /
#                           (r1) ConfigMap data 키 = MON_CM_KEYS · binaryData 0 · 내보내기 · 원격 컴포넌트 = MON_CFG_SENDERS · 그 안 url · endpoint = MON_CFG_URLS · headers =
#                           MON_CFG_HEADERS · remote.kubernetes.secret 참조 = MON_CFG_SECREF 컴포넌트 안에서만 / (r2 ⑭ ⓒ) url · endpoint 대조 · 자격 참조는 모든 컴포넌트
#                           (내보내기 밖 = 수신기 endpoint 둘) · 자격 참조 꼴 = .<목적지>뿐(색인 꼴 0) / (저장소 렌더 전체) target grafana-cloud-credentials인 ES =
#                           secrets/monitoring · 배달자 렌더에만 · 꼴(store · Owner · data 키 7 · dataFrom 0) · 저장소 루트에서 배달자 렌더에 정확히 하나
#   17.3 MON-token          values bearerToken false · namespaces · 비지 않은 bearer_token_file = MON_BTF_SCRAPES(kubelet 계열) · bearer_token 속성 · authorization 블록 0 /
#                           (r1) 비지 않은 bearer_token_file은 그 셋 직속 · MON_KUBELET_TOKEN뿐 · _file 속성 = MON_CFG_FILE_ATTRS · ca_file = 그 셋 tls_config 안 MON_KUBELET_CA ·
#                           SA 토큰 경로(run/secrets · serviceaccount) 그 두 자리 밖 0 · MON_CFG_FORBID_ATTRS · 글자 bearer_token(라벨 · 값) · MON_CFG_FORBID_BLOCKS 0 · prometheus.scrape "platform"
#                           honor_labels = true 정확히 한 번
#   17.4 MON-rbac           values operator 자기 ns · ClusterRole 0 · 차트 RBAC 끔(r1) · ClusterRole 집합 = MON_CLUSTERROLES · 규칙 = MON_RBAC_RULES(r1: 모든 역할 기록 —
#                           KSM 열둘 · operator 다섯) · ClusterRole의 secrets 0 · 모든 역할의 MON_RBAC_FORBID_VERBS · _RES · apiGroup * 0(r1) · KSM --resources =
#                           MON_KSM_RESOURCES · operator WATCH_NAMESPACE · 바인딩 = MON_BINDINGS · 파드 serviceAccountName = MON_POD_SAS(r1) · CR rbac.create false ·
#                           networkPolicy · ingress 끔
#   17.5 MON-host           node-exporter hostNetwork true · hostPID · hostIPC 아님 · hostPath = MON_NE_HOSTPATHS 읽기 전용 · mountPropagation = MON_NE_PROPAGATION / 그 밖
#                           파드 host* · hostPath · hostPort 0 / CR alloy.mounts · controller.volumes.extra 정확히 · hostPath 0 · controller host 키 0
#   17.6 MON-sc             모든 컨테이너 ape false · drop = [ALL] · add 0 · privileged 0 · runAsNonRoot · 실효 seccomp RuntimeDefault(r1) · node-exporter runAsUser ·
#                           readOnlyRootFilesystem · automount false / CR alloy.securityContext = MON_ALLOY_SC · configReloader.securityContext 0 · enableReporting false
#   17.7 MON-place          values presets · CR controller.type · replicas · nodeSelector · Deployment replicas 1 · nodeSelector · DaemonSet nodeSelector
#   17.8 MON-port           CR extraPorts = MON_PORTS_METRICS(r1: appProtocol 포함) · 항목 키 = MON_PORT_KEYS(r1) · alloy-logs 0 · 렌더 Service 노출 필드(type ClusterIP ·
#                           externalIPs · LB · nodePort 0) · Service spec = MON_SVC_SPECS(r1 — 글자 그대로)
#   17.9 MON-hook           values waitForAlloyRemoval false · 어노테이션 helm.sh/hook* · argocd.argoproj.io/hook* 0(객체 · 파드 템플릿) · Job · CronJob · Pod 0
#   17.10 MON-crd           CRD = 정확히 MON_CRD 하나 · argocd.argoproj.io/sync-options = MON_CRD_SYNC
#   17.11 MON-feature       release-info feature 집합 = MON_FEATURES · collector = MON_COLLECTORS · values applicationObservability(r1: metrics 끔) · Alloy 설정
#                           prometheus.operator.* 0 · otelcol.receiver.otlp › output 속성 = MON_OTLP_OUTPUT(r1)
#   17.12 MON-objects       객체 (group, kind, 이름) = MON_OBJECTS(23) · namespaced = monitoring · 클러스터 범위 ns 키 0 · 한 번씩 · 그 밖 0 / (r1) CR spec = MON_CR_SPECS
#                           '<판>/<CR>'(글자) · 키 = MON_CR_KEYS · 고정 값 = MON_CR_FIXED
#   17.13 MON-scope         (저장소 렌더 전체) Alloy CR · CRD · 정적 RBAC 이름(MON_SCOPE_RBAC) · MON_SCOPE_SAS를 주체로 가진 바인딩은 platform/monitoring 렌더에만
#   17.14 MON-cfg           (r2 · 계약 ⑭ — Alloy 설정 겹 방어 · 층마다 따로) ⓐ 두 config.alloy sha256 = MON_CFG_SHA '<판>/<ConfigMap>'(판독 실패에서도) · ⓑ 컴포넌트 자리
#                           블록 경로 = MON_CFG_COMPONENTS · 이름 ∈ MON_CFG_KINDS · ⓓ 대상 재작성 rule = MON_CFG_RULES · kubelet 계열 셋 대상 출처 = MON_CFG_TOKEN_SRC ·
#                           속성 경로 = MON_CFG_TOKEN_ATTRS · bearer_token_file은 MON_CFG_TOKEN_CHAIN 스크레이프에만 · MON_CFG_FORBID_TRANSPORT 0 · ⓔ 파일 읽기 종류
#                           (MON_CFG_FILE_KINDS_RE) 컴포넌트 · 속성 = MON_CFG_FILES · 경로 rule = MON_CFG_PATH_RULES · 글자 __path는 rule target_label 밖 0 · SA 토큰
#                           경로(MON_AWK_SAPATH — 해독 · 이어 붙임 · 정규화 · 글롭) kubelet 계열 두 자리 밖 0 / ⓒ는 17.0(스캐너) · 17.2(주소 · 자격 참조) /
#                           (r3 — 재리뷰 rr2) ⓓ kubelet 계열 셋 scheme · tls_config 값 = MON_CFG_TOKEN_TLS · resourcedetection 내용 전부 = MON_CFG_RESDET /
#                           17.2 주소 속성 이름 꼴 = MON_CFG_ADDR_RE(url · endpoint · address · addr · host · server)
#
# 입력(환경변수 또는 인자):
#   --root <dir>            | VALIDATE_ROOT        검사 대상 트리(기본: 저장소 루트). 저장소 밖은 거부
#   --author <login>        | PR_AUTHOR            PR 작성자 로그인(비어 있으면 검사 6은 대상 없음 — 단, PR 이벤트면 FAIL)
#   --author-id <숫자>      | PR_AUTHOR_ID         PR 작성자 계정 ID(pull_request.user.id, 선택). 주어졌는데 숫자가 아니거나, PR_AUTHOR 없이
#                           ID만 있으면 6 AUTHOR-input FAIL
#   --sender <login>        | PR_SENDER            이벤트 발신자 로그인(sender.login — push한 쪽 · 다시 연 쪽). PR 이벤트면 필수(비면
#                           6 AUTHOR-input FAIL). PR 이벤트가 아니면 비어도 된다(작성자로만 판정 — PASS 줄에 드러난다). PR_AUTHOR 없이
#                           발신자만 있으면 6 AUTHOR-input FAIL
#   --sender-id <숫자>      | PR_SENDER_ID         이벤트 발신자 계정 ID(sender.id, 선택). 주어졌는데 숫자가 아니거나, PR_SENDER 없이 ID만
#                           있으면 6 AUTHOR-input FAIL
#   --changed-files <file>  | CHANGED_FILES        변경 파일 목록(줄 구분; 환경변수는 내용, 인자는 파일)
#   --diff <file>           | CHANGED_DIFF         unified diff 파일 경로
#   VALIDATE_BASE_SHA · VALIDATE_HEAD_SHA           위 둘 대신 git으로 계산(CI 권장): **merge-base(BASE, HEAD) ↔ HEAD**의 파일 목록과
#                           diff(두 점 diff가 아니다 — PR 브랜치가 main 끝보다 뒤처져 있어도 main 쪽 변경이 섞이지 않는다).
#                           우선순위: CHANGED_DIFF가 있으면 SHA는 쓰이지 않는다(diff = 그 파일, 파일 목록 = CHANGED_FILES). CHANGED_DIFF가
#                           없고 CHANGED_FILES만 있으면 파일 목록은 그 값을 쓰고 diff만 계산한다 — CI는 두 변수를 설정하지 않는다.
#                           두 값이 커밋으로 풀리지 않거나('-'로 시작 · 객체 없음 · 얕은 체크아웃) --root가 git 작업 트리가 아니거나
#                           공통 조상이 없거나 merge-base가 둘 이상이거나 git diff가 실패하면 6 AUTHOR-input FAIL(요약까지 찍고 exit 1).
#                           이 입력은 **봇 PR(작성자 또는 발신자가 봇)일 때만** 읽는다 — 사람 작성자 + 사람 발신자는 SHA를 보지 않고
#                           PASS다(잘못된 SHA여도)
#   --skip-tools            | VALIDATE_SKIP_TOOLS=1  없는 도구가 필요한 검사를 SKIP(로컬 부분 검증용; CI 기본은 fail-closed)
#   --only-author           | VALIDATE_ONLY_AUTHOR=1 (T047) 검사 6(작성자 검사)만 실행 — 도구 확인·파일 수집·다른 검사를 하지 않는다
#                           (쓰는 외부 명령: git · bash · coreutils의 dirname·tr — --changed-files 인자를 쓰면 cat, -h는 sed).
#                           CI는 base ref의 이 스크립트를 이 모드로 돌린다(tests/README.md 「T047 필수 조건」).
#                           머리의 `모드: --only-author — 작성자 검사만 실행`과 요약의 `결과(작성자 검사만 실행): …`로 드러난다 —
#                           이 모드의 exit 0은 전체 검사 통과가 아니다. VALIDATE_ONLY_AUTHOR는 0·1만 받고(그 밖의 값은 exit 2)
#                           빈 문자열은 0(꺼짐)으로 읽는다
#   VALIDATE_BOT_AUTHORS    봇 로그인 목록(쉼표 — 비교는 대소문자 무시). 기본 "jt-ci[bot],joshuatech-gitapp-1[bot]" — 이 기본값이 봇
#                           로그인 목록의 정본이다. 빈 값이면 기본값
#   VALIDATE_BOT_IDS        봇 계정 ID 목록(쉼표, 숫자만 — 아닌 원소가 있으면 exit 2). 기본 "323873425"(joshuatech-gitapp-1[bot]).
#                           빈 값이면 기본값
#   VALIDATE_K8S_VERSION    kubeconform -kubernetes-version (기본 master)
#   VALIDATE_KUSTOMIZE_FLAGS kustomize build 추가 플래그(예: --load-restrictor LoadRestrictionsNone)
#   VALIDATE_KUBECONFORM_CACHE kubeconform 스키마 캐시 디렉터리(기본 ${TMPDIR:-/tmp}/kubeconform-cache — 저장소 밖 임시 경로)
#   GITHUB_EVENT_NAME=pull_request|pull_request_target | VALIDATE_REQUIRE_AUTHOR=1   PR_AUTHOR 또는 PR_SENDER가 비어 있으면 검사 6 FAIL
#
# 원칙: --root 트리(와 명시적으로 넘긴 입력 파일) 밖의 임시 경로는 다음 다섯 가지다 — kubeconform 스키마 캐시 ·
#       검사 1의 CRD 파생 스키마 디렉터리 ${TMPDIR:-/tmp}/validate-crd-schemas.*(mktemp · EXIT trap으로 삭제 · T053 — 바꾸는 환경변수 없음) ·
#       검사 15.0 · 16.0 · 17.0의 차트 tgz 대조 디렉터리 ${TMPDIR:-/tmp}/validate-ak-chart.* · validate-fga-chart.* · validate-mon-chart.*(mktemp · 대조 직후 및 EXIT 정리).
#       CRD 파생 스키마와 차트 대조용 index.yaml · tgz는 각 임시 디렉터리에만 쓴다. 검사 1의
#       kustomize --enable-helm 인플레이트가 <kustomization>/charts/ 아래에 차트를 풀어 둔다(빌드 산출물 · .gitignore 대상). 자격·비밀을 요구하지 않는다.
#       네트워크: 검사 1의 helm 차트 pull · kubeconform 스키마 · 검사 15.0 · 16.0 · 17.0의 authentik · openfga · k8s-monitoring 차트 index.yaml · tgz(curl · HTTPS 전용).
#       결과는 [PASS]/[FAIL]/[WARN]/[SKIP] 한 줄씩이며 FAIL이 하나라도 있으면 exit 1(SKIP은 exit에 영향 없음 —
#       단, 요약에 "불완전"으로 표시).
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd -P)"

ROOT="${VALIDATE_ROOT:-$REPO_ROOT}"
PR_AUTHOR="${PR_AUTHOR:-}"
PR_AUTHOR_ID="${PR_AUTHOR_ID:-}"
PR_SENDER="${PR_SENDER:-}"
PR_SENDER_ID="${PR_SENDER_ID:-}"
CHANGED_FILES="${CHANGED_FILES:-}"
CHANGED_DIFF="${CHANGED_DIFF:-}"
SKIP_TOOLS="${VALIDATE_SKIP_TOOLS:-0}"
BOT_AUTHORS="${VALIDATE_BOT_AUTHORS:-jt-ci[bot],joshuatech-gitapp-1[bot]}"
BOT_IDS="${VALIDATE_BOT_IDS:-323873425}"
K8S_VERSION="${VALIDATE_K8S_VERSION:-master}"
KUSTOMIZE_FLAGS="${VALIDATE_KUSTOMIZE_FLAGS:-}"
BASE_SHA="${VALIDATE_BASE_SHA:-}"
HEAD_SHA="${VALIDATE_HEAD_SHA:-}"
KUBECONFORM_CACHE="${VALIDATE_KUBECONFORM_CACHE:-${TMPDIR:-/tmp}/kubeconform-cache}"
REQUIRE_AUTHOR="${VALIDATE_REQUIRE_AUTHOR:-0}"
GH_EVENT="${GITHUB_EVENT_NAME:-}"
ONLY_AUTHOR="${VALIDATE_ONLY_AUTHOR:-0}"

usage() {
  # 머리 주석 전체(2행 ~ 닫는 `# ====` 줄). 줄 번호를 박지 않는다 — 검사를 추가해도 잘리지 않게.
  sed -n '2,/^# =\{10,\}$/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --author) PR_AUTHOR="$2"; shift 2 ;;
    --author-id) PR_AUTHOR_ID="$2"; shift 2 ;;
    --sender) PR_SENDER="$2"; shift 2 ;;
    --sender-id) PR_SENDER_ID="$2"; shift 2 ;;
    --changed-files) CHANGED_FILES="$(cat "$2")"; shift 2 ;;
    --diff) CHANGED_DIFF="$2"; shift 2 ;;
    --skip-tools) SKIP_TOOLS=1; shift ;;
    --only-author) ONLY_AUTHOR=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'error: 알 수 없는 인자: %s\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
done
# 모드 스위치는 값이 모호하면 거부한다 — 'true' 등을 조용히 전체 모드로 읽지 않는다
case "$ONLY_AUTHOR" in
  0|1) ;;
  *) printf 'error: VALIDATE_ONLY_AUTHOR는 0 또는 1이어야 한다: %s\n' "$ONLY_AUTHOR" >&2; exit 2 ;;
esac
# 봇 계정 ID 목록(검사 6)은 숫자만 받는다 — 틀린 원소가 조용히 "그 ID는 봇 아님"으로 읽히지 않게 인자 오류로 거부한다
IFS=',' read -r -a BOT_ID_LIST <<< "$BOT_IDS"
for _id in "${BOT_ID_LIST[@]}"; do
  [[ $_id =~ ^[0-9]+$ ]] || { printf "error: VALIDATE_BOT_IDS의 원소는 숫자여야 한다: '%s' (목록 '%s')\n" "$_id" "$BOT_IDS" >&2; exit 2; }
done

[[ -d "$ROOT" ]] || { printf 'error: 검사 대상 디렉터리 없음: %s\n' "$ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd -P)"
case "$ROOT" in
  "$REPO_ROOT"|"$REPO_ROOT"/*) ;;
  *) printf 'error: 검사 대상은 저장소 안이어야 한다: %s (저장소: %s)\n' "$ROOT" "$REPO_ROOT" >&2; exit 2 ;;
esac

# -----------------------------------------------------------------------------
# 단일 표(정본 사본) — 계약을 바꾸면 여기만 바꾼다. 다른 곳에 wave·포트를 중복 기재하지 않는다.
# -----------------------------------------------------------------------------

# gitops-repo.md §sync-wave 단일 표: <platform/ 디렉터리> <wave> <컴포넌트가 사는 네임스페이스>
# (apps/<pod>/overlays/<env> 의 Application `<pod>-<env>` 는 wave 100 — 코드에서 처리)
# tests = platform/policies/tests(검증 Job Application platform-tests — 경로 예외는 검사 7.1 분기 · 계약 §Application 규약 이름 행 2026-10-29 T059)
WAVE_TABLE='
argocd -20 argocd
policies -10 -
cert-manager 0 cert-manager
external-secrets 0 external-secrets
vault 10 vault
secret-stores 15 external-secrets
secrets 18 -
cert-manager-issuers 20 cert-manager
cnpg 20 cnpg-system
system-upgrade 20 system-upgrade
cnpg-cluster 30 data
kafka 30 data
dragonfly 30 data
cnpg-databases 40 data
kafka-topics 40 data
authentik 50 identity
openfga 50 identity
monitoring 60 monitoring
cloudflared 60 cloudflared
reloader 60 reloader
traefik 60 kube-system
tests 70 jt-dev
'
APP_WAVE=100

# network-policy.md §네임스페이스 표(14개)
NS_TABLE='kube-system argocd vault external-secrets cert-manager cnpg-system data identity jt-dev jt-prod monitoring system-upgrade cloudflared reloader'

# network-policy.md §정책 세트: <정책 이름> <적용 ns 목록 | ALL13(kube-system 제외 13개)> ; EXCLUSIVE = 그 ns에만 존재해야 함
POLICY_SETS='
default-deny ALL13
allow-dns ALL13
allow-same-namespace argocd,data,cnpg-system,external-secrets,cert-manager,monitoring,identity
allow-kube-api argocd,vault,external-secrets,cert-manager,cnpg-system,data,monitoring,system-upgrade,reloader,cloudflared,identity
allow-apiserver-webhook cert-manager,external-secrets,cnpg-system,vault EXCLUSIVE
deny-imds kube-system EXCLUSIVE
allow-imds vault EXCLUSIVE
'

# network-policy.md §외부 egress 규칙 형식: except 4개
EXCEPT_REQUIRED='169.254.169.254/32 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16'
IMDS_CIDR='169.254.169.254/32'

# network-policy.md §정책 세트 `allow-apiserver-webhook` 행 + §허용 매트릭스(노드 IP 출발 행)의 출발 주소 2개.
# 두 값은 platform/policies/policies-common.yaml 머리의 「상수 ①·②」와 같은 값이다:
#   ① 노드 A private IP/32            — 노드 A 호스트가 주 NIC로 나갈 때의 주소
#   ② 노드 A flannel 터널 장치 주소/32 — API 서버가 **다른 노드의** 파드 IP로 직접 dial할 때의 출발 IP
#      (= 노드 A `.spec.podCIDR`의 네트워크 주소. wireguard 백엔드의 소스 선택 결과 —
#       계약 §정책 세트의 "이 정책의 두 행은 메커니즘이 다르다" 항)
# 노드 재이미지·재조인으로 flannel 리스나 private IP가 바뀌면 **정책·이 두 상수·픽스처를 한 PR에서 함께** 바꾼다
# (전체 목록은 tests/README.md 규칙 — 계약에는 값이 없다).
# 라이브 쪽 대조는 모노레포 하네스 np-set-5가 노드 객체(InternalIP · `.spec.podCIDR`)에서 유도해 본다 —
# 이 스크립트는 저장소 트리만 보므로 값을 상수로 적는다(두 값은 이미 platform/policies/ 매니페스트에 공개돼 있다).
NODE_A_PRIVATE_CIDR='10.0.7.78/32'
NODE_A_FLANNEL_CIDR='10.42.0.0/32'

# network-policy.md §포트 출처 각주: <ns> <포트> <출처>. 각 포트는 그 ns의 어떤 NetworkPolicy ingress ports에 선언돼야 한다
PORT_TABLE='
cert-manager 10250 cert-manager-webhook
external-secrets 10250 eso-webhook
cnpg-system 9443 cnpg-webhook
argocd 8082 argocd-metrics
argocd 8083 argocd-metrics
argocd 8084 argocd-metrics
external-secrets 8080 eso-metrics
cert-manager 9402 cert-manager-metrics
cnpg-system 8080 cnpg-operator-metrics
data 8000 cnpg-instance-manager
data 9187 cnpg-instance-exporter
data 9404 strimzi-kafka-exporter
vault 8200 vault
identity 9000 authentik
identity 8080 openfga
jt-dev 8000 pod-web
jt-dev 9100 pod-web-metrics
jt-dev 9464 relay-outbox-metrics
jt-prod 8000 pod-web
jt-prod 9100 pod-web-metrics
jt-prod 9464 relay-outbox-metrics
monitoring 4317 alloy-otlp-grpc
monitoring 4318 alloy-otlp-http
'

# `allow-apiserver-webhook` 4장: <ns> <위 PORT_TABLE의 출처 키> <허용 출발 집합>.
# 포트 숫자는 PORT_TABLE 한 곳에만 둔다(중복 기재 금지) — 여기서는 출처 키로 그 행을 가리킨다.
#   flannel = { 노드 A private/32, 노드 A flannel/32 } — admission webhook(API 서버 → 파드 IP 직접 dial)
#   private = { 노드 A private/32 }                     — vault 8200은 webhook이 아니라 port-forward 도착 경로다
#                                                         (계약 §정책 세트의 `vault` 8200 행 각주)
WEBHOOK_SRC_TABLE='
cert-manager cert-manager-webhook flannel
external-secrets eso-webhook flannel
cnpg-system cnpg-webhook flannel
vault vault private
'

# helm values에서 포트를 바꾸는 알려진 키: <platform/ 디렉터리> <values yq 경로> <각주 포트>.
# 값이 설정돼 있으면 각주 포트와 같아야 한다(설정이 없으면 차트 기본값 = 각주 포트). 컴포넌트 배포 태스크가
# 차트를 고르면서 키를 확정하면 여기에 행을 추가한다(그 밖의 port 류 키는 5.4c가 WARN으로 드러낸다).
HELM_PORT_KEYS='
cert-manager .webhook.securePort 10250
external-secrets .webhook.port 10250
external-secrets .metrics.listen.port 8080
cnpg .webhook.port 9443
vault .server.service.port 8200
vault .server.service.targetPort 8200
authentik .server.containerPorts.http 9000
monitoring .applicationObservability.receivers.otlp.grpc.port 4317
monitoring .applicationObservability.receivers.otlp.http.port 4318
'

# gitops-repo.md §ClusterSecretStore 5개 표 + §이름·인증 규약(검사 9).
#   <store 이름> <provider> <인증 주체 SA 이름 = vault role 이름>
# 5.6의 노드 주소와 달리 이 값들은 **바뀌는 런타임 값이 아니라 계약 문면**이다(계약을 고칠 때만 함께 바꾼다).
# 계약이 정본, 이 블록이 유일한 코드 사본 — README·주석에 다시 적지 않는다.
CSS_TABLE='
vault-platform vault eso-platform
vault-dev vault eso-dev
vault-prod vault eso-prod
vault-data vault eso-data
k8s-data-ca kubernetes eso-ca-reader
'
CSS_SA_NS='external-secrets'                  # 인증 주체 SA가 사는 ns(계약 §ClusterSecretStore 표 열 제목)
CSS_VAULT_SERVER='http://vault.vault.svc:8200' # T044 `global.tlsDisable: true` — 평문 8200
CSS_VAULT_PATH='kv'                            # kv v2 마운트 경로(infra/vault/main.tf)
CSS_VAULT_VERSION='v2'
CSS_VAULT_MOUNT='kubernetes'                   # auth 마운트 경로(infra/vault/main.tf)
CSS_VAULT_AUDIENCE='vault'                     # Vault role `audience`(infra/vault/roles.tf) — 계약은 audiences: [vault]
CSS_K8S_REMOTE_NS='data'                       # k8s-data-ca가 읽는 원본 ns(계약 §ClusterSecretStore 표 `remoteNamespace: data`)

# 같은 표의 `conditions.namespaces` 열(참조 허용 ns): <store 이름> <ns 목록(쉼표)>.
# `vault-platform`은 여기 적지 않는다 — 계약 문면이 "network-policy.md 표에서 jt-dev·jt-prod 제외"이므로
# 아래 NS_TABLE에서 **기계 유도**한다(같은 목록을 두 곳에 두면 한쪽만 고쳐질 수 있다).
CSS_COND_TABLE='
vault-dev jt-dev
vault-prod jt-prod
vault-data data,identity
k8s-data-ca identity,jt-dev,jt-prod
'
CSS_COND_PLATFORM_EXCLUDE='jt-dev jt-prod'

# 검사 10 — gitops-repo.md §네임스페이스 `platform/reloader/` 항목 「(T046) scoped 모드」의 코드 사본.
#   REL_WATCH_NS = 계약의 감시 ns 목록(`reloader.namespaces`). 릴리스 ns `reloader`는 차트가 자동 포함하므로 여기 적지 않고
#   REL_RELEASE_NS로 더한다. `cloudflared`가 없는 것은 의도다(터널 커넥터는 수동 1개씩 교체 — T045 G4).
#   새 소비자 ns는 **계약 목록 먼저** → platform/reloader values → 이 줄 순서로 늘린다(platform/reloader/README.md §0).
#   계약이 정본, 이 블록이 유일한 코드 사본이다 — README·주석의 목록은 설명이지 대조 기준이 아니다.
REL_DIR='platform/reloader'
REL_DEPLOY='reloader'          # fullnameOverride — 모노레포 하네스 reloader-1이 같은 이름을 본다
REL_RELEASE_NS='reloader'      # helmCharts[].namespace = 릴리스 ns
REL_SA='reloader'              # 차트 ServiceAccount(fullnameOverride) — 10.4 REL-rbac-bind가 요구하는 유일한 RoleBinding 주체
REL_WATCH_NS='identity jt-dev jt-prod'
REL_STRATEGY='annotations'
REL_LOG_LEVEL='info'           # 차트 2.2.16 기본 `reloader.logLevel` — 10.2의 첫 기대 인자
# 10.2 REL-args-exact의 기대 목록 = [--log-level=$REL_LOG_LEVEL, --namespaces=<목록>, --reload-strategy=$REL_STRATEGY].
#   <목록>은 REL_WATCH_NS + REL_RELEASE_NS를 **사전순**(LC_ALL=C)으로 중복 없이 쉼표로 잇는다 — 차트 헬퍼가 `uniq | sortAlpha`로
#   만든 인자와 같은 모양이다. check_10_reloader가 여기서 유도한다(목록을 두 번 적지 않는다).
# 10.3 REL-kinds — 렌더 전체의 kind별 개수(차트 12 = ServiceAccount 1 · Deployment 1 · Role 5 · RoleBinding 5). 그 밖의 kind는
#   0이어야 한다. Role·RoleBinding 5 = 감시 ns 3 + 릴리스 ns 1의 `reloader-role(-binding)` + 릴리스 ns의
#   `reloader-metadata-role(-binding)`이다 — 감시 ns를 하나 늘리면 둘 다 +1(platform/reloader/README.md §0).
REL_KINDS='ServiceAccount:1 Deployment:1 Role:5 RoleBinding:5'
REL_ROLE='reloader-role'       # 10.4 REL-rbac-rules: 차트가 감시 ns + 릴리스 ns마다 만드는 Role 이름
# 10.4 REL-image: 렌더에서 "Reloader 컨테이너"를 찾는 저장소 패턴(태그·digest를 뗀 뒤 비교 — ghcr.io·Docker Hub 등 레지스트리 무관)과,
#   찾은 1개가 가져야 할 저장소(차트 2.2.16 기본 `image.repository`). 패턴이 넓은 것은 의도다 — 다른 레지스트리의 같은 이미지로
#   띄운 두 번째 Reloader도 세어야 한다.
REL_IMAGE_REPO='ghcr.io/stakater/reloader'
REL_IMAGE_ANY_RE='(^|/)stakater/reloader$'

# 검사 7.3 — `secrets/<ns>/`의 유일한 배달자(설계 D3 = B · 조건 2). 이 파일 하나만 `secrets/` 아래를 base로 가질 수 있고,
#   모든 `secrets/<ns>/`는 이 파일에 포함돼야 한다(포함되지 않으면 어떤 Application도 적용하지 않는 죽은 선언이다).
#   `secrets/`를 가리키는 Application은 만들 수 없다(7.1의 `platform-<comp>` ↔ `platform/<comp>` 규약) — 그래서 배달자가 있다.
SECRETS_OWNER_KUST='platform/secrets/kustomization.yaml'
SECRETS_OWNER_DIR='platform/secrets'
# 검사 7.3 (e) — 계약 §validate.yml 4 「(T045 G4) 배달자는 base를 묶기만 한다」의 허용 최상위 키.
#   배달자는 `{apiVersion, kind, resources}`뿐, `secrets/<ns>/`는 거기에 `namespace`까지다.
#   변환 키(`patches`·`replacements`·`transformers`·`namePrefix`·`helmCharts` …)가 있으면 원본 파일은 그대로인 채
#   **Argo가 실제로 적용하는 렌더에서만** store·`remoteRef`·`creationPolicy`가 바뀐다(그 렌더에 터널 자격이 있다).
SECRETS_OWNER_KEYS='["apiVersion","kind","resources"]'
SECRETS_NS_KEYS='["apiVersion","kind","resources","namespace"]'
SECRETS_SRC_DIR='secrets'

# 검사 7.4 — 계약 §validate.yml 4 「(T046) Application은 source를 덮어쓰지 않는다」의 코드 사본.
#   Application 수준 오버라이드(`spec.source.kustomize.patches` · `helm.values` 등)와 다른 리비전은 **Argo가 적용하는 렌더를
#   validate가 빌드한 렌더와 다르게** 만든다 — 렌더를 보는 검사(3 · 5.6 · 9 · 10)가 한꺼번에 무력해진다(2026-09-28 검증 V-A2).
#   `spec.source` 밖의 세 경로(`.argocd-source*.yaml` 파일 · `spec.sourceHydrator` · 최상위 `operation`)도 같은 검사가 막는다(재검증
#   RB-1 · DV-1). **모든 우회 경로를 덮는다고 주장하지 않는다**(전수 열거는 T047). 사각은
#   check_7_app_source 머리 주석 「보지 않는 것」. 새 차트 저장소를 source로 직접 쓰는 컴포넌트가 생기면 계약 그 줄을 먼저 고친다.
APP_REPO_URL='https://github.com/joshua92y/platform-gitops.git'
APP_TARGET_REV='main'
APP_SOURCE_KEYS='path,repoURL,targetRevision'   # 허용 키 집합(사전순 — yq `keys | sort | join(",")`의 모양)

# 검사 12 — 계약 §validate.yml 4 「(T047) 차트 저장소 허용 목록」의 코드 사본: <차트 name> <repo>.
#   kustomize helmCharts 인플레이트는 AppProject sourceRepos의 통제 밖이라(Application source는 이 저장소뿐이다) 이 표가 차트 출처의
#   유일한 통제다. 비교는 (name, repo) 쌍의 글자 단위 정확 일치(대소문자·끝의 '/' 포함). 새 차트는 계약 표에 행을 더하는 계약 변경으로
#   시작하고 이 표에 같은 행을 더한다. 계약 표의 "쓰는 곳" 열은 옮기지 않는다 — 검사하지 않는다(같은 차트를 다른 컴포넌트가 써도 된다 ·
#   실제 사용처는 12.1 PASS 줄이 적는다). version 값도 표로 고정하지 않는다(차트 올림은 계약 변경이 아니다 — 12.2는 있는지만 본다).
#   계약이 정본, 이 블록이 유일한 코드 사본이다.
HELM_CHART_TABLE='
cert-manager oci://quay.io/jetstack/charts
external-secrets https://charts.external-secrets.io
reloader https://stakater.github.io/stakater-charts
vault https://helm.releases.hashicorp.com
cloudnative-pg https://cloudnative-pg.github.io/charts
plugin-barman-cloud https://cloudnative-pg.github.io/charts
strimzi-kafka-operator oci://quay.io/strimzi-helm
authentik https://charts.goauthentik.io
openfga https://openfga.github.io/helm-charts
k8s-monitoring https://grafana.github.io/helm-charts
'
# 12.4 — Argo CD 설정이 사는 kustomization 디렉터리, 그 렌더의 ConfigMap(ns/이름)과 data 키, 그 값에 있어야 할 낱말.
#   yq 식(YQ_ARGOCD_CM)이 strenv로 읽으므로 export한다.
HELM_ARGOCD_DIR='bootstrap/argocd'
export HELM_ARGOCD_CM_NS='argocd' HELM_ARGOCD_CM='argocd-cm' HELM_ARGOCD_KEY='kustomize.buildOptions' HELM_ARGOCD_FLAG='--enable-helm'
# 12.4 — 낱말 하나(Go 정규식): Argo CD가 값을 나누는 strings.Fields의 공백(unicode.IsSpace — \t \n \v \f \r 공백 U+0085 U+00A0 U+1680 U+2000–U+200A
#   U+2028 U+2029 U+202F U+205F U+3000)이 아닌 글자의 연속. RE2의 \s는 [\t\n\f\r ]뿐이라 NBSP 등으로 붙여 쓴 `--enable-helm=false`를 한 낱말 안에 숨긴다.
#   작은따옴표 안이므로 역슬래시는 글자 그대로 yq(strenv — 이스케이프를 다시 풀지 않는다)를 거쳐 정규식에 간다
export HELM_ARGOCD_WORD_RE='[^\t\n\v\f\r \x{85}\x{A0}\x{1680}\x{2000}-\x{200A}\x{2028}\x{2029}\x{202F}\x{205F}\x{3000}]+'
# 12.4 — pflag가 불리언 플래그의 `=<값>`을 읽는 strconv.ParseBool의 참·거짓 낱말(Go 표준 라이브러리 — 이 밖의 값은 오류로 인자 해석이 멈춘다)
HELM_BOOL_TRUE='1 t T TRUE true True'
HELM_BOOL_FALSE='0 f F FALSE false False'

# 검사 13 — 계약 §validate.yml 4 「(T047) 권한 경계 — 문자열이 아니라 규칙 구조로 본다」의 코드 사본(기준선 = 2026-09-29 main 82dd85e 실측).
#   계약이 정본, 이 블록이 유일한 코드 사본이다(README·주석의 목록은 설명이지 대조 기준이 아니다). 기준선을 바꾸는 PR은 계약 문장부터 고친다.
# 13.1 토큰 발급 규칙의 정의 — 계약 첫째 항목 「`apiGroups`에 `""` 또는 `*`, `verbs`에 `create` 또는 `*`, `resources`에 `serviceaccounts/token` ·
#   `*` · `*/token` 중 하나가 든 규칙」(Kubernetes RBAC의 ResourceMatches는 `*`와 `*/<subresource>`만 와일드카드로 읽는다 — `*/token`은 2026-09-30
#   계약에 더해졌다). 초판에 있던 `serviceaccounts/*` · `*/*`는 아무것도 뜻하지 않는 문자열이지만 계약대로 엄격한 쪽으로 그것도 잡는다(목록에 둔다).
#   규칙 **하나 안에서** 세 목록이 각각 이 집합과 겹치면 토큰 발급 규칙이다(YQ_RBAC_TOKEN_RULE). yq가 env()로 읽으므로 JSON 목록으로 export한다.
export RBAC_TOKEN_GROUPS='["","*"]' RBAC_TOKEN_VERBS='["create","*"]' RBAC_TOKEN_RESOURCES='["serviceaccounts/token","serviceaccounts/*","*","*/*","*/token"]'
# 13.1 토큰 발급 규칙을 가져도 되는 역할 — 같은 항목 「정확히 둘이다 — ① … ② …」: <kind> <ns(클러스터 범위는 -)> <이름> <모양>.
#   모양 any = 이름만 본다(① — 와일드카드 규칙 · GitOps 컨트롤러의 고유 권한, 받아들인 위험) · fixed = 토큰 발급 규칙이 하나이고 그 규칙이 아래
#   RBAC_TOKEN_FIXED_*와 같다(②). ClusterRole은 ns와 무관하게 이름으로 맞춘다
RBAC_TOKEN_TABLE='
ClusterRole - argocd-application-controller any
Role external-secrets eso-token-create fixed
'
# ②의 모양 — 같은 항목 「`apiGroups: [""]` · `resources: [serviceaccounts/token]` · `verbs: [create]` · `resourceNames` = eso-platform·eso-dev·eso-prod·
#   eso-data·eso-ca-reader(집합 정확 일치)」. 앞의 셋은 yq `to_json(0)`의 모양(목록 정확 일치), 넷째는 공백 구분 집합(순서·중복 무관)
RBAC_TOKEN_FIXED_GROUPS='[""]'
RBAC_TOKEN_FIXED_RESOURCES='["serviceaccounts/token"]'
RBAC_TOKEN_FIXED_VERBS='["create"]'
RBAC_TOKEN_FIXED_NAMES='eso-platform eso-dev eso-prod eso-data eso-ca-reader'
# 13.2 어느 렌더에도 없는 ClusterRole(내장 역할 등)을 가리켜도 되는 바인딩 — 계약 둘째 항목 「정확히 둘이다」: <바인딩 kind> <바인딩 이름> <roleRef.name>
RBAC_EXTREF_TABLE='
ClusterRoleBinding agent-view-view view
ClusterRoleBinding vault-server-binding system:auth-delegator
'
# 13.3 내장 역할의 이름 — 계약 셋째 항목 「`cluster-admin` · `admin` · `edit` · `view`이거나 `system:`으로 시작하면 실패」
RBAC_BUILTIN_NAMES='cluster-admin admin edit view'
RBAC_BUILTIN_PREFIX='system:'
# 13.6 aggregate-to-* 라벨을 가져도 되는 ClusterRole — 계약 여섯째 항목 「정확히 다섯이다」(라벨 접두 rbac.authorization.k8s.io/aggregate-to-는 YQ_RBAC 안)
RBAC_AGG_TABLE='
cert-manager-cluster-view
cert-manager-edit
cert-manager-view
external-secrets-edit
external-secrets-view
'

# 검사 4a(T047) — 계약 §이미지·승격 「(T047) 항목마다 `name`과 `digest`가 있어야 하고, 키는 `{name, newName, digest}` 밖에 없어야 한다」의 코드 사본.
#   계약이 정본, 이 줄이 유일한 코드 사본이다(메시지의 목록도 여기서 만든다). yq가 env()로 읽으므로 JSON 목록으로 export한다(YQ_IMAGES의 E 행)
export IMG_ENTRY_KEYS='["name","newName","digest"]'

# 검사 3.9 · 7.5 · 13.7 · 14(T075) — 계약 §validate.yml 3 「(T075 보정 2026-11-17) 앱 렌더 검사 — 3.9 · 14.0–14.8」의 pod 표와 딸린 세 표 · 금지 env
#   목록, §Application 규약 AppProject 행(dev/prod 허용 · 금지 목록)과 syncPolicy 행(앱 Application의 정확한 꼴), §validate.yml 6 「Argo CD 자기 관리
#   경로」의 코드 사본이다. 계약이 정본이고 이 블록이 유일한 코드 사본이다(README · 주석의 목록은 설명이지 대조 기준이 아니다). 검사 번호 · 이름의
#   정본은 설계 design/t075-design.md D9다. 새 pod는 계약 pod 표에 행을 더하는 계약 변경으로 시작하고 아래 표들에 같은 행을 더한다(표에 없는 pod의
#   overlay 렌더는 객체가 하나라도 있으면 14.2 FAIL).
# pod 표: <pod> <별칭 — m2m 호스트 <별칭>-m2m-<env>.joshuatech.dev> <has_admin(yes|no)>
APP_POD_TABLE='
identity-admin identity yes
'
# m2m Ingress 경로(14.3 — 경로 · pathType 집합 정확 일치): <pod> <경로> <pathType>
APP_M2M_PATHS='
identity-admin /health Exact
identity-admin /api Prefix
identity-admin /session Prefix
identity-admin /sessions Prefix
identity-admin /tenants Prefix
'
# 면제 상한(14.4 — ConfigMap JT_PLACEHOLDER_EXEMPT의 원소 ⊆ 이 집합 · 코드 상수): <pod> <쉼표 목록>
#   (T082 PR-2) 아래 APP_CM_TABLE의 값은 AUTHENTIK_API_TOKEN 하나로 줄었다(OpenFGA 둘은 블록 W′2의 실값 뒤 거둠). 상한은 그대로 둔다 — 설계 t082 D4-10
APP_EXEMPT_MAX='
identity-admin AUTHENTIK_API_TOKEN,OPENFGA_STORE_ID,OPENFGA_PRESHARED_KEY
'
# ConfigMap <pod>-config(14.2 키 집합 정확 일치 · 14.4 env별 값): <pod> <키> <dev 값> <prod 값>. 값 표기 — `=<글자>`: 글자 그대로(`=`만이면 빈 값) ·
#   `~aud`: 빈 값 아님 + ^[0-9a-f]{64}$ · `~cn`: 빈 값 아님 + ^[0-9a-f]{32}\.access$ · `@<쉼표 목록>`: 원소 집합(쉼표로 나눈다 — ALLOWED_HOSTS)
APP_CM_TABLE='
identity-admin ACCESS_AUD_ADMIN = ~aud
identity-admin ACCESS_AUD_M2M ~aud ~aud
identity-admin ACCESS_EXPECTED_CN ~cn ~cn
identity-admin ACCESS_TEAM_DOMAIN =joshua-tech.cloudflareaccess.com =joshua-tech.cloudflareaccess.com
identity-admin ADMIN_HOST = =admin.joshuatech.dev
identity-admin ALLOWED_HOSTS @identity-admin.jt-dev.svc,identity-m2m-dev.joshuatech.dev @identity-admin.jt-prod.svc,identity-m2m-prod.joshuatech.dev,admin.joshuatech.dev
identity-admin AUTH_ACTOR_SUB = =
identity-admin AUTHENTIK_AUDIENCE =identity-admin =identity-admin
identity-admin AUTHENTIK_WRITES_ENABLED =false =true
identity-admin ENV =dev =prod
identity-admin FORCE_SCRIPT_NAME = =/identity-admin
identity-admin JT_PLACEHOLDER_EXEMPT =AUTHENTIK_API_TOKEN =AUTHENTIK_API_TOKEN
identity-admin KAFKA_BOOTSTRAP =jt-kafka-kafka-bootstrap.data.svc:9093 =jt-kafka-kafka-bootstrap.data.svc:9093
identity-admin KAFKA_USERNAME =dev-identity-admin =identity-admin
identity-admin OTEL_EXPORTER_OTLP_ENDPOINT = =
identity-admin OTEL_TRACES_SAMPLER =parentbased_traceidratio =parentbased_traceidratio
identity-admin OTEL_TRACES_SAMPLER_ARG =0.1 =0.1
'
# ExternalSecret data[](3.9 — 순서 · 개수 · secretKey · remoteRef.key · property 정확 일치): <pod> <ES 접미(env|migrate)> <secretKey> <dev key> <prod key>
#   <property>. 같은 ES 안에서 행 순서가 data[] 순번이다(새 항목은 끝에만 — base의 순번이 overlay 인덱스 패치의 인터페이스다)
APP_ES_TABLE='
identity-admin env db_username dev/db/dev_identity_admin/app prod/db/identity_admin/app username
identity-admin env db_password dev/db/dev_identity_admin/app prod/db/identity_admin/app password
identity-admin env kafka_password dev/kafka/identity-admin prod/kafka/identity-admin password
identity-admin env dragonfly_url dev/dragonfly/identity-admin prod/dragonfly/identity-admin url
identity-admin env authentik_issuer dev/authentik/identity-admin prod/authentik/identity-admin issuer
identity-admin env authentik_jwks_url dev/authentik/identity-admin prod/authentik/identity-admin jwks_url
identity-admin env sentry_dsn dev/sentry/identity-admin prod/sentry/identity-admin dsn
identity-admin env secret_key dev/django/identity-admin prod/django/identity-admin secret_key
identity-admin env authentik_api_token dev/authentik/identity-admin prod/authentik/identity-admin api_token
identity-admin env authentik_webhook_secret dev/authentik/webhooks/identity-admin prod/authentik/webhooks/identity-admin secret
identity-admin env openfga_store_id dev/openfga/store_id prod/openfga/store_id store_id
identity-admin env openfga_preshared_key dev/openfga/preshared prod/openfga/preshared key
identity-admin migrate db_username dev/db/dev_identity_admin/owner prod/db/identity_admin/owner username
identity-admin migrate db_password dev/db/dev_identity_admin/owner prod/db/identity_admin/owner password
'
# 컨테이너 env[] 이름(14.1 ④ — 이름 ⊆ 이 집합): <pod> <워크로드 kind> <워크로드 이름> <컨테이너> <이름 쉼표 목록>. 표에 없는 (워크로드, 컨테이너)의
#   집합은 ∅이다(사이드카 · 새 CronJob · migrate Job 안의 다른 컨테이너가 env[]를 가지면 FAIL). envFrom 표는 규칙이라 코드에 둔다(check_14_1_env)
APP_ENV_TABLE='
identity-admin Deployment identity-admin startup-check POD_NAMESPACE
identity-admin Deployment identity-admin web POD_IP,POD_NAMESPACE
identity-admin Deployment identity-admin relay POD_NAMESPACE
identity-admin Deployment identity-admin-celery celery POD_NAMESPACE
identity-admin Job identity-admin-migrate migrate JT_SETTINGS_PROFILE
'
# 금지 env(14.1 ① — 대소문자 무시): 템플릿 templates/django-pod/tests/_render.py의 FORBIDDEN_ENV_NAMES(+ 접두 PG · 접미 _PROXY) + FORWARDED_ALLOW_IPS ·
#   SCRIPT_NAME(두 목록이 갈라진다 — 템플릿 쪽에 두 이름을 더하는 것은 T116 후보 · 계약 C4)
APP_ENV_FORBIDDEN='NETRC SSLKEYLOGFILE HTTP_PROXY HTTPS_PROXY ALL_PROXY CLIENT_CERT_FILE CLIENT_KEY_FILE SSL_CERT_FILE SSL_CERT_DIR REQUESTS_CA_BUNDLE
CURL_CA_BUNDLE SENTRY_PRINT_ENVELOPES PYTHONOPTIMIZE PYTHONINSPECT PYTHONSTARTUP PYTHONPATH PROMETHEUS_MULTIPROC_DIR CELERY_BROKER_URL
CELERY_BROKER_READ_URL CELERY_BROKER_WRITE_URL CELERY_RESULT_BACKEND GUNICORN_CMD_ARGS FORWARDED_ALLOW_IPS SCRIPT_NAME'
APP_ENV_FORBIDDEN_PREFIX='PG'
APP_ENV_FORBIDDEN_SUFFIX='_PROXY'
# AppProject dev/prod(13.7) · 앱 렌더 kind(14.7): namespaceResourceWhitelist = 정확히 이 8종(<group>/<kind> — core group은 빈 글자) ·
#   namespaceResourceBlacklist ⊇ 이 6종(계약 §Application 규약 AppProject 행)
APP_KIND_WHITELIST='/ConfigMap /Service apps/Deployment batch/Job batch/CronJob networking.k8s.io/Ingress external-secrets.io/ExternalSecret traefik.io/Middleware'
APP_PROJ_BLACKLIST='networking.k8s.io/NetworkPolicy /ResourceQuota /LimitRange /ServiceAccount rbac.authorization.k8s.io/Role rbac.authorization.k8s.io/RoleBinding'
APP_PROJ_DIRS='clusters/oci-k3s/projects bootstrap/argocd'   # 13.7 — AppProject가 나와도 되는 렌더(와 그 원본 디렉터리)
APP_DEST_SERVER='https://kubernetes.default.svc'
# 앱 Application(14.0 — 계약 §Application 규약 syncPolicy 행 「앱 Application의 정확한 꼴」): 파일 자리 · spec 키(정렬) · finalizers · syncPolicy(env별 —
#   yq sort_keys(..) | to_json(0)의 모양)
APP_APPS_DIR='clusters/oci-k3s/apps'
APP_SPEC_KEYS='destination,project,source,syncPolicy'
APP_FINALIZERS='["resources-finalizer.argocd.argoproj.io"]'
APP_SYNC_DEV='{"automated":{"prune":true,"selfHeal":true},"syncOptions":["ServerSideApply=true"]}'
APP_SYNC_PROD='{"automated":{"prune":false,"selfHeal":true},"syncOptions":["ServerSideApply=true"]}'
# 14.0 — cluster 범위 내장 kind(<group>/<kind>). 저장소 렌더 CRD의 spec.scope: Cluster는 실행 때 더한다(ap_ckinds). ns로는 판정하지 않는다 —
#   kustomize namespace 변환이 모르는 kind에도 metadata.namespace를 찍는다(계약 14.0 행)
APP_CLUSTER_KINDS='/Namespace /Node /PersistentVolume /ComponentStatus apiextensions.k8s.io/CustomResourceDefinition apiregistration.k8s.io/APIService
admissionregistration.k8s.io/MutatingWebhookConfiguration admissionregistration.k8s.io/ValidatingWebhookConfiguration
admissionregistration.k8s.io/ValidatingAdmissionPolicy admissionregistration.k8s.io/ValidatingAdmissionPolicyBinding
admissionregistration.k8s.io/MutatingAdmissionPolicy admissionregistration.k8s.io/MutatingAdmissionPolicyBinding
rbac.authorization.k8s.io/ClusterRole rbac.authorization.k8s.io/ClusterRoleBinding storage.k8s.io/StorageClass storage.k8s.io/CSIDriver
storage.k8s.io/CSINode storage.k8s.io/VolumeAttachment storage.k8s.io/VolumeAttributesClass scheduling.k8s.io/PriorityClass node.k8s.io/RuntimeClass
networking.k8s.io/IngressClass networking.k8s.io/IPAddress networking.k8s.io/ServiceCIDR certificates.k8s.io/CertificateSigningRequest
certificates.k8s.io/ClusterTrustBundle flowcontrol.apiserver.k8s.io/FlowSchema flowcontrol.apiserver.k8s.io/PriorityLevelConfiguration
authentication.k8s.io/TokenReview authentication.k8s.io/SelfSubjectReview authorization.k8s.io/SubjectAccessReview
authorization.k8s.io/SelfSubjectAccessReview authorization.k8s.io/SelfSubjectRulesReview internal.apiserver.k8s.io/StorageVersion
storagemigration.k8s.io/StorageVersionMigration resource.k8s.io/DeviceClass resource.k8s.io/ResourceSlice policy/PodSecurityPolicy'
# 7.1 · 7.5 — Argo CD 자기 관리 경로: platform-argocd의 source.path · 자리표시 디렉터리(계약 §validate.yml 6)
ARGOCD_SELF_PATH='bootstrap/argocd'
ARGOCD_PLACEHOLDER_DIR='platform/argocd'
# 14.2 · 14.4 · 14.6 값 꼴(yq to_json(0)이 낸 JSON 문자열과 대조한다 — 따옴표 포함)
RE_AP_AUD='^"([0-9a-f]{64})?"$'
RE_AP_AUD_SET='^"[0-9a-f]{64}"$'
RE_AP_CN='^"[0-9a-f]{32}\.access"$'
RE_AP_IMG='^"ghcr\.io/joshua92y/([a-z0-9][a-z0-9.-]*)@sha256:[0-9a-f]{64}"$'

# 11.7 FMT-kust-keys — kustomization 최상위 키의 정본 철자(kustomize 5.8.1 api/types/kustomization.go의 Kustomization 구조체 JSON 태그 + 인라인
#   TypeMeta(api/types/typemeta.go)의 kind · apiVersion). 출처: https://raw.githubusercontent.com/kubernetes-sigs/kustomize/kustomize/v5.8.1/api/types/
#   kustomization.go · typemeta.go(2026-11-18 GET으로 읽음 — 필드 32 + TypeMeta 2). Unmarshal은 sigs.k8s.io/yaml.YAMLToJSON → encoding/json
#   (DisallowUnknownFields)이다: 필드 이름을 대소문자 무시 · 유니코드 단순 접기로 맞추고, 같은 이름(접어서 같은 것 포함)이 둘이면 뒤의 것이 이긴다.
#   kustomize를 올리면 이 목록을 그 판의 소스로 다시 정한다(새 필드는 정본 밖 FAIL로 드러난다).
KUST_FIELDS='apiVersion kind metadata openapi namePrefix nameSuffix namespace commonLabels labels commonAnnotations patchesStrategicMerge
patchesJson6902 patches images imageTags replacements replicas vars sortOptions resources components crds bases configMapGenerator secretGenerator
helmGlobals helmCharts helmChartInflationGenerator generatorOptions configurations generators transformers validators buildMetadata'
# 11.7 중첩(재검토 G1B-4 · 계약 11.7 끝 「중첩」) — 경로를 받는 구조체 항목의 정본 필드(직속 키). 출처: 위 v5.8.1 api/types/의 JSON 태그(2026-11-18 GET) —
#   json:",inline"인 끼운 구조체는 encoding/json이 필드를 펼쳐 받는다(그래서 펼친 이름을 적는다):
#   patch.go            Patch{path, patch, target, options}                                → patches[] · patchesJson6902[](둘 다 []Patch — kustomization.go)
#   replacementfield.go ReplacementField{inline Replacement, path} · replacement.go Replacement{source, targets, sourceValue} → replacements[]
#   configmapargs.go    ConfigMapArgs{inline GeneratorArgs} · generatorargs.go GeneratorArgs{namespace, name, behavior, inline KvPairSources, options}
#                       · kvpairsources.go KvPairSources{literals, files, envs, env}                        → configMapGenerator[]
#   secretargs.go       SecretArgs{inline GeneratorArgs, type}                                              → secretGenerator[]
#   helmchartargs.go    HelmChart{name, version, repo, releaseName, namespace, additionalValuesFiles, valuesFile, valuesInline, valuesMerge,
#                       includeCRDs, skipHooks, apiVersions, kubeVersion, nameTemplate, skipTests, debug, devel} → helmCharts[] ·
#                       HelmGlobals{chartHome, configHome} → helmGlobals
#   kustomization.go    OpenAPI map[string]string — 임의 키 맵이지만 kustomize가 읽는 키는 path 하나다(internal/target/kusttarget.go OpenAPI["path"] —
#                       글자 그대로 찾는다) → openapi(계약이 고른 자리 — 철자 변형 · 비ASCII · 중복을 같은 규칙으로 막는다)
#   임의 키 맵(commonLabels · commonAnnotations · labels[].pairs · *.options.labels/annotations · generatorOptions · helmCharts[].valuesInline)과
#   하위 구조체(target = Selector · options = PatchArgs · GeneratorOptions)의 키는 보지 않는다 — 직속 키만(계약). kustomize를 올리면 다시 정한다
KUST_NESTED_PATCH='path patch target options'
KUST_NESTED_GEN='namespace name behavior literals files envs env options'
declare -A KUST_NESTED=([patches]=$KUST_NESTED_PATCH [patchesjson6902]=$KUST_NESTED_PATCH [replacements]='path source targets sourceValue'
  [configmapgenerator]=$KUST_NESTED_GEN [secretgenerator]="$KUST_NESTED_GEN type"
  [helmcharts]='name version repo releaseName namespace additionalValuesFiles valuesFile valuesInline valuesMerge includeCRDs skipHooks apiVersions kubeVersion nameTemplate skipTests debug devel'
  [helmglobals]='chartHome configHome' [openapi]='path')
declare -A KUST_NESTED_TYPE=([patches]=Patch [patchesjson6902]=Patch [replacements]=ReplacementField [configmapgenerator]=ConfigMapArgs
  [secretgenerator]=SecretArgs [helmcharts]=HelmChart [helmglobals]=HelmGlobals [openapi]=openapi)
# 14.9 APP-kust-keys — 앱 kustomization 키(계약 §validate.yml 3 「표 밖 새 검사 셋」 14.9 — 새 키는 그 줄을 먼저 고친다 · 철자 정확히)
APP_KUST_BASE_KEYS='apiVersion kind resources'                            # base = 정확히 이 셋
APP_KUST_OVERLAY_KEYS='apiVersion kind namespace resources images patches'  # overlay ⊆ 이 여섯
APP_KUST_IMAGE_KEYS='name newName digest'                                 # images[] 항목 ⊆(재검토 G1B-4 — 4a IMG-entry와 같은 집합 · newTag 없음)
APP_KUST_PATCH_KEYS='target patch'                                        # patches[] 항목 ⊆(인라인 패치만 — path · options 없음)
APP_KUST_TARGET_KEYS='group version kind name namespace labelSelector annotationSelector'   # patches[].target ⊆(Selector — selector.go · resid)
# 14.8 APP-remote(tests 범위 — 재검토 G1A-8 · 계약 14.8 행 tests 문장): platform/policies/tests/** kustomization 최상위 키 ⊆ 이 넷 · resources[] 문자열
APP_TESTS_KUST_KEYS='apiVersion kind namespace resources'

# 검사 15 AK(T080) — 계약 §validate.yml 4 「(T080 보정 2026-12-03) platform/authentik 렌더(검사 15 AK)」 ⓪–⑬의 코드 사본(설계 design/t080-design.md
#   D5-2 「코드 상수」 — 값은 계약 줄 · 렌더 실측 그대로). 계약이 정본이고 이 블록이 유일한 코드 사본이다(README · 주석의 목록은 설명이지 대조 기준이 아니다).
#   값을 바꿀 때(단계 전환 · env를 더하거나 뺄 때 · 프로브 처리기 · 마운트 · 객체)는 계약 줄을 먼저 고친다. 판 올림의 기록값 셋(아래 AK_CHART_PINS ·
#   AK_CHART_SECRET_KEYS · AK_IMAGE_PINS — 계약 밖)만 계약 변경 없이 바꾼다. 원소 끝에 `@<표식 값>`이 붙은 것(AK_OBJECTS · AK_ES_DATA의 첫 필드)은 지금
#   단계 표식(AK_INGRESS_PHASE · AK_BOOTSTRAP_PHASE)이 그 값일 때만 기대한다(두 표식의 값 집합은 겹치지 않는다).
AK_DIR='platform/authentik'
AK_RELEASE_NS='identity'                                          # 렌더의 모든 객체 metadata.namespace(⑩)
AK_DEPLOYS='authentik-server authentik-worker'                    # ⓪ — 렌더에 이름마다 정확히 하나
AK_CONTAINERS='authentik-server=server authentik-worker=worker'   # ③ — Deployment = 주 컨테이너 이름 = args의 유일한 원소
AK_BOOTSTRAP_DEPLOY='authentik-worker'                            # ④ ⑦ — bootstrap 값을 받는 유일한 Deployment(worker-only)
AK_SERVICE='authentik-server'
AK_SVC_PORTS='http:9000:9000 https:443:9443'                      # ① — <이름>:<port>:<targetPort>
AK_IMAGE_REPO='ghcr.io/goauthentik/server'                        # ⑤
export AK_CHART_NAME='authentik'                                  # ⓪ helmCharts[].name(15.0 tgz) · 판 라벨 helm.sh/chart = <이 이름>-<판>(yq strenv로 읽는다)
AK_CHART_SECRET='authentik'                                       # ④ ① 차트 Secret
AK_CHART_SECRET_DENY='SECRET_KEY PASSWORD TOKEN BOOTSTRAP'        # ④ ① ⑥ — 차트 Secret · 렌더 ConfigMap 키 이름(대소문자 무시)
AK_ENV_REF_WORDS='SECRET_KEY PASSWORD TOKEN'                      # ④ ② — 이 낱말이 든 env 이름은 secretKeyRef만(대소문자 무시)
AK_ENV_REQUIRED='AUTHENTIK_SECRET_KEY AUTHENTIK_POSTGRESQL__PASSWORD'   # ④ ④ — 주 컨테이너마다 secretKeyRef로 정확히 한 번
AK_ENVFROM_SECRET='authentik'                                     # ④ ⑤ — envFrom = 정확히 [secretRef <이 이름>]
AK_ENV_EXACT='AUTHENTIK_POSTGRESQL__SSLMODE=verify-full AUTHENTIK_POSTGRESQL__SSLROOTCERT=/etc/pg/ca.crt AUTHENTIK_OUTPOSTS__DISCOVER=false'   # ⑥ 리터럴 value · 한 번
AK_ENV_FORBIDDEN='AUTHENTIK_POSTGRESQL__CONN_OPTIONS'             # ⑥ — env · 차트 Secret 둘 다 0(2026.5 폐기)
AK_CA_SECRET='pg-main-ca'                                         # ⑥ — /etc/pg 마운트의 Secret(T056 미러)
AK_CA_PATH='/etc/pg'
AK_NODE_SELECTOR='role=platform'                                  # ⑦ — 정확히 이 키 · 값
AK_DEPLOY_ANNOT='reloader.stakater.com/auto=true argocd.argoproj.io/sync-wave=1'   # ⑧ — Deployment metadata.annotations(값은 문자열)
AK_OBJECTS='/ConfigMap/ak-bp-core /ConfigMap/ak-bp-events /ConfigMap/ak-bp-providers apps/Deployment/authentik-server apps/Deployment/authentik-worker external-secrets.io/ExternalSecret/authentik-db-owner external-secrets.io/ExternalSecret/authentik-secret-key external-secrets.io/ExternalSecret/authentik-bootstrap@worker-only networking.k8s.io/Ingress/authentik@g2 /Secret/authentik /Service/authentik-server'   # ⑩ — <group>/<kind>/<이름>(core group = 빈 값) · ns = AK_RELEASE_NS
AK_ENV_NAMES='AUTHENTIK_POSTGRESQL__SSLMODE AUTHENTIK_POSTGRESQL__SSLROOTCERT AUTHENTIK_POSTGRESQL__PASSWORD AUTHENTIK_SECRET_KEY AUTHENTIK_OUTPOSTS__DISCOVER AUTHENTIK_WEB__BASE_URL AUTHENTIK_DISABLE_STARTUP_ANALYTICS'   # ⑥ — 두 주 컨테이너 공통 7
AK_BOOTSTRAP_SECRET='authentik-bootstrap'
AK_BOOTSTRAP_ENV='AUTHENTIK_BOOTSTRAP_EMAIL AUTHENTIK_BOOTSTRAP_PASSWORD AUTHENTIK_BOOTSTRAP_TOKEN'   # ④ ⑦ · ⑥ — worker만 · worker-only일 때만
AK_ENV_REFS='AUTHENTIK_POSTGRESQL__PASSWORD=authentik-db-owner/password AUTHENTIK_SECRET_KEY=authentik-secret-key/secret_key AUTHENTIK_BOOTSTRAP_PASSWORD=authentik-bootstrap/bootstrap_password AUTHENTIK_BOOTSTRAP_TOKEN=authentik-bootstrap/bootstrap_token'   # ④ ③ — <env>=<Secret>/<키> · none이면 AK_BOOTSTRAP_ENV 이름을 뺀다
AK_ES_DATA='authentik-db-owner|authentik-db-owner|password|platform/db/authentik/owner|password authentik-secret-key|authentik-secret-key|secret_key|platform/authentik|secret_key authentik-bootstrap@worker-only|authentik-bootstrap|bootstrap_password|platform/authentik|bootstrap_password authentik-bootstrap@worker-only|authentik-bootstrap|bootstrap_token|platform/authentik|bootstrap_token'   # ④ ⑧ — <ES>[@단계]|<target.name>|<secretKey>|<remoteRef.key>|<property> · 같은 ES 원소 순서 = data[] 순서
AK_MOUNTS='authentik-server|vol|pg-ca|secret|pg-main-ca authentik-server|mnt|pg-ca|/etc/pg|ro authentik-worker|vol|pg-ca|secret|pg-main-ca authentik-worker|vol|blueprints-cm-ak-bp-core|configMap|ak-bp-core authentik-worker|vol|blueprints-cm-ak-bp-providers|configMap|ak-bp-providers authentik-worker|vol|blueprints-cm-ak-bp-events|configMap|ak-bp-events authentik-worker|mnt|pg-ca|/etc/pg|ro authentik-worker|mnt|blueprints-cm-ak-bp-core|/blueprints/mounted/cm-ak-bp-core|- authentik-worker|mnt|blueprints-cm-ak-bp-providers|/blueprints/mounted/cm-ak-bp-providers|- authentik-worker|mnt|blueprints-cm-ak-bp-events|/blueprints/mounted/cm-ak-bp-events|-'   # ⑬ — vol: <이름>|<출처 종류>|<출처 이름> · mnt: <이름>|<mountPath>|<ro = readOnly true · - = 키 없음>
AK_PROBES='authentik-server|startupProbe|httpGet|/-/health/live/|http authentik-server|livenessProbe|httpGet|/-/health/live/|http authentik-server|readinessProbe|httpGet|/-/health/ready/|http authentik-worker|startupProbe|exec|ak,healthcheck authentik-worker|livenessProbe|exec|ak,healthcheck authentik-worker|readinessProbe|exec|ak,healthcheck'   # ③ — 처리기만(시간 값 0)
AK_INGRESS_NAME='authentik'                                       # ⑩ Ingress 꼴(G2 — 단계 표식 g2일 때만 있다)
AK_INGRESS_CLASS='traefik'
AK_INGRESS_HOST='auth.joshuatech.dev'
AK_INGRESS_PATH='/'
AK_INGRESS_PATH_TYPE='Prefix'
AK_INGRESS_BACKEND='authentik-server:http'                        # <Service>:<포트 이름>(포트 번호 금지)
AK_INGRESS_ANNOT_KEYS='traefik.ingress.kubernetes.io/router.entrypoints=websecure traefik.ingress.kubernetes.io/router.tls=true'   # 키 정확히 둘 · `=` 뒤 = 값(문자열)
AK_REPLICAS=1                                                     # ⑫
AK_REQUESTS='cpu=100m memory=512Mi'
AK_LIMITS='authentik-server=1Gi authentik-worker=1536Mi'          # memory만 — CPU limit 0
export AK_STORE='vault-platform'                                  # ⑪ — 이 store의 ExternalSecret만 본다(저장소 렌더 전체 · yq strenv로 읽는다)
AK_KV_PATH='platform/authentik'
AK_KV_OWNER='platform/db/authentik/owner'
AK_KV_OWNER_DIRS='platform/cnpg-databases platform/authentik'
# 15.0 차트 tgz 받기(설계 D5-2 15.0 · §5-4 #2 · #10): curl 고정 인자(-q -fsSL --proto =https --proto-redir =https --max-time) · 상한(index · tgz 따로 — 바이트)
AK_CURL_MAX_TIME=60
AK_INDEX_MAX_BYTES=1048576
AK_TGZ_MAX_BYTES=1048576

# 검사 15 AK(T080 · 계약 §validate.yml 4 「(T080) platform/authentik 렌더」 · 설계 design/t080-design.md D5-2 · C-8 · C-9) — 단계 표식 둘 · 판 키 기록값 둘.
#   단계 표식(계약 「(T080)」 줄의 사본 — 계약 줄을 먼저 고친 뒤 바꾼다): AK_INGRESS_PHASE = g2(G2 공개 PR-B — 계약 줄 먼저 · Ingress 정확히 1 · G1 동안은 g1(Ingress 0)) ·
#   AK_BOOTSTRAP_PHASE = none(G2 전 bootstrap 정리 PR-D — 계약 줄 먼저 · G1 동안은 worker-only).
#   기록값(계약 밖 — 「차트 올림은 계약 변경이 아니다」): AK_CHART_PINS = <판>=<차트 tgz sha256>(15.0) · AK_CHART_SECRET_KEYS = <판>=<차트 Secret 키,…>(15.4 ①).
#   판 올림 PR은 같은 대입 문자열 안에 공백으로 새 판 행을 더하고 옛 판 행은 남긴다.
#   기록값 셋(이 둘 · 아래 AK_IMAGE_PINS)의 옛 판 행(2026.8.7)은 픽스처 전용 — 판 내림 PR 금지(옛 판 행이 남아 15 AK가 막지 않고 ak migrate도 막지 않는다).
#   ⚠ 자기검사의 표식 사본 장치(validate.tests.sh 「검사 15 AK」 — 설계 C-9 · P-42)가 이 네 줄을 줄 단위로 찾아 바꾼다: 이름마다 `^<이름>=` 줄이
#   정확히 하나이고 값은 한 줄 작은따옴표 문자열이어야 한다. 대입 줄을 늘리거나 지우면 그 이름을 다루는 조합의 사본 준비가 실패해 그 조합의 사례가
#   FAIL이다(fail_case) — 표식 줄이면 모든 조합이라 AK 사례 전부, 기록값 줄이면 그 기록값을 바꾸는 사례(AK_CHART_PINS → ak-chart-pin ·
#   AK_CHART_SECRET_KEYS → ak-chart-keys-nover)와 원본 값 사본 사례 ak-copy-same. `+=` 줄은 사본이 바꾸지 못한다 — 둘 다 쓰지 않는다.
AK_INGRESS_PHASE='g2'
AK_BOOTSTRAP_PHASE='none'
AK_CHART_PINS='2026.8.7=6308b057c0c9a3e1b57d38eb42825bb2ce667c4e4d4caf3ee880f6ca0ecc97bf 2026.11.0=7717d892931d6fa94026e5b175efdfed37c502a5edacd9854d503eb0326ef360'
AK_CHART_SECRET_KEYS='2026.8.7=AUTHENTIK_EMAIL__PORT,AUTHENTIK_EMAIL__TIMEOUT,AUTHENTIK_EMAIL__USE_SSL,AUTHENTIK_EMAIL__USE_TLS,AUTHENTIK_ENABLED,AUTHENTIK_ERROR_REPORTING__ENABLED,AUTHENTIK_ERROR_REPORTING__ENVIRONMENT,AUTHENTIK_ERROR_REPORTING__SEND_PII,AUTHENTIK_EVENTS__CONTEXT_PROCESSORS__ASN,AUTHENTIK_EVENTS__CONTEXT_PROCESSORS__GEOIP,AUTHENTIK_LOG_LEVEL,AUTHENTIK_OUTPOSTS__CONTAINER_IMAGE_BASE,AUTHENTIK_POSTGRESQL__HOST,AUTHENTIK_POSTGRESQL__NAME,AUTHENTIK_POSTGRESQL__PORT,AUTHENTIK_POSTGRESQL__USER,AUTHENTIK_WEB__PATH 2026.11.0=AUTHENTIK_EMAIL__PORT,AUTHENTIK_EMAIL__TIMEOUT,AUTHENTIK_EMAIL__USE_SSL,AUTHENTIK_EMAIL__USE_TLS,AUTHENTIK_ENABLED,AUTHENTIK_ERROR_REPORTING__ENABLED,AUTHENTIK_ERROR_REPORTING__ENVIRONMENT,AUTHENTIK_ERROR_REPORTING__SEND_PII,AUTHENTIK_EVENTS__CONTEXT_PROCESSORS__ASN,AUTHENTIK_EVENTS__CONTEXT_PROCESSORS__GEOIP,AUTHENTIK_LOG_LEVEL,AUTHENTIK_OUTPOSTS__CONTAINER_IMAGE_BASE,AUTHENTIK_POSTGRESQL__HOST,AUTHENTIK_POSTGRESQL__NAME,AUTHENTIK_POSTGRESQL__PORT,AUTHENTIK_POSTGRESQL__USER,AUTHENTIK_WEB__PATH'
# 셋째 기록값(계약 밖 · 15.5): AK_IMAGE_PINS = <판>=<이미지 digest>(멀티아치 인덱스 — L7 attestation과 같은 digest). 표식 사본 장치는 이 줄을 건드리지 않지만
#   판 올림 규칙은 위 둘과 같다(같은 대입 문자열 안에 공백으로 새 판 행 · 옛 판 행은 남긴다 · 둘째 대입 줄 · `+=` 금지 — 뒤 대입이 앞 행을 지운다).
AK_IMAGE_PINS='2026.8.7=sha256:1675a017c46ba7f4f15333aeafeeb64538c581673bcbcd36af872cdf7de4e7f7 2026.11.0=sha256:2621c13c611ef730d1c8bbc807bd4d7e2e786738347352f1c9cc05dcbd005398'

# 검사 16 FGA. 계약 §validate.yml 4 ⓪–⑮의 코드 사본(설계 D5-2).
# 마지막 기록값 세 표는 차트/이미지 판 올림 때 새 행을 추가한다(D5-3).
FGA_DIR='platform/openfga'
FGA_RELEASE_NS='identity'
FGA_DEPLOYS='openfga openfga-operator'
FGA_CONTAINERS='openfga=openfga openfga-operator=operator'
FGA_ARGS='openfga=run openfga-operator=--leader-elect,--watch-namespace=identity,--metrics-bind-address=0,--backoff-limit=3,--active-deadline-seconds=0,--ttl-seconds-after-finished=300'
FGA_CPORTS='openfga|grpc|8081 openfga|http|8080 openfga|profiler|3001 openfga|playground|3000 openfga-operator|healthz|8081'
FGA_PROBES='openfga|readinessProbe|grpc|8081 openfga|livenessProbe|grpc|8081 openfga-operator|livenessProbe|httpGet|/healthz|healthz openfga-operator|readinessProbe|httpGet|/readyz|healthz'
FGA_SERVICE='openfga'
FGA_SVC_PORTS='grpc:8081:grpc http:8080:http'
FGA_SVC_SELECTOR='app.kubernetes.io/name=openfga app.kubernetes.io/instance=openfga'
FGA_SA='openfga=false openfga-operator=-'                      # <이름>=<automountServiceAccountToken: false | - = 키 없음>
FGA_ROLE='openfga-operator'
FGA_ROLE_RULES='apps|deployments|get,list,watch|- apps|deployments/status|patch|openfga batch|jobs|create,get,list,watch|- batch|jobs|delete,patch|openfga-migrate |configmaps|create,get,list,watch|- |configmaps|update|openfga-migration-status coordination.k8s.io|leases|create|- coordination.k8s.io|leases|get,update|openfga-operator-leader |events|create,patch|-'   # <group>|<resource>|<verbs 정렬>|<resourceNames 정렬 · - = 키 없음> — r0 고침 〔VB-3〕(C-27)
FGA_RB_SUBJECT='ServiceAccount|openfga-operator|identity'
FGA_ENV='OPENFGA_DATASTORE_ENGINE=postgres OPENFGA_DATASTORE_URI=@ OPENFGA_DATASTORE_MAX_OPEN_CONNS=10 OPENFGA_DATASTORE_MAX_IDLE_CONNS=5 OPENFGA_DATASTORE_METRICS_ENABLED=false OPENFGA_GRPC_ADDR=0.0.0.0:8081 OPENFGA_HTTP_ENABLED=true OPENFGA_HTTP_ADDR=0.0.0.0:8080 OPENFGA_HTTP_CORS_ALLOWED_ORIGINS=* OPENFGA_HTTP_CORS_ALLOWED_HEADERS=* OPENFGA_AUTHN_METHOD=preshared OPENFGA_AUTHN_PRESHARED_KEYS=@ OPENFGA_PLAYGROUND_ENABLED=false OPENFGA_PLAYGROUND_PORT=3000 OPENFGA_LOG_FORMAT=json OPENFGA_LOG_LEVEL=info OPENFGA_LOG_TIMESTAMP_FORMAT=Unix OPENFGA_CHECK_QUERY_CACHE_ENABLED=true OPENFGA_REQUEST_DURATION_DATASTORE_QUERY_COUNT_BUCKETS=50,200 OPENFGA_METRICS_ENABLED=false OPENFGA_METRICS_ADDR=0.0.0.0:2112'   # @ = valueFrom(아래 짝)
FGA_ENV_REFS='OPENFGA_DATASTORE_URI=openfga-datastore/uri OPENFGA_AUTHN_PRESHARED_KEYS=openfga-preshared/keys'
FGA_OP_ENV='POD_NAMESPACE=fieldRef:metadata.namespace'
FGA_ES_DATA='openfga-datastore|openfga-datastore|uri|platform/db/openfga/owner|url openfga-preshared|openfga-preshared|keys|platform/openfga/preshared|key'
FGA_NODE_SELECTOR='role=platform'
FGA_DEPLOY_ANNOT='argocd.argoproj.io/sync-wave=1 reloader.stakater.com/auto=true openfga.dev/migration-enabled=true openfga.dev/container-name=openfga openfga.dev/migration-trigger=~^[0-9a-f]{16}$'
FGA_POD_ANNOT='prometheus.io/scrape prometheus.io/path prometheus.io/port'
FGA_OBJECTS='/ServiceAccount/identity/openfga /ServiceAccount/identity/openfga-operator rbac.authorization.k8s.io/Role/identity/openfga-operator rbac.authorization.k8s.io/RoleBinding/identity/openfga-operator /Service/-|identity/openfga apps/Deployment/-|identity/openfga apps/Deployment/identity/openfga-operator external-secrets.io/ExternalSecret/identity/openfga-datastore external-secrets.io/ExternalSecret/identity/openfga-preshared'
FGA_REPLICAS=1
FGA_RESOURCES='openfga|requests|cpu=50m,memory=128Mi openfga|limits|memory=256Mi openfga-operator|requests|cpu=10m,memory=64Mi openfga-operator|limits|memory=128Mi'
FGA_MOUNTS='openfga|vol|pg-ca|secret|pg-main-ca openfga|mnt|pg-ca|/etc/pg|ro'
FGA_IMAGE_REPO='openfga/openfga'
FGA_OP_IMAGE_REPO='ghcr.io/openfga/openfga-operator'
export FGA_CHART_NAME='openfga'
FGA_KV_PATH='platform/openfga'
FGA_KV_OWNER='platform/db/openfga/owner'
FGA_KV_OWNER_DIRS='platform/cnpg-databases platform/openfga'
FGA_KV_ENV_PREFIXES='dev/openfga prod/openfga'
FGA_KV_ENV_DIRS='apps/*/base apps/*/overlays/* platform/policies/tests'   # r0 고침 〔VA-1〕 — apps/identity-admin/base ES가 dev/openfga/* 를 읽는다 · 펼침은 read -r -a(〔VA-12〕)
FGA_NP_NAME='allow-kube-api'
FGA_NP_SELECTOR='app.kubernetes.io/name=openfga-operator app.kubernetes.io/instance=openfga'
FGA_NP_SPEC_KEYS='egress podSelector policyTypes'                 # r0 고침 〔VB-1〕 — ingress 키 0
FGA_NP_POLICYTYPES='Egress'
FGA_NP_RULE_KEYS='ports to'
FGA_NP_PORTS='TCP/6443'                                           # endPort 0 · cidr = 기존 상수 NODE_A_PRIVATE_CIDR(새 값 0)
FGA_SPEC_KEYS='replicas selector template'                        # r0 고침 〔VB-12〕 — Deployment spec
FGA_POD_KEYS='openfga=automountServiceAccountToken,containers,nodeSelector,securityContext,serviceAccountName,volumes openfga-operator=containers,nodeSelector,securityContext,serviceAccountName'
FGA_CONTAINER_KEYS='openfga=args,env,image,imagePullPolicy,livenessProbe,name,ports,readinessProbe,resources,securityContext,volumeMounts operator=args,env,image,imagePullPolicy,livenessProbe,name,ports,readinessProbe,resources,securityContext'
FGA_XR_OP_SA='identity/openfga-operator'                          # r0 고침 〔VB-2〕 — ⑮
FGA_XR_ES_TARGETS='openfga-datastore openfga-preshared'
FGA_XR_SELECT_LABELS='app.kubernetes.io/part-of=openfga app.kubernetes.io/component=authorization-controller'
FGA_XR_ANNOT_PREFIX='openfga.dev/'
FGA_CURL_MAX_TIME=60
FGA_INDEX_MAX_BYTES=1048576
FGA_TGZ_MAX_BYTES=1048576
FGA_CHART_PINS='0.4.3=8399df1a6d1b2df3f41bfc9d6938b50a39a3798fec892a8bb93278f05dd1906b'
FGA_IMAGE_PINS='v1.23.0=sha256:2a1b4ef95f2f27e6d420f11cf14390b4f537e699de8d18b6a07d8b355e11cf02'
FGA_OP_IMAGE_PINS='0.1.0=sha256:bb0c5c12c9c70e1c030d7830a492f5dc13d44f6042340b397c7ea589c5b4fd78'

# 검사 17 MON(T098) — 계약 §validate.yml 4 「(T098 보정 2026-12-14) platform/monitoring 렌더(검사 17 MON)」 ⓪–⑬의 코드 사본(값은 계약 줄 · 렌더 실측 2026-12-14 그대로 —
#   k8s-monitoring 4.5.0). 계약이 정본이고 이 블록이 유일한 코드 사본이다(README · 주석의 목록은 설명이지 대조 기준이 아니다). 값을 바꿀 때는 계약 줄을 먼저 고친다.
#   판 올림 기록값 셋(아래 MON_CHART_PINS · MON_ALLOY_TAGS · MON_IMAGE_PINS — 계약 밖 · 「차트 올림은 계약 변경이 아니다」)만 계약 변경 없이 바꾼다: 판 올림 PR은 같은 대입
#   문자열 안에 공백으로 새 판 행을 더하고 옛 판 행은 남긴다(둘째 대입 줄 · `+=` 금지 — 자기검사의 사본 장치가 `^<이름>=` 줄 하나를 찾아 바꾼다). 이미지 기록값의 판 =
#   렌더 ConfigMap k8s-monitoring-release-info의 grafana_kubernetes_monitoring_build_info{version}(차트 판)이다 — 행 키 <차트 판>/<컨테이너 이름 | alloy | config-reloader>.
#   (T098 보정 2026-12-15 — 리뷰 r1) 넷째 기록값 MON_CR_SPECS(⑫ — CR spec 판별 기록값)는 줄마다 행 하나인 여러 줄 문자열이다(값에 공백이 들 수 있다 — 자기검사
#   mon-crspec-norow의 사본 장치는 `^<판>/<CR 이름>=` 줄을 찾는다). 판 올림 · values 변경 PR이 행을 고치거나 더한다.
MON_DIR='platform/monitoring'
MON_NS='monitoring'                                              # ⑫ — namespaced 객체의 metadata.namespace
export MON_CHART_NAME='k8s-monitoring'                           # ⓪ helmCharts[].name(17.0 tgz · values — yq strenv로 읽는다)
MON_ALLOY_METRICS='k8s-monitoring-alloy-metrics'                 # ⓪ — kind Alloy(group MON_ALLOY_GROUP) · 렌더에 이름마다 정확히 하나 · ConfigMap(Alloy 설정)도 같은 이름
MON_ALLOY_LOGS='k8s-monitoring-alloy-logs'
MON_ALLOY_GROUP='collectors.grafana.com'
export MON_RELEASE_INFO='k8s-monitoring-release-info'           # ⓪ ⑪ — ConfigMap(키 MON_RI_KEY)
export MON_RI_KEY='self-reporting-metric.prom'
MON_SECRET='grafana-cloud-credentials'                           # ② — 목적지 셋의 Secret(ns MON_NS) · ES target 이름
MON_DESTS='prometheus|prometheus|metrics_username|metrics_url loki|loki|logs_username|logs_url otlp|otlp|traces_username|traces_url'   # ② — <목적지>|<type>|<usernameKey>|<urlFrom 키>
MON_PASSWORD_KEY='token'                                         # ② — auth.passwordKey(셋 공통)
MON_SECRET_KEYS='logs_url logs_username metrics_url metrics_username token traces_url traces_username'   # ② — data-model §8 kv platform/grafana-cloud 키 7(정렬)
MON_KV_KEY='platform/grafana-cloud'                              # ② — ES remoteRef.key
MON_ES_STORE='vault-platform'                                    # ② — ES secretStoreRef(ClusterSecretStore)
MON_ES_DIRS='secrets/monitoring platform/secrets'               # ② 뒤쪽 — target이 MON_SECRET인 ExternalSecret이 나와도 되는 렌더(원본 · 배달자)
MON_ES_OWNER_DIR='platform/secrets'                             # ② 뒤쪽 — 저장소 루트에서 이 렌더에 정확히 하나(배달자 — 검사 7.3)
MON_AA_NS='["jt-dev","jt-prod"]'                                 # ③ — values annotationAutodiscovery.namespaces(정렬 · to_json)
MON_BTF_SCRAPES='cadvisor kubelet kubelet_resources'             # ③ — 비지 않은 bearer_token_file을 가진 prometheus.scrape 라벨(alloy-metrics 설정 — 정확히 이 셋)
MON_CLUSTERROLES='k8s-monitoring-alloy k8s-monitoring-kube-state-metrics'   # ④ — 렌더 ClusterRole 정확히
MON_KSM='k8s-monitoring-kube-state-metrics'                     # ④ ⑦ — Deployment · 컨테이너 kube-state-metrics의 --resources
MON_KSM_RESOURCES='cronjobs,daemonsets,deployments,jobs,namespaces,nodes,persistentvolumeclaims,persistentvolumes,pods,replicasets,resourcequotas,statefulsets'   # ④ (정렬)
MON_OPERATOR='k8s-monitoring-alloy-operator'                    # ④ ⑦ — Deployment(env WATCH_NAMESPACE = MON_NS) · SA
# ④ — 규칙을 정확히 맞추는 역할(<kind>/<이름>=<apiGroups>|<resources>|<verbs>|<resourceNames> — 목록은 LC_ALL=C 정렬 · 쉼표 · core group "" = core).
#   역할마다 규칙 다중 집합이 정확히 이 행들이다(그 밖의 키 — nonResourceURLs 등 — 0). (T098 보정 2026-12-15 — 리뷰 r1) 렌더의 모든 Role · ClusterRole이 여기
#   행을 가진다(기록 없는 역할 = FAIL) — KSM ClusterRole 열둘(차트 kube-state-metrics 8.4.0 · --resources 열둘 렌더 실측) · operator Role 다섯(rbac-operator.yaml).
MON_RBAC_RULES='
ClusterRole/k8s-monitoring-alloy=core,discovery.k8s.io|endpoints,endpointslices,namespaces,nodes,pods,services|get,list,watch|
ClusterRole/k8s-monitoring-alloy=apps|replicasets|get,list,watch|
ClusterRole/k8s-monitoring-alloy=core|nodes/metrics|get|
ClusterRole/k8s-monitoring-kube-state-metrics=batch|cronjobs|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=apps|daemonsets|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=apps|deployments|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=batch|jobs|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=core|namespaces|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=core|nodes|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=core|persistentvolumeclaims|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=core|persistentvolumes|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=core|pods|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=apps|replicasets|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=core|resourcequotas|list,watch|
ClusterRole/k8s-monitoring-kube-state-metrics=apps|statefulsets|list,watch|
Role/k8s-monitoring-alloy-operator=collectors.grafana.com|alloys,alloys/finalizers,alloys/status|create,delete,get,list,patch,update,watch|
Role/k8s-monitoring-alloy-operator=core|secrets,serviceaccounts,services|create,delete,get,list,patch,update,watch|
Role/k8s-monitoring-alloy-operator=apps|daemonsets,statefulsets|create,delete,get,list,patch,update,watch|
Role/k8s-monitoring-alloy-operator=coordination.k8s.io|leases|create,delete,get,list,patch,update,watch|
Role/k8s-monitoring-alloy-operator=core|events|create,patch|
Role/k8s-monitoring-alloy-credentials=core|secrets|get|grafana-cloud-credentials
'
# ④ (r1) — 렌더의 어느 Role · ClusterRole도 갖지 않는 동사 · 리소스 · apiGroup(규칙마다 · 기록과 별도로 본다 — 기록 행이 틀려도 막는다)
MON_RBAC_FORBID_VERBS='impersonate bind escalate *'
MON_RBAC_FORBID_RES='nodes/proxy pods/exec pods/attach pods/portforward serviceaccounts/token *'
# ④ — 렌더의 바인딩 전부(정확히 이 넷): <kind>/<이름> <roleRef kind>/<roleRef 이름> <주체 — <kind>:<ns>/<이름>을 정렬해 쉼표>
MON_BINDINGS='
ClusterRoleBinding/k8s-monitoring-kube-state-metrics ClusterRole/k8s-monitoring-kube-state-metrics ServiceAccount:monitoring/k8s-monitoring-kube-state-metrics
ClusterRoleBinding/k8s-monitoring-alloy ClusterRole/k8s-monitoring-alloy ServiceAccount:monitoring/k8s-monitoring-alloy-logs,ServiceAccount:monitoring/k8s-monitoring-alloy-metrics
RoleBinding/k8s-monitoring-alloy-operator Role/k8s-monitoring-alloy-operator ServiceAccount:monitoring/k8s-monitoring-alloy-operator
RoleBinding/k8s-monitoring-alloy-credentials Role/k8s-monitoring-alloy-credentials ServiceAccount:monitoring/k8s-monitoring-alloy-logs,ServiceAccount:monitoring/k8s-monitoring-alloy-metrics
'
# ④ (r1) — 렌더 파드 템플릿의 serviceAccountName(<kind>/<이름>=<SA> — 정확히 이 셋 · serviceAccount 키 없음)
MON_POD_SAS='Deployment/k8s-monitoring-alloy-operator=k8s-monitoring-alloy-operator Deployment/k8s-monitoring-kube-state-metrics=k8s-monitoring-kube-state-metrics DaemonSet/k8s-monitoring-node-exporter=k8s-monitoring-node-exporter'
MON_ALLOY_SAS='k8s-monitoring-alloy-logs k8s-monitoring-alloy-metrics'   # ④ ⑬ — 두 Alloy SA(ns MON_NS)
MON_SCOPE_SAS='k8s-monitoring-alloy-logs k8s-monitoring-alloy-metrics k8s-monitoring-alloy-operator'   # ⑬ (r1) — 주체로 가진 바인딩이 이 렌더에만 있어야 하는 SA(ns MON_NS)
MON_SCOPE_RBAC='Role/k8s-monitoring-alloy-credentials RoleBinding/k8s-monitoring-alloy-credentials ClusterRole/k8s-monitoring-alloy ClusterRoleBinding/k8s-monitoring-alloy Role/k8s-monitoring-alloy-operator RoleBinding/k8s-monitoring-alloy-operator'   # ⑬ — 정적 RBAC 이름
MON_NE='k8s-monitoring-node-exporter'                           # ⑤ ⑥ ⑦ — DaemonSet · 컨테이너 node-exporter
MON_NE_HOSTPATHS='/>/host/root /proc>/host/proc /sys>/host/sys /var/lib/node_exporter/textfile_collector>/var/lib/node_exporter/textfile_collector'   # ⑤ — <hostPath>><mountPath>(모두 readOnly true)
MON_NE_PROPAGATION='/host/root=HostToContainer'                  # ⑤ — mountPropagation을 가진 마운트는 정확히 이것(Bidirectional 0)
MON_NE_RUNASUSER='65534'                                         # ⑥
MON_LOGS_MOUNTS='{"dockercontainers":false,"varlog":true}'      # ⑤ — alloy-logs spec.alloy.mounts(yq sort_keys(..) | to_json(0))
MON_METRICS_MOUNTS='{"extra":[{"mountPath":"/etc/release-info","name":"release-info","readOnly":true}]}'   # ⑤ — alloy-metrics spec.alloy.mounts
MON_METRICS_VOLUMES='[{"configMap":{"name":"k8s-monitoring-release-info"},"name":"release-info"}]'   # ⑤ — alloy-metrics spec.controller.volumes.extra
MON_ALLOY_SC='{"allowPrivilegeEscalation":false,"capabilities":{"add":["NET_BIND_SERVICE"],"drop":["ALL"]},"seccompProfile":{"type":"RuntimeDefault"}}'   # ⑥ — 두 CR spec.alloy.securityContext
MON_PRESETS_METRICS='["small","statefulset","singleton"]'       # ⑦ values(순서 그대로 — preset 병합은 앞이 이긴다)
MON_PRESETS_LOGS='["small","filesystem-log-reader","daemonset"]'
MON_NSEL_METRICS='kubernetes.io/os=linux role=platform'         # ⑦ — 정확히 이 키 · 값(alloy-metrics CR spec.controller.nodeSelector)
MON_NSEL_LINUX='kubernetes.io/os=linux'                          # ⑦ — alloy-logs CR · DaemonSet node-exporter
MON_NSEL_DATA='kubernetes.io/os=linux role=data'                 # ⑦ — Deployment operator · KSM
MON_DEPLOYS='k8s-monitoring-alloy-operator k8s-monitoring-kube-state-metrics'   # ⑦ — replicas 1 · nodeSelector MON_NSEL_DATA
MON_PORTS_METRICS='otlp-grpc:4317:4317:TCP:grpc otlp-http:4318:4318:TCP:http'   # ⑧ — alloy-metrics CR spec.alloy.extraPorts <이름>:<port>:<targetPort>:<protocol>:<appProtocol>(정렬)
MON_PORT_KEYS='appProtocol,name,port,protocol,targetPort'          # ⑧ (r1) — extraPorts 항목 키(정렬 · 정확히 — hostPort · nodePort 없음)
# ⑧ (r1) — 렌더 Service spec 정확히(<이름>=<spec | sort_keys(..) | to_json(0)> · 한 줄 하나 — 계약 ⑧ 문장의 글자 사본)
MON_SVC_SPECS='
k8s-monitoring-alloy-operator={"ports":[{"name":"http","port":8081,"protocol":"TCP","targetPort":"http"},{"name":"metrics","port":8082,"protocol":"TCP","targetPort":"metrics"}],"selector":{"app.kubernetes.io/instance":"k8s-monitoring","app.kubernetes.io/name":"alloy-operator"},"type":"ClusterIP"}
k8s-monitoring-kube-state-metrics={"ports":[{"name":"http","port":8080,"protocol":"TCP","targetPort":"http"}],"selector":{"app.kubernetes.io/instance":"k8s-monitoring","app.kubernetes.io/name":"kube-state-metrics"},"type":"ClusterIP"}
k8s-monitoring-node-exporter={"ports":[{"name":"metrics","port":9100,"protocol":"TCP","targetPort":9100}],"selector":{"app.kubernetes.io/instance":"k8s-monitoring","app.kubernetes.io/name":"node-exporter"},"type":"ClusterIP"}
'
# ② (r1) — 렌더 ConfigMap data 키(<이름>=<키,…> 정렬 · 정확히 — binaryData 없음)
MON_CM_KEYS='k8s-monitoring-alloy-metrics=config.alloy k8s-monitoring-alloy-logs=config.alloy k8s-monitoring-release-info=cluster,self-reporting-metric.prom'
# ⑫ (r1) — CR spec 키 집합(계약 — 판별 기록값 MON_CR_SPECS와 별도로 본다: <CR 이름> <자리>=<키,…> 정렬)과 고정 값(<CR 이름> <자리>=<to_json(0) 글자>)
MON_CR_KEYS='
k8s-monitoring-alloy-metrics spec=alloy,configReloader,controller,crds,image,nameOverride,rbac
k8s-monitoring-alloy-metrics spec.alloy=configMap,enableReporting,extraPorts,mounts,resources,securityContext
k8s-monitoring-alloy-metrics spec.controller=nodeSelector,podAnnotations,replicas,type,volumes
k8s-monitoring-alloy-metrics spec.configReloader=image
k8s-monitoring-alloy-logs spec=alloy,configReloader,controller,crds,image,nameOverride,rbac
k8s-monitoring-alloy-logs spec.alloy=configMap,enableReporting,mounts,resources,securityContext
k8s-monitoring-alloy-logs spec.controller=nodeSelector,podAnnotations,tolerations,type
k8s-monitoring-alloy-logs spec.configReloader=image
'
MON_CR_FIXED='
k8s-monitoring-alloy-metrics spec.alloy.configMap={"create":false}
k8s-monitoring-alloy-metrics spec.crds={"create":false}
k8s-monitoring-alloy-metrics spec.nameOverride="alloy-metrics"
k8s-monitoring-alloy-logs spec.alloy.configMap={"create":false}
k8s-monitoring-alloy-logs spec.crds={"create":false}
k8s-monitoring-alloy-logs spec.nameOverride="alloy-logs"
'
# ② ③ ⑪ (r1) — Alloy 설정(River) 판정 표(계약 ② ③ ⑪ 문장의 사본 · 행 = <ConfigMap 이름> <값> — 값의 <블록 이름> "<라벨>"은 스캐너 B 행 글자 그대로)
#   내보내기 · 원격 컴포넌트 = 이름이 MON_CFG_SENDER_RE에 맞는 블록(어느 깊이든) — 설정마다 다중 집합이 정확히 이 행들
MON_CFG_SENDER_RE='^(prometheus\.remote_write|loki\.write|pyroscope\.write|otelcol\.exporter\..+|otelcol\.auth\..+|remote\..+|import\..+)$'
MON_CFG_SENDERS='
k8s-monitoring-alloy-metrics otelcol.exporter.otlphttp "otlp"
k8s-monitoring-alloy-metrics otelcol.auth.basic "otlp"
k8s-monitoring-alloy-metrics remote.kubernetes.secret "otlp"
k8s-monitoring-alloy-metrics otelcol.exporter.prometheus "prometheus"
k8s-monitoring-alloy-metrics prometheus.remote_write "prometheus"
k8s-monitoring-alloy-metrics remote.kubernetes.secret "prometheus"
k8s-monitoring-alloy-logs otelcol.exporter.loki "loki"
k8s-monitoring-alloy-logs loki.write "loki"
k8s-monitoring-alloy-logs remote.kubernetes.secret "loki"
'
#   그 컴포넌트 안에서 이름이 url · endpoint로 끝나는 속성(<컴포넌트>><그 아래 블록 경로>><속성>=<값> — 다중 집합 정확히)
#   (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ② 「r2」 · ⑭ ⓒ) 내보내기 밖(어느 컴포넌트든)의 그런 속성도 이 표에 있다 — 행 = <뿌리부터 경로(mon_bpath)>><속성>=<값>
#   (수신기 두 endpoint뿐 — discovery.http › url · proxy_url 같은 그 밖의 주소 속성은 「더 있음」)
#   (T098 보정 2026-12-15 — 리뷰 r3 · 계약 ② 「r3」) 이름 꼴은 MON_CFG_ADDR_RE(url · endpoint · address · addr · host · server — 복수형 포함)다 — 이 렌더에는 url ·
#   endpoint뿐이라 행은 그대로 다섯(2026-12-15 렌더 실측) · 디텍터 › address · api_server 같은 새 주소 꼴 속성은 「더 있음」
MON_CFG_URLS='
k8s-monitoring-alloy-metrics prometheus.remote_write "prometheus">endpoint>url=convert.nonsensitive(remote.kubernetes.secret.prometheus.data["metrics_url"])
k8s-monitoring-alloy-metrics otelcol.exporter.otlphttp "otlp">client>endpoint=convert.nonsensitive(remote.kubernetes.secret.otlp.data["traces_url"])
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.receiver.otlp "receiver">grpc>endpoint="0.0.0.0:4317"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.receiver.otlp "receiver">http>endpoint="0.0.0.0:4318"
k8s-monitoring-alloy-logs loki.write "loki">endpoint>url=convert.nonsensitive(remote.kubernetes.secret.loki.data["logs_url"])
'
#   속성 headers(어느 블록이든 — 컴포넌트 밖이면 <컴포넌트> = -) — 다중 집합 정확히(여러 줄 값 = 줄마다 앞뒤 공백을 걷어 공백 하나로 이은 글자)
MON_CFG_HEADERS='
k8s-monitoring-alloy-metrics prometheus.remote_write "prometheus">endpoint>headers={ "X-Scope-OrgID" = convert.nonsensitive(remote.kubernetes.secret.prometheus.data["tenantId"]), }
k8s-monitoring-alloy-metrics otelcol.exporter.otlphttp "otlp">client>headers={ "X-Scope-OrgID" = convert.nonsensitive(remote.kubernetes.secret.otlp.data["tenantId"]), }
'
#   속성 값의 remote.kubernetes.secret.<목적지> 참조가 있어도 되는 컴포넌트(<컴포넌트>=<목적지>) — 그 밖(컴포넌트 밖 포함) 0
MON_CFG_SECREF='
prometheus.remote_write "prometheus"=prometheus
loki.write "loki"=loki
otelcol.exporter.otlphttp "otlp"=otlp
otelcol.auth.basic "otlp"=otlp
'
MON_CFG_FORBID_ATTRS='bearer_token http_headers proxy_connect_header'   # ③ — 어느 블록이든 0
MON_CFG_FORBID_BLOCKS='authorization oauth2 local.file'                 # ③ — 어느 깊이든 0
MON_CFG_FILE_ATTRS='bearer_token_file ca_file'                          # ③ — 이름이 _file로 끝나는 속성은 이것뿐
MON_KUBELET_TOKEN='"/var/run/secrets/kubernetes.io/serviceaccount/token"'   # ③ — kubelet 계열 셋의 bearer_token_file 값(글자)
MON_KUBELET_CA='"/var/run/secrets/kubernetes.io/serviceaccount/ca.crt"'     # ③ — 그 셋의 tls_config ca_file 값(글자)
MON_PLATFORM_SCRAPE='"platform"'                                        # ③ — honor_labels = true를 정확히 한 번 가진 prometheus.scrape(alloy-metrics · 뿌리 블록)
MON_OTLP_OUTPUT='traces'                                                # ⑪ — otelcol.receiver.otlp › output의 속성(정확히)
# ⑭ (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ⑭ 「r2」 Alloy 설정 겹 방어 · 검사 17.14 MON-cfg) — 층마다 따로 판정한다(한 층이 빠져도 나머지가 제 몫을 잡는다).
#   ⓐ 고정 = MON_CFG_SHA(아래 판 올림 기록값 절) · ⓑ 컴포넌트 = MON_CFG_KINDS(계약 사본 — 이름) + MON_CFG_COMPONENTS(기록 — 경로 · 라벨) · ⓒ 참조 정규화 = 스캐너
#   (MON_AWK_SCAN — 점 옆 공백 판독 실패) + ②의 자격 참조 · 주소 대조를 모든 컴포넌트에(mon_c17_2_cfg) · ⓓ 대상 재작성 = MON_CFG_RULES + 토큰 대상 출처
#   (MON_CFG_TOKEN_CHAIN · MON_CFG_TOKEN_SRC · MON_CFG_TOKEN_ATTRS) + MON_CFG_FORBID_TRANSPORT · ⓔ 파일 읽기 = MON_CFG_FILE_KINDS_RE(계약 사본) + MON_CFG_FILES ·
#   MON_CFG_PATH_RULES(기록) + SA 토큰 경로 해독 · 글롭 판정(MON_AWK_SAPATH · MON_SA_TOKEN_PATHS).
#   (r3) + ⓓ kubelet 계열 셋 scheme · tls_config 값(MON_CFG_TOKEN_TLS) · resourcedetection 내용 전부(MON_CFG_RESDET_KINDS_RE · MON_CFG_RESDET) · ② 주소 이름 꼴(MON_CFG_ADDR_RE).
#   기록 행(MON_CFG_COMPONENTS · _RULES · _TOKEN_SRC · _FILES · _PATH_RULES · r3 _TOKEN_TLS · _RESDET)은 계약 밖 코드 기록이다 — 설정을 바꾸는 PR이 같은 PR에서 고친다(FAIL 줄의 「더 있음 · 빠짐」이
#   행 글자다 · 고치는 절차 = platform/monitoring/README.md). 행 = <ConfigMap 이름> <값>(한 줄 하나 · 값에 작은따옴표를 둘 수 없다 — 그런 값은 ⓐ 고정만 받는다).
#   경로 = 뿌리부터 <블록 이름>[ "<라벨>"]을 >로(mon_bpath) · rule 행 = <부모 경로>>rule#<그 부모 안 rule 순번>{<속성 이름=값 — LC_ALL=C 정렬 · 「 · 」로>}(값 = 스캐너 A 행 글자).
#   ⓑ 이름(종류) — 설정마다 쉼표 목록(정렬 · 계약 ⑭ ⓑ의 사본). 컴포넌트 자리 = 부모가 뿌리 · declare인 블록 + 라벨을 가진 블록(어느 깊이든)
MON_CFG_KINDS='
k8s-monitoring-alloy-metrics annotation_autodiscovery,application_observability,argument,cluster_metrics,declare,discovery.kubernetes,discovery.relabel,linux_host_metrics,otelcol.auth.basic,otelcol.exporter.otlphttp,otelcol.exporter.prometheus,otelcol.processor.attributes,otelcol.processor.batch,otelcol.processor.k8sattributes,otelcol.processor.resourcedetection,otelcol.processor.transform,otelcol.receiver.otlp,prometheus.exporter.unix,prometheus.relabel,prometheus.remote_write,prometheus.scrape,remote.kubernetes.secret
k8s-monitoring-alloy-logs argument,declare,discovery.kubernetes,discovery.relabel,local.file_match,loki.process,loki.source.file,loki.write,otelcol.exporter.loki,pod_logs_via_loki,remote.kubernetes.secret
'
#   ⓑ 기록 — 컴포넌트 자리 블록의 경로(다중 집합 정확히)
MON_CFG_COMPONENTS='
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">argument "metrics_destinations"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.kubernetes "pods"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_http"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_https"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">prometheus.scrape "annotation_autodiscovery_http"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">prometheus.scrape "annotation_autodiscovery_https"
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">prometheus.relabel "annotation_autodiscovery"
k8s-monitoring-alloy-metrics annotation_autodiscovery "feature"
k8s-monitoring-alloy-metrics declare "application_observability"
k8s-monitoring-alloy-metrics declare "application_observability">argument "metrics_destinations"
k8s-monitoring-alloy-metrics declare "application_observability">argument "logs_destinations"
k8s-monitoring-alloy-metrics declare "application_observability">argument "traces_destinations"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.receiver.otlp "receiver"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.k8sattributes "default"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.transform "default"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.batch "default"
k8s-monitoring-alloy-metrics application_observability "feature"
k8s-monitoring-alloy-metrics declare "cluster_metrics"
k8s-monitoring-alloy-metrics declare "cluster_metrics">argument "metrics_destinations"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.kubernetes "nodes"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "nodes"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.relabel "kubelet"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet_resources"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.relabel "kubelet_resources"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "cadvisor"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.relabel "cadvisor"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.kubernetes "kube_state_metrics"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kube_state_metrics"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kube_state_metrics"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.relabel "kube_state_metrics"
k8s-monitoring-alloy-metrics cluster_metrics "feature"
k8s-monitoring-alloy-metrics declare "linux_host_metrics"
k8s-monitoring-alloy-metrics declare "linux_host_metrics">argument "metrics_destinations"
k8s-monitoring-alloy-metrics declare "linux_host_metrics">discovery.kubernetes "node_exporter"
k8s-monitoring-alloy-metrics declare "linux_host_metrics">discovery.relabel "node_exporter"
k8s-monitoring-alloy-metrics declare "linux_host_metrics">prometheus.scrape "node_exporter"
k8s-monitoring-alloy-metrics declare "linux_host_metrics">prometheus.relabel "node_exporter"
k8s-monitoring-alloy-metrics linux_host_metrics "feature"
k8s-monitoring-alloy-metrics prometheus.exporter.unix "kubernetes_monitoring_telemetry"
k8s-monitoring-alloy-metrics discovery.relabel "kubernetes_monitoring_telemetry"
k8s-monitoring-alloy-metrics prometheus.scrape "kubernetes_monitoring_telemetry"
k8s-monitoring-alloy-metrics prometheus.relabel "kubernetes_monitoring_telemetry"
k8s-monitoring-alloy-metrics discovery.kubernetes "platform_pods"
k8s-monitoring-alloy-metrics discovery.relabel "platform_targets"
k8s-monitoring-alloy-metrics prometheus.scrape "platform"
k8s-monitoring-alloy-metrics prometheus.relabel "platform"
k8s-monitoring-alloy-metrics otelcol.processor.attributes "otlp"
k8s-monitoring-alloy-metrics otelcol.processor.transform "otlp"
k8s-monitoring-alloy-metrics otelcol.processor.batch "otlp"
k8s-monitoring-alloy-metrics otelcol.exporter.otlphttp "otlp"
k8s-monitoring-alloy-metrics otelcol.auth.basic "otlp"
k8s-monitoring-alloy-metrics remote.kubernetes.secret "otlp"
k8s-monitoring-alloy-metrics otelcol.exporter.prometheus "prometheus"
k8s-monitoring-alloy-metrics prometheus.remote_write "prometheus"
k8s-monitoring-alloy-metrics remote.kubernetes.secret "prometheus"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">argument "logs_destinations"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">discovery.kubernetes "pods"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">discovery.relabel "filtered_pods"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">local.file_match "pod_logs"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">loki.source.file "pod_logs"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">loki.process "pod_logs"
k8s-monitoring-alloy-logs pod_logs_via_loki "feature"
k8s-monitoring-alloy-logs otelcol.exporter.loki "loki"
k8s-monitoring-alloy-logs loki.write "loki"
k8s-monitoring-alloy-logs remote.kubernetes.secret "loki"
'
#   ⓓ 대상 재작성 rule — target_label이 __address__ · __scheme__ · __metrics_path__ · __param_* · __scrape_*이거나 글자 그대로의 이름 문자열("[A-Za-z0-9_]*")이 아니거나
#   action이 labelmap이거나 글자 그대로가 아닌 rule(어느 컴포넌트든 — 다중 집합 정확히)
MON_CFG_RULES='
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#15{regex="(.+)" · source_labels=["__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_path"] · target_label="__metrics_path__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#16{action="labelmap" · regex="__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_param_(.+)" · replacement="__param_$1"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#21{regex="(\\d+);(([A-Fa-f0-9]{1,4}::?){1,7}[A-Fa-f0-9]{1,4})" · replacement="[$2]:$1" · source_labels=["__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_portNumber", "__meta_kubernetes_pod_ip"] · target_label="__address__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#22{regex="(\\d+);((([0-9]+?)(\\.|$)){4})" · replacement="$2:$1" · source_labels=["__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_portNumber", "__meta_kubernetes_pod_ip"] · target_label="__address__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#23{regex="(.+)" · source_labels=["__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_scheme"] · target_label="__scheme__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#24{regex="(.+)" · source_labels=["__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_scrapeInterval"] · target_label="__scrape_interval__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#25{regex="" · replacement="60s" · source_labels=["__scrape_interval__"] · target_label="__scrape_interval__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#26{regex="(.+)" · source_labels=["__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_scrapeTimeout"] · target_label="__scrape_timeout__"}
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#27{regex="" · replacement="10s" · source_labels=["__scrape_timeout__"] · target_label="__scrape_timeout__"}
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet_resources">rule#1{replacement="/metrics/resource" · target_label="__metrics_path__"}
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "cadvisor">rule#1{replacement="/metrics/cadvisor" · target_label="__metrics_path__"}
k8s-monitoring-alloy-metrics discovery.relabel "platform_targets">rule#7{regex="vault" · replacement="/v1/sys/metrics" · source_labels=["__meta_kubernetes_namespace"] · target_label="__metrics_path__"}
k8s-monitoring-alloy-metrics discovery.relabel "platform_targets">rule#8{regex="vault" · replacement="prometheus" · source_labels=["__meta_kubernetes_namespace"] · target_label="__param_format"}
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">discovery.relabel "filtered_pods">rule#11{action="labelmap" · regex="__meta_kubernetes_pod_annotation_resource_opentelemetry_io_(.+)"}
'
#   ⓓ SA 토큰을 싣는 kubelet 계열 셋(③ MON_BTF_SCRAPES)과 그 대상 출처 — 컴포넌트 경로(정확히 하나씩) · 그 rule 밖 속성(스크레이프는 targets만 값으로 · 나머지 경로는
#   MON_CFG_TOKEN_ATTRS 집합으로 · discovery.*는 모든 속성 값) · 비지 않은 bearer_token_file은 이 셋 경로의 스크레이프에만
MON_CFG_TOKEN_CHAIN='
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.kubernetes "nodes"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "nodes"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet_resources"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "cadvisor"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor"
'
MON_CFG_TOKEN_SRC='
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.kubernetes "nodes">role="node"
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "nodes">targets=discovery.kubernetes.nodes.targets
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet">targets=discovery.relabel.nodes.output
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet">targets=discovery.relabel.kubelet.output
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "kubelet_resources">targets=discovery.relabel.nodes.output
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources">targets=discovery.relabel.kubelet_resources.output
k8s-monitoring-alloy-metrics declare "cluster_metrics">discovery.relabel "cadvisor">targets=discovery.relabel.nodes.output
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor">targets=discovery.relabel.cadvisor.output
'
MON_CFG_TOKEN_ATTRS='bearer_token_file clustering>enabled convert_classic_histograms_to_nhcb forward_to job_name scheme scrape_classic_histograms scrape_interval scrape_native_histograms scrape_protocols scrape_timeout targets tls_config>ca_file tls_config>insecure_skip_verify tls_config>server_name'   # ⓓ 셋 공통 속성 경로(rule 밖 · 정확히)
MON_CFG_FORBID_TRANSPORT='api_server proxy_url proxy_from_environment no_proxy'   # ⓓ — 어느 블록이든 0(대상 · 전송 경로를 바꾸는 속성)
#   ⓔ 파일 읽기 종류(계약 ⑭ ⓔ의 사본 — 이 렌더의 셋 + 알려진 파일 읽기 종류) · 그 컴포넌트(어느 깊이든)와 그 모든 속성 = 기록 · 경로 rule = 기록
MON_CFG_FILE_KINDS_RE='^(local\..+|loki\.source\.(file|journal|docker)|discovery\.(file|process)|import\.file|otelcol\.receiver\.filelog|otelcol\.storage\.file|prometheus\.exporter\.(unix|process|cadvisor)|pyroscope\..+|beyla\..+)$'
MON_CFG_FILES='
k8s-monitoring-alloy-metrics prometheus.exporter.unix "kubernetes_monitoring_telemetry"
k8s-monitoring-alloy-metrics prometheus.exporter.unix "kubernetes_monitoring_telemetry">set_collectors=["textfile"]
k8s-monitoring-alloy-metrics prometheus.exporter.unix "kubernetes_monitoring_telemetry">textfile>directory="/etc/release-info"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">local.file_match "pod_logs"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">loki.source.file "pod_logs"
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">local.file_match "pod_logs">path_targets=discovery.relabel.filtered_pods.output
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">loki.source.file "pod_logs">targets=local.file_match.pod_logs.targets
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">loki.source.file "pod_logs">tail_from_end=true
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">loki.source.file "pod_logs">forward_to=[loki.process.pod_logs.receiver]
'
#   ⓔ 경로 rule — target_label이 __path__ · __path_exclude__이거나 글자 그대로의 이름 문자열이 아니거나 action이 labelmap이거나 글자 그대로가 아닌 rule(다중 집합 정확히)
MON_CFG_PATH_RULES='
k8s-monitoring-alloy-metrics declare "annotation_autodiscovery">discovery.relabel "annotation_autodiscovery_pods">rule#16{action="labelmap" · regex="__meta_kubernetes_pod_annotation_k8s_grafana_com_metrics_param_(.+)" · replacement="__param_$1"}
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">discovery.relabel "filtered_pods">rule#11{action="labelmap" · regex="__meta_kubernetes_pod_annotation_resource_opentelemetry_io_(.+)"}
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">discovery.relabel "filtered_pods">rule#15{replacement="/var/log/pods/*$1/*.log" · separator="/" · source_labels=["__meta_kubernetes_pod_uid", "__meta_kubernetes_pod_container_name"] · target_label="__path__"}
k8s-monitoring-alloy-logs declare "pod_logs_via_loki">discovery.relabel "filtered_pods">rule#16{regex="(.+/.+)" · replacement="/var/log/pods/*$1/*.log" · separator="/" · source_labels=["__meta_kubernetes_pod_annotation_kubernetes_io_config_mirror", "__meta_kubernetes_pod_container_name"] · target_label="__path__"}
'
#   ⓔ SA 토큰 경로(해독 · 이어 붙임 · 정규화 · 글롭 판정의 대상 — 상대 경로는 / 뒤 조각) · kubelet 계열 셋의 bearer_token_file · ca_file 두 자리 밖 0
MON_SA_TOKEN_PATHS='/var/run/secrets/kubernetes.io/serviceaccount/token /run/secrets/kubernetes.io/serviceaccount/token'
# (T098 보정 2026-12-15 — 리뷰 r3 · 계약 ② ⑭ 「r3」 · 재리뷰 rr2 R2-1 · R2-2)
#   ② 주소 속성의 이름 꼴(대소문자 무시 · 어느 컴포넌트 · 어느 깊이든 — 계약 ② 「r3」 문장의 사본). 이 렌더에는 url · endpoint뿐이라 MON_CFG_URLS는 그대로 다섯 행이다
MON_CFG_ADDR_RE='(urls?|endpoints?|address(es)?|addrs?|hosts?|servers?)$'
#   ⓓ kubelet 계열 셋(MON_CFG_TOKEN_CHAIN의 prometheus.scrape)의 scheme · tls_config 속성 값(rule 밖 · 다중 집합 정확히 — 값이 바뀌거나 빠지면 FAIL · bearer_token_file 값은 ③)
MON_CFG_TOKEN_TLS='
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet">scheme="https"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet">tls_config>ca_file="/var/run/secrets/kubernetes.io/serviceaccount/ca.crt"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet">tls_config>insecure_skip_verify=true
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet">tls_config>server_name="kubernetes"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources">scheme="https"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources">tls_config>ca_file="/var/run/secrets/kubernetes.io/serviceaccount/ca.crt"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources">tls_config>insecure_skip_verify=true
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "kubelet_resources">tls_config>server_name="kubernetes"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor">scheme="https"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor">tls_config>ca_file="/var/run/secrets/kubernetes.io/serviceaccount/ca.crt"
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor">tls_config>insecure_skip_verify=true
k8s-monitoring-alloy-metrics declare "cluster_metrics">prometheus.scrape "cadvisor">tls_config>server_name="kubernetes"
'
#   ⓓ 자격을 설정 글자 없이 묵시적으로 읽어 보내는 종류(계약 ⑭ ⓓ 「r3」의 사본 — 디텍터 openshift · consul은 하위 블록 address로 SA 토큰 · 자기 토큰을 보낸다)와
#   그 컴포넌트 내용 전부(어느 깊이든: 컴포넌트 자리 · 하위 블록 경로 · <경로>><속성>=<값> — 다중 집합 정확히 · 기록 밖 FAIL)
MON_CFG_RESDET_KINDS_RE='^otelcol\.processor\.resourcedetection$'
MON_CFG_RESDET='
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default"
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default">system
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default">output
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default">detectors=["env","system"]
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default">override=true
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default">system>hostname_sources=["os"]
k8s-monitoring-alloy-metrics declare "application_observability">otelcol.processor.resourcedetection "default">output>traces=[otelcol.processor.k8sattributes.default.input]
'
MON_CRD='alloys.collectors.grafana.com'                          # ⑩ — 렌더 CRD 정확히 이것 하나
MON_CRD_SYNC='Delete=false,Prune=false'                          # ⑩ — argocd.argoproj.io/sync-options(글자 그대로)
MON_FEATURES='annotationAutodiscovery applicationObservability clusterMetrics linuxHosts podLogsViaLoki'   # ⑪ — feature_info feature 집합(정렬)
MON_COLLECTORS='alloy-logs:daemonset alloy-metrics:statefulset'  # ⑪ — collector_info <name>:<kind>(정렬)
MON_APPOBS_DESTS='["prometheus","otlp"]'                         # ⑪ values applicationObservability.destinations(순서 그대로)
MON_OBJECTS='apiextensions.k8s.io/CustomResourceDefinition/alloys.collectors.grafana.com /ServiceAccount/k8s-monitoring-alloy-operator /ServiceAccount/k8s-monitoring-kube-state-metrics /ServiceAccount/k8s-monitoring-node-exporter /ConfigMap/k8s-monitoring-alloy-logs /ConfigMap/k8s-monitoring-alloy-metrics /ConfigMap/k8s-monitoring-release-info rbac.authorization.k8s.io/ClusterRole/k8s-monitoring-kube-state-metrics rbac.authorization.k8s.io/ClusterRole/k8s-monitoring-alloy rbac.authorization.k8s.io/ClusterRoleBinding/k8s-monitoring-kube-state-metrics rbac.authorization.k8s.io/ClusterRoleBinding/k8s-monitoring-alloy rbac.authorization.k8s.io/Role/k8s-monitoring-alloy-operator rbac.authorization.k8s.io/Role/k8s-monitoring-alloy-credentials rbac.authorization.k8s.io/RoleBinding/k8s-monitoring-alloy-operator rbac.authorization.k8s.io/RoleBinding/k8s-monitoring-alloy-credentials /Service/k8s-monitoring-alloy-operator /Service/k8s-monitoring-kube-state-metrics /Service/k8s-monitoring-node-exporter apps/DaemonSet/k8s-monitoring-node-exporter apps/Deployment/k8s-monitoring-alloy-operator apps/Deployment/k8s-monitoring-kube-state-metrics collectors.grafana.com/Alloy/k8s-monitoring-alloy-metrics collectors.grafana.com/Alloy/k8s-monitoring-alloy-logs'   # ⑫ — <group>/<kind>/<이름>(core = 빈 값) · 23(r1 — 차트 17 + 정적 RBAC 6)
MON_CLUSTER_KINDS='apiextensions.k8s.io/CustomResourceDefinition rbac.authorization.k8s.io/ClusterRole rbac.authorization.k8s.io/ClusterRoleBinding'   # ⑫ — metadata.namespace 키가 없어야 하는 kind
# 17.0 차트 tgz 받기(15.0 · 16.0과 같은 꼴): curl 고정 인자 · 상한(바이트 — grafana 저장소 index.yaml은 차트가 많아 크다: 2026-12-14 실측 ≈ 4.1 MB · 4.5.0 tgz 425 KB)
MON_CURL_MAX_TIME=60
MON_INDEX_MAX_BYTES=16777216
MON_TGZ_MAX_BYTES=2097152
# 기록값(계약 밖): MON_CHART_PINS = <판>=<차트 tgz sha256>(⓪) · MON_ALLOY_TAGS = <판>=<그 판이 고정한 Alloy 태그>(① — 4.5.0 templates/collectors/_collector_version.tpl) ·
#   MON_IMAGE_PINS = <판>/<자리>=<값>(① — 컨테이너 자리 = 렌더 image 글자 그대로(태그 · digest) · alloy · config-reloader = Alloy CR spec의 digest — 모두 멀티아치 인덱스 digest)
#   (T098 보정 2026-12-15 — 리뷰 r1) MON_CR_SPECS = <판>/<CR 이름>=<spec | sort_keys(..) | to_json(0)>(⑫ — 판별 기록값 · 한 줄 하나 · 글자 그대로). values(resources 등)나
#   판을 바꾸는 PR이 그 행을 고치거나 새 판 행을 더한다 — 그래도 계약 ⑫의 키 집합(MON_CR_KEYS) · 고정 값(MON_CR_FIXED)과 ①–⑧ 문장은 따로 지켜야 한다.
MON_CR_SPECS='
4.5.0/k8s-monitoring-alloy-metrics={"alloy":{"configMap":{"create":false},"enableReporting":false,"extraPorts":[{"appProtocol":"grpc","name":"otlp-grpc","port":4317,"protocol":"TCP","targetPort":4317},{"appProtocol":"http","name":"otlp-http","port":4318,"protocol":"TCP","targetPort":4318}],"mounts":{"extra":[{"mountPath":"/etc/release-info","name":"release-info","readOnly":true}]},"resources":{"limits":{"cpu":"500m","memory":"768Mi"},"requests":{"cpu":"100m","memory":"256Mi"}},"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"add":["NET_BIND_SERVICE"],"drop":["ALL"]},"seccompProfile":{"type":"RuntimeDefault"}}},"configReloader":{"image":{"digest":"sha256:7d9e4eea5f1139e602508871f422b0116c60e87c662f3dcd234d5ab60cd0d8c1"}},"controller":{"nodeSelector":{"kubernetes.io/os":"linux","role":"platform"},"podAnnotations":{"k8s.grafana.com/logs.job":"integrations/alloy"},"replicas":1,"type":"statefulset","volumes":{"extra":[{"configMap":{"name":"k8s-monitoring-release-info"},"name":"release-info"}]}},"crds":{"create":false},"image":{"digest":"sha256:0f4434c92b3e6cdac38bb129b344e1790c246f7b6e2eaffcc16a5fa363240e33","tag":"v1.18.1"},"nameOverride":"alloy-metrics","rbac":{"create":false}}
4.5.0/k8s-monitoring-alloy-logs={"alloy":{"configMap":{"create":false},"enableReporting":false,"mounts":{"dockercontainers":false,"varlog":true},"resources":{"limits":{"cpu":"500m","memory":"256Mi"},"requests":{"cpu":"50m","memory":"96Mi"}},"securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"add":["NET_BIND_SERVICE"],"drop":["ALL"]},"seccompProfile":{"type":"RuntimeDefault"}}},"configReloader":{"image":{"digest":"sha256:7d9e4eea5f1139e602508871f422b0116c60e87c662f3dcd234d5ab60cd0d8c1"}},"controller":{"nodeSelector":{"kubernetes.io/os":"linux"},"podAnnotations":{"k8s.grafana.com/logs.job":"integrations/alloy"},"tolerations":[{"effect":"NoSchedule","operator":"Exists"}],"type":"daemonset"},"crds":{"create":false},"image":{"digest":"sha256:0f4434c92b3e6cdac38bb129b344e1790c246f7b6e2eaffcc16a5fa363240e33","tag":"v1.18.1"},"nameOverride":"alloy-logs","rbac":{"create":false}}
'
#   (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ⑭ ⓐ) MON_CFG_SHA = <판>/<ConfigMap 이름>=<config.alloy 글자의 sha256>(판별 기록값 — 렌더 ConfigMap data["config.alloy"]를 yq가
#   해독한 문자열 그대로: yq `@base64` → base64 -d → sha256 · 끝 줄바꿈 · 빈 줄 · CR까지 바이트 그대로). values · extraConfig · 판을 바꾸는 PR이 설정 diff를 보인 채 같은
#   PR에서 그 행을 고치거나 새 판 행을 더한다(FAIL 줄이 렌더 sha256을 찍는다 · 자기검사 mon-cfg-legit · 절차 = platform/monitoring/README.md). 한 줄 대입(공백 구분) —
#   자기검사의 사본 장치가 `^MON_CFG_SHA=` 줄 하나를 찾아 바꾼다.
MON_CFG_SHA='4.5.0/k8s-monitoring-alloy-metrics=88a52eb6beddeb8f2385834e051af83970abc6f8b96181c7791e6d64e0ec99f4 4.5.0/k8s-monitoring-alloy-logs=f77028dfb1a3a82f741602a63353dacf6e76674f7e8dccf1f820ad6a474a3535'
MON_CHART_PINS='4.5.0=82cacb812c260f8ac2384322c89e82bedf3d5f00ce3133564965c0ad7a83b670'
MON_ALLOY_TAGS='4.5.0=v1.18.1'
MON_IMAGE_PINS='4.5.0/alloy-operator=ghcr.io/grafana/alloy-operator@sha256:c944f394d77955d67d847f00229920dac46fa3a9762bcc4103c1d90188e0af86 4.5.0/kube-state-metrics=registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.20.0@sha256:42cfe3723a5f058171c627537fb57a3ea0f26e4380fa18555a95cb1a1b4cfc5b 4.5.0/node-exporter=quay.io/prometheus/node-exporter:v1.12.1@sha256:1b4e4438faca4dd7e001dd445d161a4a2091b0fededa84093b3a8dfeae1f1be0 4.5.0/alloy=sha256:0f4434c92b3e6cdac38bb129b344e1790c246f7b6e2eaffcc16a5fa363240e33 4.5.0/config-reloader=sha256:7d9e4eea5f1139e602508871f422b0116c60e87c662f3dcd234d5ab60cd0d8c1'

# ExternalSecret 규약 정규식(계약 §validate.yml ExternalSecret 검사)
RE_KEY='^(platform|dev|prod)/[a-z0-9_./-]+$'
RE_WORKERS='^(dev|prod)/(access|web)/'
RE_DATA_ENUM='^(dev|prod)/((db|kafka|dragonfly|openfga)/|authentik/webhooks/)[a-z0-9_./-]+$'
RE_LOC_DEV='^apps/[^/]+/overlays/dev(/|$)'
RE_LOC_PROD='^apps/[^/]+/overlays/prod(/|$)'
RE_LOC_SECRETS='^secrets/'
RE_LOC_DATA='^platform/(cnpg-databases|kafka-topics|dragonfly|authentik|openfga)(/|$)'
RE_LOC_APPS='^apps/'
RE_LOC_AUTOMOUNT='^(apps/|platform/(cloudflared|dragonfly)(/|$))'
RE_LOC_POLICIES='^platform/policies/'
# 9 전용: 원본 파일(platform/secret-stores/<file>)과 kustomize 렌더 소스(SRC_PATH = platform/secret-stores)를 모두 잡는다
RE_LOC_SECRET_STORES='^platform/secret-stores(/|$)'
# 5.6 전용: 원본 파일(platform/policies/<file>)과 kustomize 렌더 소스(SRC_PATH = platform/policies)를 모두 잡는다
RE_LOC_POLICIES_ALL='^platform/policies(/|$)'
RE_CIDR='^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$'
RE_DIGEST='^sha256:[0-9a-f]{64}$'
RE_ARGO_API='^argoproj\.io/'   # 11.2 · 11.4 — Argo CD의 API 그룹(점까지 글자 그대로)
RE_BOT_FILE='^apps/[^/]+/overlays/dev/kustomization\.yaml$'
RE_BOT_LINE='^[[:space:]]*(-[[:space:]]*)?digest:[[:space:]]*sha256:[0-9a-f]{64}[[:space:]]*$'
RE_PORT_KEY='(^|\.)(port|[a-z]+Port[A-Za-z]*)$'
RE_ADDR='^[A-Za-z0-9.:_-]*:([0-9]{2,5})$'
DATREE_SCHEMA='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
# 검사 1 — CRD 파생 스키마(T053 · 계약 §validate.yml 1 — 2026-10-13 개정): 저장소 렌더에 나온 CustomResourceDefinition의 spec.versions[].schema.openAPIV3Schema를
#   JSON으로 CRD_SCHEMA_DIR/<group>/<kind 소문자>_<version>.json 에 쓰고(datreeio 카탈로그와 같은 배치 — kubeconform이 {{.ResourceKind}}를 kind 소문자로
#   치환한다) kubeconform -schema-location의 datreeio 앞에 둔다(KC_ARGS). 스키마 출처가 라이브에 적용되는 차트 버전과 항상 같다 — datreeio 사본은 오래될 수
#   있다(2026-10-13: barmancloud.cnpg.io/objectstore_v1.json 이 2025-06-17 사본이라 라이브 CRD가 받는 data.compression lz4를 거부한 거짓 음성 — 이 개정의 계기).
#   kubeconform은 위치를 순서대로 찾고 파일이 없으면 다음 위치로 넘어간다(2026-10-13 실측) — 디렉터리가 비어 있어도(CRD 0개 · kustomize 없음 · SKIP 모드)
#   datreeio만 쓴 결과와 같다. CRD_SCHEMA_DIR는 시작 절에서 mktemp로 만들고(kubeconform이 있을 때만 · --only-author 모드는 시작 절을 건너뛰므로 만들지 않는다)
#   EXIT trap으로 지운다(이 스크립트의 유일한 trap — 더하려면 여기에 합친다). 채우는 쪽은 검사 1 패스 1.5(derive_crd_schemas).
#   (T080) 검사 15.0의 차트 tgz 대조 디렉터리 AK_TMP_DIR(${TMPDIR:-/tmp}/validate-ak-chart.* — index.yaml · tgz)도 이 trap이 지운다(합쳤다 — 대조가 끝나면
#   ak_tmp_cleanup이 곧바로 지우고, 그 사이에 끝나는 경우만 trap이 맡는다). 15.0이 디렉터리를 만들 때 같은 trap을 다시 건다(kubeconform이 없어 시작 절이
#   trap을 걸지 않은 실행에서도 지워지게).
CRD_SCHEMA_TMPL='{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
CRD_SCHEMA_DIR=''
AK_TMP_DIR=''
crd_schema_cleanup() { # EXIT trap — mktemp가 만든 디렉터리만 지운다(경로 모양을 한 번 더 확인)
  if [[ -n ${CRD_SCHEMA_DIR:-} && -d $CRD_SCHEMA_DIR && $CRD_SCHEMA_DIR == */validate-crd-schemas.* ]]; then rm -rf -- "$CRD_SCHEMA_DIR"; fi
  ak_tmp_cleanup
}
ak_tmp_cleanup() { # 검사 15.0의 임시 디렉터리 — mktemp가 만든 것만 지운다(경로 모양을 한 번 더 확인)
  if [[ -n ${AK_TMP_DIR:-} && -d $AK_TMP_DIR && $AK_TMP_DIR == */validate-ak-chart.* ]]; then rm -rf -- "$AK_TMP_DIR"; fi
  AK_TMP_DIR=''
}

# -----------------------------------------------------------------------------
# 결과 기록
# -----------------------------------------------------------------------------
N_PASS=0; N_FAIL=0; N_WARN=0; N_SKIP=0
FAIL_LINES=()
report() { printf '[%s] %s — %s\n' "$1" "$2" "$3"; }
pass() { N_PASS=$((N_PASS + 1)); report PASS "$1" "$2"; }
fail() { N_FAIL=$((N_FAIL + 1)); FAIL_LINES+=("$1 — $2"); report FAIL "$1" "$2"; }
warn() { N_WARN=$((N_WARN + 1)); report WARN "$1" "$2"; }
skip() { N_SKIP=$((N_SKIP + 1)); report SKIP "$1" "$2"; }
header() { printf '\n== 검사 %s: %s ==\n' "$1" "$2"; }
# 검사 그룹 하나가 새 FAIL 없이 끝났으면 PASS 한 줄
finish_group() { # code message fails_before
  if [[ $N_FAIL -eq $3 ]]; then pass "$1" "$2"; fi
}

rel() { # 절대 경로 → ROOT 기준 상대 경로
  if [[ $1 == "$ROOT" ]]; then printf '.'; else printf '%s' "${1#"$ROOT"/}"; fi
}

# ROOT 기준 경로 정규화(문자열 연산만 — 대상이 존재하지 않아도 동작한다). ROOT 밖으로 나가면 빈 문자열.
#   kustomization의 base 항목(`../../secrets/<ns>` 같은 상대 경로)을 위치 판정에 쓰기 위한 것이다(검사 7.3).
norm_rel() { # <기준 디렉터리(ROOT 기준, 빈 문자열 = ROOT)> <항목>
  local base=$1 entry=$2 p seg
  local -a out=() segs=()
  if [[ $entry == /* ]]; then p=${entry#/}; else p="${base:+$base/}$entry"; fi
  IFS='/' read -r -a segs <<< "$p"
  for seg in "${segs[@]}"; do
    case "$seg" in
      ''|'.') ;;
      '..')
        [[ ${#out[@]} -gt 0 ]] || return 0      # ROOT 위로 올라가는 경로 — 빈 문자열
        out=("${out[@]:0:$((${#out[@]} - 1))}") ;;
      *) out+=("$seg") ;;
    esac
  done
  local IFS='/'
  printf '%s' "${out[*]}"
}

# 디렉터리의 kustomization 파일(절대 경로) — kustomize와 Argo CD가 kustomization으로 보는 이름 3개(argo-cd v3.5.2 util/kustomize
#   KustomizationNames) 중 첫 번째. 없으면 1(검사 11.3 directory source 판정 · 12.x base 추적 · 12.5 캐시 자리 판정)
kust_file_in() { # <디렉터리(절대 경로)>
  local kn
  for kn in kustomization.yaml kustomization.yml Kustomization; do
    if [[ -f "$1/$kn" ]]; then printf '%s' "$1/$kn"; return 0; fi
  done
  return 1
}

# -----------------------------------------------------------------------------
# 도구 — 없으면 fail-closed(설치 안내 후 FAIL). VALIDATE_SKIP_TOOLS=1이면 해당 검사만 SKIP
# -----------------------------------------------------------------------------
declare -A TOOL_OK=()
declare -A TOOL_HINT=(
  [yq]='mikefarah yq v4 — https://github.com/mikefarah/yq/releases (brew install yq · winget install mikefarah.yq · CI: 바이너리 sha256 핀 다운로드). python yq(kislyuk)는 문법이 달라 인정하지 않는다'
  [kustomize]='kustomize v5 — https://github.com/kubernetes-sigs/kustomize/releases (brew install kustomize)'
  [kubeconform]='kubeconform — https://github.com/yannh/kubeconform/releases (brew install kubeconform)'
  [gitleaks]='gitleaks v8 — https://github.com/gitleaks/gitleaks/releases (brew install gitleaks)'
  [helm]='helm v3 — https://github.com/helm/helm/releases (kustomization helmCharts 렌더링에만 필요)'
  [curl]='curl — 검사 15.0(T080) · 17.0(T098)의 차트 index.yaml · tgz 받기에만 필요(--proto-redir · --max-filesize를 아는 판 — 러너 기본 설치). 머리의 도구 줄에는 싣지 않고 15.0이 그때 찾는다'
)
detect_tool() {
  local t=$1
  TOOL_OK[$t]=0
  command -v "$t" >/dev/null 2>&1 || return 0
  if [[ $t == yq ]]; then
    yq --version 2>/dev/null | grep -q 'mikefarah' || return 0
  fi
  TOOL_OK[$t]=1
}
tool_version() {
  case "$1" in
    yq) yq --version 2>/dev/null | tr -d '\r' ;;
    kustomize) kustomize version 2>/dev/null | tr -d '\r' ;;
    kubeconform) kubeconform -v 2>/dev/null | tr -d '\r' ;;
    gitleaks) gitleaks version 2>/dev/null | tr -d '\r' ;;
    helm) helm version --short 2>/dev/null | tr -d '\r' ;;
  esac
}
# need_tool <code> <tool> : 있으면 0. 없으면 SKIP(skip 모드) 또는 FAIL을 기록하고 1
need_tool() {
  local code=$1 t=$2
  [[ ${TOOL_OK[$t]:-0} == 1 ]] && return 0
  if [[ $SKIP_TOOLS == 1 ]]; then
    skip "$code" "도구 없음($t) — VALIDATE_SKIP_TOOLS=1로 건너뜀(CI에서는 fail-closed)"
  else
    fail "$code" "도구 없음($t) — fail-closed. 설치: ${TOOL_HINT[$t]}"
  fi
  return 1
}

# -----------------------------------------------------------------------------
# yq 추출 — 탭 대신 US(0x1f)로 필드를 구분한다(빈 필드 보존). 표현식은 mikefarah yq v4 문법
# -----------------------------------------------------------------------------
export YQ_SEP=$'\x1f'
# 값 안에 쉼표가 들어갈 수 있는 목록(5.6의 cidr)은 RS(0x1e)로 잇는다 — 쉼표 join은 값 하나와 목록을 구분하지 못한다
export YQ_SEP2=$'\x1e'
# 앵커·별칭·병합 키(<<) — (T047 G4 리뷰 A1 · 계약 형식별 정책 「목록 객체」 행 「YAML 별칭(`items: *anchor`)으로 참조한 목록도 풀어서 본다」)
#   yq v4.53.6은 별칭 노드의 종류를 `alias`(태그는 빈 값)로 보고하고, has()는 병합으로 들어온 키를 보지 못하며, `.kind == "…"` 비교는 별칭을 문자열로
#   보지 않는다. Argo의 디코더(sigs.k8s.io/yaml — go-yaml v2)와 kustomize는 풀어서 읽는다 — `items: *seq`인 문서는 Argo에게 목록 객체다(2026-09-30
#   리뷰가 실행으로 재현: 11.1 · 11.4를 지나 안의 Namespace가 적용된다). 그래서 형식 판정과 그 판정이 받아들인 문서를 다시 보는 식은 **판정 전에
#   explode(.)로 푼다**: YQ_DOCS(11 · 12.3) · YQ_APP(2 · 7.1) · YQ_APP_SRC(7.4) · YQ_APP_PATHS(7.3 ⓓ · 11.3) · YQ_KUST_BASES(7.3 ⓐ) ·
#   YQ_HELM_SCAN(12.1–12.3) · YQ_LEGACY_GEN(12.3). 11.4가 풀어서 `kind: *k` Application을 받아들이면 풀지 않는 2 · 7.x는 그 문서를 통째로 지나치므로
#   (`select(.kind == "Application")`이 별칭을 보지 못한다) 같은 문서를 보는 식을 함께 푼다. 병합 키의 우선순위는 yq 기본값
#   (--yaml-fix-merge-anchor-to-spec=false — 명시 키와 병합은 문서 순서로 뒤의 것이 이기고, 병합 목록 `<<: [*a, *b]`는 앞 원소가 이긴다)이 go-yaml v2와
#   같다(2026-09-30 실측 4경우 · 풀지 않고 읽으면 병합 목록에서 어긋난다 — 픽스처 fmt/list/misc/merge-order-carrier.yaml이 이 의미를 고정한다).
#   풀지 못하는 문서(맵이 아닌 값을 가리키는 병합 키 등 — go-yaml v2 · kustomize도 거부한다)는 yq가 실패하고, 그 식을 쓰는 검사가 fail-closed로 FAIL한다
#   (11.0 FMT-alias · 7.3 ⓐ · 12.1 · 12.3 · 그 밖은 collect_rows의 "yq 추출 실패"). kustomize 렌더에는 별칭이 없다(새로 직렬화한 출력) — 파일 쪽 문제다.
#   풀지 않는 식(YQ_ES 등 렌더로도 보는 검사 · YQ_IMAGES — 4a는 별칭 항목을 FAIL로 둔다)은 그대로다.

# shellcheck disable=SC2016  # 아래 $ps·$ns·$n·$r·$c 는 yq 변수이지 셸 변수가 아니다
# 주의: yq v4는 없는 경로를 traverse하면 그 키를 만들어 버린다(`.extract.key` 한 번이면 find 항목에도 `extract`가 생겨
# 뒤따르는 `select(.extract == null)`이 0이 된다). dataFrom 판정은 traverse 대신 has("extract")로만 한다.
YQ_ES='select(.kind == "ExternalSecret") | [ (.apiVersion // "-"), (.metadata.namespace // "-"), (.metadata.name // "-"), (.spec.secretStoreRef.kind // "-"), (.spec.secretStoreRef.name // "-"), ((.spec.data // []) | map((.remoteRef.key // "-") + "=" + (.remoteRef.property // "-")) | join(",")), ((.spec.dataFrom // []) | map(select(has("extract")) | .extract.key | select(. != null)) | join(",")), ((.spec.dataFrom // []) | map(select(has("extract") | not)) | length | tostring), ((((.spec.data // []) | map(select(.sourceRef != null)) | length) + ((.spec.dataFrom // []) | map(select(.sourceRef != null)) | length)) | tostring) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
# (yq v4의 `,` 합집합은 수집자 안에서 두 번째 가지를 잃으므로 배열 셋을 `+`로 이어 붙인다)
YQ_WL='select(.kind == "Deployment" or .kind == "StatefulSet" or .kind == "DaemonSet" or .kind == "Job" or .kind == "CronJob") | (.spec.jobTemplate.spec.template.spec // .spec.template.spec // {}) as $ps | (($ps.containers // []) + ($ps.initContainers // [])) as $cs | [ .kind, (.metadata.namespace // "-"), (.metadata.name // "-"), ($ps.automountServiceAccountToken | tostring), (([ $cs[] | (.envFrom // [])[] | .secretRef.name | select(. != null) ] + [ $cs[] | (.env // [])[] | .valueFrom.secretKeyRef.name | select(. != null) ] + [ ($ps.volumes // [])[] | .secret.secretName | select(. != null) ]) | join(",")) ] | join(strenv(YQ_SEP))'
YQ_APP='explode(.) | select(.kind == "Application" and ((.apiVersion // "") | test("^argoproj.io/"))) | [ (.metadata.name // "-"), ((.metadata.annotations["argocd.argoproj.io/sync-wave"] // "-") | tostring), (.spec.source.path // ((.spec.sources // [])[0].path // "-")), ((.spec.syncPolicy.syncOptions // []) | join(";")) ] | join(strenv(YQ_SEP))'
# 3.8 — postgresql.cnpg.io Database · DatabaseRole 문서 1개 = 1행(14열 · 첫 필드 C): kind · ns · 이름 · spec 노드 종류(map|seq|scalar|none) ·
#   ensure 유무 · ensure 태그(없으면 -) · ensure 값(tostring — 없으면 빈 값) · databaseReclaimPolicy 유무·태그·값 · databaseRoleReclaimPolicy 유무·태그·값.
#   두 reclaim 필드를 모두 내고 kind에 맞는 쪽을 셸이 고른다(yq v4.53.6에는 if가 없다 — 12.4 주석). 문서를 explode(.)로 푼 뒤 본다(위 「앵커·별칭·병합 키」 —
#   `ensure: *state`는 풀어야 absent로 읽히고, `<<: *m`으로 들인 ensure도 풀어야 보인다: 2026-10-15 실측 — 풀지 않으면 값이 `*state`·없음으로 읽혀 통과한다).
#   풀지 못하면 yq가 실패하고 collect_rows가 "yq 추출 실패"로 FAIL(fail-closed). 맵 문서만 본다(select(kind == "map") — 빈 문서·시퀀스 문서 제외).
#   ⚠ has()는 그 키를 traverse하기 **전에** 바인딩한다(YQ_CSS 주석 — 없는 경로를 traverse하면 키가 생긴다): spec 종류는 has("spec") 뒤에만 .spec을 읽고,
#   세 필드도 각각 select(has(…)) 뒤에만 읽는다. 조건마다 바인딩을 괄호 안에 가둔다(13.1 주석 — `as $v | … and …`는 앞 바인딩을 잃는다)
# shellcheck disable=SC2016  # $kk·$k·$ns·$n·$spk·$sp·$he·$et·$ev·$hd·$dt·$dv·$hr·$rt·$rv 는 yq 변수다
YQ_CNPG_RETAIN='explode(.) | select(kind == "map") | select((((.apiVersion // "") | tostring) | test("^postgresql\\.cnpg\\.io/")) and ((((.kind // "") | tostring) as $kk | ($kk == "Database" or $kk == "DatabaseRole")))) | (.kind | tostring) as $k | (((.metadata | select(kind == "map") | .namespace | select(kind == "scalar")) // "-") | tostring) as $ns | (((.metadata | select(kind == "map") | .name | select(kind == "scalar")) // "-") | tostring) as $n | ((select(has("spec")) | .spec | kind) // "none") as $spk | ((.spec | select(kind == "map")) // {}) as $sp | (($sp | has("ensure")) | tostring) as $he | (($sp | select(has("ensure")) | .ensure | tag) // "-") as $et | ((($sp | select(has("ensure")) | .ensure) // "") | tostring) as $ev | (($sp | has("databaseReclaimPolicy")) | tostring) as $hd | (($sp | select(has("databaseReclaimPolicy")) | .databaseReclaimPolicy | tag) // "-") as $dt | ((($sp | select(has("databaseReclaimPolicy")) | .databaseReclaimPolicy) // "") | tostring) as $dv | (($sp | has("databaseRoleReclaimPolicy")) | tostring) as $hr | (($sp | select(has("databaseRoleReclaimPolicy")) | .databaseRoleReclaimPolicy | tag) // "-") as $rt | ((($sp | select(has("databaseRoleReclaimPolicy")) | .databaseRoleReclaimPolicy) // "") | tostring) as $rv | [ "C", $k, $ns, $n, $spk, $he, $et, $ev, $hd, $dt, $dv, $hr, $rt, $rv ] | join(strenv(YQ_SEP))'
YQ_NS='select(.kind == "Namespace") | (.metadata.name // "-")'
YQ_NP='select(.kind == "NetworkPolicy") | [ (.metadata.namespace // "-"), (.metadata.name // "-") ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
YQ_NP_EGRESS_IPBLOCK='select(.kind == "NetworkPolicy") | (.metadata.namespace // "-") as $ns | (.metadata.name // "-") as $n | (.spec.egress // [])[] as $r | ($r.to // [])[] | select(.ipBlock != null) | .ipBlock | [ $ns, $n, (.cidr // "-"), ((.except // []) | join(",")), (($r.ports // []) | map((.port // "-") | tostring) | join(",")) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
YQ_NP_INGRESS_PORTS='select(.kind == "NetworkPolicy") | (.metadata.namespace // "-") as $ns | (.metadata.name // "-") as $n | (.spec.ingress // [])[] | (.ports // [])[] | [ $ns, $n, ((.port // "-") | tostring) ] | join(strenv(YQ_SEP))'
YQ_NP_WEBHOOK_POL='select(.kind == "NetworkPolicy" and .metadata.name == "allow-apiserver-webhook") | (.metadata.namespace // "-")'
# ingress 규칙 1개 = 1행(10열): ns · 규칙 번호(1-기반) · ports[].port 목록(쉼표) · endPort를 가진 port 항목 수 ·
#   **순수** ipBlock peer의 cidr 목록(RS 구분 — 값에 쉼표가 들어가도 값 단위로 비교하기 위해) ·
#   순수 ipBlock이 아닌 peer 수(podSelector·namespaceSelector, 그리고 ipBlock과 selector를 **한 peer에** 섞은 항목) ·
#   except를 가진 ipBlock 수 · protocol 집합(생략은 TCP) · 정수가 아닌 port 수(문자열·named port) ·
#   **순수 ipBlock peer 수**(위 cidr 목록의 원소 수와 달라지면 빈 문자열이거나 값에 RS가 들어간 것이다).
#   "순수"는 `has("ipBlock") and (keys | length) == 1` — API 서버는 ipBlock과 다른 peer를 한 항목에 쓰면 거절한다.
#   (`.ipBlock.cidr` traverse는 has("ipBlock")로 거른 뒤에만 한다 — yq v4가 없는 경로를 만들어 버리는 것을 피한다)
# shellcheck disable=SC2016
YQ_NP_WEBHOOK_RULE='select(.kind == "NetworkPolicy" and .metadata.name == "allow-apiserver-webhook") | (.metadata.namespace // "-") as $ns | (.spec.ingress // []) | to_entries[] | (.value.from // []) as $from | (.value.ports // []) as $ports | ($from | map(select(has("ipBlock") and ((keys | length) == 1)))) as $pure | [ $ns, ((.key + 1) | tostring), ($ports | map((.port // "-") | tostring) | join(",")), ($ports | map(select(has("endPort"))) | length | tostring), ($pure | map(.ipBlock.cidr // "-") | join(strenv(YQ_SEP2))), (($from | length) - ($pure | length) | tostring), ($from | map(select(has("ipBlock")) | select(.ipBlock | has("except"))) | length | tostring), ($ports | map(.protocol // "TCP") | unique | join(",")), ($ports | map(select((.port | tag) != "!!int")) | length | tostring), ($pure | length | tostring) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
YQ_NP_EGRESS_PORTS='select(.kind == "NetworkPolicy") | (.metadata.namespace // "-") as $ns | (.metadata.name // "-") as $n | (.spec.egress // [])[] | (.ports // [])[] | [ $ns, $n, ((.port // "-") | tostring) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
YQ_LR='select(.kind == "LimitRange") | (.metadata.namespace // "-") as $ns | (.metadata.name // "-") as $n | (.spec.limits // [])[] | [ $ns, $n, (.type // "-"), ((.default.cpu // "-") | tostring), ((.max.cpu // "-") | tostring) ] | join(strenv(YQ_SEP))'
YQ_POLICY_KINDS='select(.kind == "Namespace" or .kind == "NetworkPolicy" or .kind == "ResourceQuota" or .kind == "LimitRange") | .kind + "/" + (.metadata.name // "-")'
# 검사 4a — kustomization 1개 = yq 1번. 행의 첫 필드가 종류다(문서마다 D → E… → O 순서로 나온다):
#   D  문서: 노드 종류 · 태그 · images의 노드 종류 · 태그(images 키가 없거나 문서가 맵이 아니면 none)
#   E  images가 목록일 때 항목마다: 번호(0-기반) · 항목 노드 종류 · 태그 · name 유무 · name 태그 · digest 유무 · digest 태그 · digest(JSON) · newTag 유무 ·
#      IMG_ENTRY_KEYS 밖 키(JSON — newTag 포함) · 같은 것(newTag 제외) · 중복 키(JSON) · 그리고 O 행과 같은 방법으로 읽은 name · newTag · digest
#      (4a IMG-newTag가 그 항목에 이미 찍었는지를 셸이 판단한다 — 같은 결함을 두 코드가 두 번 찍지 않게)
#   O  기존 4a IMG-newTag의 추출(T047 이전의 YQ_IMAGES 식 그대로 — 없으면 '-'): name · newName · newTag · digest. 기존 판정(줄 · 개수 · 건너뛰는
#      항목)이 그대로이도록 식을 바꾸지 않는다 — 이 행으로는 "name 없음"과 "값이 '-'"를 구분하지 못하므로 새 판정은 E 행의 유무 필드를 쓴다
#   ⚠ 가지(`,`)는 같은 문서 노드를 왼쪽부터 차례로 본다 — O 가지의 `.images`·`.name`·`.newTag`·`.digest`는 없는 키를 **만든다**(YQ_CSS 주석). O 가지를
#     맨 뒤에 두지 않으면 D·E의 has()·keys·kind가 만들어진 키를 본다(2026-09-30 실측 — 모든 항목이 newTag 있음으로, 주석뿐인 문서가 맵으로 읽혔다).
#     D·E 가지는 has()로 거른 뒤에만 traverse한다. 수집자 `[...]`는 선택되지 않은 문서마다 빈 줄을 낸다(yq_lines가 지운다)
#   ⚠ yq v4.53.6의 `-`는 오른쪽부터 묶인다 — `a - b - c`는 `a - (b - c)`다(2026-09-30 실측: `10 - 3 - 2` = 9). 빼는 목록은 `+`로 합쳐 한 번에 뺀다
# shellcheck disable=SC2016  # $k·$ek·$et·$ks·$hn·$hd·$ht·$nt·$dt·$dj 는 yq 변수다
YQ_IMAGES='( [ "D", kind, tag, ((select(kind == "map") | select(has("images")) | .images | kind) // "none"), ((select(kind == "map") | select(has("images")) | .images | tag) // "none") ] | join(strenv(YQ_SEP)) ), ( select(kind == "map") | select(has("images")) | .images | select(kind == "seq") | to_entries[] | .key as $k | .value | kind as $ek | tag as $et | ((select(kind == "map") | keys | map(tostring)) // []) as $ks | ((select(kind == "map") | has("name")) // false | tostring) as $hn | ((select(kind == "map") | has("digest")) // false | tostring) as $hd | ((select(kind == "map") | has("newTag")) // false | tostring) as $ht | ((select(kind == "map") | select(has("name")) | .name | tag) // "-") as $nt | ((select(kind == "map") | select(has("digest")) | .digest | tag) // "-") as $dt | ((select(kind == "map") | select(has("digest")) | .digest | to_json(0)) // "-") as $dj | [ "E", ($k | tostring), $ek, $et, $hn, $nt, $hd, $dt, $dj, $ht, (($ks - env(IMG_ENTRY_KEYS)) | to_json(0)), (($ks - (env(IMG_ENTRY_KEYS) + ["newTag"])) | to_json(0)), ($ks | group_by(.) | map(select(length > 1) | .[0]) | to_json(0)), ((select(kind == "map") | .name) // "-"), (((select(kind == "map") | .newTag) // "-") | tostring), ((select(kind == "map") | .digest) // "-") ] | join(strenv(YQ_SEP)) ), ( (.images // [])[] | [ "O", (.name // "-"), (.newName // "-"), ((.newTag // "-") | tostring), (.digest // "-") ] | join(strenv(YQ_SEP)) )'
# 7.3 — kustomization의 base 참조(resources·bases·components 전부. 셋을 `+`로 잇는다: yq v4의 `,` 합집합은 수집자 안에서 가지를 잃는다).
#   별칭으로 적은 항목(`- *b`)은 풀어서 본다 — kustomize 5.8.1은 풀어서 그 base를 빌드한다(2026-09-30 실측). 풀지 않으면 별칭 노드의 태그는 빈 값이라
#   `tag == "!!str"`이 건너뛰었다(위 「앵커·별칭·병합 키」)
YQ_KUST_BASES='explode(.) | ((.resources // []) + (.bases // []) + (.components // []))[] | select(tag == "!!str")'
# 7.3 — Application의 **모든** source path(단일 `.spec.source` + multi-source `.spec.sources[]`).
#   YQ_APP(검사 2·7.1 공용)은 `.spec.sources[0]`만 보므로 두 번째 source가 검사 밖으로 빠진다 — 그 구멍을 여기서 막는다.
# shellcheck disable=SC2016  # $n 은 yq 변수다
YQ_APP_PATHS='explode(.) | select(.kind == "Application" and ((.apiVersion // "") | test("^argoproj.io/"))) | (.metadata.name // "-") as $n | (([.spec.source.path] + [(.spec.sources // [])[].path]) | map(select(. != null)))[] | [ $n, . ] | join(strenv(YQ_SEP))'
# 7.4 — Application 1개 = 1행: 이름 · `spec.source` 유무 · `spec.sources` 유무 · `spec.sourceHydrator` 유무 · 최상위 `operation` 유무 ·
#   source 키 집합(정렬) · repoURL · targetRevision.
#   ⚠ yq v4가 없는 경로를 traverse하면 그 키를 만들어 버리므로 유무(`has`)와 `keys`는 source를 traverse하기 **전에** 바인딩한다.
#   spec·source가 맵이 아니면 has/keys가 실패한다 → collect_rows가 "yq 추출 실패"로 FAIL(fail-closed).
# shellcheck disable=SC2016  # $ho·$sp·$s·$hs·$hss·$hh·$sk 는 yq 변수다
YQ_APP_SRC='explode(.) | select(.kind == "Application" and ((.apiVersion // "") | test("^argoproj.io/"))) | (has("operation") | tostring) as $ho | (.spec // {}) as $sp | (($sp | has("source")) | tostring) as $hs | (($sp | has("sources")) | tostring) as $hss | (($sp | has("sourceHydrator")) | tostring) as $hh | ($sp.source // {}) as $s | (($s | keys | sort) | join(",")) as $sk | [ (.metadata.name // "-"), $hs, $hss, $hh, $ho, $sk, (($s.repoURL // "-") | tostring), (($s.targetRevision // "-") | tostring) ] | join(strenv(YQ_SEP))'
YQ_HELM_COUNT='(.helmCharts // []) | length'
# shellcheck disable=SC2016
YQ_HELM_LEAVES='(.helmCharts // [])[] | (.name // "-") as $c | (.valuesInline // {}) | [.. | select(tag == "!!int" or tag == "!!str") | {"p": (path | join(".")), "v": (. | tostring)}] | .[] | [ $c, .p, .v ] | join(strenv(YQ_SEP))'
YQ_HELM_VALUES_FILES='(.helmCharts // [])[] | .valuesFile | select(. != null)'
YQ_FILE_LEAVES='[.. | select(tag == "!!int" or tag == "!!str") | {"p": (path | join(".")), "v": (. | tostring)}] | .[] | [ .p, .v ] | join(strenv(YQ_SEP))'
# 검사 9 — ClusterSecretStore. `keys`는 전부 sort 해 출력 순서를 문서 순서에 의존하지 않게 한다.
#   ⚠ yq v4가 없는 경로를 traverse하면 그 키를 만들어 버리므로, `keys` 문자열은 그 맵을 traverse하기 **전에** 먼저 바인딩한다.
YQ_CSS='select(.kind == "ClusterSecretStore") | [ (.metadata.name // "-"), (.metadata.namespace // "-"), (((.spec.provider // {}) | keys | sort) | join(",")) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016  # $v·$a·$ak·$sa 는 yq 변수다
YQ_CSS_VAULT='select(.kind == "ClusterSecretStore") | select((.spec.provider // {}) | has("vault")) | .spec.provider.vault as $v | ($v.auth // {}) as $a | (($a | keys | sort) | join(",")) as $akeys | ($a.kubernetes // {}) as $ak | ($ak.serviceAccountRef // {}) as $sa | [ (.metadata.name // "-"), ($v.server // "-"), ($v.path // "-"), ($v.version // "-"), $akeys, ($ak.mountPath // "-"), ($ak.role // "-"), ($sa.name // "-"), ($sa.namespace // "-"), (($sa.audiences // []) | join(",")) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
# shellcheck disable=SC2016
YQ_CSS_COND='select(.kind == "ClusterSecretStore") | (.spec.conditions // []) as $c | ([$c[] | keys[]] | unique | sort | join(",")) as $ckeys | [ (.metadata.name // "-"), (($c | length) | tostring), $ckeys, ([$c[] | (.namespaces // [])[]] | join(",")) ] | join(strenv(YQ_SEP))'
# shellcheck disable=SC2016
YQ_CSS_K8S='select(.kind == "ClusterSecretStore") | select((.spec.provider // {}) | has("kubernetes")) | .spec.provider.kubernetes as $k | ($k.auth // {}) as $a | (($a | keys | sort) | join(",")) as $akeys | ($a.serviceAccount // {}) as $sa | (($sa | keys | sort) | join(",")) as $sakeys | ($k.server // {}) as $srv | [ (.metadata.name // "-"), ($k.remoteNamespace // "-"), ($srv.url // "-"), (($srv.caProvider // {}).namespace // "-"), $akeys, ($sa.name // "-"), ($sa.namespace // "-"), $sakeys ] | join(strenv(YQ_SEP))'
# 검사 11 · 12.3 — 문서 1개 = 1행: 순번(1-기반) · 노드 종류(map|seq|scalar) · 태그 · kind 키 유무 · kind · apiVersion · 최상위 items의
#   노드 종류(없으면 -) · metadata.name. 맵이 아닌 문서(빈 문서 = scalar + !!null)에서는 키를 traverse하지 않는다(yq v4는 시퀀스 문서의
#   `.kind`에서 오류로 멈춘다). 태그가 아니라 노드 종류(`kind` 연산자)로 보므로 커스텀 태그(`--- !Foo {…}`)가 붙은 맵도 맵이다.
#   문서를 explode(.)로 푼 뒤 본다(위 「앵커·별칭·병합 키」 — `items: *seq`의 items는 seq, `<<: *m`으로 들인 items도 보인다). 풀지 못하면 yq가 실패하고
#   (collect_doc_rows → 11.0), 풀었는데 items 종류가 alias로 남으면 11.1이 11.0으로 건다(fail-closed — yq v4.53.6의 explode는 풀거나 실패한다: 실측)
YQ_DOCS='explode(.) | [ ((document_index + 1) | tostring), kind, tag, ((select(kind == "map") | has("kind")) // false | tostring), ((select(kind == "map") | .kind | select(kind == "scalar")) // "-" | tostring), ((select(kind == "map") | .apiVersion | select(kind == "scalar")) // "-" | tostring), ((select(kind == "map") | select(has("items")) | .items | kind) // "-"), ((select(kind == "map") | .metadata | select(kind == "map") | .name | select(kind == "scalar")) // "-" | tostring) ] | join(strenv(YQ_SEP))'
# 12.1–12.3 사전 판정 — kustomization 파일 1개 = yq 1번. 행의 첫 필드가 종류다:
#   K  최상위: helmGlobals 유무 · helmChartInflationGenerator 유무 · helmCharts 태그(없으면 none)
#   E  helmCharts 항목: 번호(1-기반) · name 유무 · name · repo 유무 · repo · version 유무 · version(항목이 맵이 아니면 유무 false · 값 '')
#   G  generators·transformers의 문자열 항목(레거시 생성기 설정 파일이나 kustomization 디렉터리를 가리킬 수 있다)
#   B  resources·bases·components의 문자열 항목(base로 끌려오는 kustomization — 같은 --enable-helm 빌드에서 그 helmCharts도 인플레이트된다)
#   최상위의 `,`는 가지를 모두 낸다(수집자 `[...]` 안에서만 두 번째 가지를 잃는다). 선택되지 않은 가지가 빈 줄을 낼 수 있어 빈 줄은 버린다.
#   문서를 explode(.)로 푼 뒤 본다(위 「앵커·별칭·병합 키」 — 병합으로 들인 helmGlobals · 별칭으로 적은 base 항목 `- *b`도 보인다: kustomize 5.8.1은
#   풀어서 그 base의 helmCharts까지 인플레이트한다 — 2026-09-30 실측). ⚠ yq v4.53.6에서 `,`는 `|`보다 느슨하게 묶인다(`a | b, c` = `(a | b), c` —
#   2026-09-30 실측) — 네 가지를 괄호로 감싸 모두 푼 문서에서 돌게 한다. (괄호가 없어도 오늘은 결과가 같다: explode(.)는 문서 노드를 제자리에서
#   바꾸므로 뒤 가지도 푼 문서를 본다 — 2026-09-30 실측 · 변이 M6b가 살아남은 이유. 그 부수 효과에 기대지 않으려고 괄호를 둔다.)
#   풀지 못하면 yq가 실패한다(helm_src_scan이 12.1로 FAIL — fail-closed)
# shellcheck disable=SC2016  # $k 는 yq 변수다
YQ_HELM_SCAN='explode(.) | ( ( [ "K", (has("helmGlobals") | tostring), (has("helmChartInflationGenerator") | tostring), ((select(has("helmCharts")) | .helmCharts | tag) // "none") ] | join(strenv(YQ_SEP)) ), ( select(has("helmCharts") and (.helmCharts | tag) == "!!seq") | .helmCharts | to_entries[] | .key as $k | .value | [ "E", (($k + 1) | tostring), ((select(kind == "map") | has("name")) // false | tostring), ((select(kind == "map") | .name) // "" | tostring), ((select(kind == "map") | has("repo")) // false | tostring), ((select(kind == "map") | .repo) // "" | tostring), ((select(kind == "map") | has("version")) // false | tostring), ((select(kind == "map") | .version) // "" | tostring) ] | join(strenv(YQ_SEP)) ), ( ((.generators // []) + (.transformers // []))[] | select(tag == "!!str") | "G" + strenv(YQ_SEP) + . ), ( ((.resources // []) + (.bases // []) + (.components // []))[] | select(tag == "!!str") | "B" + strenv(YQ_SEP) + . ) )'
# 12.3 — generators·transformers가 가리키는 파일에 레거시 생성기 설정이 있는가. 문서를 explode(.)로 푼 뒤 **모든 맵**(`..` — 최상위 문서뿐 아니라
#   `kind: List`의 items 안 등)에서 kind가 HelmChartInflationGenerator인 것의 kind를 낸다(2026-09-30 G4 리뷰 A3 — kustomize는 생성기 설정 파일의 List를
#   풀어 생성기를 돌린다. 최상위 kind만 보면 List로 감싼 생성기를 지나친다). has("kind")로 거른 뒤에만 .kind를 읽는다(없는 키를 만들지 않게 — YQ_CSS
#   주석). 문자열 리터럴이 아니라 .kind를 낸다(리터럴은 선택되지 않은 문서마다에도 나온다 — 검사 10 주석). 풀지 못하면 yq가 실패한다(12.3 FAIL)
YQ_LEGACY_GEN='explode(.) | .. | select(kind == "map") | select(has("kind")) | select((.kind | tostring) == "HelmChartInflationGenerator") | .kind'
# 12.4 — 렌더의 ConfigMap argocd/argocd-cm 1개 = 1행: data에서 그 키의 개수(0|1) · 값(JSON 한 줄 — 줄바꿈이 든 블록 값도 한 줄로
#   이스케이프된다) · 값을 낱말(HELM_ARGOCD_WORD_RE — Go strings.Fields와 같은 공백으로 나눈 조각)로 나눠 `--enable-helm` · `--enable-helm=…`인
#   낱말만 순서대로(각각 JSON 문자열 · 공백 하나로 잇는다 — 낱말에는 공백이 없고 JSON은 제어 문자를 이스케이프하므로 US·줄바꿈도 없다). Argo CD는
#   이 값을 strings.Fields로 나눠 kustomize 인자로 붙인다(argo-cd v3.5.2 util/kustomize parseKustomizeBuildOptions) — 글자 포함(`--enable-helmfoo`)이
#   아니라 낱말이다. 참·거짓 판정(pflag — 마지막 값 · 읽지 못하는 값)은 셸이 한다(check_12_helm — yq v4.53.6에는 if가 없다)
# shellcheck disable=SC2016  # $d·$e 는 yq 변수다
YQ_ARGOCD_CM='select(kind == "map") | select(((.kind // "") | tostring) == "ConfigMap" and ((.metadata.name // "") | tostring) == strenv(HELM_ARGOCD_CM) and ((.metadata.namespace // "") | tostring) == strenv(HELM_ARGOCD_CM_NS)) | (.data // {}) as $d | ($d | to_entries | map(select(.key == strenv(HELM_ARGOCD_KEY)))) as $e | [ (($e | length) | tostring), (($e[0].value // "") | tostring | to_json(0)), ([ ($e[0].value // "") | tostring | match(strenv(HELM_ARGOCD_WORD_RE); "g") | .string | select(test("^" + strenv(HELM_ARGOCD_FLAG) + "(=|$)")) ] | map(to_json(0)) | join(" ")) ] | join(strenv(YQ_SEP))'
# 13.1 — 규칙(맵) 하나가 토큰 발급 규칙인가: apiGroups · verbs · resources가 각각 RBAC_TOKEN_* 집합과 겹친다(교집합 = a - (a - b)). 목록이 아니거나
#   없는 필드는 빈 목록이다(토큰 발급 규칙이 아니다 — API 서버도 받지 않는다). apiGroups의 원소 null은 ""로 읽는다(API 서버가 JSON null을 빈
#   문자열로 풀어 core 그룹이 된다). ⚠ `X as $v | …`를 셋 이어 `and`로 묶으면 yq v4.53.6이 앞 바인딩을 잃고 거짓을 낸다(2026-09-30 실측) —
#   조건마다 바인딩을 괄호 안에 가둔다.
# shellcheck disable=SC2016  # $ag·$vb·$rs 는 yq 변수다
YQ_RBAC_TOKEN_RULE='((((((.apiGroups | select(kind == "seq")) // []) | map(. // "")) as $ag | ($ag - ($ag - env(RBAC_TOKEN_GROUPS))) | length) > 0) and ((((.verbs | select(kind == "seq")) // []) as $vb | ($vb - ($vb - env(RBAC_TOKEN_VERBS))) | length) > 0) and ((((.resources | select(kind == "seq")) // []) as $rs | ($rs - ($rs - env(RBAC_TOKEN_RESOURCES))) | length) > 0))'
# 검사 13 — RBAC 문서 하나에서 여러 행(첫 필드가 종류). 대상 = 맵 문서 중 apiVersion이 rbac.authorization.k8s.io/로 시작하고 kind가 넷 중 하나.
#   R 역할: kind · ns(없으면 -) · 이름 · 규칙 수 · aggregationRule 키 유무 · aggregate-to-* 라벨 키 목록(JSON) · 토큰 발급 규칙 수
#   T 토큰 발급 규칙(역할의 규칙마다): kind · ns · 이름 · 규칙 번호(1-기반) · apiGroups · resources · verbs(JSON — 목록이 아니면 []) ·
#     resourceNames 키 유무 · resourceNames(정렬·중복 제거 JSON)
#   B 바인딩: kind · ns · 이름 · roleRef.kind · roleRef.name(없으면 -) · subjects 태그(없으면 none) · 주체 수(목록일 때)
#   S 주체(바인딩의 subjects 목록 원소마다): kind · ns · 이름 · 주체 번호 · 노드 종류 · 주체 kind(없으면 -) · name · namespace(없으면 빈 값)
#   ⚠ yq v4.53.6의 두 함정(검사 10 주석): 문자열 리터럴은 선택되지 않은 문서에도 나온다 · 수집자 `[...]`는 선택되지 않은 문서마다 빈 결과(빈 줄 —
#   src_extract가 지운다). 그래서 모든 행은 수집자 `[ "R", … ] | join`으로 만들고, 셸이 행마다 종류·구분자 수를 확인한다(아니면 13.0). 또
#   `빈 스트림 as $v | $w…`처럼 **변수로 시작하는** 식은 빈 문맥에서도 값을 낸다(2026-09-30 실측) — T·S 행은 문서의 경로(.rules · .subjects)에서
#   출발한다. has()는 그 키를 traverse하기 전에 바인딩한다(없는 경로를 traverse하면 키가 생긴다 — YQ_CSS 주석).
# shellcheck disable=SC2016  # $kk·$k·$ns·$n·$ar·$al·$rules·$ti·$hrn·$st·$rr·$si 는 yq 변수다
YQ_RBAC='select(kind == "map") | select(((.apiVersion // "") | tostring | test("^rbac\\.authorization\\.k8s\\.io/")) and (((.kind // "") | tostring) as $kk | ($kk == "Role" or $kk == "ClusterRole" or $kk == "RoleBinding" or $kk == "ClusterRoleBinding"))) | (.kind | tostring) as $k | (((.metadata | select(kind == "map") | .namespace | select(kind == "scalar")) // "-") | tostring) as $ns | (((.metadata | select(kind == "map") | .name | select(kind == "scalar")) // "-") | tostring) as $n | ( ( select($k == "Role" or $k == "ClusterRole") | (has("aggregationRule") | tostring) as $ar | ([ ((.metadata | select(kind == "map") | .labels | select(kind == "map") | keys) // [])[] | tostring | select(test("^rbac\\.authorization\\.k8s\\.io/aggregate-to-")) ] | to_json(0)) as $al | ((.rules | select(kind == "seq")) // []) as $rules | ( ([ "R", $k, $ns, $n, ($rules | length | tostring), $ar, $al, ($rules | map(select(kind == "map") | select('"$YQ_RBAC_TOKEN_RULE"')) | length | tostring) ] | join(strenv(YQ_SEP))), (.rules | select(kind == "seq") | to_entries[] | select(.value | kind == "map") | select(.value | '"$YQ_RBAC_TOKEN_RULE"') | .key as $ti | .value | (has("resourceNames") | tostring) as $hrn | [ "T", $k, $ns, $n, (($ti + 1) | tostring), (((.apiGroups | select(kind == "seq")) // []) | to_json(0)), (((.resources | select(kind == "seq")) // []) | to_json(0)), (((.verbs | select(kind == "seq")) // []) | to_json(0)), $hrn, (((.resourceNames | select(kind == "seq")) // []) | map(tostring) | sort | unique | to_json(0)) ] | join(strenv(YQ_SEP))) ) ), ( select($k == "RoleBinding" or $k == "ClusterRoleBinding") | ((select(has("subjects")) | .subjects | tag) // "none") as $st | ((.roleRef | select(kind == "map")) // {}) as $rr | ( ([ "B", $k, $ns, $n, (($rr.kind // "-") | tostring), (($rr.name // "-") | tostring), $st, (((.subjects | select(kind == "seq")) // []) | length | tostring) ] | join(strenv(YQ_SEP))), (.subjects | select(kind == "seq") | to_entries[] | .key as $si | .value | [ "S", $k, $ns, $n, (($si + 1) | tostring), kind, (((select(kind == "map") | .kind) // "-") | tostring), (((select(kind == "map") | .name) // "") | tostring), (((select(kind == "map") | .namespace) // "") | tostring) ] | join(strenv(YQ_SEP))) ) ) )'

# 검사 3.9 · 13.7 · 14(T075) — 행 하나 = 객체(또는 그 부분) 하나. 첫 필드가 종류이고, 셸(ap_extract)이 종류마다 구분자 수를 확인한다(아니면 fail-closed —
#   값에 줄바꿈 · 구분 문자가 든 이름 등). 자유 글자(이미지 · 값 · host · 경로 · 어노테이션 값 · 템플릿)는 to_json(0)으로 낸다(제어 문자가 이스케이프되어
#   한 줄이 된다 — 셸은 JSON 글자 그대로 대조하거나 ap_unjson으로 푼다). 비교에 쓰는 맵은 sort_keys(..)로 키를 정렬한 JSON이다(kustomize 출력의 키 순서에
#   기대지 않는다). ⚠ has() · keys는 그 노드를 traverse하기 **전에** 바인딩한다(YQ_CSS 주석 — 없는 경로를 traverse하면 키가 생긴다) · 가지(`,`)는 괄호로
#   감싸 바인딩한 문서에서 돌게 한다(YQ_HELM_SCAN 주석). 원본 파일에도 쓰는 식(ES · hook · Application · kustomization)은 explode(.)로 푼 뒤 본다.
# O 객체: kind · apiVersion · ns(없으면 -) · 이름
YQ_AP_OBJ='select(kind == "map") | [ "O", ((.kind // "-") | tostring), ((.apiVersion // "-") | tostring), (((.metadata | select(kind == "map") | .namespace) // "-") | tostring), (((.metadata | select(kind == "map") | .name) // "-") | tostring) ] | join(strenv(YQ_SEP))'
# S Service: 이름 · type(없으면 빈 값) · externalIPs 유무 · loadBalancerIP 유무 · nodePort를 가진 포트 수
# shellcheck disable=SC2016  # $s·$he·$hl·$t·$np 는 yq 변수다
YQ_AP_SVC='select(kind == "map") | select(((.kind // "") | tostring) == "Service") | ((.spec | select(kind == "map")) // {}) as $s | (($s | has("externalIPs")) | tostring) as $he | (($s | has("loadBalancerIP")) | tostring) as $hl | ((($s | select(has("type")) | .type) // "") | tostring) as $t | ((($s | select(has("ports")) | .ports | select(kind == "seq")) // []) | map(select(kind == "map") | select(has("nodePort"))) | length | tostring) as $np | [ "S", (((.metadata | select(kind == "map") | .name) // "-") | tostring), $t, $he, $hl, $np ] | join(strenv(YQ_SEP))'
# pod 템플릿 객체(Deployment · StatefulSet · DaemonSet · Job · CronJob · Pod): P 객체(kind · 이름 · hook 어노테이션 JSON) · C 컨테이너(kind · 이름 ·
#   init|main · 컨테이너 이름 · image JSON) · V 볼륨의 Secret(kind · 이름 · secret|projected · Secret 이름)
# shellcheck disable=SC2016  # $k·$n·$h·$ps 는 yq 변수다
YQ_AP_POD='select(kind == "map") | ((.kind // "") | tostring) as $k | select($k == "Deployment" or $k == "StatefulSet" or $k == "DaemonSet" or $k == "Job" or $k == "CronJob" or $k == "Pod") | (((.metadata | select(kind == "map") | .name) // "-") | tostring) as $n | (((.metadata | select(kind == "map") | .annotations | select(kind == "map") | .["argocd.argoproj.io/hook"]) // null) | to_json(0)) as $h | ((select($k == "CronJob") | .spec.jobTemplate.spec.template.spec) // (select($k == "Pod") | .spec) // .spec.template.spec // {}) as $ps | ( ( [ "P", $k, $n, $h ] | join(strenv(YQ_SEP)) ), ( (($ps | select(kind == "map") | .initContainers | select(kind == "seq")) // []) | .[] | select(kind == "map") | [ "C", $k, $n, "init", ((.name // "-") | tostring), ((.image // null) | to_json(0)) ] | join(strenv(YQ_SEP)) ), ( (($ps | select(kind == "map") | .containers | select(kind == "seq")) // []) | .[] | select(kind == "map") | [ "C", $k, $n, "main", ((.name // "-") | tostring), ((.image // null) | to_json(0)) ] | join(strenv(YQ_SEP)) ), ( (($ps | select(kind == "map") | .volumes | select(kind == "seq")) // []) | .[] | select(kind == "map") | ( ( select(has("secret")) | [ "V", $k, $n, "secret", (((.secret | select(kind == "map") | .secretName) // "-") | tostring) ] | join(strenv(YQ_SEP)) ), ( select(has("projected")) | ((.projected | select(kind == "map") | .sources | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(has("secret")) | [ "V", $k, $n, "projected", (((.secret | select(kind == "map") | .name) // "-") | tostring) ] | join(strenv(YQ_SEP)) ) ) ) )'
# 같은 객체의 컨테이너(init 포함): E env 항목(kind · 이름 · 컨테이너 · env 이름 · valueFrom 키(정렬 · 쉼표) · configMapKeyRef 이름 · secretKeyRef 이름) ·
#   F envFrom 항목(kind · 이름 · 컨테이너 · 순번 · 항목 JSON(sort_keys) · configMapRef 이름 · secretRef 이름 · prefix)
# shellcheck disable=SC2016  # $k·$n·$ps·$c·$vf·$i·$j 는 yq 변수다
YQ_AP_ENV='select(kind == "map") | ((.kind // "") | tostring) as $k | select($k == "Deployment" or $k == "StatefulSet" or $k == "DaemonSet" or $k == "Job" or $k == "CronJob" or $k == "Pod") | (((.metadata | select(kind == "map") | .name) // "-") | tostring) as $n | ((select($k == "CronJob") | .spec.jobTemplate.spec.template.spec) // (select($k == "Pod") | .spec) // .spec.template.spec // {}) as $ps | ((($ps | select(kind == "map") | .initContainers | select(kind == "seq")) // []) + (($ps | select(kind == "map") | .containers | select(kind == "seq")) // [])) | .[] | select(kind == "map") | ((.name // "-") | tostring) as $c | ( ( ((.env | select(kind == "seq")) // []) | .[] | select(kind == "map") | (((.valueFrom | select(kind == "map") | keys | map(tostring) | sort) // []) | join(",")) as $vf | [ "E", $k, $n, $c, ((.name // "-") | tostring), $vf, (((.valueFrom | select(kind == "map") | .configMapKeyRef | select(kind == "map") | .name) // "-") | tostring), (((.valueFrom | select(kind == "map") | .secretKeyRef | select(kind == "map") | .name) // "-") | tostring) ] | join(strenv(YQ_SEP)) ), ( ((.envFrom | select(kind == "seq")) // []) | to_entries | .[] | .key as $i | .value | (sort_keys(..) | to_json(0)) as $j | [ "F", $k, $n, $c, ($i | tostring), $j, (((select(kind == "map") | .configMapRef | select(kind == "map") | .name) // "-") | tostring), (((select(kind == "map") | .secretRef | select(kind == "map") | .name) // "-") | tostring), (((select(kind == "map") | .prefix) // "") | tostring) ] | join(strenv(YQ_SEP)) ) )'
# ConfigMap: M(이름 · binaryData 키 쉼표 목록) · K data 항목(ConfigMap 이름 · 키 · 값 JSON · 값 태그)
# shellcheck disable=SC2016  # $n·$bk 는 yq 변수다
YQ_AP_CM='select(kind == "map") | select(((.kind // "") | tostring) == "ConfigMap") | (((.metadata | select(kind == "map") | .name) // "-") | tostring) as $n | (((select(has("binaryData")) | .binaryData | select(kind == "map") | keys | map(tostring)) // []) | join(",")) as $bk | ( ( [ "M", $n, $bk ] | join(strenv(YQ_SEP)) ), ( ((.data | select(kind == "map")) // {}) | to_entries | .[] | [ "K", $n, (.key | tostring), (.value | to_json(0)), (.value | tag) ] | join(strenv(YQ_SEP)) ) )'
# ExternalSecret: X(이름 · ns · target 이름(없으면 -) · target.template 유무 · mergePolicy(없으면 -) · template JSON(sort_keys · 없으면 null) ·
#   secretStoreRef JSON(sort_keys) · refreshInterval JSON · refreshPolicy JSON · target.creationPolicy JSON · dataFrom 유무 · templateFrom을 가진 맵 수(어느 자리든)) ·
#   D data 항목(ES 이름 · 순번 · 항목 키(정렬 · 쉼표) · secretKey · remoteRef 키(정렬 · 쉼표) · remoteRef.key · property) · T template.data 키(ES 이름 · 키)
# shellcheck disable=SC2016  # $ntf·$n·$ns·$sp·$hdf·$ssr·$ri·$rp·$tg·$ht·$tn·$cp·$tj·$mp·$i·$ik·$rk 는 yq 변수다
YQ_AP_ES='explode(.) | select(kind == "map") | select(((.kind // "") | tostring) == "ExternalSecret") | ([.. | select(kind == "map") | select(has("templateFrom"))] | length | tostring) as $ntf | (((.metadata | select(kind == "map") | .name) // "-") | tostring) as $n | (((.metadata | select(kind == "map") | .namespace) // "-") | tostring) as $ns | ((.spec | select(kind == "map")) // {}) as $sp | (($sp | has("dataFrom")) | tostring) as $hdf | (($sp | select(has("secretStoreRef")) | .secretStoreRef | sort_keys(..) | to_json(0)) // "null") as $ssr | (($sp | select(has("refreshInterval")) | .refreshInterval | to_json(0)) // "null") as $ri | (($sp | select(has("refreshPolicy")) | .refreshPolicy | to_json(0)) // "null") as $rp | (($sp | select(has("target")) | .target | select(kind == "map")) // {}) as $tg | (($tg | has("template")) | tostring) as $ht | ((($tg | select(has("name")) | .name) // "-") | tostring) as $tn | (($tg | select(has("creationPolicy")) | .creationPolicy | to_json(0)) // "null") as $cp | ((($tg | select(has("template")) | .template | select(kind == "map") | select(has("mergePolicy")) | .mergePolicy) // "-") | tostring) as $mp | (($tg | select(has("template")) | .template | sort_keys(..) | to_json(0)) // "null") as $tj | ( ( [ "X", $n, $ns, $tn, $ht, $mp, $tj, $ssr, $ri, $rp, $cp, $hdf, $ntf ] | join(strenv(YQ_SEP)) ), ( (($sp | select(has("data")) | .data | select(kind == "seq")) // []) | to_entries | .[] | .key as $i | .value | (((select(kind == "map") | keys | map(tostring) | sort) // []) | join(",")) as $ik | (((select(kind == "map") | select(has("remoteRef")) | .remoteRef | select(kind == "map") | keys | map(tostring) | sort) // []) | join(",")) as $rk | [ "D", $n, ($i | tostring), $ik, (((select(kind == "map") | .secretKey) // "-") | tostring), $rk, (((select(kind == "map") | .remoteRef | select(kind == "map") | .key) // "-") | tostring), (((select(kind == "map") | .remoteRef | select(kind == "map") | .property) // "-") | tostring) ] | join(strenv(YQ_SEP)) ), ( (($tg | select(has("template")) | .template | select(kind == "map") | select(has("data")) | .data | select(kind == "map") | keys | map(tostring)) // []) | .[] | [ "T", $n, . ] | join(strenv(YQ_SEP)) ) )'
# Ingress: I(이름 · ingressClassName JSON · router.entrypoints · router.tls · router.middlewares 어노테이션 JSON · router.tls.options 유무 · router.priority 유무 ·
#   spec.tls 유무 · spec.defaultBackend 유무 · rules 수) · R rule(이름 · 순번 · host 유무 · host JSON) · H 경로(이름 · rule 순번 · path JSON · pathType JSON ·
#   backend Service 이름 · 포트 이름 · 포트 번호 유무 · backend.resource 유무)
# shellcheck disable=SC2016  # $n·$a·$hto·$hpr·$ep·$tls·$mw·$s·$htls·$hdb·$ic·$rules·$ri·$hr·$hn 는 yq 변수다
YQ_AP_ING='select(kind == "map") | select(((.kind // "") | tostring) == "Ingress") | (((.metadata | select(kind == "map") | .name) // "-") | tostring) as $n | ((.metadata | select(kind == "map") | .annotations | select(kind == "map")) // {}) as $a | (($a | has("traefik.ingress.kubernetes.io/router.tls.options")) | tostring) as $hto | (($a | has("traefik.ingress.kubernetes.io/router.priority")) | tostring) as $hpr | (($a | select(has("traefik.ingress.kubernetes.io/router.entrypoints")) | .["traefik.ingress.kubernetes.io/router.entrypoints"] | to_json(0)) // "null") as $ep | (($a | select(has("traefik.ingress.kubernetes.io/router.tls")) | .["traefik.ingress.kubernetes.io/router.tls"] | to_json(0)) // "null") as $tls | (($a | select(has("traefik.ingress.kubernetes.io/router.middlewares")) | .["traefik.ingress.kubernetes.io/router.middlewares"] | to_json(0)) // "null") as $mw | ((.spec | select(kind == "map")) // {}) as $s | (($s | has("tls")) | tostring) as $htls | (($s | has("defaultBackend")) | tostring) as $hdb | (($s | select(has("ingressClassName")) | .ingressClassName | to_json(0)) // "null") as $ic | (($s | select(has("rules")) | .rules | select(kind == "seq")) // []) as $rules | ( ( [ "I", $n, $ic, $ep, $tls, $mw, $hto, $hpr, $htls, $hdb, ($rules | length | tostring) ] | join(strenv(YQ_SEP)) ), ( $rules | to_entries | .[] | .key as $ri | .value | [ "R", $n, ($ri | tostring), (((select(kind == "map") | has("host")) // false) | tostring), (((select(kind == "map") | .host) // null) | to_json(0)) ] | join(strenv(YQ_SEP)) ), ( $rules | to_entries | .[] | .key as $ri | .value | ((select(kind == "map") | .http | select(kind == "map") | .paths | select(kind == "seq")) // []) | .[] | select(kind == "map") | (((.backend | select(kind == "map") | has("resource")) // false) | tostring) as $hr | (((.backend | select(kind == "map") | .service | select(kind == "map") | .port | select(kind == "map") | has("number")) // false) | tostring) as $hn | [ "H", $n, ($ri | tostring), ((.path // null) | to_json(0)), ((.pathType // null) | to_json(0)), (((.backend | select(kind == "map") | .service | select(kind == "map") | .name) // "-") | tostring), (((.backend | select(kind == "map") | .service | select(kind == "map") | .port | select(kind == "map") | .name) // "-") | tostring), $hn, $hr ] | join(strenv(YQ_SEP)) ) )'
# Middleware: W(이름 · apiVersion · spec 키(정렬 · 쉼표) · stripPrefix.prefixes JSON)
# shellcheck disable=SC2016  # $s·$sk·$pf 는 yq 변수다
YQ_AP_MW='select(kind == "map") | select(((.kind // "") | tostring) == "Middleware") | ((.spec | select(kind == "map")) // {}) as $s | (($s | keys | map(tostring) | sort) | join(",")) as $sk | (($s | select(has("stripPrefix")) | .stripPrefix | select(kind == "map") | select(has("prefixes")) | .prefixes | to_json(0)) // "null") as $pf | [ "W", (((.metadata | select(kind == "map") | .name) // "-") | tostring), ((.apiVersion // "-") | tostring), $sk, $pf ] | join(strenv(YQ_SEP))'
# 14.5 — A 객체(kind · 이름 · argocd.argoproj.io/hook 유무 · 그 값 JSON · helm.sh/hook으로 시작하는 어노테이션 키 JSON 목록)
# shellcheck disable=SC2016  # $a·$hk·$hh·$hv 는 yq 변수다
YQ_AP_HOOK='explode(.) | select(kind == "map") | ((.metadata | select(kind == "map") | .annotations | select(kind == "map")) // {}) as $a | (($a | keys | map(tostring)) | map(select(test("^helm\\.sh/hook"))) | to_json(0)) as $hk | (($a | has("argocd.argoproj.io/hook")) | tostring) as $hh | (($a | select(has("argocd.argoproj.io/hook")) | .["argocd.argoproj.io/hook"] | to_json(0)) // "null") as $hv | [ "A", ((.kind // "-") | tostring), (((.metadata | select(kind == "map") | .name) // "-") | tostring), $hh, $hv, $hk ] | join(strenv(YQ_SEP))'
# 14.0 — 앱 Application의 꼴: P(이름 · metadata.namespace · finalizers JSON · spec 키(정렬 · 쉼표) · project · source.path · destination JSON(sort_keys) ·
#   destination.name 유무 · syncPolicy JSON(sort_keys) · managedNamespaceMetadata 유무 · retry 유무 · syncOptions JSON)
# shellcheck disable=SC2016  # $m·$s·$sk·$fz·$dn·$ds·$mn·$rt·$so·$sp 는 yq 변수다
YQ_AP_APP='explode(.) | select(kind == "map") | select(((.kind // "") | tostring) == "Application") | ((.metadata | select(kind == "map")) // {}) as $m | ((.spec | select(kind == "map")) // {}) as $s | (($s | keys | map(tostring) | sort) | join(",")) as $sk | (($m | select(has("finalizers")) | .finalizers | to_json(0)) // "null") as $fz | ((($s | select(has("destination")) | .destination | select(kind == "map") | has("name")) // false) | tostring) as $dn | (($s | select(has("destination")) | .destination | sort_keys(..) | to_json(0)) // "null") as $ds | ((($s | select(has("syncPolicy")) | .syncPolicy | select(kind == "map") | has("managedNamespaceMetadata")) // false) | tostring) as $mn | ((($s | select(has("syncPolicy")) | .syncPolicy | select(kind == "map") | has("retry")) // false) | tostring) as $rt | (($s | select(has("syncPolicy")) | .syncPolicy | select(kind == "map") | select(has("syncOptions")) | .syncOptions | to_json(0)) // "null") as $so | (($s | select(has("syncPolicy")) | .syncPolicy | sort_keys(..) | to_json(0)) // "null") as $sp | [ "P", ((($m | select(has("name")) | .name) // "-") | tostring), ((($m | select(has("namespace")) | .namespace) // "-") | tostring), $fz, $sk, ((($s | select(has("project")) | .project) // "-") | tostring), ((($s | select(has("source")) | .source | select(kind == "map") | select(has("path")) | .path) // "-") | tostring), $ds, $dn, $sp, $mn, $rt, $so ] | join(strenv(YQ_SEP))'
# 14.0 — 렌더의 CustomResourceDefinition: R(group · kind · scope)
YQ_AP_CRD='select(kind == "map") | select(((.kind // "") | tostring) == "CustomResourceDefinition") | [ "R", (((.spec | select(kind == "map") | .group) // "-") | tostring), (((.spec | select(kind == "map") | .names | select(kind == "map") | .kind) // "-") | tostring), (((.spec | select(kind == "map") | .scope) // "-") | tostring) ] | join(strenv(YQ_SEP))'
# 13.7 — AppProject(argoproj.io/…): Q(이름 · ns · destinations JSON(sort_keys) · clusterResourceWhitelist JSON · 허용 목록 키 유무 · 금지 목록 키 유무) ·
#   G 목록 항목(이름 · white|black · group(없으면 빈 글자) · kind)
# shellcheck disable=SC2016  # $n·$ns·$s·$hw·$hb·$ds·$cw 는 yq 변수다
YQ_AP_PROJ='select(kind == "map") | select(((.kind // "") | tostring) == "AppProject") | select(((.apiVersion // "") | tostring) | test("^argoproj\\.io/")) | (((.metadata | select(kind == "map") | .name) // "-") | tostring) as $n | (((.metadata | select(kind == "map") | .namespace) // "-") | tostring) as $ns | ((.spec | select(kind == "map")) // {}) as $s | (($s | has("namespaceResourceWhitelist")) | tostring) as $hw | (($s | has("namespaceResourceBlacklist")) | tostring) as $hb | (($s | select(has("destinations")) | .destinations | sort_keys(..) | to_json(0)) // "null") as $ds | (($s | select(has("clusterResourceWhitelist")) | .clusterResourceWhitelist | to_json(0)) // "null") as $cw | ( ( [ "Q", $n, $ns, $ds, $cw, $hw, $hb ] | join(strenv(YQ_SEP)) ), ( (($s | select(has("namespaceResourceWhitelist")) | .namespaceResourceWhitelist | select(kind == "seq")) // []) | .[] | [ "G", $n, "white", (((select(kind == "map") | .group) // "") | tostring), (((select(kind == "map") | .kind) // "-") | tostring) ] | join(strenv(YQ_SEP)) ), ( (($s | select(has("namespaceResourceBlacklist")) | .namespaceResourceBlacklist | select(kind == "seq")) // []) | .[] | [ "G", $n, "black", (((select(kind == "map") | .group) // "") | tostring), (((select(kind == "map") | .kind) // "-") | tostring) ] | join(strenv(YQ_SEP)) ) )'
# 14.8 — kustomization 1개: K(helmCharts 유무 · secretGenerator 유무) · N 목록 필드가 목록이 아님(필드 · 태그 — null은 빈 목록과 같다) · L 경로 항목(필드 ·
#   항목 JSON · 구조 — generators · transformers · validators · patchesStrategicMerge의 항목은 문자열을 YAML로 읽은 노드 종류(scalar · map · seq),
#   문자열이 아니면 그 항목의 종류, 그 밖의 필드는 -: kustomize 5.8.1은 이 항목을 리소스 YAML로 읽어 되면 인라인 설정으로 쓴다(kusttarget.go
#   configureExternalTransformers — 줄바꿈 여부로 가르지 않는다). has()를 쓰는 가지(K · N · openapi)를 traverse하는 가지(L)보다 앞에 둔다
# shellcheck disable=SC2016  # $hh·$hs·$ho·$f·$g 는 yq 변수다
YQ_AP_KPATHS='explode(.) | select(kind == "map") | (has("helmCharts") | tostring) as $hh | (has("secretGenerator") | tostring) as $hs | (has("openapi") | tostring) as $ho | ( ( [ "K", $hh, $hs ] | join(strenv(YQ_SEP)) ), ( ["resources", "components", "bases", "crds", "generators", "transformers", "validators", "patchesStrategicMerge", "configurations"][] as $f | select(has($f)) | .[$f] | select(kind != "seq" and tag != "!!null") | [ "N", $f, tag ] | join(strenv(YQ_SEP)) ), ( select($ho == "true") | .openapi | select(kind == "map") | select(has("path")) | [ "L", "openapi.path", (.path | to_json(0)), "-" ] | join(strenv(YQ_SEP)) ), ( ["resources", "components", "bases", "crds", "generators", "transformers", "validators", "patchesStrategicMerge", "configurations"][] as $f | ((.[$f] | select(kind == "seq")) // []) | .[] | [ "L", $f, to_json(0), ((select($f == "generators" or $f == "transformers" or $f == "validators" or $f == "patchesStrategicMerge") | ((select(tag == "!!str") | from_yaml | kind) // kind)) // "-") ] | join(strenv(YQ_SEP)) ), ( ["patches", "patchesJson6902", "replacements"][] as $f | ((.[$f] | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(has("path")) | [ "L", ($f + ".path"), (.path | to_json(0)), "-" ] | join(strenv(YQ_SEP)) ), ( ["configMapGenerator", "secretGenerator"][] as $g | ((.[$g] | select(kind == "seq")) // []) | .[] | select(kind == "map") | ( ( ((.files | select(kind == "seq")) // []) | .[] | [ "L", ($g + ".files"), to_json(0), "-" ] | join(strenv(YQ_SEP)) ), ( ((.envs | select(kind == "seq")) // []) | .[] | [ "L", ($g + ".envs"), to_json(0), "-" ] | join(strenv(YQ_SEP)) ), ( select(has("env")) | [ "L", ($g + ".env"), (.env | to_json(0)), "-" ] | join(strenv(YQ_SEP)) ) ) ) )'
# 11.7 — kustomization 1개(explode 없이 — 앵커 · 별칭을 본다): 문서마다 D(문서 번호 · 노드 종류 · 태그) · 최상위 키마다 K(문서 번호 · 키 JSON ·
#   키 태그 — keys[]는 키 노드를 그대로 준다: to_entries는 별칭 키를 풀어 버린다) · F(문서 번호 · 앵커 수 · 별칭 수 · 명시 태그 수 · 사용자 태그 수 ·
#   병합 키 수 — 값 노드(..)와 모든 맵의 키 노드를 함께 센다) · N(재검토 G1B-4 — 문서 번호 · 최상위 키 JSON · 항목 번호(맵이면 -) · 직속 키 JSON ·
#   키 태그: 최상위 값이 맵이면 그 키, 맵의 목록이면 항목마다 그 키 — 어느 자리가 구조체인지는 셸이 KUST_NESTED로 고른다). 최상위 키는 keys | unique로
#   한 번씩 — 같은 키가 둘이면 yq는 뒤의 값을 준다(kustomize와 같다 · 중복은 K 행이 FAIL로 센다). document_index 바인딩은 괄호로 네 가지 모두를
#   감싼다(`,`가 `|`보다 느슨하다)
# shellcheck disable=SC2016  # $d·$k·$kj·$v·$i 는 yq 변수다
YQ_KUST_KEYS='document_index as $d | ( ( [ "D", ($d | tostring), kind, tag ] | join(strenv(YQ_SEP)) ), ( select(kind == "map") | keys[] | [ "K", ($d | tostring), to_json(0), tag ] | join(strenv(YQ_SEP)) ), ( [ "F", ($d | tostring), ([ (.. | select(anchor != "")), (.. | select(kind == "map") | keys[] | select(anchor != "")) ] | length | tostring), ([ (.. | select(kind == "alias")), (.. | select(kind == "map") | keys[] | select(kind == "alias")) ] | length | tostring), ([ (.. | select(style == "tagged")), (.. | select(kind == "map") | keys[] | select(style == "tagged")) ] | length | tostring), ([ (.. | select(kind != "alias" and tag != "" and (tag | test("^!!") | not))), (.. | select(kind == "map") | keys[] | select(kind != "alias" and tag != "" and (tag | test("^!!") | not))) ] | length | tostring), ([ .. | select(kind == "map") | keys[] | select(tag == "!!merge") ] | length | tostring) ] | join(strenv(YQ_SEP)) ), ( select(kind == "map") | (keys | unique | .[]) as $k | ($k | to_json(0)) as $kj | .[$k] as $v | ( ( $v | select(kind == "map") | keys[] | [ "N", ($d | tostring), $kj, "-", to_json(0), tag ] | join(strenv(YQ_SEP)) ), ( $v | select(kind == "seq") | to_entries[] | .key as $i | .value | select(kind == "map") | keys[] | [ "N", ($d | tostring), $kj, ($i | tostring), to_json(0), tag ] | join(strenv(YQ_SEP)) ) ) ) )'
# 14.8(tests 범위) · 14.9 — kustomization 1개의 모양(explode 없이): 모든 노드마다 C(문서 번호 · 경로 JSON(path | to_json — 키는 JSON 이스케이프) · 노드
#   종류 · 태그 — 뿌리는 경로 []) · 모든 맵의 키마다 Y(문서 번호 · 그 맵의 경로 JSON · 키 JSON · 키 태그). 같은 키가 둘이면 ..는 뒤의 값만 내려간다
#   (kustomize와 같다 — 중복은 11.7이 FAIL로 센다). 어느 자리에 맵 · 목록이 올 수 있는지 · 그 자리의 키 집합은 셸이 판정한다(ap_kust_shape)
# shellcheck disable=SC2016  # $d·$p 는 yq 변수다
YQ_KUST_TREE='document_index as $d | ( ( .. | [ "C", ($d | tostring), (path | to_json(0)), kind, tag ] | join(strenv(YQ_SEP)) ), ( .. | select(kind == "map") | (path | to_json(0)) as $p | keys[] | [ "Y", ($d | tostring), $p, to_json(0), tag ] | join(strenv(YQ_SEP)) ) )'

yq_lines() { # <expr> <file> — 빈 줄 제거·CR 제거. 실패 시 비영 상태
  yq -N "$1" "$2" | tr -d '\r' | sed '/^[[:space:]]*$/d'
}

# 원본(source) 목록: 파일 + (kustomize가 있으면) 각 kustomization의 렌더링 결과.
#   SRC_PATH  = 위치 판정에 쓰는 ROOT 기준 경로(파일 경로 또는 kustomization 디렉터리)
#   SRC_LABEL = 사람용 표시  SRC_KIND = file|rendered  SRC_CONTENT = 렌더링 결과(rendered만)
SRC_N=0
declare -a SRC_PATH=() SRC_LABEL=() SRC_KIND=() SRC_CONTENT=()
add_src() { SRC_PATH[SRC_N]=$1; SRC_LABEL[SRC_N]=$2; SRC_KIND[SRC_N]=$3; SRC_CONTENT[SRC_N]=${4:-}; SRC_N=$((SRC_N + 1)); }
src_extract() { # <idx> <expr>
  local i=$1 expr=$2
  if [[ ${SRC_KIND[$i]} == file ]]; then
    yq -N "$expr" "$ROOT/${SRC_PATH[$i]}"
  else
    printf '%s\n' "${SRC_CONTENT[$i]}" | yq -N "$expr"
  fi | tr -d '\r' | sed '/^[[:space:]]*$/d'
}
# collect_rows <expr> <code> <all|file> [경로 정규식] → 전역 ROWS ("idx<US>행" 줄들). yq 실패는 FAIL 기록
ROWS=''
collect_rows() {
  local expr=$1 code=$2 scope=$3 pathre=${4:-} i rows line
  ROWS=''
  for ((i = 0; i < SRC_N; i++)); do
    [[ $scope == all || ${SRC_KIND[$i]} == file ]] || continue
    if [[ -n $pathre ]]; then [[ ${SRC_PATH[$i]} =~ $pathre ]] || continue; fi
    if ! rows=$(src_extract "$i" "$expr"); then
      fail "$code" "yq 추출 실패: ${SRC_LABEL[$i]}"
      continue
    fi
    [[ -n $rows ]] || continue
    while IFS= read -r line; do
      ROWS+="${i}${YQ_SEP}${line}"$'\n'
    done < <(printf '%s\n' "$rows")
  done
}

# -----------------------------------------------------------------------------
# 시작: 도구 · 파일 수집 · YAML 파싱  (--only-author 모드는 이 절을 통째로 건너뛴다 — 도구 설치 여부와 무관하게 판정한다)
# -----------------------------------------------------------------------------
printf 'platform-gitops validate — 대상: %s\n' "$ROOT"
if [[ $ONLY_AUTHOR == 1 ]]; then
  # 실행은 맨 아래 「실행」 절(검사 6 하나 + 별도 문구의 요약). 여기서는 모드만 알린다
  printf '모드: --only-author — 작성자 검사만 실행(검사 6). 도구 확인·파일 수집·다른 검사(0–5 · 7–13)는 하지 않는다 — 이 결과는 전체 검사 통과가 아니다\n'
else
  if [[ $SKIP_TOOLS == 1 ]]; then
    printf '모드: VALIDATE_SKIP_TOOLS=1 (없는 도구가 필요한 검사는 SKIP — CI 기준 불완전)\n'
  fi

  header 0 "도구 · 파일 수집 · YAML 파싱"
  for t in yq kustomize kubeconform gitleaks helm; do
    detect_tool "$t"
    if [[ ${TOOL_OK[$t]} == 1 ]]; then
      printf '  도구 %-12s 있음  %s\n' "$t" "$(tool_version "$t")"
    else
      printf '  도구 %-12s 없음  (설치: %s)\n' "$t" "${TOOL_HINT[$t]}"
    fi
  done

  # kubeconform 공통 인자. -schema-location 순서(T053 · 계약 §validate.yml 1) = default(내장 쿠버네티스 API) → CRD 파생 스키마(CRD_SCHEMA_DIR — 검사 1 패스 1.5가
  #   렌더 CRD에서 채운다 · DATREE_SCHEMA 아래 주석) → datreeio 카탈로그(렌더에 없는 kind의 폴백). 파생 디렉터리는 저장소 밖 임시 경로(mktemp · EXIT trap으로 삭제).
  #   생성 실패 시 그 위치 없이(datreeio만으로) 진행하고 줄로 드러낸다 — 그러면 렌더 CRD가 받는 값을 카탈로그 사본이 거부하는 거짓 음성이 다시 날 수 있다(막는 쪽).
  #   스키마 캐시는 저장소 밖 임시 경로(카탈로그를 실행마다 다시 받지 않도록) — 생성 실패 시 캐시 없이 진행
  KC_ARGS=(-strict -ignore-missing-schemas -summary -kubernetes-version "$K8S_VERSION" -schema-location default)
  if [[ ${TOOL_OK[kubeconform]} == 1 ]]; then
    if CRD_SCHEMA_DIR=$(mktemp -d "${TMPDIR:-/tmp}/validate-crd-schemas.XXXXXX" 2>/dev/null) && [[ -d $CRD_SCHEMA_DIR ]]; then
      trap crd_schema_cleanup EXIT
      KC_ARGS+=(-schema-location "$CRD_SCHEMA_DIR/$CRD_SCHEMA_TMPL")
      printf '  kubeconform CRD 파생 스키마 디렉터리: %s (검사 1이 렌더 CRD에서 채운다 · datreeio보다 앞 · 실행 뒤 삭제)\n' "$CRD_SCHEMA_DIR"
    else
      CRD_SCHEMA_DIR=''
      printf '  kubeconform CRD 파생 스키마 디렉터리 생성 실패(%s) — 렌더 CRD 파생 없이 datreeio 카탈로그만으로 실행\n' "${TMPDIR:-/tmp}/validate-crd-schemas.XXXXXX"
    fi
  fi
  KC_ARGS+=(-schema-location "$DATREE_SCHEMA")
  if [[ ${TOOL_OK[kubeconform]} == 1 ]]; then
    if mkdir -p "$KUBECONFORM_CACHE" 2>/dev/null; then
      KC_ARGS+=(-cache "$KUBECONFORM_CACHE")
      printf '  kubeconform 스키마 캐시: %s\n' "$KUBECONFORM_CACHE"
    else
      printf '  kubeconform 스키마 캐시 디렉터리 생성 실패(%s) — 캐시 없이 실행\n' "$KUBECONFORM_CACHE"
    fi
  fi

  mapfile -t YAML_FILES < <(find "$ROOT" -type f \( -name '*.yaml' -o -name '*.yml' \) \
    -not -path '*/.git/*' -not -path "$ROOT/tests/*" -not -path '*/charts/*' | LC_ALL=C sort)
  mapfile -t KUST_FILES < <(find "$ROOT" -type f \( -name 'kustomization.yaml' -o -name 'kustomization.yml' -o -name 'Kustomization' \) \
    -not -path '*/.git/*' -not -path "$ROOT/tests/*" -not -path '*/charts/*' | LC_ALL=C sort)
  printf '  YAML 파일 %d개, kustomization %d개 (tests/·.git/·charts/ 제외)\n' "${#YAML_FILES[@]}" "${#KUST_FILES[@]}"

  for f in "${YAML_FILES[@]}"; do
    add_src "$(rel "$f")" "$(rel "$f")" file
  done

  if [[ ${TOOL_OK[yq]} == 1 ]]; then
    fails_before=$N_FAIL
    for f in "${YAML_FILES[@]}"; do
      if ! yq -N 'true' "$f" >/dev/null 2>&1; then
        fail "0 YAML" "파싱 실패: $(rel "$f")"
      fi
    done
    finish_group "0 YAML" "YAML ${#YAML_FILES[@]}개 파싱" "$fails_before"
  else
    need_tool "0 YAML" yq || true
  fi
fi

# -----------------------------------------------------------------------------
# 검사 12 사전 판정(12.1–12.3) — 검사 1 **전에** 돈다. 출력하지 않고 결과만 모은다(FAIL·PASS 줄은 check_12_helm이 검사 번호 순서대로 찍는다).
#   허용하지 않은 출처에서 차트를 받아 오는 것 자체가 막아야 할 일이다: 걸린 kustomization은 검사 1이 렌더하지 않는다(`1 KUST` FAIL로 남는다).
#   대상 = 모든 kustomization(KUST_FILES) + 그것들이 base(resources·bases·components)나 generators·transformers로 끌어오는 로컬
#   kustomization(파일 열거 밖 — tests/·charts/ 아래 — 도 포함): `kustomize build --enable-helm`은 끌려온 kustomization의 helmCharts도
#   같은 빌드에서 인플레이트한다. 끌려온 쪽이 걸리면 끌어온 쪽도 렌더하지 않는다(전파 — 사유 `base <디렉터리>`).
#   generators·transformers가 부르는 로컬 파일이 kind: HelmChartInflationGenerator이면 그 kustomization도 걸린다(12.3 — --enable-helm
#   빌드는 레거시 생성기로 허용 목록 밖의 차트를 받는다. --enable-helm 없는 빌드는 kustomize가 "must specify --enable-helm"으로 멈춘다).
#   원격 base(URL · git@)는 따라가지 않는다 — 그 내용은 저장소 밖이다(tests/README.md 「검사 12가 보지 않는 것」).
# -----------------------------------------------------------------------------
declare -A HELM_BLOCK=() HELM_NCH=() HELM_ALLOW=()   # 걸린 kustomization(절대 경로) → 사유 · kustomization → helmCharts 항목 수 · 허용 목록
HELM_F1=(); HELM_F2=(); HELM_F3=()                    # 코드별 FAIL 메시지(check_12_helm이 찍는다)
HELM_USE=''; HELM_NENT=0; HELM_NKUST=0; HELM_NEXTRA=0; HELM_NUSER=0
helm_block() { # <kustomization 절대 경로> <사유> — 사유는 " · "로 잇고 같은 사유는 한 번만
  local cur=${HELM_BLOCK[$1]:-}
  [[ " · $cur · " == *" · $2 · "* ]] || HELM_BLOCK[$1]="${cur:+$cur · }$2"
}
helm_uses() { # <kustomization 절대 경로> — helmCharts 항목이 1개 이상이면 0 · 없으면 1 · 읽지 못하면 2(사전 판정 값이 있으면 그것을 쓴다)
  local n=${HELM_NCH[$1]:-}
  if [[ -z $n ]]; then
    n=$(yq -N "$YQ_HELM_COUNT" "$1" 2>/dev/null | tr -d '\r') || return 2
  fi
  [[ $n =~ ^[0-9]+$ ]] || return 2
  [[ $n -gt 0 ]]
}
helm_src_scan() {
  [[ ${TOOL_OK[yq]:-0} == 1 ]] || return 0   # yq가 없으면 검사 12가 need_tool로 SKIP/FAIL한다(여기서는 판정하지 못한다)
  local c r kf rk kdir out gen typ n hn nm hr rp hv ver nk x ref dep changed
  local -a queue=()
  local -A seen=() listed=() deps=()
  while read -r c r; do
    [[ -n $c ]] || continue
    HELM_ALLOW[$c]=$r
  done <<< "$HELM_CHART_TABLE"
  for kf in "${KUST_FILES[@]}"; do listed[$kf]=1; queue+=("$kf"); done
  while [[ ${#queue[@]} -gt 0 ]]; do
    kf=${queue[0]}; queue=("${queue[@]:1}")
    [[ -z ${seen[$kf]:-} ]] || continue
    seen[$kf]=1; HELM_NKUST=$((HELM_NKUST + 1))
    [[ -n ${listed[$kf]:-} ]] || HELM_NEXTRA=$((HELM_NEXTRA + 1))
    rk=$(rel "$kf"); kdir=$(dirname "$rk"); [[ $kdir != . ]] || kdir=''
    HELM_NCH[$kf]=0
    if ! out=$(yq -N "$YQ_HELM_SCAN" "$kf" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
      HELM_F1+=("$rk: yq로 읽지 못했다 — 차트 출처를 판정할 수 없다(fail-closed · 검사 1은 렌더하지 않는다)")
      helm_block "$kf" 12.1
      continue
    fi
    nk=0
    # K행: n=helmGlobals 유무 hn=helmChartInflationGenerator 유무 nm=helmCharts 태그 · E행: n=번호 hn=name 유무 nm=name hr=repo 유무
    #   rp=repo hv=version 유무 ver=version · G·B행: n=항목
    while IFS="$YQ_SEP" read -r typ n hn nm hr rp hv ver; do
      case $typ in
        K)
          nk=$((nk + 1))
          if [[ $n == true ]]; then
            HELM_F3+=("$rk: 최상위 키 'helmGlobals' 금지 — helmCharts 밖의 차트 설정(전역 chartHome·configHome · 레거시 생성기)은 허용 목록 대조와 인플레이트 캐시 자리(12.5)를 벗어난다")
            helm_block "$kf" 12.3
          fi
          if [[ $hn == true ]]; then
            HELM_F3+=("$rk: 최상위 키 'helmChartInflationGenerator' 금지 — helmCharts 밖의 차트 설정(전역 chartHome·configHome · 레거시 생성기)은 허용 목록 대조와 인플레이트 캐시 자리(12.5)를 벗어난다")
            helm_block "$kf" 12.3
          fi
          case $nm in
            none|'!!seq'|'!!null') ;;
            *) HELM_F1+=("$rk: helmCharts가 목록이 아니다(태그 $nm) — 항목을 판정할 수 없다(fail-closed)"); helm_block "$kf" 12.1 ;;
          esac ;;
        E)
          HELM_NENT=$((HELM_NENT + 1)); HELM_NCH[$kf]=$((${HELM_NCH[$kf]} + 1))
          if [[ $hn != true || -z $nm ]]; then
            x="$rk helmCharts #$n"
            HELM_F1+=("$x: name 없음 — (이름, 저장소) 쌍을 허용 목록과 대조할 수 없다")
            helm_block "$kf" 12.1
          else
            x="$rk helmCharts #$n '$nm'"
            if [[ $hr != true || -z $rp ]]; then
              HELM_F1+=("$x: repo 없음 — repo 없는 항목(<kustomization>/charts/ 아래의 로컬 차트를 그대로 쓴다)은 금지")
              helm_block "$kf" 12.1
            elif [[ -z ${HELM_ALLOW[$nm]+set} ]]; then
              HELM_F1+=("$x: repo '$rp' — (이름, 저장소) 쌍이 허용 목록에 없다(새 차트는 계약 표에 행을 더하는 계약 변경으로 시작한다)")
              helm_block "$kf" 12.1
            elif [[ $rp != "${HELM_ALLOW[$nm]}" ]]; then
              HELM_F1+=("$x: repo '$rp' ≠ 허용 목록의 '${HELM_ALLOW[$nm]}'(이름·저장소 쌍 — 글자 단위 정확 일치: 대소문자·끝의 '/' 포함)")
              helm_block "$kf" 12.1
            else
              HELM_USE+="${HELM_USE:+ · }${kdir:-.} → $nm"
            fi
          fi
          if [[ $hv != true ]]; then
            HELM_F2+=("$x: version 없음 — 없으면 kustomize가 받는 시점의 최신 차트를 쓴다(값은 표로 고정하지 않지만 있어야 한다)")
            helm_block "$kf" 12.2
          elif [[ -z $ver ]]; then
            HELM_F2+=("$x: version이 빈 값 — 없으면 kustomize가 받는 시점의 최신 차트를 쓴다(값은 표로 고정하지 않지만 있어야 한다)")
            helm_block "$kf" 12.2
          fi ;;
        G|B)
          # 원격(URL · git@)은 따라가지 않는다. 절대 경로와 저장소 밖 경로는 건너뛴다(base 항목은 7.3이 위치 판정 불가로 FAIL한다)
          case $n in *://*|git@*|/*) continue ;; esac
          r=$(norm_rel "$kdir" "$n")
          [[ -n $r ]] || continue
          if [[ -d "$ROOT/$r" ]]; then
            ref=$(kust_file_in "$ROOT/$r") || continue
            deps[$kf]+="$ref"$'\n'
            [[ -n ${seen[$ref]:-} ]] || queue+=("$ref")
          elif [[ $typ == G && -f "$ROOT/$r" ]]; then
            # 풀어 읽지 못하는 파일은 레거시 생성기인지 판정할 수 없다 — 조용히 지나가지 않는다(fail-closed · YQ_LEGACY_GEN 주석)
            if ! gen=$(yq -N "$YQ_LEGACY_GEN" "$ROOT/$r" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
              HELM_F3+=("$rk: generators·transformers 항목 '$n'(→ $r)를 yq로 풀어 읽지 못했다 — 레거시 생성기(kind: HelmChartInflationGenerator)인지 판정할 수 없다(fail-closed · 앵커·병합 키를 풀 수 없거나 YAML로 읽히지 않는다)")
              helm_block "$kf" 12.3
            elif [[ -n $gen ]]; then
              HELM_F3+=("$rk: generators·transformers 항목 '$n'(→ $r)가 kind: HelmChartInflationGenerator — 레거시 생성기 금지(helmCharts 허용 목록 밖에서 차트를 받는다)")
              helm_block "$kf" 12.3
            fi
          fi ;;
        *)
          HELM_F1+=("$rk: yq 추출 행을 해석할 수 없다(종류 '$typ' — 값에 줄바꿈 등) — fail-closed")
          helm_block "$kf" 12.1 ;;
      esac
    done <<< "$out"
    if [[ $nk -ne 1 ]]; then
      HELM_F1+=("$rk: 최상위 문서 ${nk}개 — kustomization은 문서 하나여야 한다(판정할 수 없다 — fail-closed)")
      helm_block "$kf" 12.1
    fi
    [[ ${HELM_NCH[$kf]} -eq 0 ]] || HELM_NUSER=$((HELM_NUSER + 1))
  done
  # 전파(고정점까지) — 걸린 kustomization을 끌어오는 kustomization도 렌더하지 않는다
  changed=1
  while [[ $changed == 1 ]]; do
    changed=0
    for kf in "${!seen[@]}"; do
      [[ -z ${HELM_BLOCK[$kf]:-} ]] || continue
      while IFS= read -r dep; do
        [[ -n $dep && -n ${HELM_BLOCK[$dep]:-} ]] || continue
        helm_block "$kf" "base $(dirname "$(rel "$dep")")"
        changed=1
        break
      done <<< "${deps[$kf]:-}"
    done
  done
}

# -----------------------------------------------------------------------------
# 검사 1 — kustomize build + kubeconform (렌더링 결과는 이후 검사에도 원본으로 추가)
#   (T053 · 계약 §validate.yml 1) 두 패스: 패스 1 = 모든 kustomization을 렌더해 add_src로 모은다(kubeconform은 아직) → 패스 1.5 = 모인 렌더의
#   CustomResourceDefinition에서 스키마 파생(derive_crd_schemas → CRD_SCHEMA_DIR) → 패스 2 = 렌더마다 kubeconform(KC_ARGS: default → 파생 → datreeio).
#   한 패스였다면 CRD를 설치하는 kustomization보다 먼저 렌더된 CR이 파생 스키마를 보지 못한다. 검사 1b는 같은 KC_ARGS를 쓰므로 검사 1 뒤에 돈다(「실행」 절)
# -----------------------------------------------------------------------------
# 패스 1.5의 yq 추출 — 렌더의 CRD 문서마다 spec.versions[] 항목 하나가 한 행: group · kind · version · openAPIV3Schema(compact JSON · to_json(0)) 또는 "-"
#   (스키마 없는 버전). 렌더를 한 번만 파싱한다(버전마다 다시 파싱하지 않는다 — Windows 로컬의 프로세스 생성 비용). 렌더는 kustomize가 새로 직렬화한
#   출력이라 별칭이 없다(YQ_DOCS 주석) — explode 없이 읽는다. 맵이 아닌 문서·spec·names·versions 항목은 select로 건너뛴다. compact JSON 한 줄에는 US(0x1f)가
#   들어갈 수 없으므로(JSON은 제어 문자를 \u001f로 이스케이프한다) 4번째 필드가 행의 나머지 전부다. 선택되지 않은 문서의 빈 줄은 src_extract가 지운다
# shellcheck disable=SC2016  # $g·$k 는 yq 변수다
YQ_CRD_SCHEMAS='select(kind == "map") | select(((.kind // "") | tostring) == "CustomResourceDefinition") | (((.spec | select(kind == "map") | .group) // "-") | tostring) as $g | (((.spec | select(kind == "map") | .names | select(kind == "map") | .kind) // "-") | tostring) as $k | (((.spec | select(kind == "map") | .versions) | select(kind == "seq")) // [])[] | select(kind == "map") | [ $g, $k, ((.name // "-") | tostring), ((.schema | select(kind == "map") | .openAPIV3Schema | select(kind == "map") | to_json(0)) // "-") ] | join(strenv(YQ_SEP))'
# 파일 이름에 쓰는 세 값의 모양(파일시스템 안전 — 셸이 행마다 확인하고 아니면 WARN으로 건너뛴다). version은 K8s가 DNS 라벨만 요구하므로 v1·v1beta1 밖도 허용
RE_CRD_GROUP='^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$'
RE_CRD_KIND='^[A-Za-z][A-Za-z0-9]*$'
RE_CRD_VERSION='^[a-z0-9]([a-z0-9-]*[a-z0-9])?$'
derive_crd_schemas() { # <SRC 인덱스>... — 패스 1.5. 요약 한 줄을 찍는다(수는 트리마다 다르므로 자기검사는 어구 `CRD 스키마 파생:`만 단언한다)
  local i rows g k v s path target ncrd=0 nfile=0 nskip=0 nbad=0 ndup=0
  local -A seen_crd=() seen_group=() file_src=()
  if [[ -z $CRD_SCHEMA_DIR ]]; then
    printf '  CRD 스키마 파생 건너뜀 — 임시 디렉터리 없음(검사 0의 생성 실패 줄) · kubeconform은 datreeio 카탈로그만 본다\n'
    return 0
  fi
  if [[ ${TOOL_OK[yq]:-0} != 1 ]]; then
    printf '  CRD 스키마 파생 건너뜀 — 도구 없음(yq) · kubeconform은 datreeio 카탈로그만 본다\n'
    return 0
  fi
  for i in "$@"; do
    if ! rows=$(src_extract "$i" "$YQ_CRD_SCHEMAS"); then
      fail "1 KUST" "CRD 스키마 파생 실패(yq 추출): ${SRC_LABEL[$i]}"
      continue
    fi
    [[ -n $rows ]] || continue
    while IFS=$YQ_SEP read -r g k v s; do
      if [[ ! $g =~ $RE_CRD_GROUP || ! $k =~ $RE_CRD_KIND || ! $v =~ $RE_CRD_VERSION || -z $s ]]; then
        nbad=$((nbad + 1))
        warn "1 KUST" "CRD 스키마 파생 건너뜀: ${SRC_LABEL[$i]} CRD group='$g' kind='$k' version='$v' — 이름 형식이 아니거나 행 모양 이상(파일로 쓰지 않는다)"
        continue
      fi
      if [[ -z ${seen_crd[$g/$k]:-} ]]; then seen_crd[$g/$k]=1; ncrd=$((ncrd + 1)); fi
      if [[ $s == - ]]; then nskip=$((nskip + 1)); continue; fi
      if [[ $s != \{* ]]; then
        nbad=$((nbad + 1))
        warn "1 KUST" "CRD 스키마 파생 건너뜀: ${SRC_LABEL[$i]} CRD $g/$k 버전 $v — openAPIV3Schema가 JSON 객체로 읽히지 않는다"
        continue
      fi
      path="$g/${k,,}_$v.json"; target="$CRD_SCHEMA_DIR/$path"
      if [[ -f $target ]]; then
        # 같은 경로가 두 번(두 컴포넌트가 같은 CRD를 렌더) — 내용이 같으면 무시, 다르면 WARN(어느 두 렌더인지) · 먼저 나온 것을 쓴다
        if [[ $s == "$(< "$target")" ]]; then
          ndup=$((ndup + 1))
        else
          warn "1 KUST" "CRD 스키마 충돌: $path — ${file_src[$path]:-?}와 ${SRC_LABEL[$i]}의 openAPIV3Schema가 다르다(먼저 나온 ${file_src[$path]:-?}의 것을 쓴다)"
        fi
        continue
      fi
      if [[ -z ${seen_group[$g]:-} ]]; then
        if ! mkdir -p "$CRD_SCHEMA_DIR/$g" 2>/dev/null; then
          fail "1 KUST" "CRD 스키마 파생 실패(디렉터리 생성): $CRD_SCHEMA_DIR/$g"
          continue
        fi
        seen_group[$g]=1
      fi
      if ! printf '%s\n' "$s" > "$target"; then
        fail "1 KUST" "CRD 스키마 파생 실패(파일 쓰기): $target"
        continue
      fi
      file_src[$path]=${SRC_LABEL[$i]}
      nfile=$((nfile + 1))
    done < <(printf '%s\n' "$rows")
  done
  local extra=''
  [[ $nskip -eq 0 ]] || extra+=" · openAPIV3Schema 없는 버전 ${nskip}개 건너뜀"
  [[ $ndup -eq 0 ]] || extra+=" · 같은 스키마 중복 ${ndup}개 무시"
  [[ $nbad -eq 0 ]] || extra+=" · 모양 이상 ${nbad}개 건너뜀(WARN)"
  printf '  CRD 스키마 파생: CRD %d개 → 스키마 파일 %d개(그룹 %d개)%s — kubeconform 1순위 · 렌더에 없는 kind는 datreeio 폴백\n' \
    "$ncrd" "$nfile" "${#seen_group[@]}" "$extra"
}

# 검사 1 — 네트워크 없는 렌더(T075 보정 2026-11-18 — 계약 §validate.yml 3 「표 밖 새 검사 셋」 「네트워크 없는 렌더」 · 재검토 G1B-4): apps/** ·
#   platform/policies/tests/**의 kustomize 렌더는 외부 네트워크 없이 돈다 — 원격을 끌어오는 항목이 키 검사(11.7 · 14.8 · 14.9)를 어떻게든 지나가도
#   렌더 실패(1 KUST)로 떨어진다(방어 겹). HTTP(S) 프록시 = 닫힌 로컬 포트(Go net/http · git · helm이 읽는다 — 대문자 · 소문자 둘 다 · ALL_PROXY는
#   git · curl) · NO_PROXY 비움 · git 전송 전부 금지(GIT_ALLOW_PROTOCOL=none — 실재 프로토콜이 없는 값: kustomize의 원격 ref는 git fetch이고 이
#   렌더는 git이 필요 없다. file로 두면 file:// 로컬 저장소의 다른 ref가 렌더됐다 — 마지막 재검토 G1B-5 실측 · none이면 「transport 'file' not
#   allowed」) · ssh 막음(GIT_SSH_COMMAND=false) · 묻지 않음(GIT_TERMINAL_PROMPT · GCM_INTERACTIVE). 렌더 명령의 서브셸에서만 내보낸다(kubeconform ·
#   다른 렌더로 새지 않는다). platform/** 렌더(helmCharts의 차트 pull)에는 걸지 않는다. 한계: Go net/http는 루프백(127.0.0.1 · localhost) 주소를
#   프록시하지 않는다 — 러너 안의 로컬 서버는 이 겹이 막지 못한다(외부 네트워크만 · 그 길은 키 검사가 닫는다)
NONET_PROXY='http://127.0.0.1:9'
nonet_scope() { # <ROOT 기준 디렉터리> — 네트워크 없는 렌더 범위면 0(경로 성분 단위 — platform/policies/testsx는 범위 밖)
  [[ $1 == apps || $1 == apps/* || $1 == platform/policies/tests || $1 == platform/policies/tests/* ]]
}
nonet_env() { # 렌더 명령의 서브셸 안에서만 부른다
  export HTTPS_PROXY=$NONET_PROXY https_proxy=$NONET_PROXY HTTP_PROXY=$NONET_PROXY http_proxy=$NONET_PROXY ALL_PROXY=$NONET_PROXY all_proxy=$NONET_PROXY
  export NO_PROXY='' no_proxy='' GIT_ALLOW_PROTOCOL=none GIT_SSH_COMMAND=false GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never
}

check_1_kustomize() {
  header 1 "kustomize build(모든 kustomization) + kubeconform -strict -ignore-missing-schemas"
  need_tool "1 KUST" kustomize || return 0
  local fails_before=$N_FAIL n=0 nnonet=0 nonet kfile dir rdir rendered has_helm out i
  local -a flags ridx=()
  # 패스 1 — 렌더만 모은다(kubeconform은 패스 2: 파생 스키마가 모든 렌더의 CRD를 본 뒤에 돌아야 한다)
  for kfile in "${KUST_FILES[@]}"; do
    dir=$(dirname "$kfile"); rdir=$(rel "$dir")
    # (T047) 차트 출처 판정(12.1–12.3 — helm_src_scan)에 걸린 kustomization은 빌드하지 않는다: --enable-helm 빌드가 허용하지 않은 출처의
    #   차트를 받아 온다. 이 kustomization의 렌더는 없고, 이 FAIL로 결과는 이미 실패다(판정 내용은 검사 12가 찍는다)
    if [[ -n ${HELM_BLOCK[$kfile]:-} ]]; then
      fail "1 KUST" "kustomize build 건너뜀: $rdir — 차트 출처 판정(${HELM_BLOCK[$kfile]})에 걸렸다: 허용하지 않은 출처의 차트를 받아 오지 않는다(검사 12)"
      continue
    fi
    flags=()
    has_helm=0
    if grep -Eq '^[[:space:]]*helmCharts:' "$kfile"; then has_helm=1; fi
    if [[ $has_helm == 1 ]]; then
      need_tool "1 KUST" helm || continue
      flags+=(--enable-helm)
    fi
    nonet=0
    if nonet_scope "$rdir"; then nonet=1; nnonet=$((nnonet + 1)); fi
    # shellcheck disable=SC2086  # KUSTOMIZE_FLAGS는 의도적으로 단어 분리
    if ! rendered=$(if [[ $nonet == 1 ]]; then nonet_env; fi; kustomize build "$dir" "${flags[@]}" $KUSTOMIZE_FLAGS 2>&1); then
      fail "1 KUST" "kustomize build 실패: $rdir — $(printf '%s' "$rendered" | tail -n 3 | tr '\n' ' ')"
      continue
    fi
    rendered=$(printf '%s' "$rendered" | tr -d '\r')
    add_src "$rdir" "$rdir (rendered)" rendered "$rendered"
    ridx+=("$((SRC_N - 1))")
    n=$((n + 1))
  done
  if [[ ${TOOL_OK[kubeconform]} == 1 ]]; then
    # 패스 1.5 — 렌더의 CRD에서 스키마 파생(요약 한 줄) → 패스 2 — 렌더마다 kubeconform(KC_ARGS: default → 파생 → datreeio)
    derive_crd_schemas "${ridx[@]}"
    for i in "${ridx[@]}"; do
      if ! out=$(printf '%s\n' "${SRC_CONTENT[$i]}" | kubeconform "${KC_ARGS[@]}" 2>&1); then
        fail "1 KUST" "kubeconform 실패: ${SRC_PATH[$i]} — $(printf '%s' "$out" | tr -d '\r' | head -n 5 | tr '\n' ' ')"
      fi
    done
  else
    need_tool "1 KUST" kubeconform || true
  fi
  finish_group "1 KUST" "kustomization ${n}개 빌드·스키마 검증(CRD 파생 스키마 우선 · 렌더링 결과는 검사 3에도 포함) · 네트워크 없는 렌더 ${nnonet}개(apps/** · platform/policies/tests/**)" "$fails_before"
}

# 1b(보강) — 어떤 kustomization에도 속하지 않는 매니페스트(clusters/**, bootstrap/root-app.yaml 등 Argo가 디렉터리로 읽는 것)도 kubeconform.
# kustomize 유무와 무관하게 실행한다(kubeconform만 필요).
check_1b_plain() {
  local f1b=$N_FAIL m=0 f rf kfile kdir covered out
  need_tool "1b KUST-plain" kubeconform || return 0
  for f in "${YAML_FILES[@]}"; do
    rf=$(rel "$f")
    [[ $rf != .github/* ]] || continue
    covered=0
    for kfile in "${KUST_FILES[@]}"; do
      kdir=$(dirname "$kfile")
      if [[ $f == "$kdir"/* ]]; then covered=1; break; fi
    done
    [[ $covered == 0 ]] || continue
    m=$((m + 1))
    if ! out=$(kubeconform "${KC_ARGS[@]}" "$f" 2>&1); then
      fail "1b KUST-plain" "kubeconform 실패: $rf — $(printf '%s' "$out" | tr -d '\r' | head -n 5 | tr '\n' ' ')"
    fi
  done
  finish_group "1b KUST-plain" "kustomization 밖 매니페스트 ${m}개 스키마 검증" "$f1b"
}

# -----------------------------------------------------------------------------
# 검사 2 — Application마다 ServerSideApply=true (원본 파일 기준)
# -----------------------------------------------------------------------------
check_2_app_ssa() {
  header 2 "Application syncOptions ServerSideApply=true"
  need_tool "2 APP-SSA" yq || return 0
  local fails_before=$N_FAIL n=0 i name wave path opts
  collect_rows "$YQ_APP" "2 APP-SSA" file
  while IFS="$YQ_SEP" read -r i name wave path opts; do
    [[ -n $i ]] || continue
    n=$((n + 1))
    [[ ";$opts;" == *";ServerSideApply=true;"* ]] || fail "2 APP-SSA" "${SRC_LABEL[$i]} Application/$name: syncOptions에 ServerSideApply=true 없음"
  done < <(printf '%s' "$ROWS")
  finish_group "2 APP-SSA" "Application ${n}개 모두 ServerSideApply=true" "$fails_before"
}

# -----------------------------------------------------------------------------
# 검사 3 — ExternalSecret 7항목 (원본 파일 + 렌더링 결과)
# -----------------------------------------------------------------------------
check_3_externalsecrets() {
  header 3 "ExternalSecret 규약 ①–⑦ (파일 + 렌더링 결과)"
  need_tool "3 ES" yq || return 0
  local fails_before=$N_FAIL n=0 i apiv ns name skind store dkeys dfkeys dfother dsref
  local p label es kv k prop want_store want_prefix idx
  local -a keys props arr
  collect_rows "$YQ_ES" "3 ES" all
  while IFS="$YQ_SEP" read -r i apiv ns name skind store dkeys dfkeys dfother dsref; do
    [[ -n $i ]] || continue
    n=$((n + 1)); p=${SRC_PATH[$i]}; label=${SRC_LABEL[$i]}
    es="$label ExternalSecret/$ns/$name"

    # 3.0 규약 보강(계약 §이름·인증 규약·§ClusterSecretStore 5개): v1 · ClusterSecretStore · 5개 store · dataFrom/sourceRef 우회 금지
    [[ $apiv == external-secrets.io/v1 ]] || fail "3.0 ES-apiVersion" "$es: apiVersion=$apiv (external-secrets.io/v1만, v1beta1 금지)"
    [[ $skind == ClusterSecretStore ]] || fail "3.0 ES-store" "$es: secretStoreRef.kind=$skind (ClusterSecretStore만)"
    case "$store" in
      vault-platform|vault-dev|vault-prod|vault-data|k8s-data-ca) ;;
      *) fail "3.0 ES-store" "$es: 알 수 없는 store '$store' (vault-platform·vault-dev·vault-prod·vault-data·k8s-data-ca)" ;;
    esac
    [[ $dfother == 0 ]] || fail "3.0 ES-dataFrom" "$es: dataFrom은 extract.key만 허용(find·sourceRef 금지 — 경로 lint 우회)"
    [[ $dsref == 0 ]] || fail "3.0 ES-sourceRef" "$es: data[]/dataFrom[].sourceRef(항목별 store 우회) 금지"

    # 키 목록 = data[].remoteRef(key=property) + dataFrom[].extract.key(property 없음)
    keys=(); props=()
    IFS=',' read -r -a arr <<< "$dkeys"
    for kv in "${arr[@]}"; do [[ -n $kv ]] || continue; keys+=("${kv%%=*}"); props+=("${kv#*=}"); done
    IFS=',' read -r -a arr <<< "$dfkeys"
    for k in "${arr[@]}"; do [[ -n $k ]] || continue; keys+=("$k"); props+=("-"); done

    # ④ k8s-data-ca(CA 미러): key ∈ {pg-main-ca, jt-kafka-cluster-ca-cert} + property ca.crt, dataFrom 금지. ①②③⑦ 제외
    if [[ $store == k8s-data-ca ]]; then
      if [[ -n $dfkeys || $dfother != 0 ]]; then
        fail "3.4 ES-④" "$es: k8s-data-ca에 dataFrom 금지(ca.key까지 복사됨 — property: ca.crt만)"
      fi
      for idx in "${!keys[@]}"; do
        k=${keys[$idx]}; prop=${props[$idx]}
        [[ $k == pg-main-ca || $k == jt-kafka-cluster-ca-cert ]] || fail "3.4 ES-④" "$es: k8s-data-ca key '$k' 불허(pg-main-ca·jt-kafka-cluster-ca-cert만)"
        [[ $prop == ca.crt ]] || fail "3.4 ES-④" "$es: k8s-data-ca key '$k' property='$prop' (ca.crt만)"
      done
      continue
    fi

    # ① 정규식 · ⑦ Workers 전용 경로(apps/**)
    for k in "${keys[@]}"; do
      [[ $k =~ $RE_KEY ]] || fail "3.1 ES-①" "$es: remoteRef.key '$k' 정규식 위반 ($RE_KEY)"
      if [[ $p =~ $RE_LOC_APPS && $k =~ $RE_WORKERS ]]; then
        fail "3.7 ES-⑦" "$es: apps/**의 key '$k'는 Workers 전용 경로((dev|prod)/(access|web)/) — pod 반입 금지"
      fi
    done

    # ② scope ↔ 위치
    want_store=''; want_prefix=''
    if [[ $p =~ $RE_LOC_DEV ]]; then want_store=vault-dev; want_prefix=dev/
    elif [[ $p =~ $RE_LOC_PROD ]]; then want_store=vault-prod; want_prefix=prod/
    elif [[ $p =~ $RE_LOC_SECRETS || $p == "$SECRETS_OWNER_DIR" ]]; then want_store=vault-platform; want_prefix=platform/
    fi
    # ⚠ `$p == $SECRETS_OWNER_DIR`(배달자 렌더)를 함께 보는 이유: 원본 파일이 아니라 **Argo가 실제로 적용하는 렌더**가
    #   기준이어야 한다(계약 §validate.yml 4 · T045 G4). 배달자에 변환 키가 있으면 원본은 그대로인 채 렌더에서만
    #   store·key가 바뀐다 — 그 구조 자체는 7.3이 금지하고, 여기서는 결과를 한 번 더 본다.
    if [[ -n $want_store ]]; then
      [[ $store == "$want_store" ]] || fail "3.2 ES-②" "$es: 위치 '$p'는 store $want_store 이어야 함(현재 $store)"
      for k in "${keys[@]}"; do
        [[ $k == "$want_prefix"* ]] || fail "3.2 ES-②" "$es: 위치 '$p'의 key '$k'는 '$want_prefix' 접두여야 함"
      done
    fi

    # ③ platform/{cnpg-databases,kafka-topics,dragonfly,authentik,openfga}: vault-data(열거 접두) 또는 vault-platform(platform/)
    if [[ $p =~ $RE_LOC_DATA ]]; then
      case "$store" in
        vault-data)
          for k in "${keys[@]}"; do
            [[ $k =~ $RE_DATA_ENUM ]] || fail "3.3 ES-③" "$es: vault-data key '$k'는 열거 접두 밖(kv/{dev,prod}/{db,kafka,dragonfly,openfga}/* · kv/{dev,prod}/authentik/webhooks/*)"
          done ;;
        vault-platform)
          for k in "${keys[@]}"; do
            [[ $k == platform/* ]] || fail "3.3 ES-③" "$es: vault-platform key '$k'는 platform/ 접두여야 함"
          done ;;
        *) fail "3.3 ES-③" "$es: 위치 '$p'의 store '$store' 불허(vault-data 또는 vault-platform만)" ;;
      esac
    fi
  done < <(printf '%s' "$ROWS")
  finish_group "3 ES" "ExternalSecret ${n}개(파일+렌더링) ①②③④⑦ 통과" "$fails_before"
}

# 3.5 · 3.6 — 워크로드(Deployment·StatefulSet·DaemonSet·Job·CronJob) 검사
check_3_workloads() {
  header 3.5 "워크로드: -migrate Secret 참조 금지(⑤) · automountServiceAccountToken: false(⑥)"
  need_tool "3.5 ES-⑤" yq || return 0
  local fails_before=$N_FAIL n=0 i kind ns name automount refs p label w r
  local -a arr
  collect_rows "$YQ_WL" "3.5 ES-⑤" all
  while IFS="$YQ_SEP" read -r i kind ns name automount refs; do
    [[ -n $i ]] || continue
    n=$((n + 1)); p=${SRC_PATH[$i]}; label=${SRC_LABEL[$i]}
    w="$label $kind/$ns/$name"
    # ⑤ 장기 실행·주기 워크로드에서 <pod>-migrate 참조 금지(Job은 PreSync migrate 전용이므로 제외)
    if [[ $kind != Job ]]; then
      IFS=',' read -r -a arr <<< "$refs"
      for r in "${arr[@]}"; do
        [[ -n $r ]] || continue
        if [[ $r == *-migrate ]]; then
          fail "3.5 ES-⑤" "$w: Secret '$r' 참조 금지(envFrom·secretKeyRef·volume — owner DB 자격은 PreSync Job 전용)"
        fi
      done
    fi
    # ⑥ 범위: apps/** · platform/cloudflared · platform/dragonfly
    if [[ $p =~ $RE_LOC_AUTOMOUNT ]]; then
      [[ $automount == false ]] || fail "3.6 ES-⑥" "$w: automountServiceAccountToken: false 필요(현재 $automount)"
    fi
  done < <(printf '%s' "$ROWS")
  finish_group "3.5 ES-⑤⑥" "워크로드 ${n}개(파일+렌더링) ⑤⑥ 통과" "$fails_before"
}

# 3.8 — CNPG 데이터 보존(T054 · 계약 §validate.yml 3 하위 항목 「(2026-10-14 T054) CNPG 데이터 보존」): Git 변경만으로 DB·role이 지워지지 않게.
#   대상 = 모든 원본 파일 + 모든 kustomize 렌더(검사 3·3.5와 같은 all 관례 — 원본은 retain인데 patches가 렌더에서만 delete로 바꾸는 경로를 렌더가 잡는다.
#   같은 객체가 원본과 렌더에 있으면 두 소스 라벨로 각각 보고된다)에서 apiVersion postgresql.cnpg.io/… · kind Database·DatabaseRole인 문서(YQ_CNPG_RETAIN).
#   판정: Database — spec.ensure == absent → FAIL(reclaim과 무관하게 DROP DATABASE) · spec.databaseReclaimPolicy가 문자열 retain이 아니거나 없음 → FAIL ·
#         DatabaseRole — spec.databaseRoleReclaimPolicy가 문자열 retain이 아니거나 없음 → FAIL · spec 없음·맵 아님 → FAIL(fail-closed) · 행 모양 이상 → FAIL.
#   DatabaseRole의 ensure는 보지 않는다(CEL과 인스턴스 매니저가 absent를 거부한다 — platform/cnpg-databases/databaseroles.yaml 머리 주석). 대상 0이면 PASS(대상 없음)
check_3_cnpg_retain() {
  header 3.8 "CNPG 데이터 보존: Database ensure ≠ absent · databaseReclaimPolicy: retain 명시 · DatabaseRole databaseRoleReclaimPolicy: retain 명시 (파일 + 렌더링 결과)"
  need_tool "3.8 CNPG-retain" yq || return 0
  local fails_before=$N_FAIL i tag kind ns name spk he et ev hd dt dv hr rt rv rest x
  local ndb=0 ndbf=0 ndbr=0 nrole=0 nrolef=0 nroler=0
  local why_intent='의도된 삭제는 계약 §validate.yml 3 「CNPG 데이터 보존」 행과 이 검사를 같은 PR에서 고치는 것으로만'
  local why_explicit='retain을 명시해야 한다(CRD 기본값도 retain이지만 생략을 허용하면 기본값 변경·오타가 조용히 통과한다)'
  collect_rows "$YQ_CNPG_RETAIN" "3.8 CNPG-retain" all
  while IFS="$YQ_SEP" read -r i tag kind ns name spk he et ev hd dt dv hr rt rv rest; do
    [[ -n $i ]] || continue
    # 행 모양: 첫 필드 C · 14열(rt는 '-' 또는 태그라 비지 않는다 · 15번째 필드가 있으면 값에 구분자가 섞였다) — 아니면 fail-closed
    if [[ $tag != C || -z $rt || -n $rest ]]; then
      fail "3.8 CNPG-retain" "${SRC_LABEL[$i]}: 추출 행 모양 이상(fail-closed) — '$tag' $kind/$ns/$name"
      continue
    fi
    x="${SRC_LABEL[$i]} $kind/$ns/$name"
    if [[ $kind == Database ]]; then
      ndb=$((ndb + 1)); if [[ ${SRC_KIND[$i]} == rendered ]]; then ndbr=$((ndbr + 1)); else ndbf=$((ndbf + 1)); fi
    else
      nrole=$((nrole + 1)); if [[ ${SRC_KIND[$i]} == rendered ]]; then nroler=$((nroler + 1)); else nrolef=$((nrolef + 1)); fi
    fi
    if [[ $spk == none ]]; then
      fail "3.8 CNPG-retain" "$x: spec 없음 — reclaim policy를 판정할 수 없다(fail-closed)"
      continue
    elif [[ $spk != map ]]; then
      fail "3.8 CNPG-retain" "$x: spec이 맵이 아니다(노드 종류 $spk) — reclaim policy를 판정할 수 없다(fail-closed)"
      continue
    fi
    if [[ $kind == Database ]]; then
      if [[ $he == true && $ev == absent ]]; then
        fail "3.8 CNPG-retain" "$x: spec.ensure: absent — 인스턴스 매니저가 reclaim과 무관하게 DROP DATABASE IF EXISTS를 조정마다 낸다(Application이 automated + selfHeal이라 머지가 곧 삭제). $why_intent"
      fi
      if [[ $hd != true ]]; then
        fail "3.8 CNPG-retain" "$x: spec.databaseReclaimPolicy 없음 — $why_explicit"
      elif [[ $dv != retain || $dt != '!!str' ]]; then
        fail "3.8 CNPG-retain" "$x: spec.databaseReclaimPolicy '$dv'(태그 $dt) ≠ retain — CR 삭제(revert · Application cascade 포함)가 DROP DATABASE가 된다. $why_intent"
      fi
    else
      if [[ $hr != true ]]; then
        fail "3.8 CNPG-retain" "$x: spec.databaseRoleReclaimPolicy 없음 — $why_explicit"
      elif [[ $rv != retain || $rt != '!!str' ]]; then
        fail "3.8 CNPG-retain" "$x: spec.databaseRoleReclaimPolicy '$rv'(태그 $rt) ≠ retain — CR 삭제(revert · Application cascade 포함)가 DROP ROLE이 된다. $why_intent"
      fi
    fi
  done < <(printf '%s' "$ROWS")
  if [[ $((ndb + nrole)) -eq 0 ]]; then
    finish_group "3.8 CNPG-retain" "postgresql.cnpg.io Database·DatabaseRole 대상 0개(파일+렌더링) — 대상 없음" "$fails_before"
  else
    finish_group "3.8 CNPG-retain" "postgresql.cnpg.io Database ${ndb}개(원본 ${ndbf} · 렌더 ${ndbr}): ensure ≠ absent · databaseReclaimPolicy: retain 명시 · DatabaseRole ${nrole}개(원본 ${nrolef} · 렌더 ${nroler}): databaseRoleReclaimPolicy: retain 명시 — Git 변경만으로 DB·role이 지워지지 않는다" "$fails_before"
  fi
}

# -----------------------------------------------------------------------------
# 검사 4 — images[].newTag 금지(4a) · images 항목의 name · digest · 키(4a IMG-entry — T047) · platform/** image: digest 경고(4b)
# -----------------------------------------------------------------------------
# KUST_FILES와 같은 순서의 YQ_IMAGES 출력 · 종료 코드 — check_4_images가 채우고 두 판정(4a IMG-newTag · 4a IMG-entry)이 읽는다
IMG_OUT=(); IMG_RC=()
check_4_images() {
  header 4 "images[].newTag 금지 · platform/** image: @sha256 경고"
  local fails_before=$N_FAIL n=0 kfile rk name newtag digest f line val i out rc typ
  if need_tool "4a IMG-newTag" yq; then
    IMG_OUT=(); IMG_RC=()
    for kfile in "${KUST_FILES[@]}"; do
      rc=0
      out=$(yq_lines "$YQ_IMAGES" "$kfile") || rc=$?
      IMG_OUT+=("$out"); IMG_RC+=("$rc")
    done
    # 4a IMG-newTag — O 행만 읽는다(T047 이전과 같은 판정 · 줄 · 개수. yq가 실패하면 그 전까지 나온 행으로 판정하던 것도 같다 — 실패 자체는 4a IMG-shape가 찍는다)
    for i in "${!KUST_FILES[@]}"; do
      rk=$(rel "${KUST_FILES[$i]}")
      while IFS="$YQ_SEP" read -r typ name _ newtag digest; do
        [[ $typ == O ]] || continue
        [[ -n $name ]] || continue
        n=$((n + 1))
        [[ $newtag == "-" ]] || fail "4a IMG-newTag" "$rk images[$name]: newTag='$newtag' 금지(digest만)"
        if [[ $digest != "-" && ! $digest =~ $RE_DIGEST ]]; then
          fail "4a IMG-newTag" "$rk images[$name]: digest '$digest' 형식 오류(sha256:<64 hex>)"
        fi
      done <<< "${IMG_OUT[$i]}"
    done
    finish_group "4a IMG-newTag" "kustomization images ${n}개 항목 newTag 없음" "$fails_before"
    check_4a_entries
  else
    need_tool "4a IMG-entry" yq || true
  fi
  # 4b — platform/** 의 `image:` 스칼라 줄(따옴표 허용). digest 없으면 WARN(FAIL 아님)
  local warned=0 total=0
  for f in "${YAML_FILES[@]}"; do
    rk=$(rel "$f")
    [[ $rk == platform/* ]] || continue
    while IFS= read -r line; do
      val=$(printf '%s' "$line" | sed -E 's/^[[:space:]]*(-[[:space:]]*)?image:[[:space:]]*//; s/[[:space:]]+#.*$//; s/^["'"'"']//; s/["'"'"']$//')
      [[ -n $val && $val != '{}' && $val != '|'* && $val != '>'* ]] || continue
      total=$((total + 1))
      if [[ $val != *@sha256:* ]]; then
        warned=$((warned + 1))
        warn "4b IMG-platform-digest" "$rk: image '$val'에 @sha256 digest 없음(태그에 digest 병기 권장)"
      fi
    done < <(grep -E '^[[:space:]]*(-[[:space:]]*)?image:[[:space:]]*[^[:space:]]' "$f" || true)
  done
  pass "4b IMG-platform-digest" "platform/** image: 줄 ${total}개 중 digest 없는 줄 ${warned}개(경고만)"
}

# 4a IMG-entry(T047 · 계약 §이미지·승격 「(T047) 항목마다 name과 digest」) — images 항목마다 name · digest 필수 · 키 ⊆ IMG_ENTRY_KEYS · 키 중복 금지 ·
#   fail-closed(IMG-shape). YQ_IMAGES의 D·E 행을 읽는다(O 행은 4a IMG-newTag의 몫). 그룹 PASS 줄은 이 판정의 FAIL만 센다 — 4a IMG-newTag의 PASS 줄은
#   이 판정과 무관하게 전과 같이 찍힌다(그래서 IMG-newTag의 finish_group 뒤에 돈다).
#   기존 코드가 이미 찍는 결함(newTag · 비어 있지 않은 digest의 형식 오류)은 다시 찍지 않는다. 그 판단은 E 행에 실은 기존 방식의 name·newTag·digest로
#   한다 — 기존 코드는 그 name이 빈 항목(name: "" · 목록·맵 name)을 통째로 건너뛰고, 값이 null·false·'-'인 digest·newTag를 '없음'으로 읽는다.
#   그 항목·값은 여기서 찍는다(빈틈을 남기지 않는다). ""인 digest는 기존 코드도 형식 오류로 찍지만 여기서도 "빈 값"으로 찍는다(계약 문면의 "빈 값").
#   보지 않는 것은 tests/README.md 「검사 4a가 보지 않는 것」.
check_4a_entries() {
  local fb=$N_FAIL ne=0 nk=0 i rk line typ nsep cont had lbl x keystxt oldseen
  local dk dtg ik it idx ek et hn nt hd dt dj ht xall xnot dups oname onewtag odigest
  keystxt=${IMG_ENTRY_KEYS//\"/}; keystxt=${keystxt#\[}; keystxt=${keystxt%\]}; keystxt="{${keystxt//,/, }}"
  for i in "${!KUST_FILES[@]}"; do
    rk=$(rel "${KUST_FILES[$i]}")
    if [[ ${IMG_RC[$i]} != 0 ]]; then
      fail "4a IMG-shape" "$rk: yq 추출 실패 — images 항목을 판정할 수 없다(fail-closed)"
      continue
    fi
    cont=none; had=0
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      typ=${line%%"$YQ_SEP"*}
      [[ $typ != O ]] || continue
      nsep=${line//[!$YQ_SEP]/}; nsep=${#nsep}
      case "$typ:$nsep" in
        D:4)
          # 문서 — 노드 종류 · 태그 · images의 노드 종류 · 태그
          IFS=$YQ_SEP read -r typ dk dtg ik it <<< "$line"
          cont=none
          if [[ $dk != map ]]; then
            if [[ $dk != scalar || $dtg != '!!null' ]]; then   # 빈 문서(주석뿐)는 images 없음
              fail "4a IMG-shape" "$rk: 문서가 맵이 아니다($dk · 태그 ${dtg:--}) — images를 판정할 수 없다(fail-closed)"
            fi
          elif [[ $ik == seq ]]; then
            cont=seq
          elif [[ $ik != none && ( $ik != scalar || $it != '!!null' ) ]]; then   # images: null은 images 없음과 같다(kustomize도 빈 목록으로 읽는다)
            fail "4a IMG-shape" "$rk: images가 목록이 아니다($ik · 태그 ${it:--}) — 항목을 판정할 수 없다(kustomize는 images를 목록으로만 읽는다 · fail-closed)"
          fi ;;
        E:15)
          IFS=$YQ_SEP read -r typ idx ek et hn nt hd dt dj ht xall xnot dups oname onewtag odigest <<< "$line"
          if [[ $cont != seq || ! $idx =~ ^[0-9]+$ || ! $hn =~ ^(true|false)$ || ! $hd =~ ^(true|false)$ || ! $ht =~ ^(true|false)$ \
                || $xall != \[* || $xnot != \[* || $dups != \[* ]]; then
            fail "4a IMG-shape" "$rk: yq 추출 행의 모양이 기대와 다르다(항목 행 — 필드 값) — fail-closed"
            continue
          fi
          ne=$((ne + 1)); had=1
          lbl="$rk images #$((idx + 1))"
          if [[ $hn == true && $nt == '!!str' && -n $oname ]]; then lbl+=" '$oname'"; fi
          if [[ $ek != map ]]; then
            fail "4a IMG-shape" "$lbl: 항목이 맵이 아니다($ek · 태그 ${et:--}) — name·digest를 판정할 수 없다(앵커 별칭도 판정하지 않는다 · fail-closed)"
            continue
          fi
          # 4a IMG-name — kustomize는 name과 같은 이미지만 바꾼다
          if [[ $hn != true ]]; then
            fail "4a IMG-name" "$lbl: name 없음 — kustomize는 name이 가리키는 이미지만 바꾸므로 이 항목은 아무 이미지도 고정하지 않는다"
          elif [[ $nt != '!!str' ]]; then
            fail "4a IMG-name" "$lbl: name이 문자열이 아니다(태그 $nt)"
          elif [[ -z $oname ]]; then
            fail "4a IMG-name" "$lbl: name이 빈 값"
          fi
          # 기존 4a IMG-newTag가 이 항목을 판정했는가 — 기존 코드는 O 행의 name이 빈 항목을 건너뛴다(E 행의 oname이 같은 값이다)
          oldseen=0
          if [[ -n $oname ]]; then oldseen=1; fi
          # 4a IMG-digest — 없음 · 빈 값. 형식 오류는 기존 코드가 찍지 않은 것만(기존 코드는 '-'·false를 '없음'으로 읽고 name 빈 항목을 건너뛴다)
          if [[ $hd != true ]]; then
            fail "4a IMG-digest" "$lbl: digest 없음 — 이미지 고정이 풀린다(태그 없는 이름은 latest로 풀린다 · 계약 §이미지·승격)"
          elif [[ $dt == '!!null' ]]; then
            fail "4a IMG-digest" "$lbl: digest가 빈 값(null) — 이미지 고정이 풀린다"
          elif [[ $dt == '!!str' && -z $odigest ]]; then
            fail "4a IMG-digest" "$lbl: digest가 빈 값 — 이미지 고정이 풀린다"
          elif ! [[ $dt == '!!str' && $odigest =~ $RE_DIGEST ]] && ! [[ $oldseen == 1 && $odigest != "-" && ! $odigest =~ $RE_DIGEST ]]; then
            fail "4a IMG-digest" "$lbl: digest $dj(태그 $dt) — 문자열 sha256:<64 hex>가 아니다(기존 형식 검사 4a IMG-newTag가 보지 않는 값: '-'·false는 없음으로 읽히고 name이 빈 항목은 건너뛴다)"
          fi
          # 4a IMG-keys — newTag는 기존 코드가 이 항목에 찍었으면 빼고 본다(값이 null·false·'-'이거나 name 빈 항목이면 기존 코드는 찍지 않았다)
          if [[ $oldseen == 1 && $onewtag != "-" ]]; then x=$xnot; else x=$xall; fi
          if [[ $x != '[]' ]]; then
            fail "4a IMG-keys" "$lbl: 키 $x — 항목의 키는 ${keystxt}만(계약 §이미지·승격)"
          fi
          if [[ $dups != '[]' ]]; then
            fail "4a IMG-keys" "$lbl: 키 중복 $dups — yq와 kustomize는 뒤의 값을 쓴다(앞의 값을 읽은 사람과 다르게 읽힌다)"
          fi ;;
        *)
          fail "4a IMG-shape" "$rk: yq 추출 행의 모양이 기대와 다르다(종류 '${typ:0:12}' · 구분자 ${nsep}개) — 값에 줄바꿈·구분 문자가 든 이름 등(fail-closed)" ;;
      esac
    done <<< "${IMG_OUT[$i]}"
    if [[ $had == 1 ]]; then nk=$((nk + 1)); fi
  done
  if [[ $N_FAIL -eq $fb ]]; then
    if [[ $ne -eq 0 ]]; then
      pass "4a IMG-entry" "kustomization images 항목 0개 — 대상 없음"
    else
      pass "4a IMG-entry" "kustomization images ${ne}개 항목(kustomization ${nk}개): 항목마다 name(문자열)·digest 있음 · 키 ⊆ $keystxt"
    fi
  fi
}

# -----------------------------------------------------------------------------
# 검사 5 — 정책(platform/policies) lint
# -----------------------------------------------------------------------------
declare -A NS_INGRESS_PORTS=() NS_ALL_PORTS=()
check_5_policies() {
  header 5 "정책 lint(platform/policies): Namespace 14개 · 정책 세트 · egress ipBlock · 포트 · LimitRange"
  need_tool "5 POL" yq || return 0
  local fails_before=$N_FAIL i x ns name rk
  local -A ns_seen=() np_seen=()
  local -a arr

  # 5.0 정책 객체는 platform/policies/ 에만(원본 파일 기준; helm 렌더링 결과는 제외)
  local f0=$N_FAIL
  collect_rows "$YQ_POLICY_KINDS" "5.0 POL-location" file
  while IFS="$YQ_SEP" read -r i x; do
    [[ -n $i ]] || continue
    [[ ${SRC_PATH[$i]} =~ $RE_LOC_POLICIES ]] || fail "5.0 POL-location" "${SRC_LABEL[$i]} $x: 정책 객체(Namespace·NetworkPolicy·ResourceQuota·LimitRange)는 platform/policies/ 에만 둔다"
  done < <(printf '%s' "$ROWS")
  finish_group "5.0 POL-location" "정책 객체가 platform/policies/ 밖에 없음" "$f0"

  # 5.1 Namespace 목록 = 표 14개
  local f1=$N_FAIL
  collect_rows "$YQ_NS" "5.1 POL-ns" file "$RE_LOC_POLICIES"
  while IFS="$YQ_SEP" read -r i ns; do
    [[ -n $i ]] || continue
    if [[ -n ${ns_seen[$ns]:-} ]]; then fail "5.1 POL-ns" "Namespace '$ns' 중복 선언(${SRC_LABEL[$i]})"; fi
    ns_seen[$ns]=1
  done < <(printf '%s' "$ROWS")
  for ns in $NS_TABLE; do
    [[ -n ${ns_seen[$ns]:-} ]] || fail "5.1 POL-ns" "Namespace '$ns' 누락(계약 표 14개)"
  done
  for ns in "${!ns_seen[@]}"; do
    [[ " $NS_TABLE " == *" $ns "* ]] || fail "5.1 POL-ns" "Namespace '$ns'는 계약 표에 없음(초과)"
  done
  finish_group "5.1 POL-ns" "Namespace ${#ns_seen[@]}개 = 계약 표 14개" "$f1"

  # 5.2 정책 세트
  local f2=$N_FAIL pol targets flag t
  collect_rows "$YQ_NP" "5.2 POL-set" file "$RE_LOC_POLICIES"
  while IFS="$YQ_SEP" read -r i ns name; do
    [[ -n $i ]] || continue
    [[ $ns != "-" ]] || { fail "5.2 POL-set" "${SRC_LABEL[$i]} NetworkPolicy/$name: metadata.namespace 없음"; continue; }
    np_seen["$ns/$name"]=1
  done < <(printf '%s' "$ROWS")
  while read -r pol targets flag; do
    [[ -n $pol ]] || continue
    if [[ $targets == ALL13 ]]; then targets=${NS_TABLE/kube-system /}; targets=${targets// /,}; fi
    IFS=',' read -r -a arr <<< "$targets"
    for t in "${arr[@]}"; do
      [[ -n ${np_seen["$t/$pol"]:-} ]] || fail "5.2 POL-set" "ns '$t'에 정책 '$pol' 없음"
    done
    if [[ ${flag:-} == EXCLUSIVE ]]; then
      for x in "${!np_seen[@]}"; do
        if [[ ${x#*/} == "$pol" && " ${targets//,/ } " != *" ${x%%/*} "* ]]; then
          fail "5.2 POL-set" "정책 '$pol'은 $targets 전용 — ns '${x%%/*}'에 있으면 안 됨"
        fi
      done
    fi
  done <<< "$POLICY_SETS"
  finish_group "5.2 POL-set" "ns별 공통 정책 세트 존재(default-deny·allow-dns·allow-same-namespace·allow-kube-api·allow-apiserver-webhook·deny-imds·allow-imds)" "$f2"

  # 5.3 egress ipBlock: ports + except 4개. 예외 = kube-system deny-imds(0.0.0.0/0 except IMDS, 전 포트 — 계약 §정책 세트)
  local f3=$N_FAIL cidr excepts ports prefix e missing
  collect_rows "$YQ_NP_EGRESS_IPBLOCK" "5.3 POL-egress" file "$RE_LOC_POLICIES"
  while IFS="$YQ_SEP" read -r i ns name cidr excepts ports; do
    [[ -n $i ]] || continue
    x="${SRC_LABEL[$i]} NetworkPolicy/$ns/$name ipBlock $cidr"
    if [[ $ns == kube-system && $name == deny-imds ]]; then
      [[ $cidr == 0.0.0.0/0 && ",$excepts," == *",$IMDS_CIDR,"* ]] || fail "5.3 POL-egress" "$x: deny-imds는 cidr 0.0.0.0/0 + except $IMDS_CIDR 이어야 함"
      continue
    fi
    [[ -n $ports ]] || fail "5.3 POL-egress-ports" "$x: ports 없음(전 포트 개방 금지)"
    if [[ $cidr == "$IMDS_CIDR" && $ns != vault ]]; then
      fail "5.3 POL-imds" "$x: IMDS 도달은 vault(allow-imds)만 허용"
    fi
    prefix=${cidr##*/}
    if [[ $prefix != 32 ]]; then
      missing=''
      for e in $EXCEPT_REQUIRED; do
        [[ ",$excepts," == *",$e,"* ]] || missing+="$e "
      done
      [[ -z $missing ]] || fail "5.3 POL-egress-except" "$x: except 누락 → $missing(IMDS·RFC 1918 3종 4개 필수)"
    fi
  done < <(printf '%s' "$ROWS")
  finish_group "5.3 POL-egress" "egress ipBlock 규칙 모두 ports + except 4개" "$f3"

  # 5.4 포트: (a) 각주 포트가 그 ns의 ingress ports에 선언 (b) helm values 알려진 키 = 각주 포트 (c) 그 밖의 port 류 값이 정책에 없으면 WARN
  local f4=$N_FAIL port src comp path expected val kfile leaves key c vf
  collect_rows "$YQ_NP_INGRESS_PORTS" "5.4 POL-port" file "$RE_LOC_POLICIES"
  while IFS="$YQ_SEP" read -r i ns name port; do
    [[ -n $i ]] || continue
    NS_INGRESS_PORTS[$ns]+=" $port "; NS_ALL_PORTS[$ns]+=" $port "
  done < <(printf '%s' "$ROWS")
  collect_rows "$YQ_NP_EGRESS_PORTS" "5.4 POL-port" file "$RE_LOC_POLICIES"
  while IFS="$YQ_SEP" read -r i ns name port; do
    [[ -n $i ]] || continue
    NS_ALL_PORTS[$ns]+=" $port "
  done < <(printf '%s' "$ROWS")
  while read -r ns port src; do
    [[ -n $ns ]] || continue
    [[ ${NS_INGRESS_PORTS[$ns]:-} == *" $port "* ]] || fail "5.4 POL-port-table" "ns '$ns' 포트 $port($src): 계약 §포트 출처 각주의 포트가 platform/policies의 ingress ports에 없음"
  done <<< "$PORT_TABLE"
  # (b)(c) helm values
  for kfile in "${KUST_FILES[@]}"; do
    rk=$(rel "$kfile")
    [[ $rk =~ ^platform/([^/]+)/kustomization\.ya?ml$ ]] || continue
    comp=${BASH_REMATCH[1]}
    [[ $(yq -N "$YQ_HELM_COUNT" "$kfile" | tr -d '\r') != 0 ]] || continue
    while read -r c path expected; do
      [[ -n $c && $c == "$comp" ]] || continue
      val=$(yq -N "(.helmCharts // [])[] | (.valuesInline | $path) // \"-\"" "$kfile" | tr -d '\r' | sed '/^[[:space:]]*$/d' | head -n 1)
      if [[ -n $val && $val != "-" && $val != "$expected" ]]; then
        fail "5.4 POL-port-values" "$rk helm values $path=$val: 계약 §포트 출처 각주 $expected 와 다름(values·정책·계약을 함께 바꿔야 함)"
      fi
    done <<< "$HELM_PORT_KEYS"
    # valuesInline 잎(path 접두 helmCharts.N.valuesInline. 제거) + valuesFile 잎
    leaves=$(yq_lines "$YQ_HELM_LEAVES" "$kfile" | sed "s/^\([^$YQ_SEP]*\)${YQ_SEP}helmCharts\.[0-9]*\.valuesInline\./\1${YQ_SEP}/" || true)
    while IFS="$YQ_SEP" read -r vf key val; do
      [[ -n $vf ]] || continue
      leaves+=$'\n'"$vf${YQ_SEP}$key${YQ_SEP}$val"
    done < <(
      for vf in $(yq_lines "$YQ_HELM_VALUES_FILES" "$kfile" || true); do
        if [[ -f "$(dirname "$kfile")/$vf" ]]; then
          yq_lines "$YQ_FILE_LEAVES" "$(dirname "$kfile")/$vf" | sed "s|^|$vf${YQ_SEP}|"
        fi
      done)
    ns=${COMP_NS[$comp]:-}
    while IFS="$YQ_SEP" read -r c key val; do
      [[ -n $key ]] || continue
      port=''
      if [[ $key =~ $RE_PORT_KEY && $val =~ ^[0-9]+$ ]]; then port=$val
      elif [[ $val =~ $RE_ADDR ]]; then port=${BASH_REMATCH[1]}
      fi
      [[ -n $port ]] || continue
      if [[ -z $ns || $ns == "-" || ${NS_ALL_PORTS[$ns]:-} != *" $port "* ]]; then
        warn "5.4 POL-port-unknown" "$rk helm values $key=$val: 포트 $port 이(가) ns '${ns:-?}'의 정책 포트에 없음(내부 포트면 무시, 노출 포트면 정책·계약 갱신)"
      fi
    done < <(printf '%s\n' "$leaves")
  done
  finish_group "5.4 POL-port" "각주 포트 ↔ 정책 ingress 포트 일치 · helm values 포트 ↔ 각주 일치" "$f4"

  # 5.5 LimitRange: default.cpu · max.cpu 금지
  local f5=$N_FAIL ltype dcpu mcpu
  collect_rows "$YQ_LR" "5.5 POL-limitrange" file
  while IFS="$YQ_SEP" read -r i ns name ltype dcpu mcpu; do
    [[ -n $i ]] || continue
    x="${SRC_LABEL[$i]} LimitRange/$ns/${name}[$ltype]"
    [[ $dcpu == "-" ]] || fail "5.5 POL-limitrange" "$x: default.cpu=$dcpu 금지(CPU limit 없음 — defaultRequest.cpu만)"
    [[ $mcpu == "-" ]] || fail "5.5 POL-limitrange" "$x: max.cpu=$mcpu 금지"
  done < <(printf '%s' "$ROWS")
  finish_group "5.5 POL-limitrange" "LimitRange에 default.cpu·max.cpu 없음" "$f5"

  # 5.6 allow-apiserver-webhook: 출발 ipBlock 집합 · peer · 포트(계약 §정책 세트의 allow-apiserver-webhook 행)
  #   ns마다 계약 포트를 가진 ingress 규칙이 있어야 하고, 그 규칙은
  #     (a) ports 집합이 정확히 {계약 포트}이며 endPort(포트 범위)가 없고
  #     (b) from[]이 ipBlock 전용(except 없음)이고 cidr 집합이 위 표의 기대 집합과 정확히 같아야 한다.
  #   계약 포트를 갖지 않은 ingress 규칙(ports 자체가 없는 전 포트 개방 포함)이 그 정책에 있으면 FAIL —
  #   넓은 규칙이 곁에 붙으면 집합 검사가 무의미해진다.
  #   대상은 **원본 파일 + platform/policies의 kustomize 렌더 결과**다: Argo CD가 적용하는 것은 렌더 결과이고,
  #   `patches`·YAML merge key는 원본을 그대로 둔 채 렌더만 넓힐 수 있다(그때는 같은 위반이 file·rendered
  #   두 소스 라벨로 각각 보고된다 — 검사 3·3.5의 all 관례와 같다).
  #   ns 판정은 소스 종류마다 다르다:
  #     - 원본 파일: 표 밖 ns의 같은 이름 정책은 5.2의 EXCLUSIVE가 잡는다(POLICY_SETS의 allow-apiserver-webhook 행).
  #     - 렌더: 5.2가 원본만 보므로 5.6이 직접 본다 — (a) 표 밖 ns에 이 이름이 나타나면 FAIL(`kind: List` 풀림 ·
  #       patches의 ns 변경), (b) `platform/policies` 렌더에 표의 4개 ns가 모두 있어야 한다(이름·ns를 바꿔
  #       정책을 사라지게 하는 우회를 막는다). 경로를 정확 일치로 거는 이유는 중첩된 `platform/policies/tests`
  #       렌더에는 정책이 없기 때문이다.
  local f6=$N_FAIL wns wsrc wkind wport pns pport psrc rno pcsv ecnt ccsv npeer nexc protos nonint npure
  local miss extra bad dup c key cnt nfile=0 nrend=0
  local -A WPORT=() WEXP=() wseen=() wmatch=() cseen=() wsrcseen=()
  while read -r wns wsrc wkind; do
    [[ -n $wns ]] || continue
    wport=''
    while read -r pns pport psrc; do
      [[ -n $pns ]] || continue
      if [[ $pns == "$wns" && $psrc == "$wsrc" ]]; then wport=$pport; fi
    done <<< "$PORT_TABLE"
    if [[ -z $wport ]]; then
      fail "5.6 POL-webhook-port" "내부 표 불일치: ns '$wns'의 출처 '$wsrc' 행이 §포트 출처 각주 표에 없음(PORT_TABLE과 WEBHOOK_SRC_TABLE을 함께 고친다)"
      continue
    fi
    WPORT[$wns]=$wport
    if [[ $wkind == flannel ]]; then
      WEXP[$wns]="$NODE_A_PRIVATE_CIDR $NODE_A_FLANNEL_CIDR"
    else
      WEXP[$wns]="$NODE_A_PRIVATE_CIDR"
    fi
  done <<< "$WEBHOOK_SRC_TABLE"
  collect_rows "$YQ_NP_WEBHOOK_POL" "5.6 POL-webhook-src" all "$RE_LOC_POLICIES_ALL"
  while IFS="$YQ_SEP" read -r i ns; do
    [[ -n $i ]] || continue
    if [[ -z ${wsrcseen[$i]:-} ]]; then
      wsrcseen[$i]=1
      if [[ ${SRC_KIND[$i]} == rendered ]]; then nrend=$((nrend + 1)); else nfile=$((nfile + 1)); fi
    fi
    if [[ -z ${WPORT[$ns]:-} ]]; then
      # 렌더에만 보이는 표 밖 ns — 5.2(원본 파일 기준)가 볼 수 없는 자리다
      if [[ ${SRC_KIND[$i]} == rendered ]]; then
        fail "5.6 POL-webhook-src" "${SRC_LABEL[$i]} NetworkPolicy/$ns/allow-apiserver-webhook: 표 밖 ns(렌더 결과에만 보인다 — kind: List 풀림 · patches의 ns 변경. 5.2의 EXCLUSIVE는 원본 파일만 본다)"
      fi
      continue
    fi
    wseen["$i/$ns"]=1
  done < <(printf '%s' "$ROWS")
  collect_rows "$YQ_NP_WEBHOOK_RULE" "5.6 POL-webhook-src" all "$RE_LOC_POLICIES_ALL"
  while IFS="$YQ_SEP" read -r i ns rno pcsv ecnt ccsv npeer nexc protos nonint npure; do
    [[ -n $i ]] || continue
    [[ -n ${WPORT[$ns]:-} ]] || continue
    x="${SRC_LABEL[$i]} NetworkPolicy/$ns/allow-apiserver-webhook #$rno"
    if [[ ",$pcsv," != *",${WPORT[$ns]},"* ]]; then
      if [[ -z $pcsv ]]; then
        fail "5.6 POL-webhook-port" "$x: 계약 포트 ${WPORT[$ns]} 밖의 ingress 규칙 — ports 없음(전 포트 개방)"
      else
        fail "5.6 POL-webhook-port" "$x: 계약 포트 ${WPORT[$ns]} 밖의 ingress 규칙 — ports [$pcsv]"
      fi
      continue
    fi
    wmatch["$i/$ns"]=1
    [[ $pcsv == "${WPORT[$ns]}" ]] || fail "5.6 POL-webhook-port" "$x: ports 집합 [$pcsv] ≠ 계약 포트 {${WPORT[$ns]}}(여분 포트만큼 노드 A 출발 트래픽에 더 열린다)"
    [[ $ecnt == 0 ]] || fail "5.6 POL-webhook-port" "$x: endPort ${ecnt}개 금지(포트 범위 — 계약은 ns마다 단일 포트)"
    [[ $nonint == 0 ]] || fail "5.6 POL-webhook-port" "$x: 정수가 아닌 port ${nonint}개(숫자 문자열은 API 서버가 거절하고, named port는 계약 위반이다)"
    [[ $protos == TCP ]] || fail "5.6 POL-webhook-port" "$x: protocol [$protos] ≠ TCP(T045 D6: TCP 유지 — 계약은 protocol을 명시하지 않는다 · 생략은 TCP)"
    [[ $npeer == 0 ]] || fail "5.6 POL-webhook-peer" "$x: from에 ipBlock 아닌 peer ${npeer}개(podSelector·namespaceSelector 금지 · ipBlock과 selector를 한 peer에 섞는 것도 금지 — 출발지는 노드 주소 /32뿐)"
    [[ $nexc == 0 ]] || fail "5.6 POL-webhook-peer" "$x: ipBlock에 except ${nexc}개 금지(출발 집합은 /32 정확 일치)"
    # cidr는 RS로 이어져 오므로 값 단위로 본다(한 문자열에 쉼표로 여러 주소를 넣는 우회를 막는다)
    miss=''; extra=''; bad=''; dup=''; cnt=0; cseen=()
    IFS=$YQ_SEP2 read -r -a arr <<< "$ccsv"
    for c in "${arr[@]}"; do
      [[ -n $c ]] || continue
      cnt=$((cnt + 1))
      if [[ ! $c =~ $RE_CIDR ]]; then
        if [[ ", $bad," != *", $c,"* ]]; then bad+="${bad:+, }$c"; fi
        continue
      fi
      if [[ -n ${cseen[$c]:-} ]]; then
        if [[ ", $dup," != *", $c,"* ]]; then dup+="${dup:+, }$c"; fi
        continue
      fi
      cseen[$c]=1
    done
    if [[ -n $bad ]]; then
      # 형식이 깨진 값이 있으면 집합 비교는 하지 않는다(같은 결함을 빠짐·여분으로 두 번 보고하지 않는다)
      fail "5.6 POL-webhook-src" "$x: cidr 값 형식 위반 [$bad](IPv4 a.b.c.d/len 하나만 — 한 문자열에 여러 주소를 넣을 수 없다)"
    elif [[ $cnt != "$npure" ]]; then
      # 빈 문자열이거나 값 안에 구분자(RS)가 들어가 목록이 어긋난 경우 — 값 목록만 보면 "집합이 맞다"로 보인다
      fail "5.6 POL-webhook-src" "$x: cidr 값 형식 위반 — 순수 ipBlock peer ${npure}개인데 파싱된 cidr ${cnt}개(빈 문자열이거나 값 안에 구분자가 들어 있다)"
    else
      [[ -z $dup ]] || fail "5.6 POL-webhook-src" "$x: 중복 cidr $dup(같은 주소가 from에 두 번 이상 — 하네스 np-set-5는 다중집합으로 비교해 FAIL한다)"
      for c in ${WEXP[$ns]}; do
        [[ -n ${cseen[$c]:-} ]] || miss+="${miss:+, }$c"
      done
      for c in "${arr[@]}"; do
        [[ -n $c ]] || continue
        if [[ " ${WEXP[$ns]} " != *" $c "* && ", $extra," != *", $c,"* ]]; then extra+="${extra:+, }$c"; fi
      done
      if [[ -n $miss || -n $extra ]]; then
        fail "5.6 POL-webhook-src" "$x: 출발 ipBlock 집합 불일치 — 빠짐 [$miss] 여분 [$extra]"
      fi
    fi
  done < <(printf '%s' "$ROWS")
  while read -r wns _; do
    [[ -n $wns ]] || continue
    [[ -n ${WPORT[$wns]:-} ]] || continue
    for key in "${!wseen[@]}"; do
      [[ ${key#*/} == "$wns" ]] || continue
      [[ -z ${wmatch[$key]:-} ]] || continue
      fail "5.6 POL-webhook-port" "${SRC_LABEL[${key%%/*}]} NetworkPolicy/$wns/allow-apiserver-webhook: 계약 포트 ${WPORT[$wns]}을 가진 ingress 규칙이 없음(도달 경로가 통째로 막힌다)"
    done
  done <<< "$WEBHOOK_SRC_TABLE"
  # platform/policies 렌더에는 표의 4개 ns가 모두 있어야 한다(렌더에서 이름·ns를 바꿔 없애는 우회를 막는다).
  # 경로 정확 일치: 중첩된 platform/policies/tests 렌더에는 정책이 없다.
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == platform/policies ]] || continue
    while read -r wns _; do
      [[ -n $wns && -n ${WPORT[$wns]:-} ]] || continue
      [[ -n ${wseen["$i/$wns"]:-} ]] || fail "5.6 POL-webhook-src" "${SRC_LABEL[$i]}: ns '$wns'에 allow-apiserver-webhook 없음(렌더에서 이름이나 ns가 바뀌었다 — 적용되는 것은 원본이 아니라 렌더다)"
    done <<< "$WEBHOOK_SRC_TABLE"
  done
  finish_group "5.6 POL-webhook-src" "allow-apiserver-webhook: 출발 ipBlock 집합 = 계약(webhook 3 ns는 노드 A private+flannel /32, vault 8200은 private /32) · ns마다 단일 TCP 포트 — webhook 정책을 담은 소스: 원본 ${nfile} · 렌더 ${nrend}" "$f6"
}

# -----------------------------------------------------------------------------
# 검사 6 — 작성자(봇) 경로 lint
# -----------------------------------------------------------------------------
check_6_author() {
  header 6 "작성자 검사(봇 PR은 apps/*/overlays/dev/kustomization.yaml의 images[].digest 줄만)"
  local fails_before=$N_FAIL is_bot=0 by_id=0 b f n=0 diff_text='' line content a_path b_path
  local pr_event=0 s_login=0 s_by_id=0 s_why='' msg snd_miss lbl_actor lbl_bot
  local -a arr_bots
  # PR 이벤트(또는 명시 요구)에서는 작성자와 이벤트 발신자가 모두 필수다(계약 — 조용한 비활성 금지)
  if [[ $GH_EVENT == pull_request || $GH_EVENT == pull_request_target || $REQUIRE_AUTHOR == 1 ]]; then pr_event=1; fi
  snd_miss="PR 이벤트(GITHUB_EVENT_NAME='$GH_EVENT', VALIDATE_REQUIRE_AUTHOR=$REQUIRE_AUTHOR)인데 PR_SENDER(이벤트 발신자 sender.login)가 비어 있음 — 발신자 판정의 조용한 비활성 금지(사람이 연 PR에 봇이 push한 경우를 가리지 못한다)"
  if [[ -z $PR_AUTHOR ]]; then
    # PR 이벤트(또는 명시 요구)인데 작성자가 비어 있으면 검사 6이 조용히 꺼진 것이므로 fail-closed
    if [[ $pr_event == 1 ]]; then
      fail "6 AUTHOR-input" "PR 이벤트(GITHUB_EVENT_NAME='$GH_EVENT', VALIDATE_REQUIRE_AUTHOR=$REQUIRE_AUTHOR)인데 PR_AUTHOR가 비어 있음 — 작성자 lint의 조용한 비활성 금지"
      # 발신자도 비었으면 함께 찍는다 — 하나를 고친 뒤에야 다른 하나가 보이는 일이 없게
      if [[ -z $PR_SENDER ]]; then fail "6 AUTHOR-input" "$snd_miss"; fi
      return 0
    fi
    # 계정 ID만 오고 로그인이 없으면 입력이 어긋난 것이다(워크플로는 둘을 함께 넘긴다) — 대상 없음으로 읽지 않는다
    if [[ -n $PR_AUTHOR_ID ]]; then
      fail "6 AUTHOR-input" "PR_AUTHOR_ID '$PR_AUTHOR_ID'만 있고 PR_AUTHOR가 비어 있음 — 작성자 입력이 어긋남(fail-closed)"
      return 0
    fi
    # 발신자만 오고 작성자가 없어도 같다(워크플로는 작성자·발신자를 함께 넘긴다)
    if [[ -n $PR_SENDER || -n $PR_SENDER_ID ]]; then
      fail "6 AUTHOR-input" "이벤트 발신자(PR_SENDER '$PR_SENDER' · PR_SENDER_ID '$PR_SENDER_ID')만 있고 PR_AUTHOR가 비어 있음 — 작성자 입력이 어긋남(fail-closed)"
      return 0
    fi
    pass "6 AUTHOR" "PR 작성자 미지정(push 이벤트 등) — 봇 경로 lint 대상 없음"
    return 0
  fi
  # PR_AUTHOR_ID(pull_request.user.id)는 선택 입력이다. 주어졌는데 숫자가 아니면 ID 판정을 할 수 없으므로 fail-closed
  if [[ -n $PR_AUTHOR_ID && ! $PR_AUTHOR_ID =~ ^[0-9]+$ ]]; then
    fail "6 AUTHOR-input" "PR_AUTHOR_ID '$PR_AUTHOR_ID'가 숫자가 아님(pull_request.user.id) — fail-closed"
    return 0
  fi
  # 이벤트 발신자(sender.login)는 PR 이벤트에서 필수다. PR 이벤트가 아니면(push 등) 비어도 된다 — 작성자로만 판정한다
  if [[ $pr_event == 1 && -z $PR_SENDER ]]; then
    fail "6 AUTHOR-input" "$snd_miss"
    return 0
  fi
  # PR_SENDER_ID(sender.id)는 선택 입력이다. 주어졌는데 숫자가 아니거나, 발신자 로그인 없이 ID만 있으면 fail-closed
  if [[ -n $PR_SENDER_ID && ! $PR_SENDER_ID =~ ^[0-9]+$ ]]; then
    fail "6 AUTHOR-input" "PR_SENDER_ID '$PR_SENDER_ID'가 숫자가 아님(sender.id) — fail-closed"
    return 0
  fi
  if [[ -n $PR_SENDER_ID && -z $PR_SENDER ]]; then
    fail "6 AUTHOR-input" "PR_SENDER_ID '$PR_SENDER_ID'만 있고 PR_SENDER가 비어 있음 — 발신자 입력이 어긋남(fail-closed)"
    return 0
  fi
  # 봇 판정(계약): 로그인이 봇 로그인 목록에 있음(대소문자 무시) 또는 계정 ID가 VALIDATE_BOT_IDS에 있음.
  # App 이름을 바꾸면 로그인은 바뀌지만 ID는 그대로다 — ID가 목록에 있으면 로그인이 무엇이든 봇이다.
  # 대상은 작성자(pull_request.user)와 이벤트 발신자(sender) 둘 다다 — App은 사람이 연 PR의 브랜치에 push하고 머지할 수 있다
  IFS=',' read -r -a arr_bots <<< "$BOT_AUTHORS"
  for b in "${arr_bots[@]}"; do
    if [[ ${PR_AUTHOR,,} == "${b,,}" ]]; then is_bot=1; fi
    if [[ -n $PR_SENDER && ${PR_SENDER,,} == "${b,,}" ]]; then s_login=1; fi
  done
  if [[ -n $PR_AUTHOR_ID ]]; then
    for b in "${BOT_ID_LIST[@]}"; do
      if [[ $PR_AUTHOR_ID == "$b" ]]; then by_id=1; fi
    done
  fi
  if [[ -n $PR_SENDER_ID ]]; then
    for b in "${BOT_ID_LIST[@]}"; do
      if [[ $PR_SENDER_ID == "$b" ]]; then s_by_id=1; fi
    done
  fi
  if [[ $is_bot == 0 && $by_id == 1 ]]; then
    printf "  봇 판정: 로그인 '%s' — 봇 로그인 목록 밖 · 계정 ID %s — VALIDATE_BOT_IDS 안 → 봇으로 본다\n" "$PR_AUTHOR" "$PR_AUTHOR_ID"
    is_bot=1
  fi
  # 봇 규칙 메시지의 주어: 작성자가 봇이면 기존 문구 그대로, 발신자 때문에 봇이면 발신자와 작성자를 함께 적는다
  lbl_actor="봇 작성자 '$PR_AUTHOR'"; lbl_bot="봇 '$PR_AUTHOR'"
  if [[ $is_bot == 0 && ( $s_login == 1 || $s_by_id == 1 ) ]]; then
    if [[ $s_login == 1 ]]; then s_why='로그인이 봇 로그인 목록 안'; fi
    if [[ $s_by_id == 1 ]]; then s_why+="${s_why:+ · }계정 ID ${PR_SENDER_ID} — VALIDATE_BOT_IDS 안"; fi
    printf "  봇 판정: 작성자 '%s'는 봇 아님 · 이벤트 발신자 '%s'는 봇(%s) → 발신자 기준으로 봇 PR로 본다 — PR 전체(merge-base ↔ head)에 봇 규칙을 적용한다\n" "$PR_AUTHOR" "$PR_SENDER" "$s_why"
    lbl_actor="봇 발신자 '$PR_SENDER'(작성자 '$PR_AUTHOR')"; lbl_bot=$lbl_actor
    is_bot=1
  fi
  if [[ $is_bot == 0 ]]; then
    msg="작성자 '$PR_AUTHOR'는 봇 아님 — 경로 제한 없음(ruleset·리뷰가 게이트)"
    if [[ -n $PR_AUTHOR_ID ]]; then msg+=" · 계정 ID ${PR_AUTHOR_ID}도 VALIDATE_BOT_IDS 밖"; fi
    if [[ -n $PR_SENDER ]]; then
      msg+=" · 이벤트 발신자 '$PR_SENDER'도 봇 아님"
      if [[ -n $PR_SENDER_ID ]]; then msg+="(계정 ID ${PR_SENDER_ID}도 VALIDATE_BOT_IDS 밖)"; fi
    else
      msg+=" · 이벤트 발신자 미지정(PR 이벤트 아님) — 작성자로만 판정"
    fi
    pass "6 AUTHOR" "$msg"
    return 0
  fi
  # 입력: CHANGED_DIFF(+CHANGED_FILES) 또는 git(VALIDATE_BASE_SHA·VALIDATE_HEAD_SHA). 없으면 fail-closed
  if [[ -n $CHANGED_DIFF ]]; then
    [[ -f $CHANGED_DIFF ]] || { fail "6 AUTHOR-input" "diff 파일 없음: $CHANGED_DIFF"; return 0; }
    diff_text=$(tr -d '\r' < "$CHANGED_DIFF")
  elif [[ -n $BASE_SHA && -n $HEAD_SHA ]]; then
    if ! git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      fail "6 AUTHOR-input" "${lbl_actor}인데 git 저장소가 아니라 diff를 계산할 수 없음"
      return 0
    fi
    # merge-base ↔ HEAD(계약 §이미지·승격 전제 ③). 두 점 diff(BASE HEAD)는 PR 브랜치가 main 끝보다 뒤처져 있으면 main 쪽 변경의
    # 역까지 섞는다(정상 봇 PR이 main의 변경 때문에 FAIL한다). 입력 해석·merge-base·diff가 실패하면 set -e로 요약 없이 끝나지 않고
    # 6 AUTHOR-input FAIL로 남긴다(fail-closed). '-'로 시작하는 값은 git 옵션으로 읽히므로 해석 전에 거부하고, 해석은
    # `^{commit}`으로 커밋 객체를 실제로 읽어 본다(40자 hex는 객체가 없어도 형식만으로 풀리기 때문이다).
    # merge-base는 정확히 하나여야 한다(계약 판정 규칙 ①): `git merge-base --all`이 둘 이상이면(교차 이력) git merge-base는 그중
    # 하나를 골라 주는데, head 트리를 "고른 쪽 + digest 한 줄"로 만들면 그 diff는 깨끗하고 실제 머지 결과는 다른 파일을 바꾼다.
    # git diff 옵션 고정(규칙 ④) — 각 옵션이 막는 것:
    #   --no-ext-diff              diff.external·GIT_EXTERNAL_DIFF·diff.<driver>.command 가 출력을 대신 만들지 못한다
    #   --no-textconv              .gitattributes 의 diff=<driver> 에 설정된 textconv가 내용을 바꿔 보여 주지 못한다
    #   --no-renames               이름 변경을 옛 경로 삭제 + 새 경로 추가로 — 파일 목록에 옛 경로도 나온다(diff.renames 무시)
    #   --ignore-submodules=none   .gitmodules·설정의 submodule.<name>.ignore(all 등)가 gitlink 변경을 숨기지 못한다
    #   --no-color                 color.diff 설정이 색 코드를 넣지 못한다
    local -a sha_in=(VALIDATE_BASE_SHA "$BASE_SHA" VALIDATE_HEAD_SHA "$HEAD_SHA") sha_c=() mb_list=() diff_opts=(--no-ext-diff
      --no-textconv --no-renames --ignore-submodules=none --no-color)
    local k c mb mbs mb_rc=0
    for ((k = 0; k < ${#sha_in[@]}; k += 2)); do
      if [[ ${sha_in[k+1]} == -* ]]; then
        fail "6 AUTHOR-input" "${lbl_actor} — ${sha_in[k]} '${sha_in[k+1]}'가 '-'로 시작한다(git 옵션으로 읽힌다) — fail-closed"
        return 0
      fi
      if ! c=$(git -C "$ROOT" rev-parse --verify --quiet "${sha_in[k+1]}^{commit}"); then
        fail "6 AUTHOR-input" "${lbl_actor} — ${sha_in[k]} '${sha_in[k+1]}'가 이 저장소의 커밋으로 풀리지 않음(객체 없음 · 잘못된 값 · 얕은 체크아웃) — fail-closed"
        return 0
      fi
      sha_c+=("${c%$'\r'}")
    done
    mbs=$(git -C "$ROOT" merge-base --all "${sha_c[0]}" "${sha_c[1]}") || mb_rc=$?
    while IFS= read -r c; do
      c=${c%$'\r'}
      if [[ -n $c ]]; then mb_list+=("$c"); fi
    done <<< "$mbs"
    if [[ $mb_rc != 0 || ${#mb_list[@]} -eq 0 ]]; then
      if [[ $mb_rc == 1 ]]; then c='공통 조상 없음(얕은 체크아웃이면 이력이 모자라도 이렇게 나온다)'; else c="git merge-base exit $mb_rc"; fi
      fail "6 AUTHOR-input" "${lbl_actor} — merge-base 계산 실패: $c — VALIDATE_BASE_SHA '$BASE_SHA' · VALIDATE_HEAD_SHA '$HEAD_SHA' — fail-closed"
      return 0
    fi
    if [[ ${#mb_list[@]} -ne 1 ]]; then
      fail "6 AUTHOR-input" "${lbl_actor} — merge-base가 ${#mb_list[@]}개(git merge-base --all — 교차 이력): 정확히 하나여야 한다(하나를 골라 본 diff는 실제 머지 결과와 다를 수 있다) — VALIDATE_BASE_SHA '$BASE_SHA' · VALIDATE_HEAD_SHA '$HEAD_SHA' — fail-closed"
      return 0
    fi
    mb=${mb_list[0]}
    if [[ -z $CHANGED_FILES ]]; then
      if ! CHANGED_FILES=$(git -C "$ROOT" diff "${diff_opts[@]}" --name-only "$mb" "${sha_c[1]}" | tr -d '\r'); then
        fail "6 AUTHOR-input" "${lbl_actor} — 변경 파일 목록 계산 실패(git diff --name-only merge-base ${mb:0:12} ↔ HEAD ${sha_c[1]:0:12}) — fail-closed"
        return 0
      fi
    fi
    if ! diff_text=$(git -C "$ROOT" diff "${diff_opts[@]}" "$mb" "${sha_c[1]}" | tr -d '\r'); then
      fail "6 AUTHOR-input" "${lbl_actor} — diff 계산 실패(git diff merge-base ${mb:0:12} ↔ HEAD ${sha_c[1]:0:12}) — fail-closed"
      return 0
    fi
  fi
  if [[ -z $CHANGED_FILES || -z $diff_text ]]; then
    fail "6 AUTHOR-input" "${lbl_actor}인데 변경 파일 목록/diff 입력이 없음(CHANGED_FILES+CHANGED_DIFF 또는 VALIDATE_BASE_SHA+VALIDATE_HEAD_SHA) — fail-closed"
    return 0
  fi
  while IFS= read -r f; do
    [[ -n $f ]] || continue
    n=$((n + 1))
    [[ $f =~ $RE_BOT_FILE ]] || fail "6 AUTHOR-file" "${lbl_bot}의 변경 파일 '$f' 불허(apps/*/overlays/dev/kustomization.yaml만)"
  done < <(printf '%s\n' "$CHANGED_FILES")
  [[ $n -gt 0 ]] || fail "6 AUTHOR-file" "${lbl_bot} PR에 변경 파일이 없음"
  # diff 파서(계약 판정 규칙 ②·③):
  #   - 상태: 'diff --git' 줄에서 머리 구간(in_hunk=0)으로 돌아가고, '@@' 줄 뒤는 hunk 구간(in_hunk=1)이다. hunk 구간에서는 '+'·'-'로
  #     시작하는 모든 줄이 내용이다('+++ '·'--- ' 포함 — 내용이 '++ '·'-- '로 시작하는 줄은 diff에서 파일 머리줄과 같은 모양이 된다).
  #     머리 구간의 '--- '·'+++ '·'index ' 줄은 머리줄이고, 머리 구간의 그 밖의 '+'·'-' 줄은 해석할 수 없는 줄이다.
  #   - 제자리 교체: hunk 안에서 '-' 줄 하나 바로 뒤에 '+' 줄 하나가 오는 쌍만 허용한다. 짝 없는 '-'(뒤에 문맥·'-'·hunk 끝이 옴)와
  #     짝 없는 '+'(앞에 '-'가 없음 — '+' 뒤의 '+' 포함)는 줄 형식이 맞아도 FAIL — digest 줄 삭제·다른 images 항목으로 옮김·'- digest:'
  #     목록 항목 삽입이 모두 여기 걸린다. 쌍의 두 줄이 모두 digest 줄이면 64hex 밖(들여쓰기·'- '·키·공백)이 같아야 한다 — 쌍이어도
  #     '    digest:'를 '  - digest:'로 바꾸면 새 images 항목이 되어 원래 항목의 고정이 풀린다.
  #     '\ No newline at end of file' 줄은 쌍 판정에서 건너뛴다(개행 없는 마지막 digest 줄의 교체는 '-'·'\'·'+'·'\' 모양이다).
  local in_hunk=0 pend='' pend_on=0 old_shape new_shape re_hex='^(.*sha256:)[0-9a-f]{64}(.*)$'
  while IFS= read -r line; do
    if [[ $in_hunk == 1 ]]; then
      case "$line" in
        "-"*)
          content=${line:1}
          [[ $content =~ $RE_BOT_LINE ]] || fail "6 AUTHOR-line" "봇 diff: images[].digest 외 줄 변경 불허 → '${content}'"
          if [[ $pend_on == 1 ]]; then
            fail "6 AUTHOR-line" "봇 diff: 제자리 교체만 허용 — 짝 없는 삭제 줄(바로 뒤에 추가 줄이 없다) → '${pend}'"
          fi
          pend=$content; pend_on=1
          continue ;;
        "+"*)
          content=${line:1}
          [[ $content =~ $RE_BOT_LINE ]] || fail "6 AUTHOR-line" "봇 diff: images[].digest 외 줄 변경 불허 → '${content}'"
          if [[ $pend_on == 0 ]]; then
            fail "6 AUTHOR-line" "봇 diff: 제자리 교체만 허용 — 짝 없는 추가 줄(바로 앞에 삭제 줄이 없다) → '${content}'"
          elif [[ $pend =~ $RE_BOT_LINE && $content =~ $RE_BOT_LINE ]]; then
            old_shape=$pend; new_shape=$content
            if [[ $pend =~ $re_hex ]]; then old_shape=${BASH_REMATCH[1]}${BASH_REMATCH[2]}; fi
            if [[ $content =~ $re_hex ]]; then new_shape=${BASH_REMATCH[1]}${BASH_REMATCH[2]}; fi
            if [[ $old_shape != "$new_shape" ]]; then
              fail "6 AUTHOR-line" "봇 diff: 제자리 교체만 허용 — digest 값 밖이 바뀐 교체 '${pend}' → '${content}'"
            fi
          fi
          pend_on=0
          continue ;;
        "\\"*) continue ;;
      esac
      # 그 밖의 줄에 닿으면 짝을 기다리던 삭제 줄은 짝이 없는 것이다
      if [[ $pend_on == 1 ]]; then
        fail "6 AUTHOR-line" "봇 diff: 제자리 교체만 허용 — 짝 없는 삭제 줄(바로 뒤에 추가 줄이 없다) → '${pend}'"
        pend_on=0
      fi
      case "$line" in
        " "*|""|"@@"*) continue ;;
        "diff --git "*) in_hunk=0 ;;
        *) fail "6 AUTHOR-line" "봇 diff: 해석할 수 없는 줄 → '$line'"; continue ;;
      esac
    fi
    case "$line" in
      "diff --git "*)
        a_path=${line#diff --git a/}; b_path=${a_path#* b/}; a_path=${a_path%% b/*}
        [[ $a_path == "$b_path" ]] || fail "6 AUTHOR-file" "봇 diff: 이름 변경 불허 ($a_path → $b_path)"
        [[ $b_path =~ $RE_BOT_FILE ]] || fail "6 AUTHOR-file" "봇 diff: 파일 '$b_path' 불허"
        ;;
      "new file mode"*|"deleted file mode"*|"rename "*|"similarity index"*|"Binary files"*|"old mode"*|"new mode"*)
        fail "6 AUTHOR-file" "봇 diff: 파일 추가·삭제·이름/모드 변경 불허 ($line)" ;;
      "@@"*) in_hunk=1 ;;
      "--- "*|"+++ "*|"index "*|" "*|"\\"*|"") ;;
      *) fail "6 AUTHOR-line" "봇 diff: 해석할 수 없는 줄 → '$line'" ;;
    esac
  done < <(printf '%s\n' "$diff_text")
  if [[ $pend_on == 1 ]]; then
    fail "6 AUTHOR-line" "봇 diff: 제자리 교체만 허용 — 짝 없는 삭제 줄(바로 뒤에 추가 줄이 없다) → '${pend}'"
  fi
  finish_group "6 AUTHOR" "${lbl_bot} PR: 변경 파일 ${n}개 모두 overlays/dev kustomization, 변경 줄 모두 images[].digest 값의 제자리 교체" "$fails_before"
}

# -----------------------------------------------------------------------------
# 검사 7 — sync-wave 단일 표 · platform/ 디렉터리
# -----------------------------------------------------------------------------
declare -A WAVE_OF=() COMP_NS=()
load_wave_table() {
  local c w n
  while read -r c w n; do [[ -n $c ]] || continue; WAVE_OF[$c]=$w; COMP_NS[$c]=$n; done <<< "$WAVE_TABLE"
}
check_7_sync_wave() {
  header 7 "sync-wave = 계약 §sync-wave 단일 표 · 표에 없는 platform/<component>/ 금지"
  local f1=$N_FAIL n=0 i name wave path opts comp expected want_path x
  if need_tool "7.1 WAVE" yq; then
    collect_rows "$YQ_APP" "7.1 WAVE" file
    while IFS="$YQ_SEP" read -r i name wave path opts; do
      [[ -n $i ]] || continue
      n=$((n + 1))
      x="${SRC_LABEL[$i]} Application/$name"
      if [[ $name == root ]]; then
        # root app(app-of-apps 진입점, 수동 apply)은 bootstrap/root-app.yaml 에서 clusters/oci-k3s/apps 를 가리킬 때만 표 밖
        if [[ ${SRC_PATH[$i]} != bootstrap/root-app.yaml || $path != clusters/oci-k3s/apps ]]; then
          fail "7.1 WAVE-name" "$x: 'root'는 bootstrap/root-app.yaml에서 source.path clusters/oci-k3s/apps 로만 허용(현재 위치 ${SRC_PATH[$i]}, path '$path', wave $wave)"
        fi
        continue
      elif [[ $name =~ ^platform-(.+)$ ]]; then
        comp=${BASH_REMATCH[1]}
        if [[ -z ${WAVE_OF[$comp]:-} ]]; then
          fail "7.1 WAVE-unknown" "$x: 컴포넌트 '$comp'는 §sync-wave 단일 표에 없음(계약을 먼저 고친다)"
          continue
        fi
        expected=${WAVE_OF[$comp]}
        want_path="platform/$comp"
        if [[ $comp == argocd ]]; then
          # (T075 보정 2026-11-17 · 계약 §validate.yml 6 「Argo CD 자기 관리 경로」) bootstrap/argocd 하나 — 이전에는 platform/argocd도 받았다(관문 밖
          #   platform-argocd.yaml · platform/argocd/**만 바꿔 AppProject · Argo CD 본체를 승인 없이 바꾸는 길). platform/argocd는 자리표시다(7.5)
          want_path=$ARGOCD_SELF_PATH
          [[ $path == "$want_path" ]] || fail "7.1 WAVE-path" "$x: source.path '$path' ≠ $want_path"
        elif [[ $comp == tests ]]; then
          # 예외 1(계약 §Application 규약 이름 행 · 2026-10-29 T059): 검증 Job Application platform-tests ↔ platform/policies/tests
          want_path=platform/policies/tests
          [[ $path == "$want_path" ]] || fail "7.1 WAVE-path" "$x: source.path '$path' ≠ $want_path"
        else
          [[ $path == "$want_path" ]] || fail "7.1 WAVE-path" "$x: source.path '$path' ≠ $want_path"
        fi
      elif [[ $name =~ ^(.+)-(dev|prod)$ ]]; then
        expected=$APP_WAVE
        want_path="apps/${BASH_REMATCH[1]}/overlays/${BASH_REMATCH[2]}"
        [[ $path == "$want_path" ]] || fail "7.1 WAVE-path" "$x: source.path '$path' ≠ $want_path"
      else
        fail "7.1 WAVE-name" "$x: 이름 규약 위반(platform-<component> · <pod>-<env> · root)"
        continue
      fi
      if [[ $wave == "-" ]]; then
        fail "7.1 WAVE-missing" "$x: argocd.argoproj.io/sync-wave 어노테이션 없음(기대 $expected)"
      elif [[ $wave != "$expected" ]]; then
        fail "7.1 WAVE-mismatch" "$x: sync-wave $wave ≠ 표 $expected"
      fi
    done < <(printf '%s' "$ROWS")
    finish_group "7.1 WAVE" "Application ${n}개 sync-wave·이름·경로 = 단일 표" "$f1"
  fi
  local f2=$N_FAIL d dn cnt=0
  if [[ -d "$ROOT/platform" ]]; then
    for d in "$ROOT"/platform/*/; do
      [[ -d $d ]] || continue
      dn=$(basename "$d"); cnt=$((cnt + 1))
      # 표의 tests 행은 중첩 디렉터리 platform/policies/tests(7.1 예외)를 가리킨다 — 그 키가 platform/tests/를 통과시키는 사각을 막는다(T059 리뷰 r1 A3 · C6)
      if [[ $dn == tests ]]; then fail "7.2 WAVE-dir" "platform/tests/: 표의 tests 행은 platform/policies/tests(검증 Job Application platform-tests)를 뜻한다 — 이 디렉터리는 금지"; continue; fi
      [[ -n ${WAVE_OF[$dn]:-} ]] || fail "7.2 WAVE-dir" "platform/$dn/: §sync-wave 단일 표에 없는 디렉터리(표를 먼저 고친다)"
    done
  fi
  finish_group "7.2 WAVE-dir" "platform/ 디렉터리 ${cnt}개 모두 단일 표에 있음" "$f2"

  # 7.3 `secrets/<ns>/`의 단일 소유와 배달(설계 D3 조건 2). 네 갈래를 본다:
  #   (a) base 참조: `secrets/` 아래를 base(resources·bases·components)로 포함하는 kustomization은 배달자 하나뿐이고,
  #       **배달자 자신(`platform/secrets`)을 base로 끌어가는 것도 금지**다(전이 이중 소유 — 소비자 렌더에 ES가 들어간다).
  #       예외는 `secrets/<ns>/kustomization.yaml`이 **자기 디렉터리 안**의 파일을 가리키는 경우뿐이다.
  #       위치를 판정할 수 없는 항목(절대 경로 · 저장소 밖으로 나가는 상대 경로)은 fail-closed로 FAIL한다 —
  #       로컬에서는 렌더되지만 Argo repo-server의 체크아웃 경로에서는 같은 경로가 성립하지 않는다.
  #   (b) 소유자 대조(렌더 기준): `secrets/**` **파일**의 ExternalSecret과 같은 이름이 배달자 밖 소스(파일·렌더)에도
  #       있으면 FAIL. 파일 복사본 · 전이 base · helm 렌더로 두 Application이 같은 ES를 각자 적용하는 경로를 잡는다.
  #   (c) 죽은 선언(파일 단위): `secrets/**` 파일의 ES가 `platform/secrets` **렌더**에 없으면 FAIL —
  #       `secrets/` 바로 아래 파일 · `secrets/<ns>/sub/` · ns kustomization에 등록하지 않은 파일이 모두 여기 걸린다.
  #       kustomize가 없으면(렌더 0) 이 갈래는 돌지 않는다(5.6의 "원본 N · 렌더 M" 관례와 같다).
  #   (d) 적용 주체: `secrets` 또는 `secrets/*`를 가리키는 Application은 없어야 하고(multi-source의 두 번째 source 포함),
  #       배달자가 있으면 `source.path == platform/secrets`인 Application이 있어야 한다.
  #   (e) 구조 금지(계약 §validate.yml 4 · T045 G4): 배달자의 최상위 키는 `{apiVersion, kind, resources}`,
  #       `secrets/**`의 kustomization은 거기에 `namespace`까지만. 변환 키가 있으면 원본은 그대로인 채 배달자 **렌더에서만**
  #       store·`remoteRef`·`creationPolicy`가 바뀐다(3.2의 위치 판정은 원본 경로 기준이라 그 변형을 보지 못했다 — 같은 PR에서
  #       3.2에 배달자 렌더를 더해 결과도 함께 본다). YAML 맵으로 읽히지 않으면 fail-closed로 FAIL한다.
  #   디렉터리 단위 완전성((c)의 보완 · kustomize 없이도 도는 그물)은 **실제 저장소 루트에서는 항상** 본다.
  #   부분 트리 예외(배달자 구조를 쓰지 않는 픽스처)는 `--root`가 저장소 루트가 아닐 때만 적용한다.
  local f3=$N_FAIL nref=0 nown=0 nself=0 ndir=0 nin=0 nskip=0 owner=0 owner_rendered=0 napp_owner=0 nkey=0
  local nes_src=0 nes_render=0 kfile rk kdir entry r rd sdir msg3 i p ns name app apath kallow extra bases
  local -A SEC_INCLUDED=() ES_FILE_SRC=() ES_FILE_NS=() ES_OWNER_RENDER=() ES_FOREIGN=()
  if [[ -f "$ROOT/$SECRETS_OWNER_KUST" ]]; then owner=1; fi
  if need_tool "7.3 WAVE-secrets-base" yq; then
    # (a) base 참조. 항목은 문서를 explode(.)로 푼 뒤 읽는다(YQ_KUST_BASES) — 풀어 읽지 못하면 위치를 판정할 수 없으므로 FAIL(fail-closed)
    for kfile in "${KUST_FILES[@]}"; do
      rk=$(rel "$kfile"); kdir=$(dirname "$rk")
      [[ $kdir != . ]] || kdir=''
      if ! bases=$(yq_lines "$YQ_KUST_BASES" "$kfile"); then
        fail "7.3 WAVE-secrets-base" "$rk: base 항목(resources·bases·components)을 yq로 풀어 읽지 못했다 — secrets/ 아래를 가리키는지 판정할 수 없다(fail-closed · 맵이 아닌 문서 · 풀 수 없는 앵커·병합 키 등)"
        continue
      fi
      while IFS= read -r entry; do
        [[ -n $entry ]] || continue
        case "$entry" in *://*|git@*) continue ;; esac   # 원격 base는 경로 판정 대상이 아니다
        if [[ $entry == /* ]]; then
          fail "7.3 WAVE-secrets-base" "$rk: base '$entry' — 절대 경로 금지(위치 판정 불가 · Argo repo-server의 체크아웃 경로에서는 성립하지 않는다)"
          continue
        fi
        r=$(norm_rel "$kdir" "$entry")
        if [[ -z $r ]]; then
          fail "7.3 WAVE-secrets-base" "$rk: base '$entry' — 저장소 밖으로 나가는 경로(위치 판정 불가 · 로컬에서만 렌더되고 Argo repo-server에서는 실패한다)"
          continue
        fi
        if [[ $rk != "$SECRETS_OWNER_KUST" && ( $r == "$SECRETS_OWNER_DIR" || $r == "$SECRETS_OWNER_DIR"/* ) ]]; then
          fail "7.3 WAVE-secrets-base" "$rk: base '$entry'(→ $r) — 배달자 $SECRETS_OWNER_DIR 를 base로 끌어가면 그 소비자 Application이 ExternalSecret을 함께 적용한다(전이 이중 소유)"
          continue
        fi
        [[ $r == "$SECRETS_SRC_DIR" || $r == "$SECRETS_SRC_DIR"/* ]] || continue
        nref=$((nref + 1))
        if [[ $rk == "$SECRETS_OWNER_KUST" ]]; then
          SEC_INCLUDED[$r]=1; nown=$((nown + 1))
        elif [[ -n $kdir && ( $r == "$kdir" || $r == "$kdir"/* ) ]]; then
          nself=$((nself + 1))   # `secrets/<ns>/kustomization.yaml`이 자기 디렉터리 안의 파일을 가리키는 것은 정상이다
        else
          fail "7.3 WAVE-secrets-base" "$rk: base '$entry'(→ $r) — secrets/ 아래를 base로 가질 수 있는 kustomization은 $SECRETS_OWNER_KUST 하나뿐이다(단일 소유 — 두 Application이 한 ExternalSecret을 각자 적용하면 소유권이 갈린다)"
        fi
      done <<< "$bases"
    done

    # (e) 변환 키 금지 — 배달자와 `secrets/**`의 kustomization은 base를 묶기만 한다(계약 §validate.yml 4 · T045 G4)
    for kfile in "${KUST_FILES[@]}"; do
      rk=$(rel "$kfile")
      if [[ $rk == "$SECRETS_OWNER_KUST" ]]; then kallow=$SECRETS_OWNER_KEYS
      elif [[ $rk == "$SECRETS_SRC_DIR"/* ]]; then kallow=$SECRETS_NS_KEYS
      else continue
      fi
      nkey=$((nkey + 1))
      if ! extra=$(yq -N "keys - $kallow | join(\",\")" "$kfile" 2>/dev/null); then
        fail "7.3 WAVE-secrets-base" "$rk: 최상위 키를 읽지 못했다(YAML 맵이 아니거나 파싱 실패) — 변환 키 검사 불가라 fail-closed"
        continue
      fi
      extra=$(printf '%s' "$extra" | tr -d '\n' | tr -s ',' ',')
      extra=${extra%,}; extra=${extra#,}
      [[ -z $extra ]] || fail "7.3 WAVE-secrets-base" "$rk: 최상위 키 '$extra' 금지 — 허용은 $kallow 뿐이다(배달자·secrets/<ns>는 base를 묶기만 한다: 계약 §validate.yml 4). 변환 키가 있으면 원본 파일은 그대로인 채 Argo가 적용하는 렌더에서만 store·remoteRef·creationPolicy가 바뀐다"
    done

    # (b)(c) ExternalSecret 소유자 대조. 이름으로 맞춘다 — `secrets/<ns>/kustomization.yaml`의 `namespace:` 변환기가
    #   원본 파일에 없던 ns를 렌더에서 채울 수 있어 (ns/name) 쌍으로는 정상 트리가 어긋난다(긍정 픽스처가 그 모양이다).
    for ((i = 0; i < SRC_N; i++)); do
      if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == "$SECRETS_OWNER_DIR" ]]; then owner_rendered=1; fi
    done
    collect_rows "$YQ_ES" "7.3 WAVE-secrets-base" all
    while IFS="$YQ_SEP" read -r i _ ns name _ _ _ _ _ _; do
      [[ -n $i ]] || continue
      p=${SRC_PATH[$i]}
      if [[ ${SRC_KIND[$i]} == file && $p =~ $RE_LOC_SECRETS ]]; then
        ES_FILE_SRC[$name]=$p; ES_FILE_NS[$name]=$ns; nes_src=$((nes_src + 1))
      elif [[ ${SRC_KIND[$i]} == rendered && $p == "$SECRETS_OWNER_DIR" ]]; then
        ES_OWNER_RENDER[$name]=1; nes_render=$((nes_render + 1))
      elif [[ $p == "$SECRETS_OWNER_DIR" || $p =~ $RE_LOC_SECRETS ]]; then
        :   # 배달자 자신과 `secrets/<ns>` 렌더는 같은 소유자다 — 비교 대상이 아니다
      else
        ES_FOREIGN[$name]="${ES_FOREIGN[$name]:+${ES_FOREIGN[$name]}, }${SRC_LABEL[$i]}"
      fi
    done < <(printf '%s' "$ROWS")
    for name in "${!ES_FILE_SRC[@]}"; do
      if [[ -n ${ES_FOREIGN[$name]:-} ]]; then
        fail "7.3 WAVE-secrets-base" "ExternalSecret '${ES_FILE_NS[$name]}/$name'(원본 ${ES_FILE_SRC[$name]})이 배달자 밖 소스에도 있다: ${ES_FOREIGN[$name]} — 같은 ExternalSecret을 두 Application이 각자 적용한다(파일 복사본 · 전이 base · helm 렌더)"
      fi
      if [[ $owner_rendered == 1 && -z ${ES_OWNER_RENDER[$name]:-} ]]; then
        fail "7.3 WAVE-secrets-base" "${ES_FILE_SRC[$name]} ExternalSecret '$name': $SECRETS_OWNER_DIR 렌더에 없다 — 어떤 Application도 적용하지 않는 죽은 선언이다(배달자 또는 그 ns kustomization에 등록되지 않았다)"
      fi
    done

    # (d) 적용 주체 — Application의 모든 path
    collect_rows "$YQ_APP_PATHS" "7.3 WAVE-secrets-base" file
    while IFS="$YQ_SEP" read -r i app apath; do
      [[ -n $i ]] || continue
      if [[ $apath == "$SECRETS_SRC_DIR" || $apath == "$SECRETS_SRC_DIR"/* ]]; then
        fail "7.3 WAVE-secrets-base" "${SRC_LABEL[$i]} Application/$app: source.path '$apath' — secrets/<ns>의 적용 주체는 $SECRETS_OWNER_DIR 하나뿐이다(계약 §디렉터리 · multi-source의 두 번째 source도 포함)"
      fi
      if [[ $apath == "$SECRETS_OWNER_DIR" ]]; then napp_owner=$((napp_owner + 1)); fi
    done < <(printf '%s' "$ROWS")
    if [[ $owner == 1 && $napp_owner -eq 0 ]]; then
      fail "7.3 WAVE-secrets-base" "Application 없음 — source.path가 $SECRETS_OWNER_DIR 인 Application이 하나도 없다(배달자를 적용하는 주체가 없어 secrets/<ns>가 클러스터에 도달하지 않는다)"
    fi

    # 디렉터리 단위 완전성
    if [[ -d "$ROOT/$SECRETS_SRC_DIR" ]]; then
      for sdir in "$ROOT/$SECRETS_SRC_DIR"/*/; do
        sdir=${sdir%/}
        [[ -d $sdir ]] || continue
        [[ -n $(find "$sdir" -maxdepth 1 -type f \( -name '*.yaml' -o -name '*.yml' \) -print -quit) ]] || continue
        rd=$(rel "$sdir"); ndir=$((ndir + 1))
        if [[ -n ${SEC_INCLUDED[$rd]:-} ]]; then nin=$((nin + 1)); continue; fi
        if [[ $owner == 1 ]]; then
          fail "7.3 WAVE-secrets-base" "$rd/: $SECRETS_OWNER_KUST 의 resources에 없음 — 어떤 Application도 적용하지 않는 죽은 선언이다(ExternalSecret이 git에만 있고 클러스터에는 오지 않는다)"
        elif [[ $ROOT == "$REPO_ROOT" || -d "$ROOT/$SECRETS_OWNER_DIR" || -f "$sdir/kustomization.yaml" ]]; then
          fail "7.3 WAVE-secrets-base" "$rd/: 배달자 $SECRETS_OWNER_KUST 가 없음 — 이 디렉터리를 적용하는 Application이 없다(죽은 선언)"
        else
          nskip=$((nskip + 1))   # 배달자 구조를 쓰지 않는 부분 트리(픽스처) — 완전성 검사 대상이 아니다
        fi
      done
    fi
    msg3="secrets/ 경로 base 참조 ${nref}건(배달자 ${nown} · secrets/<ns> 자기 디렉터리 ${nself}) · secrets/<ns> ${ndir}개 중 배달자 포함 ${nin}개 · secrets/** 파일 ES ${nes_src}개 ↔ 배달자 렌더 ES ${nes_render}개 · 배달자·secrets/** kustomization ${nkey}개 변환 키 없음"
    [[ $owner_rendered == 1 ]] || msg3+=" · 배달자 렌더 0(kustomize 없음이거나 배달자가 없는 트리 — 파일 단위 죽은 선언·소유자 대조는 돌지 않았다)"
    [[ $nskip -eq 0 ]] || msg3+=" · 배달자 구조가 아닌 트리라 완전성 검사 제외 ${nskip}개"
    finish_group "7.3 WAVE-secrets-base" "$msg3" "$f3"
  fi
}

# 7.4 Application은 source를 덮어쓰지 않는다(계약 §validate.yml 4 「(T046)」 둘째 줄 · 설계 t046 D8).
#   이 스크립트의 렌더 검사는 전부 `kustomize build <디렉터리>`를 본다. Argo는 Application의 `spec.source`로 렌더하므로
#   `kustomize.patches`·`helm.values`·`directory`·`plugin` 같은 키, 다른 `repoURL`·`targetRevision`, multi-source(`spec.sources`)
#   중 하나만 있어도 **적용되는 렌더 ≠ 검사한 렌더**가 된다(2026-09-28 검증 V-A2: Application에 args 패치를 넣은 미니 트리가
#   검사 10을 포함한 전체 PASS). 대상은 7.1과 같은 파일 열거(모든 YAML의 Application — 실제 트리에서는 clusters/oci-k3s/apps/*.yaml
#   과 bootstrap/root-app.yaml)에 **kustomize 렌더도 더한다**(렌더에서만 나타나는 Application도 Argo가 적용할 수 있다).
# `spec.source`를 건드리지 않고 적용 렌더를 바꾸는 두 경로도 막는다(2026-09-28 재검증 RB-1 — Argo CD v3.5.2 소스 판독, 라이브 미실측):
#   (a) 7.4 APP-source-file — source 경로 안의 `.argocd-source.yaml` · `.argocd-source-<앱 이름>.yaml`. repo-server가 매 렌더마다 이 파일을
#       source에 JSON merge patch로 합친다(reposerver/repository/repository.go `mergeSourceParameters` — Chart·Path·RepoURL·TargetRevision만
#       원래 값으로 되돌리고 kustomize·helm·directory·plugin은 남긴다). 파일 위치로는 어느 Application의 경로인지 가리지 않고
#       --root 트리(tests/·charts/·.git/ 제외 — 7.1의 파일 열거와 같은 제외) 어디에 있든 FAIL한다.
#   (b) 7.4 APP-source-hydrator — Application `spec.sourceHydrator`. 있으면 Argo는 `spec.source`보다 hydrator의 syncSource(다른 브랜치·
#       경로)를 먼저 쓴다(pkg/apis/application/v1alpha1/types.go `GetSource`).
#   (c) 7.4 APP-source-operation — Application **최상위** `operation`(spec 밖). `operation.sync.source`·`revision`·`manifests`로 한 번의
#       동기화 source를 바꾼다(2026-09-28 범위 한정 검증 DV-1 — types.go 필드 판독, 컨트롤러 동작은 라이브 미실측). Git에 선언하는
#       필드가 아니므로 키가 있으면(빈 맵 포함) FAIL한다.
#   ⚠ 이 목록이 Argo의 모든 우회 경로를 덮는다고 주장하지 않는다 — 형식별 정책(T047)은 검사 11 · 12.5가 맡는다.
# 7.4 혼자서는 보지 못하던 사각(코드로 확인)은 검사 11 · 12.5가 막는다(T047): `kind: List`로 감싼 Application과 kind와 무관한 최상위
#   items 목록(11.1 — 파일 단위 추출은 최상위 문서의 kind만 본다), directory source 경로의 `.json`·`.jsonnet`(11.3 — 파일 열거가
#   *.yaml·*.yml뿐인데 Argo directory source는 둘도 읽는다), ApplicationSet의 template(11.2 — kind가 Application인 문서만 본다),
#   경로에 `/charts/`가 든 곳의 `.argocd-source*.yaml`(12.5 — 이름이 charts인 디렉터리는 인플레이트 캐시 자리에만 있을 수 있다).
check_7_app_source() {
  header 7.4 "Application source 덮어쓰기 금지 — spec.source 키 = {${APP_SOURCE_KEYS//,/, }} · multi-source·sourceHydrator 금지 · repoURL·targetRevision 고정 · .argocd-source*.yaml 금지"
  local f4=$N_FAIL n=0 nsf=0 i name hs hss hh ho sk repo rev x p
  # (a) 파일 이름만 보므로 yq가 없어도 돈다(도구 없음 SKIP 모드에서도 이 갈래는 판정한다)
  while IFS= read -r p; do
    [[ -n $p ]] || continue
    nsf=$((nsf + 1))
    fail "7.4 APP-source-file" "$(rel "$p"): Argo CD가 이 경로를 source로 쓰는 Application의 source 파라미터(kustomize·helm·directory·plugin)에 이 파일을 합친다 — Argo가 적용하는 렌더가 validate가 빌드한 렌더와 갈린다(파일 이름 .argocd-source.yaml · .argocd-source-<앱 이름>.yaml 금지)"
  done < <(find "$ROOT" \( -name '.argocd-source.yaml' -o -name '.argocd-source-*.yaml' \) -not -type d \
             -not -path '*/.git/*' -not -path "$ROOT/tests/*" -not -path '*/charts/*' | LC_ALL=C sort)
  need_tool "7.4 APP-source" yq || return 0
  collect_rows "$YQ_APP_SRC" "7.4 APP-source" all
  while IFS="$YQ_SEP" read -r i name hs hss hh ho sk repo rev; do
    [[ -n $i ]] || continue
    n=$((n + 1))
    x="${SRC_LABEL[$i]} Application/$name"
    if [[ $ho != false ]]; then
      fail "7.4 APP-source-operation" "$x: 최상위 operation 금지 — operation.sync(source·revision·manifests)는 한 번의 동기화 source를 바꿔 Argo가 적용하는 렌더가 validate가 빌드한 렌더와 갈린다(Git에 선언하는 필드가 아니다)"
    fi
    if [[ $hss != false ]]; then
      fail "7.4 APP-source-multi" "$x: spec.sources(multi-source) 금지 — 원소마다 저장소·리비전·오버라이드를 따로 둘 수 있어 Argo가 적용하는 렌더가 validate가 빌드한 렌더와 갈린다"
    fi
    if [[ $hh != false ]]; then
      fail "7.4 APP-source-hydrator" "$x: spec.sourceHydrator 금지 — Argo는 spec.source보다 hydrator의 syncSource(다른 브랜치·경로)를 먼저 써서 적용하는 렌더가 validate가 빌드한 렌더와 갈린다"
    fi
    if [[ $hs != true ]]; then
      [[ $hss != false ]] || fail "7.4 APP-source" "$x: spec.source 없음 — 판정할 source가 없다(fail-closed)"
      continue
    fi
    [[ $sk == "$APP_SOURCE_KEYS" ]] \
      || fail "7.4 APP-source" "$x: spec.source 키 [$sk] ≠ {${APP_SOURCE_KEYS//,/, }} — kustomize·helm·directory·plugin 같은 Application 수준 오버라이드는 Argo가 적용하는 렌더를 validate가 빌드한 렌더와 다르게 만든다(렌더를 보는 검사 3·5.6·9·10이 한꺼번에 무력해진다)"
    [[ $repo == "$APP_REPO_URL" ]] \
      || fail "7.4 APP-source-ref" "$x: spec.source.repoURL '$repo' ≠ $APP_REPO_URL(이 저장소 — 다른 저장소의 매니페스트는 이 검사를 거치지 않는다)"
    [[ $rev == "$APP_TARGET_REV" ]] \
      || fail "7.4 APP-source-ref" "$x: spec.source.targetRevision '$rev' ≠ $APP_TARGET_REV(리뷰·검사를 거치지 않은 브랜치·태그·커밋을 적용하는 길)"
  done < <(printf '%s' "$ROWS")
  finish_group "7.4 APP-source" "Application ${n}개(파일+렌더링) spec.source 키 = {${APP_SOURCE_KEYS//,/, }} · multi-source 없음 · repoURL = 이 저장소 · targetRevision = $APP_TARGET_REV · sourceHydrator·operation 없음 · .argocd-source*.yaml ${nsf}개" "$f4"
}

# -----------------------------------------------------------------------------
# 검사 8 — gitleaks(파일 스캔). 대상 0개면 FAIL(빈 트리에서 조용히 통과하지 않음)
# -----------------------------------------------------------------------------
check_8_gitleaks() {
  header 8 "gitleaks 파일 스캔(대상 0개면 FAIL)"
  local fails_before=$N_FAIL targets out rc
  targets=$(find "$ROOT" -type f -not -path '*/.git/*' -not -name '.gitkeep' -not -name '.keep' | wc -l | tr -d '[:space:]')
  if [[ $targets -eq 0 ]]; then
    fail "8 LEAK-no-target" "스캔 대상 파일 0개 — 빈 트리는 통과가 아니라 실패다"
    return 0
  fi
  need_tool "8 LEAK" gitleaks || return 0
  rc=0
  if gitleaks dir --help >/dev/null 2>&1; then
    out=$(gitleaks dir "$ROOT" --no-banner --no-color --redact --exit-code 1 2>&1) || rc=$?
  else
    out=$(gitleaks detect --no-git --source "$ROOT" --no-banner --no-color --redact --exit-code 1 2>&1) || rc=$?
  fi
  case $rc in
    0) ;;
    1) fail "8 LEAK" "gitleaks가 비밀 후보를 찾음: $(printf '%s' "$out" | tr -d '\r' | grep -E 'Finding|File|RuleID|Fingerprint' | head -n 8 | tr '\n' ' ')" ;;
    *) fail "8 LEAK" "gitleaks 실행 오류(rc=$rc): $(printf '%s' "$out" | tr -d '\r' | tail -n 3 | tr '\n' ' ')" ;;
  esac
  finish_group "8 LEAK" "gitleaks 파일 스캔 대상 ${targets}개, 비밀 없음" "$fails_before"
}

# -----------------------------------------------------------------------------
# 검사 9 — ClusterSecretStore(계약 §ClusterSecretStore 5개 표 · §이름·인증 규약)
#
# 왜 검사 3 그룹이 아닌가: 계약 §ExternalSecret 규약의 "7항목"과 3.1–3.7이 1:1이라 3.x를 더 쓰면 번호가 충돌한다
#   (같은 이유로 G3의 WAVE-secrets-base도 3 그룹 밖에 둔다 — 설계 R-12).
#
# 이 검사가 막는 것 중 **가장 중요한 하나**: vault store에서 `auth.kubernetes.serviceAccountRef.namespace`를 빠뜨리면
#   ESO 2.10.0은 'referent auth'로 보고 **로그인을 한 번도 하지 않은 채** `Ready=True / reason=Valid / "store validated"`를
#   찍는다. 라이브 status로는 정상 store와 구분되지 않으므로(`platform/secret-stores/README.md` §1) 이 정적 검사가
#   유일한 자동 방어선이다. CRD 스키마에도 필수 필드가 아니라 kubeconform으로는 잡히지 않는다.
# -----------------------------------------------------------------------------
check_9_clustersecretstores() {
  header 9 "ClusterSecretStore: 이름 집합·위치·provider별 인증 = 계약 §ClusterSecretStore 5개 표"
  need_tool "9 CSS" yq || return 0
  local i name ns pkeys x want_provider want_sa n=0 c p s rest
  local server vpath vver akeys mount role saname sans auds
  local rns url cans saks
  local -a arr
  local -A CSS_PROVIDER=() CSS_SA=() seen=()

  while read -r c p s; do
    [[ -n $c ]] || continue
    CSS_PROVIDER[$c]=$p; CSS_SA[$c]=$s
  done <<< "$CSS_TABLE"

  # 9.1 위치 · metadata.namespace · provider · 이름 집합
  local f1=$N_FAIL
  collect_rows "$YQ_CSS" "9.1 CSS-set" all
  while IFS="$YQ_SEP" read -r i name ns pkeys; do
    [[ -n $i ]] || continue
    n=$((n + 1))
    x="${SRC_LABEL[$i]} ClusterSecretStore/$name"
    [[ ${SRC_PATH[$i]} =~ $RE_LOC_SECRET_STORES ]] \
      || fail "9.1 CSS-location" "$x: ClusterSecretStore는 platform/secret-stores/ 에만 둔다(계약 §디렉터리) — 현재 위치 '${SRC_PATH[$i]}'"
    [[ $ns == "-" ]] \
      || fail "9.1 CSS-namespace" "$x: metadata.namespace '$ns' 금지 — ClusterSecretStore는 클러스터 범위다(전역 namespace 변환기 → 영구 OutOfSync)"
    want_provider=${CSS_PROVIDER[$name]:-}
    if [[ -z $want_provider ]]; then
      fail "9.1 CSS-set" "$x: 계약 §ClusterSecretStore 표에 없는 store 이름(vault-platform·vault-dev·vault-prod·vault-data·k8s-data-ca)"
    else
      if [[ ${SRC_PATH[$i]} =~ $RE_LOC_SECRET_STORES ]]; then seen[$name]=1; fi
      [[ $pkeys == "$want_provider" ]] \
        || fail "9.1 CSS-set" "$x: spec.provider [$pkeys] ≠ 표의 '$want_provider'(provider는 정확히 하나여야 하고 표와 같아야 한다)"
    fi
  done < <(printf '%s' "$ROWS")
  # 이름 집합은 `platform/secret-stores/` 디렉터리가 있을 때만 완전성을 요구한다(부분 트리 픽스처를 오탐하지 않게).
  if [[ -d "$ROOT/platform/secret-stores" ]]; then
    while read -r c rest; do
      [[ -n $c ]] || continue
      [[ -n ${seen[$c]:-} ]] \
        || fail "9.1 CSS-set" "platform/secret-stores/ 에 store '$c' 없음(계약 표 5개 — 이름 집합이 정확히 같아야 한다)"
    done <<< "$CSS_TABLE"
  fi
  finish_group "9.1 CSS-set" "ClusterSecretStore ${n}개(파일+렌더링): 위치 platform/secret-stores/ · metadata.namespace 없음 · 이름·provider = 계약 표 5개" "$f1"

  # 9.2 vault provider
  local f2=$N_FAIL nv=0
  collect_rows "$YQ_CSS_VAULT" "9.2 CSS-auth" all
  while IFS="$YQ_SEP" read -r i name server vpath vver akeys mount role saname sans auds; do
    [[ -n $i ]] || continue
    nv=$((nv + 1))
    x="${SRC_LABEL[$i]} ClusterSecretStore/$name"
    if [[ $sans == "-" || -z $sans ]]; then
      fail "9.2 CSS-auth-referent" "$x: auth.kubernetes.serviceAccountRef.namespace 없음 = referent auth — ESO가 로그인을 하지 않은 채 Ready=True/reason=Valid가 된다(라이브 status로는 드러나지 않는 가짜 PASS). '$CSS_SA_NS'를 반드시 적는다"
    elif [[ $sans != "$CSS_SA_NS" ]]; then
      fail "9.2 CSS-auth-referent" "$x: serviceAccountRef.namespace '$sans' ≠ $CSS_SA_NS(계약 §이름·인증 규약)"
    fi
    [[ $auds == "$CSS_VAULT_AUDIENCE" ]] \
      || fail "9.2 CSS-auth-audience" "$x: serviceAccountRef.audiences [$auds] ≠ [$CSS_VAULT_AUDIENCE] — Vault role의 audience와 다르면 403 'invalid audience (aud) claim'이다"
    [[ $akeys == "kubernetes" ]] \
      || fail "9.2 CSS-auth-method" "$x: auth 키 [$akeys] — kubernetes 하나여야 한다(계약 §이름·인증 규약)"
    [[ $mount == "$CSS_VAULT_MOUNT" ]] \
      || fail "9.2 CSS-auth-mount" "$x: auth.kubernetes.mountPath '$mount' ≠ $CSS_VAULT_MOUNT(Vault auth 마운트 경로)"
    if [[ $server != "$CSS_VAULT_SERVER" || $vpath != "$CSS_VAULT_PATH" || $vver != "$CSS_VAULT_VERSION" ]]; then
      fail "9.2 CSS-auth-server" "$x: server/path/version = '$server'/'$vpath'/'$vver' ≠ '$CSS_VAULT_SERVER'/'$CSS_VAULT_PATH'/'$CSS_VAULT_VERSION'(path+version이 다르면 ES의 remoteRef.key 접두 규약(3.1·3.2)이 깨진다)"
    fi
    want_sa=${CSS_SA[$name]:-}
    if [[ -n $want_sa && ( $role != "$want_sa" || $saname != "$want_sa" ) ]]; then
      fail "9.2 CSS-auth-map" "$x: role '$role' · serviceAccountRef.name '$saname' ≠ 계약 표의 '$want_sa'(store ↔ SA/role 매핑 — 뒤바뀌면 그 store가 다른 스코프의 Vault 정책으로 읽는다)"
    fi
  done < <(printf '%s' "$ROWS")
  finish_group "9.2 CSS-auth" "vault provider store ${nv}개(파일+렌더링): serviceAccountRef.namespace=$CSS_SA_NS · audiences=[$CSS_VAULT_AUDIENCE] · mountPath·server·path·version · store↔SA/role 매핑" "$f2"

  # 9.3 kubernetes provider
  local f3=$N_FAIL nk=0
  collect_rows "$YQ_CSS_K8S" "9.3 CSS-k8s" all
  while IFS="$YQ_SEP" read -r i name rns url cans akeys saname sans saks; do
    [[ -n $i ]] || continue
    nk=$((nk + 1))
    x="${SRC_LABEL[$i]} ClusterSecretStore/$name"
    [[ $akeys == "serviceAccount" ]] \
      || fail "9.3 CSS-k8s-auth" "$x: auth 키 [$akeys] — serviceAccount 하나여야 한다(CRD는 cert|serviceAccount|token 중 정확히 하나만 받는다)"
    [[ $sans == "$CSS_SA_NS" ]] \
      || fail "9.3 CSS-k8s-auth" "$x: auth.serviceAccount.namespace '$sans' ≠ $CSS_SA_NS(ClusterSecretStore에서는 생략하면 ES의 ns에서 SA를 찾는다)"
    [[ ",$saks," != *",audiences,"* ]] \
      || fail "9.3 CSS-k8s-audience" "$x: auth.serviceAccount에 audiences 금지 — 이 토큰은 apiserver에 bearer로 제시되므로 aud가 붙으면 401이다"
    if [[ $rns == "-" || -z $rns ]]; then
      fail "9.3 CSS-k8s-default" "$x: remoteNamespace 없음 — CRD 기본값이 'default'라 생략하면 조용히 엉뚱한 ns를 읽는다"
    elif [[ $rns != "$CSS_K8S_REMOTE_NS" ]]; then
      # 생략(위)만 막으면 `remoteNamespace: default`처럼 **잘못 적은** 값은 통과한다 — 계약 표의 값과 정확히 비교한다
      fail "9.3 CSS-k8s-remote" "$x: remoteNamespace '$rns' ≠ '$CSS_K8S_REMOTE_NS'(계약 §ClusterSecretStore 표 — CA 원본이 사는 ns)"
    fi
    [[ $url != "-" && -n $url ]] \
      || fail "9.3 CSS-k8s-default" "$x: server.url 없음 — CRD 기본값이 'kubernetes.default'(스킴·포트 없음)다"
    [[ $cans != "-" && -n $cans ]] \
      || fail "9.3 CSS-k8s-default" "$x: server.caProvider.namespace 없음 — CA는 기본값이 없고 ClusterSecretStore에서는 namespace가 필수다(비우면 시스템 루트로 떨어져 x509 실패)"
  done < <(printf '%s' "$ROWS")
  finish_group "9.3 CSS-k8s" "kubernetes provider store ${nk}개(파일+렌더링): auth=serviceAccount 하나(ns $CSS_SA_NS·audiences 없음) · remoteNamespace=$CSS_K8S_REMOTE_NS · server.url·caProvider.namespace 명시" "$f3"

  # 9.4 conditions(참조 허용 ns) = 계약 §ClusterSecretStore 표
  local f4=$N_FAIL nc=0 nconds ckeys nscsv miss extra dup v w
  local -A CSS_COND=() nsseen=()
  while read -r c p; do
    [[ -n $c ]] || continue
    CSS_COND[$c]=${p//,/ }
  done <<< "$CSS_COND_TABLE"
  # vault-platform = NS_TABLE − CSS_COND_PLATFORM_EXCLUDE (계약 문면 그대로 기계 유도 — 5.2의 ALL13과 같은 방식)
  p=" $NS_TABLE "
  for v in $CSS_COND_PLATFORM_EXCLUDE; do p=${p// $v / }; done
  CSS_COND[vault-platform]=$p
  collect_rows "$YQ_CSS_COND" "9.4 CSS-conditions" all
  while IFS="$YQ_SEP" read -r i name nconds ckeys nscsv; do
    [[ -n $i ]] || continue
    # 표 밖 이름은 9.1이 이미 잡았다(기대 ns 집합이 없다)
    [[ -n ${CSS_COND[$name]:-} ]] || continue
    nc=$((nc + 1))
    x="${SRC_LABEL[$i]} ClusterSecretStore/$name"
    if [[ $nconds == 0 ]]; then
      fail "9.4 CSS-conditions-count" "$x: spec.conditions 없음 — 비우면 **모든 네임스페이스**가 이 store를 쓸 수 있다(계약 §ClusterSecretStore 표의 참조 허용 ns가 무의미해진다)"
      continue
    fi
    [[ $nconds == 1 ]] \
      || fail "9.4 CSS-conditions-count" "$x: spec.conditions 항목 ${nconds}개 — 1개여야 한다(항목은 OR로 합쳐져 범위가 넓어진다)"
    if [[ $ckeys != "namespaces" ]]; then
      fail "9.4 CSS-conditions-key" "$x: conditions 항목 키 [$ckeys] — namespaces 하나만 쓴다(namespaceSelector·namespaceRegexes는 ns가 늘거나 라벨이 붙는 순간 조용히 범위가 넓어진다)"
    fi
    miss=''; extra=''; dup=''; nsseen=()
    IFS=',' read -r -a arr <<< "$nscsv"
    for v in "${arr[@]}"; do
      [[ -n $v ]] || continue
      if [[ -n ${nsseen[$v]:-} ]]; then
        if [[ ", $dup," != *", $v,"* ]]; then dup+="${dup:+, }$v"; fi
      else
        nsseen[$v]=1
      fi
    done
    [[ -z $dup ]] || fail "9.4 CSS-conditions-set" "$x: conditions.namespaces 중복 [$dup]"
    for w in ${CSS_COND[$name]}; do
      [[ -n ${nsseen[$w]:-} ]] || miss+="${miss:+, }$w"
    done
    for v in "${arr[@]}"; do
      [[ -n $v ]] || continue
      if [[ " ${CSS_COND[$name]} " != *" $v "* && ", $extra," != *", $v,"* ]]; then extra+="${extra:+, }$v"; fi
    done
    if [[ -n $miss || -n $extra ]]; then
      fail "9.4 CSS-conditions-set" "$x: conditions.namespaces 집합 불일치 — 빠짐 [$miss] 여분 [$extra](여분만큼 그 ns가 이 store로 비밀을 읽는다)"
    fi
  done < <(printf '%s' "$ROWS")
  finish_group "9.4 CSS-conditions" "store ${nc}개(파일+렌더링) conditions = 1항목 · namespaces 집합 = 계약 표(vault-platform은 네임스페이스 표에서 ${CSS_COND_PLATFORM_EXCLUDE// /·} 제외로 유도)" "$f4"
}

# -----------------------------------------------------------------------------
# 검사 10 — Reloader scoped 모드(계약 gitops-repo.md §네임스페이스 `platform/reloader/` 항목 · §validate.yml 4 「(T046)」)
#
# 왜 원본 values가 아니라 **렌더**를 보는가: 차트 2.2.16의 기본값이 `watchGlobally: true`이고 values 스키마가 키 오타를
#   막지 않는다(`additionalProperties: false` 없음). 부모 키 `reloader:` 오타·들여쓰기 실수처럼 `watchGlobally`와
#   `namespaces`가 **함께** 빠지면 렌더는 성공한 채 전역 모드(ClusterRole + ClusterRoleBinding · `--namespaces` 없음 ·
#   `--reload-strategy` 없음)로 돌아간다. `watchGlobally` 한 키만 틀리면(`watchGlobaly`) 차트의 `fail` 가드가 렌더를
#   멈추므로 10.0이 잡는다(2026-09-22 실측 — tests/fixtures/rel-scoped/). Argo가 적용하는 것은 렌더이므로 판정도 렌더로 한다.
# 범위: `platform/reloader` 렌더 하나(경로 정확 일치). 10.2는 Deployment reloader/reloader 첫 컨테이너의 args만 보므로, 그 시야 밖에서
#   감시 범위·권한을 넓히는 경로 — 이름이 다른 두 번째 Reloader · 두 번째 컨테이너 · `command` 안의 인자(2026-09-22 독립 리뷰
#   e1–e3) · 감시 ns 안의 추가 권한·다른 주체·와일드카드 · 여분 kind(HelmChart CR 등 — 2026-09-28 검증 V-A4·V-A5) — 는
#   10.3·10.4가 렌더 전체에서 닫는다.
# 10.2가 집합이 아니라 **목록 정확 일치**인 이유(2026-09-28 검증 V-A1·V-A3·V-A9, pflag v1.0.10 + Reloader v1.4.21 플래그 정의
#   하네스로 실측): 값 없는 `--log-format` 뒤의 `--namespaces=…`는 그 플래그의 **값으로 삼켜져** 감시 목록이 비고(전역 모드),
#   `$(VAR)`는 kubelet이 펼친 뒤 `--namespaces`를 하나 더 만들 수 있으며(목록 합침), `--auto-reload-all=true` 같은 여분 플래그는
#   어노테이션 없는 워크로드까지 재시작한다. 인자를 하나씩 세던 예전 검사는 셋 다 PASS시켰다.
# 한계: 라이브 — Application `status.resources`의 ClusterRole·ClusterRoleBinding 0과 Role `reloader-role` ns 집합, Deployment 인자는
#   모노레포 하네스 `reloader-2`가 본다. kind별 개수와 Reloader 시작 로그(실제로 감시하는 ns)는 상시 라이브 가드가 없다 — VD-9 판정 ⑥에서
#   한 번 실측했다(platform/reloader/README.md §3 판정 기록 · `reloader-2`는 개수와 로그를 보지 않는다).
#   정적으로 보지 않는 것: **다른 컴포넌트 렌더**가 ServiceAccount reloader/reloader에 주는 RoleBinding·ClusterRoleBinding(검사 13.5가
#   전 렌더 교차로 본다)과 그 안의 Reloader(이미지 — 여전히 보지 않는다), `reloader-metadata-role`의 규칙 내용(와일드카드만 본다), `stakater/reloader`가 아닌
#   이름으로 다시 올린 이미지를 **같은 파드의 두 번째 컨테이너**로 넣는 경우(두 번째 Deployment로 올리면 10.3의 개수가 잡는다),
#   `reloader-role` 4장을 **똑같이** 넓힌 규칙(서로 같은지만 본다 — README §1의 20줄 대조가 잡는다), 이름이 `reloader-role`이 아닌
#   Role의 규칙 내용(와일드카드만 본다 — 개수·ns를 유지한 채 바꿔 넣는 경우 포함).
#   Argo가 적용하는 렌더를 validate가 빌드한 렌더와 갈라놓는 Application 쪽 경로 — `spec.source`의 오버라이드 키 · 다른 repoURL·
#   targetRevision · multi-source · `spec.sourceHydrator` · 최상위 `operation` · `.argocd-source*.yaml` 파일 — 는 7.4가 막는다
#   (그 밖의 경로는 7.4 「보지 않는 것」 — 전수 열거는 T047).
# -----------------------------------------------------------------------------
check_10_reloader() {
  header 10 "Reloader(platform/reloader 렌더): ClusterRole·ClusterRoleBinding 0 · args 정확 일치 · kind 개수 · Role·RoleBinding ns 집합·주체·규칙 · Reloader 이미지 컨테이너 1개"
  local f0=$N_FAIL i idx=-1 kn kfile='' label rows line sel ndep ax row v w x kv
  local nargs=0 nctl=0 nns=0 nstr=0 ajson='' ejson='' wantcsv='' noeq dups dollar cf miss='' extra='' want
  local kind have rk rns rname rpath rimg rcmd repo nimg=0 hits='' hit1='' repo1=''
  local ntot=0 wtot=0 kmis='' kact='' kexp=''
  local rref rrefk rsubj esubj rrules rwild rrns=' ' nrr=0 best=-1 j
  local -a arr=() hv=() eargs=() ks=() rrns_list=() rrules_list=() rcnt=()
  local -A kcount=() kwant=() roleset=()
  for kn in kustomization.yaml kustomization.yml Kustomization; do
    if [[ -f "$ROOT/$REL_DIR/$kn" ]]; then kfile="$ROOT/$REL_DIR/$kn"; break; fi
  done
  if [[ -z $kfile ]]; then
    if [[ $ROOT == "$REPO_ROOT" ]]; then
      fail "10.0 REL-render" "$REL_DIR/kustomization.yaml 없음 — 계약 §네임스페이스의 platform/reloader 컴포넌트가 저장소에 없다(fail-closed)"
    else
      pass "10 REL" "$REL_DIR 없음 — 부분 트리(픽스처)라 대상 없음"
    fi
    return 0
  fi
  need_tool "10 REL" yq || return 0
  need_tool "10 REL" kustomize || return 0
  if grep -Eq '^[[:space:]]*helmCharts:' "$kfile"; then need_tool "10 REL" helm || return 0; fi
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == "$REL_DIR" ]]; then idx=$i; fi
  done
  if [[ $idx -lt 0 ]]; then
    fail "10.0 REL-render" "$REL_DIR 렌더 결과 없음 — kustomize build가 실패했다(검사 1의 KUST 줄 참조 · 차트의 fail 가드 포함). 판정할 대상이 없으므로 fail-closed"
    return 0
  fi
  label=${SRC_LABEL[$idx]}

  # 10.1 클러스터 범위 RBAC 0
  if ! rows=$(src_extract "$idx" 'select(.kind == "ClusterRole" or .kind == "ClusterRoleBinding") | .kind + "/" + (.metadata.name // "-")'); then
    fail "10.0 REL-render" "$label: yq 추출 실패(ClusterRole·ClusterRoleBinding) — fail-closed"
    return 0
  fi
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    fail "10.1 REL-clusterrbac" "$label $line: scoped 모드는 ClusterRole·ClusterRoleBinding 0이어야 한다 — 전역 모드로 돌아갔다(values 키 오타·watchGlobally 누락 · 계약 §네임스페이스 platform/reloader)"
  done <<< "$rows"

  # Deployment reloader/reloader 정확히 1개 — 없으면 인자를 판정할 수 없으므로 fail-closed
  sel="select(.kind == \"Deployment\" and .metadata.name == \"$REL_DEPLOY\" and (.metadata.namespace // \"-\") == \"$REL_RELEASE_NS\")"
  # ⚠ `select(...) | "D"`처럼 **문자열 리터럴**을 내보내면 yq v4는 선택되지 않은 문서마다에도 그 리터럴을 낸다(2026-09-22 실측,
  #   v4.53.6) — 문서 수가 세어진다. 그래서 선택된 문서의 필드(`.kind`)를 낸다.
  if ! rows=$(src_extract "$idx" "$sel | .kind"); then
    fail "10.0 REL-render" "$label: yq 추출 실패(Deployment) — fail-closed"
    return 0
  fi
  ndep=0
  while IFS= read -r line; do
    if [[ -n $line ]]; then ndep=$((ndep + 1)); fi
  done <<< "$rows"
  if [[ $ndep -eq 0 ]]; then
    fail "10.0 REL-render" "$label: Deployment $REL_RELEASE_NS/$REL_DEPLOY 없음 — 인자를 판정할 대상이 없으므로 fail-closed(fullnameOverride · helmCharts[].namespace 확인)"
    return 0
  elif [[ $ndep -gt 1 ]]; then
    fail "10.0 REL-render" "$label: Deployment $REL_RELEASE_NS/$REL_DEPLOY ${ndep}개 — 정확히 1개여야 한다"
    return 0
  fi
  # 10.2 REL-args-exact — 첫 컨테이너 args == 기대 목록(원소 수·순서·값). 비교는 yq가 낸 **JSON 한 줄**(`to_json(0)` — 개행·탭 같은
  #   제어 문자도 `\n` 등으로 이스케이프된다)로 한다. 셸에서 인자를 구분자로 이어 `read`로 나누면 개행이 든 인자에서 읽기가 끝나
  #   그 뒤 인자를 놓친다(2026-09-22 독립 리뷰 e5 — 가짜 PASS 실측).
  #   yq 한 번으로 9필드를 받는다: args JSON · 인자 수 · 제어 문자 인자 수 · '=' 없는 플래그(JSON) · 두 번 이상 나온 플래그 이름(JSON)
  #   · `$(`가 든 인자(JSON) · cloudflared가 든 인자(JSON) · --namespaces 인자 수 · --reload-strategy 인자 수. 뒤의 여덟은 불일치일 때
  #   **단서**로만 쓴다(판정은 JSON 정확 일치 하나다 — 인자를 하나씩 세던 예전 검사는 값 없는 플래그의 "다음 인자 삼킴"·`$(VAR)`
  #   치환·여분 플래그를 통과시켰다: 2026-09-28 검증 V-A1·V-A3·V-A9).
  #   ⚠ 수집자 `[...]`는 선택되지 않은 문서마다 빈 결과(빈 줄 — src_extract가 지운다)를 낸다(2026-09-22 실측, v4.53.6) —
  #   그래서 결과가 "9필드 한 줄"인지 확인하고, 아니면 fail-closed다.
  mapfile -t arr < <(printf '%s\n' $REL_WATCH_NS "$REL_RELEASE_NS" | LC_ALL=C sort -u)
  wantcsv=$(IFS=,; printf '%s' "${arr[*]}")
  eargs=("--log-level=$REL_LOG_LEVEL" "--namespaces=$wantcsv" "--reload-strategy=$REL_STRATEGY")
  ejson=$(printf '"%s",' "${eargs[@]}"); ejson="[${ejson%,}]"
  ax="$sel | ((.spec.template.spec.containers // [])[0].args // []) | map(tostring)"
  # shellcheck disable=SC2016  # `$(`는 yq 문자열 리터럴이다(셸 치환이 아니다)
  if ! row=$(src_extract "$idx" "$ax"' | [ to_json(0), (length | tostring), (map(select(test("[[:cntrl:]]"))) | length | tostring), (map(select(test("^-") and (test("=") | not))) | to_json(0)), (map(select(test("^-")) | sub("(?s)=.*$"; "")) | group_by(.) | map(select(length > 1) | .[0] + " ×" + (length | tostring)) | to_json(0)), (map(select(contains("$("))) | to_json(0)), (map(select(contains("cloudflared"))) | to_json(0)), (map(select(test("^--?namespaces(=|$)"))) | length | tostring), (map(select(test("^--?reload-strategy(=|$)"))) | length | tostring) ] | join(strenv(YQ_SEP))'); then
    fail "10.0 REL-render" "$label: yq 추출 실패(args) — fail-closed"
    return 0
  fi
  if [[ $row == *$'\n'* ]] || ! IFS=$YQ_SEP read -r ajson nargs nctl noeq dups dollar cf nns nstr <<< "$row" \
     || [[ ! $nargs =~ ^[0-9]+$ || ! $nctl =~ ^[0-9]+$ || ! $nns =~ ^[0-9]+$ || ! $nstr =~ ^[0-9]+$ || $ajson != \[* ]]; then
    fail "10.0 REL-render" "$label: args 추출 결과가 9필드 한 줄이 아니다 — fail-closed"
    return 0
  fi
  x="$label Deployment/$REL_RELEASE_NS/$REL_DEPLOY"
  if [[ $nctl -gt 0 ]]; then
    fail "10.0 REL-args" "$x: 첫 컨테이너 args ${nargs}개 중 ${nctl}개에 제어 문자(개행·CR·탭 등) — 줄 단위 도구로는 값을 그대로 읽을 수 없다(fail-closed). 10.2는 이스케이프된 JSON으로 비교하므로 계속 판정한다"
  fi
  if [[ $ajson != "$ejson" ]]; then
    fail "10.2 REL-args-exact" "$x: 첫 컨테이너 args ≠ 기대 목록(원소 수·순서·값 정확 일치 — 계약 §validate.yml 4 「(T046)」) — 실제 $ajson(${nargs}개) · 기대 $ejson(${#eargs[@]}개)"
    [[ $noeq == '[]' ]] || fail "10.2 REL-args-exact" "$x: 단서 — '=' 없는 플래그 $noeq: 값을 받는 플래그(문자열·목록)는 **다음 인자를 값으로 삼킨다**(pflag) — 뒤의 --namespaces/--reload-strategy가 무력해진다(감시 목록이 비면 전역 모드 · 전략은 바이너리 기본값). bool 플래그만 예외다"
    [[ $dups == '[]' ]] || fail "10.2 REL-args-exact" "$x: 단서 — 같은 플래그 2개 이상 $dups: --namespaces는 목록이 **합쳐진다**(StringSlice — Reloader v1.4.21 util.go StringSliceVar · pflag v1.0.10은 두 번째 값부터 덧붙인다 → 감시 범위 확대) · --reload-strategy는 마지막 값이 이긴다(StringVar)"
    [[ $dollar == '[]' ]] || fail "10.2 REL-args-exact" "$x: 단서 — '\$(' 든 인자 $dollar: kubelet 환경 변수 치환 — 컨테이너 env로 펼쳐지므로 렌더만으로는 실행 시 인자를 알 수 없다(펼친 값이 --namespaces면 목록이 합쳐진다)"
    [[ $cf == '[]' ]] || fail "10.2 REL-args-exact" "$x: 단서 — cloudflared가 든 인자 $cf: 계약 위반 단서(cloudflared는 감시하지 않는다 — 터널 커넥터는 수동 1개씩 교체가 안전장치 · T045 G4)"
    [[ $nns -ne 0 ]] || fail "10.2 REL-args-exact" "$x: 단서 — --namespaces 인자 없음: 전역 모드(values 부모 키 오타의 모양 — ClusterRole과 함께 온다) 또는 KUBERNETES_NAMESPACE 단일 ns 모드"
    [[ $nstr -ne 0 ]] || fail "10.2 REL-args-exact" "$x: 단서 — --reload-strategy 인자 없음: 바이너리 기본 전략 env-vars(파드 템플릿 env를 바꾼다 — 계약은 $REL_STRATEGY)"
  fi

  # 10.3 REL-kinds — 렌더 전체의 kind별 개수 = REL_KINDS, 그 밖의 kind 0. 문서 1개 = 1행(kind · ns · name — 선택 없이 모든 문서).
  #   여분 객체는 그대로 적용된다: 감시 ns 안의 추가 Role·RoleBinding, 이름 바꾼 이미지의 두 번째 Reloader, K3s `HelmChart` CR(전역
  #   모드 차트를 따로 설치) 등은 10.2·10.4의 시야 밖이다(2026-09-28 검증 V-A4 b03·b04·c04·c10 — 넷 다 객체 수가 1 늘어난다).
  #   같은 행으로 10.4 REL-rbac-ns를 판정하고, Role 이름 집합(10.4 REL-rbac-bind)도 여기서 모은다.
  if ! rows=$(src_extract "$idx" '[ (.kind // "-"), (.metadata.namespace // "-"), (.metadata.name // "-") ] | join(strenv(YQ_SEP))'); then
    fail "10.0 REL-render" "$label: yq 추출 실패(kind) — fail-closed"
    return 0
  fi
  for kv in $REL_KINDS; do
    kwant[${kv%%:*}]=${kv#*:}; wtot=$((wtot + ${kv#*:}))
    kexp+="${kexp:+ · }${kv%%:*} ${kv#*:}"
  done
  while IFS=$YQ_SEP read -r rk rns rname; do
    [[ -n $rk ]] || continue
    kcount[$rk]=$(( ${kcount[$rk]:-0} + 1 )); ntot=$((ntot + 1))
    if [[ $rk == Role ]]; then roleset["$rns/$rname"]=1; fi
  done <<< "$rows"
  mapfile -t ks < <(printf '%s\n' "${!kcount[@]}" "${!kwant[@]}" | LC_ALL=C sort -u)
  for rk in "${ks[@]}"; do
    [[ -n $rk ]] || continue
    [[ ${kcount[$rk]:-0} == "${kwant[$rk]:-0}" ]] || kmis+="${kmis:+, }$rk ${kcount[$rk]:-0}≠${kwant[$rk]:-0}"
    [[ -z ${kcount[$rk]:-} ]] || kact+="${kact:+ · }$rk ${kcount[$rk]}"
  done
  if [[ -n $kmis ]]; then
    fail "10.3 REL-kinds" "$label: kind별 개수 불일치 [$kmis] — 실제 {$kact}(합계 $ntot) · 기대 {$kexp}(합계 $wtot) · 그 밖의 kind 0. 여분 객체는 그대로 적용된다(감시 ns 안의 추가 권한 · 이름 바꾼 두 번째 Reloader · HelmChart CR 등)"
  fi

  # 10.4 REL-rbac-ns — 렌더 전체의 Role·RoleBinding(이름 무관) ns 집합 = REL_WATCH_NS + 릴리스 ns, kind마다 정확 일치.
  #   모노레포 하네스 reloader-2가 라이브 `status.resources`에서 보는 불변식과 같다(하네스는 Role `reloader-role`의 ns를 보고, 여기는
  #   이름과 무관하게 모든 Role·RoleBinding을 본다 — 이름을 바꾼 두 번째 Role도 센다). 같은 ns의 두 번째 Role(`reloader-metadata-role`)은
  #   집합이라 한 번만 센다. ns가 없는 객체는 '-'로 세어 여분이 된다. 행은 10.3에서 뽑은 것을 그대로 쓴다.
  want="$REL_WATCH_NS $REL_RELEASE_NS"
  for kind in Role RoleBinding; do
    have=' '
    while IFS=$YQ_SEP read -r rk rns rname; do
      [[ $rk == "$kind" ]] || continue
      [[ $have == *" $rns "* ]] || have+="$rns "
    done <<< "$rows"
    miss=''; extra=''
    read -r -a hv <<< "$have"
    for w in $want; do
      [[ $have == *" $w "* ]] || miss+="${miss:+, }$w"
    done
    for v in "${hv[@]}"; do
      [[ " $want " == *" $v "* ]] || extra+="${extra:+, }$v"
    done
    if [[ -n $miss || -n $extra ]]; then
      fail "10.4 REL-rbac-ns" "$label: $kind ns 집합 불일치 — 빠짐 [$miss] 여분 [$extra](기대 = 계약 목록 ${REL_WATCH_NS// /·} + 릴리스 ns $REL_RELEASE_NS · 모노레포 하네스 reloader-2와 같은 불변식. 여분 ns에는 Reloader 권한이 생기고, 빠진 ns는 감시해도 권한이 없다)"
    fi
  done

  # 10.4 REL-rbac-bind — 모든 RoleBinding은 같은 ns에 렌더된 Role을 가리키고(roleRef.kind = Role) 주체는 정확히
  #   [ServiceAccount reloader/reloader]다. ClusterRole을 가리키면 렌더되지 않은 권한(예: cluster-admin)이 감시 ns에 붙고, 다른 주체를
  #   넣으면 그 주체가 Reloader 권한(그 ns의 Secret 전부 읽기 · Deployment patch)을 얻는다 — 둘 다 ns 집합은 그대로라 REL-rbac-ns로는
  #   보이지 않는다(2026-09-28 검증 V-A4 b03·b04). subjects는 원소마다 키를 정렬한 JSON으로 비교한다(값에 구분자를 넣어 문자열을
  #   맞추는 우회를 막는다).
  esubj="[{\"kind\":\"ServiceAccount\",\"name\":\"$REL_SA\",\"namespace\":\"$REL_RELEASE_NS\"}]"
  if ! rows=$(src_extract "$idx" 'select(.kind == "RoleBinding") | [ .kind, (.metadata.namespace // "-"), (.metadata.name // "-"), ((.roleRef // {}).kind // "-"), ((.roleRef // {}).name // "-"), ((.subjects // []) | map(to_entries | sort_by(.key) | from_entries) | to_json(0)) ] | join(strenv(YQ_SEP))'); then
    fail "10.0 REL-render" "$label: yq 추출 실패(RoleBinding) — fail-closed"
    return 0
  fi
  while IFS=$YQ_SEP read -r rk rns rname rrefk rref rsubj; do
    [[ $rk == RoleBinding ]] || continue
    x="$label RoleBinding/$rns/$rname"
    if [[ $rrefk != Role ]]; then
      fail "10.4 REL-rbac-bind" "$x: roleRef.kind '$rrefk' ≠ Role — ClusterRole을 가리키면 렌더되지 않은 권한(예: cluster-admin)이 그 ns에 붙는다"
    elif [[ -z ${roleset["$rns/$rref"]:-} ]]; then
      fail "10.4 REL-rbac-bind" "$x: roleRef Role '$rref'가 같은 ns($rns)에 렌더돼 있지 않다 — 렌더 밖 Role의 권한은 이 검사가 볼 수 없다"
    fi
    [[ $rsubj == "$esubj" ]] \
      || fail "10.4 REL-rbac-bind" "$x: subjects $rsubj ≠ $esubj — 다른 주체가 Reloader 권한(그 ns의 Secret 전부 읽기 · Deployment patch)을 얻는다"
  done <<< "$rows"

  # 10.4 REL-rbac-rules — Role `reloader-role`이 감시 ns + 릴리스 ns마다 있고 rules가 서로 같다(차트가 한 템플릿으로 찍는다 — 한 ns만
  #   다르면 patches로 그 ns만 넓힌 것이다) · 어떤 Role에도 apiGroups·resources·verbs에 `*`가 든 값이 없다(2026-09-28 검증 V-A5 b05:
  #   jt-prod Role에 `*`/`*`/`*` 규칙을 더해도 예전 검사는 PASS였다). 규칙 비교는 원소마다 키를 정렬한 JSON이다(목록 안 순서는
  #   보존한다 — 차트가 같은 순서로 찍는다). `reloader-metadata-role`의 규칙 내용은 와일드카드만 본다.
  if ! rows=$(src_extract "$idx" 'select(.kind == "Role") | [ .kind, (.metadata.namespace // "-"), (.metadata.name // "-"), ((.rules // []) | map(to_entries | sort_by(.key) | from_entries) | to_json(0)), ([ (.rules // [])[] | ((.apiGroups // []) + (.resources // []) + (.verbs // []))[] | tostring | select(contains("*")) ] | unique | to_json(0)) ] | join(strenv(YQ_SEP))'); then
    fail "10.0 REL-render" "$label: yq 추출 실패(Role rules) — fail-closed"
    return 0
  fi
  while IFS=$YQ_SEP read -r rk rns rname rrules rwild; do
    [[ $rk == Role ]] || continue
    x="$label Role/$rns/$rname"
    [[ $rwild == '[]' ]] \
      || fail "10.4 REL-rbac-rules" "$x: apiGroups·resources·verbs에 와일드카드 $rwild — Role은 리소스·동사를 이름으로 나열한다(차트 2.2.16 기본 규칙에는 '*'가 없다)"
    [[ $rname == "$REL_ROLE" ]] || continue
    [[ $rrns == *" $rns "* ]] || rrns+="$rns "
    rrns_list+=("$rns"); rrules_list+=("$rrules")
  done <<< "$rows"
  # 기준 = 가장 많은 `reloader-role`이 가진 규칙(동률이면 릴리스 ns의 것). 렌더 순서의 첫 Role을 기준으로 삼으면 여분 ns(예: cloudflared)가
  #   먼저 나올 때 정상인 넷이 전부 "다르다"로 보고된다 — 다른 장만 짚어야 원인이 보인다. 장 수가 작아(ns 수) 쌍마다 비교한다.
  nrr=${#rrules_list[@]}
  for ((i = 0; i < nrr; i++)); do
    rcnt[i]=0
    for ((j = 0; j < nrr; j++)); do
      if [[ ${rrules_list[j]} == "${rrules_list[i]}" ]]; then rcnt[i]=$((rcnt[i] + 1)); fi
    done
  done
  best=-1
  for ((i = 0; i < nrr; i++)); do
    if (( best < 0 )) || (( rcnt[i] > rcnt[best] )); then
      best=$i
    elif (( rcnt[i] == rcnt[best] )) && [[ ${rrns_list[i]} == "$REL_RELEASE_NS" ]]; then
      best=$i
    fi
  done
  for ((i = 0; i < nrr; i++)); do
    if [[ ${rrules_list[i]} != "${rrules_list[best]}" ]]; then
      fail "10.4 REL-rbac-rules" "$label Role/${rrns_list[i]}/$REL_ROLE: rules ≠ 다수 규칙(${rcnt[best]}/${nrr}장 — 예: Role/${rrns_list[best]}/$REL_ROLE) — 감시 ns마다 같은 규칙이어야 한다(한 ns만 넓히거나 좁힌 권한) — 이 Role ${rrules_list[i]} · 다수 ${rrules_list[best]}"
    fi
  done
  miss=''
  for w in $want; do
    [[ $rrns == *" $w "* ]] || miss+="${miss:+, }$w"
  done
  [[ -z $miss ]] \
    || fail "10.4 REL-rbac-rules" "$label: Role $REL_ROLE 없는 ns [$miss] — 감시 ns·릴리스 ns마다 있어야 규칙 대조가 성립한다(이름을 바꾼 Role은 대조 밖이다)"

  # 10.4 REL-image — 렌더 전체에서 이미지 저장소가 `…/stakater/reloader`인 컨테이너가 정확히 1개이고, 그것이 Deployment
  #   reloader/reloader의 containers[0](10.2가 보는 자리)이며, 저장소 = REL_IMAGE_REPO, `command`가 없다.
  #   닫는 가짜 PASS(2026-09-22 독립 리뷰 실측): 이름이 다른 두 번째 Reloader Deployment(e1) · 같은 파드의 두 번째 컨테이너(e3)
  #   · `command` 안의 `--namespaces=`(e2 — args는 command 뒤에 붙으므로 pflag가 두 목록을 합친다).
  #   대상 = 렌더의 모든 `image` 키(containers·initContainers 등 — 위치를 경로로 보고한다). 저장소는 digest(`@…`)와 마지막 경로
  #   조각의 태그(`:…`)를 뗀 값이다(레지스트리 포트 `:5000`은 남는다).
  # shellcheck disable=SC2016  # $k·$ns·$n 은 yq 변수다
  if ! rows=$(src_extract "$idx" '(.kind // "-") as $k | (.metadata.namespace // "-") as $ns | (.metadata.name // "-") as $n | .. | select(tag == "!!map") | select(has("image")) | [ $k, $ns, $n, (path | join(".")), (.image | tostring), (has("command") | tostring) ] | join(strenv(YQ_SEP))'); then
    fail "10.0 REL-render" "$label: yq 추출 실패(image) — fail-closed"
    return 0
  fi
  while IFS=$YQ_SEP read -r kind rns rname rpath rimg rcmd; do
    [[ -n $kind ]] || continue
    repo=${rimg%%@*}
    if [[ ${repo##*/} == *:* ]]; then repo=${repo%:*}; fi
    [[ $repo =~ $REL_IMAGE_ANY_RE ]] || continue
    nimg=$((nimg + 1))
    hits+="${hits:+, }$kind/$rns/$rname $rpath"
    hit1="$kind/$rns/$rname $rpath"; repo1=$repo
    if [[ $rcmd == true ]]; then
      fail "10.4 REL-image" "$label $kind/$rns/$rname $rpath: command 있음 — Reloader 컨테이너는 command를 두지 않는다(args는 command 뒤에 붙으므로 command 안의 --namespaces=는 10.2가 보지 않은 채 pflag가 목록을 합친다 · 감시 범위 확대)"
    fi
  done <<< "$rows"
  if [[ $nimg -ne 1 ]]; then
    fail "10.4 REL-image" "$label: Reloader 이미지(…/stakater/reloader) 컨테이너 ${nimg}개 [$hits] — 렌더 전체에서 정확히 1개(Deployment/$REL_RELEASE_NS/$REL_DEPLOY spec.template.spec.containers.0)여야 한다(10.2는 그 컨테이너의 args만 본다 — 다른 Reloader는 다른 ns를 감시할 수 있다)"
  else
    if [[ $hit1 != "Deployment/$REL_RELEASE_NS/$REL_DEPLOY spec.template.spec.containers.0" ]]; then
      fail "10.4 REL-image" "$label: Reloader 이미지 컨테이너가 '$hit1'에 있다 — Deployment/$REL_RELEASE_NS/$REL_DEPLOY spec.template.spec.containers.0이어야 한다(10.2가 보는 자리 — 그 자리의 미끼 컨테이너가 기대 args를 가져도 실제 Reloader는 다른 인자로 돈다)"
    fi
    if [[ $repo1 != "$REL_IMAGE_REPO" ]]; then
      fail "10.4 REL-image" "$label $hit1: 이미지 저장소 '$repo1' ≠ $REL_IMAGE_REPO(차트 2.2.16 기본 image.repository)"
    fi
  fi

  finish_group "10 REL" "$label: ClusterRole·ClusterRoleBinding 0 · Deployment $REL_RELEASE_NS/$REL_DEPLOY args = $ejson · kind {$kexp}(합계 $wtot) · Role·RoleBinding ns 집합 = {${want// /,}} · RoleBinding → 같은 ns의 Role · 주체 = ServiceAccount $REL_RELEASE_NS/$REL_SA · $REL_ROLE 규칙 동일·와일드카드 없음 · Reloader 이미지 컨테이너 1개(containers.0 · command 없음)" "$f0"
}

# -----------------------------------------------------------------------------
# 검사 11 — 형식별 정책(계약 §validate.yml 4 「(T047) 형식별 정책」 — Argo가 읽을 수 있는 형식마다 "검사한다" 또는 "금지한다")
#
# 계약 표의 행 ↔ 막는 곳: 목록 객체(--root 트리의 모든 YAML) → 11.1 · ApplicationSet(파일 + 렌더) → 11.2 · directory source 경로의
#   *.json·*.jsonnet·*.libsonnet과 하위 디렉터리 → 11.3 · directory source 경로 YAML의 kind(Application만) → 11.4 · 심볼릭 링크(트리 어디든) → 11.5
#   (directory source 경로 바로 아래의 링크는 11.3도 건다 — 코드가 달라 두 줄이 나온다). 나머지 행(*.yaml 최상위
#   문서 · 렌더의 Application · kustomization이 가리키는 *.json)은 기존 검사(7.1 · 2 · 7.4 · 렌더 기반 검사)가 본다.
# directory source 경로 = Application(파일 + 렌더 — 7.4와 같은 집합)의 source path 중 kustomization 파일(kust_file_in의 이름 3개)이 **없는**
#   디렉터리. Argo는 그 경로를 렌더 없이 디렉터리째 읽는다(argo-cd v3.5.2 reposerver/repository/repository.go findManifests —
#   `^.*\.(yaml|yml|json|jsonnet)$` · 저장소 안을 가리키는 심볼릭 링크는 따라간다 · directory.recurse가 없으면 하위 디렉터리를 읽지 않는다).
#   그래서 11.3은 파일 열거(YAML_FILES — tests/·charts/ 제외 · 일반 파일만)가 아니라 그 디렉터리의 목록을 직접 본다. 그 목록의 **심볼릭 링크는
#   금지**다(계약 형식별 정책 「심볼릭 링크」 행 중 이 경로 — 2026-09-30 G4 리뷰 A2): 파일 열거는 링크를 세지 않는데 Argo는 링크를
#   따라 읽으므로, 링크된 Application은 kind 판정(11.4)만 받고 2 · 7.1 · 7.4의 판정을 지나 적용된다. 11.4는 일반 파일만 본다(링크를 따라가지 않는다).
# 11.x의 문서 판정은 앵커·별칭·병합 키를 explode(.)로 푼 문서로 한다(YQ_DOCS · 「앵커·별칭·병합 키」 주석). 풀지 못하는 문서는 11.0 FMT-alias가 건다.
# 11.1 보강 — 계약 문면(`kind: List` · `<Kind>List` + items)보다 넓다(2026-09-29 소스 판독 · kustomize 실측): Argo는 kind와 무관하게
#   최상위 items가 목록이면 그 원소를 풀어 적용하고 감싼 문서는 버린다(repository.go GenerateManifests `case obj.IsList():` —
#   apimachinery v0.36.1 Unstructured.IsList는 items가 []interface{}인지만 본다. directory source와 kustomize 렌더에 똑같이 걸린다).
#   kustomize 5.8.1은 `<Kind>List`만 풀고 그 밖의 kind는 items를 그대로 내보낸다 — `kind: ConfigMap` + `items: [Role]`은 렌더에서 ConfigMap으로
#   보이는데 Argo는 Role을 적용한다. 그래서 11.1은 kind와 무관한 최상위 items 목록을 파일과 렌더 양쪽에서 금지하고(계약의 <Kind>List + items를
#   포함), 11.4는 directory source 경로의 Application에 items 목록이 있어도 FAIL한다.
# 보지 않는 것은 tests/README.md 「검사 11이 보지 않는 것」.
# -----------------------------------------------------------------------------
DOC_ROWS=''; DOC_ROWS_DONE=0
collect_doc_rows() { # 검사 11 · 12.3 공용: 모든 소스(파일 + 렌더)의 문서 1개 = 1행(YQ_DOCS — "idx<US>행") — 한 번만 모은다.
  #   yq 실패(문서를 explode(.)로 풀지 못함 · YAML로 읽지 못함)는 11.0 FAIL(fail-closed — 목록 객체인지 판정할 수 없다). 11.1의 그룹 구간 안에서
  #   부르므로 11.1 PASS 줄도 나오지 않는다
  local i rows line
  if [[ $DOC_ROWS_DONE == 0 ]]; then
    DOC_ROWS=''
    for ((i = 0; i < SRC_N; i++)); do
      if ! rows=$(src_extract "$i" "$YQ_DOCS"); then
        fail "11.0 FMT-alias" "${SRC_LABEL[$i]}: yq로 문서를 풀어 읽지 못했다(explode — 맵이 아닌 값을 가리키는 병합 키 등 · 또는 YAML로 읽히지 않는다) — 목록 객체인지 · kind가 무엇인지 판정할 수 없다(fail-closed)"
        continue
      fi
      [[ -n $rows ]] || continue
      while IFS= read -r line; do
        DOC_ROWS+="${i}${YQ_SEP}${line}"$'\n'
      done < <(printf '%s\n' "$rows")
    done
    DOC_ROWS_DONE=1
  fi
}
check_11_formats() {
  header 11 "형식별 정책 — 목록 객체 · ApplicationSet · directory source 경로(심볼릭 링크 · .json·.jsonnet·.libsonnet · 하위 디렉터리 · Application만)"
  # 11.5(심볼릭 링크)는 yq가 필요 없다 — yq가 없어도 돈다
  need_tool "11 FMT" yq || { check_11_symlinks; return 0; }
  local i idx nk tg hk kd av ik nm why x nf=0 nr=0 nd=0
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == file ]]; then nf=$((nf + 1)); else nr=$((nr + 1)); fi
  done

  # 11.1 목록 객체 — 파일 + 렌더. kind: List는 items가 없어도, 그 밖의 kind는 최상위 items가 목록(시퀀스)이면 FAIL
  local f1=$N_FAIL
  collect_doc_rows
  while IFS="$YQ_SEP" read -r i idx nk tg hk kd av ik nm; do
    [[ -n $i && $nk == map ]] || continue
    nd=$((nd + 1))
    if [[ $ik == alias ]]; then
      fail "11.0 FMT-alias" "${SRC_LABEL[$i]} 문서 #$idx kind '$kd': 최상위 items가 풀리지 않은 별칭으로 남았다 — 목록 객체인지 판정할 수 없다(fail-closed · Argo의 디코더는 별칭을 풀어 읽는다)"
      continue
    fi
    why=''
    if [[ $kd == List ]]; then why='kind: List — items 유무와 무관'
    elif [[ $ik == seq && $kd == *List ]]; then why='<Kind>List + 최상위 items 목록'
    elif [[ $ik == seq ]]; then why='최상위 items 목록 — Argo는 kind와 무관하게 풀어 원소를 적용한다(IsList · 보강)'
    fi
    [[ -z $why ]] || fail "11.1 FMT-list" "${SRC_LABEL[$i]} 문서 #$idx kind '$kd': 목록 객체 금지($why) — 파일 단위 검사는 최상위 문서의 kind만 보는데 Argo(directory source · 렌더)와 kustomize는 목록을 풀어 그 안의 Application·RBAC을 적용한다"
  done < <(printf '%s' "$DOC_ROWS")
  finish_group "11.1 FMT-list" "목록 객체(kind: List · 최상위 items 목록) 없음 — 문서 ${nd}개(YAML 파일 ${nf}개 · 렌더 ${nr}개)" "$f1"

  # 11.2 ApplicationSet — 같은 행(파일 + 렌더). kind만 같고 API 그룹이 다른 객체는 Argo가 만들지 않는다
  local f2=$N_FAIL
  while IFS="$YQ_SEP" read -r i idx nk tg hk kd av ik nm; do
    [[ -n $i && $nk == map && $kd == ApplicationSet && $av =~ $RE_ARGO_API ]] || continue
    fail "11.2 FMT-appset" "${SRC_LABEL[$i]} 문서 #$idx ApplicationSet/$nm(apiVersion '$av'): ApplicationSet 금지 — template이 만드는 Application은 Git에 없어 검사할 수 없다(쓰게 되면 계약을 먼저 고친다)"
  done < <(printf '%s' "$DOC_ROWS")
  finish_group "11.2 FMT-appset" "ApplicationSet(argoproj.io/…) 없음 — 문서 ${nd}개(YAML 파일 ${nf}개 · 렌더 ${nr}개)" "$f2"

  # 11.3 directory source 경로 — Application(파일 + 렌더 — 7.4와 같은 집합)의 source path(spec.source.path · spec.sources[].path)를
  #   ROOT 기준으로 정규화해 고유 경로마다 판정한다: 트리에 없음(부분 트리 — 건너뜀) · kustomization 있음(렌더 쪽 검사의 몫) · 그 밖 = directory source
  local f3=$N_FAIL app ap np d e base ep nkz=0 nmiss=0 nds=0 dslist=''
  local -A pseen=()
  local -a ds=() ents=()
  collect_rows "$YQ_APP_PATHS" "11.3 FMT-dirsource" all
  while IFS="$YQ_SEP" read -r i app ap; do
    [[ -n $i ]] || continue
    x="${SRC_LABEL[$i]} Application/$app"
    if [[ $ap == /* ]]; then
      fail "11.3 FMT-dirsource" "$x: spec.source.path '$ap' — 절대 경로 금지(directory source 여부를 판정할 수 없다 · fail-closed)"
      continue
    fi
    # 끝에 조각 하나(`_`)를 붙여 정규화한다 — norm_rel은 ROOT 자신과 저장소 밖을 둘 다 빈 문자열로 돌려주므로 둘을 가르기 위해서다
    np=$(norm_rel "" "$ap/_")
    if [[ -z $np ]]; then
      fail "11.3 FMT-dirsource" "$x: spec.source.path '$ap' — 저장소 밖으로 나가는 경로(판정할 수 없다 · fail-closed)"
      continue
    fi
    np=${np%_}; np=${np%/}; [[ -n $np ]] || np='.'
    [[ -z ${pseen[$np]:-} ]] || continue
    pseen[$np]=1
    d=$ROOT; [[ $np == . ]] || d="$ROOT/$np"
    if [[ ! -d $d ]]; then nmiss=$((nmiss + 1)); continue; fi
    if kust_file_in "$d" >/dev/null; then nkz=$((nkz + 1)); continue; fi
    ds+=("$np")
  done < <(printf '%s' "$ROWS")
  if [[ ${#ds[@]} -gt 0 ]]; then mapfile -t ds < <(printf '%s\n' "${ds[@]}" | LC_ALL=C sort); fi
  nds=${#ds[@]}
  for np in "${ds[@]}"; do
    dslist+="${dslist:+ · }$np"
    d=$ROOT; [[ $np == . ]] || d="$ROOT/$np"
    mapfile -d '' -t ents < <(find "$d" -mindepth 1 -maxdepth 1 -print0 | LC_ALL=C sort -z)
    for e in "${ents[@]}"; do
      base=${e##*/}; ep=$base; [[ $np == . ]] || ep="$np/$base"
      # 심볼릭 링크 — 대상의 종류(파일 · 디렉터리 · 없음)와 이름(확장자)을 보기 전에 건다(링크는 하위 디렉터리로도 · .json으로도 따로 찍지 않는다)
      if [[ -L $e ]]; then
        fail "11.3 FMT-dirsource" "$ep: directory source 경로 $np의 심볼릭 링크 금지 — 파일 열거(find -type f)는 링크를 세지 않는데 Argo는 저장소 안을 가리키는 링크를 따라 읽는다(링크된 Application은 kind 판정만 받고 2 · 7.1 · 7.4의 판정 — SSA · 이름↔경로 · spec.source — 을 지나 적용된다. 파일 · 디렉터리 · 대상 없는 링크 모두)"
        continue
      fi
      if [[ -d $e ]]; then
        fail "11.3 FMT-dirsource" "$ep/: directory source 경로 $np의 하위 디렉터리 금지 — directory.recurse는 7.4가 금지하므로 그 아래 파일은 적용되지 않는 죽은 선언이다(파일은 경로 바로 아래에만)"
        continue
      fi
      case $base in
        *.json|*.jsonnet|*.libsonnet)
          fail "11.3 FMT-dirsource" "$ep: directory source 경로 $np(kustomization 없음 — Argo가 디렉터리째 읽는다)에 .${base##*.} 파일 금지 — 파일 열거는 *.yaml·*.yml뿐인데 Argo directory source는 .json·.jsonnet을 읽는다(.libsonnet은 .jsonnet이 import한다)" ;;
      esac
    done
  done
  finish_group "11.3 FMT-dirsource" "directory source 경로 ${nds}개(${dslist:-없음}) — .json·.jsonnet·.libsonnet 파일·하위 디렉터리 없음 · Application source.path $((nds + nkz + nmiss))개 = directory source ${nds} · kustomization ${nkz} · 트리에 없음 ${nmiss}" "$f3"

  # 11.4 directory source 경로 바로 아래 *.yaml·*.yml **일반 파일**의 모든 문서 = Application(argoproj.io/…). 빈 문서는 건너뛴다.
  #   심볼릭 링크는 따라가지 않는다(find -type f — 기본 -P는 링크 자신의 종류를 본다). 링크는 11.3이 금지한다 — 따라가서 "Application이다"라고 세면
  #   2 · 7.1 · 7.4가 보지 않은 문서를 받아들이는 셈이다(2026-09-30 G4 리뷰 A2)
  local f4=$N_FAIL nyf=0 nad=0 nempty=0 rows
  for np in "${ds[@]}"; do
    d=$ROOT; [[ $np == . ]] || d="$ROOT/$np"
    mapfile -d '' -t ents < <(find "$d" -mindepth 1 -maxdepth 1 -type f \( -name '*.yaml' -o -name '*.yml' \) -print0 | LC_ALL=C sort -z)
    for e in "${ents[@]}"; do
      base=${e##*/}; ep=$base; [[ $np == . ]] || ep="$np/$base"
      nyf=$((nyf + 1))
      if ! rows=$(yq -N "$YQ_DOCS" "$e" | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
        fail "11.4 FMT-dirsource-kind" "$ep: yq로 읽지 못했다(fail-closed)"
        continue
      fi
      while IFS="$YQ_SEP" read -r idx nk tg hk kd av ik nm; do
        [[ -n $idx ]] || continue
        if [[ $nk == scalar && $tg == '!!null' ]]; then nempty=$((nempty + 1)); continue; fi
        if [[ $nk != map ]]; then
          fail "11.4 FMT-dirsource-kind" "$ep 문서 #$idx: 맵이 아닌 문서($nk) — kind 없음(fail-closed)"
        elif [[ $hk != true || $kd == - || -z $kd ]]; then
          fail "11.4 FMT-dirsource-kind" "$ep 문서 #$idx: kind 없음 — directory source 경로에는 Application(argoproj.io/…)만 둔다(fail-closed)"
        elif [[ $kd != Application || ! $av =~ $RE_ARGO_API ]]; then
          fail "11.4 FMT-dirsource-kind" "$ep 문서 #$idx kind '$kd'(apiVersion '$av'): directory source 경로에는 Application(argoproj.io/…)만 — Argo가 렌더 없이 그대로 적용하는 이 파일들은 렌더를 보는 검사(10 · 13 등)의 시야 밖이다"
        elif [[ $ik == seq ]]; then
          fail "11.4 FMT-dirsource-kind" "$ep 문서 #$idx Application/$nm: 최상위 items 목록 금지(보강) — Argo는 items 목록을 풀어 그 원소를 적용하고 이 Application은 버린다"
        elif [[ $ik == alias ]]; then
          fail "11.4 FMT-dirsource-kind" "$ep 문서 #$idx Application/$nm: 최상위 items가 풀리지 않은 별칭으로 남았다 — 목록 객체인지 판정할 수 없다(fail-closed)"
        else
          nad=$((nad + 1))
        fi
      done <<< "$rows"
    done
  done
  finish_group "11.4 FMT-dirsource-kind" "directory source 경로 ${nds}개의 YAML 파일 ${nyf}개 · 문서 ${nad}개 모두 Application(argoproj.io/…) · 빈 문서 ${nempty}개 건너뜀" "$f4"

  check_11_symlinks
}

# 11.5 심볼릭 링크 — --root 트리 어디든(계약 형식별 정책 「심볼릭 링크」 행 — .git/ 제외 · 파일 · 디렉터리 · 깨진 링크 · 루트의 tests/도 본다).
#   파일 열거(find -type f)와 kustomization 열거는 링크를 세지 않는데 Argo와 kustomize는 저장소 안 링크를 따라 읽는다 — 컴포넌트 디렉터리 자체가
#   링크(platform/<comp> → 다른 곳)면 그 렌더는 모든 검사의 시야 밖이다(2026-09-30 실측 — cluster-admin 바인딩이 든 링크된 컴포넌트가 exit 0).
#   ① 작업 트리: find(기본 -P — 링크 자신의 종류를 본다 · 링크된 디렉터리 안으로 내려가지 않는다)가 찾은 링크마다 FAIL(대상 문자열 · 대상 없음 표시).
#      find·sort의 종료 코드는 프로세스 치환을 넘어오지 않으므로 목록 끝의 원소로 받는다(치환 안은 set +e — 물려받은 errexit가 그 원소를 찍기 전에
#      끝내지 않게). 트리를 다 훑지 못했으면 FAIL(fail-closed)
#   ② git 인덱스: Windows 체크아웃(core.symlinks=false)은 링크를 일반 파일로 풀어 ①이 보지 못한다. --root가 git 작업 트리 안이면 그 아래 인덱스 항목
#      (git ls-files -s — 경로는 --root 기준)의 모드 120000마다 FAIL. git이 없거나 작업 트리가 아니거나 읽지 못하면 그 사실을 한 줄로 적고 ①로만
#      판정한다(fail-open이 아니다 — ①은 항상 돈다). Linux 체크아웃의 커밋된 링크는 ①과 ②가 둘 다 찍는다(사유가 다르다)
#   yq가 필요 없다(검사 11의 yq 확인이 실패해도 check_11_formats가 부른다). 11.3의 directory source 경로 링크 판정은 그대로다(같은 링크가 11.3 · 11.5로
#   두 번 찍힌다). 경로 · 대상 문자열의 제어 문자는 '?'로 바꿔 찍는다(이름의 개행이 출력 줄을 나누지 않게).
check_11_symlinks() {
  local f5=$N_FAIL e p t gone rc='' idxnote='' lsf line nent=0 nidx=0
  local -a ents=()
  mapfile -d '' -t ents < <(set +e; find "$ROOT" -mindepth 1 -path "$ROOT/.git" -prune -o -printf '%y %P\0' | LC_ALL=C sort -z
    printf 'find-sort-rc=%s,%s\0' "${PIPESTATUS[0]}" "${PIPESTATUS[1]}")
  if [[ ${#ents[@]} -gt 0 ]]; then rc=${ents[-1]}; unset 'ents[-1]'; fi
  if [[ $rc != find-sort-rc=0,0 ]]; then
    fail "11.5 FMT-symlink" "--root 트리를 다 훑지 못했다(${rc:-종료 코드를 받지 못함}) — 링크가 없다고 판정할 수 없다(fail-closed)"
  fi
  for e in "${ents[@]}"; do
    nent=$((nent + 1))
    [[ ${e:0:1} == l ]] || continue
    p=${e:2}
    t=$(readlink -- "$ROOT/$p" 2>/dev/null) || t='(읽지 못함)'
    gone=''; [[ -e "$ROOT/$p" ]] || gone=' · 대상 없음'
    fail "11.5 FMT-symlink" "${p//[[:cntrl:]]/?}: 심볼릭 링크 금지(→ '${t//[[:cntrl:]]/?}'$gone) — 파일 열거(find -type f)와 kustomization 열거는 링크를 세지 않는데 Argo와 kustomize는 저장소 안 링크를 따라 읽는다(컴포넌트 디렉터리가 링크면 그 렌더는 모든 검사의 시야 밖이다 — 파일 · 디렉터리 · 대상 없는 링크 모두)"
  done

  # ② 경로는 core.quotePath=false로 받는다(비 ASCII를 8진 이스케이프로 바꾸지 않는다 — 제어 문자 · 따옴표가 든 경로는 여전히 C 형식 한 줄이다)
  if ! command -v git >/dev/null 2>&1; then
    idxnote='git 없음'
  elif [[ $(git -C "$ROOT" rev-parse --is-inside-work-tree 2>/dev/null | tr -d '\r') != true ]]; then
    idxnote='git 작업 트리가 아니다'
  elif ! lsf=$(git -C "$ROOT" -c core.quotePath=false ls-files -s -- . 2>/dev/null | tr -d '\r'); then
    idxnote='git ls-files 실패'
  else
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      nidx=$((nidx + 1))
      [[ ${line%% *} == 120000 ]] || continue
      p=${line#*$'\t'}
      fail "11.5 FMT-symlink" "${p//[[:cntrl:]]/?}: git 인덱스의 모드 120000(심볼릭 링크) 금지 — Windows 체크아웃(core.symlinks=false)은 링크를 일반 파일로 풀어 작업 트리 판정(find -type l)이 보지 못한다(Argo의 체크아웃에서는 링크다)"
    done <<< "$lsf"
  fi
  if [[ -n $idxnote ]]; then
    printf '  11.5 git 인덱스를 보지 않았다(%s) — 작업 트리의 링크(find -type l)만으로 판정한다(core.symlinks=false 체크아웃이 일반 파일로 푼 링크는 이 실행에서 보이지 않는다)\n' "$idxnote"
    finish_group "11.5 FMT-symlink" "심볼릭 링크 0개 — 작업 트리 항목 ${nent}개(.git 제외) · git 인덱스는 보지 않았다($idxnote — 작업 트리만으로 판정)" "$f5"
  else
    finish_group "11.5 FMT-symlink" "심볼릭 링크 0개 — 작업 트리 항목 ${nent}개(.git 제외) · git 인덱스 항목 ${nidx}개(모드 120000 0개)" "$f5"
  fi
}

# -----------------------------------------------------------------------------
# 검사 12 — 차트 출처(계약 §validate.yml 4 「(T047) 차트 저장소 허용 목록」·「charts/라는 이름의 디렉터리는 helm 인플레이트 캐시 전용이다」·
#   「helmCharts를 쓰는 kustomization이 하나라도 있으면 … --enable-helm」)
# 12.1–12.3의 판정은 helm_src_scan(검사 1 전)이 했다 — 여기서는 검사 번호 순서대로 찍는다. 12.4는 bootstrap/argocd **렌더**를, 12.5는
#   디렉터리 이름을 본다(12.5는 인플레이트 캐시가 생기기 전후 결과가 같다 — 캐시 자리는 허용이고 그 안은 보지 않는다).
# -----------------------------------------------------------------------------
check_12_helm() {
  header 12 "차트 출처 — helmCharts (이름, 저장소) = 허용 목록 · version · 레거시 생성기 금지 · argocd-cm --enable-helm · charts 디렉터리 = 인플레이트 캐시 자리"
  need_tool "12 HELM" yq || return 0
  local m i idx nk tg hk kd av ik nm nfile=0

  local f1=$N_FAIL
  for m in "${HELM_F1[@]}"; do fail "12.1 HELM-repo" "$m"; done
  finish_group "12.1 HELM-repo" "helmCharts 항목 ${HELM_NENT}개 모두 허용 목록의 (이름, 저장소) 쌍 — kustomization ${HELM_NKUST}개 판정(열거 밖 base ${HELM_NEXTRA}개 포함)${HELM_USE:+ · 사용: $HELM_USE}" "$f1"

  local f2=$N_FAIL
  for m in "${HELM_F2[@]}"; do fail "12.2 HELM-version" "$m"; done
  finish_group "12.2 HELM-version" "helmCharts 항목 ${HELM_NENT}개 모두 version 있음" "$f2"

  # 12.3 — kustomization 쪽(최상위 키 · generators·transformers 참조)은 사전 판정, 파일 열거의 YAML 문서 kind는 여기서(검사 11과 같은 행)
  local f3=$N_FAIL
  for m in "${HELM_F3[@]}"; do fail "12.3 HELM-legacy" "$m"; done
  collect_doc_rows
  while IFS="$YQ_SEP" read -r i idx nk tg hk kd av ik nm; do
    [[ -n $i && ${SRC_KIND[$i]} == file && $nk == map && $kd == HelmChartInflationGenerator ]] || continue
    fail "12.3 HELM-legacy" "${SRC_LABEL[$i]} 문서 #$idx kind 'HelmChartInflationGenerator': 레거시 생성기 설정 금지 — generators:로 부르면 helmCharts 허용 목록 밖에서 차트를 받는다"
  done < <(printf '%s' "$DOC_ROWS")
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == file ]]; then nfile=$((nfile + 1)); fi
  done
  finish_group "12.3 HELM-legacy" "kustomization ${HELM_NKUST}개에 helmGlobals·helmChartInflationGenerator·레거시 생성기 참조 없음 · YAML 파일 ${nfile}개에 kind: HelmChartInflationGenerator 없음" "$f3"

  # 12.4 — helmCharts를 쓰는 kustomization이 있으면 Argo repo-server의 kustomize 빌드 옵션에 --enable-helm(없으면 그 컴포넌트를 렌더하지 못한다).
  #   값은 kustomize build의 인자가 되고 pflag가 읽는다(불리언 플래그): `--enable-helm`은 참, `--enable-helm=<값>`은 strconv.ParseBool(HELM_BOOL_*)로
  #   읽으며 같은 플래그가 여럿이면 차례로 덮어써 마지막 값이 이긴다. 참·거짓 낱말이 아닌 값은 그 자리에서 오류다(kustomize build 실패 — 뒤의 낱말은
  #   소용이 없다). 2026-09-30 G4 리뷰 B1: `--enable-helm=true`를 낱말로 보지 않던 판정은 동작하는 설정을 FAIL시켰다
  local f4=$N_FAIL ai=-1 label rows cnt hkey='' json='' words='' verdict='' vword='' w wv v x
  local -a warr=()
  if [[ $HELM_NUSER -eq 0 ]]; then
    pass "12.4 HELM-argocd" "helmCharts를 쓰는 kustomization 0개 — 대상 없음"
  elif ! kust_file_in "$ROOT/$HELM_ARGOCD_DIR" >/dev/null; then
    if [[ $ROOT == "$REPO_ROOT" ]]; then
      fail "12.4 HELM-argocd" "$HELM_ARGOCD_DIR/kustomization.yaml 없음 — helmCharts를 쓰는 kustomization ${HELM_NUSER}개가 있는데 Argo CD 설정(argocd-cm)을 판정할 수 없다(fail-closed)"
    else
      pass "12.4 HELM-argocd" "$HELM_ARGOCD_DIR 없음 — 부분 트리(픽스처)라 대상 없음(helmCharts를 쓰는 kustomization ${HELM_NUSER}개)"
    fi
  elif need_tool "12.4 HELM-argocd" kustomize; then
    for ((i = 0; i < SRC_N; i++)); do
      if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == "$HELM_ARGOCD_DIR" ]]; then ai=$i; fi
    done
    if [[ $ai -lt 0 ]]; then
      fail "12.4 HELM-argocd" "$HELM_ARGOCD_DIR 렌더 결과 없음 — kustomize build가 실패했거나 건너뛰었다(검사 1 참조) · 판정할 대상이 없으므로 fail-closed"
    else
      label=${SRC_LABEL[$ai]}
      x="$label ConfigMap/$HELM_ARGOCD_CM_NS/$HELM_ARGOCD_CM"
      if ! rows=$(src_extract "$ai" "$YQ_ARGOCD_CM"); then
        fail "12.4 HELM-argocd" "$label: yq 추출 실패($HELM_ARGOCD_CM) — fail-closed"
      else
        cnt=0
        while IFS= read -r m; do
          if [[ -n $m ]]; then cnt=$((cnt + 1)); fi
        done <<< "$rows"
        IFS="$YQ_SEP" read -r hkey json words <<< "$rows" || true
        if [[ $cnt -ne 1 ]]; then
          fail "12.4 HELM-argocd" "$label: ConfigMap $HELM_ARGOCD_CM_NS/$HELM_ARGOCD_CM ${cnt}개 — 정확히 1개여야 판정할 수 있다(fail-closed · helmCharts를 쓰는 kustomization ${HELM_NUSER}개)"
        elif [[ $hkey == 0 ]]; then
          fail "12.4 HELM-argocd" "$x: data.\"$HELM_ARGOCD_KEY\" 없음 — helmCharts를 쓰는 kustomization ${HELM_NUSER}개가 있는데 Argo repo-server는 $HELM_ARGOCD_FLAG 없이 빌드한다(그 Application은 렌더 실패로 굳는다)"
        elif [[ $hkey != 1 ]]; then
          fail "12.4 HELM-argocd" "$x: data.\"$HELM_ARGOCD_KEY\" 키 ${hkey}개 — 판정할 수 없다(fail-closed)"
        elif [[ -z $words ]]; then
          fail "12.4 HELM-argocd" "$x: data.\"$HELM_ARGOCD_KEY\" $json에 $HELM_ARGOCD_FLAG 낱말 없음 — helmCharts를 쓰는 kustomization ${HELM_NUSER}개가 있는데 Argo repo-server는 $HELM_ARGOCD_FLAG 없이 빌드한다(공백으로 나눈 낱말 단위 — Argo CD는 strings.Fields로 나눈다)"
        else
          # words = `--enable-helm`·`--enable-helm=…` 낱말의 JSON 문자열(공백 구분 — YQ_ARGOCD_CM). read -a는 경로 확장(글롭)을 하지 않는다
          read -r -a warr <<< "$words"
          for w in "${warr[@]}"; do
            vword=$w; wv=${w#\"}; wv=${wv%\"}
            if [[ $wv == "$HELM_ARGOCD_FLAG" ]]; then
              verdict=true
            elif [[ $wv == "$HELM_ARGOCD_FLAG="* ]]; then
              v=${wv#"$HELM_ARGOCD_FLAG="}
              if [[ -n $v && " $HELM_BOOL_TRUE " == *" $v "* ]]; then verdict=true
              elif [[ -n $v && " $HELM_BOOL_FALSE " == *" $v "* ]]; then verdict=false
              else verdict=invalid; break
              fi
            else
              verdict=invalid; break
            fi
          done
          if [[ $verdict == true ]]; then
            pass "12.4 HELM-argocd" "helmCharts를 쓰는 kustomization ${HELM_NUSER}개 → $x data.\"$HELM_ARGOCD_KEY\" $json에 $HELM_ARGOCD_FLAG 있음"
          elif [[ $verdict == false ]]; then
            fail "12.4 HELM-argocd" "$x: data.\"$HELM_ARGOCD_KEY\" $json의 마지막 $HELM_ARGOCD_FLAG 낱말 $vword이 참이 아니다 — pflag는 같은 플래그의 마지막 값을 쓴다(참: $HELM_ARGOCD_FLAG · $HELM_ARGOCD_FLAG=<${HELM_BOOL_TRUE// /·}>). helmCharts를 쓰는 kustomization ${HELM_NUSER}개가 있는데 Argo repo-server는 helm 없이 빌드한다(그 Application은 렌더 실패로 굳는다)"
          else
            fail "12.4 HELM-argocd" "$x: data.\"$HELM_ARGOCD_KEY\" $json의 $HELM_ARGOCD_FLAG 낱말 $vword의 값을 pflag가 참·거짓으로 읽지 못한다(strconv.ParseBool — ${HELM_BOOL_TRUE// /·} / ${HELM_BOOL_FALSE// /·}만) — 인자 해석이 그 자리에서 멈춰 kustomize build가 실패한다(Argo repo-server가 helmCharts를 쓰는 kustomization ${HELM_NUSER}개를 렌더하지 못한다)"
          fi
        fi
      fi
    fi
  fi

  # 12.5 — 이름이 charts인 디렉터리(심볼릭 링크 포함)는 helmCharts를 쓰는 kustomization 바로 아래에만. 허용된 캐시 안은 보지 않는다
  #   (받은 차트 안의 하위 차트 charts/ — 정렬하면 캐시가 그 안의 경로보다 먼저 온다). .git과 루트의 tests/는 보지 않는다
  local f5=$N_FAIL cdir pd pk why a inside hu
  local -a cds=() allowed=()
  mapfile -d '' -t cds < <(find "$ROOT" \( -path "$ROOT/tests" -o -name .git \) -prune -o -name charts -xtype d -print0 | LC_ALL=C sort -z)
  for cdir in "${cds[@]}"; do
    inside=0
    for a in "${allowed[@]}"; do
      if [[ $cdir == "$a"/* ]]; then inside=1; break; fi
    done
    [[ $inside == 0 ]] || continue
    pd=$(dirname "$cdir")
    if pk=$(kust_file_in "$pd"); then
      hu=0
      helm_uses "$pk" || hu=$?
      if [[ $hu == 0 ]]; then allowed+=("$cdir"); continue; fi
      if [[ $hu == 2 ]]; then why="부모 $(rel "$pd")/의 kustomization을 읽지 못했다(fail-closed)"
      else why="부모 $(rel "$pd")/의 kustomization이 helmCharts를 쓰지 않는다"
      fi
    else
      why="부모 $(rel "$pd")/에 kustomization이 없다"
    fi
    fail "12.5 HELM-chartsdir" "$(rel "$cdir")/: 이름이 charts인 디렉터리 — $why. charts는 helmCharts를 쓰는 kustomization 바로 아래(인플레이트 캐시)에만 둔다 — 파일 열거와 7.4의 파일 찾기가 경로에 /charts/가 든 곳을 통째로 건너뛰므로 이 아래는 모든 검사의 시야 밖이다"
  done
  finish_group "12.5 HELM-chartsdir" "이름이 charts인 디렉터리는 인플레이트 캐시 자리(helmCharts를 쓰는 kustomization 바로 아래)에만 있다 — 캐시 안은 보지 않는다(.git · 루트 tests/ 제외)" "$f5"
}

# -----------------------------------------------------------------------------
# 검사 13 — 권한 경계(계약 §validate.yml 4 「(T047) 권한 경계 — 문자열이 아니라 규칙 구조로 본다」 · 기준선 = 2026-09-29 main 82dd85e 실측)
#
# 대상: kustomize **렌더 전부**(SRC_KIND rendered)를 합친 RBAC 객체 — apiVersion이 rbac.authorization.k8s.io/로 시작하고 kind가 Role·ClusterRole·
#   RoleBinding·ClusterRoleBinding인 문서. 검사 10은 컴포넌트 하나(platform/reloader)의 렌더 안만 본다 — 다른 컴포넌트의 렌더가 같은 계정에 권한을
#   주거나 ServiceAccount 토큰을 발급할 수 있는 규칙을 새로 넣는 경로는 여기서 본다. 판정은 문자열 찾기가 아니라 규칙의 구조(목록의 원소)로 한다 —
#   와일드카드와 주체 표기의 여러 형태가 같은 권한을 준다.
# 렌더만 봐도 되는 전제: Argo가 적용하는 것은 kustomization의 렌더이거나 directory source 경로(clusters/oci-k3s/apps)의 파일이다. 뒤쪽은 11.4
#   (FMT-dirsource-kind)가 "문서는 Application(argoproj.io/…)뿐"으로 닫는다 — 그 경로에 RBAC를 두면 11.4가 FAIL한다. 렌더 안에 숨는 경로 중
#   목록 객체(items 안의 RBAC)는 11.1이, Application 수준에서 렌더를 바꾸는 경로(source 오버라이드 등)는 7.4가, kustomization 열거 밖에서
#   렌더되는 링크된 컴포넌트는 11.5가 막는다. Argo가 적용하지 않는
#   렌더(pod의 base 등)도 합쳐서 본다 — 넓게 잡는 쪽이다.
# 추출: 렌더 하나 = yq 한 번(YQ_RBAC — 행 종류 R 역할 · T 토큰 발급 규칙 · B 바인딩 · S 주체). 모든 렌더를 모은 뒤 판정한다 — 13.2의 "렌더에 있는
#   ClusterRole"과 "같은 ns의 Role"은 **모든 렌더를 합친** 집합이다(바인딩과 역할이 다른 컴포넌트의 렌더에 있어도 된다). 같은 객체가 여러 렌더에
#   나타나면(base와 overlay 등) 나타난 것마다 판정·계수한다(다른 컴포넌트가 같은 이름으로 넓은 규칙을 정의하는 경로).
# 완전성(기준선의 것이 있는가)은 --root가 저장소 루트일 때만 요구한다(검사 10과 같은 판별 — 부분 트리 픽스처는 기준선 **밖의** 것만 본다).
#   13.0이 나면(렌더가 빠져 합친 집합이 불완전하다) 완전성은 판정하지 않는다 — 빠진 렌더에 기준선의 것이 있을 수 있다.
# 보지 않는 것은 tests/README.md 「검사 13이 보지 않는 것」.
# -----------------------------------------------------------------------------
RB_O=''
rb_obj() { # <kind> <ns> <이름> → 전역 RB_O(클러스터 범위는 kind/이름, ns 범위는 kind/ns/이름) — $(…) 없이 부르려고 전역에 둔다
  if [[ $1 == Cluster* ]]; then RB_O="$1/$3"; else RB_O="$1/$2/$3"; fi
}
check_13_rbac() {
  header 13 "권한 경계(전 렌더 합산 RBAC) — 토큰 발급 규칙 · 렌더되지 않은 역할을 가리키는 바인딩 · 내장 역할 이름 · 주체 · Reloader 주체 · 역할 집계"
  need_tool "13 RBAC" yq || return 0
  need_tool "13 RBAC" kustomize || return 0
  local f0=$N_FAIL kf rdir i out line typ nsep idx a b c d e f g h j key shape ok x L O
  local nren=0 nmiss=0 missing='' needhelm=0 bad=0 atroot=0 rows=''
  local nrole=0 ncr=0 nbind=0 nrb=0 ncrb=0 nsubj=0 ntok=0 next=0 nrr=0 nagg=0
  local toklist='' extlist='' agglist='' toktab='' exttab='' aggtab='' expnames='' mode
  local -a arr=()
  local -A have=() crset=() roleset=() tokwant=() extwant=() aggwant=() seen=() relb=()
  # helmCharts를 쓰는 kustomization이 있으면 렌더에 helm이 필요하다(검사 1과 같은 판별 — 사전 판정에 걸린 것은 렌더하지 않으므로 빼고 센다)
  for kf in "${KUST_FILES[@]}"; do
    [[ -z ${HELM_BLOCK[$kf]:-} ]] || continue
    if grep -Eq '^[[:space:]]*helmCharts:' "$kf"; then needhelm=1; break; fi
  done
  if [[ $needhelm == 1 ]]; then need_tool "13 RBAC" helm || return 0; fi
  [[ $ROOT != "$REPO_ROOT" ]] || atroot=1

  # 표(계약 사본) → 조회용 맵 · 메시지용 목록
  while read -r a b c d; do
    [[ -n $a ]] || continue
    rb_obj "$a" "$b" "$c"; tokwant[$RB_O]=$d; toktab+="${toktab:+ · }$RB_O"
  done <<< "$RBAC_TOKEN_TABLE"
  while read -r a b c; do
    [[ -n $a ]] || continue
    extwant["$a $b $c"]=1; exttab+="${exttab:+ · }$a/$b → $c"
  done <<< "$RBAC_EXTREF_TABLE"
  while read -r a; do
    [[ -n $a ]] || continue
    aggwant[$a]=1; aggtab+="${aggtab:+ · }$a"
  done <<< "$RBAC_AGG_TABLE"
  mapfile -t arr < <(printf '%s\n' $RBAC_TOKEN_FIXED_NAMES | LC_ALL=C sort -u)
  expnames=$(printf '"%s",' "${arr[@]}"); expnames="[${expnames%,}]"

  # 13.0 — 렌더마다 yq 한 번. 행마다 종류와 구분자 수(R 7 · T 9 · B 7 · S 8)와 수·참거짓 필드를 확인한다(아니면 fail-closed)
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered ]] || continue
    nren=$((nren + 1)); have[${SRC_PATH[$i]}]=1
    if ! out=$(src_extract "$i" "$YQ_RBAC"); then
      fail "13.0 RBAC-render" "${SRC_LABEL[$i]}: yq 추출 실패 — 이 렌더의 RBAC를 판정할 수 없다(fail-closed)"
      bad=1; continue
    fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      typ=${line%%"$YQ_SEP"*}
      nsep=${line//[!$YQ_SEP]/}; nsep=${#nsep}
      ok=0
      IFS=$YQ_SEP read -r typ a b c d e f g h j <<< "$line"
      case "$typ:$nsep" in
        R:7) [[ $d =~ ^[0-9]+$ && $g =~ ^[0-9]+$ && ( $e == true || $e == false ) && $f == \[* ]] && ok=1 ;;
        T:9) [[ $d =~ ^[0-9]+$ && ( $h == true || $h == false ) && $e == \[* && $f == \[* && $g == \[* && $j == \[* ]] && ok=1 ;;
        B:7) [[ $g =~ ^[0-9]+$ ]] && ok=1 ;;
        S:8) [[ $d =~ ^[0-9]+$ ]] && ok=1 ;;
      esac
      if [[ $ok == 1 ]]; then
        rows+="$i$YQ_SEP$line"$'\n'
      else
        fail "13.0 RBAC-render" "${SRC_LABEL[$i]}: 추출 행의 모양이 기대와 다르다(종류 '${typ:0:12}' · 구분자 ${nsep}개) — 값에 줄바꿈·구분 문자가 든 이름 등(fail-closed)"
        bad=1
      fi
    done <<< "$out"
  done
  for kf in "${KUST_FILES[@]}"; do
    rdir=${kf%/*}
    if [[ $rdir == "$ROOT" ]]; then rdir='.'; else rdir=${rdir#"$ROOT"/}; fi
    [[ -n ${have[$rdir]:-} ]] || { missing+="${missing:+ · }$rdir"; nmiss=$((nmiss + 1)); }
  done
  if [[ $nmiss -gt 0 ]]; then
    fail "13.0 RBAC-render" "렌더가 없는 kustomization ${nmiss}개 [$missing] — 빌드가 실패했거나 건너뛰었다(검사 1 · 12 참조). 그 렌더의 RBAC를 볼 수 없어 합친 집합이 불완전하다(fail-closed)"
    bad=1
  fi

  # 1차 — 역할(R)과 토큰 발급 규칙(T): 13.1 · 13.3 · 13.6, 그리고 13.2가 쓸 역할 집합(모든 렌더 합산)
  while IFS=$YQ_SEP read -r idx typ a b c d e f g h j; do
    [[ $typ == R || $typ == T ]] || continue
    L=${SRC_LABEL[$idx]}
    rb_obj "$a" "$b" "$c"; O=$RB_O; key=$O   # ClusterRole은 ns와 무관하게 이름으로 맞춘다(rb_obj가 ns를 버린다)
    shape=${tokwant[$key]:-}
    if [[ $typ == R ]]; then
      # R: d=규칙 수 e=aggregationRule 유무 f=aggregate-to-* 라벨(JSON) g=토큰 발급 규칙 수
      if [[ $a == ClusterRole ]]; then ncr=$((ncr + 1)); crset[$c]=1; else nrole=$((nrole + 1)); roleset["$b/$c"]=1; fi
      [[ -z $shape ]] || seen["tok $key"]=1
      if [[ $g -gt 0 ]]; then ntok=$((ntok + 1)); toklist+="${toklist:+ · }$O"; fi
      if [[ $shape == fixed && $g -ne 1 ]]; then
        fail "13.1 RBAC-token" "$L $O: 토큰 발급 규칙 ${g}개 ≠ 1(규칙 ${d}개 중) — 기준선 ②의 모양은 토큰 발급 규칙 하나다(늘어난 규칙은 다른 ServiceAccount의 토큰을 발급한다)"
      fi
      [[ $a == ClusterRole ]] || continue
      if [[ " $RBAC_BUILTIN_NAMES " == *" $c "* || $c == "$RBAC_BUILTIN_PREFIX"* ]]; then
        fail "13.3 RBAC-builtin-name" "$L $O: 내장 역할의 이름(${RBAC_BUILTIN_NAMES// /·} · ${RBAC_BUILTIN_PREFIX} 접두) 금지 — 13.2는 그 이름의 ClusterRole이 렌더에 있으면 \"렌더된 역할\"로 읽으므로, 내장 역할에 거는 바인딩이 13.2를 지난다(그리고 API 서버의 내장 역할을 덮어쓴다)"
      fi
      if [[ $e == true ]]; then
        fail "13.6 RBAC-aggregation" "$L $O: aggregationRule 금지 — 합쳐진 결과 규칙은 렌더에 없어 볼 수 없다(라벨이 맞는 ClusterRole이 생기면 조용히 넓어진다)"
      fi
      if [[ $f != '[]' ]]; then
        nagg=$((nagg + 1)); agglist+="${agglist:+ · }$c"
        if [[ -n ${aggwant[$c]:-} ]]; then
          seen["agg $c"]=1
        else
          fail "13.6 RBAC-aggregation" "$L $O: aggregate-to-* 라벨 $f — 기준선($aggtab) 밖이다(라벨 값과 무관 — \"false\"도 센다: 값이 바뀌는 순간 집계된다). 내장 view·edit·admin에 규칙이 더해진다 — agent-view-view가 view에 걸려 있으므로 view에 Secret 읽기가 더해지면 에이전트의 읽기 전용 자격이 Secret을 읽는다"
        fi
      fi
    else
      # T: d=규칙 번호 e=apiGroups f=resources g=verbs h=resourceNames 유무 j=resourceNames(정렬·중복 제거)
      if [[ -z $shape ]]; then
        fail "13.1 RBAC-token" "$L $O 규칙 #$d(apiGroups $e · resources $f · verbs $g): ServiceAccount 토큰 발급 규칙 — 기준선($toktab) 밖의 역할이다. 이 역할을 받은 주체는 그 ns(ClusterRole이면 클러스터 전체)의 ServiceAccount 토큰을 발급받아 그 계정의 권한으로 행동한다"
      elif [[ $shape == fixed ]]; then
        if [[ $e != "$RBAC_TOKEN_FIXED_GROUPS" || $f != "$RBAC_TOKEN_FIXED_RESOURCES" || $g != "$RBAC_TOKEN_FIXED_VERBS" ]]; then
          fail "13.1 RBAC-token" "$L $O 규칙 #$d: apiGroups·resources·verbs가 기준선 ②와 다르다 — 실제 apiGroups $e · resources $f · verbs $g · 기준선 apiGroups $RBAC_TOKEN_FIXED_GROUPS · resources $RBAC_TOKEN_FIXED_RESOURCES · verbs $RBAC_TOKEN_FIXED_VERBS(목록 정확 일치 — 와일드카드·여분 원소는 다른 리소스·동사까지 준다)"
        fi
        if [[ $h != true ]]; then
          fail "13.1 RBAC-token" "$L $O 규칙 #$d: resourceNames 없음 — 그 ns의 모든 ServiceAccount 토큰을 발급한다(기준선 ② $expnames)"
        elif [[ $j == '[]' ]]; then
          fail "13.1 RBAC-token" "$L $O 규칙 #$d: resourceNames가 빈 목록 — 제한이 없다(그 ns의 모든 ServiceAccount 토큰 발급 · 기준선 ② $expnames)"
        elif [[ $j != "$expnames" ]]; then
          fail "13.1 RBAC-token" "$L $O 규칙 #$d: resourceNames 집합 $j ≠ 기준선 ② $expnames(집합 정확 일치 — 더한 이름의 ServiceAccount 토큰도 발급된다)"
        fi
      fi
    fi
  done < <(printf '%s' "$rows")

  # 2차 — 바인딩(B)과 주체(S): 13.2 · 13.4 · 13.5
  while IFS=$YQ_SEP read -r idx typ a b c d e f g h j; do
    [[ $typ == B || $typ == S ]] || continue
    L=${SRC_LABEL[$idx]}
    rb_obj "$a" "$b" "$c"; O=$RB_O
    if [[ $typ == B ]]; then
      # B: d=roleRef.kind e=roleRef.name f=subjects 태그 g=주체 수
      nbind=$((nbind + 1))
      if [[ $a == RoleBinding ]]; then nrb=$((nrb + 1)); else ncrb=$((ncrb + 1)); fi
      case $d in
        ClusterRole)
          if [[ -n ${crset[$e]:-} ]]; then
            :   # 어느 렌더에 있는 ClusterRole — 그 규칙은 13.1 · 13.6이 본다
          elif [[ -n ${extwant["$a $c $e"]:-} ]]; then
            next=$((next + 1)); extlist+="${extlist:+ · }$O → $e"; seen["ext $a $c $e"]=1
          else
            fail "13.2 RBAC-extref" "$L $O → ClusterRole '$e': 그 이름의 ClusterRole이 어느 렌더에도 없다(내장 역할 등 — 규칙을 볼 수 없다) · 기준선($exttab) 밖이다 — 내장 cluster-admin·admin·edit는 클러스터나 ns 전체의 쓰기 권한을 준다"
          fi ;;
        Role)
          if [[ $a == ClusterRoleBinding ]]; then
            fail "13.2 RBAC-extref" "$L $O → Role '$e': ClusterRoleBinding은 Role을 가리킬 수 없다(API 서버가 거부한다 — 선언과 적용이 갈린다)"
          elif [[ -z ${roleset["$b/$e"]:-} ]]; then
            fail "13.2 RBAC-extref" "$L $O → Role '$e': 같은 ns($b)의 그 Role이 어느 렌더에도 없다 — 렌더 밖 Role의 권한은 볼 수 없다(다른 ns의 같은 이름 Role은 쓰이지 않는다)"
          else
            nrr=$((nrr + 1))
          fi ;;
        *)
          fail "13.2 RBAC-extref" "$L $O: roleRef.kind '$d' — Role·ClusterRole만 허용한다(판정할 수 없다 — fail-closed)" ;;
      esac
      case $f in
        none|'!!null'|'!!seq') ;;
        *) fail "13.4 RBAC-subject" "$L $O: subjects가 목록이 아니다(태그 $f) — 주체를 판정할 수 없다(fail-closed)" ;;
      esac
    else
      # S: d=주체 번호 e=노드 종류 f=kind g=name h=namespace
      nsubj=$((nsubj + 1))
      x="$L $O 주체 #$d"
      if [[ $e != map ]]; then
        fail "13.4 RBAC-subject" "$x: 맵이 아니다(노드 $e) — 판정할 수 없다(fail-closed)"
      elif [[ $f != ServiceAccount ]]; then
        fail "13.4 RBAC-subject" "$x kind '$f' name '$g': 주체는 이름을 다 적은 ServiceAccount뿐이다 — User·Group은 계정을 포함하는 그룹(system:serviceaccounts[:<ns>] · system:authenticated 등)이나 계정의 사용자 이름 표기(system:serviceaccount:<ns>:<name>)로 같은 권한을 주는 경로다(사람·그룹 주체가 필요해지면 계약에 행을 더한다 — T084)"
      else
        [[ -n $g ]] || fail "13.4 RBAC-subject" "$x ServiceAccount: name이 비었다 — 누구에게 주는 권한인지 렌더로 알 수 없다(fail-closed)"
        [[ -n $h ]] || fail "13.4 RBAC-subject" "$x ServiceAccount '$g': namespace가 비었다 — RoleBinding에서는 API 서버가 바인딩의 ns로 채워 읽으므로 렌더의 글자만으로는 누구인지 드러나지 않는다"
        if [[ $g == "$REL_SA" && $h == "$REL_RELEASE_NS" ]]; then
          if [[ ${SRC_PATH[$idx]} == "$REL_DIR" ]]; then
            relb["$idx $O"]=1
          else
            fail "13.5 RBAC-reloader-subject" "$x ServiceAccount $REL_RELEASE_NS/$REL_SA: $REL_DIR 밖의 렌더가 Reloader에게 권한을 준다 — Reloader는 받은 권한만큼 Secret을 읽고 워크로드를 재시작한다(검사 10은 $REL_DIR 렌더만 본다)"
          fi
        fi
      fi
    fi
  done < <(printf '%s' "$rows")

  # 완전성 — 저장소 루트에서만 · 합친 집합이 온전할 때만
  if [[ $atroot == 1 && $bad == 0 ]]; then
    while read -r a b c d; do
      [[ -n $a ]] || continue
      rb_obj "$a" "$b" "$c"
      [[ -n ${seen["tok $RB_O"]:-} ]] \
        || fail "13.1 RBAC-token" "저장소 루트에 기준선의 토큰 발급 역할 $RB_O 없음 — 계약의 기준선(2026-09-29 실측)과 트리가 어긋났다(바뀐 것이 맞으면 계약과 RBAC_TOKEN_TABLE을 먼저 고친다)"
    done <<< "$RBAC_TOKEN_TABLE"
    while read -r a b c; do
      [[ -n $a ]] || continue
      [[ -n ${seen["ext $a $b $c"]:-} ]] \
        || fail "13.2 RBAC-extref" "저장소 루트에 기준선의 바인딩 $a/$b → ClusterRole '$c' 없음 — 어느 렌더에도 없는 ClusterRole을 가리키는 바인딩으로 나타나야 한다(바뀐 것이 맞으면 계약과 RBAC_EXTREF_TABLE을 먼저 고친다)"
    done <<< "$RBAC_EXTREF_TABLE"
    while read -r a; do
      [[ -n $a ]] || continue
      [[ -n ${seen["agg $a"]:-} ]] \
        || fail "13.6 RBAC-aggregation" "저장소 루트에 기준선의 aggregate-to-* 라벨 ClusterRole '$a' 없음 — 그 라벨을 가진 ClusterRole로 나타나야 한다(바뀐 것이 맞으면 계약과 RBAC_AGG_TABLE을 먼저 고친다)"
    done <<< "$RBAC_AGG_TABLE"
  fi

  if [[ $atroot == 0 && $((nrole + ncr + nbind)) -eq 0 ]]; then
    finish_group "13 RBAC" "렌더 ${nren}개에 RBAC 객체(Role·ClusterRole·RoleBinding·ClusterRoleBinding) 0개 — 부분 트리(픽스처)라 대상 없음" "$f0"
    return 0
  fi
  if [[ $atroot == 1 ]]; then mode='저장소 루트 — 기준선 전부 있음'; else mode='부분 트리 — 기준선 밖의 것만 본다'; fi
  finish_group "13 RBAC" "렌더 ${nren}개 합산($mode) — Role ${nrole} · ClusterRole ${ncr} · 바인딩 ${nbind}장(RoleBinding ${nrb} · ClusterRoleBinding ${ncrb}) · 주체 ${nsubj}개 모두 이름을 다 적은 ServiceAccount · 토큰 발급 규칙을 가진 역할 ${ntok}개(${toklist:-없음}) · 렌더되지 않은 ClusterRole을 가리키는 바인딩 ${next}장(${extlist:-없음}) · Role을 가리키는 RoleBinding ${nrr}장 모두 같은 ns의 렌더된 Role · 내장 역할 이름의 ClusterRole 0 · aggregationRule 0 · aggregate-to-* 라벨 ClusterRole ${nagg}개(${agglist:-없음}) · Reloader 주체(ServiceAccount $REL_RELEASE_NS/$REL_SA) 바인딩은 $REL_DIR 렌더에만 — 그 렌더 안 ${#relb[@]}장(장수·모양은 검사 10)" "$f0"
}

# -----------------------------------------------------------------------------
# 검사 11.6 FMT-dirsource-files · 11.7 FMT-kust-keys(T075 보정 2026-11-18 — 계약 §validate.yml 3 「표 밖 새 검사 셋」 · GP-1 리뷰 G1B-1 · G1B-2 ·
#   재검토 G1B-4)
# -----------------------------------------------------------------------------
# 11.7 — 모든 kustomization 파일(KUST_FILES — 세 이름)의 최상위 키와 경로를 받는 구조체 항목(KUST_NESTED)의 직속 키를 열거해 kustomize 5.8.1의
#   해석(encoding/json — 대소문자 무시 · 유니코드 단순 접기 · 같은 필드로 접히는 키가 여럿이면 마지막 값)과 검사의 해석(소문자 필드만 골라 읽는
#   7.3 · 12.x · 14.8)을 맞춘다. 번호 정정 2026-11-18(처음 적은 11.5는 FMT-symlink와 겹쳤다)
check_11_kust_keys() {
  header 11.7 "kustomization 키(T075 보정 2026-11-18) — 최상위 = 정본 철자(KUST_FIELDS · kustomize 5.8.1) · ASCII 밖 · 대소문자 변형 · 정본 밖 · 중복 · 앵커 · 별칭 · 병합 키 · 태그 / 중첩(경로를 받는 구조체 항목의 직속 키) = ASCII 밖 · 대소문자 변형 · 중복"
  need_tool "11.7 FMT-kust-keys" yq || return 0
  local LC_ALL=C
  local f7=$N_FAIL kf rk out line d k lk c x nkf=0 nkey=0 nsi=0 nnk=0 ns it nk gk
  local -a f=()
  local -A canon=() seen=() nitem=() nseen=() nfold=()
  for c in $KUST_FIELDS; do canon[${c,,}]=$c; done
  for kf in "${KUST_FILES[@]}"; do
    nkf=$((nkf + 1)); rk=$(rel "$kf")
    if ! out=$(yq_lines "$YQ_KUST_KEYS" "$kf" 2>/dev/null); then
      fail "11.7 FMT-kust-keys" "$rk: yq로 읽지 못했다 — 키를 판정할 수 없다(fail-closed)"
      continue
    fi
    seen=(); nitem=(); nseen=(); nfold=()
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      d=${f[1]:-0}; x="$rk(문서 $((d + 1)))"
      case ${f[0]} in
        D)
          if [[ ${f[2]} != map && ! ( ${f[2]} == scalar && ${f[3]} == '!!null' ) ]]; then
            fail "11.7 FMT-kust-keys" "$x: 맵이 아닌 문서(${f[2]} ${f[3]}) — kustomization으로 읽을 수 없다(fail-closed)"
          fi ;;
        K)
          [[ ${f[3]} != '!!merge' ]] || continue   # 병합 키는 F 행이 센다
          nkey=$((nkey + 1))
          if [[ ${f[3]} != '!!str' ]] || ! ap_unjson "${f[2]}"; then
            fail "11.7 FMT-kust-keys" "$x: 키 ${f[2]}(태그 ${f[3]}) — 문자열 키가 아니거나 이스케이프가 든 키(fail-closed)"
            continue
          fi
          k=$AP_S
          if [[ -n ${seen["$d:$k"]:-} ]]; then fail "11.7 FMT-kust-keys" "$x: 키 '$k' 중복 — kustomize는 뒤의 것을 읽는다(검사는 앞의 것을 볼 수 있다)"; fi
          seen["$d:$k"]=1
          if [[ $k == *[^\ -~]* ]]; then
            fail "11.7 FMT-kust-keys" "$x: 키 '$k'에 ASCII 밖 글자 — kustomize(encoding/json)는 유니코드 단순 접기(ſ → s · 켈빈 K → k)로 필드를 맞춘다(정본 철자는 모두 ASCII)"
            continue
          fi
          lk=${k,,}
          if [[ -z ${canon[$lk]:-} ]]; then
            fail "11.7 FMT-kust-keys" "$x: 키 '$k' ∉ kustomize 5.8.1 Kustomization 필드(정본 KUST_FIELDS — kustomize는 모르는 필드를 거부한다)"
          elif [[ $k != "${canon[$lk]}" ]]; then
            fail "11.7 FMT-kust-keys" "$x: 키 '$k' — 정본 철자 '${canon[$lk]}'와 대소문자만 다르다(kustomize는 같은 필드로 읽는데 검사는 소문자 정본만 본다)"
          fi ;;
        F)
          if [[ ${f[2]:-0} != 0 || ${f[3]:-0} != 0 || ${f[4]:-0} != 0 || ${f[5]:-0} != 0 || ${f[6]:-0} != 0 ]]; then
            fail "11.7 FMT-kust-keys" "$x: 앵커 ${f[2]:-?} · 별칭 ${f[3]:-?} · 명시 태그 ${f[4]:-?}(사용자 태그 ${f[5]:-?}) · 병합 키(<<) ${f[6]:-?} — kustomization 파일에 금지(키를 풀어 쓴 것과 다르게 읽히는 길)"
          fi ;;
        N)
          # 중첩(재검토 G1B-4): 경로를 받는 구조체 항목(KUST_NESTED)만 — 최상위 키를 ASCII 소문자로 접어 고른다(철자 변형 최상위 키 아래도 kustomize는
          #   그 구조체로 읽는다 · 최상위 키 자체는 K 행이 판정한다). 키 열 = N · 문서 · 최상위 키 JSON · 항목 번호(맵이면 -) · 직속 키 JSON · 키 태그
          ap_unjson "${f[2]}" || continue   # 최상위 키가 문자열이 아니면 K 행이 FAIL했다
          k=$AP_S; lk=${k,,}
          ns=${KUST_NESTED[$lk]:-}
          [[ -n $ns ]] || continue
          [[ ${f[5]:-} != '!!merge' ]] || continue   # 병합 키는 F 행이 센다
          if [[ ${f[3]} == - ]]; then it=$k; else it="$k[${f[3]}]"; fi
          gk="$d|${f[2]}|${f[3]}"
          if [[ -z ${nitem[$gk]:-} ]]; then nitem[$gk]=1; nsi=$((nsi + 1)); fi
          nnk=$((nnk + 1))
          if [[ ${f[5]:-} != '!!str' ]] || ! ap_unjson "${f[4]:-}"; then
            fail "11.7 FMT-kust-keys" "$x $it: 키 ${f[4]:-?}(태그 ${f[5]:-?}) — 문자열 키가 아니거나 이스케이프가 든 키(fail-closed)"
            continue
          fi
          nk=$AP_S
          if [[ -n ${nseen["$gk|$nk"]:-} ]]; then
            fail "11.7 FMT-kust-keys" "$x $it: 키 '$nk' 중복 — kustomize(encoding/json)는 마지막 값을 쓴다(검사는 앞의 값을 볼 수 있다)"
          elif [[ -n ${nfold["$gk|${nk,,}"]:-} ]]; then
            fail "11.7 FMT-kust-keys" "$x $it: 키 '$nk' — 같은 항목의 '${nfold["$gk|${nk,,}"]}'와 접으면 같은 필드다(encoding/json은 마지막 값을 쓴다 — 검사는 다른 값을 볼 수 있다)"
          fi
          nseen["$gk|$nk"]=1
          [[ -n ${nfold["$gk|${nk,,}"]:-} ]] || nfold["$gk|${nk,,}"]=$nk
          if [[ $nk == *[^\ -~]* ]]; then
            fail "11.7 FMT-kust-keys" "$x $it: 키 '$nk'에 ASCII 밖 글자 — kustomize(encoding/json)는 중첩 구조체 필드도 유니코드 단순 접기(ſ → s · 켈빈 K → k)로 맞춘다(정본 철자는 모두 ASCII)"
            continue
          fi
          for c in $ns; do
            if [[ ${c,,} == "${nk,,}" && $c != "$nk" ]]; then
              fail "11.7 FMT-kust-keys" "$x $it: 키 '$nk' — ${KUST_NESTED_TYPE[$lk]} 정본 철자 '$c'와 대소문자만 다르다(kustomize는 같은 필드로 읽는데 검사는 정본 철자만 본다 — 리뷰 B: patches: [{Path: <URL>}]가 원격 내용을 렌더에 넣었다)"
            fi
          done ;;
        *) fail "11.7 FMT-kust-keys" "$rk: yq 추출 행을 해석할 수 없다(종류 '${f[0]:0:12}') — fail-closed" ;;
      esac
    done <<< "$out"
  done
  if [[ $nkf -eq 0 ]]; then
    finish_group "11.7 FMT-kust-keys" "kustomization 파일 0개 — 대상 없음" "$f7"
  else
    finish_group "11.7 FMT-kust-keys" "kustomization 파일 ${nkf}개 · 최상위 키 ${nkey}개 모두 정본 철자(kustomize 5.8.1 Kustomization 필드) · 중복 · 앵커 · 별칭 · 병합 키 · 태그 0 · 중첩(경로를 받는 구조체 항목 ${nsi}개의 직속 키 ${nnk}개 — patches · patchesJson6902 · replacements · configMapGenerator · secretGenerator · helmCharts · helmGlobals · openapi) 정본 철자 · ASCII 밖 · 중복 0" "$f7"
  fi
}

# 11.6 — clusters/oci-k3s/apps/(APP_APPS_DIR — root Application의 directory source) 바로 아래 항목: *.yaml · *.yml 파일과 README.md만. 11.3(directory
#   source 경로만 — kustomization 파일이 있는 디렉터리는 directory source가 아니다)과 달리 이 디렉터리는 늘 본다
check_11_dirsource_files() {
  # 머리 줄에 「하위 디렉터리 금지」 글자를 쓰지 않는다 — 자기검사 fmt-dirsource-link가 그 글자가 출력에 없음을 단언한다(11.3의 링크 판정)
  header 11.6 "directory source 파일(T075 보정 2026-11-18) — $APP_APPS_DIR 바로 아래 = *.yaml · *.yml · README.md만(kustomization 파일 · 다른 확장자 · 하위 디렉터리는 FAIL)"
  local LC_ALL=C
  local f6=$N_FAIL d e b lb x n=0 ny=0 nr=0
  local -a ents=()
  d="$ROOT/$APP_APPS_DIR"
  if [[ ! -e $d && ! -L $d ]]; then
    pass "11.6 FMT-dirsource-files" "$APP_APPS_DIR 없음 — 대상 없음"
    return 0
  fi
  if [[ -L $d || ! -d $d ]]; then
    fail "11.6 FMT-dirsource-files" "$APP_APPS_DIR: 디렉터리가 아니다(링크 · 파일) — fail-closed"
    return 0
  fi
  mapfile -d '' -t ents < <(find "$d" -mindepth 1 -maxdepth 1 -print0 2>/dev/null | sort -z)
  for e in "${ents[@]}"; do
    n=$((n + 1)); b=${e##*/}; lb=${b,,}; x="$APP_APPS_DIR/${b//[[:cntrl:]]/?}"
    if [[ -L $e ]]; then
      fail "11.6 FMT-dirsource-files" "$x: 심볼릭 링크 — 일반 파일만(11.5 FMT-symlink도 건다)"
    elif [[ -d $e ]]; then
      fail "11.6 FMT-dirsource-files" "$x: 하위 디렉터리 금지(directory source는 recurse 없이 바로 아래만 읽는다 — 그 아래는 어느 검사 · 관문의 열거에도 들지 않는다)"
    elif [[ ! -f $e ]]; then
      fail "11.6 FMT-dirsource-files" "$x: 일반 파일이 아니다 — fail-closed"
    elif [[ $lb == kustomization.yaml || $lb == kustomization.yml || $lb == kustomization ]]; then
      fail "11.6 FMT-dirsource-files" "$x: kustomization 파일 금지(대소문자 무관) — 있으면 Argo가 이 디렉터리를 kustomize로 렌더해, 그 렌더가 끌어오는 아무 파일의 Application이 파일 검사(7.1 · 14.0)와 승인 관문(*-prod.yaml)을 비켜 간다"
    elif [[ $b == *.yaml || $b == *.yml ]]; then
      ny=$((ny + 1))
    elif [[ $b == README.md ]]; then
      nr=$((nr + 1))
    else
      fail "11.6 FMT-dirsource-files" "$x: *.yaml · *.yml · README.md 밖의 이름 금지(directory source는 .json · .jsonnet도 Application으로 읽고, 승인 관문은 *-prod.yaml만 알아본다)"
    fi
  done
  finish_group "11.6 FMT-dirsource-files" "$APP_APPS_DIR 바로 아래 항목 ${n}개 = *.yaml · *.yml ${ny}개 · README.md ${nr}개 — kustomization 파일 · 다른 확장자 · 하위 디렉터리 0" "$f6"
}

# -----------------------------------------------------------------------------
# 검사 3.9 · 7.5 · 13.7 · 14(T075) — 계약 §validate.yml 3 · 4 · 6 「(T075 보정 2026-11-17)」. 검사 번호 · 이름 · FAIL 조건의 정본은 설계 D9와 그 계약 줄이고,
#   표(APP_*)는 이 파일의 단일 코드 사본이다. 공용 도구: ap_tables(표 → 조회용 맵) · ap_extract(행 추출 · 모양 확인 — fail-closed) · ap_collect(overlay
#   렌더의 행을 종류별로 한 번만) · ap_ovl(overlay 렌더의 pod · env) · ap_objns(객체 → ns) · ap_unjson(JSON 문자열 → 글자) · ap_gk(apiVersion · kind →
#   <group>/<kind>) · ap_list(정렬해 쉼표로 잇기). 보지 않는 것은 tests/README.md 「검사 3.9 · 13.7 · 14가 보지 않는 것」.
# -----------------------------------------------------------------------------
declare -A AP_ALIAS=() AP_HADMIN=() AP_CMSPEC=() AP_CMKEYS=() AP_ESROW=() AP_ESN=() AP_ENVTAB=() AP_EXMAX=() AP_M2MP=()
AP_TABLES_DONE=0
ap_tables() {
  local p a h k d v e sk dk pk pr w c names n
  [[ $AP_TABLES_DONE == 0 ]] || return 0
  AP_TABLES_DONE=1
  while read -r p a h; do [[ -n $p ]] || continue; AP_ALIAS[$p]=$a; AP_HADMIN[$p]=$h; done <<< "$APP_POD_TABLE"
  while read -r p k d v; do
    [[ -n $p ]] || continue
    AP_CMSPEC["$p dev $k"]=$d; AP_CMSPEC["$p prod $k"]=$v; AP_CMKEYS[$p]+="$k "
  done <<< "$APP_CM_TABLE"
  while read -r p e sk dk pk pr; do
    [[ -n $p ]] || continue
    n=${AP_ESN["$p $e"]:-0}
    AP_ESROW["$p $e dev $n"]="$sk · $dk · $pr"; AP_ESROW["$p $e prod $n"]="$sk · $pk · $pr"
    AP_ESN["$p $e"]=$((n + 1))
  done <<< "$APP_ES_TABLE"
  while read -r p k w c names; do [[ -n $p ]] || continue; AP_ENVTAB["$p $k $w $c"]=$names; done <<< "$APP_ENV_TABLE"
  while read -r p names; do [[ -n $p ]] || continue; AP_EXMAX[$p]=$names; done <<< "$APP_EXEMPT_MAX"
  while read -r p a h; do [[ -n $p ]] || continue; AP_M2MP[$p]+="$a($h)"$'\n'; done <<< "$APP_M2M_PATHS"
}
AP_X=''; AP_XWHY=''
ap_extract() { # <SRC 인덱스> <yq 식> <종류=구분자 수 …> → 전역 AP_X(모양을 확인한 행들). yq 실패 · 행 모양 이상이면 1과 전역 AP_XWHY(사유)
  local i=$1 expr=$2 out line typ nsep kv
  local -A want=()
  for kv in $3; do want[${kv%%=*}]=${kv#*=}; done
  AP_X=''; AP_XWHY=''
  if ! out=$(src_extract "$i" "$expr" 2>/dev/null); then AP_XWHY='yq 추출 실패'; return 1; fi
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    typ=${line%%"$YQ_SEP"*}
    nsep=${line//[!$YQ_SEP]/}; nsep=${#nsep}
    if [[ -z $typ || $typ == "$line" || -z ${want[$typ]:-} || $nsep != "${want[$typ]}" ]]; then
      AP_XWHY="추출 행 모양 이상(종류 '${typ:0:12}' · 구분자 ${nsep}개 — 값에 줄바꿈 · 구분 문자가 든 이름 등)"
      return 1
    fi
    AP_X+="$line"$'\n'
  done <<< "$out"
  return 0
}
AP_S=''
ap_unjson() { # <JSON 문자열> → 전역 AP_S(글자). 문자열이 아니거나 이스케이프(\)가 들었으면 1 — 판정하지 않는다(호출한 쪽이 fail-closed)
  local j=$1
  AP_S=''
  [[ ${#j} -ge 2 && ${j:0:1} == '"' && ${j: -1} == '"' ]] || return 1
  j=${j:1:${#j}-2}
  [[ $j != *\\* ]] || return 1
  AP_S=$j
}
AP_GK=''
ap_gk() { # <apiVersion> <kind> → 전역 AP_GK = <group>/<kind>(core group은 빈 글자 — "/ConfigMap")
  if [[ $1 == */* ]]; then AP_GK="${1%/*}/$2"; else AP_GK="/$2"; fi
}
ap_gkshow() { # <group>/<kind> → 사람용(core group은 ""/<kind> — 계약 표기)
  if [[ $1 == /* ]]; then printf '""%s' "$1"; else printf '%s' "$1"; fi
}
ap_list() { # <항목>... → 정렬해 ", "로 이은 한 줄(빈 항목은 뺀다)
  [[ $# -gt 0 ]] || return 0
  printf '%s\n' "$@" | LC_ALL=C sort -u | sed '/^$/d' | awk 'NR > 1 { printf ", " } { printf "%s", $0 }'
}
AP_OVL=()
declare -A AP_R=() AP_RERR=() AP_NS=()
AP_POD=''; AP_ENV=''; AP_INTAB=0; AP_NOBJ=0
AP_COLLECT_DONE=0
ap_collect() { # overlay 렌더(apps/<pod>/overlays/<env>)마다 행을 종류별로 한 번만 뽑는다 → AP_OVL · AP_R["<idx> <종류>"] · AP_RERR[<idx>]
  local i kind expr spec
  [[ $AP_COLLECT_DONE == 0 ]] || return 0
  AP_COLLECT_DONE=1
  ap_tables
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} =~ ^apps/[^/]+/overlays/[^/]+$ ]] || continue
    AP_OVL+=("$i")
    for kind in obj svc pod env cm es ing mw; do
      case $kind in
        obj) expr=$YQ_AP_OBJ; spec='O=4' ;;
        svc) expr=$YQ_AP_SVC; spec='S=5' ;;
        pod) expr=$YQ_AP_POD; spec='P=3 C=5 V=4' ;;
        env) expr=$YQ_AP_ENV; spec='E=7 F=8' ;;
        cm) expr=$YQ_AP_CM; spec='M=2 K=4' ;;
        es) expr=$YQ_AP_ES; spec='X=12 D=7 T=2' ;;
        ing) expr=$YQ_AP_ING; spec='I=10 R=4 H=8' ;;
        mw) expr=$YQ_AP_MW; spec='W=4' ;;
      esac
      if ap_extract "$i" "$expr" "$spec"; then
        AP_R["$i $kind"]=$AP_X
      else
        AP_RERR[$i]+="${AP_RERR[$i]:+ · }$kind $AP_XWHY"
      fi
    done
  done
}
ap_ovl() { # <SRC 인덱스> → 전역 AP_POD · AP_ENV · AP_INTAB(pod 표의 pod이고 env가 dev|prod면 1) · AP_NS · AP_NOBJ(ap_objns)
  [[ ${SRC_PATH[$1]} =~ ^apps/([^/]+)/overlays/([^/]+)$ ]] || return 1
  AP_POD=${BASH_REMATCH[1]}; AP_ENV=${BASH_REMATCH[2]}
  AP_INTAB=0
  if [[ -n ${AP_ALIAS[$AP_POD]:-} && ( $AP_ENV == dev || $AP_ENV == prod ) ]]; then AP_INTAB=1; fi
  ap_objns "$1"
}
ap_objns() { # <SRC 인덱스> → 전역 AP_NS["<kind>/<이름>"] = ns · AP_NOBJ(객체 수) — O 행(ap_collect)
  local t k av ns n
  AP_NS=(); AP_NOBJ=0
  while IFS=$YQ_SEP read -r t k av ns n; do
    [[ $t == O ]] || continue
    AP_NOBJ=$((AP_NOBJ + 1)); AP_NS["$k/$n"]=$ns
  done <<< "${AP_R["$1 obj"]:-}"
}

# 3.9 ES-app — apps/**의 ExternalSecret(원본 + 렌더) 일반 규약 · overlay 렌더의 pod 표(이름 · store · data[] · 항목 키 · template = base)
check_3_es_app() {
  header 3.9 "앱 ExternalSecret(T075) — apps/** 원본 + 렌더: dataFrom · templateFrom · target.template · mergePolicy · refreshInterval · refreshPolicy · creationPolicy / overlay 렌더: pod 표(이름 · store · data[] · 항목 키 · template = base)"
  need_tool "3.9 ES-app" yq || return 0
  local f9=$N_FAIL i p typ n ns tn ht mp tj ssr ri rp cp hdf ntf x nf=0 nr=0 nov=0
  local pod ov e m got want typ2 n2 idx ik sk rk key prop exp
  local -A btj=()
  ap_tables
  for ((i = 0; i < SRC_N; i++)); do
    p=${SRC_PATH[$i]}
    [[ $p == apps/* ]] || continue
    if ! ap_extract "$i" "$YQ_AP_ES" 'X=12 D=7 T=2'; then
      fail "3.9 ES-app" "${SRC_LABEL[$i]}: ExternalSecret $AP_XWHY — 판정할 수 없다(fail-closed)"
      continue
    fi
    while IFS=$YQ_SEP read -r typ n ns tn ht mp tj ssr ri rp cp hdf ntf; do
      [[ $typ == X ]] || continue
      if [[ ${SRC_KIND[$i]} == rendered ]]; then nr=$((nr + 1)); else nf=$((nf + 1)); fi
      x="${SRC_LABEL[$i]} ExternalSecret/$ns/$n"
      [[ $hdf == false ]] || fail "3.9 ES-app" "$x: dataFrom 금지 — 키 목록을 매니페스트가 정하지 않는다(data[]만)"
      [[ $ntf == 0 ]] || fail "3.9 ES-app" "$x: templateFrom 금지(어느 자리든 — 다른 ConfigMap · Secret의 템플릿을 끌어온다)"
      if [[ $ht != true ]]; then
        fail "3.9 ES-app" "$x: target.template 없음 — Secret의 키 · 값 꼴을 매니페스트가 정해야 한다"
      elif [[ $mp == Merge ]]; then
        fail "3.9 ES-app" "$x: target.template.mergePolicy Merge 금지 — data[]의 키가 Secret에 그대로 섞인다"
      fi
      [[ $ri == '"5m"' ]] || fail "3.9 ES-app" "$x: refreshInterval $ri ≠ \"5m\""
      [[ $rp == '"Periodic"' ]] || fail "3.9 ES-app" "$x: refreshPolicy $rp ≠ \"Periodic\""
      [[ $cp == '"Owner"' ]] || fail "3.9 ES-app" "$x: target.creationPolicy $cp ≠ \"Owner\""
      if [[ ${SRC_KIND[$i]} == rendered && $p =~ ^apps/([^/]+)/base$ ]]; then btj["${BASH_REMATCH[1]} $n"]=$tj; fi
    done <<< "$AP_X"
  done
  if [[ ${TOOL_OK[kustomize]:-0} == 1 ]]; then
    ap_collect
    for i in "${AP_OVL[@]}"; do
      ap_ovl "$i" || continue
      [[ $AP_INTAB == 1 ]] || continue   # 표에 없는 pod · env — 14.2가 건다
      pod=$AP_POD; ov=$AP_ENV
      if [[ -n ${AP_RERR[$i]:-} ]]; then fail "3.9 ES-app" "${SRC_LABEL[$i]}: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
      while IFS=$YQ_SEP read -r typ n ns tn ht mp tj ssr ri rp cp hdf ntf; do
        [[ $typ == X ]] || continue
        nov=$((nov + 1))
        x="${SRC_LABEL[$i]} ExternalSecret/$ns/$n"
        if [[ $n != "$pod-env" && $n != "$pod-migrate" ]]; then
          fail "3.9 ES-app" "$x: 이름 '$n' ∉ {$pod-env, $pod-migrate}(pod 표 — overlay 렌더의 ExternalSecret은 이 둘뿐이다)"
          continue
        fi
        want="{\"kind\":\"ClusterSecretStore\",\"name\":\"vault-$ov\"}"
        [[ $ssr == "$want" ]] || fail "3.9 ES-app" "$x: secretStoreRef $ssr ≠ $want"
        if [[ -z ${btj["$pod $n"]+set} ]]; then
          fail "3.9 ES-app" "$x: apps/$pod/base 렌더에 같은 이름의 ExternalSecret이 없다 — target.template을 대조할 수 없다(fail-closed)"
        elif [[ $tj != "${btj["$pod $n"]}" ]]; then
          fail "3.9 ES-app" "$x: target.template ≠ apps/$pod/base 렌더의 같은 이름 ExternalSecret의 것(키 집합 · 값 글자 그대로 — engineVersion · mergePolicy · data)"
        fi
        e=${n#"$pod"-}; m=${AP_ESN["$pod $e"]:-0}; got=0
        while IFS=$YQ_SEP read -r typ2 n2 idx ik sk rk key prop; do
          [[ $typ2 == D && $n2 == "$n" ]] || continue
          got=$((got + 1))
          [[ $ik == remoteRef,secretKey ]] || fail "3.9 ES-app" "$x: data[$idx] 키 [$ik] ≠ {remoteRef, secretKey}"
          [[ $rk == key,property ]] || fail "3.9 ES-app" "$x: data[$idx].remoteRef 키 [$rk] ≠ {key, property}"
          exp=${AP_ESROW["$pod $e $ov $idx"]:-}
          [[ -z $exp || "$sk · $key · $prop" == "$exp" ]] \
            || fail "3.9 ES-app" "$x: data[$idx] = ($sk · $key · $prop) ≠ pod 표 ($exp) — secretKey · remoteRef.key · property(순서 포함)"
        done < <(printf '%s' "${AP_R["$i es"]:-}")
        [[ $got == "$m" ]] || fail "3.9 ES-app" "$x: data[] ${got}개 ≠ pod 표 ${m}개"
      done < <(printf '%s' "${AP_R["$i es"]:-}")
    done
  fi
  if [[ $((nf + nr)) -eq 0 ]]; then
    finish_group "3.9 ES-app" "apps/** ExternalSecret 0개(원본 0 · 렌더 0) — 대상 0" "$f9"
  else
    finish_group "3.9 ES-app" "apps/** ExternalSecret $((nf + nr))개(원본 $nf · 렌더 $nr): dataFrom · templateFrom 없음 · target.template 있음 · mergePolicy Merge 아님 · refreshInterval 5m · refreshPolicy Periodic · creationPolicy Owner · overlay 렌더 ExternalSecret ${nov}개 = pod 표(이름 · store · data[] · 항목 키 · template = base)" "$f9"
  fi
}

# 7.5 WAVE-argocd-placeholder — platform/argocd의 kustomization = 자리표시(최상위 키 {apiVersion, kind, resources} · resources [])
check_7_argocd_placeholder() {
  header 7.5 "Argo CD 자기 관리 경로(T075) — $ARGOCD_PLACEHOLDER_DIR = 자리표시(platform-argocd의 source.path = $ARGOCD_SELF_PATH 하나는 7.1)"
  local f5=$N_FAIL kf kn rk keys res n=0 why='자리표시다(계약 §validate.yml 6 「Argo CD 자기 관리 경로」 — 이 디렉터리를 쓰려면 계약을 먼저 고친다)'
  local -a kfs=()
  # kustomize · Argo가 kustomization으로 보는 이름 셋 모두(kust_file_in은 첫 하나만 준다 — 이름 변형 · 여럿을 함께 본다 · T075 보정 2026-11-18 G1A-5)
  for kn in kustomization.yaml kustomization.yml Kustomization; do
    if [[ -f $ROOT/$ARGOCD_PLACEHOLDER_DIR/$kn ]]; then kfs+=("$ROOT/$ARGOCD_PLACEHOLDER_DIR/$kn"); fi
  done
  if [[ ${#kfs[@]} -eq 0 ]]; then
    pass "7.5 WAVE-argocd-placeholder" "$ARGOCD_PLACEHOLDER_DIR/kustomization.yaml 없음 — 대상 없음"
    return 0
  fi
  need_tool "7.5 WAVE-argocd-placeholder" yq || return 0
  for kf in "${kfs[@]}"; do
    n=$((n + 1)); rk=$(rel "$kf")
    if ! keys=$(yq -N 'explode(.) | keys | map(tostring) | sort | join(",")' "$kf" 2>/dev/null | tr -d '\r') \
      || ! res=$(yq -N 'explode(.) | .resources | to_json(0)' "$kf" 2>/dev/null | tr -d '\r'); then
      fail "7.5 WAVE-argocd-placeholder" "$rk: yq로 풀어 읽지 못했다 — 자리표시인지 판정할 수 없다(fail-closed)"
      continue
    fi
    [[ $keys == apiVersion,kind,resources ]] || fail "7.5 WAVE-argocd-placeholder" "$rk: 최상위 키 [${keys//$'\n'/ | }] ≠ {apiVersion, kind, resources} — $why"
    [[ $res == '[]' ]] || fail "7.5 WAVE-argocd-placeholder" "$rk: resources ${res//$'\n'/ | } ≠ [] — $why"
  done
  if [[ $n -eq 1 ]]; then
    finish_group "7.5 WAVE-argocd-placeholder" "$rk = 자리표시(최상위 키 {apiVersion, kind, resources} · resources [])" "$f5"
  else
    finish_group "7.5 WAVE-argocd-placeholder" "$ARGOCD_PLACEHOLDER_DIR의 kustomization 파일 ${n}개 모두 = 자리표시(최상위 키 {apiVersion, kind, resources} · resources [])" "$f5"
  fi
}

# 13.7 RBAC-appproject — AppProject의 자리(파일 + 렌더 — DOC_ROWS)와 그 두 렌더의 dev/prod 꼴. 부분 트리에서도 그대로 본다(13의 완전성 예외)
check_13_appproject() {
  header 13.7 "AppProject(T075) — 자리(clusters/oci-k3s/projects · bootstrap/argocd 렌더와 그 원본만) · dev/prod 꼴(허용 목록 8종 · 금지 ⊇ 6종 · destination 하나 · clusterResourceWhitelist [])"
  need_tool "13.7 RBAC-appproject" yq || return 0
  need_tool "13.7 RBAC-appproject" kustomize || return 0
  local f7=$N_FAIL i idx nk tg hk kd av ik nm p ok nr=0 nf=0 nsh=0 nmiss=0 kf rdir typ n ns ds cw hw hb lst g k gk e x want d
  local -a miss=() extra=() dup=()
  local -A have=() wl=() bl=()
  collect_doc_rows
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == rendered ]]; then have[${SRC_PATH[$i]}]=1; fi
  done
  for kf in "${KUST_FILES[@]}"; do
    rdir=${kf%/*}
    if [[ $rdir == "$ROOT" ]]; then rdir='.'; else rdir=${rdir#"$ROOT"/}; fi
    if [[ -z ${have[$rdir]:-} ]]; then nmiss=$((nmiss + 1)); fi
  done
  # (자리) 파일 + 렌더의 kind AppProject(argoproj.io/…)
  while IFS="$YQ_SEP" read -r i idx nk tg hk kd av ik nm; do
    [[ -n $i && $nk == map && $kd == AppProject && $av =~ $RE_ARGO_API ]] || continue
    p=${SRC_PATH[$i]}; ok=0
    if [[ ${SRC_KIND[$i]} == rendered ]]; then
      nr=$((nr + 1))
      for d in $APP_PROJ_DIRS; do [[ $p != "$d" ]] || ok=1; done
    else
      nf=$((nf + 1))
      for d in $APP_PROJ_DIRS; do [[ $p != "$d"/* ]] || ok=1; done
    fi
    [[ $ok == 1 ]] || fail "13.7 RBAC-appproject" "${SRC_LABEL[$i]} AppProject/$nm: AppProject는 clusters/oci-k3s/projects 렌더와 그것을 base로 포함하는 bootstrap/argocd 렌더에만 — 다른 자리의 AppProject는 승인 관문 밖에서 dev/prod 경계를 바꾼다(platform 프로젝트는 argocd ns에 쓸 수 있다)"
  done < <(printf '%s' "$DOC_ROWS")
  # (꼴) 그 두 렌더의 dev · prod
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered && " $APP_PROJ_DIRS " == *" ${SRC_PATH[$i]} "* ]] || continue
    if ! ap_extract "$i" "$YQ_AP_PROJ" 'Q=6 G=4'; then
      fail "13.7 RBAC-appproject" "${SRC_LABEL[$i]}: AppProject $AP_XWHY — 판정할 수 없다(fail-closed)"
      continue
    fi
    wl=(); bl=()
    while IFS=$YQ_SEP read -r typ n lst g k; do
      [[ $typ == G ]] || continue
      if [[ $lst == white ]]; then wl["$n $g/$k"]=$(( ${wl["$n $g/$k"]:-0} + 1 )); else bl["$n $g/$k"]=1; fi
    done <<< "$AP_X"
    while IFS=$YQ_SEP read -r typ n ns ds cw hw hb; do
      [[ $typ == Q && ( $n == dev || $n == prod ) ]] || continue
      nsh=$((nsh + 1)); x="${SRC_LABEL[$i]} AppProject/$n"
      miss=(); extra=(); dup=()
      for gk in $APP_KIND_WHITELIST; do [[ -n ${wl["$n $gk"]:-} ]] || miss+=("$(ap_gkshow "$gk")"); done
      for e in "${!wl[@]}"; do
        [[ ${e%% *} == "$n" ]] || continue
        gk=${e#* }
        [[ " $APP_KIND_WHITELIST " == *" $gk "* ]] || extra+=("$(ap_gkshow "$gk")")
        [[ ${wl[$e]} -le 1 ]] || dup+=("$(ap_gkshow "$gk")")
      done
      if [[ ${#miss[@]} -gt 0 || ${#extra[@]} -gt 0 ]]; then
        fail "13.7 RBAC-appproject" "$x: namespaceResourceWhitelist ≠ 허용 목록 8종(group 포함 · 순서 무관) — 빠짐 [$(ap_list "${miss[@]}")] 여분 [$(ap_list "${extra[@]}")]"
      fi
      [[ ${#dup[@]} -eq 0 ]] || fail "13.7 RBAC-appproject" "$x: namespaceResourceWhitelist 중복 [$(ap_list "${dup[@]}")]"
      miss=()
      for gk in $APP_PROJ_BLACKLIST; do [[ -n ${bl["$n $gk"]:-} ]] || miss+=("$(ap_gkshow "$gk")"); done
      [[ ${#miss[@]} -eq 0 ]] || fail "13.7 RBAC-appproject" "$x: namespaceResourceBlacklist에 금지 6종 중 빠짐 [$(ap_list "${miss[@]}")](⊇ 6종 — 허용 목록의 둘째 겹)"
      want="[{\"namespace\":\"jt-$n\",\"server\":\"$APP_DEST_SERVER\"}]"
      [[ $ds == "$want" ]] || fail "13.7 RBAC-appproject" "$x: destinations $ds ≠ $want(정확히 하나 · name 금지)"
      [[ $cw == '[]' ]] || fail "13.7 RBAC-appproject" "$x: clusterResourceWhitelist $cw ≠ [](cluster 리소스 금지)"
    done <<< "$AP_X"
  done
  if [[ $nmiss -gt 0 ]]; then
    printf '  13.7 렌더가 없는 kustomization %d개 — 그 렌더의 AppProject를 보지 못했다(13.0 · 검사 1의 FAIL) — 13.7 그룹 PASS 줄을 찍지 않는다\n' "$nmiss"
    return 0
  fi
  if [[ $((nr + nf)) -eq 0 ]]; then
    finish_group "13.7 RBAC-appproject" "AppProject 0개 — 대상 없음(대상 0)" "$f7"
  else
    finish_group "13.7 RBAC-appproject" "AppProject $((nr + nf))개(렌더 $nr · 원본 $nf) 모두 clusters/oci-k3s/projects · bootstrap/argocd에만 · 렌더의 dev/prod ${nsh}개 = 계약 꼴(허용 목록 8종 · 금지 ⊇ 6종 · destination 하나 · clusterResourceWhitelist [])" "$f7"
  fi
}

# 14.0 APP-app — clusters/oci-k3s/apps 파일의 결합(문서 하나 · Application · 이름 = 파일 이름) · 앱 Application의 꼴 · 그 source.path 렌더의 ns · cluster 범위
declare -A AP_CK=()
AP_CK_DONE=0
ap_ckinds() { # cluster 범위 kind 표 → AP_CK["<group>/<kind>"](내장 APP_CLUSTER_KINDS + 저장소 렌더 CRD의 spec.scope: Cluster). 읽지 못한 렌더는 1(fail-closed)
  local i gk typ g k sc rc=0
  [[ $AP_CK_DONE == 0 ]] || return 0
  AP_CK_DONE=1
  for gk in $APP_CLUSTER_KINDS; do AP_CK[$gk]=builtin; done
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered && ${SRC_CONTENT[$i]} == *CustomResourceDefinition* ]] || continue
    if ! ap_extract "$i" "$YQ_AP_CRD" 'R=3'; then
      fail "14.0 APP-app" "${SRC_LABEL[$i]}: CRD $AP_XWHY — cluster 범위 kind 표를 만들 수 없다(fail-closed)"
      rc=1; continue
    fi
    while IFS=$YQ_SEP read -r typ g k sc; do
      if [[ $typ == R && $sc == Cluster ]]; then AP_CK["$g/$k"]="CRD ${SRC_PATH[$i]}"; fi
    done <<< "$AP_X"
  done
  return "$rc"
}
check_14_0_app() {
  local f0=$N_FAIL d fpath rf base rows line idx nk tg hk kd av ik nm ndoc nf=0 na=0 nr=0 no=0 nmiss=0 nnr=0 nprj=0 x msg pre
  local typ name ns fz sk proj path ds dn sp mn rt so ov want i ri t k o_av o_ns o_n
  local -a files=() names=() kinds=()
  d="$ROOT/$APP_APPS_DIR"
  if [[ -d $d ]]; then mapfile -d '' -t files < <(find "$d" -mindepth 1 -maxdepth 1 -type f \( -name '*.yaml' -o -name '*.yml' \) -print0 | LC_ALL=C sort -z); fi
  for fpath in "${files[@]}"; do
    nf=$((nf + 1)); rf=$(rel "$fpath"); base=${fpath##*/}; base=${base%.*}
    if ! rows=$(yq -N "$YQ_DOCS" "$fpath" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
      fail "14.0 APP-app" "$rf: yq로 읽지 못했다 — 파일 결합을 판정할 수 없다(fail-closed)"
      continue
    fi
    ndoc=0; names=(); kinds=()
    while IFS="$YQ_SEP" read -r idx nk tg hk kd av ik nm; do
      [[ -n $idx ]] || continue
      if [[ $nk == scalar && $tg == '!!null' ]]; then continue; fi   # 빈 문서(주석뿐 · 끝의 ---)
      ndoc=$((ndoc + 1)); names+=("$nm"); kinds+=("$kd"$'\t'"$av")
    done <<< "$rows"
    if [[ $ndoc -ne 1 ]]; then
      fail "14.0 APP-app" "$rf: 문서 ${ndoc}개 — 파일 하나에 Application 문서 하나(directory source · 승인 관문이 파일 이름으로 prod Application을 알아본다)"
    else
      kd=${kinds[0]%%$'\t'*}; av=${kinds[0]#*$'\t'}
      [[ $kd == Application && $av =~ $RE_ARGO_API ]] || fail "14.0 APP-app" "$rf: kind '$kd'(apiVersion '$av') — Application(argoproj.io/…)만"
      [[ ${names[0]} == "$base" ]] || fail "14.0 APP-app" "$rf: metadata.name '${names[0]}' ≠ 파일 이름 '$base'(승인 관문이 파일 이름으로 prod Application을 알아본다)"
    fi
    # 앱 Application(이름 ^(.+)-(dev|prod)$) — 문서마다
    if ! rows=$(yq -N "$YQ_AP_APP" "$fpath" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
      fail "14.0 APP-app" "$rf: yq로 읽지 못했다 — Application의 꼴을 판정할 수 없다(fail-closed)"
      continue
    fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      t=${line//[!$YQ_SEP]/}
      if [[ ${line:0:1} != P || ${#t} -ne 12 ]]; then fail "14.0 APP-app" "$rf: 추출 행 모양 이상 — 판정할 수 없다(fail-closed)"; continue; fi
      IFS=$YQ_SEP read -r typ name ns fz sk proj path ds dn sp mn rt so <<< "$line"
      # (T075 보정 2026-11-18 — G1B-2) 이름과 무관하게: project dev/prod는 <pod>-<env> 이름(= 파일 이름 — 관문이 *-prod.yaml로 알아본다)만
      if [[ $proj == dev || $proj == prod ]]; then
        pre="^(.+)-${proj}\$"
        [[ $name =~ $pre ]] || fail "14.0 APP-app" "$rf Application/$name: spec.project '$proj'인데 이름 ≠ ^(.+)-$proj\$ — dev/prod 프로젝트는 <pod>-<env> 꼴 이름(= 파일 이름 · 승인 관문이 *-prod.yaml로 알아본다)만 쓸 수 있다"
        nprj=$((nprj + 1))
      fi
      [[ $name =~ ^(.+)-(dev|prod)$ ]] || continue
      ov=${BASH_REMATCH[2]}; na=$((na + 1)); x="$rf Application/$name"
      [[ $ns == argocd ]] || fail "14.0 APP-app" "$x: metadata.namespace '$ns' ≠ argocd"
      [[ $proj == "$ov" ]] || fail "14.0 APP-app" "$x: spec.project '$proj' ≠ $ov(앱 Application의 project는 env — platform · tests는 jt-*를 destination으로 가져 project 한 줄로 경계가 풀린다)"
      [[ $dn == false ]] || fail "14.0 APP-app" "$x: spec.destination.name 금지(server · namespace만)"
      want="{\"namespace\":\"jt-$ov\",\"server\":\"$APP_DEST_SERVER\"}"
      [[ $ds == "$want" ]] || fail "14.0 APP-app" "$x: spec.destination $ds ≠ $want"
      [[ $sk == "$APP_SPEC_KEYS" ]] || fail "14.0 APP-app" "$x: spec 키 [$sk] ≠ {destination, project, source, syncPolicy}"
      [[ $mn == false ]] || fail "14.0 APP-app" "$x: syncPolicy.managedNamespaceMetadata 금지(ns 소유 = platform-policies)"
      [[ $so != *CreateNamespace* ]] || fail "14.0 APP-app" "$x: syncOptions의 CreateNamespace 금지(ns 소유 = platform-policies)"
      [[ $rt == false ]] || fail "14.0 APP-app" "$x: syncPolicy.retry 금지(Degraded 경로는 머지 전 시드 · 게이트 출력으로 막는다)"
      if [[ $ov == dev ]]; then want=$APP_SYNC_DEV; else want=$APP_SYNC_PROD; fi
      [[ $sp == "$want" ]] || fail "14.0 APP-app" "$x: syncPolicy $sp ≠ $want"
      [[ $fz == "$APP_FINALIZERS" ]] || fail "14.0 APP-app" "$x: metadata.finalizers $fz ≠ $APP_FINALIZERS"
      # source.path 렌더 — namespaced 객체의 ns = jt-<env> · cluster 범위 객체 0
      path=${path%/}
      if [[ ! -d $ROOT/$path ]]; then nmiss=$((nmiss + 1)); continue; fi
      ri=''
      for ((i = 0; i < SRC_N; i++)); do
        if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == "$path" ]]; then ri=$i; break; fi
      done
      if [[ -z $ri || ${TOOL_OK[kustomize]:-0} != 1 ]]; then nnr=$((nnr + 1)); continue; fi
      if [[ -z ${AP_R["$ri obj"]+set} ]]; then
        if ap_extract "$ri" "$YQ_AP_OBJ" 'O=4'; then AP_R["$ri obj"]=$AP_X; else fail "14.0 APP-app" "${SRC_LABEL[$ri]}: $AP_XWHY — 판정할 수 없다(fail-closed)"; continue; fi
      fi
      ap_ckinds || true
      nr=$((nr + 1))
      while IFS=$YQ_SEP read -r t k o_av o_ns o_n; do
        [[ $t == O ]] || continue
        no=$((no + 1))
        ap_gk "$o_av" "$k"
        if [[ -n ${AP_CK[$AP_GK]:-} ]]; then
          fail "14.0 APP-app" "${SRC_LABEL[$ri]} $k/$o_ns/$o_n: cluster 범위 kind($(ap_gkshow "$AP_GK")) — 앱 렌더에 둘 수 없다(Application $name)"
        elif [[ $o_ns != "jt-$ov" ]]; then
          fail "14.0 APP-app" "${SRC_LABEL[$ri]} $k/$o_ns/$o_n: namespace '$o_ns' ≠ jt-$ov(Application $name의 source.path 렌더)"
        fi
      done <<< "${AP_R["$ri obj"]}"
    done <<< "$rows"
  done
  if [[ $nf -eq 0 ]]; then
    msg="$APP_APPS_DIR 파일 0개 — 대상 0"
  else
    msg="$APP_APPS_DIR 파일 ${nf}개: 문서 하나 · kind Application · metadata.name = 파일 이름 — 앱 Application ${na}개"
    if [[ $na -eq 0 ]]; then
      msg+="(대상 0)"
    else
      msg+=": 계약 꼴(namespace argocd · finalizer · project = env · destination · spec 키 · syncPolicy) · source.path 렌더 ${nr}개의 객체 ${no}개 ns = jt-<env> · cluster 범위 0"
    fi
    [[ $nmiss -eq 0 ]] || msg+=" · source.path 트리에 없음 ${nmiss}"
    [[ $nnr -eq 0 ]] || msg+=" · source.path 렌더 없음 ${nnr}(검사 1)"
    msg+=" · project dev/prod Application ${nprj}개 모두 이름 = ^(.+)-<project>\$"
  fi
  finish_group "14.0 APP-app" "$msg" "$f0"
}

ap_envbad() { # <env 이름> — 금지 env면 0(APP_ENV_FORBIDDEN · 접두 PG · 접미 _PROXY · 대소문자 무시 — ASCII)
  local LC_ALL=C u
  u=${1^^}
  [[ " ${APP_ENV_FORBIDDEN//$'\n'/ } " == *" $u "* || $u == "$APP_ENV_FORBIDDEN_PREFIX"* || $u == *"$APP_ENV_FORBIDDEN_SUFFIX" ]]
}
ap_presync() { # <hook 어노테이션 JSON> — 쉼표 토큰(공백 제거)에 PreSync가 있으면 0
  local t
  local -a toks=()
  ap_unjson "$1" || return 1
  IFS=',' read -r -a toks <<< "$AP_S"
  for t in "${toks[@]}"; do
    t=${t//[[:space:]]/}
    if [[ $t == PreSync ]]; then return 0; fi
  done
  return 1
}

# 14.1 APP-env — overlay 렌더의 pod 템플릿 컨테이너(init 포함). ①–③은 표에 없는 pod에도, ④는 pod 표의 pod에만 적용한다
check_14_1_env() {
  local f1=$N_FAIL i pod ov label nov=0 np=0 nc=0 line obj ns c x t name vk key pfx allowed want got where e
  local bad='금지(금지 env 목록 — 대소문자 무시 · 접두 PG · 접미 _PROXY)'
  local -a f=() vks=() migref=() ctrl=()
  local -A cms=() cmk=() effk=() tplk=() secs=() estgt=() esmp=() esht=() phook=() envn=() efrom=()
  for i in "${AP_OVL[@]}"; do
    ap_ovl "$i" || continue
    nov=$((nov + 1)); label=${SRC_LABEL[$i]}; pod=$AP_POD; ov=$AP_ENV
    if [[ -n ${AP_RERR[$i]:-} ]]; then fail "14.1 APP-env" "$label: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
    cms=(); cmk=(); effk=(); tplk=(); secs=(); estgt=(); esmp=(); esht=(); phook=(); envn=(); efrom=(); migref=(); ctrl=()
    # 렌더의 ConfigMap(이름 → data 키) · ExternalSecret(target Secret → template.data 키 · Merge거나 template이 없으면 data[].secretKey도) · Secret 객체
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      case ${f[0]} in
        M) cms[${f[1]}]=1 ;;
        K) cmk[${f[1]}]+="${f[2]} " ;;
      esac
    done <<< "${AP_R["$i cm"]:-}"
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == X ]] || continue
      t=${f[3]}; [[ $t != - ]] || t=${f[1]}   # target.name이 없으면 ES 이름(ESO 기본값)
      estgt[${f[1]}]=$t; esht[${f[1]}]=${f[4]}; esmp[${f[1]}]=${f[5]}; secs[$t]=1
    done <<< "${AP_R["$i es"]:-}"
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      t=${estgt[${f[1]}]:-${f[1]}}
      case ${f[0]} in
        T) tplk[$t]+="${f[2]} "; effk[$t]+="${f[2]} " ;;
        D) if [[ ${esmp[${f[1]}]:-} == Merge || ${esht[${f[1]}]:-} != true ]]; then effk[$t]+="${f[4]} "; fi ;;
      esac
    done <<< "${AP_R["$i es"]:-}"
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      if [[ ${f[0]} == O && ${f[1]} == Secret ]]; then secs[${f[4]}]=1; fi
    done <<< "${AP_R["$i obj"]:-}"
    # pod 템플릿 객체(hook) · 컨테이너 · 볼륨의 Secret
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      obj="${f[1]}/${f[2]}"
      case ${f[0]} in
        P) np=$((np + 1)); phook[$obj]=${f[3]} ;;
        C) nc=$((nc + 1)); ctrl+=("$obj"$'\t'"${f[4]}") ;;
        V) if [[ ${f[4]:-} == "$pod-migrate" ]]; then migref+=("$obj"$'\t'"volumes ${f[3]}"); fi ;;
      esac
    done <<< "${AP_R["$i pod"]:-}"
    # ① 실효 env 이름 · ② 렌더 밖 참조 · ③의 재료(env · envFrom의 <pod>-migrate 참조)
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      obj="${f[1]}/${f[2]}"; c=${f[3]}; ns=${AP_NS[$obj]:--}
      x="$label ${f[1]}/$ns/${f[2]} 컨테이너 $c"
      if [[ ${f[0]} == E ]]; then
        name=${f[4]}
        envn["$obj $c"]+="$name "
        if ap_envbad "$name"; then fail "14.1 APP-env" "$x: env 이름 '$name'(env[]) $bad"; fi
        vks=()
        if [[ -n ${f[5]:-} ]]; then IFS=',' read -r -a vks <<< "${f[5]}"; fi
        for vk in "${vks[@]}"; do
          case $vk in
            fieldRef|resourceFieldRef|configMapKeyRef|secretKeyRef) ;;
            *) fail "14.1 APP-env" "$x: env '$name' valueFrom.$vk 금지(fieldRef · resourceFieldRef · configMapKeyRef · secretKeyRef만)" ;;
          esac
        done
        if [[ ${f[6]} != - && -z ${cms[${f[6]}]:-} ]]; then
          fail "14.1 APP-env" "$x: env '$name' valueFrom.configMapKeyRef '${f[6]}' — 같은 렌더에 그 ConfigMap이 없다"
        fi
        if [[ ${f[7]} != - && -z ${secs[${f[7]}]:-} ]]; then
          fail "14.1 APP-env" "$x: env '$name' valueFrom.secretKeyRef '${f[7]}' — 같은 렌더에 그 Secret(ExternalSecret target)이 없다"
        fi
        if [[ ${f[7]} == "$pod-migrate" ]]; then migref+=("$obj"$'\t'"env secretKeyRef"); fi
      elif [[ ${f[0]} == F ]]; then
        efrom["$obj $c"]+="${efrom["$obj $c"]:+,}${f[5]}"
        pfx=${f[8]:-}
        if [[ ${f[6]} != - ]]; then
          if [[ -z ${cms[${f[6]}]:-} ]]; then
            fail "14.1 APP-env" "$x: envFrom configMapRef '${f[6]}' — 같은 렌더에 그 ConfigMap이 없다"
          else
            for key in ${cmk[${f[6]}]:-}; do
              if ap_envbad "$pfx$key"; then fail "14.1 APP-env" "$x: env 이름 '$pfx$key'(ConfigMap ${f[6]}) $bad"; fi
            done
          fi
        fi
        if [[ ${f[7]} != - ]]; then
          if [[ -z ${secs[${f[7]}]:-} ]]; then
            fail "14.1 APP-env" "$x: envFrom secretRef '${f[7]}' — 같은 렌더에 그 Secret(ExternalSecret target)이 없다"
          else
            for key in ${effk[${f[7]}]:-}; do
              if ap_envbad "$pfx$key"; then fail "14.1 APP-env" "$x: env 이름 '$pfx$key'(Secret ${f[7]}) $bad"; fi
            done
          fi
          if [[ ${f[7]} == "$pod-migrate" ]]; then migref+=("$obj"$'\t'"envFrom secretRef"); fi
        fi
      fi
    done <<< "${AP_R["$i env"]:-}"
    # ③ Secret <pod>-migrate 참조는 PreSync hook Job <pod>-migrate 안에만(kind 무관 — Pod · Deployment · StatefulSet · DaemonSet · CronJob · 다른 Job)
    for e in "${migref[@]}"; do
      obj=${e%%$'\t'*}; where=${e#*$'\t'}
      if [[ $obj == "Job/$pod-migrate" ]] && ap_presync "${phook[$obj]:-null}"; then continue; fi
      fail "14.1 APP-env" "$label ${obj%%/*}/${AP_NS[$obj]:--}/${obj#*/}: Secret '$pod-migrate' 참조($where) — PreSync hook Job $pod-migrate 밖이다"
    done
    # ④ 덮어쓰기 금지(pod 표) — envFrom = 표 · env[] 이름 ⊆ 표 · env[] · ConfigMap · ES template.data 키가 서로 겹치지 않는다
    [[ $AP_INTAB == 1 ]] || continue
    for e in "${ctrl[@]}"; do
      obj=${e%%$'\t'*}; c=${e#*$'\t'}
      x="$label ${obj%%/*}/${AP_NS[$obj]:--}/${obj#*/} 컨테이너 $c"
      if [[ $obj == "Job/$pod-migrate" ]]; then
        want="[{\"secretRef\":{\"name\":\"$pod-migrate\"}}]"; t="$pod-migrate"
      else
        want="[{\"configMapRef\":{\"name\":\"$pod-config\"}},{\"secretRef\":{\"name\":\"$pod-env\"}}]"; t="$pod-env"
      fi
      got="[${efrom["$obj $c"]:-}]"
      [[ $got == "$want" ]] || fail "14.1 APP-env" "$x: envFrom $got ≠ pod 표 $want(출처 · 순서 · prefix 없음 — 다른 출처가 ConfigMap · Secret 키를 덮는다)"
      allowed=${AP_ENVTAB["$pod ${obj%%/*} ${obj#*/} $c"]:-}
      for name in ${envn["$obj $c"]:-}; do
        [[ ",$allowed," == *",$name,"* ]] || fail "14.1 APP-env" "$x: env 이름 '$name' ∉ pod 표(${allowed:-∅ — 표에 없는 (워크로드, 컨테이너)})"
        if [[ " ${cmk[$pod-config]:-} " == *" $name "* ]]; then fail "14.1 APP-env" "$x: env 이름 '$name'이 ConfigMap $pod-config 키와 겹친다(덮어쓰기 금지)"; fi
        if [[ " ${tplk[$t]:-} " == *" $name "* ]]; then fail "14.1 APP-env" "$x: env 이름 '$name'이 Secret $t(ExternalSecret template.data) 키와 겹친다(덮어쓰기 금지)"; fi
      done
    done
    for key in ${cmk[$pod-config]:-}; do
      if [[ " ${tplk[$pod-env]:-} " == *" $key "* ]]; then
        fail "14.1 APP-env" "$label: ConfigMap $pod-config 키 '$key'이 Secret $pod-env(ExternalSecret template.data) 키와 겹친다(뒤 envFrom 출처가 덮는다)"
      fi
    done
  done
  if [[ $nc -eq 0 ]]; then
    finish_group "14.1 APP-env" "overlay 렌더 ${nov}개 · pod 템플릿 객체 ${np}개 · 컨테이너 0개 — 대상 0" "$f1"
  else
    finish_group "14.1 APP-env" "overlay 렌더 ${nov}개 · pod 템플릿 객체 ${np}개 · 컨테이너 ${nc}개: 금지 env 0 · 렌더 밖 ConfigMap·Secret 참조 0 · <pod>-migrate 참조는 PreSync Job <pod>-migrate 안에만 · envFrom · env[] = pod 표" "$f1"
  fi
}

# 14.2 APP-cm — (대상 없음 규칙) ConfigMap <pod>-config 하나 · 키 집합 · 값 꼴. 표에 없는 pod · env의 overlay 렌더가 객체를 가지면 FAIL(새 pod는 계약
#   pod 표에 행을 더하는 계약 변경으로 시작한다 — 계약은 이 문장을 「대상 없음 — 14.2 · 14.4에만」 항에 두고 코드는 정하지 않았다: 그 항의 첫 검사에 둔다)
check_14_2_cm() {
  local f2=$N_FAIL i pod ov label nov=0 nt=0 nz=0 npt ncm line x j k e want hasc hosts svc
  local -a f=() names=() miss=() extra=() els=()
  local -A val=() tag=() got=()
  for i in "${AP_OVL[@]}"; do
    ap_ovl "$i" || continue
    nov=$((nov + 1)); label=${SRC_LABEL[$i]}; pod=$AP_POD; ov=$AP_ENV
    if [[ -n ${AP_RERR[$i]:-} ]]; then fail "14.2 APP-cm" "$label: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
    if [[ $AP_INTAB != 1 ]]; then
      if [[ $AP_NOBJ -gt 0 ]]; then
        fail "14.2 APP-cm" "$label: pod 표에 없는 pod '$pod'(env '$ov') — overlay 렌더 객체 ${AP_NOBJ}개(새 pod는 계약 pod 표에 행을 더하는 계약 변경으로 시작한다)"
      fi
      continue
    fi
    npt=0
    while IFS= read -r line; do
      if [[ ${line:0:1} == P ]]; then npt=$((npt + 1)); fi
    done <<< "${AP_R["$i pod"]:-}"
    if [[ $npt -eq 0 ]]; then nz=$((nz + 1)); continue; fi
    nt=$((nt + 1))
    names=(); val=(); tag=(); got=(); hasc=0
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      if [[ ${f[0]} == M ]]; then
        names+=("${f[1]}")
        if [[ ${f[1]} == "$pod-config" ]]; then
          hasc=1
          els=()
          if [[ -n ${f[2]:-} ]]; then IFS=',' read -r -a els <<< "${f[2]}"; fi
          for k in "${els[@]}"; do got[$k]=binaryData; done
        fi
      elif [[ ${f[0]} == K && ${f[1]} == "$pod-config" ]]; then
        got[${f[2]}]=data; val[${f[2]}]=${f[3]}; tag[${f[2]}]=${f[4]}
      fi
    done <<< "${AP_R["$i cm"]:-}"
    ncm=${#names[@]}
    if [[ $hasc == 0 ]]; then fail "14.2 APP-cm" "$label: pod 템플릿 객체가 있는데 ConfigMap $pod-config 없음"; fi
    [[ $ncm -le 1 ]] || fail "14.2 APP-cm" "$label: ConfigMap ${ncm}개 — 정확히 $pod-config 하나"
    for k in "${names[@]}"; do
      [[ $k == "$pod-config" ]] || fail "14.2 APP-cm" "$label ConfigMap/${AP_NS[ConfigMap/$k]:--}/$k: 이름 ≠ $pod-config"
    done
    [[ $hasc == 1 ]] || continue
    x="$label ConfigMap/${AP_NS[ConfigMap/$pod-config]:--}/$pod-config"
    # 키 집합(data + binaryData) = pod 표
    miss=(); extra=()
    for k in ${AP_CMKEYS[$pod]}; do [[ ${got[$k]:-} == data ]] || miss+=("$k"); done
    for k in "${!got[@]}"; do
      if [[ ${got[$k]} != data || " ${AP_CMKEYS[$pod]} " != *" $k "* ]]; then extra+=("$k"); fi
    done
    if [[ ${#miss[@]} -gt 0 || ${#extra[@]} -gt 0 ]]; then
      fail "14.2 APP-cm" "$x: 키 집합 ≠ pod 표 — 빠짐 [$(ap_list "${miss[@]}")] 여분 [$(ap_list "${extra[@]}")]"
    fi
    for k in "${!val[@]}"; do
      j=${val[$k]}
      if [[ ${tag[$k]} != '!!str' ]]; then fail "14.2 APP-cm" "$x: $k 값이 문자열이 아니다(태그 ${tag[$k]})"; continue; fi
      if [[ $j == *PLACEHOLDER-* ]]; then fail "14.2 APP-cm" "$x: $k 값에 PLACEHOLDER- — 자리값이 남았다(overlay가 값을 넣지 않았다)"; fi
      case $k in
        ENV) [[ $j == "\"$ov\"" ]] || fail "14.2 APP-cm" "$x: ENV $j ≠ \"$ov\"" ;;
        ALLOWED_HOSTS)
          if ! ap_unjson "$j"; then fail "14.2 APP-cm" "$x: ALLOWED_HOSTS $j — 이스케이프가 든 값은 판정하지 않는다(fail-closed)"; continue; fi
          hosts=$AP_S; svc=0; els=()
          IFS=',' read -r -a els <<< "$hosts"
          for e in "${els[@]}"; do
            if [[ $e == *'*'* || $e == .* ]]; then fail "14.2 APP-cm" "$x: ALLOWED_HOSTS 원소 '$e' — '*' · '.'로 시작하는 원소 금지"; fi
            if [[ $e == "$pod.jt-$ov.svc" ]]; then svc=1; fi
          done
          [[ $svc == 1 ]] || fail "14.2 APP-cm" "$x: ALLOWED_HOSTS에 $pod.jt-$ov.svc 없음" ;;
        KAFKA_USERNAME)
          want=$pod; [[ $ov != dev ]] || want="dev-$pod"
          [[ $j == "\"$want\"" ]] || fail "14.2 APP-cm" "$x: KAFKA_USERNAME $j ≠ \"$want\"" ;;
        ADMIN_HOST|FORCE_SCRIPT_NAME)
          [[ $ov != dev || $j == '""' ]] || fail "14.2 APP-cm" "$x: dev인데 $k $j — 빈 값이어야 한다(admin 경로는 prod만)" ;;
        ACCESS_AUD_*)
          [[ $j =~ $RE_AP_AUD ]] || fail "14.2 APP-cm" "$x: $k 값이 꼴("'^$|^[0-9a-f]{64}$'")이 아니다 — Access 앱 AUD(64 hex) 또는 빈 값" ;;
        ACCESS_EXPECTED_CN)
          [[ $j =~ $RE_AP_CN ]] || fail "14.2 APP-cm" "$x: ACCESS_EXPECTED_CN 값이 꼴("'^[0-9a-f]{32}\.access$'")이 아니다 — Access 서비스 토큰 Client ID" ;;
      esac
    done
  done
  finish_group "14.2 APP-cm" "overlay 렌더 ${nov}개 중 pod 템플릿 객체 있음 ${nt}개: ConfigMap <pod>-config 하나 · 키 집합 = pod 표 · 값 꼴(PLACEHOLDER- 0 · ENV · ALLOWED_HOSTS · KAFKA_USERNAME · ACCESS_*) · 대상 없음 ${nz}개(대상 0)" "$f2"
}

# 14.3 APP-ingress — overlay 렌더의 Ingress(이름으로 m2m · admin을 나눈다) · traefik.io Middleware(pod 표의 pod만 — 표에 없는 pod는 14.2가 건다)
check_14_3_ingress() {
  local f3=$N_FAIL i pod ov label nov=0 ni=0 nm=0 na=0 nw=0 nmw line x cls alias hadmin host p pt want got hasc
  local -a f=() els=() pl=()
  local -A hosts=() mws=() ingi=()
  for i in "${AP_OVL[@]}"; do
    ap_ovl "$i" || continue
    nov=$((nov + 1)); label=${SRC_LABEL[$i]}; pod=$AP_POD; ov=$AP_ENV
    [[ $AP_INTAB == 1 ]] || continue
    if [[ -n ${AP_RERR[$i]:-} ]]; then fail "14.3 APP-ingress" "$label: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
    alias=${AP_ALIAS[$pod]}; hadmin=${AP_HADMIN[$pod]}
    # 그 pod ConfigMap의 ALLOWED_HOSTS
    hosts=(); hasc=0
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      if [[ ${f[0]} == M && ${f[1]} == "$pod-config" ]]; then hasc=1; fi
      if [[ ${f[0]} == K && ${f[1]} == "$pod-config" && ${f[2]} == ALLOWED_HOSTS ]] && ap_unjson "${f[3]}"; then
        els=()
        IFS=',' read -r -a els <<< "$AP_S"
        for host in "${els[@]}"; do hosts[$host]=1; done
      fi
    done <<< "${AP_R["$i cm"]:-}"
    # Middleware
    mws=(); nmw=0
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == W ]] || continue
      nw=$((nw + 1)); nmw=$((nmw + 1)); mws[${f[1]}]=1
      x="$label Middleware/${AP_NS[Middleware/${f[1]}]:--}/${f[1]}"
      [[ ${f[1]} == "$pod-strip" ]] || fail "14.3 APP-ingress" "$x: 이름 ≠ $pod-strip"
      [[ $ov == prod ]] || fail "14.3 APP-ingress" "$x: dev 렌더에 Middleware 금지(admin Ingress의 stripPrefix는 prod만)"
      [[ ${f[3]} == stripPrefix ]] || fail "14.3 APP-ingress" "$x: spec 키 [${f[3]}] ≠ {stripPrefix}"
      [[ ${f[4]} == "[\"/$pod\"]" ]] || fail "14.3 APP-ingress" "$x: stripPrefix.prefixes ${f[4]} ≠ [\"/$pod\"]"
    done <<< "${AP_R["$i mw"]:-}"
    [[ $nmw -le 1 ]] || fail "14.3 APP-ingress" "$label: Middleware ${nmw}개 — $pod-strip 하나만"
    # Ingress — I 행으로 분류하고 공통 조건을 본 뒤 R(host) · H(경로)
    ingi=()
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == I ]] || continue
      ni=$((ni + 1))
      x="$label Ingress/${AP_NS[Ingress/${f[1]}]:--}/${f[1]}"
      if [[ ${f[1]} == "$pod" ]]; then
        cls=m2m; nm=$((nm + 1))
      elif [[ ${f[1]} == "$pod-admin" ]]; then
        if [[ $ov != prod || $hadmin != yes ]]; then
          fail "14.3 APP-ingress" "$x: 이름 ${f[1]}(admin)은 prod에서만(has_admin)"
          continue
        fi
        cls=admin; na=$((na + 1))
      else
        fail "14.3 APP-ingress" "$x: 이름 — $pod(m2m) · $pod-admin(admin — prod · has_admin)만"
        continue
      fi
      ingi[${f[1]}]=$cls
      [[ ${f[2]} == '"traefik"' ]] || fail "14.3 APP-ingress" "$x: ingressClassName ${f[2]} ≠ \"traefik\""
      [[ ${f[3]} == '"websecure"' ]] || fail "14.3 APP-ingress" "$x: router.entrypoints ${f[3]} ≠ \"websecure\""
      [[ ${f[4]} == '"true"' ]] || fail "14.3 APP-ingress" "$x: router.tls ${f[4]} ≠ \"true\""
      [[ ${f[6]} == false ]] || fail "14.3 APP-ingress" "$x: 어노테이션 router.tls.options 금지(TLSOption은 플랫폼 기본값)"
      [[ ${f[7]} == false ]] || fail "14.3 APP-ingress" "$x: 어노테이션 router.priority 금지(다른 라우터를 앞지른다)"
      [[ ${f[8]} == false ]] || fail "14.3 APP-ingress" "$x: spec.tls 금지(인증서는 Traefik 쪽 설정이 정한다)"
      [[ ${f[9]} == false ]] || fail "14.3 APP-ingress" "$x: spec.defaultBackend 금지(host 없는 라우터)"
      if [[ $cls == admin ]]; then
        want="\"jt-prod-$pod-strip@kubernetescrd\""
        [[ ${f[5]} == "$want" ]] || fail "14.3 APP-ingress" "$x: router.middlewares ${f[5]} ≠ $want"
        [[ -n ${mws[$pod-strip]:-} ]] || fail "14.3 APP-ingress" "$x: 같은 렌더에 Middleware $pod-strip 없음"
      fi
    done <<< "${AP_R["$i ing"]:-}"
    if [[ ${#ingi[@]} -gt 0 && $hasc == 0 ]]; then
      fail "14.3 APP-ingress" "$label: ConfigMap $pod-config 없음 — Ingress host를 ALLOWED_HOSTS와 대조할 수 없다(fail-closed)"
    fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == R && -n ${ingi[${f[1]}]:-} ]] || continue
      x="$label Ingress/${AP_NS[Ingress/${f[1]}]:--}/${f[1]}"
      if [[ ${f[3]} != true ]]; then fail "14.3 APP-ingress" "$x: rules[${f[2]}] host 없음(host 없는 라우터)"; continue; fi
      if ! ap_unjson "${f[4]}"; then fail "14.3 APP-ingress" "$x: rules[${f[2]}] host ${f[4]} — 문자열로 읽지 못했다(fail-closed)"; continue; fi
      host=$AP_S
      if [[ ${ingi[${f[1]}]} == m2m ]]; then want="$alias-m2m-$ov.joshuatech.dev"; else want='admin.joshuatech.dev'; fi
      [[ $host == "$want" ]] || fail "14.3 APP-ingress" "$x: host \"$host\" ≠ $want"
      if [[ $hasc == 1 && -z ${hosts[$host]:-} ]]; then fail "14.3 APP-ingress" "$x: host \"$host\" ⊄ ConfigMap $pod-config ALLOWED_HOSTS"; fi
    done <<< "${AP_R["$i ing"]:-}"
    for p in "${!ingi[@]}"; do
      pl=()
      x="$label Ingress/${AP_NS[Ingress/$p]:--}/$p"
      while IFS= read -r line; do
        [[ -n $line ]] || continue
        IFS=$YQ_SEP read -r -a f <<< "$line"
        [[ ${f[0]} == H && ${f[1]} == "$p" ]] || continue
        if [[ ${f[5]} != "$pod" || ${f[6]} != http || ${f[7]} != false || ${f[8]} != false ]]; then
          fail "14.3 APP-ingress" "$x: rules[${f[2]}] 경로 ${f[3]} backend ≠ Service $pod 포트 이름 http"
        fi
        if ! ap_unjson "${f[3]}"; then fail "14.3 APP-ingress" "$x: 경로 ${f[3]} — 문자열로 읽지 못했다(fail-closed)"; continue; fi
        got=$AP_S
        if ! ap_unjson "${f[4]}"; then fail "14.3 APP-ingress" "$x: 경로 $got의 pathType ${f[4]} — 문자열로 읽지 못했다(fail-closed)"; continue; fi
        pt=$AP_S
        if [[ ${ingi[$p]} == m2m ]]; then
          pl+=("$got($pt)")
        elif [[ $pt != Prefix || ( $got != "/$pod/admin" && $got != "/$pod/static" ) ]]; then
          fail "14.3 APP-ingress" "$x: 경로 $got($pt) — {/$pod/admin, /$pod/static}(Prefix)만"
        fi
      done <<< "${AP_R["$i ing"]:-}"
      if [[ ${ingi[$p]} == m2m ]]; then
        got=$(printf '%s\n' "${pl[@]}" | LC_ALL=C sort | sed '/^$/d' | awk 'NR > 1 { printf " · " } { printf "%s", $0 }')
        want=$(printf '%s' "${AP_M2MP[$pod]}" | LC_ALL=C sort | sed '/^$/d' | awk 'NR > 1 { printf " · " } { printf "%s", $0 }')
        [[ $got == "$want" ]] || fail "14.3 APP-ingress" "$x: 경로 집합 [$got] ≠ pod 표 [$want]"
      fi
    done
  done
  if [[ $((ni + nw)) -eq 0 ]]; then
    finish_group "14.3 APP-ingress" "overlay 렌더 ${nov}개 · Ingress 0개(m2m 0 · admin 0) · Middleware 0개 — 대상 0" "$f3"
  else
    finish_group "14.3 APP-ingress" "overlay 렌더 ${nov}개 · Ingress ${ni}개(m2m ${nm} · admin ${na}) · Middleware ${nw}개 = pod 표(이름 · class · entrypoints · tls · backend · host · 경로 · stripPrefix)" "$f3"
  fi
}

# 14.4 APP-values — (대상 없음 규칙) ConfigMap 값 = pod 표의 env별 값 · 면제 상한 · 두 overlay가 모두 렌더될 때 dev = prod 복사(ACCESS_AUD_M2M · ACCESS_EXPECTED_CN).
#   dev ↔ prod 맞바꿈은 꼴이 같아 이 검사가 잡지 못한다(라이브 양성 탐침 — 계약 14.4 행)
check_14_4_values() {
  local f4=$N_FAIL i pod ov label nov=0 nt=0 nz=0 npair=0 npt line x k j spec want hasc e p
  local -a f=() miss=() extra=() els=()
  local -A val=() wset=() gset=() keep=()
  for i in "${AP_OVL[@]}"; do
    ap_ovl "$i" || continue
    nov=$((nov + 1)); label=${SRC_LABEL[$i]}; pod=$AP_POD; ov=$AP_ENV
    [[ $AP_INTAB == 1 ]] || continue
    if [[ -n ${AP_RERR[$i]:-} ]]; then fail "14.4 APP-values" "$label: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
    npt=0
    while IFS= read -r line; do
      if [[ ${line:0:1} == P ]]; then npt=$((npt + 1)); fi
    done <<< "${AP_R["$i pod"]:-}"
    if [[ $npt -eq 0 ]]; then nz=$((nz + 1)); continue; fi
    nt=$((nt + 1))
    val=(); hasc=0
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      if [[ ${f[0]} == M && ${f[1]} == "$pod-config" ]]; then hasc=1; fi
      if [[ ${f[0]} == K && ${f[1]} == "$pod-config" ]]; then val[${f[2]}]=${f[3]}; fi
    done <<< "${AP_R["$i cm"]:-}"
    if [[ $hasc == 0 ]]; then
      fail "14.4 APP-values" "$label: pod 템플릿 객체가 있는데 ConfigMap $pod-config 없음 — 값을 판정할 수 없다(fail-closed)"
      continue
    fi
    x="$label ConfigMap/${AP_NS[ConfigMap/$pod-config]:--}/$pod-config"
    for k in ${AP_CMKEYS[$pod]}; do
      spec=${AP_CMSPEC["$pod $ov $k"]}
      if [[ -z ${val[$k]+set} ]]; then fail "14.4 APP-values" "$x: $k 없음(pod 표 $ov)"; continue; fi
      j=${val[$k]}
      case $spec in
        =*)
          want=${spec#=}
          [[ $j == "\"$want\"" ]] || fail "14.4 APP-values" "$x: $k $j ≠ pod 표($ov) \"$want\"" ;;
        '~aud')
          [[ $j =~ $RE_AP_AUD_SET ]] || fail "14.4 APP-values" "$x: $k $j — 빈 값이 아니고 꼴 "'^[0-9a-f]{64}$'"이어야 한다(pod 표 $ov)" ;;
        '~cn')
          [[ $j =~ $RE_AP_CN ]] || fail "14.4 APP-values" "$x: $k $j — 빈 값이 아니고 꼴 "'^[0-9a-f]{32}\.access$'"이어야 한다(pod 표 $ov)" ;;
        @*)
          wset=(); gset=(); miss=(); extra=(); els=()
          IFS=',' read -r -a els <<< "${spec#@}"
          for e in "${els[@]}"; do wset[$e]=1; done
          if ! ap_unjson "$j"; then fail "14.4 APP-values" "$x: $k $j — 이스케이프가 든 값은 판정하지 않는다(fail-closed)"; continue; fi
          els=()
          IFS=',' read -r -a els <<< "$AP_S"
          for e in "${els[@]}"; do gset[$e]=1; done
          for e in "${!wset[@]}"; do [[ -n ${gset[$e]:-} ]] || miss+=("$e"); done
          for e in "${!gset[@]}"; do [[ -n ${wset[$e]:-} ]] || extra+=("$e"); done
          if [[ ${#miss[@]} -gt 0 || ${#extra[@]} -gt 0 ]]; then
            fail "14.4 APP-values" "$x: $k 원소 집합 ≠ pod 표($ov) — 빠짐 [$(ap_list "${miss[@]}")] 여분 [$(ap_list "${extra[@]}")]"
          fi ;;
        *) fail "14.4 APP-values" "$x: $k — pod 표의 값 표기 '$spec'를 읽지 못했다(표 오류 · fail-closed)" ;;
      esac
    done
    # 면제 상한 — JT_PLACEHOLDER_EXEMPT 원소 ⊆ 코드 상수
    if [[ -n ${val[JT_PLACEHOLDER_EXEMPT]+set} ]] && ap_unjson "${val[JT_PLACEHOLDER_EXEMPT]}"; then
      els=()
      IFS=',' read -r -a els <<< "$AP_S"
      for e in "${els[@]}"; do
        [[ ",${AP_EXMAX[$pod]:-}," == *",$e,"* ]] || fail "14.4 APP-values" "$x: JT_PLACEHOLDER_EXEMPT 원소 '$e' — 면제 상한 {${AP_EXMAX[$pod]//,/, }} 밖(게이트 2의 면제는 이 셋을 넘지 않는다)"
      done
    fi
    keep["$pod $ov ACCESS_AUD_M2M"]=${val[ACCESS_AUD_M2M]:-}; keep["$pod $ov ACCESS_EXPECTED_CN"]=${val[ACCESS_EXPECTED_CN]:-}
    keep["$pod $ov"]=1
  done
  for p in "${!AP_ALIAS[@]}"; do
    [[ -n ${keep["$p dev"]:-} && -n ${keep["$p prod"]:-} ]] || continue
    npair=$((npair + 1))
    for k in ACCESS_AUD_M2M ACCESS_EXPECTED_CN; do
      j=${keep["$p dev $k"]}
      if [[ -n $j && $j != '""' && $j == "${keep["$p prod $k"]}" ]]; then
        fail "14.4 APP-values" "apps/$p/overlays/{dev,prod} ConfigMap $p-config: $k dev = prod(같은 값 복사 — Access 앱 · 서비스 토큰은 env마다 다르다)"
      fi
    done
  done
  finish_group "14.4 APP-values" "overlay 렌더 ${nov}개 중 pod 템플릿 객체 있음 ${nt}개: ConfigMap 값 = pod 표(env별) · 면제 상한 · dev ≠ prod ${npair}쌍 · 대상 없음 ${nz}개(대상 0)" "$f4"
}

# 14.5 APP-hook — apps/** · platform/policies/tests/**(원본 + 렌더)의 hook 허용 목록
check_14_5_hook() {
  local f5=$N_FAIL i p pod line x nf=0 nr=0 nh=0 s t ok k
  local -a f=() toks=() hk=()
  for ((i = 0; i < SRC_N; i++)); do
    p=${SRC_PATH[$i]}
    [[ $p == apps/* || $p == platform/policies/tests || $p == platform/policies/tests/* ]] || continue
    if ! ap_extract "$i" "$YQ_AP_HOOK" 'A=5'; then fail "14.5 APP-hook" "${SRC_LABEL[$i]}: $AP_XWHY — 판정할 수 없다(fail-closed)"; continue; fi
    pod=''
    if [[ $p =~ ^apps/([^/]+) ]]; then pod=${BASH_REMATCH[1]}; fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      if [[ ${SRC_KIND[$i]} == rendered ]]; then nr=$((nr + 1)); else nf=$((nf + 1)); fi
      x="${SRC_LABEL[$i]} ${f[1]}/${f[2]}"
      if [[ ${f[5]} != '[]' ]]; then
        s=${f[5]#[}; s=${s%]}; hk=()
        IFS=',' read -r -a hk <<< "$s"
        for k in "${hk[@]}"; do k=${k//\"/}; fail "14.5 APP-hook" "$x: 어노테이션 '$k' 금지(helm.sh/hook — Argo CD가 helm hook을 hook으로 읽는다)"; done
      fi
      [[ ${f[3]} == true ]] || continue
      if [[ $p == platform/policies/tests || $p == platform/policies/tests/* ]]; then fail "14.5 APP-hook" "$x: platform/policies/tests의 hook 금지(허용 0)"; continue; fi
      ok=0
      if ap_unjson "${f[4]}"; then
        ok=1; toks=()
        IFS=',' read -r -a toks <<< "$AP_S"
        if [[ ${#toks[@]} -eq 0 || $AP_S == *, ]]; then ok=0; fi
        for t in "${toks[@]}"; do t=${t//[[:space:]]/}; [[ $t == PreSync ]] || ok=0; done
      fi
      if [[ $ok == 0 ]]; then
        fail "14.5 APP-hook" "$x: argocd.argoproj.io/hook ${f[4]} — 쉼표 토큰 집합 ≠ {PreSync}(빈 토큰 · 다른 값 · 대소문자 변형 금지)"
        continue
      fi
      if [[ ( ${f[1]} == ExternalSecret || ${f[1]} == Job ) && ${f[2]} == "$pod-migrate" ]]; then
        nh=$((nh + 1))
      else
        fail "14.5 APP-hook" "$x: PreSync hook은 ExternalSecret $pod-migrate · Job $pod-migrate만"
      fi
    done <<< "$AP_X"
  done
  finish_group "14.5 APP-hook" "apps/** · platform/policies/tests/** 객체 $((nf + nr))개(원본 $nf · 렌더 $nr): helm.sh/hook 0 · argocd hook = PreSync뿐 — ExternalSecret · Job <pod>-migrate ${nh}개" "$f5"
}

# 14.6 APP-image — overlay 렌더의 모든 pod 템플릿 컨테이너(init 포함)의 image(대상 없음 규칙 밖 — 있는 객체마다)
check_14_6_image() {
  local f6=$N_FAIL i pod label nov=0 nc=0 line
  local -a f=()
  for i in "${AP_OVL[@]}"; do
    ap_ovl "$i" || continue
    nov=$((nov + 1)); label=${SRC_LABEL[$i]}; pod=$AP_POD
    if [[ -n ${AP_RERR[$i]:-} ]]; then fail "14.6 APP-image" "$label: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == C ]] || continue
      nc=$((nc + 1))
      if [[ ! ${f[5]} =~ $RE_AP_IMG || ${BASH_REMATCH[1]} != "$pod" ]]; then
        fail "14.6 APP-image" "$label ${f[1]}/${AP_NS[${f[1]}/${f[2]}]:--}/${f[2]} 컨테이너 ${f[4]}: image ${f[5]} ≠ ghcr.io/joshua92y/$pod@sha256:<64 hex>(태그 병기 · 다른 저장소 · 이름만 금지)"
      fi
    done <<< "${AP_R["$i pod"]:-}"
  done
  if [[ $nc -eq 0 ]]; then
    finish_group "14.6 APP-image" "overlay 렌더 ${nov}개 · 컨테이너 0개 — 대상 0" "$f6"
  else
    finish_group "14.6 APP-image" "overlay 렌더 ${nov}개 · 컨테이너 ${nc}개 모두 ghcr.io/joshua92y/<pod>@sha256:<64 hex>" "$f6"
  fi
}

# 14.7 APP-kinds — overlay 렌더의 객체 kind = AppProject dev/prod 허용 목록 8종(group 포함 — 13.7과 같은 표) · Secret · Service 노출 금지
check_14_7_kinds() {
  local f7=$N_FAIL i label nov=0 no=0 nsvc=0 line x
  local -a f=()
  for i in "${AP_OVL[@]}"; do
    ap_ovl "$i" || continue
    nov=$((nov + 1)); label=${SRC_LABEL[$i]}
    if [[ -n ${AP_RERR[$i]:-} ]]; then fail "14.7 APP-kinds" "$label: ${AP_RERR[$i]} — 판정할 수 없다(fail-closed)"; continue; fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == O ]] || continue
      no=$((no + 1)); x="$label ${f[1]}/${f[3]}/${f[4]}"
      ap_gk "${f[2]}" "${f[1]}"
      if [[ $AP_GK == /Secret ]]; then
        fail "14.7 APP-kinds" "$x: kind Secret 금지(Secret 값은 ExternalSecret으로만 — 저장소에 두지 않는다)"
      elif [[ " $APP_KIND_WHITELIST " != *" $AP_GK "* ]]; then
        fail "14.7 APP-kinds" "$x: kind $(ap_gkshow "$AP_GK") ∉ AppProject dev/prod 허용 목록(group 포함 — 목록 밖 kind는 sync가 실패한다)"
      fi
    done <<< "${AP_R["$i obj"]:-}"
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      [[ ${f[0]} == S ]] || continue
      nsvc=$((nsvc + 1)); x="$label Service/${AP_NS[Service/${f[1]}]:--}/${f[1]}"
      [[ -z ${f[2]:-} || ${f[2]} == ClusterIP ]] || fail "14.7 APP-kinds" "$x: Service type '${f[2]}' ≠ ClusterIP"
      [[ ${f[3]} == false ]] || fail "14.7 APP-kinds" "$x: externalIPs 금지"
      [[ ${f[4]} == false ]] || fail "14.7 APP-kinds" "$x: loadBalancerIP 금지"
      [[ ${f[5]} == 0 ]] || fail "14.7 APP-kinds" "$x: nodePort 금지"
    done <<< "${AP_R["$i svc"]:-}"
  done
  if [[ $no -eq 0 ]]; then
    finish_group "14.7 APP-kinds" "overlay 렌더 ${nov}개 · 객체 0개 — 대상 0" "$f7"
  else
    finish_group "14.7 APP-kinds" "overlay 렌더 ${nov}개 · 객체 ${no}개 모두 AppProject dev/prod 허용 목록 8종 · Secret 0 · Service ${nsvc}개 ClusterIP(externalIPs · loadBalancerIP · nodePort 0)" "$f7"
  fi
}

ap_kremote() { # <항목> — kustomize 5.8.1이 원격으로 읽는 꼴이면 0(api/internal/git/repospec.go NewRepoSpecFromURL · loader/fileloader.go Load).
  #   대소문자 무시: git:: 접두(벗겨 읽는다) · ssh:// · https:// · http:// · file:// · <user>@(^[A-Za-z][A-Za-z0-9-]*@ — scp 꼴) · github.com/ · github.com:.
  #   그 밖에 ://가 든 것 · git@가 든 것 · 절대 경로 · : 이나 @가 든 것(로컬 경로에 쓰지 않는 글자 — 꼴의 변형을 하나씩 열거하지 않는다)도 원격으로 본다.
  #   이 열거가 빠뜨린 꼴은 실재 경로 판정(14.8 ③)이 잡는다 — 원격 꼴은 저장소 안에 실재하지 않는다
  local LC_ALL=C s=$1 l
  l=${s,,}
  if [[ $l == git::* ]]; then l=${l#git::}; fi
  [[ $l == ssh://* || $l == https://* || $l == http://* || $l == file://* || $l == github.com/* || $l == github.com:* ]] && return 0
  [[ $l =~ ^[a-z][a-z0-9-]*@ ]] && return 0
  [[ $l == *://* || $l == *git@* || $l == *github.com/* || $l == /* || $l == *:* || $l == *@* ]] && return 0
  return 1
}

ap_pdisp() { # <경로 JSON(yq path | to_json)> → 전역 AP_S = 사람용(patches[0].target 꼴 · 뿌리는 빈 글자). 표시용이다 — 판정은 JSON 글자로 한다
  local j=$1 s=''
  j=${j#[}; j=${j%]}
  while [[ -n $j ]]; do
    if [[ $j =~ ^\"(([^\"\\]|\\.)*)\"(,|$) ]]; then
      s+=".${BASH_REMATCH[1]}"; j=${j:${#BASH_REMATCH[0]}}
    elif [[ $j =~ ^([0-9]+)(,|$) ]]; then
      s+="[${BASH_REMATCH[1]}]"; j=${j:${#BASH_REMATCH[0]}}
    else
      s+="?$j"; break
    fi
  done
  AP_S=${s#.}
}
AP_SHN=0
# 14.8(tests 범위) · 14.9(앱) — kustomization 한 파일의 모양(계약 「표 밖 새 검사 셋」 14.9 「모든 깊이」 · 14.8 행의 tests 문장 — 재검토 G1B-4 · G1A-8).
#   YQ_KUST_TREE 행으로 ① 최상위 키(base = 정확히 APP_KUST_BASE_KEYS · overlay ⊆ APP_KUST_OVERLAY_KEYS · tests ⊆ APP_TESTS_KUST_KEYS — 키 글자 그대로)
#   ② 맵 · 목록이 올 수 있는 자리(앱 = resources · images · images[] · patches · patches[] · patches[].target / tests = resources) — 그 밖의 맵 · 목록
#   FAIL ③ 그 자리의 키(images[] ⊆ APP_KUST_IMAGE_KEYS · patches[] ⊆ APP_KUST_PATCH_KEYS · patches[].target ⊆ APP_KUST_TARGET_KEYS — 철자 정확히 ·
#   같은 맵의 중복 키 FAIL) ④ resources[] 항목 = 문자열(!!str 스칼라)을 본다. 별칭 · 병합 키 · 태그는 11.7이 FAIL로 센다(여기서는 집합 밖 키로만 드러난다).
#   <코드> <rk> <파일> <종류: base | overlay | tests> — FAIL만 찍고 본 노드 수를 AP_SHN에 둔다
ap_kust_shape() {
  local code=$1 rk=$2 kf=$3 sk=$4 out line d p k rx pd kset what ok
  local -a f=() keys=() miss=() extra=()
  local -A seen=()
  AP_SHN=0
  if ! out=$(yq_lines "$YQ_KUST_TREE" "$kf" 2>/dev/null); then
    fail "$code" "$rk: yq로 읽지 못했다 — 키 · 모양을 판정할 수 없다(fail-closed)"
    return 0
  fi
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    IFS=$YQ_SEP read -r -a f <<< "$line"
    d=${f[1]:-0}; p=${f[2]:-}
    rx=$rk; [[ $d == 0 ]] || rx="$rk(문서 $((d + 1)))"
    case ${f[0]} in
      C)
        [[ $p != '[]' ]] || continue
        AP_SHN=$((AP_SHN + 1))
        ap_pdisp "$p"; pd=$AP_S
        case ${f[3]:-} in
          map|seq)
            ok=0
            if [[ ${f[3]} == seq && $p == '["resources"]' ]]; then ok=1; fi
            if [[ $sk != tests ]]; then
              if [[ ${f[3]} == seq && ( $p == '["images"]' || $p == '["patches"]' ) ]]; then ok=1; fi
              if [[ ${f[3]} == map && ( $p =~ ^\[\"(images|patches)\",[0-9]+\]$ || $p =~ ^\[\"patches\",[0-9]+,\"target\"\]$ ) ]]; then ok=1; fi
            fi
            if [[ $ok == 0 ]]; then
              if [[ ${f[3]} == map ]]; then what='맵'; else what='목록'; fi
              if [[ $sk == tests ]]; then
                fail "$code" "$rx: $pd — 이 자리의 $what 금지(platform/policies/tests/** kustomization의 맵 · 목록 자리 = resources 하나 — 새 자리는 계약 14.8 줄을 먼저 고친다)"
              else
                fail "$code" "$rx: $pd — 이 자리의 $what 금지(앱 kustomization의 맵 · 목록 자리 = resources · images · images[] · patches · patches[] · patches[].target — 새 자리는 계약 14.9 줄을 먼저 고친다)"
              fi
            fi ;;
          scalar)
            if [[ $p =~ ^\[\"resources\",[0-9]+\]$ && ${f[4]:-} != '!!str' ]]; then
              fail "$code" "$rx: $pd — resources 항목이 문자열이 아니다(태그 ${f[4]:-?})"
            fi ;;
        esac ;;
      Y)
        if [[ $p == '[]' ]]; then
          if ap_unjson "${f[3]:-}"; then keys+=("$AP_S"); else keys+=("${f[3]:-?}"); fi
          continue
        fi
        if [[ $sk == tests ]]; then continue; fi   # tests 범위는 뿌리 밖 맵이 없다(그 맵은 C 행이 FAIL로 센다)
        if [[ $p =~ ^\[\"images\",[0-9]+\]$ ]]; then kset=$APP_KUST_IMAGE_KEYS
        elif [[ $p =~ ^\[\"patches\",[0-9]+\]$ ]]; then kset=$APP_KUST_PATCH_KEYS
        elif [[ $p =~ ^\[\"patches\",[0-9]+,\"target\"\]$ ]]; then kset=$APP_KUST_TARGET_KEYS
        else continue   # 허용하지 않는 자리의 맵 — C 행이 FAIL로 센다
        fi
        ap_pdisp "$p"; pd=$AP_S
        if [[ ${f[4]:-} != '!!str' ]] || ! ap_unjson "${f[3]:-}"; then
          fail "$code" "$rx: $pd 키 ${f[3]:-?}(태그 ${f[4]:-?}) — 문자열 키가 아니거나 이스케이프가 든 키(fail-closed)"
          continue
        fi
        k=$AP_S
        if [[ -n ${seen["$d|$p|$k"]:-} ]]; then fail "$code" "$rx: $pd 키 '$k' 중복"; fi
        seen["$d|$p|$k"]=1
        [[ " $kset " == *" $k "* ]] || fail "$code" "$rx: $pd 키 '$k' ∉ {${kset// /, }}(철자 정확히 — 새 키는 계약 14.9 줄을 먼저 고친다)" ;;
      *) fail "$code" "$rk: yq 추출 행을 해석할 수 없다(종류 '${f[0]:0:12}') — fail-closed" ;;
    esac
  done <<< "$out"
  miss=(); extra=()
  case $sk in
    base)
      for k in $APP_KUST_BASE_KEYS; do [[ " ${keys[*]} " == *" $k "* ]] || miss+=("$k"); done
      for k in "${keys[@]}"; do [[ " $APP_KUST_BASE_KEYS " == *" $k "* ]] || extra+=("$k"); done
      if [[ ${#miss[@]} -gt 0 || ${#extra[@]} -gt 0 ]]; then
        fail "$code" "$rk: 최상위 키 ≠ base 키 {${APP_KUST_BASE_KEYS// /, }} — 빠짐 [$(ap_list "${miss[@]}")] 여분 [$(ap_list "${extra[@]}")](새 키는 계약 14.9 줄을 먼저 고친다)"
      fi ;;
    overlay)
      for k in "${keys[@]}"; do
        [[ " $APP_KUST_OVERLAY_KEYS " == *" $k "* ]] \
          || fail "$code" "$rk: 키 '$k' ∉ overlay 허용 키 {${APP_KUST_OVERLAY_KEYS// /, }}(새 키는 계약 14.9 줄을 먼저 고친다)"
      done ;;
    tests)
      for k in "${keys[@]}"; do
        [[ " $APP_TESTS_KUST_KEYS " == *" $k "* ]] \
          || fail "$code" "$rk: 키 '$k' ∉ tests 허용 키 {${APP_TESTS_KUST_KEYS// /, }}(platform/policies/tests/** — 재검토 G1A-8 · 새 키는 계약 14.8 줄을 먼저 고친다)"
      done ;;
  esac
  return 0
}

# 14.8 APP-remote — apps/** · platform/policies/tests/**의 kustomization(원본) 경로 항목: 원격 꼴 · 역슬래시 · 제어 문자 · 저장소 안 실재 경로가 아님 ·
#   인라인 generator · transformer · validator 금지 · (apps/**) 경로 가둠 — prod overlay · base의 렌더가 관문 안 파일(그 디렉터리의 파일 · overlay의
#   ../../base)로만 만들어지게 한다(계약 14.8 행 · UD-14 관문 완결 · T075 보정 2026-11-18 — GP-1 리뷰 G1A-1 · G1A-2 · G1B-3) · (platform/policies/tests/**
#   — 재검토 G1A-8) 최상위 키 ⊆ APP_TESTS_KUST_KEYS · resources[] 문자열 · 그 밖 자리의 맵 · 목록 금지(ap_kust_shape — 같은 디렉터리 transformer 설정
#   파일 안의 path · helmCharts[].valuesFile · 중첩 철자 변형이 원격을 끌어왔다: 항목 판정으로는 닫히지 않는 자리를 없앤다) · (마지막 재검토 G1B-6)
#   항목 = 같은 디렉터리의 파일(하위 디렉터리 · 디렉터리 항목 · 그 밖으로 풀리는 항목 FAIL — ⑤). 읽는 키는 소문자 정본 철자뿐이다 — 철자
#   변형(최상위 · 중첩)은 11.7이 건다
check_14_8_remote() {
  local f8=$N_FAIL kf rk kdir scope pod out line item r na=0 nt=0 nitems=0 ninl=0 rule yk
  local ovr='overlay 항목은 같은 디렉터리의 파일 또는 정확히 ../../base뿐(하위 디렉터리 금지)' bsr='base 항목은 같은 디렉터리의 파일뿐(하위 디렉터리 금지)'
  local tsr='tests 항목은 같은 디렉터리의 파일뿐(하위 디렉터리 · 디렉터리 항목 · 그 밖으로 풀리는 항목 금지 — 디렉터리 항목은 키 검사가 열지 않는 루트 tests/ 아래 kustomization도 끌어온다 · 마지막 재검토 G1B-6)'
  local -a f=()
  for kf in "${KUST_FILES[@]}"; do
    rk=$(rel "$kf"); kdir=${rk%/*}
    if [[ $rk == apps/* ]]; then scope=apps; elif [[ $rk == platform/policies/tests/* ]]; then scope=tests; else continue; fi
    if [[ $scope == apps ]]; then na=$((na + 1)); else nt=$((nt + 1)); ap_kust_shape "14.8 APP-remote" "$rk" "$kf" tests; fi
    if ! out=$(yq_lines "$YQ_AP_KPATHS" "$kf" 2>/dev/null); then
      fail "14.8 APP-remote" "$rk: yq로 풀어 읽지 못했다(맵이 아닌 문서 · 풀 수 없는 앵커 등) — 경로 항목을 판정할 수 없다(fail-closed)"
      continue
    fi
    pod=''; rule=''
    if [[ $scope == apps ]]; then
      if [[ ! $kdir =~ ^apps/([^/]+) ]]; then
        fail "14.8 APP-remote" "$rk: apps/ 바로 아래 kustomization — pod를 정할 수 없다(경로 가둠 판정 불가 · fail-closed)"
        continue
      fi
      pod=${BASH_REMATCH[1]}
      if [[ $kdir =~ ^apps/[^/]+/overlays/[^/]+$ ]]; then rule=overlay; elif [[ $kdir =~ ^apps/[^/]+/base$ ]]; then rule=base; fi
    fi
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      IFS=$YQ_SEP read -r -a f <<< "$line"
      case ${f[0]} in
        K)
          if [[ $scope == apps && ${f[1]} == true ]]; then fail "14.8 APP-remote" "$rk: helmCharts 금지(apps/** — 차트 렌더는 경로 가둠 밖의 매니페스트를 만든다)"; fi
          if [[ $scope == apps && ${f[2]} == true ]]; then fail "14.8 APP-remote" "$rk: secretGenerator 금지(apps/** — Secret 값은 ExternalSecret으로만)"; fi ;;
        N) fail "14.8 APP-remote" "$rk: ${f[1]} 값이 목록이 아니다(태그 ${f[2]:-?}) — 경로 항목을 판정할 수 없다(fail-closed)" ;;
        L)
          nitems=$((nitems + 1))
          yk=${f[3]:--}
          # ④ 인라인 항목 — 판정은 구조다(항목 문자열을 YAML로 읽은 노드 종류 · 줄바꿈 여부로 가르지 않는다 — G1A-2 · G1B-3)
          case ${f[1]} in
            generators|transformers|validators)
              if [[ $yk != scalar ]]; then
                fail "14.8 APP-remote" "$rk: ${f[1]} 항목이 인라인 설정이다(YAML로 읽으면 $yk) — 인라인 ${f[1]} 금지(kustomize가 그 설정을 그대로 쓴다: PatchTransformer의 path 등이 원격 내용을 끌어온다 — 파일 경로로만)"
                continue
              fi ;;
            patchesStrategicMerge)
              if [[ $yk == map ]]; then ninl=$((ninl + 1)); continue; fi   # 인라인 전략 병합 패치(맵) — 경로가 아니다
              if [[ $yk != scalar ]]; then
                fail "14.8 APP-remote" "$rk: patchesStrategicMerge 항목이 경로(스칼라)도 인라인 패치(맵)도 아니다($yk) — 판정할 수 없다(fail-closed)"
                continue
              fi ;;
          esac
          # ② JSON 이스케이프가 든 항목(역슬래시 · 제어 문자 · 따옴표 — 역슬래시는 Windows에서 경로 구분자다)과 문자열이 아닌 항목
          if ! ap_unjson "${f[2]}"; then
            fail "14.8 APP-remote" "$rk: ${f[1]} 항목 ${f[2]} — 문자열 경로가 아니거나 역슬래시 · 제어 문자 · 따옴표가 들었다(OS마다 다르게 읽는다 — fail-closed)"
            continue
          fi
          item=$AP_S
          if [[ ${f[1]} == *.files && $item == *=* ]]; then item=${item#*=}; fi   # generator files의 key=path
          # ① 원격 꼴(kustomize 5.8.1 판정 — ap_kremote)
          if ap_kremote "$item"; then
            fail "14.8 APP-remote" "$rk: ${f[1]} '$item' — 원격 ref 금지(kustomize 5.8.1이 원격으로 읽는 꼴 — git:: · ssh/https/http/file:// · <user>@ · github.com/ · github.com: — 대소문자 무시 · 또는 : · @ · 절대 경로)"
            continue
          fi
          r=$(norm_rel "$kdir" "$item")
          if [[ -z $r ]]; then
            fail "14.8 APP-remote" "$rk: ${f[1]} '$item' — 저장소 밖으로 풀린다(fail-closed)"
            continue
          fi
          if [[ $scope == apps ]]; then
            if [[ $r != "apps/$pod" && $r != "apps/$pod/"* ]]; then
              fail "14.8 APP-remote" "$rk: ${f[1]} '$item'(→ $r) — apps/$pod/ 밖으로 풀린다(경로 가둠)"
              continue
            fi
            if [[ $rule == overlay && $item != ../../base ]] && ! [[ ${r%/*} == "$kdir" && -f $ROOT/$r ]]; then
              fail "14.8 APP-remote" "$rk: ${f[1]} '$item' — $ovr"
              continue
            fi
            if [[ $rule == base ]] && ! [[ ${r%/*} == "$kdir" && -f $ROOT/$r ]]; then
              fail "14.8 APP-remote" "$rk: ${f[1]} '$item' — $bsr"
              continue
            fi
          fi
          # ③ 저장소 안의 실재 경로(원격 꼴 열거에 기대지 않는다 — kustomize는 파일로 읽지 못한 항목을 원격 ref로 다시 읽는다 · G1A-1)
          if [[ ! -e $ROOT/$r ]]; then
            fail "14.8 APP-remote" "$rk: ${f[1]} '$item'(→ $r) — 저장소 안의 실재 경로가 아니다(kustomize는 파일로 읽지 못한 항목을 원격 ref로 다시 읽는다 — 원격 꼴 열거에 기대지 않는다)"
            continue
          fi
          # ⑤ (platform/policies/tests/** — 마지막 재검토 G1B-6) 항목 = 같은 디렉터리의 파일(apps base 판정과 같은 꼴). 실재 판정 뒤에 둔다 — 없는 항목은
          #   ③의 말로 드러난다. 디렉터리 항목은 KUST_FILES가 열지 않는 자리(루트 tests/ · */charts/*)의 kustomization을 tests 렌더로 끌어올 수 있었다
          if [[ $scope == tests ]] && ! [[ ${r%/*} == "$kdir" && -f $ROOT/$r ]]; then
            fail "14.8 APP-remote" "$rk: ${f[1]} '$item'(→ $r) — $tsr"
          fi ;;
        *) fail "14.8 APP-remote" "$rk: yq 추출 행을 해석할 수 없다(종류 '${f[0]:0:12}') — fail-closed" ;;
      esac
    done <<< "$out"
  done
  finish_group "14.8 APP-remote" "kustomization $((na + nt))개(apps/** $na · platform/policies/tests/** $nt) · 경로 항목 ${nitems}개: 원격 ref 0 · apps/** 경로 가둠(overlay = 같은 디렉터리 파일 + ../../base · base = 같은 디렉터리 파일) · apps/** helmCharts · secretGenerator 0 · 모두 저장소 안 실재 경로 · 인라인 generator · transformer · validator 0(인라인 전략 병합 패치 ${ninl}개는 경로 아님) · platform/policies/tests/** 최상위 키 ⊆ {${APP_TESTS_KUST_KEYS// /, }} · 항목 = 같은 디렉터리의 파일(resources[] 문자열)" "$f8"
}

# 14.9 APP-kust-keys — 앱 kustomization 키와 모양(계약 「표 밖 새 검사 셋」 14.9 · 모든 깊이 — 재검토 G1B-4): base = 정확히 APP_KUST_BASE_KEYS · overlay ⊆
#   APP_KUST_OVERLAY_KEYS · resources[] 문자열 · images[] ⊆ APP_KUST_IMAGE_KEYS · patches[] ⊆ APP_KUST_PATCH_KEYS · patches[].target ⊆ APP_KUST_TARGET_KEYS ·
#   그 밖 자리의 맵 · 목록 금지(ap_kust_shape). 키 글자 그대로 비교한다(대소문자 · 유니코드 변형은 11.7이 따로 건다 — 여기서는 집합 밖으로 FAIL)
check_14_9_kust_keys() {
  local f9=$N_FAIL kf rk kdir kind nb=0 no=0 nn=0
  for kf in "${KUST_FILES[@]}"; do
    rk=$(rel "$kf"); kdir=${rk%/*}
    if [[ $kdir =~ ^apps/[^/]+/base$ ]]; then kind=base; elif [[ $kdir =~ ^apps/[^/]+/overlays/[^/]+$ ]]; then kind=overlay; else continue; fi
    if [[ $kind == base ]]; then nb=$((nb + 1)); else no=$((no + 1)); fi
    ap_kust_shape "14.9 APP-kust-keys" "$rk" "$kf" "$kind"
    nn=$((nn + AP_SHN))
  done
  if [[ $((nb + no)) -eq 0 ]]; then
    finish_group "14.9 APP-kust-keys" "앱 kustomization 0개 — 대상 0" "$f9"
  else
    finish_group "14.9 APP-kust-keys" "앱 kustomization $((nb + no))개(base $nb · overlay $no): base 키 = {${APP_KUST_BASE_KEYS// /, }} · overlay 키 ⊆ {${APP_KUST_OVERLAY_KEYS// /, }} · 모든 깊이: resources[] 문자열 · images[] 키 ⊆ {${APP_KUST_IMAGE_KEYS// /, }} · patches[] 키 ⊆ {${APP_KUST_PATCH_KEYS// /, }} · patches[].target 키 ⊆ {${APP_KUST_TARGET_KEYS// /, }} · 그 밖 자리의 맵 · 목록 0(노드 ${nn}개)" "$f9"
  fi
}

check_14_app() {
  header 14 "앱 렌더 검사(T075 · 계약 §validate.yml 3 「(T075 보정 2026-11-17) 앱 렌더 검사 — 3.9 · 14.0–14.8」 · 「표 밖 새 검사 셋」 14.9 · pod 표) — 14.0 Application · 14.1 env · 14.2 ConfigMap · 14.3 Ingress · 14.4 값 · 14.5 hook · 14.6 image · 14.7 kind · 14.8 경로 · 14.9 키"
  need_tool "14 APP" yq || return 0
  local c
  ap_tables
  if [[ ${TOOL_OK[kustomize]:-0} == 1 ]]; then ap_collect; fi
  check_14_0_app
  if [[ ${TOOL_OK[kustomize]:-0} == 1 ]]; then
    check_14_1_env; check_14_2_cm; check_14_3_ingress; check_14_4_values
  else
    for c in "14.1 APP-env" "14.2 APP-cm" "14.3 APP-ingress" "14.4 APP-values"; do need_tool "$c" kustomize || true; done
  fi
  check_14_5_hook
  if [[ ${TOOL_OK[kustomize]:-0} == 1 ]]; then
    check_14_6_image; check_14_7_kinds
  else
    for c in "14.6 APP-image" "14.7 APP-kinds"; do need_tool "$c" kustomize || true; done
  fi
  check_14_8_remote
  check_14_9_kust_keys
}

# -----------------------------------------------------------------------------
# 검사 15 AK(T080 · 계약 §validate.yml 4 「(T080 보정 2026-12-03) platform/authentik 렌더(검사 15 AK)」 ⓪–⑬ — 검사 번호 · 이름 · FAIL 조건의 정본은
#   설계 design/t080-design.md D5-2와 그 계약 줄이다. 상수 AK_*는 계약 줄의 사본이다(머리 상수 절 「검사 15 AK」).
#   대상 = platform/authentik의 kustomize 렌더(검사 1이 만든 렌더 — 다시 빌드하지 않는다). 15.11만 저장소의 모든 렌더(부분 트리 포함)를 본다.
#   판정 재료: 렌더를 yq로 한 번 풀어 낸 노드 행(YQ_AK_TREE)을 셸 표(AK_T · AK_CH)에 넣고 셸이 경로로 찾아 판정한다 — 판정 식을 yq 안에 두지 않아
#   has · 가지 · 바인딩 함정(위 YQ_CSS · YQ_HELM_SCAN · YQ_RBAC_TOKEN_RULE 주석)이 판정에 끼지 않는다. 값은 to_json 글자로 비교한다(문자열 "1" ↔ 수 1 ·
#   불리언 false ↔ 문자열 "false"가 갈리고, 키가 없는 것과 null이 갈린다).
#   FAIL 줄: `<코드> — platform/authentik (rendered) <kind>/<ns>/<name>: <무엇이 다른가>`(metadata.namespace 없는 객체는 <kind>/<name> · 15.11은 렌더 출처
#   이름 `<디렉터리> (rendered) ExternalSecret/<ns>/<name>` — SRC_LABEL 관례). 「: 」 뒤 첫 낱말이 주제다(자기검사가 거기까지 고정한다 — 바꾸면
#   validate.tests.sh 「검사 15 AK」 절을 함께 고친다). 값은 계약 값(포트 · 경로 · 이름 · 판)과 꼴만 싣는다 — env 값 · Secret 데이터 · ConfigMap 값은
#   싣지 않는다(이름만).
#   대상 없음: 부분 트리(픽스처)에서 platform/authentik이 없거나 그 렌더에 Deployment가 0개면 15.0–15.10 · 15.12 · 15.13은 대상 없음이고 15.11만 돈다.
#   저장소 루트에서는 둘 다 FAIL(fail-closed).
# -----------------------------------------------------------------------------
# 노드 행(문서마다 뿌리 밑 모든 노드): N · 문서 번호 · 부모 경로 JSON · 키 JSON(맵 키 = 문자열 · 목록 원소 = 번호) · 노드 종류(map|seq|scalar) · 태그 ·
#   값(스칼라 = to_json · 목록 = 원소 수 · 맵 = -). to_json이 제어 문자 · 따옴표 · 역슬래시를 이스케이프하므로 행 하나가 줄 하나이고 구분 문자(US · RS)가
#   값 안에 생기지 않는다. `.[-1]`은 빈 경로(문서 뿌리)에서 오류라 뿌리를 먼저 거른다.
# shellcheck disable=SC2016  # $d 는 yq 변수다
YQ_AK_TREE='document_index as $d | .. | select((path | length) > 0) | [ "N", ($d | tostring), (path | .[0:(length - 1)] | to_json(0)), (path | .[-1] | to_json(0)), kind, tag, ((select(kind == "scalar") | to_json(0)) // (select(kind == "seq") | length | tostring) // "-") ] | join(strenv(YQ_SEP))'
# 15.11 — 렌더의 ExternalSecret 가운데 store AK_STORE인 것: E(ns · 이름) · D data 항목(ns · 이름 · remoteRef.key JSON — 없으면 null) · X dataFrom extract
#   (ns · 이름 · extract.key JSON) · F dataFrom find(ns · 이름 · find.path JSON — 없으면 null). has()는 traverse 전에 본다(위 YQ_CSS 주석 — 없는 경로를
#   traverse하면 키가 생긴다) · 가지는 괄호로 감싼다(YQ_HELM_SCAN 주석) · store 조건은 모든 `as` 바인딩보다 앞이다 — 뒤에 두면 걸러진 문서에서도 앞서 묶은 변수로 시작하는 식이 돌아 ns · 이름 없는 행이 나온다(실측 2026-12-04 — 라이브 platform/cnpg-databases의 store vault-data ES · 회귀 사례 ak-consumer-other-store)
# shellcheck disable=SC2016  # $sp·$ns·$n 은 yq 변수다
YQ_AK_ES='select(kind == "map") | select(((.kind // "") | tostring) == "ExternalSecret") | select((((.spec | select(kind == "map") | select(has("secretStoreRef")) | .secretStoreRef | select(kind == "map") | select(has("name")) | .name) // "") | tostring) == strenv(AK_STORE)) | ((.spec | select(kind == "map")) // {}) as $sp | (((.metadata | select(kind == "map") | select(has("namespace")) | .namespace) // "-") | tostring) as $ns | (((.metadata | select(kind == "map") | select(has("name")) | .name) // "-") | tostring) as $n | ( ( [ "E", $ns, $n ] | join(strenv(YQ_SEP)) ), ( (($sp | select(has("data")) | .data | select(kind == "seq")) // []) | .[] | select(kind == "map") | [ "D", $ns, $n, ((select(has("remoteRef")) | .remoteRef | select(kind == "map") | select(has("key")) | .key | to_json(0)) // "null") ] | join(strenv(YQ_SEP)) ), ( (($sp | select(has("dataFrom")) | .dataFrom | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(has("extract")) | [ "X", $ns, $n, ((.extract | select(kind == "map") | select(has("key")) | .key | to_json(0)) // "null") ] | join(strenv(YQ_SEP)) ), ( (($sp | select(has("dataFrom")) | .dataFrom | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(has("find")) | [ "F", $ns, $n, ((.find | select(kind == "map") | select(has("path")) | .path | to_json(0)) // "null") ] | join(strenv(YQ_SEP)) ) )'
declare -A AK_T=() AK_CH=() AK_DI=() AK_MI=()
AK_DKIND=(); AK_DAPI=(); AK_DHASNS=(); AK_DNS=(); AK_DNAME=(); AK_KS=(); AK_A=(); AK_E=()
AK_NDOC=0; AK_JP=''; AK_K=''; AK_G=''; AK_V=''; AK_SV=''; AK_S=''; AK_L=''; AK_ST=''; AK_ROW=''; AK_N=0; AK_JL=''; AK_PE=''; AK_BR=''; AK_CLEAN=''
AK_EXTRA=''; AK_MISS=''; AK_TGZ_TXT=''; AK_CONS_TXT=''; AK_PTXT=''; AK_CHART_VER=''; AK_SECV=''; AK_SECN=0; AK_NES=0; AK_NREF=0; AK_NCM=0; AK_NOBJ=0
AK_NING=0; AK_NEN1=0; AK_NEN2=0

ak_load() { # <SRC 인덱스> → AK_T["<문서> <부모 경로 JSON> <키 JSON>"] = "<종류>US<태그>US<값>" · AK_CH["<문서> <경로 JSON>"] = 자식 키 JSON(RS로 잇는다 ·
  #   문서 순서) · AK_NDOC. yq 실패 · 행 모양 이상(필드 빔 · 값에 구분 문자)이면 1(fail-closed)
  local out t d par key k tag val
  AK_T=(); AK_CH=(); AK_NDOC=0
  out=$(src_extract "$1" "$YQ_AK_TREE" 2>/dev/null) || return 1
  while IFS=$YQ_SEP read -r t d par key k tag val; do
    [[ -n $t ]] || continue
    if [[ $t != N || ! $d =~ ^[0-9]+$ || $par != \[* || -z $key || -z $k || -z $val || $val == *"$YQ_SEP"* ]]; then return 1; fi
    AK_T["$d $par $key"]="$k$YQ_SEP$tag$YQ_SEP$val"
    AK_CH["$d $par"]+="$key$YQ_SEP2"
    if [[ $d -ge $AK_NDOC ]]; then AK_NDOC=$((d + 1)); fi
  done <<< "$out"
  return 0
}
ak_jp() { # <세그먼트>... → AK_JP(경로 JSON — yq `path | to_json(0)`과 같은 글자). 숫자 꼴 세그먼트는 목록 원소 번호다(숫자 꼴 맵 키는 이 함수로 찾지 않는다)
  local s out=''
  for s in "$@"; do
    if [[ $s =~ ^[0-9]+$ ]]; then out+="${out:+,}$s"; else out+="${out:+,}\"$s\""; fi
  done
  AK_JP="[$out]"
}
ak_get() { # <문서> <세그먼트>...(1개 이상) → 있으면 0과 AK_K(map|seq|scalar) · AK_G(태그) · AK_V(스칼라 = 값 JSON · 목록 = 원소 수 · 맵 = -). 없으면 1(셋 다 빈 값)
  local d=$1 key row rest
  shift
  local -a segs=("$@")
  key=${segs[$# - 1]}
  ak_jp "${segs[@]:0:$# - 1}"
  if [[ ! $key =~ ^[0-9]+$ ]]; then key="\"$key\""; fi
  row=${AK_T["$d $AK_JP $key"]:-}
  AK_K=''; AK_G=''; AK_V=''
  [[ -n $row ]] || return 1
  AK_K=${row%%"$YQ_SEP"*}; rest=${row#*"$YQ_SEP"}
  AK_G=${rest%%"$YQ_SEP"*}; AK_V=${rest#*"$YQ_SEP"}
  return 0
}
ak_keys() { # <문서> <세그먼트>... → AK_KS(그 노드의 자식 키 JSON — 문서 순서). 노드가 없거나 자식이 없으면 빈 배열
  local d=$1 s
  shift
  ak_jp "$@"
  s=${AK_CH["$d $AK_JP"]:-}
  AK_KS=()
  [[ -n $s ]] || return 0
  IFS=$YQ_SEP2 read -r -a AK_KS <<< "$s"
}
ak_kplain() { # AK_KS(키 JSON) → AK_A(글자 — 이스케이프가 든 키는 판독하지 않고 「?<JSON>」으로 남긴다: 집합 비교에서 어긋남으로 드러난다)
  local k
  AK_A=()
  for k in "${AK_KS[@]}"; do if ap_unjson "$k"; then AK_A+=("$AP_S"); else AK_A+=("?$k"); fi; done
}
ak_s() { # <문서> <세그먼트>... → 이스케이프 없는 문자열 스칼라면 0과 AK_SV(글자). 없거나 문자열이 아니면 1(AK_K · AK_V는 ak_get 그대로)
  AK_SV=''
  ak_get "$@" || return 1
  [[ $AK_K == scalar ]] || return 1
  ap_unjson "$AK_V" || return 1
  AK_SV=$AP_S
}
ak_seqlen() { # <문서> <세그먼트>... → AK_N(목록 원소 수 — 노드가 없으면 0). 있는데 목록이 아니면 1(AK_N = -1)
  AK_N=0
  if ak_get "$@"; then
    if [[ $AK_K == seq ]]; then AK_N=$AK_V; else AK_N=-1; return 1; fi
  fi
  return 0
}
ak_jlist() { # <문서> <세그먼트>... → AK_JL = 목록 원소 값 JSON을 쉼표로 이은 JSON 목록 꼴(원소가 스칼라가 아니면 <종류>) · 노드 없음 = 「없음」 · 목록 아님 = 그 값
  local d=$1 n i
  shift
  local -a segs=("$@")
  if ! ak_get "$d" "${segs[@]}"; then AK_JL='없음'; return 0; fi
  if [[ $AK_K != seq ]]; then AK_JL=$AK_V; return 0; fi
  n=$AK_V; AK_JL=''
  for ((i = 0; i < n; i++)); do
    if ak_get "$d" "${segs[@]}" "$i" && [[ $AK_K == scalar ]]; then AK_JL+="${AK_JL:+,}$AK_V"; else AK_JL+="${AK_JL:+,}<${AK_K:-없음}>"; fi
  done
  AK_JL="[$AK_JL]"
}
ak_cmp() { # AK_A(실제) ↔ AK_E(기대) — 다중 집합이 같으면 0. 다르면 1과 AK_EXTRA(더 있음) · AK_MISS(빠짐) — 「, 」로 잇고(나온 순서) 둘 이상 차이는 ×n
  local x n
  local -A ca=() ce=() sa=() se=()
  AK_EXTRA=''; AK_MISS=''
  for x in "${AK_A[@]}"; do ca["k:$x"]=$(( ${ca["k:$x"]:-0} + 1 )); done
  for x in "${AK_E[@]}"; do ce["k:$x"]=$(( ${ce["k:$x"]:-0} + 1 )); done
  for x in "${AK_A[@]}"; do
    [[ -z ${sa["k:$x"]:-} ]] || continue
    sa["k:$x"]=1; n=$(( ${ca["k:$x"]} - ${ce["k:$x"]:-0} ))
    if [[ $n -gt 0 ]]; then AK_EXTRA+="${AK_EXTRA:+, }${x:-(빈 값)}"; if [[ $n -gt 1 ]]; then AK_EXTRA+=" ×$n"; fi; fi
  done
  for x in "${AK_E[@]}"; do
    [[ -z ${se["k:$x"]:-} ]] || continue
    se["k:$x"]=1; n=$(( ${ce["k:$x"]} - ${ca["k:$x"]:-0} ))
    if [[ $n -gt 0 ]]; then AK_MISS+="${AK_MISS:+, }${x:-(빈 값)}"; if [[ $n -gt 1 ]]; then AK_MISS+=" ×$n"; fi; fi
  done
  [[ -z $AK_EXTRA && -z $AK_MISS ]]
}
ak_row() { # <표(공백 구분 <키>=<값>)> <키> → 그 키의 행이 정확히 하나면 0과 AK_ROW(값). 없거나 둘 이상이면 1(AK_ROW = 빈 값)
  local r n=0 v=''
  for r in $1; do
    if [[ ${r%%=*} == "$2" ]]; then n=$((n + 1)); v=${r#*=}; fi
  done
  AK_ROW=''
  [[ $n == 1 ]] || return 1
  AK_ROW=$v
}
ak_phase_ok() { # <원소 · 필드> — 끝의 @<표식 값>이 없거나 그 값이 지금 단계 표식(AK_INGRESS_PHASE · AK_BOOTSTRAP_PHASE)이면 0. AK_PE = 표식을 뗀 글자
  local m
  AK_PE=${1%@*}
  [[ $1 == *@* ]] || return 0
  m=${1##*@}
  [[ $m == "$AK_INGRESS_PHASE" || $m == "$AK_BOOTSTRAP_PHASE" ]]
}
ak_subj() { # <문서> → AK_S = "<라벨> <kind>/<ns>/<name>"(metadata.namespace 키가 없으면 <kind>/<name>)
  if [[ ${AK_DHASNS[$1]} == 1 ]]; then AK_S="$AK_L ${AK_DKIND[$1]}/${AK_DNS[$1]}/${AK_DNAME[$1]}"; else AK_S="$AK_L ${AK_DKIND[$1]}/${AK_DNAME[$1]}"; fi
}
ak_objects() { # 문서마다 AK_DKIND · AK_DAPI · AK_DHASNS(0|1) · AK_DNS · AK_DNAME. kind · apiVersion · metadata.name이 판독할 수 있는 문자열이 아니면 1(fail-closed)
  local d
  AK_DKIND=(); AK_DAPI=(); AK_DHASNS=(); AK_DNS=(); AK_DNAME=()
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_s "$d" kind || return 1
    AK_DKIND[d]=$AK_SV
    ak_s "$d" apiVersion || return 1
    AK_DAPI[d]=$AK_SV
    ak_s "$d" metadata name || return 1
    AK_DNAME[d]=$AK_SV
    AK_DHASNS[d]=0; AK_DNS[d]=''
    if ak_get "$d" metadata namespace; then
      AK_DHASNS[d]=1
      if ak_s "$d" metadata namespace; then AK_DNS[d]=$AK_SV; else AK_DNS[d]="?$AK_V"; fi
    fi
  done
  return 0
}
ak_podspec() { # <문서> → 파드 템플릿을 가진 kind면 0과 AK_PSP(파드 spec 경로 세그먼트 — 공백 구분). 아니면 1
  case ${AK_DKIND[$1]} in
    Deployment|StatefulSet|DaemonSet|ReplicaSet|ReplicationController|Job) AK_PSP='spec template spec' ;;
    CronJob) AK_PSP='spec jobTemplate spec template spec' ;;
    Pod) AK_PSP='spec' ;;
    *) return 1 ;;
  esac
}
ak_bsrefs() { # <문서> <파드 spec 세그먼트>... → AK_BR = Secret AK_BOOTSTRAP_SECRET을 가리키는 참조(env secretKeyRef · envFrom secretRef · volume secret ·
  #   projected secret — 「, 」로 잇는다 · 없으면 빈 글자). 컨테이너는 init 포함
  local d=$1 ps i j n m cn v
  shift
  local -a b=("$@")
  AK_BR=''
  for ps in initContainers containers; do
    ak_seqlen "$d" "${b[@]}" "$ps" || continue
    n=$AK_N
    for ((i = 0; i < n; i++)); do
      if ak_s "$d" "${b[@]}" "$ps" "$i" name; then cn=$AK_SV; else cn="#$i"; fi
      ak_seqlen "$d" "${b[@]}" "$ps" "$i" env || true
      m=$AK_N
      for ((j = 0; j < m; j++)); do
        if ak_get "$d" "${b[@]}" "$ps" "$i" env "$j" valueFrom secretKeyRef name && [[ $AK_V == "\"$AK_BOOTSTRAP_SECRET\"" ]]; then
          if ak_s "$d" "${b[@]}" "$ps" "$i" env "$j" name; then v=$AK_SV; else v="#$j"; fi
          AK_BR+="${AK_BR:+, }env $cn/$v"
        fi
      done
      ak_seqlen "$d" "${b[@]}" "$ps" "$i" envFrom || true
      m=$AK_N
      for ((j = 0; j < m; j++)); do
        if ak_get "$d" "${b[@]}" "$ps" "$i" envFrom "$j" secretRef name && [[ $AK_V == "\"$AK_BOOTSTRAP_SECRET\"" ]]; then AK_BR+="${AK_BR:+, }envFrom $cn"; fi
      done
    done
  done
  ak_seqlen "$d" "${b[@]}" volumes || true
  n=$AK_N
  for ((i = 0; i < n; i++)); do
    if ak_s "$d" "${b[@]}" volumes "$i" name; then v=$AK_SV; else v="#$i"; fi
    if ak_get "$d" "${b[@]}" volumes "$i" secret secretName && [[ $AK_V == "\"$AK_BOOTSTRAP_SECRET\"" ]]; then AK_BR+="${AK_BR:+, }volume $v"; fi
    ak_seqlen "$d" "${b[@]}" volumes "$i" projected sources || true
    m=$AK_N
    for ((j = 0; j < m; j++)); do
      if ak_get "$d" "${b[@]}" volumes "$i" projected sources "$j" secret name && [[ $AK_V == "\"$AK_BOOTSTRAP_SECRET\"" ]]; then AK_BR+="${AK_BR:+, }projected $v"; fi
    done
  done
}

# 15.0 차트 tgz — kustomization helmCharts의 AK_CHART_NAME 항목이 있으면 그 판의 tgz sha256 = AK_CHART_PINS의 그 판 값(설계 D5-2 15.0 · §5-4 #2 · #10).
#   받는 꼴: repo의 index.yaml(그 판 항목 정확히 하나의 urls[0]) → 상대 URL은 repo URL 기준으로 푼다(helm ResolveReferenceURL과 같이 — 절대 경로 참조는 repo의
#   스킴 · 호스트 · 그 밖의 상대 참조는 repo URL 끝에 `/` 하나) → https://가 아니면 받지 않고 FAIL. curl 인자 고정(-q는 맨 앞 — .curlrc를 읽지 않는다) ·
#   index · tgz 둘 다 --max-filesize + 받은 뒤 크기 확인 · 저장소 밖 임시 디렉터리(mktemp — 대조 뒤 · EXIT trap으로 삭제) · helm 캐시 쓰기 0(helm을 부르지
#   않는다). FAIL 줄에는 URL까지만(index urls[0] 값 — 상대면 푼 값 · 리다이렉트 전 · 제어 문자 ?) — 응답 본문 · curl 진단(stderr)은 싣지 않는다(종료 코드만).
#   부르는 쪽은 12.1이 그 kustomization을 막지 않았을 때만 온다(막혔으면 렌더가 없어 15.0이 먼저 FAIL — 허용하지 않은 repo에서 받지 않는다). 자기검사의 함수 하네스(validate.tests.sh ak-tgz-*)가 이 함수와 rel · need_tool · ak_row · crd_schema_cleanup · ak_tmp_cleanup · report · fail을 이름 줄부터 글자 그대로 떼어 가짜 curl로 돌린다 — 이름 · 경계를 바꾸면 하네스를 함께 고친다.
ak_chart_tgz() { # <kustomization 절대 경로> → AK_TGZ_TXT(PASS 줄 조각) · AK_CHART_VER(그 판 — 15.5가 라벨과 대조한다)
  local kfile=$1 rk rows n repo ver subj want iurl url disp line nu b64 rc sz got org
  local -a sha=()
  rk=$(rel "$kfile"); AK_CHART_VER=''; AK_TGZ_TXT=''
  # shellcheck disable=SC2016
  if ! rows=$(yq -N 'explode(.) | ((.helmCharts | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.name // "") | tostring) == strenv(AK_CHART_NAME)) | [ ((.repo // "") | tostring), ((.version // "") | tostring) ] | join(strenv(YQ_SEP))' "$kfile" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    fail "15.0 AK-render" "$rk: yq 추출 실패(helmCharts) — 차트 tgz를 대조할 수 없다(fail-closed · ⓪)"
    return 0
  fi
  if [[ -z $rows ]]; then AK_TGZ_TXT="chart tgz 대조 0(helmCharts '$AK_CHART_NAME' 없음 — 렌더 사본)"; return 0; fi
  n=$(printf '%s\n' "$rows" | wc -l | tr -d '[:space:]')
  if [[ $n != 1 ]]; then fail "15.0 AK-render" "$rk helmCharts '$AK_CHART_NAME': 항목 ${n}개 — 정확히 하나(판을 정할 수 없다 · fail-closed · ⓪)"; return 0; fi
  repo=${rows%%"$YQ_SEP"*}; ver=${rows#*"$YQ_SEP"}
  subj="$rk helmCharts '$AK_CHART_NAME' ${ver:-(version 없음)}"
  if [[ -z $ver || $ver == *"$YQ_SEP"* ]]; then fail "15.0 AK-render" "$subj: version을 읽지 못했다 — 판을 정할 수 없다(fail-closed · 12.2와 같은 결함 · ⓪)"; return 0; fi
  AK_CHART_VER=$ver
  if ! ak_row "$AK_CHART_PINS" "$ver"; then
    fail "15.0 AK-render" "$subj: 차트 tgz 기록값 없음 — tests/validate.sh AK_CHART_PINS에 판 '$ver' 행이 정확히 하나 있어야 한다(판 올림 PR이 같은 대입 문자열 안에 한 줄 더한다 · ⓪)"
    return 0
  fi
  want=$AK_ROW
  if [[ ! $want =~ ^[0-9a-f]{64}$ ]]; then fail "15.0 AK-render" "$subj: AK_CHART_PINS '$ver' 행의 값이 64자리 소문자 hex가 아니다(fail-closed · ⓪)"; return 0; fi
  if [[ $repo != https://* ]]; then fail "15.0 AK-render" "$subj: tgz 받기 실패 — repo '$repo'가 https://로 시작하지 않는다(받지 않는다 · ⓪)"; return 0; fi
  if [[ -z ${TOOL_OK[curl]:-} ]]; then detect_tool curl; fi
  if ! need_tool "15.0 AK-render" curl; then AK_TGZ_TXT='chart tgz 대조 건너뜀(curl 없음)'; return 0; fi
  if command -v sha256sum >/dev/null 2>&1; then sha=(sha256sum); elif command -v shasum >/dev/null 2>&1; then sha=(shasum -a 256)
  else fail "15.0 AK-render" "$subj: sha256 도구 없음(sha256sum · shasum) — 차트 tgz를 대조할 수 없다(fail-closed · ⓪)"; return 0; fi
  ak_tmp_cleanup
  if ! AK_TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/validate-ak-chart.XXXXXX" 2>/dev/null) || [[ ! -d $AK_TMP_DIR ]]; then
    AK_TMP_DIR=''
    fail "15.0 AK-render" "$subj: tgz 받기 실패 — 임시 디렉터리를 만들 수 없다(${TMPDIR:-/tmp}/validate-ak-chart.XXXXXX · ⓪)"
    return 0
  fi
  trap crd_schema_cleanup EXIT
  iurl="${repo%/}/index.yaml"
  rc=0
  curl -q -fsSL --proto =https --proto-redir =https --max-time "$AK_CURL_MAX_TIME" --max-filesize "$AK_INDEX_MAX_BYTES" -o "$AK_TMP_DIR/index.yaml" "$iurl" >/dev/null 2>&1 || rc=$?
  if [[ $rc != 0 ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — index.yaml $iurl(curl 종료 코드 $rc · ⓪)"; return 0; fi
  sz=$(wc -c < "$AK_TMP_DIR/index.yaml" | tr -d '[:space:]')
  if [[ ! $sz =~ ^[0-9]+$ || $sz -gt $AK_INDEX_MAX_BYTES ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — index.yaml ${sz}바이트 > 상한 $AK_INDEX_MAX_BYTES(⓪)"; return 0; fi
  # 그 판 항목의 urls[0] — 글자 그대로 받으려고 base64로 꺼낸다(줄바꿈 · 구분 문자가 든 값도 한 줄 · 문자열이 아니면 -). 풀 때도 글자를 지킨다: 명령 치환은 끝 줄바꿈을 떼고 bash 변수는 NUL을 담지 못해 빠뜨리므로(경고만) 끝에 표식 x를 붙였다 떼고 NUL은 \001로 바꾼다 — 둘 다 아래 제어 문자 판정에 걸려 받지 않는다(T080 빌드 2 리뷰 B1R2-3 · 자기검사 ak-tgz-trailing-nl · ak-tgz-nul)
  # shellcheck disable=SC2016
  if ! line=$(AK_V_WANT=$ver yq -N '((.entries | select(kind == "map") | .[strenv(AK_CHART_NAME)] | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.version // "") | tostring) == strenv(AK_V_WANT)) | [ ((((.urls | select(kind == "seq")) // []) | length) | tostring), ((((.urls | select(kind == "seq")) // [])[0] | select(tag == "!!str") | @base64) // "-") ] | join(strenv(YQ_SEP))' "$AK_TMP_DIR/index.yaml" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — index.yaml 판독 실패($iurl · ⓪)"; return 0
  fi
  if [[ -z $line ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — index.yaml($iurl)에 '$AK_CHART_NAME' $ver 항목 없음(⓪)"; return 0; fi
  if [[ $line == *$'\n'* ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — index.yaml($iurl)에 '$AK_CHART_NAME' $ver 항목 둘 이상(⓪)"; return 0; fi
  nu=${line%%"$YQ_SEP"*}; b64=${line#*"$YQ_SEP"}
  if [[ ! $nu =~ ^[1-9][0-9]*$ || $b64 == - || $b64 == *"$YQ_SEP"* ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — index.yaml '$AK_CHART_NAME' $ver 항목의 urls[0]이 문자열이 아니다(urls ${nu}개 · ⓪)"; return 0; fi
  if ! url=$(printf '%s' "$b64" | base64 -d 2>/dev/null | LC_ALL=C tr '\000' '\001' && printf x); then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — urls[0] 판독 실패(⓪)"; return 0; fi; url=${url%x}
  if [[ $url =~ ^[A-Za-z][A-Za-z0-9+.-]*: ]]; then :                         # 절대 URL(스킴이 있다 — RFC 3986)
  elif [[ $url == //* ]]; then url="${repo%%:*}:$url"                     # 네트워크 경로 참조 — repo의 스킴
  elif [[ $url == /* ]]; then
    org=${repo#*://}; org="${repo%%://*}://${org%%[/?#]*}"; url="$org$url"  # 절대 경로 참조 — repo의 스킴 · 호스트
  else url="${repo%/}/$url"                                               # 상대 경로 참조 — repo URL 끝에 `/` 하나
  fi
  disp=$(printf '%s' "$url" | LC_ALL=C tr '[:cntrl:]' '?')
  if [[ $url != https://* ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — URL $disp 이 https://로 시작하지 않는다(받지 않는다 · ⓪)"; return 0; fi
  if [[ $url != "$disp" ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — URL $disp 에 제어 문자(받지 않는다 · ⓪)"; return 0; fi
  rc=0
  curl -q -fsSL --proto =https --proto-redir =https --max-time "$AK_CURL_MAX_TIME" --max-filesize "$AK_TGZ_MAX_BYTES" -o "$AK_TMP_DIR/chart.tgz" "$url" >/dev/null 2>&1 || rc=$?
  if [[ $rc != 0 ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — $disp(curl 종료 코드 $rc · ⓪)"; return 0; fi
  sz=$(wc -c < "$AK_TMP_DIR/chart.tgz" | tr -d '[:space:]')
  if [[ ! $sz =~ ^[0-9]+$ || $sz -gt $AK_TGZ_MAX_BYTES ]]; then ak_tmp_cleanup; fail "15.0 AK-render" "$subj: tgz 받기 실패 — $disp ${sz}바이트 > 상한 $AK_TGZ_MAX_BYTES(⓪)"; return 0; fi
  got=$("${sha[@]}" "$AK_TMP_DIR/chart.tgz" 2>/dev/null | cut -c1-64) || got=''
  ak_tmp_cleanup
  if [[ ! $got =~ ^[0-9a-f]{64}$ ]]; then fail "15.0 AK-render" "$subj: 차트 tgz sha256 계산 실패($disp · ⓪)"; return 0; fi
  if [[ $got != "$want" ]]; then fail "15.0 AK-render" "$subj: 차트 tgz sha256 $got ≠ 기록값 $want(AK_CHART_PINS '$ver' 행) — $disp(⓪)"; return 0; fi
  AK_TGZ_TXT="chart tgz = 기록값($ver · sha256 ${want:0:12}…)"
}

# 15.1 AK-svc — 렌더의 모든 Service 노출 필드 · Service AK_SERVICE의 포트 집합(①)
ak_c15_1() {
  local d i n=0 np ds=-1 nm pt tp x
  local -a ports=()
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == Service ]] || continue
    ak_subj "$d"
    if ak_get "$d" spec type && [[ $AK_V != '"ClusterIP"' && $AK_V != '""' ]]; then fail "15.1 AK-svc" "$AK_S: spec.type $AK_V — ClusterIP(또는 빈 값)만(①)"; fi
    for x in externalIPs loadBalancerIP loadBalancerSourceRanges externalTrafficPolicy; do
      if ak_get "$d" spec "$x"; then fail "15.1 AK-svc" "$AK_S: spec.$x — 있으면 안 된다(①)"; fi
    done
    ak_seqlen "$d" spec ports || true
    np=$AK_N
    for ((i = 0; i < np; i++)); do
      if ak_get "$d" spec ports "$i" nodePort; then
        if ak_s "$d" spec ports "$i" name; then nm=$AK_SV; else nm="#$i"; fi
        fail "15.1 AK-svc" "$AK_S: 포트 '$nm' nodePort — 있으면 안 된다(①)"
      fi
    done
    if [[ ${AK_DNAME[$d]} == "$AK_SERVICE" ]]; then n=$((n + 1)); ds=$d; fi
  done
  if [[ $n != 1 ]]; then fail "15.1 AK-svc" "$AK_L Service/$AK_RELEASE_NS/$AK_SERVICE: Service ${n}개 — 정확히 하나(①)"; return 0; fi
  ak_subj "$ds"
  ak_seqlen "$ds" spec ports || true
  n=$AK_N
  for ((i = 0; i < n; i++)); do
    if ak_s "$ds" spec ports "$i" name; then nm=$AK_SV; else nm='-'; fi
    if ak_get "$ds" spec ports "$i" port && [[ $AK_K == scalar ]]; then pt=$AK_V; else pt='-'; fi
    if ak_s "$ds" spec ports "$i" targetPort; then tp=$AK_SV; elif ak_get "$ds" spec ports "$i" targetPort && [[ $AK_K == scalar ]]; then tp=$AK_V; else tp='-'; fi
    ports+=("$nm:$pt:$tp")
  done
  AK_A=("${ports[@]}"); read -r -a AK_E <<< "$AK_SVC_PORTS"
  if ! ak_cmp; then fail "15.1 AK-svc" "$AK_S: 포트 집합 ≠ {${AK_SVC_PORTS// /, }}(이름:port:targetPort · ①) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS]"; fi
}

# 15.2 AK-sa — 렌더 전체 SA/RBAC 0 · 두 Deployment automount false · serviceAccountName 없음 또는 default(②)
ak_c15_2() {
  local d name
  for ((d = 0; d < AK_NDOC; d++)); do
    case ${AK_DKIND[$d]} in
      ServiceAccount|Role|RoleBinding|ClusterRole|ClusterRoleBinding) ak_subj "$d"; fail "15.2 AK-sa" "$AK_S: ${AK_DKIND[$d]} — 렌더에 0이어야 한다(SA/RBAC 0 · ②)" ;;
    esac
  done
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"
    if ! ak_get "$d" spec template spec automountServiceAccountToken || [[ $AK_V != false ]]; then
      fail "15.2 AK-sa" "$AK_S: automountServiceAccountToken ${AK_V:-없음} — false여야 한다(줄 없음 = FAIL · ②)"
    fi
    if ak_get "$d" spec template spec serviceAccountName && [[ $AK_V != '"default"' ]]; then fail "15.2 AK-sa" "$AK_S: serviceAccountName $AK_V — 없거나 default(②)"; fi
  done
}

# 15.3 AK-psa — 컨테이너 하나(init 포함)의 securityContext 4항목 · privileged · capabilities.add · hostPort
ak_sc() { # <문서> <containers|initContainers> <번호> <사람용 이름>
  local d=$1 ps=$2 i=$3 lbl=$4 j n found=0 pn
  local -a b=(spec template spec "$ps" "$i")
  if ! ak_get "$d" "${b[@]}" securityContext allowPrivilegeEscalation || [[ $AK_V != false ]]; then fail "15.3 AK-psa" "$AK_S: $lbl securityContext.allowPrivilegeEscalation ${AK_V:-없음} — false(③)"; fi
  ak_seqlen "$d" "${b[@]}" securityContext capabilities drop || true
  n=$AK_N
  for ((j = 0; j < n; j++)); do
    if ak_get "$d" "${b[@]}" securityContext capabilities drop "$j" && [[ $AK_V == '"ALL"' ]]; then found=1; fi
  done
  if [[ $found != 1 ]]; then fail "15.3 AK-psa" "$AK_S: $lbl securityContext.capabilities.drop — ALL이 있어야 한다(③)"; fi
  if ! ak_get "$d" "${b[@]}" securityContext runAsNonRoot || [[ $AK_V != true ]]; then fail "15.3 AK-psa" "$AK_S: $lbl securityContext.runAsNonRoot ${AK_V:-없음} — true(③)"; fi
  if ! ak_get "$d" "${b[@]}" securityContext seccompProfile type || [[ $AK_V != '"RuntimeDefault"' ]]; then fail "15.3 AK-psa" "$AK_S: $lbl securityContext.seccompProfile.type ${AK_V:-없음} — RuntimeDefault(③)"; fi
  if ak_get "$d" "${b[@]}" securityContext privileged && [[ $AK_V == true ]]; then fail "15.3 AK-psa" "$AK_S: $lbl securityContext.privileged true — 금지(③)"; fi
  if ak_get "$d" "${b[@]}" securityContext capabilities add; then fail "15.3 AK-psa" "$AK_S: $lbl securityContext.capabilities.add — 있으면 안 된다(③)"; fi
  ak_seqlen "$d" "${b[@]}" ports || true
  n=$AK_N
  for ((j = 0; j < n; j++)); do
    if ak_get "$d" "${b[@]}" ports "$j" hostPort; then
      if ak_s "$d" "${b[@]}" ports "$j" name; then pn=$AK_SV; else pn="#$j"; fi
      fail "15.3 AK-psa" "$AK_S: $lbl 포트 '$pn' hostPort — 있으면 안 된다(③)"
    fi
  done
}
ak_probes() { # <문서> <Deployment> <주 컨테이너 이름> <주 컨테이너 번호> — 프로브 셋의 처리기 = AK_PROBES(③ · 시간 값은 보지 않는다 — U-2)
  local d=$1 dep=$2 cn=$3 mi=$4 p e want typ hs h rest wpath wport wcmd x ok
  local -a b=(spec template spec containers "$mi")
  for p in startupProbe livenessProbe readinessProbe; do
    want=''
    for e in $AK_PROBES; do
      if [[ $e == "$dep|$p|"* ]]; then want=${e#"$dep|$p|"}; fi
    done
    if [[ -z $want ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 프로브 $p — AK_PROBES에 기대가 없다(fail-closed · ③)"; continue; fi
    if ! ak_get "$d" "${b[@]}" "$p" || [[ $AK_K != map ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 프로브 $p 없음 — startup · liveness · readiness 셋 모두(③)"; continue; fi
    hs=''
    for h in exec httpGet tcpSocket grpc; do
      if ak_get "$d" "${b[@]}" "$p" "$h"; then hs+="${hs:+, }$h"; fi
    done
    typ=${want%%|*}
    if [[ $hs != "$typ" ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 프로브 $p 처리기 {$hs} ≠ {$typ}(AK_PROBES · ③)"; continue; fi
    ok=1
    case $typ in
      httpGet)
        rest=${want#httpGet|}; wpath=${rest%%|*}; wport=${rest#*|}
        ak_keys "$d" "${b[@]}" "$p" httpGet; ak_kplain; AK_E=(path port)
        ak_cmp || ok=0
        if ! ak_get "$d" "${b[@]}" "$p" httpGet path || [[ $AK_V != "\"$wpath\"" ]]; then ok=0; fi
        if ! ak_get "$d" "${b[@]}" "$p" httpGet port || [[ $AK_V != "\"$wport\"" ]]; then ok=0; fi
        if [[ $ok != 1 ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 프로브 $p httpGet ≠ 기록(키 {path, port} · path $wpath · port 이름 '$wport' — AK_PROBES · ③)"; fi ;;
      exec)
        wcmd=${want#exec|}; x=''
        local -a wl=()
        IFS=',' read -r -a wl <<< "$wcmd"
        for e in "${wl[@]}"; do x+="${x:+,}\"$e\""; done
        ak_keys "$d" "${b[@]}" "$p" exec; ak_kplain; AK_E=(command)
        ak_cmp || ok=0
        ak_jlist "$d" "${b[@]}" "$p" exec command
        if [[ $AK_JL != "[$x]" ]]; then ok=0; fi
        if [[ $ok != 1 ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 프로브 $p exec ≠ 기록(키 {command} · command [$x] — AK_PROBES · ③)"; fi ;;
      *) fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 프로브 $p — AK_PROBES의 처리기 '$typ'를 모른다(fail-closed · ③)" ;;
    esac
  done
}
# 15.3 AK-psa — 파드 securityContext · host 이름공간 · 컨테이너 꼴(주 컨테이너 하나 · init 0 · command 0 · args) · lifecycle 0 · 프로브(③). AK_MI(주 컨테이너 번호 —
#   15.4 ④ · 15.6 · 15.12 · 15.13이 쓴다 · 못 찾으면 -1)를 정한다
ak_c15_3() {
  local name d cn nc i n ps nm lbl key mi
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"
    ak_row "$AK_CONTAINERS" "$name" || true
    cn=$AK_ROW
    if ! ak_get "$d" spec template spec securityContext runAsNonRoot || [[ $AK_V != true ]]; then fail "15.3 AK-psa" "$AK_S: 파드 securityContext.runAsNonRoot ${AK_V:-없음} — true(③)"; fi
    if ! ak_get "$d" spec template spec securityContext seccompProfile type || [[ $AK_V != '"RuntimeDefault"' ]]; then fail "15.3 AK-psa" "$AK_S: 파드 securityContext.seccompProfile.type ${AK_V:-없음} — RuntimeDefault(③)"; fi
    for key in hostNetwork hostPID hostIPC; do
      if ak_get "$d" spec template spec "$key" && [[ $AK_V == true ]]; then fail "15.3 AK-psa" "$AK_S: 파드 $key true — PSA restricted 위반(③)"; fi
    done
    ak_seqlen "$d" spec template spec containers || true
    nc=$AK_N
    if [[ $nc != 1 ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 ${nc}개 — 정확히 하나('$cn' — 사이드카 · extraContainers 금지 · ③)"; fi
    if ak_get "$d" spec template spec initContainers && [[ $AK_K != seq || $AK_V != 0 ]]; then
      fail "15.3 AK-psa" "$AK_S: initContainers($AK_K $AK_V) — 0이어야 한다(키 없음 또는 빈 목록 · ③)"
    fi
    for ps in initContainers containers; do
      ak_seqlen "$d" spec template spec "$ps" || continue
      n=$AK_N
      for ((i = 0; i < n; i++)); do
        if ak_s "$d" spec template spec "$ps" "$i" name; then nm=$AK_SV; else nm="#$i"; fi
        if [[ $ps == initContainers ]]; then lbl="init 컨테이너 '$nm'"; else lbl="컨테이너 '$nm'"; fi
        ak_sc "$d" "$ps" "$i" "$lbl"
      done
    done
    mi=-1
    for ((i = 0; i < nc; i++)); do
      if ak_s "$d" spec template spec containers "$i" name && [[ $AK_SV == "$cn" ]]; then mi=$i; break; fi
    done
    AK_MI[$name]=$mi
    if [[ $mi -lt 0 ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' 없음 — 주 컨테이너 이름(AK_CONTAINERS · ③)"; continue; fi
    # `command: []`도 있음(FAIL — 키가 있으면 이미지 ENTRYPOINT를 덮는다는 뜻으로 읽는다 · 설계 §5-4 #12 ①)
    if ak_get "$d" spec template spec containers "$mi" command; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' command — 있으면 안 된다(빈 목록 포함 · ③)"; fi
    ak_jlist "$d" spec template spec containers "$mi" args
    if [[ $AK_JL != "[\"$cn\"]" ]]; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' args $AK_JL — 정확히 [\"$cn\"](③)"; fi
    if ak_get "$d" spec template spec containers "$mi" lifecycle; then fail "15.3 AK-psa" "$AK_S: 컨테이너 '$cn' lifecycle — 있으면 안 된다(③)"; fi
    ak_probes "$d" "$name" "$cn" "$mi"
  done
}

# 15.4 AK-secret — ① 차트 Secret 키 ② env 비밀 낱말 = secretKeyRef ③ 참조 대상 · 짝 ④ 필수 둘 ⑤ envFrom ⑥ ConfigMap 키 ⑦ bootstrap 단계 ⑧ ES data(④)
ak_c15_4() {
  local d ds name n s k w e ps nps i j ne cn lbl key hasv skr sn sk vfk sec mi cnm f1 rest nm tgt why got wsk wk wp item r2 x
  local -a keys=() bs=() lst=()
  local -A esT=() refW=() req=() esTgt=() esN=() esW=() esSeen=()
  # ① 차트 Secret — 판 V는 Deployment(AK_DEPLOYS 첫째 — server) 라벨 helm.sh/chart = <AK_CHART_NAME>-<V>에서 읽는다. 두 Deployment의 판 라벨이 다르면 15.5가
  #   잡으므로 어느 쪽 라벨을 고르는지는 판정에 영향이 없다(설계 §5-4 #12 ① — 두 평가기 같은 판정). 「기록값에도 금지 낱말을 둘 수 없다」는 따로 보지 않는다 —
  #   키 집합 = 기록값 행이면서 렌더 키에 금지 낱말 0이면 기록값에도 0이다(기록값에만 금지 낱말이 있으면 키 집합이 어긋나 FAIL).
  AK_SECV=''; AK_SECN=0
  ds=${AK_DI[${AK_DEPLOYS%% *}]}
  if ak_s "$ds" metadata labels helm.sh/chart && [[ $AK_SV == "$AK_CHART_NAME"-?* ]]; then AK_SECV=${AK_SV#"$AK_CHART_NAME"-}; fi
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == Secret && ${AK_DNAME[$d]} == "$AK_CHART_SECRET" ]] || continue
    ak_subj "$d"; keys=()
    for s in data stringData; do ak_keys "$d" "$s"; ak_kplain; keys+=("${AK_A[@]}"); done
    if ak_get "$d" stringData; then fail "15.4 AK-secret" "$AK_S: stringData — 있으면 안 된다(①)"; fi
    for k in "${keys[@]}"; do
      for w in $AK_CHART_SECRET_DENY; do
        if [[ ${k^^} == *"$w"* ]]; then fail "15.4 AK-secret" "$AK_S: 차트 Secret 키 '$k'에 금지 낱말 '$w'(대소문자 무시 · ①)"; fi
      done
    done
    if [[ -z $AK_SECV ]]; then
      fail "15.4 AK-secret" "$AK_S: 차트 Secret 판 — Deployment ${AK_DEPLOYS%% *} 라벨 helm.sh/chart에서 판을 읽지 못했다($AK_CHART_NAME-<판> 꼴 · ①)"
    elif ! ak_row "$AK_CHART_SECRET_KEYS" "$AK_SECV"; then
      fail "15.4 AK-secret" "$AK_S: 차트 Secret 판 '$AK_SECV' — AK_CHART_SECRET_KEYS에 그 판 행이 정확히 하나 있어야 한다(판 올림 PR이 새 판 렌더로 같은 대입 문자열 안에 한 줄 더한다 · ①)"
    else
      AK_A=("${keys[@]}"); IFS=',' read -r -a AK_E <<< "$AK_ROW"
      AK_SECN=${#AK_E[@]}
      if ! ak_cmp; then fail "15.4 AK-secret" "$AK_S: 차트 Secret 키 집합 ≠ 기록값 AK_CHART_SECRET_KEYS '$AK_SECV' 행(${#AK_E[@]}개 · 이름만) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](①)"; fi
    fi
  done
  # ③의 재료: 렌더 ExternalSecret의 대상 Secret 이름(spec.target.name — 없으면 metadata.name: ESO 기본) · 짝 표(none이면 AK_BOOTSTRAP_ENV 이름을 뺀다)
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == ExternalSecret ]] || continue
    if ak_s "$d" spec target name; then esT["k:$AK_SV"]=1; else esT["k:${AK_DNAME[$d]}"]=1; fi
  done
  AK_NREF=0
  for e in $AK_ENV_REFS; do
    nm=${e%%=*}
    if [[ $AK_BOOTSTRAP_PHASE == none && " $AK_BOOTSTRAP_ENV " == *" $nm "* ]]; then continue; fi
    refW["k:$nm"]=${e#*=}; AK_NREF=$((AK_NREF + 1))
  done
  # ② ③ ④ ⑤ — 두 Deployment의 모든 컨테이너(init 포함). ④는 주 컨테이너만 센다
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"; req=()
    mi=${AK_MI[$name]:--1}
    for ps in initContainers containers; do
      ak_seqlen "$d" spec template spec "$ps" || continue
      nps=$AK_N
      for ((i = 0; i < nps; i++)); do
        if ak_s "$d" spec template spec "$ps" "$i" name; then cn=$AK_SV; else cn="#$i"; fi
        if [[ $ps == initContainers ]]; then lbl="init 컨테이너 '$cn'"; else lbl="컨테이너 '$cn'"; fi
        local -a cb=(spec template spec "$ps" "$i")
        # ⑤ envFrom = 정확히 [secretRef AK_ENVFROM_SECRET](항목 하나 · 그 키 secretRef 하나 · secretRef 키 name 하나)
        x=0
        if ak_get "$d" "${cb[@]}" envFrom && [[ $AK_K == seq && $AK_V == 1 ]]; then
          ak_keys "$d" "${cb[@]}" envFrom 0; ak_kplain
          if [[ ${#AK_A[@]} == 1 && ${AK_A[0]} == secretRef ]]; then
            ak_keys "$d" "${cb[@]}" envFrom 0 secretRef; ak_kplain
            if [[ ${#AK_A[@]} == 1 && ${AK_A[0]} == name ]] && ak_get "$d" "${cb[@]}" envFrom 0 secretRef name && [[ $AK_V == "\"$AK_ENVFROM_SECRET\"" ]]; then x=1; fi
          fi
        fi
        if [[ $x != 1 ]]; then fail "15.4 AK-secret" "$AK_S: $lbl envFrom ≠ 정확히 [secretRef $AK_ENVFROM_SECRET](다른 secretRef · configMapRef · prefix 금지 · ⑤)"; fi
        ak_seqlen "$d" "${cb[@]}" env || true
        ne=$AK_N
        for ((j = 0; j < ne; j++)); do
          if ak_s "$d" "${cb[@]}" env "$j" name; then key=$AK_SV; else key="#$j"; fi
          hasv=0; skr=0; sn=''; sk=''
          if ak_get "$d" "${cb[@]}" env "$j" value; then hasv=1; fi
          ak_keys "$d" "${cb[@]}" env "$j" valueFrom; ak_kplain; vfk="${AK_A[*]}"
          if ak_get "$d" "${cb[@]}" env "$j" valueFrom secretKeyRef; then
            skr=1
            if ak_s "$d" "${cb[@]}" env "$j" valueFrom secretKeyRef name; then sn=$AK_SV; fi
            if ak_s "$d" "${cb[@]}" env "$j" valueFrom secretKeyRef key; then sk=$AK_SV; fi
            if ak_get "$d" "${cb[@]}" env "$j" valueFrom secretKeyRef optional && [[ $AK_V == true ]]; then
              fail "15.4 AK-secret" "$AK_S: $lbl env '$key' secretKeyRef.optional true — 금지(②)"
            fi
          fi
          # ② 이름에 비밀 낱말(대소문자 무시) = secretKeyRef만 — 리터럴 value · 다른 valueFrom 금지(값은 싣지 않는다)
          sec=0
          for w in $AK_ENV_REF_WORDS; do
            if [[ ${key^^} == *"$w"* ]]; then sec=1; fi
          done
          if [[ $sec == 1 ]]; then
            if [[ $hasv == 1 ]] || [[ $skr == 0 && -z $vfk ]]; then fail "15.4 AK-secret" "$AK_S: $lbl env '$key' 리터럴 — secretKeyRef만(값은 싣지 않는다 · ②)"
            elif [[ $vfk != secretKeyRef ]]; then fail "15.4 AK-secret" "$AK_S: $lbl env '$key' valueFrom {${vfk// /, }} — secretKeyRef만(②)"
            fi
          fi
          # ③ secretKeyRef → 같은 렌더 ES target · 차트 Secret 아님 · 짝 = AK_ENV_REFS
          if [[ $skr == 1 ]]; then
            if [[ -z $sn || $sn == "$AK_CHART_SECRET" || -z ${esT["k:$sn"]:-} ]]; then
              fail "15.4 AK-secret" "$AK_S: $lbl env '$key' secretKeyRef 이름 '${sn:-?}' — 같은 렌더 ExternalSecret의 target.name이어야 한다(차트 Secret $AK_CHART_SECRET 금지 · ③)"
            fi
            if [[ -z ${refW["k:$key"]:-} ]]; then
              fail "15.4 AK-secret" "$AK_S: $lbl env '$key' 짝 — secretKeyRef를 쓰는 env는 AK_ENV_REFS(단계 $AK_BOOTSTRAP_PHASE) 가운데서만(③)"
            elif [[ "$sn/$sk" != "${refW["k:$key"]}" ]]; then
              fail "15.4 AK-secret" "$AK_S: $lbl env '$key' 짝 ${sn:-?}/${sk:-?} ≠ 기록 ${refW["k:$key"]}(AK_ENV_REFS · ③)"
            fi
            if [[ $ps == containers && $i == "$mi" && " $AK_ENV_REQUIRED " == *" $key "* ]]; then req["k:$key"]=$(( ${req["k:$key"]:-0} + 1 )); fi
          fi
        done
      done
    done
    # ④ 주 컨테이너에 AK_ENV_REQUIRED가 secretKeyRef로 정확히 한 번씩
    if [[ $mi -ge 0 ]]; then
      ak_row "$AK_CONTAINERS" "$name" || true
      cnm=$AK_ROW
      for k in $AK_ENV_REQUIRED; do
        n=${req["k:$k"]:-0}
        if [[ $n == 0 ]]; then fail "15.4 AK-secret" "$AK_S: 컨테이너 '$cnm' env '$k' secretKeyRef 없음 — 정확히 한 번(④)"
        elif [[ $n -gt 1 ]]; then fail "15.4 AK-secret" "$AK_S: 컨테이너 '$cnm' env '$k' secretKeyRef ${n}번 — 정확히 한 번(④)"
        fi
      done
    fi
  done
  # ⑥ 렌더 ConfigMap의 data · binaryData 키 이름에 금지 낱말 0(대소문자 무시)
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == ConfigMap ]] || continue
    ak_subj "$d"
    for s in data binaryData; do
      ak_keys "$d" "$s"; ak_kplain; lst=("${AK_A[@]}")
      for k in "${lst[@]}"; do
        for w in $AK_CHART_SECRET_DENY; do
          if [[ ${k^^} == *"$w"* ]]; then fail "15.4 AK-secret" "$AK_S: $s 키 '$k'에 금지 낱말 '$w'(대소문자 무시 · ⑥)"; fi
        done
      done
    done
  done
  # ⑦ bootstrap 단계 — Secret AK_BOOTSTRAP_SECRET 참조는 렌더의 모든 파드 템플릿 가운데 AK_BOOTSTRAP_DEPLOY에만(worker-only) · 어디에도 0(none)
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_podspec "$d" || continue
    # shellcheck disable=SC2086  # AK_PSP는 경로 세그먼트 목록이다(의도적 단어 분리)
    ak_bsrefs "$d" $AK_PSP
    [[ -n $AK_BR ]] || continue
    ak_subj "$d"
    if [[ $AK_BOOTSTRAP_PHASE == none ]]; then
      fail "15.4 AK-secret" "$AK_S: bootstrap 단계 none: Secret $AK_BOOTSTRAP_SECRET 참조 [$AK_BR] — 0이어야 한다(⑦)"
    elif [[ ${AK_DKIND[$d]} != Deployment || $d != "${AK_DI[$AK_BOOTSTRAP_DEPLOY]}" ]]; then
      fail "15.4 AK-secret" "$AK_S: bootstrap 단계 worker-only: Secret $AK_BOOTSTRAP_SECRET 참조 [$AK_BR] — $AK_BOOTSTRAP_DEPLOY에만(⑦)"
    fi
  done
  #   주 컨테이너의 AUTHENTIK_BOOTSTRAP_* env 이름: worker-only = AK_BOOTSTRAP_DEPLOY에 정확히 AK_BOOTSTRAP_ENV 각 한 번(그 밖 — _PASSWORD_HASH 포함 — 0) ·
  #   다른 Deployment에 0 / none = 모두 0
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; mi=${AK_MI[$name]:--1}
    [[ $mi -ge 0 ]] || continue
    ak_subj "$d"
    ak_row "$AK_CONTAINERS" "$name" || true
    cnm=$AK_ROW; bs=()
    ak_seqlen "$d" spec template spec containers "$mi" env || true
    ne=$AK_N
    for ((j = 0; j < ne; j++)); do
      if ak_s "$d" spec template spec containers "$mi" env "$j" name && [[ $AK_SV == AUTHENTIK_BOOTSTRAP_* ]]; then bs+=("$AK_SV"); fi
    done
    if [[ $AK_BOOTSTRAP_PHASE == none ]]; then
      if [[ ${#bs[@]} -gt 0 ]]; then fail "15.4 AK-secret" "$AK_S: bootstrap 단계 none: 컨테이너 '$cnm' AUTHENTIK_BOOTSTRAP_* [${bs[*]}] — 0이어야 한다(⑦)"; fi
    elif [[ $name == "$AK_BOOTSTRAP_DEPLOY" ]]; then
      AK_A=("${bs[@]}"); read -r -a AK_E <<< "$AK_BOOTSTRAP_ENV"
      if ! ak_cmp; then fail "15.4 AK-secret" "$AK_S: bootstrap 단계 worker-only: 컨테이너 '$cnm' AUTHENTIK_BOOTSTRAP_* ≠ {${AK_BOOTSTRAP_ENV// /, }} 각 한 번 — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑦)"; fi
    elif [[ ${#bs[@]} -gt 0 ]]; then
      fail "15.4 AK-secret" "$AK_S: bootstrap 단계 worker-only: 컨테이너 '$cnm' AUTHENTIK_BOOTSTRAP_* [${bs[*]}] — $AK_BOOTSTRAP_DEPLOY에만(⑦)"
    fi
  done
  # ⑧ ExternalSecret 내용 = AK_ES_DATA(단계 표식별): 이름 · spec.target 키 = {creationPolicy, name} · target.name · creationPolicy Owner · dataFrom 0
  #   (`dataFrom: []` = 0 — 통과 · 설계 §5-4 #12 ①) · data[] 순서 · 개수 · 항목 키 = {remoteRef, secretKey} · remoteRef 키 = {key, property} · 값
  for e in $AK_ES_DATA; do
    f1=${e%%|*}; rest=${e#*|}
    ak_phase_ok "$f1" || continue
    nm=$AK_PE
    esTgt["k:$nm"]=${rest%%|*}
    esW["k:$nm"]+="${rest#*|}"$'\n'
    esN["k:$nm"]=$(( ${esN["k:$nm"]:-0} + 1 ))
  done
  AK_NES=0
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == ExternalSecret ]] || continue
    ak_subj "$d"; nm=${AK_DNAME[$d]}; AK_NES=$((AK_NES + 1))
    if [[ -z ${esTgt["k:$nm"]:-} ]]; then fail "15.4 AK-secret" "$AK_S: ES data — 표(AK_ES_DATA · 단계 $AK_BOOTSTRAP_PHASE)에 없는 ExternalSecret(④ ⑧)"; continue; fi
    esSeen["k:$nm"]=$(( ${esSeen["k:$nm"]:-0} + 1 ))
    tgt=${esTgt["k:$nm"]}; why=''
    ak_keys "$d" spec target; ak_kplain; AK_E=(creationPolicy name)
    if ! ak_cmp; then why+="${why:+ · }spec.target 키(더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS])"; fi
    if ! ak_get "$d" spec target name || [[ $AK_V != "\"$tgt\"" ]]; then why+="${why:+ · }target.name ${AK_V:-없음} ≠ $tgt"; fi
    if ! ak_get "$d" spec target creationPolicy || [[ $AK_V != '"Owner"' ]]; then why+="${why:+ · }target.creationPolicy ${AK_V:-없음} ≠ Owner"; fi
    if ak_get "$d" spec dataFrom && [[ $AK_K != seq || $AK_V != 0 ]]; then why+="${why:+ · }dataFrom($AK_K $AK_V) — 0이어야 한다"; fi
    n=-1
    if ak_get "$d" spec data && [[ $AK_K == seq ]]; then n=$AK_V; fi
    if [[ $n != "${esN["k:$nm"]}" ]]; then why+="${why:+ · }data[] ${n/#-1/없음}개 ≠ 표 ${esN["k:$nm"]}개"; fi
    j=0
    while IFS= read -r item; do
      [[ -n $item ]] || continue
      if [[ $j -lt $n ]]; then
        wsk=${item%%|*}; r2=${item#*|}; wk=${r2%%|*}; wp=${r2#*|}
        ak_keys "$d" spec data "$j"; ak_kplain; AK_E=(remoteRef secretKey)
        if ! ak_cmp; then why+="${why:+ · }data[$j] 항목 키(더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS])"; fi
        ak_keys "$d" spec data "$j" remoteRef; ak_kplain; AK_E=(key property)
        if ! ak_cmp; then why+="${why:+ · }data[$j].remoteRef 키(더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS])"; fi
        got=''
        if ak_get "$d" spec data "$j" secretKey; then got+=$AK_V; else got+='없음'; fi
        if ak_get "$d" spec data "$j" remoteRef key; then got+=" · $AK_V"; else got+=' · 없음'; fi
        if ak_get "$d" spec data "$j" remoteRef property; then got+=" · $AK_V"; else got+=' · 없음'; fi
        if [[ $got != "\"$wsk\" · \"$wk\" · \"$wp\"" ]]; then why+="${why:+ · }data[$j] ($got) ≠ 표 ($wsk · $wk · $wp)"; fi
      fi
      j=$((j + 1))
    done <<< "${esW["k:$nm"]}"
    if [[ -n $why ]]; then fail "15.4 AK-secret" "$AK_S: ES data — $why(AK_ES_DATA · ⑧)"; fi
  done
  for e in $AK_ES_DATA; do
    ak_phase_ok "${e%%|*}" || continue
    nm=$AK_PE
    [[ -z ${esSeen["k:$nm"]+x} || ${esSeen["k:$nm"]} -gt 1 ]] || continue
    if [[ -z ${esSeen["k:$nm"]:-} ]]; then
      fail "15.4 AK-secret" "$AK_L ExternalSecret/$AK_RELEASE_NS/$nm: ES data — 렌더에 없음(AK_ES_DATA · 단계 $AK_BOOTSTRAP_PHASE · ⑧)"
    else
      fail "15.4 AK-secret" "$AK_L ExternalSecret/$AK_RELEASE_NS/$nm: ES data — 같은 이름 ${esSeen["k:$nm"]}개(⑧)"
    fi
    esSeen["k:$nm"]=1
  done
}

# 15.5 AK-image — 모든 컨테이너(init 포함) image = AK_IMAGE_REPO:<판>@sha256:<64 hex> · 판 = Deployment 라벨 helm.sh/chart = kustomization version ·
#   digest = AK_IMAGE_PINS(⑤). 두 Deployment의 판 라벨이 다르면 여기서 FAIL(15.4 ①이 판 하나를 고르는 근거)
ak_c15_5() {
  local name d v v0='' pin ps n i cn lbl img hex
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"
    if ak_s "$d" metadata labels helm.sh/chart && [[ $AK_SV == "$AK_CHART_NAME"-?* ]]; then v=${AK_SV#"$AK_CHART_NAME"-}
    else fail "15.5 AK-image" "$AK_S: 라벨 helm.sh/chart ${AK_V:-없음} — $AK_CHART_NAME-<판> 꼴이어야 한다(⑤)"; continue; fi
    if [[ -n $AK_CHART_VER && $v != "$AK_CHART_VER" ]]; then fail "15.5 AK-image" "$AK_S: 라벨 helm.sh/chart 판 '$v' ≠ kustomization helmCharts '$AK_CHART_NAME' version '$AK_CHART_VER'(⑤)"; fi
    if [[ -z $v0 ]]; then v0=$v
    elif [[ $v != "$v0" ]]; then fail "15.5 AK-image" "$AK_S: 라벨 helm.sh/chart 판 '$v' ≠ ${AK_DEPLOYS%% *}의 '$v0' — 두 Deployment의 판이 같아야 한다(⑤)"; fi
    pin=''
    if ak_row "$AK_IMAGE_PINS" "$v"; then pin=$AK_ROW
    else fail "15.5 AK-image" "$AK_S: 판 '$v' — AK_IMAGE_PINS에 그 판 행이 정확히 하나 있어야 한다(판 올림 PR이 같은 대입 문자열 안에 한 줄 더한다 · ⑤)"; fi
    for ps in initContainers containers; do
      ak_seqlen "$d" spec template spec "$ps" || continue
      n=$AK_N
      for ((i = 0; i < n; i++)); do
        if ak_s "$d" spec template spec "$ps" "$i" name; then cn=$AK_SV; else cn="#$i"; fi
        if [[ $ps == initContainers ]]; then lbl="init 컨테이너 '$cn'"; else lbl="컨테이너 '$cn'"; fi
        img=''
        if ak_s "$d" spec template spec "$ps" "$i" image; then img=$AK_SV; fi
        hex=${img#"$AK_IMAGE_REPO:$v@"}
        if [[ -z $img || $img != "$AK_IMAGE_REPO:$v@"* || ! $hex =~ ^sha256:[0-9a-f]{64}$ ]]; then
          fail "15.5 AK-image" "$AK_S: $lbl image ${AK_V:-없음} — $AK_IMAGE_REPO:$v@sha256:<64자리 소문자 hex>(⑤)"
        elif [[ -n $pin && $hex != "$pin" ]]; then
          fail "15.5 AK-image" "$AK_S: $lbl image digest ≠ 기록값(AK_IMAGE_PINS '$v' 행 · ⑤)"
        fi
      done
    done
  done
}

# 15.6 AK-env — 주 컨테이너 env: AK_ENV_EXACT 정확히 한 번(리터럴) · AK_ENV_FORBIDDEN 0(env · 차트 Secret) · /etc/pg ← Secret pg-main-ca readOnly · 이름 집합(⑥)
ak_c15_6() {
  local name d s k f e mi cn n j c nm want ro mv ok
  local -a names=() be=() lst=()
  local -A cnt=() idx=()
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == Secret && ${AK_DNAME[$d]} == "$AK_CHART_SECRET" ]] || continue
    ak_subj "$d"
    for s in data stringData; do
      ak_keys "$d" "$s"; ak_kplain; lst=("${AK_A[@]}")
      for k in "${lst[@]}"; do
        for f in $AK_ENV_FORBIDDEN; do
          if [[ $k == "$f" ]]; then fail "15.6 AK-env" "$AK_S: 차트 Secret 키 '$k' — 있으면 안 된다(env · 차트 Secret 둘 다 0 · ⑥)"; fi
        done
      done
    done
  done
  read -r -a lst <<< "$AK_ENV_NAMES"; AK_NEN1=${#lst[@]}; AK_NEN2=$AK_NEN1
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; mi=${AK_MI[$name]:--1}
    [[ $mi -ge 0 ]] || continue
    ak_subj "$d"
    ak_row "$AK_CONTAINERS" "$name" || true
    cn=$AK_ROW
    names=(); cnt=(); idx=()
    ak_seqlen "$d" spec template spec containers "$mi" env || true
    n=$AK_N
    for ((j = 0; j < n; j++)); do
      if ak_s "$d" spec template spec containers "$mi" env "$j" name; then k=$AK_SV; else k="?#$j"; fi
      names+=("$k"); cnt["k:$k"]=$(( ${cnt["k:$k"]:-0} + 1 )); idx["k:$k"]=$j
    done
    for e in $AK_ENV_EXACT; do
      nm=${e%%=*}; want=${e#*=}; c=${cnt["k:$nm"]:-0}
      if [[ $c == 0 ]]; then fail "15.6 AK-env" "$AK_S: 컨테이너 '$cn' env '$nm' 없음 — '$want' 정확히 한 번(⑥)"
      elif [[ $c -gt 1 ]]; then fail "15.6 AK-env" "$AK_S: 컨테이너 '$cn' env '$nm' ${c}번 — 중복(뒤의 것이 이긴다 · 정확히 한 번 · ⑥)"
      else
        j=${idx["k:$nm"]}
        if ! ak_get "$d" spec template spec containers "$mi" env "$j" value || [[ $AK_V != "\"$want\"" ]] || ak_get "$d" spec template spec containers "$mi" env "$j" valueFrom; then
          fail "15.6 AK-env" "$AK_S: 컨테이너 '$cn' env '$nm' ≠ '$want'(리터럴 value · 값은 싣지 않는다 · ⑥)"
        fi
      fi
    done
    for f in $AK_ENV_FORBIDDEN; do
      if [[ -n ${cnt["k:$f"]:-} ]]; then fail "15.6 AK-env" "$AK_S: 컨테이너 '$cn' env '$f' — 있으면 안 된다(env · 차트 Secret 둘 다 0 · ⑥)"; fi
    done
    # /etc/pg = Secret AK_CA_SECRET 볼륨의 readOnly 마운트 정확히 하나(그 아래 경로를 덮는 다른 마운트는 15.13이 막는다)
    ak_seqlen "$d" spec template spec containers "$mi" volumeMounts || true
    n=$AK_N; c=0; mv=''; ro=''
    for ((j = 0; j < n; j++)); do
      if ak_get "$d" spec template spec containers "$mi" volumeMounts "$j" mountPath && [[ $AK_V == "\"$AK_CA_PATH\"" ]]; then
        c=$((c + 1))
        if ak_s "$d" spec template spec containers "$mi" volumeMounts "$j" name; then mv=$AK_SV; fi
        if ak_get "$d" spec template spec containers "$mi" volumeMounts "$j" readOnly; then ro=$AK_V; else ro='없음'; fi
      fi
    done
    ok=0
    if [[ $c == 1 && $ro == true && -n $mv ]]; then
      ak_seqlen "$d" spec template spec volumes || true
      n=$AK_N
      for ((j = 0; j < n; j++)); do
        if ak_s "$d" spec template spec volumes "$j" name && [[ $AK_SV == "$mv" ]] && ak_get "$d" spec template spec volumes "$j" secret secretName && [[ $AK_V == "\"$AK_CA_SECRET\"" ]]; then ok=1; fi
      done
    fi
    if [[ $ok != 1 ]]; then fail "15.6 AK-env" "$AK_S: 컨테이너 '$cn' 마운트 '$AK_CA_PATH' — Secret $AK_CA_SECRET 볼륨의 readOnly true 마운트 정확히 하나(${c}개 · readOnly ${ro:-없음} · ⑥)"; fi
    # 이름 집합 = AK_ENV_NAMES(+ AK_BOOTSTRAP_DEPLOY는 worker-only일 때 AK_BOOTSTRAP_ENV) · 이름마다 한 번
    AK_A=("${names[@]}"); read -r -a AK_E <<< "$AK_ENV_NAMES"
    if [[ $name == "$AK_BOOTSTRAP_DEPLOY" && $AK_BOOTSTRAP_PHASE == worker-only ]]; then read -r -a be <<< "$AK_BOOTSTRAP_ENV"; AK_E+=("${be[@]}"); AK_NEN2=${#AK_E[@]}; fi
    if ! ak_cmp; then fail "15.6 AK-env" "$AK_S: 컨테이너 '$cn' env 이름 집합 ≠ 기록(AK_ENV_NAMES ${#AK_E[@]}개 · 이름마다 한 번) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑥)"; fi
  done
}

# 15.7 AK-node — 두 Deployment nodeSelector = 정확히 AK_NODE_SELECTOR(⑦)
ak_c15_7() {
  local name d e ok
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"; ok=1
    ak_keys "$d" spec template spec nodeSelector; ak_kplain
    AK_E=(); for e in $AK_NODE_SELECTOR; do AK_E+=("${e%%=*}"); done
    ak_cmp || ok=0
    for e in $AK_NODE_SELECTOR; do
      if ! ak_get "$d" spec template spec nodeSelector "${e%%=*}" || [[ $AK_V != "\"${e#*=}\"" ]]; then ok=0; fi
    done
    if [[ $ok != 1 ]]; then fail "15.7 AK-node" "$AK_S: nodeSelector ≠ 정확히 {$AK_NODE_SELECTOR}(⑦)"; fi
  done
}

# 15.8 AK-reload — 두 Deployment metadata.annotations = AK_DEPLOY_ANNOT의 값(문자열 · ⑧)
ak_c15_8() {
  local name d e k v
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"
    for e in $AK_DEPLOY_ANNOT; do
      k=${e%%=*}; v=${e#*=}
      if ! ak_get "$d" metadata annotations "$k" || [[ $AK_V != "\"$v\"" ]]; then fail "15.8 AK-reload" "$AK_S: 어노테이션 '$k' ${AK_V:-없음} — \"$v\"(⑧)"; fi
    done
  done
}

# 15.9 AK-bp — 두 Deployment의 configMap 볼륨이 가리키는 ConfigMap이 같은 렌더 · 같은 ns에 있다(⑨ — worker의 blueprint CM · server의 configMap 볼륨은 15.13이 막는다)
ak_c15_9() {
  local name d n j x cm vn found
  AK_NCM=0
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"
    ak_seqlen "$d" spec template spec volumes || true
    n=$AK_N
    for ((j = 0; j < n; j++)); do
      ak_get "$d" spec template spec volumes "$j" configMap || continue
      if ak_s "$d" spec template spec volumes "$j" configMap name; then cm=$AK_SV; else cm='?'; fi
      if ak_s "$d" spec template spec volumes "$j" name; then vn=$AK_SV; else vn="#$j"; fi
      found=0
      for ((x = 0; x < AK_NDOC; x++)); do
        if [[ ${AK_DKIND[$x]} == ConfigMap && ${AK_DNAME[$x]} == "$cm" && ${AK_DHASNS[$x]} == "${AK_DHASNS[$d]}" && ${AK_DNS[$x]} == "${AK_DNS[$d]}" ]]; then found=1; fi
      done
      if [[ $found == 1 ]]; then AK_NCM=$((AK_NCM + 1)); else fail "15.9 AK-bp" "$AK_S: ConfigMap '$cm' — 같은 렌더 · 같은 ns에 없음(configMap 볼륨 '$vn' — 없으면 FailedMount · ⑨)"; fi
    done
  done
}

# 15.10 AK-objects — 렌더 객체 (group, kind, ns, 이름) = AK_OBJECTS(단계 표식별) · 모든 객체 ns = AK_RELEASE_NS · 한 번씩 · 그 밖 0 · Ingress 꼴(⑩)
ak_ingress() { # <문서> — Ingress AK_INGRESS_NAME의 꼴(G2)
  local d=$1 e k v n ok
  ak_subj "$d"
  ak_keys "$d" spec; ak_kplain; AK_E=(ingressClassName rules)
  if ! ak_cmp; then fail "15.10 AK-objects" "$AK_S: spec 키 집합 ≠ {ingressClassName, rules} — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](defaultBackend · tls 금지 · ⑩)"; fi
  if ! ak_get "$d" spec ingressClassName || [[ $AK_V != "\"$AK_INGRESS_CLASS\"" ]]; then fail "15.10 AK-objects" "$AK_S: ingressClassName ${AK_V:-없음} — $AK_INGRESS_CLASS(⑩)"; fi
  ak_keys "$d" metadata annotations; ak_kplain
  AK_E=(); for e in $AK_INGRESS_ANNOT_KEYS; do AK_E+=("${e%%=*}"); done
  if ! ak_cmp; then fail "15.10 AK-objects" "$AK_S: 어노테이션 키 집합 ≠ 정확히 둘 — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](router.middlewares · router.tls.options 등 금지 · ⑩)"; fi
  for e in $AK_INGRESS_ANNOT_KEYS; do
    k=${e%%=*}; v=${e#*=}
    if ! ak_get "$d" metadata annotations "$k" || [[ $AK_V != "\"$v\"" ]]; then fail "15.10 AK-objects" "$AK_S: 어노테이션 ${k##*/} ≠ '$v'(${AK_V:-없음} · ⑩)"; fi
  done
  ak_seqlen "$d" spec rules || true
  n=$AK_N
  if [[ $n != 1 ]]; then fail "15.10 AK-objects" "$AK_S: host 규칙 ${n}개 — $AK_INGRESS_HOST 하나(⑩)"; return 0; fi
  if ! ak_get "$d" spec rules 0 host || [[ $AK_V != "\"$AK_INGRESS_HOST\"" ]]; then fail "15.10 AK-objects" "$AK_S: host ${AK_V:-없음} — $AK_INGRESS_HOST(⑩)"; fi
  ak_seqlen "$d" spec rules 0 http paths || true
  n=$AK_N
  if [[ $n != 1 ]]; then fail "15.10 AK-objects" "$AK_S: 경로 ${n}개 — $AK_INGRESS_PATH $AK_INGRESS_PATH_TYPE 하나(⑩)"; return 0; fi
  ok=1
  if ! ak_get "$d" spec rules 0 http paths 0 path || [[ $AK_V != "\"$AK_INGRESS_PATH\"" ]]; then ok=0; fi
  if ! ak_get "$d" spec rules 0 http paths 0 pathType || [[ $AK_V != "\"$AK_INGRESS_PATH_TYPE\"" ]]; then ok=0; fi
  if [[ $ok != 1 ]]; then fail "15.10 AK-objects" "$AK_S: 경로 ≠ $AK_INGRESS_PATH $AK_INGRESS_PATH_TYPE(⑩)"; fi
  ok=1
  ak_keys "$d" spec rules 0 http paths 0 backend; ak_kplain; AK_E=(service); ak_cmp || ok=0
  ak_keys "$d" spec rules 0 http paths 0 backend service; ak_kplain; AK_E=(name port); ak_cmp || ok=0
  if ! ak_get "$d" spec rules 0 http paths 0 backend service name || [[ $AK_V != "\"${AK_INGRESS_BACKEND%%:*}\"" ]]; then ok=0; fi
  ak_keys "$d" spec rules 0 http paths 0 backend service port; ak_kplain; AK_E=(name); ak_cmp || ok=0
  if ! ak_get "$d" spec rules 0 http paths 0 backend service port name || [[ $AK_V != "\"${AK_INGRESS_BACKEND#*:}\"" ]]; then ok=0; fi
  if [[ $ok != 1 ]]; then fail "15.10 AK-objects" "$AK_S: 백엔드 ≠ Service ${AK_INGRESS_BACKEND%%:*} 포트 이름 '${AK_INGRESS_BACKEND#*:}'(포트 번호 · resource 금지 · ⑩)"; fi
}
ak_c15_10() {
  local d e key nm gk kind ing=-1
  local -A want=() seen=()
  for e in $AK_OBJECTS; do
    ak_phase_ok "$e" || continue
    want["k:$AK_PE"]=1
  done
  AK_NOBJ=0; AK_NING=0
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_subj "$d"; AK_NOBJ=$((AK_NOBJ + 1))
    if [[ ${AK_DKIND[$d]} == Ingress ]]; then AK_NING=$((AK_NING + 1)); fi
    if [[ ${AK_DHASNS[$d]} != 1 || ${AK_DNS[$d]} != "$AK_RELEASE_NS" ]]; then
      fail "15.10 AK-objects" "$AK_S: metadata.namespace ${AK_DNS[$d]:-없음} — $AK_RELEASE_NS여야 한다(키가 없거나 다르면 FAIL · ⑩)"
      continue
    fi
    ap_gk "${AK_DAPI[$d]}" "${AK_DKIND[$d]}"
    key="$AP_GK/${AK_DNAME[$d]}"
    if [[ -z ${want["k:$key"]:-} ]]; then
      if [[ ${AK_DKIND[$d]} == Ingress && ${AK_DNAME[$d]} == "$AK_INGRESS_NAME" ]]; then
        fail "15.10 AK-objects" "$AK_S: Ingress 단계 $AK_INGRESS_PHASE — Ingress 0이어야 한다(AK_INGRESS_PHASE · ⑩)"
      else
        fail "15.10 AK-objects" "$AK_S: 객체 집합(AK_OBJECTS · $AK_INGRESS_PHASE · $AK_BOOTSTRAP_PHASE) 밖 — 차트 부가물 · additionalObjects · 패치로 생긴 것 0(⑩)"
      fi
    fi
    seen["k:$key"]=$(( ${seen["k:$key"]:-0} + 1 ))
    if [[ ${seen["k:$key"]} == 2 ]]; then fail "15.10 AK-objects" "$AK_S: 같은 객체 둘 이상 — 한 번만(⑩)"; fi
    if [[ ${AK_DKIND[$d]} == Ingress && ${AK_DNAME[$d]} == "$AK_INGRESS_NAME" && $ing -lt 0 ]]; then ing=$d; fi
  done
  for e in $AK_OBJECTS; do
    ak_phase_ok "$e" || continue
    key=$AK_PE
    [[ -z ${seen["k:$key"]:-} ]] || continue
    nm=${key##*/}; gk=${key%/*}; kind=${gk##*/}
    if [[ $kind == Ingress && $nm == "$AK_INGRESS_NAME" ]]; then
      fail "15.10 AK-objects" "$AK_L Ingress/$AK_RELEASE_NS/$nm: Ingress 단계 $AK_INGRESS_PHASE — Ingress $nm 정확히 하나(없음 · ⑩)"
    else
      fail "15.10 AK-objects" "$AK_L $kind/$AK_RELEASE_NS/$nm: 없음 — AK_OBJECTS($AK_INGRESS_PHASE · $AK_BOOTSTRAP_PHASE)의 객체(⑩)"
    fi
  done
  if [[ $ing -ge 0 ]]; then ak_ingress "$ing"; fi
}

# 15.12 AK-res — replicas · 주 컨테이너 requests · limits(문자열 정확 일치 · 단위 환산 0 · CPU limit 0 · ⑫)
ak_c15_12() {
  local name d mi cn e k lw ok
  local -a ka=()
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"
    if ! ak_get "$d" spec replicas || [[ $AK_V != "$AK_REPLICAS" ]]; then fail "15.12 AK-res" "$AK_S: replicas ${AK_V:-없음} ≠ $AK_REPLICAS(⑫)"; fi
    mi=${AK_MI[$name]:--1}
    [[ $mi -ge 0 ]] || continue
    ak_row "$AK_CONTAINERS" "$name" || true
    cn=$AK_ROW
    ok=1
    ak_keys "$d" spec template spec containers "$mi" resources requests; ak_kplain
    AK_E=(); for e in $AK_REQUESTS; do AK_E+=("${e%%=*}"); done
    ak_cmp || ok=0
    for e in $AK_REQUESTS; do
      if ! ak_get "$d" spec template spec containers "$mi" resources requests "${e%%=*}" || [[ $AK_V != "\"${e#*=}\"" ]]; then ok=0; fi
    done
    if [[ $ok != 1 ]]; then fail "15.12 AK-res" "$AK_S: 컨테이너 '$cn' resources.requests ≠ {$AK_REQUESTS}(문자열 정확 일치 · ⑫)"; fi
    if ak_get "$d" spec template spec containers "$mi" resources limits cpu; then fail "15.12 AK-res" "$AK_S: 컨테이너 '$cn' CPU limit — 있으면 안 된다(⑫)"; fi
    ak_row "$AK_LIMITS" "$name" || true
    lw=$AK_ROW; ok=1
    ak_keys "$d" spec template spec containers "$mi" resources limits; ak_kplain
    ka=(); for k in "${AK_A[@]}"; do if [[ $k != cpu ]]; then ka+=("$k"); fi; done
    AK_A=("${ka[@]}"); AK_E=(memory)
    ak_cmp || ok=0
    if ! ak_get "$d" spec template spec containers "$mi" resources limits memory || [[ $AK_V != "\"$lw\"" ]]; then ok=0; fi
    if [[ $ok != 1 ]]; then fail "15.12 AK-res" "$AK_S: 컨테이너 '$cn' resources.limits ≠ {memory=$lw}(CPU limit 0 · ⑫)"; fi
  done
}

# 15.13 AK-vol — Deployment마다 파드 volumes (이름, 출처 종류, 출처 이름) · 주 컨테이너 volumeMounts (이름, mountPath, readOnly) = AK_MOUNTS · subPath 0(⑬)
ak_c15_13() {
  local name d mi cn e r n j k vn kinds sname p ro
  local -a vols=() mnts=() av=() am=() src=() ks=()
  for name in $AK_DEPLOYS; do
    d=${AK_DI[$name]}; ak_subj "$d"; mi=${AK_MI[$name]:--1}
    ak_row "$AK_CONTAINERS" "$name" || true
    cn=$AK_ROW
    vols=(); mnts=(); av=(); am=()
    for e in $AK_MOUNTS; do
      [[ $e == "$name|"* ]] || continue
      r=${e#"$name|"}
      case ${r%%|*} in
        vol) vols+=("${r#vol|}") ;;
        mnt) mnts+=("${r#mnt|}") ;;
      esac
    done
    ak_seqlen "$d" spec template spec volumes || true
    n=$AK_N
    for ((j = 0; j < n; j++)); do
      if ak_s "$d" spec template spec volumes "$j" name; then vn=$AK_SV; else vn="?#$j"; fi
      ak_keys "$d" spec template spec volumes "$j"; ak_kplain; ks=("${AK_A[@]}")
      src=(); for k in "${ks[@]}"; do if [[ $k != name ]]; then src+=("$k"); fi; done
      sname='-'
      if [[ ${#src[@]} == 1 ]]; then
        kinds=${src[0]}
        case $kinds in
          secret) if ak_s "$d" spec template spec volumes "$j" secret secretName; then sname=$AK_SV; fi ;;
          configMap) if ak_s "$d" spec template spec volumes "$j" configMap name; then sname=$AK_SV; fi ;;
        esac
      else
        kinds="${src[*]}"; kinds=${kinds// /+}; kinds=${kinds:-(출처 없음)}
      fi
      av+=("$vn|$kinds|$sname")
    done
    AK_A=("${av[@]}"); AK_E=("${vols[@]}")
    if ! ak_cmp; then fail "15.13 AK-vol" "$AK_S: 볼륨 ≠ AK_MOUNTS(<이름>|<출처 종류>|<출처 이름> · 볼륨마다 출처 하나 · 정확히 한 번) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑬)"; fi
    [[ $mi -ge 0 ]] || continue
    ak_seqlen "$d" spec template spec containers "$mi" volumeMounts || true
    n=$AK_N
    for ((j = 0; j < n; j++)); do
      if ak_s "$d" spec template spec containers "$mi" volumeMounts "$j" name; then vn=$AK_SV; else vn="?#$j"; fi
      if ak_s "$d" spec template spec containers "$mi" volumeMounts "$j" mountPath; then p=$AK_SV; else p='?'; fi
      ro='-'
      if ak_get "$d" spec template spec containers "$mi" volumeMounts "$j" readOnly; then if [[ $AK_V == true ]]; then ro=ro; else ro=$AK_V; fi; fi
      am+=("$vn|$p|$ro")
      for k in subPath subPathExpr; do
        if ak_get "$d" spec template spec containers "$mi" volumeMounts "$j" "$k"; then fail "15.13 AK-vol" "$AK_S: 컨테이너 '$cn' 마운트 '$p' $k — 있으면 안 된다(⑬)"; fi
      done
    done
    AK_A=("${am[@]}"); AK_E=("${mnts[@]}")
    if ! ak_cmp; then fail "15.13 AK-vol" "$AK_S: 컨테이너 '$cn' 마운트 ≠ AK_MOUNTS(<이름>|<mountPath>|<ro · ->) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑬)"; fi
  done
}

# 15.11 AK-consumer — 저장소의 모든 렌더(부분 트리 포함)에서 store AK_STORE ExternalSecret의 키 자리(⑪): ⓐ data[].remoteRef.key · dataFrom[].extract.key의
#   마디에 빈 마디 · . · ..(위치 무관) ⓑ path.Clean 규칙으로 정규화한 키: AK_KV_PATH(· 아래) = AK_DIR 렌더에만 · AK_KV_OWNER = AK_KV_OWNER_DIRS 렌더에만 ·
#   그 경로(· AK_KV_PATH 아래)를 dataFrom(extract · path가 없거나 그 경로의 접두인 find)으로 잡는 것 0(어느 디렉터리든)
ak_badseg() { # <키> — 빈 마디(앞뒤 / · //) · . · ..가 있으면 0
  [[ "/$1/" == *//* || "/$1/" == */./* || "/$1/" == */../* ]]
}
ak_clean() { # <키> → AK_CLEAN(path.Clean과 같은 규칙 — 빈 마디 · .는 없애고 ..는 앞 마디를 지운다 · 뿌리 위로 가는 ..는 남긴다 · 결과가 비면 .)
  local seg
  local -a segs=() out=()
  IFS=/ read -r -a segs <<< "$1"
  for seg in "${segs[@]}"; do
    case $seg in
      ''|.) ;;
      ..) if [[ ${#out[@]} -gt 0 && ${out[-1]} != .. ]]; then unset 'out[-1]'; else out+=(..); fi ;;
      *) out+=("$seg") ;;
    esac
  done
  local IFS=/
  AK_CLEAN="${out[*]}"
  if [[ -z $AK_CLEAN ]]; then AK_CLEAN=.; fi
}
ak_findhit() { # <정규화 path> — find path가 뿌리(.)이거나 AK_KV_PATH · AK_KV_OWNER의 접두(마디 단위 · 같은 경로 포함)이거나 AK_KV_PATH 아래면 0
  local t
  if [[ $1 == . ]]; then return 0; fi
  for t in "$AK_KV_PATH" "$AK_KV_OWNER"; do
    if [[ $t == "$1" || $t == "$1"/* ]]; then return 0; fi
  done
  [[ $1 == "$AK_KV_PATH"/* ]]
}
ak_consumer() { # → AK_CONS_TXT(PASS 줄 조각)
  local i t ns n kj key norm sp lbl s nes=0 nr=0
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered ]] || continue
    [[ ${SRC_CONTENT[$i]} == *"$AK_STORE"* ]] || continue      # store 이름이 없는 렌더는 대상이 없다(yq를 부르지 않는다)
    nr=$((nr + 1)); sp=${SRC_PATH[$i]}; lbl=${SRC_LABEL[$i]}
    if ! ap_extract "$i" "$YQ_AK_ES" 'E=2 D=3 X=3 F=3'; then fail "15.11 AK-consumer" "$lbl: yq 추출 실패(ExternalSecret — $AP_XWHY) — fail-closed(⑪)"; continue; fi
    while IFS=$YQ_SEP read -r t ns n kj; do
      [[ -n $t ]] || continue
      s="$lbl ExternalSecret/$ns/$n"
      if [[ $t == E ]]; then nes=$((nes + 1)); continue; fi
      if [[ $kj == null ]]; then
        if [[ $t == F ]]; then fail "15.11 AK-consumer" "$s: dataFrom find — path 없음(kv 전체를 잡는다 · ⑪ ⓑ)"; fi
        continue
      fi
      if ! ap_unjson "$kj"; then fail "15.11 AK-consumer" "$s: 키 $kj 판독 불가(이스케이프 · 문자열 아님 — fail-closed · ⑪)"; continue; fi
      key=$AP_S
      if [[ $t != F ]] && ak_badseg "$key"; then fail "15.11 AK-consumer" "$s: 키 마디 — '$key'에 빈 마디 · '.' · '..'(위치와 무관 · ⑪ ⓐ)"; fi
      ak_clean "$key"
      norm=$AK_CLEAN
      case $t in
        D)
          if [[ $norm == "$AK_KV_PATH" || $norm == "$AK_KV_PATH"/* ]]; then
            if [[ $sp != "$AK_DIR" ]]; then fail "15.11 AK-consumer" "$s: data 키 '$key'(정규화 '$norm') — $AK_KV_PATH(· 아래 경로)를 읽는 ExternalSecret은 $AK_DIR 렌더에만(⑪ ⓑ)"; fi
          elif [[ $norm == "$AK_KV_OWNER" ]]; then
            if [[ " $AK_KV_OWNER_DIRS " != *" $sp "* ]]; then fail "15.11 AK-consumer" "$s: data 키 '$key'(정규화 '$norm') — $AK_KV_OWNER는 {${AK_KV_OWNER_DIRS// /, }} 렌더에만(⑪ ⓑ)"; fi
          fi ;;
        X)
          if [[ $norm == "$AK_KV_PATH" || $norm == "$AK_KV_PATH"/* || $norm == "$AK_KV_OWNER" ]]; then
            fail "15.11 AK-consumer" "$s: dataFrom extract '$key'(정규화 '$norm') — $AK_KV_PATH(· 아래) · $AK_KV_OWNER를 dataFrom으로 잡는 ExternalSecret 0(어느 디렉터리든 · ⑪ ⓑ)"
          fi ;;
        F)
          if ak_findhit "$norm"; then fail "15.11 AK-consumer" "$s: dataFrom find path '$key'(정규화 '$norm') — $AK_KV_PATH · $AK_KV_OWNER의 접두 · 그 아래를 잡는 find 0(⑪ ⓑ)"; fi ;;
      esac
    done <<< "$AP_X"
  done
  AK_CONS_TXT="소비자 자리(store $AK_STORE ExternalSecret ${nes}개 · 렌더 ${nr}개)"
}

# ⓪ 차트 캐시(검사 15.0 · 16.0 · 17.0 공용 — 계약 15 ⓪ 「검사 16 ⓪과 같은 규칙」 · T082 보정 2026-12-11 · 17.0은 T098): kustomize --enable-helm은
#   <디렉터리>/charts/<차트>-<판>/<차트>가 있으면 받지 않고 그 사본을 렌더한다(Argo repo-server도 같은 체크아웃에서 같다). 그래서 커밋된 캐시는
#   tgz 대조(ak_chart_tgz · fga_chart_tgz · mon_chart_tgz)를 비켜 간다. 렌더가 만든 추적되지 않는 캐시(.gitignore 대상)는 허용하고, Git 인덱스가 이 charts/ 아래
#   파일을 하나라도 추적하면 실패한다. 진단 문구는 이 함수 하나에만 둔다(세 검사가 같은 글자를 찍는다 — 주어 · 번호는 부른 쪽이 붙인다).
chart_cache_ok() { # <렌더 디렉터리(ROOT 기준)> → 0 = 통과 · 1 = 실패(CHART_CACHE_WHY = 진단)
  local dir=$1 tracked parent
  CHART_CACHE_WHY=''
  if ! tracked=$(git -C "$ROOT" ls-files -- "$dir/charts" 2>/dev/null); then
    # Git 밖의 사본은 디스크에 캐시가 없을 때만 통과한다. Git 작업 트리 안에서 인덱스를 읽지 못하면 실패한다.
    parent=$ROOT
    while [[ -n $parent && ! -e "$parent/.git" && ! -L "$parent/.git" ]]; do parent=${parent%/*}; done
    if [[ -n $parent || -n ${GIT_DIR:-} || -e "$ROOT/$dir/charts" || -L "$ROOT/$dir/charts" ]]; then
      CHART_CACHE_WHY='Git 인덱스를 읽을 수 없어 차트 캐시 추적 여부를 확인할 수 없다(⓪)'
    fi
  elif [[ -n $tracked ]]; then
    CHART_CACHE_WHY='Git 인덱스에 추적 파일이 있다 — Helm 인플레이트 캐시는 추적할 수 없다(⓪)'
  fi
  [[ -z $CHART_CACHE_WHY ]]
}

# 15.0 AK-render + 15.1–15.10 · 15.12 · 15.13 → AK_ST(ok · none-dir · none-deploy · fail · skip) · AK_PTXT(ok일 때 PASS 줄 본문)
ak_main() {
  local kfile idx=-1 i d n name nd=0 bad=0 e a b c svc='' cns='' req='' lim='' env3='' ann='' bt
  local -A dc=()
  AK_ST=fail; AK_L="$AK_DIR (rendered)"; AK_TGZ_TXT=''; AK_CHART_VER=''; AK_DI=(); AK_MI=()
  # 단계 표식 값(계약 「(T080)」 줄의 사본) — 모르는 값이면 기대 집합을 정할 수 없다(fail-closed)
  if [[ $AK_INGRESS_PHASE != g1 && $AK_INGRESS_PHASE != g2 ]] || [[ $AK_BOOTSTRAP_PHASE != worker-only && $AK_BOOTSTRAP_PHASE != none ]]; then
    fail "15.0 AK-render" "tests/validate.sh 단계 표식 AK_INGRESS_PHASE='$AK_INGRESS_PHASE' · AK_BOOTSTRAP_PHASE='$AK_BOOTSTRAP_PHASE' — g1|g2 · worker-only|none만(fail-closed · ⑩ · ④)"
    return 0
  fi
  if ! kfile=$(kust_file_in "$ROOT/$AK_DIR"); then
    if [[ $ROOT == "$REPO_ROOT" ]]; then fail "15.0 AK-render" "$AK_DIR/kustomization.yaml 없음 — 저장소 루트에 platform/authentik 컴포넌트가 없다(fail-closed · ⓪)"
    else AK_ST=none-dir; fi
    return 0
  fi
  # ⓪ 차트 캐시 — 커밋된 charts/ 캐시는 tgz 대조를 비켜 간다(chart_cache_ok — 16.0과 같은 판정 · helm 도구 판정보다 먼저)
  if ! chart_cache_ok "$AK_DIR"; then fail "15.0 AK-render" "$AK_DIR/charts: $CHART_CACHE_WHY"; return 0; fi
  if grep -Eq '^[[:space:]]*helmCharts:' "$kfile" && ! need_tool "15 AK" helm; then AK_ST=skip; return 0; fi
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == "$AK_DIR" ]]; then idx=$i; fi
  done
  if [[ $idx -lt 0 ]]; then
    fail "15.0 AK-render" "$AK_DIR 렌더 결과 없음 — kustomize build가 실패했거나 건너뛰었다(검사 1의 KUST 줄 — 차트 가드 · 12.1 차트 출처 판정 포함). 판정할 대상이 없으므로 fail-closed(⓪)"
    return 0
  fi
  AK_L=${SRC_LABEL[$idx]}
  if ! ak_load "$idx" || ! ak_objects; then fail "15.0 AK-render" "$AK_L: yq 추출 실패(노드 행 · kind · apiVersion · metadata.name을 판독할 수 없는 문서 — fail-closed · ⓪)"; return 0; fi
  ak_chart_tgz "$kfile"
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == Deployment ]] || continue
    nd=$((nd + 1)); name=${AK_DNAME[$d]}
    dc["k:$name"]=$(( ${dc["k:$name"]:-0} + 1 ))
    if [[ " $AK_DEPLOYS " == *" $name "* ]]; then AK_DI[$name]=$d; fi
  done
  if [[ $nd == 0 ]]; then
    if [[ $ROOT == "$REPO_ROOT" ]]; then fail "15.0 AK-render" "$AK_L: Deployment 0개 — 저장소 루트에서는 ${AK_DEPLOYS// /, }가 있어야 한다(fail-closed · ⓪)"
    else AK_ST=none-deploy; fi
    return 0
  fi
  for name in $AK_DEPLOYS; do
    n=${dc["k:$name"]:-0}
    if [[ $n == 0 ]]; then fail "15.0 AK-render" "$AK_L: Deployment $name 없음 — 판정할 대상이 없다(fail-closed · ⓪)"; bad=1
    elif [[ $n -gt 1 ]]; then fail "15.0 AK-render" "$AK_L: Deployment $name ${n}개 — 둘 이상(정확히 하나 — 이름으로 센다: 다른 ns의 같은 이름 포함 · ⓪)"; bad=1
    fi
  done
  [[ $bad == 0 ]] || return 0
  ak_c15_1; ak_c15_2; ak_c15_3; ak_c15_4; ak_c15_5; ak_c15_6; ak_c15_7; ak_c15_8; ak_c15_9; ak_c15_10; ak_c15_12; ak_c15_13
  # 그룹 PASS 줄 본문(상수에서 만든다 — 값을 두 번 적지 않는다)
  for e in $AK_SVC_PORTS; do IFS=: read -r a b c <<< "$e"; svc+="${svc:+, }$a $b->$c"; done
  for e in $AK_CONTAINERS; do cns+="${cns:+/}${e#*=}"; done
  for e in $AK_REQUESTS; do req+="${req:+/}${e#*=}"; done
  for e in $AK_LIMITS; do lim+="${lim:+/}${e#*=}"; done
  for e in $AK_ENV_EXACT; do a=${e%%=*}; env3+="${env3:+ · }${a##*__} ${e#*=}"; done
  for e in $AK_DEPLOY_ANNOT; do a=${e%%=*}; ann+="${ann:+ · }${a##*/} ${e#*=}"; done
  if [[ $AK_BOOTSTRAP_PHASE == worker-only ]]; then bt="$AK_BOOTSTRAP_DEPLOY만(worker-only)"; else bt="0(none)"; fi
  AK_PTXT="Service $AK_SERVICE ClusterIP {$svc} · SA/RBAC 0 · automount false ×2 · securityContext 4항목 ×2 · host 이름공간 · hostPort 0 · 컨테이너 $cns 하나씩(init 0 · command 0 · lifecycle 0 · 프로브 = 기록 꼴) · 차트 Secret 키 $AK_SECN = 기록값 $AK_SECV 행(비밀 키 0) · env 비밀 = secretKeyRef(ES $AK_NES · 짝 $AK_NREF) · ES data = 표($AK_NES · target Owner) · env 이름 $AK_NEN1/$AK_NEN2 · envFrom [$AK_ENVFROM_SECRET] ×2 · bootstrap = $bt · image $AK_IMAGE_REPO:$AK_SECV@sha256 = 기록값 ×2 · $AK_TGZ_TXT · $env3 · nodeSelector $AK_NODE_SELECTOR · $ann · blueprint CM $AK_NCM · 객체 $AK_NOBJ 정확(ns $AK_RELEASE_NS · $AK_INGRESS_PHASE · $AK_BOOTSTRAP_PHASE) · Ingress $AK_NING · replicas $AK_REPLICAS ×2 · requests $req · limits $lim · 볼륨 · 마운트 = 기록 집합"
  AK_ST=ok
}

check_15_authentik() {
  header 15 "Authentik 렌더(T080 · 계약 §validate.yml 4 「(T080) platform/authentik 렌더」) — 15.0 렌더 · 차트 tgz · 15.1 Service · 15.2 SA/RBAC · 15.3 PSA · 컨테이너 꼴 · 프로브 · 15.4 비밀 · ES data · 15.5 image · 15.6 env · 15.7 nodeSelector · 15.8 어노테이션 · 15.9 blueprint CM · 15.10 객체 · Ingress · 15.11 소비자 자리(저장소 렌더 전체) · 15.12 replicas · resources · 15.13 볼륨 · 마운트"
  need_tool "15 AK" yq || return 0
  need_tool "15 AK" kustomize || return 0
  local f0=$N_FAIL
  AK_PTXT=''; AK_CONS_TXT=''
  ak_main
  ak_consumer
  case $AK_ST in
    ok) finish_group "15 AK" "$AK_L: $AK_PTXT · $AK_CONS_TXT" "$f0" ;;
    none-dir) finish_group "15 AK" "$AK_DIR 없음 — 부분 트리(픽스처)라 대상 없음 · $AK_CONS_TXT" "$f0" ;;
    none-deploy) finish_group "15 AK" "$AK_L: Deployment 0개 — 부분 트리(픽스처)라 대상 없음 · $AK_CONS_TXT" "$f0" ;;
  esac
}


# -----------------------------------------------------------------------------
# 검사 17 MON(T098 · 계약 §validate.yml 4 「(T098 보정 2026-12-14) platform/monitoring 렌더(검사 17 MON)」 ⓪–⑭ — 검사 번호 · 이름 · FAIL 조건의 정본은 그 계약
#   줄이다. 상수 MON_*는 계약 줄의 사본이다(머리 상수 절 「검사 17 MON」). (r2) ⑭ = 17.14 MON-cfg(Alloy 설정 겹 방어 — mon_c17_14_* · 「대상 없음」은 ⓪–⑫와 같다).
#   ⚠ 값 안의 URL · 경로 글자를 FAIL 줄에 싣는 것은 ② ⑭뿐이고 그 값은 렌더 Alloy 설정 글자다(비밀 0 — 자격은 remote.kubernetes.secret 참조로만 들어온다).
#   대상 = platform/monitoring의 kustomize 렌더(검사 1이 만든 렌더 — 다시 빌드하지 않는다). ② 뒤쪽(ExternalSecret grafana-cloud-credentials)과 ⑬만 저장소의 모든
#   렌더(부분 트리 포함)를 본다(mon_repo — 대상 없음에서도 돈다). values 문장(② ③ ④ ⑦ ⑨ ⑪)은 kustomization에 k8s-monitoring 차트 항목이 있을 때만 대조한다(렌더 사본
#   픽스처에는 values가 없다 — PASS 줄이 「values 대조 0」을 적는다).
#   판정 재료: 검사 15의 노드 행 표(ak_load · ak_get · ak_s · ak_keys · ak_cmp …)를 그대로 쓰고(그 함수들은 AK_T를 다시 채운다 — 검사 15가 끝난 뒤라 안전),
#   Alloy CR의 spec 하위 맵은 yq `sort_keys(..) | to_json(0)` 글자로 통째 대조한다(YQ_MON_CR — CR마다 한 줄). Alloy 설정(ConfigMap config.alloy)은 mon_scan(POSIX awk —
#   문자열 · 주석을 건너뛰는 블록 · 속성 스캐너)으로 읽는다.
#   FAIL 줄: `17.n MON-<이름> — platform/monitoring (rendered) <kind>/<ns>/<name>: <주제> …`(클러스터 범위는 <kind>/<name> · values는 `<kustomization> values <키>` ·
#   ② 뒤쪽 · ⑬은 `<디렉터리> (rendered) <kind>/…`). 「: 」 뒤 첫 낱말이 주제다(자기검사가 거기까지 고정한다 — 바꾸면 validate.tests.sh 「검사 17 MON」 절을 함께 고친다).
#   값은 계약 값(이름 · 포트 · 경로 · 판 · digest)과 꼴만 싣는다 — Secret 데이터 · URL 값은 없다(이 렌더에는 비밀이 없다 — Secret 0이 ②).
#   대상 없음: 부분 트리(픽스처)에서 platform/monitoring이 없거나 그 렌더에 Alloy CR이 0개면 ⓪–⑫는 대상 없음이다. 저장소 루트에서는 둘 다 FAIL(fail-closed).
# -----------------------------------------------------------------------------
declare -A MON_DI=() MON_DOC=() MON_SCAN=() MON_SCANERR=() MON_CRF=()
MON_L=''; MON_S=''; MON_ST=''; MON_PTXT=''; MON_XTXT=''; MON_VTXT=''; MON_TGZ_TXT=''; MON_CHART_VER=''; MON_VER=''; MON_IDX=-1; MON_KFILE=''; MON_RK=''
MON_HASVAL=0; MON_LS=''; MON_RI=''; MON_NOBJ=0; MON_NIMG=0; MON_NRKS=0; MON_NBIND=0
RE_MON_IMG='@sha256:[0-9a-f]{64}$'
# Alloy CR 한 줄(US 구분 — 필드 순서 = mon_crfacts의 MON_CRF 키 순서): 이름 · spec.image · configReloader.image · configReloader.securityContext · rbac.create ·
#   networkPolicy · networkPolicy.enabled · ingress · ingress.enabled · alloy.mounts · controller.volumes.extra · hostPath 수(controller.volumes · alloy.mounts 아래 어디든) ·
#   controller의 host 키 목록 · alloy.securityContext · alloy.enableReporting · controller.type · controller.replicas · alloy.extraPorts · extraPorts 꼴(<이름>:<port>:<targetPort>:<protocol>
#   정렬). 맵 값은 sort_keys(..) | to_json(0)이라 키 순서와 무관하고 없는 경로는 null이다. 불리언이 든 자리는 `//`를 쓰지 않는다(false가 대체값으로 바뀐다 — [..] | .[0]).
# shellcheck disable=SC2016
YQ_MON_CR='select(kind == "map") | select(((.kind // "") | tostring) == "Alloy") | [ ((.metadata.name // "-") | tostring), (.spec.image | sort_keys(..) | to_json(0)), (.spec.configReloader.image | sort_keys(..) | to_json(0)), (.spec.configReloader.securityContext | sort_keys(..) | to_json(0)), (.spec.rbac.create | to_json(0)), (.spec.networkPolicy | sort_keys(..) | to_json(0)), ([.spec.networkPolicy | select(kind == "map") | .enabled] | .[0] | to_json(0)), (.spec.ingress | sort_keys(..) | to_json(0)), ([.spec.ingress | select(kind == "map") | .enabled] | .[0] | to_json(0)), (.spec.alloy.mounts | sort_keys(..) | to_json(0)), (.spec.controller.volumes.extra | sort_keys(..) | to_json(0)), ([(.spec.controller.volumes, .spec.alloy.mounts) | .. | select(kind == "map") | select(has("hostPath"))] | length | tostring), ([((.spec.controller | select(kind == "map")) // {}) | keys | .[] | select(. == "hostNetwork" or . == "hostPID" or . == "hostIPC")] | to_json(0)), (.spec.alloy.securityContext | sort_keys(..) | to_json(0)), (.spec.alloy.enableReporting | to_json(0)), (.spec.controller.type | to_json(0)), (.spec.controller.replicas | to_json(0)), (.spec.alloy.extraPorts | sort_keys(..) | to_json(0)), ([((.spec.alloy.extraPorts | select(kind == "seq")) // [])[] | select(kind == "map") | (((.name // "-") | tostring) + ":" + ((.port // "-") | tostring) + ":" + ((.targetPort // "-") | tostring) + ":" + ((.protocol // "-") | tostring) + ":" + ((.appProtocol // "-") | tostring))] | sort | join(" ")) ] | join(strenv(YQ_SEP))'
MON_CRF_KEYS='img rimg rsc rbac np npe ing inge mounts vextra nhp hostk sc rep type repl eports ptup'
# (T098 보정 2026-12-15 — 리뷰 r1) Alloy CR 둘째 줄(⑧ ⑫) — 따로 부른다: 위 식의 `<없는 경로> | sort_keys(..)`는 그 경로를 null로 문서에 만든다(yq 4.53.6 실측 — 같은 식
#   뒤쪽의 spec 글자에 ingress · networkPolicy · configReloader.securityContext: null이 끼었다). 이 식은 없는 경로에 sort_keys를 걸지 않는다(select로 거른 뒤).
#   자리: 이름 · spec 전체(맨 앞 — 뒤의 경로 읽기가 없는 키를 null로 만들기 전에 · sort_keys · to_json) · spec · spec.alloy · spec.controller · spec.configReloader 키(정렬 ·
#   쉼표 — 맵이 아니면 -) · spec.nameOverride · spec.alloy.configMap · spec.crds(맵이면 sort_keys · to_json — 아니면 그 값 to_json) · extraPorts 항목마다 키(정렬 ·
#   쉼표 — 항목은 공백 · 맵이 아니면 ?)
# shellcheck disable=SC2016
YQ_MON_CR2='select(kind == "map") | select(((.kind // "") | tostring) == "Alloy") | [ ((.metadata.name // "-") | tostring), ((.spec | select(kind == "map") | sort_keys(..) | to_json(0)) // (.spec | to_json(0))), (((.spec | select(kind == "map") | keys | sort | join(",")) // "-") | tostring), (((.spec.alloy | select(kind == "map") | keys | sort | join(",")) // "-") | tostring), (((.spec.controller | select(kind == "map") | keys | sort | join(",")) // "-") | tostring), (((.spec.configReloader | select(kind == "map") | keys | sort | join(",")) // "-") | tostring), (.spec.nameOverride | to_json(0)), ((.spec.alloy.configMap | select(kind == "map") | sort_keys(..) | to_json(0)) // (.spec.alloy.configMap | to_json(0))), ((.spec.crds | select(kind == "map") | sort_keys(..) | to_json(0)) // (.spec.crds | to_json(0))), ([((.spec.alloy.extraPorts | select(kind == "seq")) // [])[] | ((select(kind == "map") | keys | sort | join(",")) // "?")] | join(" ")) ] | join(strenv(YQ_SEP))'
MON_CRF2_KEYS='spec skeys akeys ckeys rkeys nov cm crds pkeys'
# values(kustomization helmCharts의 k8s-monitoring 항목 valuesInline — explode). V = 한 줄(③ ③ ④ ④ ⑦ ⑦ ⑨ ⑪ ⑪ ② ④ ⑪ 순서 — 끝 둘은 r1: alloy-operator.rbac.create · applicationObservability.metrics.enabled) · D = 목적지마다 한 줄(②)
# shellcheck disable=SC2016
YQ_MON_VALUES='explode(.) | ((.helmCharts | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.name // "") | tostring) == strenv(MON_CHART_NAME)) | ((.valuesInline | select(kind == "map")) // {}) as $v | ( ( [ "V", ($v.annotationAutodiscovery.bearerToken.enabled | to_json(0)), ([$v.annotationAutodiscovery.namespaces | select(kind == "seq") | sort] | .[0] | to_json(0)), ($v["alloy-operator"].ownNamespaceOnly | to_json(0)), ($v["alloy-operator"].rbac.createClusterRoles | to_json(0)), ($v.collectors["alloy-metrics"].presets | to_json(0)), ($v.collectors["alloy-logs"].presets | to_json(0)), ($v["alloy-operator"].waitForAlloyRemoval.enabled | to_json(0)), ($v.applicationObservability.destinations | to_json(0)), ($v.applicationObservability.logs.enabled | to_json(0)), ([$v.destinations | select(kind == "map") | keys | sort] | .[0] | to_json(0)), ($v["alloy-operator"].rbac.create | to_json(0)), ($v.applicationObservability.metrics.enabled | to_json(0)) ] | join(strenv(YQ_SEP)) ), ( ((($v.destinations | select(kind == "map")) // {}) | to_entries | .[] | [ "D", (.key | tostring), (.value.type | to_json(0)), (.value.urlFrom | to_json(0)), (.value.auth.type | to_json(0)), (.value.auth.usernameKey | to_json(0)), (.value.auth.passwordKey | to_json(0)), (.value.secret.create | to_json(0)), (.value.secret.name | to_json(0)), (.value.secret.namespace | to_json(0)), (.value.protocol | to_json(0)), (.value.metrics.enabled | to_json(0)), (.value.logs.enabled | to_json(0)), (.value.traces.enabled | to_json(0)) ] | join(strenv(YQ_SEP))) ) )'
# ② 뒤쪽 — 렌더의 ExternalSecret 한 줄: ns · 이름 · 실효 target 이름(spec.target.name — 없으면 metadata.name: ESO 기본) · store kind · store 이름 · creationPolicy ·
#   dataFrom 키 유무 · data 수(목록이 아니면 -1) · data 항목 꼴(<항목 키>;<remoteRef 키>;<secretKey>;<key>;<property>를 |로 — 맵이 아니면 ?). 걸러 내는 select는 as 바인딩보다 앞(YQ_AK_ES 주석)
# shellcheck disable=SC2016
YQ_MON_ES='select(kind == "map") | select(((.kind // "") | tostring) == "ExternalSecret") | ((.spec | select(kind == "map")) // {}) as $sp | [ (((.metadata | select(kind == "map") | .namespace) // "-") | tostring), (((.metadata | select(kind == "map") | .name) // "-") | tostring), ((($sp.target | select(kind == "map") | .name) // (.metadata | select(kind == "map") | .name) // "-") | tostring), ((($sp.secretStoreRef | select(kind == "map") | .kind) // "-") | tostring), ((($sp.secretStoreRef | select(kind == "map") | .name) // "-") | tostring), ((($sp.target | select(kind == "map") | .creationPolicy) // "-") | tostring), ($sp | has("dataFrom") | tostring), ((($sp.data | select(kind == "seq") | length) // -1) | tostring), ([ (($sp.data | select(kind == "seq")) // [])[] | ((select(kind == "map") | ((keys | sort | join(",")) + ";" + ((.remoteRef | select(kind == "map") | keys | sort | join(",")) // "-") + ";" + ((.secretKey // "-") | tostring) + ";" + (((.remoteRef | select(kind == "map") | .key) // "-") | tostring) + ";" + (((.remoteRef | select(kind == "map") | .property) // "-") | tostring))) // "?") ] | join("|")) ] | join(strenv(YQ_SEP))'
# ⑬ — 렌더 문서 한 줄: apiVersion · kind · ns(없으면 -) · 이름 · 주체(<kind>:<ns>/<이름>을 쉼표로)
# shellcheck disable=SC2016
YQ_MON_SCOPE='select(kind == "map") | [ ((.apiVersion // "") | tostring), ((.kind // "") | tostring), (((.metadata | select(kind == "map") | .namespace) // "-") | tostring), (((.metadata | select(kind == "map") | .name) // "-") | tostring), ([ ((.subjects | select(kind == "seq")) // [])[] | select(kind == "map") | (((.kind // "") | tostring) + ":" + ((.namespace // "") | tostring) + "/" + ((.name // "") | tostring)) ] | join(",")) ] | join(strenv(YQ_SEP))'
# Alloy 설정(River) 스캐너 — POSIX awk(mawk · gawk 공통 — 정규식 간격 {n} · match 배열 · gensub를 쓰지 않는다). 출력(us 구분 · 한 줄 하나):
#   B <블록 번호> <부모 블록 번호(0 = 뿌리)> <블록 이름> <라벨(따옴표 포함 · 없으면 빈 값)> <줄 번호> · A <블록 번호> <속성 이름> <값 글> <줄 번호> ·
#   X <줄 번호> <사유>(판독 실패 — 그 설정은 fail-closed). 문자열("…" — 역슬래시 이스케이프 · `…` — 여러 줄) · 주석(// · /* */) 안의 괄호는 세지 않는다.
#   skel = 문자열을 @(raw는 %)로 바꾼 줄 — 꼴 판정 · 괄호 셈은 skel로, 이름 · 값은 code(주석만 뺀 줄)로 읽는다.
#   (T098 보정 2026-12-15 — 리뷰 r1 · 계약 ③ 스캐너 문장) 줄마다 정확히 셋 가운데 하나다 — 블록 머리(줄 머리의 <식별자(점 포함)> [<공백> <문자열 라벨>] { ·
#   { 뒤는 비거나 } 하나 — `stage.docker {}`) · 속성(줄 머리의 <식별자> = … — 값의 ( [ {가 닫히지 않았거나 `…`가 열려 있으면 다음 줄들을 앞뒤 공백을 걷어
#   공백 하나로 이어 한 값으로 읽고, 다 닫힌 줄에서 A 행 하나를 낸다 — 객체 · 목록 리터럴 안의 줄은 따로 행을 내지 않는다) · 닫는 괄호(} 와 공백뿐).
#   블록 머리 줄 { 뒤의 본문(한 줄 블록 — Alloy v1.18.1은 받는다: 2026-12-15 alloy fmt 실측) · 블록 밖 속성 · 괄호 짝이 맞지 않는 값 · 그 밖의 줄은 판독 실패다
#   — 판정 행에 드러나지 않는 속성을 두지 않으려고(리뷰 A가 지적한 「머리 줄의 속성」 우회) 받아들이지 않는다.
#   (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ③ 「r2」 · ⑭ ⓒ) skel(문자열 · 주석 밖)에서 점 옆 공백(줄 안)이 있거나 점으로 시작하거나 끝나는 줄(여러 줄 값의 줄 경계 —
#   이은 글의 점 옆 공백과 같다)도 판독 실패다. Alloy는 `remote .kubernetes.secret…`(공백 · 줄바꿈 · 주석을 끼운 꼴)을 `remote.kubernetes.secret…`과 같은 참조로
#   읽는다(alloy fmt v1.18.1이 공백을 지운다 — 리뷰 rr1 N2). 정규화해 받지 않는다 — 판정 정규식이 보지 못하는 글꼴을 남기지 않으려고 fail-closed. 주석(/* */)은 skel ·
#   code에서 지운 뒤 보므로 `remote/* */.kubernetes`는 공백 없는 참조로 판정에 드러난다.
MON_AWK_SCAN='BEGIN { nb = 0; sp = 0; inraw = 0; incom = 0; bad = ""; acc = 0 }
function trim(x) { sub(/^[ \t]+/, "", x); sub(/[ \t]+$/, "", x); return x }
function depth(x,   j, ch, d) { d = 0; for (j = 1; j <= length(x); j++) { ch = substr(x, j, 1); if (ch == "{" || ch == "[" || ch == "(") d++; else if (ch == "}" || ch == "]" || ch == ")") d-- } return d }
{
  line = $0; sub(/\r$/, "", line)
  startraw = inraw; code = ""; skel = ""; lab = ""; s = ""; L = length(line); instr = 0; i = 1
  while (i <= L) {
    c = substr(line, i, 1)
    if (incom) { if (c == "*" && substr(line, i + 1, 1) == "/") { incom = 0; i += 2 } else { i++ } continue }
    if (inraw) { code = code c; if (c == "`") { inraw = 0; skel = skel "%" } i++; continue }
    if (instr) {
      code = code c; s = s c
      if (c == "\\") { code = code substr(line, i + 1, 1); s = s substr(line, i + 1, 1); i += 2; continue }
      if (c == "\"") { instr = 0; skel = skel "@"; if (lab == "") lab = s }
      i++; continue
    }
    if (c == "/" && substr(line, i + 1, 1) == "/") break
    if (c == "/" && substr(line, i + 1, 1) == "*") { incom = 1; i += 2; continue }
    if (c == "\"") { instr = 1; s = c; code = code c; i++; continue }
    if (c == "`") { inraw = 1; code = code c; i++; continue }
    code = code c; skel = skel c; i++
  }
  if (instr) bad = "닫히지 않은 문자열"
  if (bad == "") {
    t = trim(code); k = trim(skel)
    if (k ~ /[ \t]\.|\.[ \t]|^\.|\.$/) {
      bad = "점 옆 공백 · 점으로 시작하거나 끝나는 줄(문자열 · 주석 밖 — Alloy는 같은 참조로 읽는다 · 정규화하지 않고 판독 실패 · ⑭ ⓒ)"
    } else if (acc) {
      if (t != "") av = av " " t
      ad += depth(k)
      if (ad < 0) bad = "괄호 짝이 맞지 않는 속성 값(" an ")"
      else if (ad == 0 && !inraw) { print "A" us ab us an us av us anr; acc = 0 }
    } else if (startraw) {
      bad = "속성 밖의 여러 줄 문자열"
    } else if (t == "") {
    } else if (k ~ /^[A-Za-z_][A-Za-z0-9_.]*([ \t]+@)?[ \t]*\{/) {
      nm = k; sub(/[^A-Za-z0-9_.].*$/, "", nm)
      if (k !~ /^[A-Za-z_][A-Za-z0-9_.]*[ \t]+@/) lab = ""
      rest = k; sub(/^[A-Za-z_][A-Za-z0-9_.]*([ \t]+@)?[ \t]*\{/, "", rest)
      nb++; print "B" us nb us (sp > 0 ? st[sp] : 0) us nm us lab us NR
      sp++; st[sp] = nb
      if (inraw) bad = "블록 머리 줄의 여러 줄 문자열"
      else if (rest ~ /^[ \t]*\}[ \t]*$/) sp--
      else if (rest !~ /^[ \t]*$/) bad = "블록 머리 줄 { 뒤에 본문이 있다(한 줄 블록 — 판독하지 않는다)"
    } else if (k ~ /^[A-Za-z_][A-Za-z0-9_]*[ \t]*=([^=]|$)/) {
      an = t; sub(/[^A-Za-z0-9_].*$/, "", an)
      av = t; sub(/^[A-Za-z0-9_]*[ \t]*=[ \t]*/, "", av)
      rest = k; sub(/^[A-Za-z_][A-Za-z0-9_]*[ \t]*=/, "", rest)
      ad = depth(rest); ab = (sp > 0 ? st[sp] : 0); anr = NR
      if (ab == 0) bad = "블록 밖 속성(" an ")"
      else if (ad < 0) bad = "괄호 짝이 맞지 않는 속성 값(" an ")"
      else if (ad > 0 || inraw) acc = 1
      else print "A" us ab us an us av us anr
    } else if (k ~ /^\}[ \t}]*$/) {
      n = gsub(/\}/, "", k)
      while (n-- > 0) { if (sp < 1) { bad = "닫는 괄호의 짝이 없다"; break } sp-- }
    } else {
      bad = "판독할 수 없는 줄(블록 머리 · 속성 · 닫는 괄호가 아니다)"
    }
  }
  if (bad != "") { print "X" us NR us bad; exit 1 }
}
END { if (bad == "" && (sp != 0 || incom || inraw || acc)) { print "X" us NR us "블록 · 주석 · 문자열 · 속성 값이 끝까지 닫히지 않았다"; exit 1 } }'
MON_TMP_DIR=''
mon_tmp_cleanup() { # 검사 17.0의 임시 디렉터리 — mktemp가 만든 것만 지운다(경로 모양을 한 번 더 확인)
  if [[ -n ${MON_TMP_DIR:-} && -d $MON_TMP_DIR && $MON_TMP_DIR == */validate-mon-chart.* ]]; then
    rm -f -- "$MON_TMP_DIR/index.yaml" "$MON_TMP_DIR/chart.tgz"
    rmdir -- "$MON_TMP_DIR" 2>/dev/null || true
  fi
  MON_TMP_DIR=''
}
mon_subj() { # <문서> → MON_S = "<라벨> <kind>/<ns>/<name>"(metadata.namespace 키가 없으면 <kind>/<name>)
  if [[ ${AK_DHASNS[$1]} == 1 ]]; then MON_S="$MON_L ${AK_DKIND[$1]}/${AK_DNS[$1]}/${AK_DNAME[$1]}"; else MON_S="$MON_L ${AK_DKIND[$1]}/${AK_DNAME[$1]}"; fi
}
mon_strlist() { # <문서> <세그먼트>... → MON_LS = 문자열 원소를 LC_ALL=C 정렬해 쉼표로 이은 글(빈 문자열 = core · 문자열 아님 = ?<값>) · 노드 없음 = 빈 글 · 목록 아님 = ?
  local d=$1 n i
  shift
  local -a segs=("$@") el=()
  MON_LS=''
  if ! ak_get "$d" "${segs[@]}"; then return 0; fi
  if [[ $AK_K != seq ]]; then MON_LS='?'; return 0; fi
  n=$AK_V
  for ((i = 0; i < n; i++)); do
    if ak_s "$d" "${segs[@]}" "$i"; then el+=("${AK_SV:-core}"); else el+=("?${AK_V:-<$AK_K>}"); fi
  done
  if [[ ${#el[@]} -gt 0 ]]; then MON_LS=$(printf '%s\n' "${el[@]}" | LC_ALL=C sort | paste -sd, -); fi
}
mon_kv_exact() { # <기대 '<키>=<값> …'> <문서> <세그먼트>... — 그 맵의 키 집합 = 기대 키 · 값 = 기대 문자열이면 0
  local want=$1 d=$2 e
  shift 2
  local -a segs=("$@")
  if ! ak_get "$d" "${segs[@]}" || [[ $AK_K != map ]]; then return 1; fi
  ak_keys "$d" "${segs[@]}"; ak_kplain
  AK_E=(); for e in $want; do AK_E+=("${e%%=*}"); done
  ak_cmp || return 1
  for e in $want; do
    if ! ak_get "$d" "${segs[@]}" "${e%%=*}" || [[ $AK_V != "\"${e#*=}\"" ]]; then return 1; fi
  done
  return 0
}
mon_crf() { # <CR 이름> <필드> → MON_J(그 필드 글 — mon_crfacts가 채운 MON_CRF)
  MON_J=${MON_CRF["$1 $2"]:-}
}
mon_crfacts() { # → MON_CRF["<CR 이름> <필드>"](YQ_MON_CR · YQ_MON_CR2 한 줄씩을 MON_CRF_KEYS · MON_CRF2_KEYS 순서로). yq 실패 · 행 모양 이상이면 1
  local out line nm k rest n pass expr klist
  local -a keys=()
  MON_CRF=()
  for pass in 1 2; do
    if [[ $pass == 1 ]]; then expr=$YQ_MON_CR; klist=$MON_CRF_KEYS; else expr=$YQ_MON_CR2; klist=$MON_CRF2_KEYS; fi
    out=$(src_extract "$MON_IDX" "$expr" 2>/dev/null) || return 1
    read -r -a keys <<< "$klist"
    while IFS= read -r line; do
      [[ -n $line ]] || continue
      nm=${line%%"$YQ_SEP"*}; rest=${line#*"$YQ_SEP"}; n=0
      for k in "${keys[@]}"; do
        n=$((n + 1))
        if [[ $n == "${#keys[@]}" ]]; then MON_CRF["$nm $k"]=$rest; [[ $rest != *"$YQ_SEP"* ]] || return 1; break; fi
        [[ $rest == *"$YQ_SEP"* ]] || return 1
        MON_CRF["$nm $k"]=${rest%%"$YQ_SEP"*}; rest=${rest#*"$YQ_SEP"}
      done
      [[ $n == "${#keys[@]}" ]] || return 1
    done <<< "$out"
  done
  return 0
}
mon_scan() { # <ConfigMap 이름> → MON_SCAN[<이름>](B · A 행들) · 판독 실패면 1과 MON_SCANERR[<이름>](사유)
  local cm=$1 txt out rc=0
  MON_SCAN[$cm]=''; MON_SCANERR[$cm]=''
  # shellcheck disable=SC2016
  if ! txt=$(MON_CM=$cm src_extract "$MON_IDX" 'select(kind == "map") | select(((.kind // "") | tostring) == "ConfigMap") | select(((.metadata.name // "") | tostring) == strenv(MON_CM)) | ((.data | select(kind == "map") | .["config.alloy"] | select(tag == "!!str")) // "")' 2>/dev/null); then
    MON_SCANERR[$cm]='yq 추출 실패'; return 1
  fi
  if [[ -z $txt ]]; then MON_SCANERR[$cm]='data config.alloy(문자열) 없음'; return 1; fi
  out=$(printf '%s\n' "$txt" | awk -v us="$YQ_SEP" "$MON_AWK_SCAN" 2>/dev/null) || rc=$?
  if [[ $rc != 0 || $'\n'$out == *$'\n'"X$YQ_SEP"* ]]; then
    out=${out##*$'\n'}
    if [[ $out == "X$YQ_SEP"* ]]; then out=${out#"X$YQ_SEP"}; MON_SCANERR[$cm]="줄 ${out%%"$YQ_SEP"*}: ${out#*"$YQ_SEP"}"; else MON_SCANERR[$cm]="awk 종료 코드 $rc"; fi
    return 1
  fi
  MON_SCAN[$cm]=$out
}
mon_cmsubj() { # <ConfigMap 이름> → MON_S(렌더에 그 ConfigMap이 있으면 그 문서 · 없으면 MON_NS로 만든 주어)
  if [[ -n ${MON_DOC["ConfigMap/$1"]:-} ]]; then mon_subj "${MON_DOC["ConfigMap/$1"]}"; else MON_S="$MON_L ConfigMap/$MON_NS/$1"; fi
}
# (T098 보정 2026-12-15 — 리뷰 r1) Alloy 설정 판정 재료 — mon_scan의 행을 표로 편다(② ③ ⑪)
declare -A MON_BN=() MON_BP=() MON_BL=() MON_BR=() MON_BA=()
MON_AR=(); MON_NB=0
MON_SID=0; MON_SPATH=''; MON_BPATH=''; MON_TROWS=()
mon_cfg_load() { # <ConfigMap 이름> → MON_BN[번호] = 블록 이름 · MON_BP = 부모 번호 · MON_BL = 라벨 · MON_BR = 줄 번호 · MON_AR = A 행(<블록>US<이름>US<값>US<줄>) ·
  #   (r2) MON_BA[번호] = 그 블록 직속 속성(<이름>=<값>을 RS로 — 나온 순서) · MON_NB = 마지막 블록 번호(블록 번호는 1부터 나온 순서로 잇는다)
  local t a b c x y
  MON_BN=(); MON_BP=(); MON_BL=(); MON_BR=(); MON_AR=(); MON_BA=(); MON_NB=0
  while IFS=$YQ_SEP read -r t a b c x y; do
    case $t in
      B) MON_BN[$a]=$c; MON_BP[$a]=$b; MON_BL[$a]=$x; MON_BR[$a]=$y; MON_NB=$a ;;
      A) MON_AR+=("$a$YQ_SEP$b$YQ_SEP$c$YQ_SEP$x"); MON_BA[$a]+="$b=$c"$'\036' ;;
    esac
  done <<< "${MON_SCAN[$1]}"
}
mon_sender() { # <블록 번호> → MON_SID(자기 포함 가장 가까운 내보내기 · 원격 조상 — MON_CFG_SENDER_RE · 없으면 0) · MON_SPATH(그 조상 아래 블록 이름을 >로 · 조상이 없으면 뿌리부터)
  local b=$1 p=''
  MON_SID=0; MON_SPATH=''
  while [[ $b != 0 && -n ${MON_BN[$b]:-} ]]; do
    if [[ ${MON_BN[$b]} =~ $MON_CFG_SENDER_RE ]]; then MON_SID=$b; MON_SPATH=$p; return 0; fi
    p="${MON_BN[$b]}${p:+>$p}"
    b=${MON_BP[$b]}
  done
  MON_SPATH=$p
}
mon_bpath() { # <블록 번호> → MON_BPATH(뿌리부터 <이름>[ <라벨>]을 >로 — FAIL 줄의 자리)
  local b=$1 p='' n
  while [[ $b != 0 && -n ${MON_BN[$b]:-} ]]; do
    n=${MON_BN[$b]}; if [[ -n ${MON_BL[$b]} ]]; then n+=" ${MON_BL[$b]}"; fi
    p="$n${p:+>$p}"
    b=${MON_BP[$b]}
  done
  MON_BPATH=${p:-(뿌리)}
}
mon_trows() { # <표(줄마다 <ConfigMap 이름> <값>)> <ConfigMap 이름> → MON_TROWS(그 ConfigMap 행의 값들)
  local l
  MON_TROWS=()
  while IFS= read -r l; do
    [[ -n $l && ${l%% *} == "$2" ]] || continue
    MON_TROWS+=("${l#* }")
  done <<< "$1"
}

# 17.0 차트 tgz — 15.0 · 16.0(ak_chart_tgz · fga_chart_tgz)과 같은 꼴: repo index.yaml 그 판 항목의 urls[0](상대 URL은 repo 기준 · https://만) · curl 고정 인자 ·
#   상한(MON_INDEX_MAX_BYTES · MON_TGZ_MAX_BYTES) · 저장소 밖 임시 디렉터리(${TMPDIR:-/tmp}/validate-mon-chart.* — 대조 뒤 곧바로 · EXIT trap으로 삭제) · 줄에는 URL까지만.
mon_chart_tgz() { # <kustomization 절대 경로> → MON_TGZ_TXT(PASS 줄 조각) · MON_CHART_VER(그 판 — 17.0이 release-info 판과 대조한다)
  local kfile=$1 rk rows n repo ver subj want iurl url disp line nu b64 rc sz got org
  local -a sha=()
  rk=$(rel "$kfile"); MON_CHART_VER=''; MON_TGZ_TXT=''
  # shellcheck disable=SC2016
  if ! rows=$(yq -N 'explode(.) | ((.helmCharts | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.name // "") | tostring) == strenv(MON_CHART_NAME)) | [ ((.repo // "") | tostring), ((.version // "") | tostring) ] | join(strenv(YQ_SEP))' "$kfile" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    fail "17.0 MON-render" "$rk: yq 추출 실패(helmCharts) — 차트 tgz를 대조할 수 없다(fail-closed · ⓪)"
    return 0
  fi
  if [[ -z $rows ]]; then
    # (T098 보정 2026-12-15 — 리뷰 r1 F8) 저장소 루트에서는 차트 항목이 필수다 — 렌더 사본만 싣는 꼴(픽스처)은 tgz · values 대조를 건너뛰므로 루트에서 받지 않는다
    if [[ $ROOT == "$REPO_ROOT" ]]; then fail "17.0 MON-render" "$rk: helmCharts '$MON_CHART_NAME' 항목 0개 — 저장소 루트에서는 정확히 하나(차트 tgz · values 대조를 건너뛰지 않는다 · ⓪ r1)"; fi
    MON_TGZ_TXT="chart tgz 대조 0(helmCharts '$MON_CHART_NAME' 없음 — 렌더 사본)"; return 0
  fi
  n=$(printf '%s\n' "$rows" | wc -l | tr -d '[:space:]')
  if [[ $n != 1 ]]; then fail "17.0 MON-render" "$rk helmCharts '$MON_CHART_NAME': 항목 ${n}개 — 정확히 하나(판을 정할 수 없다 · fail-closed · ⓪)"; return 0; fi
  repo=${rows%%"$YQ_SEP"*}; ver=${rows#*"$YQ_SEP"}
  subj="$rk helmCharts '$MON_CHART_NAME' ${ver:-(version 없음)}"
  if [[ -z $ver || $ver == *"$YQ_SEP"* ]]; then fail "17.0 MON-render" "$subj: version을 읽지 못했다 — 판을 정할 수 없다(fail-closed · 12.2와 같은 결함 · ⓪)"; return 0; fi
  MON_CHART_VER=$ver
  if ! ak_row "$MON_CHART_PINS" "$ver"; then
    fail "17.0 MON-render" "$subj: 차트 tgz 기록값 없음 — tests/validate.sh MON_CHART_PINS에 판 '$ver' 행이 정확히 하나 있어야 한다(판 올림 PR이 같은 대입 문자열 안에 한 줄 더한다 · ⓪)"
    return 0
  fi
  want=$AK_ROW
  if [[ ! $want =~ ^[0-9a-f]{64}$ ]]; then fail "17.0 MON-render" "$subj: MON_CHART_PINS '$ver' 행의 값이 64자리 소문자 hex가 아니다(fail-closed · ⓪)"; return 0; fi
  if [[ $repo != https://* ]]; then fail "17.0 MON-render" "$subj: tgz 받기 실패 — repo '$repo'가 https://로 시작하지 않는다(받지 않는다 · ⓪)"; return 0; fi
  if [[ -z ${TOOL_OK[curl]:-} ]]; then detect_tool curl; fi
  if ! need_tool "17.0 MON-render" curl; then fail '17.0 MON-render' "$subj: curl 없음 — 차트 tgz를 대조할 수 없다(⓪)"; return 0; fi
  if command -v sha256sum >/dev/null 2>&1; then sha=(sha256sum); elif command -v shasum >/dev/null 2>&1; then sha=(shasum -a 256)
  else fail "17.0 MON-render" "$subj: sha256 도구 없음(sha256sum · shasum) — 차트 tgz를 대조할 수 없다(fail-closed · ⓪)"; return 0; fi
  mon_tmp_cleanup
  if ! MON_TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/validate-mon-chart.XXXXXX" 2>/dev/null) || [[ ! -d $MON_TMP_DIR ]]; then
    MON_TMP_DIR=''
    fail "17.0 MON-render" "$subj: tgz 받기 실패 — 임시 디렉터리를 만들 수 없다(${TMPDIR:-/tmp}/validate-mon-chart.XXXXXX · ⓪)"
    return 0
  fi
  trap 'mon_tmp_cleanup; crd_schema_cleanup' EXIT
  iurl="${repo%/}/index.yaml"
  rc=0
  curl -q -fsSL --proto =https --proto-redir =https --max-time "$MON_CURL_MAX_TIME" --max-filesize "$MON_INDEX_MAX_BYTES" -o "$MON_TMP_DIR/index.yaml" "$iurl" >/dev/null 2>&1 || rc=$?
  if [[ $rc != 0 ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — index.yaml $iurl(curl 종료 코드 $rc · ⓪)"; return 0; fi
  sz=$(wc -c < "$MON_TMP_DIR/index.yaml" | tr -d '[:space:]')
  if [[ ! $sz =~ ^[0-9]+$ || $sz -gt $MON_INDEX_MAX_BYTES ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — index.yaml ${sz}바이트 > 상한 $MON_INDEX_MAX_BYTES(⓪)"; return 0; fi
  # urls[0]을 base64로 받아 끝 줄바꿈 · NUL도 보존해 제어 문자로 거부한다(15.0과 같은 규칙).
  # shellcheck disable=SC2016
  if ! line=$(MON_V_WANT=$ver yq -N '((.entries | select(kind == "map") | .[strenv(MON_CHART_NAME)] | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.version // "") | tostring) == strenv(MON_V_WANT)) | [ ((((.urls | select(kind == "seq")) // []) | length) | tostring), ((((.urls | select(kind == "seq")) // [])[0] | select(tag == "!!str") | @base64) // "-") ] | join(strenv(YQ_SEP))' "$MON_TMP_DIR/index.yaml" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — index.yaml 판독 실패($iurl · ⓪)"; return 0
  fi
  if [[ -z $line ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — index.yaml($iurl)에 '$MON_CHART_NAME' $ver 항목 없음(⓪)"; return 0; fi
  if [[ $line == *$'\n'* ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — index.yaml($iurl)에 '$MON_CHART_NAME' $ver 항목 둘 이상(⓪)"; return 0; fi
  nu=${line%%"$YQ_SEP"*}; b64=${line#*"$YQ_SEP"}
  if [[ ! $nu =~ ^[1-9][0-9]*$ || -z $b64 || $b64 == - || $b64 == *"$YQ_SEP"* ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — index.yaml '$MON_CHART_NAME' $ver 항목의 urls[0]이 문자열이 아니다(urls ${nu}개 · ⓪)"; return 0; fi
  if ! url=$(printf '%s' "$b64" | base64 -d 2>/dev/null | LC_ALL=C tr '\000' '\001' && printf x); then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — urls[0] 판독 실패(⓪)"; return 0; fi; url=${url%x}
  if [[ $url =~ ^[A-Za-z][A-Za-z0-9+.-]*: ]]; then :                         # 절대 URL(스킴이 있다 — RFC 3986)
  elif [[ $url == //* ]]; then url="${repo%%:*}:$url"                     # 네트워크 경로 참조 — repo의 스킴
  elif [[ $url == /* ]]; then
    org=${repo#*://}; org="${repo%%://*}://${org%%[/?#]*}"; url="$org$url"  # 절대 경로 참조 — repo의 스킴 · 호스트
  else url="${repo%/}/$url"                                               # 상대 경로 참조 — repo URL 끝에 `/` 하나
  fi
  disp=$(printf '%s' "$url" | LC_ALL=C tr '[:cntrl:]' '?')
  if [[ $url != https://* ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — URL $disp 이 https://로 시작하지 않는다(받지 않는다 · ⓪)"; return 0; fi
  if [[ $url != "$disp" ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — URL $disp 에 제어 문자(받지 않는다 · ⓪)"; return 0; fi
  rc=0
  curl -q -fsSL --proto =https --proto-redir =https --max-time "$MON_CURL_MAX_TIME" --max-filesize "$MON_TGZ_MAX_BYTES" -o "$MON_TMP_DIR/chart.tgz" "$url" >/dev/null 2>&1 || rc=$?
  if [[ $rc != 0 ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — $disp(curl 종료 코드 $rc · ⓪)"; return 0; fi
  sz=$(wc -c < "$MON_TMP_DIR/chart.tgz" | tr -d '[:space:]')
  if [[ ! $sz =~ ^[0-9]+$ || $sz -gt $MON_TGZ_MAX_BYTES ]]; then mon_tmp_cleanup; fail "17.0 MON-render" "$subj: tgz 받기 실패 — $disp ${sz}바이트 > 상한 $MON_TGZ_MAX_BYTES(⓪)"; return 0; fi
  got=$("${sha[@]}" "$MON_TMP_DIR/chart.tgz" 2>/dev/null | cut -c1-64) || got=''
  mon_tmp_cleanup
  if [[ ! $got =~ ^[0-9a-f]{64}$ ]]; then fail "17.0 MON-render" "$subj: 차트 tgz sha256 계산 실패($disp · ⓪)"; return 0; fi
  if [[ $got != "$want" ]]; then fail "17.0 MON-render" "$subj: 차트 tgz sha256 $got ≠ 기록값 $want(MON_CHART_PINS '$ver' 행) — $disp(⓪)"; return 0; fi
  MON_TGZ_TXT="chart tgz = 기록값($ver · sha256 ${want:0:12}…)"
}

# 17.0 차트 판 — 렌더 ConfigMap MON_RELEASE_INFO의 grafana_kubernetes_monitoring_build_info{version="<판>"}(정확히 한 줄) → MON_VER. kustomization에 차트 항목이
#   있으면 그 판(MON_CHART_VER)과 같아야 한다. 판을 모르면 기록값(①)을 고를 수 없으므로 fail-closed
mon_version() {
  local l n=0 v=''
  MON_VER=''
  # shellcheck disable=SC2016
  MON_RI=$(src_extract "$MON_IDX" 'select(kind == "map") | select(((.kind // "") | tostring) == "ConfigMap") | select(((.metadata.name // "") | tostring) == strenv(MON_RELEASE_INFO)) | ((.data | select(kind == "map") | .[strenv(MON_RI_KEY)] | select(tag == "!!str")) // "")' 2>/dev/null) || MON_RI=''
  while IFS= read -r l; do
    if [[ $l =~ ^grafana_kubernetes_monitoring_build_info\{(.*)\} ]]; then
      n=$((n + 1))
      if [[ ${BASH_REMATCH[1]} =~ (^|[ ,])version=\"([^\"]*)\" ]]; then v=${BASH_REMATCH[2]}; fi
    fi
  done <<< "$MON_RI"
  if [[ $n != 1 || -z $v ]]; then
    fail "17.0 MON-render" "$MON_L: 차트 판 — ConfigMap $MON_RELEASE_INFO의 grafana_kubernetes_monitoring_build_info{version}을 읽지 못했다(${n}줄 — 정확히 한 줄 · 기록값을 고를 수 없다 · fail-closed · ⓪)"
    return 1
  fi
  MON_VER=$v
  if [[ -n $MON_CHART_VER && $MON_VER != "$MON_CHART_VER" ]]; then
    fail "17.0 MON-render" "$MON_L: 차트 판 — release-info build_info version '$MON_VER' ≠ kustomization helmCharts '$MON_CHART_NAME' version '$MON_CHART_VER'(⓪)"
  fi
  return 0
}

# values — kustomization helmCharts의 k8s-monitoring 항목(② ③ ④ ⑦ ⑨ ⑪의 values 문장). 항목이 없으면(렌더 사본) MON_HASVAL=0
MON_V=()
declare -A MON_VD=()
mon_values() {
  local out line t dn rest
  MON_HASVAL=0; MON_V=(); MON_VD=(); MON_VTXT="values 대조 0(helmCharts '$MON_CHART_NAME' 없음 — 렌더 사본)"
  if ! out=$(yq -N "$YQ_MON_VALUES" "$MON_KFILE" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    fail "17.0 MON-render" "$MON_RK: yq 추출 실패(helmCharts values) — values 문장을 대조할 수 없다(fail-closed · ⓪)"; return 0
  fi
  [[ -n $out ]] || return 0
  while IFS= read -r line; do
    t=${line%%"$YQ_SEP"*}; rest=${line#*"$YQ_SEP"}
    case $t in
      V) if [[ ${#MON_V[@]} -gt 0 ]]; then fail "17.0 MON-render" "$MON_RK helmCharts '$MON_CHART_NAME': 항목 둘 이상 — values를 정할 수 없다(⓪)"; return 0; fi
         IFS=$YQ_SEP read -r -a MON_V <<< "$rest" ;;
      D) dn=${rest%%"$YQ_SEP"*}; MON_VD[$dn]=${rest#*"$YQ_SEP"} ;;
    esac
  done <<< "$out"
  if [[ ${#MON_V[@]} != 12 ]]; then fail "17.0 MON-render" "$MON_RK: values 추출 행 모양 이상(${#MON_V[@]} 필드 — fail-closed · ⓪)"; return 0; fi
  MON_HASVAL=1
}
mon_vfail() { # <코드> <values 키> <실제 JSON> <기대 설명>
  fail "$1" "$MON_RK values $2 $3 — $4"
}

# 17.1 MON-image — 렌더 파드의 모든 컨테이너 image = @sha256:<64 hex>로 끝나고 MON_IMAGE_PINS '<판>/<컨테이너>' 행과 글자 그대로 · toolbox 0 / Alloy CR spec.image =
#   정확히 {tag: MON_ALLOY_TAGS, digest: 기록값} · spec.configReloader.image = 정확히 {digest: 기록값}(①)
mon_c17_1() {
  local d ps n i cn lbl img name tag pa pr want
  local -a psp=()
  MON_NIMG=0
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_podspec "$d" || continue
    mon_subj "$d"; read -r -a psp <<< "$AK_PSP"
    for ps in initContainers containers; do
      ak_seqlen "$d" "${psp[@]}" "$ps" || continue
      n=$AK_N
      for ((i = 0; i < n; i++)); do
        if ak_s "$d" "${psp[@]}" "$ps" "$i" name; then cn=$AK_SV; else cn="#$i"; fi
        if [[ $ps == initContainers ]]; then lbl="init 컨테이너 '$cn'"; else lbl="컨테이너 '$cn'"; fi
        img=''; if ak_s "$d" "${psp[@]}" "$ps" "$i" image; then img=$AK_SV; fi
        MON_NIMG=$((MON_NIMG + 1))
        if [[ $img == *helm-chart-toolbox-kubectl* ]]; then fail "17.1 MON-image" "$MON_S: $lbl image — helm-chart-toolbox-kubectl(제거 훅 이미지) 0이어야 한다(①)"; continue; fi
        if [[ ! $img =~ $RE_MON_IMG ]]; then fail "17.1 MON-image" "$MON_S: $lbl image ${img:-없음} — @sha256:<64자리 소문자 hex>로 끝나야 한다(digest 고정 · ①)"; continue; fi
        if ! ak_row "$MON_IMAGE_PINS" "$MON_VER/$cn"; then fail "17.1 MON-image" "$MON_S: $lbl image — MON_IMAGE_PINS에 '$MON_VER/$cn' 행이 정확히 하나 있어야 한다(판 올림 PR이 같은 대입 문자열 안에 한 줄 더한다 · ①)"; continue; fi
        if [[ $img != "$AK_ROW" ]]; then fail "17.1 MON-image" "$MON_S: $lbl image $img ≠ 기록값 $AK_ROW(MON_IMAGE_PINS '$MON_VER/$cn' · ①)"; fi
      done
    done
  done
  for name in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    d=${MON_DI[$name]}; mon_subj "$d"
    tag=''; pa=''; pr=''
    if ak_row "$MON_ALLOY_TAGS" "$MON_VER"; then tag=$AK_ROW; else fail "17.1 MON-image" "$MON_S: spec.image — MON_ALLOY_TAGS에 판 '$MON_VER' 행이 정확히 하나 있어야 한다(①)"; fi
    if ak_row "$MON_IMAGE_PINS" "$MON_VER/alloy" && [[ $AK_ROW =~ ^sha256:[0-9a-f]{64}$ ]]; then pa=$AK_ROW; else fail "17.1 MON-image" "$MON_S: spec.image — MON_IMAGE_PINS '$MON_VER/alloy' 행(sha256:<64 hex>)이 정확히 하나 있어야 한다(①)"; fi
    if ak_row "$MON_IMAGE_PINS" "$MON_VER/config-reloader" && [[ $AK_ROW =~ ^sha256:[0-9a-f]{64}$ ]]; then pr=$AK_ROW; else fail "17.1 MON-image" "$MON_S: spec.configReloader.image — MON_IMAGE_PINS '$MON_VER/config-reloader' 행(sha256:<64 hex>)이 정확히 하나 있어야 한다(①)"; fi
    mon_crf "$name" img
    if [[ -n $tag && -n $pa ]]; then
      want="{\"digest\":\"$pa\",\"tag\":\"$tag\"}"
      if [[ $MON_J != "$want" ]]; then fail "17.1 MON-image" "$MON_S: spec.image $MON_J ≠ {digest: 기록값(MON_IMAGE_PINS '$MON_VER/alloy'), tag: $tag}(키 정확히 {tag, digest} — registry · repository 없음 · ①)"; fi
    fi
    mon_crf "$name" rimg
    if [[ -n $pr && $MON_J != "{\"digest\":\"$pr\"}" ]]; then fail "17.1 MON-image" "$MON_S: spec.configReloader.image $MON_J ≠ {digest: 기록값(MON_IMAGE_PINS '$MON_VER/config-reloader')}(키 정확히 {digest} · ①)"; fi
  done
}

# 17.2 MON-dest — 렌더 Secret · ExternalSecret 0 · values 목적지 셋 · Alloy 설정의 remote.kubernetes.secret 블록 = name MON_SECRET · namespace MON_NS(②)
mon_c17_2() {
  local d e dn typ uk urlk want got cm t a b c x nrk
  local -a f=()
  for ((d = 0; d < AK_NDOC; d++)); do
    case ${AK_DKIND[$d]} in
      Secret) mon_subj "$d"; fail "17.2 MON-dest" "$MON_S: Secret — 렌더에 0이어야 한다(secret.create false — 자격은 ExternalSecret $MON_SECRET만 · ②)" ;;
      ExternalSecret) mon_subj "$d"; fail "17.2 MON-dest" "$MON_S: ExternalSecret — 이 렌더에 0이어야 한다(secrets/monitoring 소유 · 배달자 platform/secrets · ②)" ;;
    esac
  done
  if [[ $MON_HASVAL == 1 ]]; then
    want=''; for e in $MON_DESTS; do want+="${want:+,}\"${e%%|*}\""; done
    want="[$(printf '%s\n' "${want//,/$'\n'}" | LC_ALL=C sort | paste -sd, -)]"
    if [[ ${MON_V[9]} != "$want" ]]; then mon_vfail "17.2 MON-dest" destinations "${MON_V[9]}" "목적지 키 정확히 $want(②)"; fi
    for e in $MON_DESTS; do
      IFS='|' read -r dn typ uk urlk <<< "$e"
      if [[ -z ${MON_VD[$dn]:-} ]]; then continue; fi
      IFS=$YQ_SEP read -r -a f <<< "${MON_VD[$dn]}"
      x=''
      [[ ${f[0]:-} == "\"$typ\"" ]] || x+=" type ${f[0]:-없음}"
      [[ ${f[1]:-} == "\"convert.nonsensitive(remote.kubernetes.secret.$dn.data[\\\"$urlk\\\"])\"" ]] || x+=" urlFrom"
      [[ ${f[2]:-} == '"basic"' ]] || x+=" auth.type ${f[2]:-없음}"
      [[ ${f[3]:-} == "\"$uk\"" ]] || x+=" auth.usernameKey ${f[3]:-없음}"
      [[ ${f[4]:-} == "\"$MON_PASSWORD_KEY\"" ]] || x+=" auth.passwordKey ${f[4]:-없음}"
      [[ ${f[5]:-} == false ]] || x+=" secret.create ${f[5]:-없음}"
      [[ ${f[6]:-} == "\"$MON_SECRET\"" ]] || x+=" secret.name ${f[6]:-없음}"
      [[ ${f[7]:-} == "\"$MON_NS\"" ]] || x+=" secret.namespace ${f[7]:-없음}"
      if [[ $typ == otlp ]]; then
        [[ ${f[8]:-} == '"http"' ]] || x+=" protocol ${f[8]:-없음}"
        [[ ${f[9]:-} == false ]] || x+=" metrics.enabled ${f[9]:-없음}"
        [[ ${f[10]:-} == false ]] || x+=" logs.enabled ${f[10]:-없음}"
        [[ ${f[11]:-} == true ]] || x+=" traces.enabled ${f[11]:-없음}"
      fi
      if [[ -n $x ]]; then mon_vfail "17.2 MON-dest" "destinations.$dn" "{${x# }}" "type $typ · urlFrom remote.kubernetes.secret.$dn.data[\"$urlk\"] · auth basic $uk/$MON_PASSWORD_KEY · secret {create false, $MON_SECRET, $MON_NS}$([[ $typ == otlp ]] && printf ' · protocol http · traces만')(②)"; fi
    done
  fi
  MON_NRKS=0
  for cm in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    mon_cmsubj "$cm"; nrk=0
    local -A bn=() rn=() rns=()
    while IFS=$YQ_SEP read -r t a b c x; do
      case $t in
        B) bn[$a]=$c ;;
        A) if [[ ${bn[$a]:-} == remote.kubernetes.secret ]]; then
             if [[ $b == name ]]; then rn[$a]=$c; elif [[ $b == namespace ]]; then rns[$a]=$c; fi
           fi ;;
      esac
    done <<< "${MON_SCAN[$cm]}"
    for a in "${!bn[@]}"; do
      [[ ${bn[$a]} == remote.kubernetes.secret ]] || continue
      nrk=$((nrk + 1))
      if [[ ${rn[$a]:-} != "\"$MON_SECRET\"" || ${rns[$a]:-} != "\"$MON_NS\"" ]]; then
        fail "17.2 MON-dest" "$MON_S: remote.kubernetes.secret name ${rn[$a]:-없음} · namespace ${rns[$a]:-없음} — 모두 \"$MON_SECRET\" · \"$MON_NS\"(②)"
      fi
    done
    if [[ $nrk == 0 ]]; then fail "17.2 MON-dest" "$MON_S: remote.kubernetes.secret 0개 — 목적지 자격은 Secret $MON_SECRET에서만 읽는다(fail-closed · ②)"; fi
    MON_NRKS=$((MON_NRKS + nrk))
    unset bn rn rns
    mon_c17_2_cfg "$cm"
  done
  mon_c17_2_cm
}
# (T098 보정 2026-12-15 — 리뷰 r1) ② ConfigMap data 키 — MON_CM_KEYS 정확히 · binaryData 없음(Alloy가 읽는 설정은 CR 이름과 같은 ConfigMap의 config.alloy뿐)
mon_c17_2_cm() {
  local e nm d
  for e in $MON_CM_KEYS; do
    nm=${e%%=*}; d=${MON_DOC["ConfigMap/$nm"]:-}
    [[ -n $d ]] || continue
    mon_subj "$d"
    ak_keys "$d" data; ak_kplain
    IFS=, read -r -a AK_E <<< "${e#*=}"
    if ! ak_cmp; then fail "17.2 MON-dest" "$MON_S: data 키 ≠ 정확히 {${e#*=}} — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](둘째 설정 · 키 바꿔치기 0 · ②)"; fi
    if ak_get "$d" binaryData; then fail "17.2 MON-dest" "$MON_S: binaryData — 없어야 한다(②)"; fi
  done
}
# (T098 보정 2026-12-15 — 리뷰 r1) ② Alloy 설정의 내보내기 · 원격 컴포넌트 집합 · 목적지 주소 · headers · 자격 참조 범위(계약 ② 「r1」 문장)
mon_c17_2_cfg() { # <ConfigMap 이름>
  local cm=$1 id row blk nm val nr sn d want r
  local -a got=()
  local -A okref=()
  mon_cfg_load "$cm"
  # 내보내기 · 원격 컴포넌트(어느 깊이든)
  got=()
  for id in "${!MON_BN[@]}"; do
    if [[ ${MON_BN[$id]} =~ $MON_CFG_SENDER_RE ]]; then got+=("${MON_BN[$id]} ${MON_BL[$id]}"); fi
  done
  AK_A=("${got[@]}"); mon_trows "$MON_CFG_SENDERS" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.2 MON-dest" "$MON_S: 내보내기 · 원격 컴포넌트 ≠ 기록(MON_CFG_SENDERS) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](그 밖 목적지 · otelcol.auth.bearer · import.* 0 · ②)"; fi
  # 그 컴포넌트 안 url · endpoint 속성 · 속성 headers(어느 블록이든)
  while IFS= read -r r; do [[ -n $r ]] && okref["${r%=*}"]=${r##*=}; done <<< "$MON_CFG_SECREF"
  local -a urls=() hdrs=()
  for row in "${MON_AR[@]}"; do
    IFS=$YQ_SEP read -r blk nm val nr <<< "$row"
    mon_sender "$blk"
    sn='-'; if [[ $MON_SID != 0 ]]; then sn="${MON_BN[$MON_SID]} ${MON_BL[$MON_SID]}"; fi
    # (r2 ⓒ) 주소 속성 대조는 모든 컴포넌트에 — 내보내기 밖은 뿌리부터의 경로로 적는다(discovery.http › url · proxy_url 등이 「더 있음」으로 드러난다 · 리뷰 rr1 N2)
    # (r3 ②) 이름 꼴 = MON_CFG_ADDR_RE(url · endpoint · address · addr · host · server — 복수형 포함 · 디텍터 openshift/consul › address · api_server — 재리뷰 rr2 R2-1)
    if [[ ${nm,,} =~ $MON_CFG_ADDR_RE ]]; then
      if [[ $MON_SID != 0 ]]; then urls+=("$sn>${MON_SPATH:+$MON_SPATH>}$nm=$val"); else mon_bpath "$blk"; urls+=("$MON_BPATH>$nm=$val"); fi
    fi
    if [[ $nm == headers ]]; then hdrs+=("$sn>${MON_SPATH:+$MON_SPATH>}$nm=$val"); fi
    # 자격 참조 remote.kubernetes.secret.<목적지> — 그 목적지의 컴포넌트 안에서만(모든 컴포넌트의 모든 속성 값)
    r=$val
    while [[ $r =~ remote\.kubernetes\.secret\.([A-Za-z0-9_]+) ]]; do
      d=${BASH_REMATCH[1]}; r=${r#*"${BASH_REMATCH[0]}"}
      if [[ $MON_SID == 0 || ${okref[$sn]:-} != "$d" ]]; then
        mon_bpath "$blk"
        fail "17.2 MON-dest" "$MON_S: 자격 참조 remote.kubernetes.secret.$d(줄 $nr · $MON_BPATH › $nm) — 그 목적지의 컴포넌트 밖(MON_CFG_SECREF · ②)"
      fi
    done
    # (r2 ⓒ) 자격 참조 꼴 — 값 안의 글자 remote.kubernetes.secret 뒤는 .<목적지>뿐(색인 꼴 remote.kubernetes.secret["…"] · 그 밖의 꼴은 위 정규식 밖이라 판정에서 빠진다)
    r=$val
    while [[ $r =~ remote\.kubernetes\.secret\.[A-Za-z0-9_] ]]; do r=${r/"${BASH_REMATCH[0]}"/}; done
    if [[ $r == *remote.kubernetes.secret* ]]; then
      mon_bpath "$blk"
      fail "17.2 MON-dest" "$MON_S: 자격 참조 꼴(줄 $nr · $MON_BPATH › $nm) — remote.kubernetes.secret 뒤는 .<목적지>뿐(색인 꼴 0 · ② r2 · ⑭ ⓒ)"
    fi
  done
  AK_A=("${urls[@]}"); mon_trows "$MON_CFG_URLS" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.2 MON-dest" "$MON_S: 목적지 주소(이름이 url · endpoint · address · addr · host · server로 끝나는 속성 — 복수형 포함 · r3) ≠ 기록(MON_CFG_URLS) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](②)"; fi
  AK_A=("${hdrs[@]}"); mon_trows "$MON_CFG_HEADERS" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.2 MON-dest" "$MON_S: headers 속성 ≠ 기록(MON_CFG_HEADERS) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](②)"; fi
}

# 17.3 MON-token — values bearerToken false · namespaces 정확히 · 비지 않은 bearer_token_file = MON_BTF_SCRAPES(alloy-metrics) · bearer_token · authorization 0(③)
#   (T098 보정 2026-12-15 — 리뷰 r1 · 계약 ③ 「r1」 문장) SA 토큰 반출 차단: 비지 않은 bearer_token_file(어느 블록이든)은 kubelet 계열 셋 prometheus.scrape의 직속 속성 ·
#   값 MON_KUBELET_TOKEN뿐 · 이름이 _file로 끝나는 속성 = MON_CFG_FILE_ATTRS뿐 · ca_file은 그 셋의 직속 tls_config 안 MON_KUBELET_CA뿐 · SA 토큰 경로(블록 라벨 ·
#   속성 값에 run/secrets 또는 serviceaccount — 대소문자 무시)는 그 두 자리 밖 0 · 속성 MON_CFG_FORBID_ATTRS · 블록 MON_CFG_FORBID_BLOCKS 0 ·
#   prometheus.scrape MON_PLATFORM_SCRAPE(뿌리) = honor_labels = true 정확히 한 번(F5)
mon_c17_3() {
  local cm id row blk nm val nr want lbl lv ok sid par x
  local -a got=() hl=()
  local -A trio=()
  if [[ $MON_HASVAL == 1 ]]; then
    if [[ ${MON_V[0]} != false ]]; then mon_vfail "17.3 MON-token" annotationAutodiscovery.bearerToken.enabled "${MON_V[0]}" "false여야 한다(차트 기본 true — 주석 붙은 앱 파드마다 Alloy SA 토큰 · ③)"; fi
    if [[ ${MON_V[1]} != "$MON_AA_NS" ]]; then mon_vfail "17.3 MON-token" annotationAutodiscovery.namespaces "${MON_V[1]}" "정확히 $MON_AA_NS(③)"; fi
  fi
  for x in $MON_BTF_SCRAPES; do trio["k:\"$x\""]=1; done
  for cm in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    mon_cmsubj "$cm"; got=()
    mon_cfg_load "$cm"
    for id in "${!MON_BN[@]}"; do
      nm=${MON_BN[$id]}
      if [[ " $MON_CFG_FORBID_BLOCKS " == *" $nm "* ]]; then fail "17.3 MON-token" "$MON_S: $nm 블록(줄 ${MON_BR[$id]}) — 0이어야 한다(SA 토큰 · 자격 헤더 · 파일 읽기 금지 · ③)"; fi
      lv=${MON_BL[$id],,}
      if [[ $lv == *run/secrets* || $lv == *serviceaccount* ]]; then mon_bpath "$id"; fail "17.3 MON-token" "$MON_S: SA 토큰 경로(줄 ${MON_BR[$id]} · 블록 라벨 $MON_BPATH) — kubelet 계열 셋의 bearer_token_file · ca_file 밖 0(③)"; fi
      if [[ ${MON_BL[$id]} =~ bearer_token([^_]|$) ]]; then mon_bpath "$id"; fail "17.3 MON-token" "$MON_S: bearer_token 글자(줄 ${MON_BR[$id]} · 블록 라벨 $MON_BPATH) — 0이어야 한다(③)"; fi
    done
    for row in "${MON_AR[@]}"; do
      IFS=$YQ_SEP read -r blk nm val nr <<< "$row"
      if [[ " $MON_CFG_FORBID_ATTRS " == *" $nm "* ]]; then fail "17.3 MON-token" "$MON_S: $nm 속성(줄 $nr) — 0이어야 한다(③)"; fi
      if [[ $val =~ bearer_token([^_]|$) ]]; then mon_bpath "$blk"; fail "17.3 MON-token" "$MON_S: bearer_token 글자(줄 $nr · $MON_BPATH › $nm 값) — 0이어야 한다(객체 리터럴 키 포함 · ③)"; fi
      if [[ $nm == *_file && " $MON_CFG_FILE_ATTRS " != *" $nm "* ]]; then fail "17.3 MON-token" "$MON_S: 속성 $nm(줄 $nr) — 이름이 _file로 끝나는 속성은 {${MON_CFG_FILE_ATTRS// /, }}뿐(③)"; fi
      ok=0
      if [[ $nm == bearer_token_file && $val != '""' ]]; then
        if [[ ${MON_BN[$blk]:-} == prometheus.scrape ]]; then
          lbl=${MON_BL[$blk]:-}; lbl=${lbl#\"}; lbl=${lbl%\"}; got+=("${lbl:-(라벨 없음)}")
          if [[ -n ${trio["k:${MON_BL[$blk]:-}"]:-} && $val == "$MON_KUBELET_TOKEN" ]]; then ok=1
          elif [[ -n ${trio["k:${MON_BL[$blk]:-}"]:-} ]]; then fail "17.3 MON-token" "$MON_S: bearer_token_file(줄 $nr · prometheus.scrape ${MON_BL[$blk]}) 값 $val — 정확히 $MON_KUBELET_TOKEN(③)"; fi
        else
          mon_bpath "$blk"
          fail "17.3 MON-token" "$MON_S: bearer_token_file(줄 $nr · $MON_BPATH) — 비지 않은 값은 kubelet 계열 prometheus.scrape 셋의 직속 속성뿐(③)"
        fi
      fi
      if [[ $nm == ca_file ]]; then
        par=${MON_BP[$blk]:-0}
        if [[ ${MON_BN[$blk]:-} == tls_config && ${MON_BN[$par]:-} == prometheus.scrape && -n ${trio["k:${MON_BL[$par]:-}"]:-} && $val == "$MON_KUBELET_CA" ]]; then ok=1
        else mon_bpath "$blk"; fail "17.3 MON-token" "$MON_S: ca_file(줄 $nr · $MON_BPATH) 값 $val — kubelet 계열 셋의 직속 tls_config 안 $MON_KUBELET_CA뿐(③)"; fi
      fi
      lv=${val,,}
      if [[ $ok == 0 && ( $lv == *run/secrets* || $lv == *serviceaccount* ) ]]; then
        mon_bpath "$blk"
        fail "17.3 MON-token" "$MON_S: SA 토큰 경로(줄 $nr · $MON_BPATH › $nm) — kubelet 계열 셋의 bearer_token_file · ca_file 밖 0(③)"
      fi
    done
    AK_A=("${got[@]}")
    if [[ $cm == "$MON_ALLOY_METRICS" ]]; then read -r -a AK_E <<< "$MON_BTF_SCRAPES"; else AK_E=(); fi
    if ! ak_cmp; then
      want=${AK_E[*]:-}
      fail "17.3 MON-token" "$MON_S: bearer_token_file(비지 않은 값)을 가진 prometheus.scrape ≠ {${want// /, }}(kubelet 계열 — 노드 IP:10250 nodes/metrics) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](③)"
    fi
    # F5 — 플랫폼 스크레이프 honor_labels(alloy-metrics · 뿌리 블록 prometheus.scrape MON_PLATFORM_SCRAPE)
    if [[ $cm == "$MON_ALLOY_METRICS" ]]; then
      hl=(); sid=''; x=0
      for id in "${!MON_BN[@]}"; do
        if [[ ${MON_BN[$id]} == prometheus.scrape && ${MON_BL[$id]} == "$MON_PLATFORM_SCRAPE" && ${MON_BP[$id]} == 0 ]]; then sid=$id; x=$((x + 1)); fi
      done
      if [[ $x == 1 ]]; then
        for row in "${MON_AR[@]}"; do
          IFS=$YQ_SEP read -r blk nm val nr <<< "$row"
          if [[ $blk == "$sid" && $nm == honor_labels ]]; then hl+=("$val"); fi
        done
      fi
      if [[ $x != 1 || ${#hl[@]} != 1 || ${hl[0]} != true ]]; then
        fail "17.3 MON-token" "$MON_S: prometheus.scrape $MON_PLATFORM_SCRAPE honor_labels [${hl[*]:-없음}](뿌리 블록 ${x}개) — 정확히 한 번 true(신뢰하는 플랫폼 파드의 namespace 라벨 유지 · ③)"
      fi
    fi
  done
}

# 17.4 MON-rbac — values operator 범위 · ClusterRole 집합 · 규칙(MON_RBAC_RULES · ClusterRole의 secrets · * 0) · KSM --resources · operator WATCH_NAMESPACE · 바인딩
#   (MON_BINDINGS — 렌더 바인딩 전부) · 두 CR rbac.create false · networkPolicy · ingress 없음 또는 enabled false(④)
mon_c17_4() {
  local d i n k line key rk e ri rr rv rn kind name sub cn mi j ne wn wv cnt x
  local -A wantR=() wantB=() seenB=()
  local -a keys=() subs=() got=() fres=() fverb=()
  read -r -a fres <<< "$MON_RBAC_FORBID_RES"; read -r -a fverb <<< "$MON_RBAC_FORBID_VERBS"
  if [[ $MON_HASVAL == 1 ]]; then
    if [[ ${MON_V[2]} != true ]]; then mon_vfail "17.4 MON-rbac" alloy-operator.ownNamespaceOnly "${MON_V[2]}" "true여야 한다(operator = ns $MON_NS만 감시 · ④)"; fi
    if [[ ${MON_V[3]} != false ]]; then mon_vfail "17.4 MON-rbac" alloy-operator.rbac.createClusterRoles "${MON_V[3]}" "false여야 한다(차트 기본 ClusterRole = 전역 secrets 쓰기 + bind · escalate · ④)"; fi
    if [[ ${MON_V[10]} != false ]]; then mon_vfail "17.4 MON-rbac" alloy-operator.rbac.create "${MON_V[10]}" "false여야 한다(차트 operator RBAC = Role 셋 · bind · escalate · networking · autoscaling · policy 쓰기 — 정적 rbac-operator.yaml · ④ r1)"; fi
  fi
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    key=${line%%=*}; wantR[$key]+="${line#*=}"$'\n'
  done <<< "$MON_RBAC_RULES"
  while read -r key rk sub; do
    [[ -n $key ]] || continue
    wantB[$key]="$rk $sub"
  done <<< "$MON_BINDINGS"
  for ((d = 0; d < AK_NDOC; d++)); do
    kind=${AK_DKIND[$d]}; name=${AK_DNAME[$d]}
    [[ ${AK_DAPI[$d]} == rbac.authorization.k8s.io/* ]] || continue
    mon_subj "$d"
    case $kind in
      ClusterRole|Role)
        if [[ $kind == ClusterRole && " $MON_CLUSTERROLES " != *" $name "* ]]; then fail "17.4 MON-rbac" "$MON_S: ClusterRole 집합 ≠ {${MON_CLUSTERROLES// /, }} — 차트 기본 RBAC · operator ClusterRole 금지(④)"; fi
        got=()
        ak_seqlen "$d" rules || true
        n=$AK_N
        for ((i = 0; i < n; i++)); do
          ak_keys "$d" rules "$i"; ak_kplain; keys=("${AK_A[@]}")
          x=''
          for k in "${keys[@]}"; do
            case $k in apiGroups|resources|verbs|resourceNames) ;; *) x+="${x:+,}$k" ;; esac
          done
          mon_strlist "$d" rules "$i" apiGroups; rv=$MON_LS
          mon_strlist "$d" rules "$i" resources; rr=$MON_LS
          mon_strlist "$d" rules "$i" verbs; ri=$MON_LS
          mon_strlist "$d" rules "$i" resourceNames; rn=$MON_LS
          got+=("$rv|$rr|$ri|$rn${x:+|+$x}")
          if [[ $kind == ClusterRole && ",$rr," == *,secrets,* ]]; then fail "17.4 MON-rbac" "$MON_S: secrets — 어느 ClusterRole도 secrets를 갖지 않는다(규칙 $((i + 1)) · ④)"; fi
          # (r1) 금지 동사 · 리소스 · apiGroup — 렌더의 모든 Role · ClusterRole(기록과 별도로 · 규칙마다)
          for e in "${fres[@]}"; do
            if [[ ",$rr," == *",$e,"* ]]; then fail "17.4 MON-rbac" "$MON_S: 리소스 $e — 어느 Role · ClusterRole도 갖지 않는다(규칙 $((i + 1)) · ④)"; fi
          done
          for e in "${fverb[@]}"; do
            if [[ ",$ri," == *",$e,"* ]]; then fail "17.4 MON-rbac" "$MON_S: 동사 $e — 어느 Role · ClusterRole도 갖지 않는다(규칙 $((i + 1)) · ④)"; fi
          done
          if [[ ",$rv," == *,\*,* ]]; then fail "17.4 MON-rbac" "$MON_S: apiGroup * — 어느 Role · ClusterRole도 갖지 않는다(규칙 $((i + 1)) · ④)"; fi
        done
        if [[ -n ${wantR["$kind/$name"]:-} ]]; then
          AK_A=("${got[@]}"); AK_E=()
          while IFS= read -r e; do [[ -n $e ]] && AK_E+=("$e"); done <<< "${wantR["$kind/$name"]}"
          if ! ak_cmp; then fail "17.4 MON-rbac" "$MON_S: 규칙 ≠ 기록(MON_RBAC_RULES — <apiGroups>|<resources>|<verbs>|<resourceNames>) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](④)"; fi
        else
          fail "17.4 MON-rbac" "$MON_S: 규칙 기록 없음 — 렌더의 모든 Role · ClusterRole은 MON_RBAC_RULES에 정확히 적힌다(차트 RBAC · 덧붙인 역할 0 · ④ r1)"
        fi ;;
      ClusterRoleBinding|RoleBinding)
        MON_NBIND=$((MON_NBIND + 1))
        rk='?/?'
        if ak_s "$d" roleRef kind && x=$AK_SV && ak_s "$d" roleRef name; then rk="$x/$AK_SV"; fi
        subs=()
        ak_seqlen "$d" subjects || true
        n=$AK_N
        for ((i = 0; i < n; i++)); do
          e=''
          if ak_s "$d" subjects "$i" kind; then e=$AK_SV; fi
          e+=':'; if ak_s "$d" subjects "$i" namespace; then e+=$AK_SV; fi
          e+='/'; if ak_s "$d" subjects "$i" name; then e+=$AK_SV; fi
          subs+=("$e")
        done
        sub=''; if [[ ${#subs[@]} -gt 0 ]]; then sub=$(printf '%s\n' "${subs[@]}" | LC_ALL=C sort | paste -sd, -); fi
        key="$kind/$name"
        if [[ ${wantB[$key]:-} != "$rk $sub" ]]; then
          fail "17.4 MON-rbac" "$MON_S: 바인딩 roleRef $rk · 주체 [${sub:-없음}] ≠ 기록(MON_BINDINGS${wantB[$key]:+ — ${wantB[$key]}} · ④)"
        else
          seenB[$key]=$(( ${seenB[$key]:-0} + 1 ))
        fi ;;
    esac
  done
  for key in "${!wantB[@]}"; do
    cnt=${seenB[$key]:-0}
    if [[ $cnt != 1 ]]; then fail "17.4 MON-rbac" "$MON_L ${key%%/*}/$MON_NS/${key#*/}: 바인딩 ${cnt}개 — 기록(MON_BINDINGS) 꼴로 정확히 하나(④)"; fi
  done
  # KSM 컨테이너 --resources(정확히 한 번 · 집합 = MON_KSM_RESOURCES — 없으면 KSM 기본 목록에 secrets · configmaps가 든다)
  d=${MON_DOC["Deployment/$MON_KSM"]:-}
  if [[ -n $d ]]; then
    mon_subj "$d"; cnt=0; x=''
    ak_seqlen "$d" spec template spec containers || true
    n=$AK_N
    for ((i = 0; i < n; i++)); do
      ak_s "$d" spec template spec containers "$i" name && [[ $AK_SV == kube-state-metrics ]] || continue
      ak_seqlen "$d" spec template spec containers "$i" args || true
      ne=$AK_N
      for ((j = 0; j < ne; j++)); do
        if ak_s "$d" spec template spec containers "$i" args "$j" && [[ $AK_SV == --resources=* ]]; then cnt=$((cnt + 1)); x=${AK_SV#--resources=}; fi
      done
    done
    x=$(printf '%s\n' "${x//,/$'\n'}" | LC_ALL=C sort | paste -sd, -)
    if [[ $cnt != 1 || $x != "$MON_KSM_RESOURCES" ]]; then fail "17.4 MON-rbac" "$MON_S: 컨테이너 'kube-state-metrics' --resources ${cnt}번 [${x}] — 정확히 한 번 [$MON_KSM_RESOURCES](secrets · configmaps 없음 · ④)"; fi
  fi
  # operator WATCH_NAMESPACE = 정확히 MON_NS(리터럴 value · 한 번)
  d=${MON_DOC["Deployment/$MON_OPERATOR"]:-}
  if [[ -n $d ]]; then
    mon_subj "$d"; cnt=0; wv=''
    ak_seqlen "$d" spec template spec containers || true
    n=$AK_N
    for ((i = 0; i < n; i++)); do
      ak_seqlen "$d" spec template spec containers "$i" env || true
      ne=$AK_N
      for ((j = 0; j < ne; j++)); do
        if ak_s "$d" spec template spec containers "$i" env "$j" name && [[ $AK_SV == WATCH_NAMESPACE ]]; then
          cnt=$((cnt + 1)); wv='없음'
          if ak_get "$d" spec template spec containers "$i" env "$j" value; then wv=$AK_V; fi
          if ak_get "$d" spec template spec containers "$i" env "$j" valueFrom; then wv='valueFrom'; fi
        fi
      done
    done
    if [[ $cnt != 1 || $wv != "\"$MON_NS\"" ]]; then fail "17.4 MON-rbac" "$MON_S: WATCH_NAMESPACE ${cnt}번 · 값 ${wv:-없음} — 정확히 한 번 \"$MON_NS\"(ownNamespaceOnly · ④)"; fi
  fi
  # (r1) 렌더 파드 템플릿의 serviceAccountName = MON_POD_SAS · serviceAccount 키 없음(다른 SA의 권한 · 토큰을 빌리지 않는다)
  local -a psp=()
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_podspec "$d" || continue
    mon_subj "$d"; read -r -a psp <<< "$AK_PSP"
    if ak_row "$MON_POD_SAS" "${AK_DKIND[$d]}/${AK_DNAME[$d]}"; then x=$AK_ROW; else x='(기록 없음)'; fi
    wv='없음'; if ak_get "$d" "${psp[@]}" serviceAccountName; then wv=$AK_V; fi
    if [[ $wv != "\"$x\"" ]]; then fail "17.4 MON-rbac" "$MON_S: serviceAccountName $wv — 정확히 \"$x\"(MON_POD_SAS · ④ r1)"; fi
    if ak_get "$d" "${psp[@]}" serviceAccount; then fail "17.4 MON-rbac" "$MON_S: 파드 serviceAccount 키 — 없어야 한다(serviceAccountName 하나로만 · ④ r1)"; fi
  done
  for name in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    d=${MON_DI[$name]}; mon_subj "$d"
    mon_crf "$name" rbac
    if [[ $MON_J != false ]]; then fail "17.4 MON-rbac" "$MON_S: spec.rbac.create $MON_J — false(operator가 Alloy RBAC를 만들지 않는다 — 정적 rbac-alloy.yaml · ④)"; fi
    for x in networkPolicy:np:npe ingress:ing:inge; do
      IFS=: read -r k a b <<< "$x"
      mon_crf "$name" "$a"; e=$MON_J
      mon_crf "$name" "$b"
      if [[ $e != null && $MON_J != false ]]; then fail "17.4 MON-rbac" "$MON_S: spec.$k — 없거나 enabled false여야 한다(enabled $MON_J · NetworkPolicy는 platform/policies만 · ④)"; fi
    done
  done
}

# 17.5 MON-host — 호스트 자원을 쓰는 렌더 파드는 DaemonSet MON_NE 하나(hostNetwork true · hostPID · hostIPC 아님 · hostPath = MON_NE_HOSTPATHS 읽기 전용 · mountPropagation =
#   MON_NE_PROPAGATION) · 그 밖 파드 host* · hostPath · hostPort 0 / CR alloy.mounts · controller.volumes.extra · hostPath 0 · controller host 키 0(⑤)
mon_c17_5() {
  local d ps n i j m key vn hp cn mp ro prop pn x
  local -a psp=() tup=() props=() hps=()
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_podspec "$d" || continue
    mon_subj "$d"; read -r -a psp <<< "$AK_PSP"
    local -A hpv=()
    ak_seqlen "$d" "${psp[@]}" volumes || true
    n=$AK_N
    for ((i = 0; i < n; i++)); do
      if ak_s "$d" "${psp[@]}" volumes "$i" name; then vn=$AK_SV; else vn="#$i"; fi
      if ak_get "$d" "${psp[@]}" volumes "$i" hostPath; then
        hp='?'; if ak_s "$d" "${psp[@]}" volumes "$i" hostPath path; then hp=$AK_SV; fi
        hpv[$vn]=$hp
      fi
    done
    if [[ ${AK_DKIND[$d]} == DaemonSet && ${AK_DNAME[$d]} == "$MON_NE" ]]; then
      if ! ak_get "$d" "${psp[@]}" hostNetwork || [[ $AK_V != true ]]; then fail "17.5 MON-host" "$MON_S: 파드 hostNetwork ${AK_V:-없음} — true(노드 IP:9100 · ⑤)"; fi
      for key in hostPID hostIPC; do
        if ak_get "$d" "${psp[@]}" "$key" && [[ $AK_V == true ]]; then fail "17.5 MON-host" "$MON_S: 파드 $key true — false(⑤)"; fi
      done
      hps=(); for vn in "${!hpv[@]}"; do hps+=("${hpv[$vn]}"); done
      AK_A=("${hps[@]}"); AK_E=(); for x in $MON_NE_HOSTPATHS; do AK_E+=("${x%%>*}"); done
      if ! ak_cmp; then fail "17.5 MON-host" "$MON_S: hostPath 볼륨 ≠ {${AK_E[*]}} — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑤)"; fi
      tup=(); props=()
      for ps in initContainers containers; do
        ak_seqlen "$d" "${psp[@]}" "$ps" || continue
        m=$AK_N
        for ((i = 0; i < m; i++)); do
          ak_seqlen "$d" "${psp[@]}" "$ps" "$i" volumeMounts || true
          n=$AK_N
          for ((j = 0; j < n; j++)); do
            vn=''; mp='?'; ro='없음'; prop=''
            if ak_s "$d" "${psp[@]}" "$ps" "$i" volumeMounts "$j" name; then vn=$AK_SV; fi
            if ak_s "$d" "${psp[@]}" "$ps" "$i" volumeMounts "$j" mountPath; then mp=$AK_SV; fi
            if ak_get "$d" "${psp[@]}" "$ps" "$i" volumeMounts "$j" readOnly; then ro=$AK_V; fi
            if ak_get "$d" "${psp[@]}" "$ps" "$i" volumeMounts "$j" mountPropagation; then prop=$AK_V; props+=("$mp=${prop//\"/}"); fi
            if [[ -n $vn && -n ${hpv[$vn]+x} ]]; then
              tup+=("${hpv[$vn]}>$mp")
              if [[ $ro != true ]]; then fail "17.5 MON-host" "$MON_S: 마운트 '$mp'(hostPath ${hpv[$vn]}) readOnly $ro — true(⑤)"; fi
            fi
            if [[ $prop == '"Bidirectional"' ]]; then fail "17.5 MON-host" "$MON_S: mountPropagation Bidirectional('$mp') — 0이어야 한다(⑤)"; fi
          done
        done
      done
      AK_A=("${tup[@]}"); read -r -a AK_E <<< "$MON_NE_HOSTPATHS"
      if ! ak_cmp; then fail "17.5 MON-host" "$MON_S: 마운트 ≠ 기록(MON_NE_HOSTPATHS — <hostPath>><mountPath>) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑤)"; fi
      AK_A=("${props[@]}"); read -r -a AK_E <<< "$MON_NE_PROPAGATION"
      if ! ak_cmp; then fail "17.5 MON-host" "$MON_S: mountPropagation ≠ {$MON_NE_PROPAGATION} — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑤)"; fi
    else
      for key in hostNetwork hostPID hostIPC; do
        if ak_get "$d" "${psp[@]}" "$key" && [[ $AK_V == true ]]; then fail "17.5 MON-host" "$MON_S: 파드 $key true — 호스트 자원은 DaemonSet $MON_NE만(⑤)"; fi
      done
      for vn in "${!hpv[@]}"; do fail "17.5 MON-host" "$MON_S: hostPath 볼륨 '$vn'(${hpv[$vn]}) — 0이어야 한다(⑤)"; done
      for ps in initContainers containers; do
        ak_seqlen "$d" "${psp[@]}" "$ps" || continue
        m=$AK_N
        for ((i = 0; i < m; i++)); do
          if ak_s "$d" "${psp[@]}" "$ps" "$i" name; then cn=$AK_SV; else cn="#$i"; fi
          ak_seqlen "$d" "${psp[@]}" "$ps" "$i" ports || true
          n=$AK_N
          for ((j = 0; j < n; j++)); do
            if ak_get "$d" "${psp[@]}" "$ps" "$i" ports "$j" hostPort; then
              if ak_s "$d" "${psp[@]}" "$ps" "$i" ports "$j" name; then pn=$AK_SV; else pn="#$j"; fi
              fail "17.5 MON-host" "$MON_S: hostPort(컨테이너 '$cn' 포트 '$pn') — 0이어야 한다(⑤)"
            fi
          done
        done
      done
    fi
    unset hpv
  done
  for key in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    d=${MON_DI[$key]}; mon_subj "$d"
    mon_crf "$key" mounts
    if [[ $key == "$MON_ALLOY_LOGS" ]]; then
      if [[ $MON_J != "$MON_LOGS_MOUNTS" ]]; then fail "17.5 MON-host" "$MON_S: spec.alloy.mounts $MON_J ≠ 정확히 $MON_LOGS_MOUNTS(노드 /var/log 읽기 전용 · docker 디렉터리 끔 · ⑤)"; fi
    else
      if [[ $MON_J != "$MON_METRICS_MOUNTS" ]]; then fail "17.5 MON-host" "$MON_S: spec.alloy.mounts $MON_J ≠ 정확히 $MON_METRICS_MOUNTS(⑤)"; fi
      mon_crf "$key" vextra
      if [[ $MON_J != "$MON_METRICS_VOLUMES" ]]; then fail "17.5 MON-host" "$MON_S: spec.controller.volumes.extra $MON_J ≠ 정확히 $MON_METRICS_VOLUMES(⑤)"; fi
    fi
    mon_crf "$key" nhp
    if [[ $MON_J != 0 ]]; then fail "17.5 MON-host" "$MON_S: hostPath ${MON_J}개(spec.controller.volumes · spec.alloy.mounts) — 0이어야 한다(⑤)"; fi
    mon_crf "$key" hostk
    if [[ $MON_J != '[]' ]]; then fail "17.5 MON-host" "$MON_S: spec.controller 키 $MON_J — hostNetwork · hostPID · hostIPC 키 없음(⑤)"; fi
  done
}

# 17.6 MON-sc — 렌더 파드의 모든 컨테이너: allowPrivilegeEscalation false · capabilities.drop = [ALL] · add 없음 · privileged 아님 · runAsNonRoot(컨테이너 · 없으면 파드) true /
#   node-exporter: runAsUser 65534 · readOnlyRootFilesystem true · 파드 automount false / 두 CR: alloy.securityContext = MON_ALLOY_SC · configReloader.securityContext 없음 ·
#   enableReporting false(⑥)
mon_c17_6() {
  local d ps n i cn lbl pnr rnr ru ne name psc csc
  local -a psp=() b=()
  for ((d = 0; d < AK_NDOC; d++)); do
    ak_podspec "$d" || continue
    mon_subj "$d"; read -r -a psp <<< "$AK_PSP"
    ne=0; if [[ ${AK_DKIND[$d]} == DaemonSet && ${AK_DNAME[$d]} == "$MON_NE" ]]; then ne=1; fi
    pnr=''; if ak_get "$d" "${psp[@]}" securityContext runAsNonRoot; then pnr=$AK_V; fi
    ru=''; if ak_get "$d" "${psp[@]}" securityContext runAsUser; then ru=$AK_V; fi
    psc=''; if ak_get "$d" "${psp[@]}" securityContext seccompProfile type; then psc=$AK_V; fi
    if [[ -n $psc && $psc != '"RuntimeDefault"' ]]; then fail "17.6 MON-sc" "$MON_S: 파드 seccompProfile.type $psc — RuntimeDefault만(Unconfined · Localhost 0 · ⑥ r1)"; fi
    for ps in initContainers containers; do
      ak_seqlen "$d" "${psp[@]}" "$ps" || continue
      n=$AK_N
      for ((i = 0; i < n; i++)); do
        b=("${psp[@]}" "$ps" "$i")
        if ak_s "$d" "${b[@]}" name; then cn=$AK_SV; else cn="#$i"; fi
        if [[ $ps == initContainers ]]; then lbl="init 컨테이너 '$cn'"; else lbl="컨테이너 '$cn'"; fi
        if ! ak_get "$d" "${b[@]}" securityContext allowPrivilegeEscalation || [[ $AK_V != false ]]; then fail "17.6 MON-sc" "$MON_S: $lbl securityContext.allowPrivilegeEscalation ${AK_V:-없음} — false(⑥)"; fi
        ak_jlist "$d" "${b[@]}" securityContext capabilities drop
        if [[ $AK_JL != '["ALL"]' ]]; then fail "17.6 MON-sc" "$MON_S: $lbl securityContext.capabilities.drop $AK_JL — 정확히 [ALL](⑥)"; fi
        if ak_get "$d" "${b[@]}" securityContext capabilities add; then fail "17.6 MON-sc" "$MON_S: $lbl securityContext.capabilities.add — 있으면 안 된다(⑥)"; fi
        if ak_get "$d" "${b[@]}" securityContext privileged && [[ $AK_V == true ]]; then fail "17.6 MON-sc" "$MON_S: $lbl securityContext.privileged true — 금지(⑥)"; fi
        rnr=$pnr; if ak_get "$d" "${b[@]}" securityContext runAsNonRoot; then rnr=$AK_V; fi
        if [[ $rnr != true ]]; then fail "17.6 MON-sc" "$MON_S: $lbl runAsNonRoot ${rnr:-없음}(컨테이너 · 없으면 파드) — true(⑥)"; fi
        csc=$psc; if ak_get "$d" "${b[@]}" securityContext seccompProfile type; then csc=$AK_V; fi
        if [[ $csc != '"RuntimeDefault"' ]]; then fail "17.6 MON-sc" "$MON_S: $lbl seccompProfile.type ${csc:-없음}(컨테이너 · 없으면 파드) — RuntimeDefault(⑥ r1)"; fi
        if [[ $ne == 1 ]]; then
          x=$ru; if ak_get "$d" "${b[@]}" securityContext runAsUser; then x=$AK_V; fi
          if [[ $x != "$MON_NE_RUNASUSER" ]]; then fail "17.6 MON-sc" "$MON_S: $lbl runAsUser ${x:-없음}(컨테이너 · 없으면 파드) — $MON_NE_RUNASUSER(⑥)"; fi
          if ! ak_get "$d" "${b[@]}" securityContext readOnlyRootFilesystem || [[ $AK_V != true ]]; then fail "17.6 MON-sc" "$MON_S: $lbl securityContext.readOnlyRootFilesystem ${AK_V:-없음} — true(⑥)"; fi
        fi
      done
    done
    if [[ $ne == 1 ]] && { ! ak_get "$d" "${psp[@]}" automountServiceAccountToken || [[ $AK_V != false ]]; }; then
      fail "17.6 MON-sc" "$MON_S: 파드 automountServiceAccountToken ${AK_V:-없음} — false(⑥)"
    fi
  done
  for name in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    d=${MON_DI[$name]}; mon_subj "$d"
    mon_crf "$name" sc
    if [[ $MON_J != "$MON_ALLOY_SC" ]]; then fail "17.6 MON-sc" "$MON_S: spec.alloy.securityContext $MON_J ≠ 정확히 $MON_ALLOY_SC(privileged · runAsUser · runAsNonRoot 키 없음 · ⑥)"; fi
    mon_crf "$name" rsc
    if [[ $MON_J != null ]]; then fail "17.6 MON-sc" "$MON_S: spec.configReloader.securityContext $MON_J — 없어야 한다(차트 기본 = 비루트 65534 · drop ALL · ⑥)"; fi
    mon_crf "$name" rep
    if [[ $MON_J != false ]]; then fail "17.6 MON-sc" "$MON_S: spec.alloy.enableReporting $MON_J — false(익명 사용 통계 끔 · ⑥)"; fi
  done
}

# 17.7 MON-place — values presets · CR controller.type · replicas · nodeSelector · Deployment replicas · nodeSelector · DaemonSet nodeSelector(⑦)
mon_c17_7() {
  local d name
  if [[ $MON_HASVAL == 1 ]]; then
    if [[ ${MON_V[4]} != "$MON_PRESETS_METRICS" ]]; then mon_vfail "17.7 MON-place" collectors.alloy-metrics.presets "${MON_V[4]}" "정확히 $MON_PRESETS_METRICS(순서 그대로 · ⑦)"; fi
    if [[ ${MON_V[5]} != "$MON_PRESETS_LOGS" ]]; then mon_vfail "17.7 MON-place" collectors.alloy-logs.presets "${MON_V[5]}" "정확히 $MON_PRESETS_LOGS(순서 그대로 · ⑦)"; fi
  fi
  d=${MON_DI[$MON_ALLOY_METRICS]}; mon_subj "$d"
  mon_crf "$MON_ALLOY_METRICS" type
  if [[ $MON_J != '"statefulset"' ]]; then fail "17.7 MON-place" "$MON_S: spec.controller.type $MON_J — statefulset(⑦)"; fi
  mon_crf "$MON_ALLOY_METRICS" repl
  if [[ $MON_J != 1 ]]; then fail "17.7 MON-place" "$MON_S: spec.controller.replicas $MON_J — 1(⑦)"; fi
  if ! mon_kv_exact "$MON_NSEL_METRICS" "$d" spec controller nodeSelector; then fail "17.7 MON-place" "$MON_S: spec.controller.nodeSelector ≠ 정확히 {$MON_NSEL_METRICS}(⑦)"; fi
  d=${MON_DI[$MON_ALLOY_LOGS]}; mon_subj "$d"
  mon_crf "$MON_ALLOY_LOGS" type
  if [[ $MON_J != '"daemonset"' ]]; then fail "17.7 MON-place" "$MON_S: spec.controller.type $MON_J — daemonset(⑦)"; fi
  if ! mon_kv_exact "$MON_NSEL_LINUX" "$d" spec controller nodeSelector; then fail "17.7 MON-place" "$MON_S: spec.controller.nodeSelector ≠ 정확히 {$MON_NSEL_LINUX}(노드 둘 · ⑦)"; fi
  for name in $MON_DEPLOYS; do
    d=${MON_DOC["Deployment/$name"]:-}
    [[ -n $d ]] || continue
    mon_subj "$d"
    if ! ak_get "$d" spec replicas || [[ $AK_V != 1 ]]; then fail "17.7 MON-place" "$MON_S: replicas ${AK_V:-없음} — 1(⑦)"; fi
    if ! mon_kv_exact "$MON_NSEL_DATA" "$d" spec template spec nodeSelector; then fail "17.7 MON-place" "$MON_S: nodeSelector ≠ 정확히 {$MON_NSEL_DATA}(노드 B · ⑦)"; fi
  done
  d=${MON_DOC["DaemonSet/$MON_NE"]:-}
  if [[ -n $d ]]; then
    mon_subj "$d"
    if ! mon_kv_exact "$MON_NSEL_LINUX" "$d" spec template spec nodeSelector; then fail "17.7 MON-place" "$MON_S: nodeSelector ≠ 정확히 {$MON_NSEL_LINUX}(노드 둘 · ⑦)"; fi
  fi
}

# 17.8 MON-port — CR extraPorts(alloy-metrics = MON_PORTS_METRICS · alloy-logs 없음) · 렌더 Service 노출 필드(⑧)
mon_c17_8() {
  local d i np nm x want out line
  local -A svcj=() wsvc=()
  d=${MON_DI[$MON_ALLOY_METRICS]}; mon_subj "$d"
  mon_crf "$MON_ALLOY_METRICS" ptup
  want=$(printf '%s\n' $MON_PORTS_METRICS | LC_ALL=C sort | paste -sd' ' -)
  x=$(printf '%s\n' $MON_J | LC_ALL=C sort | paste -sd' ' -)
  if [[ $x != "$want" ]]; then fail "17.8 MON-port" "$MON_S: spec.alloy.extraPorts [$x] ≠ 정확히 [$want](<이름>:<port>:<targetPort>:<protocol>:<appProtocol> · ⑧)"; fi
  # (r1) extraPorts 항목 키 = 정확히 MON_PORT_KEYS(hostPort · nodePort 없음)
  mon_crf "$MON_ALLOY_METRICS" pkeys
  local -a pk=()
  read -r -a pk <<< "$MON_J"
  for x in "${pk[@]}"; do
    if [[ $x != "$MON_PORT_KEYS" ]]; then fail "17.8 MON-port" "$MON_S: spec.alloy.extraPorts 항목 키 {$x} ≠ 정확히 {$MON_PORT_KEYS}(hostPort · nodePort 없음 · ⑧ r1)"; fi
  done
  d=${MON_DI[$MON_ALLOY_LOGS]}; mon_subj "$d"
  mon_crf "$MON_ALLOY_LOGS" eports
  if [[ $MON_J != null && $MON_J != '[]' ]]; then fail "17.8 MON-port" "$MON_S: spec.alloy.extraPorts $MON_J — 없어야 한다(⑧)"; fi
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == Service ]] || continue
    mon_subj "$d"
    if ak_get "$d" spec type && [[ $AK_V != '"ClusterIP"' && $AK_V != '""' ]]; then fail "17.8 MON-port" "$MON_S: spec.type $AK_V — ClusterIP(또는 빈 값)만(⑧)"; fi
    for x in externalIPs loadBalancerIP loadBalancerSourceRanges externalTrafficPolicy; do
      if ak_get "$d" spec "$x"; then fail "17.8 MON-port" "$MON_S: spec.$x — 있으면 안 된다(⑧)"; fi
    done
    ak_seqlen "$d" spec ports || true
    np=$AK_N
    for ((i = 0; i < np; i++)); do
      if ak_get "$d" spec ports "$i" nodePort; then
        if ak_s "$d" spec ports "$i" name; then nm=$AK_SV; else nm="#$i"; fi
        fail "17.8 MON-port" "$MON_S: 포트 '$nm' nodePort — 있으면 안 된다(⑧)"
      fi
    done
  done
  # (r1) 렌더 Service spec = 정확히 MON_SVC_SPECS(sort_keys · to_json 글자 — 키 · 포트 · selector 전부)
  # shellcheck disable=SC2016
  if ! out=$(src_extract "$MON_IDX" 'select(kind == "map") | select(((.kind // "") | tostring) == "Service") | (((.metadata.name // "-") | tostring) + strenv(YQ_SEP) + (.spec | sort_keys(..) | to_json(0)))' 2>/dev/null); then
    fail "17.8 MON-port" "$MON_L: yq 추출 실패(Service spec) — fail-closed(⑧)"; return 0
  fi
  while IFS= read -r line; do [[ -n $line ]] && wsvc["k:${line%%=*}"]=${line#*=}; done <<< "$MON_SVC_SPECS"
  while IFS= read -r line; do [[ -n $line ]] && svcj["k:${line%%"$YQ_SEP"*}"]=${line#*"$YQ_SEP"}; done <<< "$out"
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == Service ]] || continue
    mon_subj "$d"; nm=${AK_DNAME[$d]}
    if [[ -z ${wsvc["k:$nm"]:-} ]]; then fail "17.8 MON-port" "$MON_S: Service 기록 없음 — 렌더 Service는 MON_SVC_SPECS의 셋뿐(⑧ r1)"
    elif [[ ${svcj["k:$nm"]:-} != "${wsvc["k:$nm"]}" ]]; then fail "17.8 MON-port" "$MON_S: spec ≠ 기록(MON_SVC_SPECS — 키 {type, ports, selector} · type ClusterIP · 포트 · selector 글자 그대로) — 렌더 ${svcj["k:$nm"]:-없음}(⑧ r1)"; fi
  done
}

# 17.9 MON-hook — values waitForAlloyRemoval false · 렌더 객체 · 파드 템플릿 어노테이션 키 helm.sh/hook* · argocd.argoproj.io/hook* 0 · kind Job · CronJob · Pod 0(⑨)
mon_c17_9() {
  local d k tp
  local -a psp=()
  if [[ $MON_HASVAL == 1 && ${MON_V[6]} != false ]]; then mon_vfail "17.9 MON-hook" alloy-operator.waitForAlloyRemoval.enabled "${MON_V[6]}" "false여야 한다(제거 훅 Job 0 — 지울 때의 순서는 README §5 · ⑨)"; fi
  for ((d = 0; d < AK_NDOC; d++)); do
    mon_subj "$d"
    case ${AK_DKIND[$d]} in
      Job|CronJob|Pod) fail "17.9 MON-hook" "$MON_S: ${AK_DKIND[$d]} — 렌더에 0이어야 한다(훅 0 · ⑨)" ;;
    esac
    ak_keys "$d" metadata annotations; ak_kplain
    for k in "${AK_A[@]}"; do
      if [[ $k == helm.sh/hook* || $k == argocd.argoproj.io/hook* ]]; then fail "17.9 MON-hook" "$MON_S: 어노테이션 '$k' — 0이어야 한다(⑨)"; fi
    done
    if ak_podspec "$d"; then
      read -r -a psp <<< "$AK_PSP"
      ak_keys "$d" "${psp[@]:0:${#psp[@]}-1}" metadata annotations; ak_kplain
      for k in "${AK_A[@]}"; do
        if [[ $k == helm.sh/hook* || $k == argocd.argoproj.io/hook* ]]; then fail "17.9 MON-hook" "$MON_S: 파드 템플릿 어노테이션 '$k' — 0이어야 한다(⑨)"; fi
      done
    fi
  done
}

# 17.10 MON-crd — 렌더 CRD = 정확히 MON_CRD 하나 · argocd.argoproj.io/sync-options = MON_CRD_SYNC(⑩)
mon_c17_10() {
  local d n=0
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[$d]} == CustomResourceDefinition ]] || continue
    mon_subj "$d"
    if [[ ${AK_DNAME[$d]} != "$MON_CRD" ]]; then fail "17.10 MON-crd" "$MON_S: CRD 집합 ≠ {$MON_CRD}(includeCRDs — PodLogs · ServiceMonitor 등 0 · ⑩)"; continue; fi
    n=$((n + 1))
    if ! ak_get "$d" metadata annotations argocd.argoproj.io/sync-options || [[ $AK_V != "\"$MON_CRD_SYNC\"" ]]; then
      fail "17.10 MON-crd" "$MON_S: argocd.argoproj.io/sync-options ${AK_V:-없음} — \"$MON_CRD_SYNC\"(삭제 보호 · kustomize 패치 · ⑩)"
    fi
  done
  if [[ $n != 1 ]]; then fail "17.10 MON-crd" "$MON_L CustomResourceDefinition/$MON_CRD: CRD ${n}개 — 정확히 하나(⑩)"; fi
}

# 17.11 MON-feature — release-info feature 집합 · collector 집합 · values applicationObservability · Alloy 설정 prometheus.operator.* 0(⑪)
mon_c17_11() {
  local l x cm t a b c e
  local -a fs=() cs=()
  if [[ $MON_HASVAL == 1 ]]; then
    if [[ ${MON_V[7]} != "$MON_APPOBS_DESTS" ]]; then mon_vfail "17.11 MON-feature" applicationObservability.destinations "${MON_V[7]}" "정확히 $MON_APPOBS_DESTS(⑪)"; fi
    if [[ ${MON_V[8]} != false ]]; then mon_vfail "17.11 MON-feature" applicationObservability.logs.enabled "${MON_V[8]}" "false여야 한다(⑪)"; fi
    if [[ ${MON_V[11]} != false ]]; then mon_vfail "17.11 MON-feature" applicationObservability.metrics.enabled "${MON_V[11]}" "false여야 한다(OTLP는 트레이스만 — 앱 OTLP 지표 무필터 0 · ⑪ r1)"; fi
  fi
  mon_cmsubj "$MON_RELEASE_INFO"
  while IFS= read -r l; do
    if [[ $l =~ ^grafana_kubernetes_monitoring_feature_info\{(.*)\} ]]; then
      x='?'; if [[ ${BASH_REMATCH[1]} =~ (^|[ ,])feature=\"([^\"]*)\" ]]; then x=${BASH_REMATCH[2]}; fi
      fs+=("$x")
    elif [[ $l =~ ^grafana_kubernetes_monitoring_collector_info\{(.*)\} ]]; then
      e=${BASH_REMATCH[1]}; x='?'; a='?'
      if [[ $e =~ (^|[ ,])name=\"([^\"]*)\" ]]; then x=${BASH_REMATCH[2]}; fi
      if [[ $e =~ (^|[ ,])kind=\"([^\"]*)\" ]]; then a=${BASH_REMATCH[2]}; fi
      cs+=("$x:$a")
    fi
  done <<< "$MON_RI"
  AK_A=("${fs[@]}"); read -r -a AK_E <<< "$MON_FEATURES"
  if ! ak_cmp; then fail "17.11 MON-feature" "$MON_S: feature 집합(grafana_kubernetes_monitoring_feature_info) ≠ {${MON_FEATURES// /, }} — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑪)"; fi
  AK_A=("${cs[@]}"); read -r -a AK_E <<< "$MON_COLLECTORS"
  if ! ak_cmp; then fail "17.11 MON-feature" "$MON_S: collector 집합(grafana_kubernetes_monitoring_collector_info <name>:<kind>) ≠ {${MON_COLLECTORS// /, }} — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑪)"; fi
  for cm in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    mon_cmsubj "$cm"
    while IFS=$YQ_SEP read -r t a b c e l; do
      if [[ $t == B && $c == prometheus.operator.* ]]; then fail "17.11 MON-feature" "$MON_S: prometheus.operator 컴포넌트 '$c ${e:-}'(줄 ${l:-?}) — 0이어야 한다(CVE-2026-75889 전제 · Alloy ≥ 1.19 판 올림 전까지 · ⑪)"; fi
    done <<< "${MON_SCAN[$cm]}"
  done
  # (r1) OTLP 수신기 출력 = 트레이스만 — alloy-metrics 설정의 otelcol.receiver.otlp › output 블록(정확히 하나)의 속성 = 정확히 MON_OTLP_OUTPUT
  local id row blk nm val nr ob='' no=0
  local -a oa=()
  mon_cmsubj "$MON_ALLOY_METRICS"; mon_cfg_load "$MON_ALLOY_METRICS"
  for id in "${!MON_BN[@]}"; do
    if [[ ${MON_BN[$id]} == output && ${MON_BN[${MON_BP[$id]}]:-} == otelcol.receiver.otlp ]]; then ob=$id; no=$((no + 1)); fi
  done
  if [[ $no == 1 ]]; then
    for row in "${MON_AR[@]}"; do
      IFS=$YQ_SEP read -r blk nm val nr <<< "$row"
      if [[ $blk == "$ob" ]]; then oa+=("$nm"); fi
    done
  fi
  AK_A=("${oa[@]}"); read -r -a AK_E <<< "$MON_OTLP_OUTPUT"
  if [[ $no != 1 ]] || ! ak_cmp; then fail "17.11 MON-feature" "$MON_S: otelcol.receiver.otlp › output 속성 [${oa[*]:-없음}](output 블록 ${no}개) — 정확히 {${MON_OTLP_OUTPUT// /, }}(OTLP 지표 · 로그 파이프라인 끔 · ⑪ r1)"; fi
}

# 17.12 MON-objects — 객체 (group, kind, 이름) = MON_OBJECTS · namespaced = MON_NS · 클러스터 범위 = ns 키 없음 · 한 번씩 · 그 밖 0(⑫)
mon_c17_12() {
  local d e key nm gk kind ck
  local -A want=() seen=()
  for e in $MON_OBJECTS; do want["k:$e"]=1; done
  MON_NOBJ=0
  for ((d = 0; d < AK_NDOC; d++)); do
    mon_subj "$d"; MON_NOBJ=$((MON_NOBJ + 1))
    ap_gk "${AK_DAPI[$d]}" "${AK_DKIND[$d]}"
    key="$AP_GK/${AK_DNAME[$d]}"
    ck=0; if [[ " $MON_CLUSTER_KINDS " == *" $AP_GK "* ]]; then ck=1; fi
    if [[ $ck == 1 && ${AK_DHASNS[$d]} == 1 ]]; then fail "17.12 MON-objects" "$MON_S: metadata.namespace ${AK_DNS[$d]} — 클러스터 범위 객체는 namespace 키가 없어야 한다(⑫)"
    elif [[ $ck == 0 && ( ${AK_DHASNS[$d]} != 1 || ${AK_DNS[$d]} != "$MON_NS" ) ]]; then fail "17.12 MON-objects" "$MON_S: metadata.namespace ${AK_DNS[$d]:-없음} — $MON_NS여야 한다(⑫)"
    fi
    if [[ -z ${want["k:$key"]:-} ]]; then fail "17.12 MON-objects" "$MON_S: 객체 집합(MON_OBJECTS 23) 밖 — 차트 부가물 · extraObjects · 패치로 생긴 것 0(⑫)"; fi
    seen["k:$key"]=$(( ${seen["k:$key"]:-0} + 1 ))
    if [[ ${seen["k:$key"]} == 2 ]]; then fail "17.12 MON-objects" "$MON_S: 같은 객체 둘 이상 — 한 번만(⑫)"; fi
  done
  for e in $MON_OBJECTS; do
    [[ -z ${seen["k:$e"]:-} ]] || continue
    nm=${e##*/}; gk=${e%/*}; kind=${gk##*/}
    if [[ " $MON_CLUSTER_KINDS " == *" $gk "* ]]; then fail "17.12 MON-objects" "$MON_L $kind/$nm: 없음 — MON_OBJECTS의 객체(⑫)"
    else fail "17.12 MON-objects" "$MON_L $kind/$MON_NS/$nm: 없음 — MON_OBJECTS의 객체(⑫)"; fi
  done
  mon_c17_12_cr
}
# (T098 보정 2026-12-15 — 리뷰 r1) ⑫ 두 Alloy CR spec — 판별 기록값(MON_CR_SPECS '<판>/<CR 이름>' 글자 그대로) · 키 집합(MON_CR_KEYS — 계약) · 고정 값(MON_CR_FIXED — 계약).
#   CR spec은 operator가 런타임에 만드는 수집기 워크로드(StatefulSet · DaemonSet · Service · SA)의 values다 — extraContainers · serviceAccount · service · envFrom ·
#   configMap 내용 · extraObjects 같은 키가 렌더 검사를 비켜 가지 않게 통째로 고정한다(리뷰 A-2 · B F1).
MON_CR_NSPEC=0
mon_c17_12_cr() {
  local name d l fld cr want field
  local -A fmap=([spec]=skeys [spec.alloy]=akeys [spec.controller]=ckeys [spec.configReloader]=rkeys [spec.alloy.configMap]=cm [spec.crds]=crds [spec.nameOverride]=nov)
  MON_CR_NSPEC=0
  for name in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    d=${MON_DI[$name]}; mon_subj "$d"
    mon_crf "$name" spec
    want=''; cr=0
    while IFS= read -r l; do
      if [[ ${l%%=*} == "$MON_VER/$name" ]]; then cr=$((cr + 1)); want=${l#*=}; fi
    done <<< "$MON_CR_SPECS"
    if [[ $cr != 1 ]]; then fail "17.12 MON-objects" "$MON_S: spec — MON_CR_SPECS에 '$MON_VER/$name' 행이 정확히 하나 있어야 한다(${cr}개 · 판 올림 · values 변경 PR이 행을 고치거나 더한다 · ⑫)"
    elif [[ $MON_J != "$want" ]]; then fail "17.12 MON-objects" "$MON_S: spec ≠ 판별 기록값(MON_CR_SPECS '$MON_VER/$name' — sort_keys · to_json 글자) — 렌더 $MON_J(⑫)"
    else MON_CR_NSPEC=$((MON_CR_NSPEC + 1)); fi
    while IFS= read -r l; do
      [[ -n $l && ${l%% *} == "$name" ]] || continue
      l=${l#* }; field=${l%%=*}; want=${l#*=}
      mon_crf "$name" "${fmap[$field]}"
      if [[ $MON_J != "$want" ]]; then fail "17.12 MON-objects" "$MON_S: $field 키 {$MON_J} ≠ 정확히 {$want}(MON_CR_KEYS — 계약 ⑫ · extraContainers · initContainers · serviceAccount · service · extraEnv · envFrom · extraArgs · extraObjects 0)"; fi
    done <<< "$MON_CR_KEYS"
    while IFS= read -r l; do
      [[ -n $l && ${l%% *} == "$name" ]] || continue
      l=${l#* }; field=${l%%=*}; want=${l#*=}
      mon_crf "$name" "${fmap[$field]}"
      if [[ $MON_J != "$want" ]]; then fail "17.12 MON-objects" "$MON_S: $field $MON_J ≠ 정확히 $want(MON_CR_FIXED — 계약 ⑫ · configMap.content · name · key 0)"; fi
    done <<< "$MON_CR_FIXED"
  done
}

# (T098 보정 2026-12-15 — 리뷰 r2 · 계약 ⑭ 「r2」) 17.14 MON-cfg — Alloy 설정 겹 방어. ⓐ 고정(mon_c17_14_sha — mon_main이 스캔 전에 부른다 · 판독 실패에서도) ·
#   ⓑ 컴포넌트(mon_c17_14_comp) · ⓓ 대상 재작성 · 토큰 대상 출처 · 전송 속성(mon_c17_14_rules) · ⓔ 파일 읽기 · 경로 rule · 글자 __path(mon_c17_14_files) · SA 토큰 경로
#   해독 · 글롭(mon_c17_14_sapath). ⓒ는 스캐너(점 옆 공백)와 mon_c17_2_cfg(주소 · 자격 참조를 모든 컴포넌트에)에 있다. 층마다 따로 판정한다 — 리뷰 rr1의 근본 원인
#   (금지 목록 스캐너가 정규식 밖 컴포넌트를 보지 않았다)을 허용 기록으로 바꾼다. 겹 독립성 근거는 한 층의 호출 한 줄을 지운 변이(모노레포 .superpowers/t098/scratch-r2).
MON_NCFGSHA=0; MON_NCOMP=0; MON_NRULE=0; MON_NTOK=0; MON_NFILE=0; MON_NPRULE=0
MON_CID=0; MON_CREL=''; MON_CINR=0; MON_RTL=''; MON_RAC=''; MON_RADDR=0; MON_RPATH=0
declare -A MON_XP=() MON_RORD=()
MON_ACID=(); MON_AREL=(); MON_AINR=()
# ⓔ SA 토큰 경로 판정(POSIX awk — mawk · gawk 공통). 입력 = 줄마다 <꼬리표>US<속성 값 · 블록 라벨 글자>. 글자 안의 문자열("…" — River 이스케이프 \x \u \U \ooo \n …를
#   해독 · `…` 그대로)을 꺼내 하나씩 · 이어 붙여 본다: `/`가 있고 (소문자) serviceaccount · run/secrets를 담거나(정규화 앞뒤) 글롭(* ? […] {…} — 넓게: *는 /도 넘고 {…}는 *)
#   으로 읽은 꼴이 MON_SA_TOKEN_PATHS(paths — 상대 경로면 / 뒤 조각)에 맞으면 <꼬리표>US<사유>. 정규화 = // · . · ..(앞이 없으면 버린다). 출력 가능한 ASCII 밖의 해독
#   글자는 ?(아무 글자 하나)로 넓게 잡는다.
MON_AWK_SAPATH='BEGIN { np = split(paths, P, " ") }
function hexv(h,   i, c, v) { v = 0; h = tolower(h); if (h == "") return -1; for (i = 1; i <= length(h); i++) { c = index("0123456789abcdef", substr(h, i, 1)); if (c == 0) return -1; v = v * 16 + c - 1 } return v }
function octv(h,   i, c, v) { v = 0; for (i = 1; i <= length(h); i++) { c = index("01234567", substr(h, i, 1)); if (c == 0) return -1; v = v * 8 + c - 1 } return v }
function chr(n) { if (n >= 32 && n < 127) return sprintf("%c", n); return "?" }
function lits(t,   i, n, c, s, q, r, e) {
  n = 0; q = 0; r = 0; s = ""
  for (i = 1; i <= length(t); i++) {
    c = substr(t, i, 1)
    if (r) { if (c == "`") { L[++n] = s; s = ""; r = 0 } else s = s c; continue }
    if (q) {
      if (c == "\\") {
        e = substr(t, i + 1, 1)
        if (e == "x") { s = s chr(hexv(substr(t, i + 2, 2))); i += 3 }
        else if (e == "u") { s = s chr(hexv(substr(t, i + 2, 4))); i += 5 }
        else if (e == "U") { s = s chr(hexv(substr(t, i + 2, 8))); i += 9 }
        else if (e ~ /^[0-7]$/) { s = s chr(octv(substr(t, i + 1, 3))); i += 3 }
        else if (e == "a" || e == "b" || e == "f" || e == "n" || e == "r" || e == "t" || e == "v") { s = s "?"; i++ }
        else { s = s e; i++ }
        continue
      }
      if (c == "\"") { L[++n] = s; s = ""; q = 0 } else s = s c
      continue
    }
    if (c == "\"") { q = 1; s = "" } else if (c == "`") { r = 1; s = "" }
  }
  if (q || r) L[++n] = s
  return n
}
function norm(p,   n, i, k, abs, res, seg) {
  abs = (substr(p, 1, 1) == "/"); n = split(p, seg, "/"); k = 0
  for (i = 1; i <= n; i++) {
    if (seg[i] == "" || seg[i] == ".") continue
    if (seg[i] == "..") { if (k > 0) k--; continue }
    R[++k] = seg[i]
  }
  res = ""
  for (i = 1; i <= k; i++) res = res (i > 1 ? "/" : "") R[i]
  return (abs ? "/" : "") res
}
function g2re(p,   i, c, r, j, m) {
  r = ""; m = length(p)
  for (i = 1; i <= m; i++) {
    c = substr(p, i, 1)
    if (c == "*") { r = r ".*"; continue }
    if (c == "?") { r = r "."; continue }
    if (c == "[") { j = index(substr(p, i + 1), "]"); if (j > 0) { r = r "."; i += j; continue } }
    if (c == "{") { j = index(substr(p, i + 1), "}"); if (j > 0) { r = r ".*"; i += j; continue } }
    if (c == "\\" && i < m) { i++; c = substr(p, i, 1) }
    if (index("\\.[]()*+?{}|^$", c) > 0) r = r "\\" c; else r = r c
  }
  return "^" r "$"
}
function hit(s,   t, re, i, k, low) {
  if (index(s, "/") == 0) return 0
  low = tolower(s)
  if (index(low, "serviceaccount") > 0 || index(low, "run/secrets") > 0) return 1
  s = norm(s); low = tolower(s)
  if (index(low, "serviceaccount") > 0 || index(low, "run/secrets") > 0) return 1
  re = g2re(s)
  for (i = 1; i <= np; i++) {
    if (P[i] ~ re) return 1
    if (substr(s, 1, 1) != "/") { t = P[i]; while ((k = index(t, "/")) > 0) { t = substr(t, k + 1); if (t ~ re) return 1 } }
  }
  return 0
}
{
  k = index($0, us); if (k == 0) next
  tag = substr($0, 1, k - 1); n = lits(substr($0, k + 1)); j = ""
  for (i = 1; i <= n; i++) { j = j L[i]; if (hit(L[i])) { print tag us "문자열 " i; next } }
  if (n > 1 && hit(j)) print tag us "이은 문자열"
}'
mon_comp() { # <블록 번호> → MON_CID(자기 포함 가장 가까운 컴포넌트 자리 블록 — 부모가 뿌리 · declare) · MON_CREL(그 아래 블록 이름을 >로 — 자기가 컴포넌트면 빈 값) ·
  #   MON_CINR(자기 · 그 사이에 rule이 있으면 1)
  local b=$1 p=''
  MON_CID=0; MON_CREL=''; MON_CINR=0
  while [[ $b != 0 && -n ${MON_BN[$b]:-} ]]; do
    if [[ ${MON_BP[$b]} == 0 || ${MON_BN[${MON_BP[$b]}]:-} == declare ]]; then MON_CID=$b; MON_CREL=$p; return 0; fi
    if [[ ${MON_BN[$b]} == rule ]]; then MON_CINR=1; fi
    p="${MON_BN[$b]}${p:+>$p}"
    b=${MON_BP[$b]}
  done
  MON_CREL=$p
}
MON_ABLK=(); MON_ANM=(); MON_AVAL=(); MON_ANR=()
declare -A MON_RCAN=() MON_RCLS=()
mon_c17_14_prep() { # <ConfigMap 이름> → mon_cfg_load + MON_XP[블록] = 뿌리부터 경로 · MON_RORD[rule 블록] = 부모 안 rule 순번 · A 행을 배열로(MON_ABLK · MON_ANM ·
  #   MON_AVAL · MON_ANR — here-string 없이 펼친다) · MON_ACID · MON_AREL · MON_AINR[A 행 순번] = 컴포넌트 자리 블록 · 그 아래 상대 경로(<블록>>…><속성>) · rule 안이면 1 ·
  #   rule마다 MON_RCAN[블록] = <부모 경로>>rule#<순번>{<이름=값 — LC_ALL=C 정렬 · 「 · 」로>} · MON_RCLS[블록] = <ⓓ 꼴 0|1><ⓔ 꼴 0|1>(mon_rule_class — 정렬은 설정마다 sort 한 번)
  local i row rest blk nm val id x srt=''
  local -A cnt=() rtl=() rac=() rs=()
  mon_cfg_load "$1"
  MON_XP=(); MON_RORD=(); MON_ACID=(); MON_AREL=(); MON_AINR=(); MON_ABLK=(); MON_ANM=(); MON_AVAL=(); MON_ANR=(); MON_RCAN=(); MON_RCLS=()
  for ((i = 1; i <= MON_NB; i++)); do
    [[ -n ${MON_BN[$i]:-} ]] || continue
    mon_bpath "$i"; MON_XP[$i]=$MON_BPATH
    if [[ ${MON_BN[$i]} == rule ]]; then cnt[${MON_BP[$i]}]=$(( ${cnt[${MON_BP[$i]}]:-0} + 1 )); MON_RORD[$i]=${cnt[${MON_BP[$i]}]}; rs[$i]=''; fi
  done
  for ((i = 0; i < ${#MON_AR[@]}; i++)); do
    row=${MON_AR[$i]}
    blk=${row%%"$YQ_SEP"*}; rest=${row#*"$YQ_SEP"}; nm=${rest%%"$YQ_SEP"*}; rest=${rest#*"$YQ_SEP"}
    val=${rest%"$YQ_SEP"*}
    MON_ABLK[i]=$blk; MON_ANM[i]=$nm; MON_AVAL[i]=$val; MON_ANR[i]=${rest##*"$YQ_SEP"}
    mon_comp "$blk"
    MON_ACID[i]=$MON_CID; MON_AREL[i]="${MON_CREL:+$MON_CREL>}$nm"; MON_AINR[i]=$MON_CINR
    if [[ ${MON_BN[$blk]:-} == rule ]]; then
      srt+="$blk$YQ_SEP$nm=$val"$'\n'
      case $nm in
        target_label) rtl[$blk]=$val ;;
        action) rac[$blk]=$val ;;
      esac
    fi
  done
  if [[ -n $srt ]]; then
    while IFS= read -r x; do
      [[ -n $x ]] || continue
      id=${x%%"$YQ_SEP"*}; rs[$id]+="${rs[$id]:+ · }${x#*"$YQ_SEP"}"
    done < <(printf '%s' "$srt" | LC_ALL=C sort -t "$YQ_SEP" -k1,1n -k2,2)
  fi
  for id in "${!rs[@]}"; do
    MON_RCAN[$id]="${MON_XP[${MON_BP[$id]}]:-(뿌리)}>rule#${MON_RORD[$id]:-?}{${rs[$id]}}"
    MON_RTL=${rtl[$id]:-}; MON_RAC=${rac[$id]:-}; mon_rule_class
    MON_RCLS[$id]="$MON_RADDR$MON_RPATH"
  done
}
mon_rule_class() { # MON_RTL · MON_RAC → MON_RADDR(ⓓ 대상 재작성 꼴이면 1) · MON_RPATH(ⓔ 경로 꼴이면 1). 글자 그대로 = 이름 문자열 "[A-Za-z0-9_]*"(식 · 이스케이프 · $ 참조가 아님)
  local lit=0 alit=0
  MON_RADDR=0; MON_RPATH=0
  if [[ -z $MON_RTL || $MON_RTL =~ ^\"[A-Za-z0-9_]*\"$ ]]; then lit=1; fi
  if [[ -z $MON_RAC || $MON_RAC =~ ^\"[A-Za-z0-9_]*\"$ ]]; then alit=1; fi
  if [[ $lit == 0 || $alit == 0 || ${MON_RAC,,} == '"labelmap"' ]]; then MON_RADDR=1; MON_RPATH=1; fi
  if [[ $MON_RTL =~ ^\"(__address__|__scheme__|__metrics_path__|__param_[A-Za-z0-9_]*|__scrape_[A-Za-z0-9_]*)\"$ ]]; then MON_RADDR=1; fi
  if [[ $MON_RTL == '"__path__"' || $MON_RTL == '"__path_exclude__"' ]]; then MON_RPATH=1; fi
}
mon_c17_14_sha() { # ⓐ — 두 설정 config.alloy(yq 해독 문자열 — @base64로 바이트 그대로)의 sha256 = MON_CFG_SHA '<판>/<ConfigMap 이름>'
  local cm b got
  local -a sha=()
  MON_NCFGSHA=0
  if command -v sha256sum >/dev/null 2>&1; then sha=(sha256sum); elif command -v shasum >/dev/null 2>&1; then sha=(shasum -a 256)
  else fail "17.14 MON-cfg" "$MON_L: 설정 sha256 — sha256 도구 없음(sha256sum · shasum · fail-closed · ⑭ ⓐ)"; return 0; fi
  for cm in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    mon_cmsubj "$cm"
    # shellcheck disable=SC2016
    if ! b=$(MON_CM=$cm src_extract "$MON_IDX" 'select(kind == "map") | select(((.kind // "") | tostring) == "ConfigMap") | select(((.metadata.name // "") | tostring) == strenv(MON_CM)) | ((.data | select(kind == "map") | .["config.alloy"] | select(tag == "!!str") | @base64) // "-")' 2>/dev/null); then
      fail "17.14 MON-cfg" "$MON_S: 설정 sha256 — yq 추출 실패(fail-closed · ⑭ ⓐ)"; continue
    fi
    if [[ -z $b || $b == - || $b == *$'\n'* ]]; then fail "17.14 MON-cfg" "$MON_S: 설정 sha256 — data config.alloy(비지 않은 문자열)가 정확히 하나가 아니다(fail-closed · ⑭ ⓐ)"; continue; fi
    got=$(printf '%s' "$b" | base64 -d 2>/dev/null | "${sha[@]}" 2>/dev/null | cut -c1-64) || got=''
    if [[ ! $got =~ ^[0-9a-f]{64}$ ]]; then fail "17.14 MON-cfg" "$MON_S: 설정 sha256 계산 실패(base64 · sha256 — fail-closed · ⑭ ⓐ)"; continue; fi
    if ! ak_row "$MON_CFG_SHA" "$MON_VER/$cm"; then
      fail "17.14 MON-cfg" "$MON_S: 설정 sha256 — MON_CFG_SHA에 '$MON_VER/$cm' 행이 정확히 하나 있어야 한다(렌더 $got · values · extraConfig · 판을 바꾸는 PR이 같은 PR에서 행을 고치거나 더한다 · ⑭ ⓐ)"
      continue
    fi
    if [[ $got != "$AK_ROW" ]]; then
      fail "17.14 MON-cfg" "$MON_S: 설정 sha256 $got ≠ 판별 기록값 $AK_ROW(MON_CFG_SHA '$MON_VER/$cm') — 설정이 바뀌었다: diff를 검토하고 ⑭ ⓑ–ⓔ 기록과 함께 같은 PR에서 행을 고친다(platform/monitoring/README.md · ⑭ ⓐ)"
      continue
    fi
    MON_NCFGSHA=$((MON_NCFGSHA + 1))
  done
}
mon_c17_14_comp() { # ⓑ — <ConfigMap 이름>(mon_c17_14_prep 뒤): 컴포넌트 자리 블록(부모가 뿌리 · declare) + 라벨을 가진 블록의 경로 = MON_CFG_COMPONENTS · 이름 ∈ MON_CFG_KINDS
  local cm=$1 i p k kinds x
  local -a got=()
  mon_trows "$MON_CFG_KINDS" "$cm"; kinds=''
  for x in "${MON_TROWS[@]}"; do kinds+=",$x"; done
  kinds+=','
  for ((i = 1; i <= MON_NB; i++)); do
    [[ -n ${MON_BN[$i]:-} ]] || continue
    p=${MON_BP[$i]}
    if [[ $p == 0 || ${MON_BN[$p]:-} == declare || -n ${MON_BL[$i]} ]]; then
      got+=("${MON_XP[$i]}"); k=${MON_BN[$i]}
      if [[ $kinds != *",$k,"* ]]; then fail "17.14 MON-cfg" "$MON_S: 컴포넌트 종류 '$k'(줄 ${MON_BR[$i]} · ${MON_XP[$i]}) — 허용 이름 밖(MON_CFG_KINDS — remotecfg · discovery.http · remote.http · import.* · foreach 등 0 · ⑭ ⓑ)"; fi
    fi
  done
  MON_NCOMP=$((MON_NCOMP + ${#got[@]}))
  AK_A=("${got[@]}"); mon_trows "$MON_CFG_COMPONENTS" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 컴포넌트 ≠ 기록(MON_CFG_COMPONENTS — 경로 · 이름 · 라벨) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑭ ⓑ)"; fi
}
mon_c17_14_rules() { # ⓓ — <ConfigMap 이름>(mon_c17_14_prep 뒤): 대상 재작성 rule = MON_CFG_RULES · 토큰 대상 출처 = MON_CFG_TOKEN_SRC · 토큰 스크레이프 속성 경로 = MON_CFG_TOKEN_ATTRS ·
  #   비지 않은 bearer_token_file은 MON_CFG_TOKEN_CHAIN의 스크레이프에만 · 속성 MON_CFG_FORBID_TRANSPORT 0
  local cm=$1 i blk nm val nr cid p x
  local -a got=() src=()
  local -A chain=() tnames=()
  for ((i = 1; i <= MON_NB; i++)); do
    [[ ${MON_BN[$i]:-} == rule ]] || continue
    if [[ ${MON_RCLS[$i]:-00} == 1? ]]; then got+=("${MON_RCAN[$i]}"); fi
  done
  MON_NRULE=$((MON_NRULE + ${#got[@]}))
  AK_A=("${got[@]}"); mon_trows "$MON_CFG_RULES" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 대상 재작성 rule ≠ 기록(MON_CFG_RULES — __address__ · __scheme__ · __metrics_path__ · __param_* · __scrape_* · labelmap · 글자 그대로가 아닌 target_label · action) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑭ ⓓ)"; fi
  mon_trows "$MON_CFG_TOKEN_CHAIN" "$cm"
  for x in "${MON_TROWS[@]}"; do chain["k:$x"]=1; done
  for ((i = 0; i < ${#MON_AR[@]}; i++)); do
    blk=${MON_ABLK[$i]}; nm=${MON_ANM[$i]}; val=${MON_AVAL[$i]}; nr=${MON_ANR[$i]}
    cid=${MON_ACID[$i]}; p=${MON_XP[$cid]:-}
    if [[ " $MON_CFG_FORBID_TRANSPORT " == *" $nm "* ]]; then fail "17.14 MON-cfg" "$MON_S: 전송 속성 $nm(줄 $nr · ${MON_XP[$blk]:-?} › $nm) — 0이어야 한다(대상 · 전송 경로를 바꾼다 · ⑭ ⓓ)"; fi
    if [[ $nm == bearer_token_file && $val != '""' ]] && [[ ${MON_BN[$cid]:-} != prometheus.scrape || -z ${chain["k:$p"]:-} || -n ${MON_AREL[$i]%bearer_token_file} ]]; then
      fail "17.14 MON-cfg" "$MON_S: 토큰 스크레이프 자리(줄 $nr · ${MON_XP[$blk]:-?}) — 비지 않은 bearer_token_file은 MON_CFG_TOKEN_CHAIN의 kubelet 계열 셋 스크레이프 직속에만(⑭ ⓓ)"
    fi
    [[ -n $p && -n ${chain["k:$p"]:-} && ${MON_AINR[$i]} == 0 ]] || continue
    if [[ ${MON_BN[$cid]} == prometheus.scrape ]]; then
      tnames[$cid]+="${MON_AREL[$i]} "
      if [[ ${MON_AREL[$i]} == targets ]]; then src+=("$p>targets=$val"); fi
    else
      src+=("$p>${MON_AREL[$i]}=$val")
    fi
  done
  MON_NTOK=$((MON_NTOK + ${#src[@]}))
  AK_A=("${src[@]}"); mon_trows "$MON_CFG_TOKEN_SRC" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 토큰 대상 출처 ≠ 기록(MON_CFG_TOKEN_SRC — kubelet 계열 셋의 targets · 그 위 discovery 연쇄의 rule 밖 속성) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](SA 토큰을 싣는 스크레이프의 목적지 · ⑭ ⓓ)"; fi
  for x in $(printf '%s\n' "${!tnames[@]}" | sort -n); do
    read -r -a AK_A <<< "${tnames[$x]}"; read -r -a AK_E <<< "$MON_CFG_TOKEN_ATTRS"
    if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 토큰 스크레이프 속성(${MON_XP[$x]}) ≠ 기록(MON_CFG_TOKEN_ATTRS — rule 밖 속성 경로) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](proxy_url · params · metrics_path 등 0 · ⑭ ⓓ)"; fi
  done
}
mon_c17_14_files() { # ⓔ — <ConfigMap 이름>(mon_c17_14_prep 뒤): 파일 읽기 종류(MON_CFG_FILE_KINDS_RE — 어느 깊이든)의 컴포넌트와 그 모든 속성 = MON_CFG_FILES · 경로 rule =
  #   MON_CFG_PATH_RULES · 속성 값의 글자 __path는 rule의 target_label 밖 0
  local cm=$1 i b p blk nm val nr
  local -a got=() pr=()
  for ((i = 1; i <= MON_NB; i++)); do
    [[ -n ${MON_BN[$i]:-} ]] || continue
    if [[ ${MON_BN[$i]} =~ $MON_CFG_FILE_KINDS_RE ]]; then got+=("${MON_XP[$i]}"); fi
    if [[ ${MON_BN[$i]} == rule && ${MON_RCLS[$i]:-00} == ?1 ]]; then pr+=("${MON_RCAN[$i]}"); fi
  done
  for ((i = 0; i < ${#MON_AR[@]}; i++)); do
    blk=${MON_ABLK[$i]}; nm=${MON_ANM[$i]}; val=${MON_AVAL[$i]}; nr=${MON_ANR[$i]}
    b=$blk; p=''
    while [[ $b != 0 && -n ${MON_BN[$b]:-} ]]; do
      if [[ ${MON_BN[$b]} =~ $MON_CFG_FILE_KINDS_RE ]]; then got+=("${MON_XP[$b]}>${p:+$p>}$nm=$val"); break; fi
      p="${MON_BN[$b]}${p:+>$p}"; b=${MON_BP[$b]}
    done
    if [[ $val == *__path* ]] && [[ $nm != target_label || ${MON_BN[$blk]:-} != rule ]]; then
      fail "17.14 MON-cfg" "$MON_S: 글자 __path(줄 $nr · ${MON_XP[$blk]:-?} › $nm) — 경로 rule의 target_label 밖 0(객체 리터럴 키 \"__path__\" 포함 · ⑭ ⓔ)"
    fi
  done
  MON_NFILE=$((MON_NFILE + ${#got[@]})); MON_NPRULE=$((MON_NPRULE + ${#pr[@]}))
  AK_A=("${got[@]}"); mon_trows "$MON_CFG_FILES" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 파일 읽기 컴포넌트 ≠ 기록(MON_CFG_FILES — 종류 MON_CFG_FILE_KINDS_RE · 그 모든 속성) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑭ ⓔ)"; fi
  AK_A=("${pr[@]}"); mon_trows "$MON_CFG_PATH_RULES" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 경로 rule ≠ 기록(MON_CFG_PATH_RULES — __path__ · __path_exclude__ · labelmap · 글자 그대로가 아닌 target_label · action) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑭ ⓔ)"; fi
}
mon_c17_14_sapath() { # ⓔ — <ConfigMap 이름>(mon_c17_14_prep 뒤): SA 토큰 경로(MON_AWK_SAPATH — 해독 · 이어 붙임 · 정규화 · 글롭)는 kubelet 계열 셋의 두 자리(③) 밖 0
  local cm=$1 i blk nm val nr par inp='' out t why x
  local -A trio=()
  for x in $MON_BTF_SCRAPES; do trio["k:\"$x\""]=1; done
  for ((i = 0; i < ${#MON_AR[@]}; i++)); do
    blk=${MON_ABLK[$i]}; nm=${MON_ANM[$i]}; val=${MON_AVAL[$i]}
    par=${MON_BP[$blk]:-0}
    if [[ $nm == bearer_token_file && ${MON_BN[$blk]:-} == prometheus.scrape && -n ${trio["k:${MON_BL[$blk]:-}"]:-} && $val == "$MON_KUBELET_TOKEN" ]]; then continue; fi
    if [[ $nm == ca_file && ${MON_BN[$blk]:-} == tls_config && ${MON_BN[$par]:-} == prometheus.scrape && -n ${trio["k:${MON_BL[$par]:-}"]:-} && $val == "$MON_KUBELET_CA" ]]; then continue; fi
    inp+="a$i$YQ_SEP$val"$'\n'
  done
  for ((i = 1; i <= MON_NB; i++)); do
    if [[ -n ${MON_BL[$i]:-} ]]; then inp+="b$i$YQ_SEP${MON_BL[$i]}"$'\n'; fi
  done
  if ! out=$(printf '%s' "$inp" | awk -v us="$YQ_SEP" -v paths="$MON_SA_TOKEN_PATHS" "$MON_AWK_SAPATH" 2>/dev/null); then
    fail "17.14 MON-cfg" "$MON_S: SA 토큰 경로 판정 실패(awk — fail-closed · ⑭ ⓔ)"; return 0
  fi
  while IFS=$YQ_SEP read -r t why; do
    [[ -n $t ]] || continue
    if [[ $t == a* ]]; then
      x=${t#a}; blk=${MON_ABLK[$x]}; nm=${MON_ANM[$x]}; nr=${MON_ANR[$x]}
      fail "17.14 MON-cfg" "$MON_S: SA 토큰 경로(줄 $nr · ${MON_XP[$blk]:-?} › $nm · $why — 해독 · 이어 붙임 · 정규화 · 글롭) — kubelet 계열 셋의 bearer_token_file · ca_file 밖 0(⑭ ⓔ)"
    else
      x=${t#b}
      fail "17.14 MON-cfg" "$MON_S: SA 토큰 경로(줄 ${MON_BR[$x]:-?} · 블록 라벨 ${MON_XP[$x]:-?} · $why — 해독 · 글롭) — 0이어야 한다(⑭ ⓔ)"
    fi
  done <<< "$out"
}
MON_NKTLS=0; MON_NRESDET=0
mon_c17_14_ktls() { # ⓓ (r3 · 재리뷰 rr2 R2-2) — <ConfigMap 이름>(mon_c17_14_prep 뒤): MON_CFG_TOKEN_CHAIN의 prometheus.scrape(kubelet 계열 셋)의 rule 밖 속성 가운데
  #   scheme · tls_config 아래 속성의 값 = MON_CFG_TOKEN_TLS(다중 집합 정확히 — scheme "http" · server_name · insecure_skip_verify 변경 · 삭제가 FAIL)
  local cm=$1 i cid p x
  local -a got=()
  local -A chain=()
  mon_trows "$MON_CFG_TOKEN_CHAIN" "$cm"
  for x in "${MON_TROWS[@]}"; do chain["k:$x"]=1; done
  for ((i = 0; i < ${#MON_AR[@]}; i++)); do
    cid=${MON_ACID[$i]}; p=${MON_XP[$cid]:-}
    [[ -n $p && -n ${chain["k:$p"]:-} && ${MON_BN[$cid]:-} == prometheus.scrape && ${MON_AINR[$i]} == 0 ]] || continue
    if [[ ${MON_AREL[$i]} == scheme || ${MON_AREL[$i]} == "tls_config>"* ]]; then got+=("$p>${MON_AREL[$i]}=${MON_AVAL[$i]}"); fi
  done
  MON_NKTLS=$((MON_NKTLS + ${#got[@]}))
  AK_A=("${got[@]}"); mon_trows "$MON_CFG_TOKEN_TLS" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 토큰 전송 보안 ≠ 기록(MON_CFG_TOKEN_TLS — kubelet 계열 셋의 scheme · tls_config 값 · SA 토큰을 싣는 요청) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑭ ⓓ r3)"; fi
}
mon_c17_14_resdet() { # ⓓ (r3 · 재리뷰 rr2 R2-1) — <ConfigMap 이름>(mon_c17_14_prep 뒤): MON_CFG_RESDET_KINDS_RE 종류(어느 깊이든)의 컴포넌트 내용 전부 = MON_CFG_RESDET —
  #   컴포넌트 자리 · 그 아래 블록 경로(<컴포넌트 경로>><블록>>…) · 속성(<컴포넌트 경로>><블록 경로>><속성>=<값>). 디텍터는 자격(SA 토큰 파일 · 자기 토큰)을 설정 글자 없이
  #   읽어 보내므로(openshift · consul의 address) ⓔ 경로 판정이 보지 못한다 — 값 고정이 지킨다
  local cm=$1 i b rel
  local -a got=()
  for ((i = 1; i <= MON_NB; i++)); do
    [[ -n ${MON_BN[$i]:-} ]] || continue
    b=$i; rel=''
    while [[ $b != 0 && -n ${MON_BN[$b]:-} ]]; do
      if [[ ${MON_BN[$b]} =~ $MON_CFG_RESDET_KINDS_RE ]]; then got+=("${MON_XP[$b]}${rel:+>$rel}"); break; fi
      rel="${MON_BN[$b]}${rel:+>$rel}"; b=${MON_BP[$b]}
    done
  done
  for ((i = 0; i < ${#MON_AR[@]}; i++)); do
    b=${MON_ABLK[$i]}; rel=${MON_ANM[$i]}
    while [[ $b != 0 && -n ${MON_BN[$b]:-} ]]; do
      if [[ ${MON_BN[$b]} =~ $MON_CFG_RESDET_KINDS_RE ]]; then got+=("${MON_XP[$b]}>$rel=${MON_AVAL[$i]}"); break; fi
      rel="${MON_BN[$b]}>$rel"; b=${MON_BP[$b]}
    done
  done
  MON_NRESDET=$((MON_NRESDET + ${#got[@]}))
  AK_A=("${got[@]}"); mon_trows "$MON_CFG_RESDET" "$cm"; AK_E=("${MON_TROWS[@]}")
  if ! ak_cmp; then fail "17.14 MON-cfg" "$MON_S: 디텍터 컴포넌트 ≠ 기록(MON_CFG_RESDET — otelcol.processor.resourcedetection 내용 전부: detectors 값 · 하위 블록 경로 · 속성과 값 · 디텍터 openshift · consul은 address로 SA 토큰 · 자기 토큰을 보낸다) — 더 있음 [$AK_EXTRA] · 빠짐 [$AK_MISS](⑭ ⓓ r3)"; fi
}
mon_c17_14() { # ⓑ ⓓ ⓔ — 설정마다(ⓐ = mon_c17_14_sha · ⓒ = 스캐너 · mon_c17_2_cfg)
  local cm
  MON_NCOMP=0; MON_NRULE=0; MON_NTOK=0; MON_NFILE=0; MON_NPRULE=0; MON_NKTLS=0; MON_NRESDET=0
  for cm in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    mon_cmsubj "$cm"; mon_c17_14_prep "$cm"
    mon_c17_14_comp "$cm"
    mon_c17_14_rules "$cm"
    mon_c17_14_ktls "$cm"
    mon_c17_14_resdet "$cm"
    mon_c17_14_files "$cm"
    mon_c17_14_sapath "$cm"
  done
}

# ② 뒤쪽 · ⑬ — 저장소의 모든 렌더(부분 트리 포함 · 대상 없음에서도 돈다) → MON_XTXT(PASS 줄 조각)
mon_repo() {
  local i sp lbl out ns n tgt sk sn cp df cnt sig why x key t ap kind nm subs s nown=0 nes=0 nscope=0
  local -a sigs=()
  local -A dirs=()
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[$i]} == rendered ]] || continue
    sp=${SRC_PATH[$i]}; lbl=${SRC_LABEL[$i]}
    # ② 뒤쪽 — 실효 target 이름이 MON_SECRET인 ExternalSecret
    if [[ ${SRC_CONTENT[$i]} == *"$MON_SECRET"* ]]; then
      if ! out=$(src_extract "$i" "$YQ_MON_ES" 2>/dev/null); then fail "17.2 MON-dest" "$lbl: yq 추출 실패(ExternalSecret) — fail-closed(②)"; out=''; fi
      while IFS=$YQ_SEP read -r ns n tgt sk sn cp df cnt sig; do
        [[ -n $ns && $tgt == "$MON_SECRET" ]] || continue
        s="$lbl ExternalSecret/$ns/$n"
        if [[ " $MON_ES_DIRS " != *" $sp "* ]]; then fail "17.2 MON-dest" "$s: 위치 — target $MON_SECRET인 ExternalSecret은 {${MON_ES_DIRS// /, }} 렌더에만(secrets/monitoring 단일 소유 · ②)"; continue; fi
        nes=$((nes + 1)); dirs[$sp]=1
        if [[ $sp == "$MON_ES_OWNER_DIR" ]]; then nown=$((nown + 1)); fi
        why=''
        [[ $ns == "$MON_NS" && $n == "$MON_SECRET" ]] || why+=" · 이름 $ns/$n ≠ $MON_NS/$MON_SECRET"
        [[ $sk == ClusterSecretStore && $sn == "$MON_ES_STORE" ]] || why+=" · store $sk/$sn ≠ ClusterSecretStore/$MON_ES_STORE"
        [[ $cp == Owner ]] || why+=" · creationPolicy $cp ≠ Owner"
        [[ $df == false ]] || why+=" · dataFrom 있음"
        sigs=(); IFS='|' read -r -a sigs <<< "$sig"
        AK_A=("${sigs[@]}"); AK_E=()
        for x in $MON_SECRET_KEYS; do AK_E+=("remoteRef,secretKey;key,property;$x;$MON_KV_KEY;$x"); done
        if [[ $cnt != 7 ]] || ! ak_cmp; then why+=" · data ${cnt/#-1/목록 아님}개 ≠ 키 7(<항목 키>;<remoteRef 키>;<secretKey>;<key>;<property> — 더 있음 [${AK_EXTRA:-}] · 빠짐 [${AK_MISS:-}])"; fi
        if [[ -n $why ]]; then fail "17.2 MON-dest" "$s: ES 꼴 —${why#' ·'}(data-model §8 · ②)"; fi
      done <<< "$out"
    fi
    # ⑬ — Alloy CR · CRD · 정적 RBAC 이름 · Alloy SA 주체 바인딩은 platform/monitoring 렌더에만
    [[ $sp != "$MON_DIR" ]] || continue
    [[ ${SRC_CONTENT[$i]} == *k8s-monitoring-alloy* || ${SRC_CONTENT[$i]} == *"$MON_ALLOY_GROUP"* ]] || continue
    nscope=$((nscope + 1))
    if ! out=$(src_extract "$i" "$YQ_MON_SCOPE" 2>/dev/null); then fail "17.13 MON-scope" "$lbl: yq 추출 실패 — fail-closed(⑬)"; continue; fi
    while IFS=$YQ_SEP read -r ap kind ns nm subs; do
      [[ -n $kind ]] || continue
      if [[ $ns == - ]]; then s="$lbl $kind/$nm"; else s="$lbl $kind/$ns/$nm"; fi
      key=''
      if [[ $kind == Alloy && $ap == "$MON_ALLOY_GROUP"/* ]]; then key="Alloy CR"
      elif [[ $kind == CustomResourceDefinition && $nm == "$MON_CRD" ]]; then key="CRD $MON_CRD"
      elif [[ " $MON_SCOPE_RBAC " == *" $kind/$nm "* ]]; then key="$kind $nm"
      fi
      if [[ -n $key ]]; then fail "17.13 MON-scope" "$s: $key — $MON_DIR 렌더에만(⑬)"; continue; fi
      if [[ $kind == RoleBinding || $kind == ClusterRoleBinding ]]; then
        for x in $MON_SCOPE_SAS; do
          if [[ ",$subs," == *",ServiceAccount:$MON_NS/$x,"* ]]; then fail "17.13 MON-scope" "$s: 주체 ServiceAccount $MON_NS/$x — 두 Alloy SA · operator SA를 주체로 가진 바인딩은 $MON_DIR 렌더의 셋뿐(⑬)"; fi
        done
      fi
    done <<< "$out"
  done
  if [[ $ROOT == "$REPO_ROOT" && $nown != 1 ]]; then
    fail "17.2 MON-dest" "$MON_ES_OWNER_DIR (rendered) ExternalSecret/$MON_NS/$MON_SECRET: 없음 — 저장소 루트에서는 배달자 렌더에 정확히 하나(${nown}개 · secrets/monitoring · G-PR1 · ②)"
  elif [[ $nown -gt 1 ]]; then
    fail "17.2 MON-dest" "$MON_ES_OWNER_DIR (rendered) ExternalSecret/$MON_NS/$MON_SECRET: ${nown}개 — 정확히 하나(②)"
  fi
  if [[ $nes == 0 ]]; then x='대상 없음 — 부분 트리'; else x="렌더 $(printf '%s\n' "${!dirs[@]}" | LC_ALL=C sort | paste -sd' ' - | sed 's/ / · /g')"; fi
  MON_XTXT="ExternalSecret $MON_SECRET ${nes}($x) · ⑬ 렌더 ${nscope}개 — $MON_DIR 밖 0"
}

# 17.0 MON-render + 17.1–17.12 → MON_ST(ok · none-dir · none-cr · fail · skip) · MON_PTXT(ok일 때 PASS 줄 본문)
mon_main() {
  local kfile idx=-1 i d n name na=0 bad=0 cm
  local -A ac=()
  MON_ST=fail; MON_L="$MON_DIR (rendered)"; MON_TGZ_TXT=''; MON_CHART_VER=''; MON_VER=''; MON_IDX=-1; MON_DI=(); MON_DOC=(); MON_KFILE=''; MON_RK=''; MON_HASVAL=0
  MON_VTXT=''; MON_NBIND=0
  if ! kfile=$(kust_file_in "$ROOT/$MON_DIR"); then
    if [[ $ROOT == "$REPO_ROOT" ]]; then fail "17.0 MON-render" "$MON_DIR/kustomization.yaml 없음 — 저장소 루트에 platform/monitoring 컴포넌트가 없다(fail-closed · ⓪)"
    else MON_ST=none-dir; fi
    return 0
  fi
  MON_KFILE=$kfile; MON_RK=$(rel "$kfile")
  # ⓪ 차트 캐시 — 커밋된 charts/ 캐시는 tgz 대조를 비켜 간다(chart_cache_ok — 16.0과 같은 판정 · helm 도구 판정보다 먼저)
  if ! chart_cache_ok "$MON_DIR"; then fail "17.0 MON-render" "$MON_DIR/charts: $CHART_CACHE_WHY"; return 0; fi
  if grep -Eq '^[[:space:]]*helmCharts:' "$kfile" && ! need_tool "17 MON" helm; then MON_ST=skip; return 0; fi
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == "$MON_DIR" ]]; then idx=$i; fi
  done
  if [[ $idx -lt 0 ]]; then
    fail "17.0 MON-render" "$MON_DIR 렌더 결과 없음 — kustomize build가 실패했거나 건너뛰었다(검사 1의 KUST 줄 — 차트 가드 · schema · 12.1 차트 출처 판정 포함). 판정할 대상이 없으므로 fail-closed(⓪)"
    return 0
  fi
  MON_IDX=$idx; MON_L=${SRC_LABEL[$idx]}
  if ! ak_load "$idx" || ! ak_objects; then fail "17.0 MON-render" "$MON_L: yq 추출 실패(노드 행 · kind · apiVersion · metadata.name을 판독할 수 없는 문서 — fail-closed · ⓪)"; return 0; fi
  mon_chart_tgz "$kfile"
  for ((d = 0; d < AK_NDOC; d++)); do
    if [[ -z ${MON_DOC["${AK_DKIND[$d]}/${AK_DNAME[$d]}"]:-} ]]; then MON_DOC["${AK_DKIND[$d]}/${AK_DNAME[$d]}"]=$d; fi
    [[ ${AK_DKIND[$d]} == Alloy && ${AK_DAPI[$d]} == "$MON_ALLOY_GROUP"/* ]] || continue
    na=$((na + 1)); name=${AK_DNAME[$d]}
    ac["k:$name"]=$(( ${ac["k:$name"]:-0} + 1 ))
    if [[ $name == "$MON_ALLOY_METRICS" || $name == "$MON_ALLOY_LOGS" ]]; then MON_DI[$name]=$d; fi
  done
  if [[ $na == 0 ]]; then
    if [[ $ROOT == "$REPO_ROOT" ]]; then fail "17.0 MON-render" "$MON_L: Alloy CR 0개 — 저장소 루트에서는 $MON_ALLOY_METRICS · $MON_ALLOY_LOGS가 있어야 한다(fail-closed · ⓪)"
    else MON_ST=none-cr; fi
    return 0
  fi
  for name in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    n=${ac["k:$name"]:-0}
    if [[ $n == 0 ]]; then fail "17.0 MON-render" "$MON_L: Alloy $name 없음 — 판정할 대상이 없다(fail-closed · ⓪)"; bad=1
    elif [[ $n -gt 1 ]]; then fail "17.0 MON-render" "$MON_L: Alloy $name ${n}개 — 둘 이상(정확히 하나 — 이름으로 센다: 다른 ns의 같은 이름 포함 · ⓪)"; bad=1
    fi
  done
  [[ $bad == 0 ]] || return 0
  mon_version || return 0
  mon_c17_14_sha   # ⑭ ⓐ (r2) — 설정 판독과 따로(판독 실패에서도 돈다)
  if ! mon_crfacts; then fail "17.0 MON-render" "$MON_L: yq 추출 실패(Alloy CR spec — YQ_MON_CR · fail-closed · ⓪)"; return 0; fi
  for cm in "$MON_ALLOY_METRICS" "$MON_ALLOY_LOGS"; do
    if ! mon_scan "$cm"; then mon_cmsubj "$cm"; fail "17.0 MON-render" "$MON_S: Alloy 설정 판독 실패(${MON_SCANERR[$cm]} — ② ③ ⑪을 판정할 수 없다 · fail-closed · ⓪)"; bad=1; fi
  done
  [[ $bad == 0 ]] || return 0
  mon_values
  mon_c17_1; mon_c17_2; mon_c17_3; mon_c17_4; mon_c17_5; mon_c17_6; mon_c17_7; mon_c17_8; mon_c17_9; mon_c17_10; mon_c17_11; mon_c17_12
  mon_c17_14   # ⑭ ⓑ ⓓ ⓔ (r2)
  if [[ $MON_HASVAL == 1 ]]; then MON_VTXT="values 대조(목적지 3 = Secret $MON_SECRET · bearerToken false · ns ${MON_AA_NS} · operator 자기 ns · ClusterRole 0 · operator 차트 RBAC 끔 · preset · 훅 끔 · appObs $MON_APPOBS_DESTS · OTLP 지표 끔)"; fi
  MON_PTXT="Alloy CR 2(alloy-metrics statefulset · alloy-logs daemonset) · 차트 판 $MON_VER(release-info) · $MON_TGZ_TXT · $MON_VTXT · image digest = 기록값(컨테이너 $MON_NIMG · CR alloy · config-reloader) · Secret 0 · ConfigMap data 키 정확 · remote.kubernetes.secret $MON_NRKS = $MON_SECRET/$MON_NS · 내보내기 · 목적지 주소 · headers · 자격 참조 = 기록 · bearer_token_file = {${MON_BTF_SCRAPES// /, }} · SA 토큰 경로 kubelet 계열만 · 플랫폼 honor_labels · ClusterRole {${MON_CLUSTERROLES// /, }} · 역할 규칙 = 기록(금지 동사 · 리소스 0) · 바인딩 $MON_NBIND = 기록 · 파드 SA 고정 · WATCH_NAMESPACE $MON_NS · 호스트 = $MON_NE(hostPath 4 읽기 전용) · 강화(seccomp RuntimeDefault) · 배치 · OTLP ${MON_PORTS_METRICS} · Service 3 정확 · 훅 0 · CRD $MON_CRD(삭제 보호) · 기능 5 · OTLP 출력 traces만 · 객체 $MON_NOBJ 정확(ns $MON_NS) · CR spec = 판별 기록값($MON_VER 둘) · 설정 sha256 = 판별 기록값($MON_VER ${MON_NCFGSHA}) · 컴포넌트 $MON_NCOMP = 기록(이름 허용 목록) · 주소 속성 · 자격 참조 = 모든 컴포넌트(점 옆 공백 0) · 대상 재작성 rule $MON_NRULE · 토큰 대상 출처 $MON_NTOK · 파일 읽기 $MON_NFILE · 경로 rule $MON_NPRULE = 기록 · 전송 속성 0 · SA 토큰 경로(해독 · 글롭) kubelet 계열만 · 토큰 전송 보안 $MON_NKTLS = 기록 · 디텍터 컴포넌트 $MON_NRESDET = 기록 · 주소 속성 이름 꼴(url · endpoint · address · addr · host · server)"
  MON_ST=ok
}

check_17_monitoring() {
  header 17 "Grafana Cloud 수집기 렌더(T098 · 계약 §validate.yml 4 「(T098) platform/monitoring 렌더」) — 17.0 렌더 · 차트 tgz · 판 · 17.1 image · 17.2 자격 · 목적지 · 17.3 토큰 · 17.4 권한 · 17.5 호스트 · 17.6 강화 · 17.7 배치 · 17.8 포트 · 17.9 훅 · 17.10 CRD · 17.11 기능 · 17.12 객체 · 17.13 범위(저장소 렌더 전체) · 17.14 설정 겹 방어(r2)"
  need_tool "17 MON" yq || return 0
  need_tool "17 MON" kustomize || return 0
  local f0=$N_FAIL
  MON_PTXT=''; MON_XTXT=''
  mon_main
  mon_repo
  case $MON_ST in
    ok) finish_group "17 MON" "$MON_L: $MON_PTXT · $MON_XTXT" "$f0" ;;
    none-dir) finish_group "17 MON" "$MON_DIR 없음 — 부분 트리(픽스처)라 대상 없음 · $MON_XTXT" "$f0" ;;
    none-cr) finish_group "17 MON" "$MON_L: Alloy CR 0개 — 부분 트리(픽스처)라 대상 없음 · $MON_XTXT" "$f0" ;;
  esac
}
# -----------------------------------------------------------------------------
# 검사 16 FGA — 로컬 렌더는 검사 15의 타입 보존 노드 표를 재사용한다.
# 교차 렌더 검사(⑬–⑮)는 로컬 Deployment가 없는 부분 트리에서도 실행한다.
# -----------------------------------------------------------------------------
FGA_CHECK_NAMES=(render svc rbac psa secret image env nodesel annot hook objects resources volumes kv np xref)
fga_fail() { # 번호 · 출처와 객체 · 진단(비밀 값이나 노드 주소는 출력하지 않는다)
  fail "16.$1 FGA-${FGA_CHECK_NAMES[$1]}" "$2: $3"
}
fga_subj() { # 문서 번호 → 렌더 출처와 kind/ns/name. namespace 생략은 '-'다.
  AK_S="$AK_L ${AK_DKIND[$1]}/${AK_DNS[$1]:--}/${AK_DNAME[$1]}"
}
fga_keys() { # 쉼표로 구분한 정확 키 집합 · 문서 · 경로
  local expected=$1
  shift
  local -a AK_KS=() AK_A=() AK_E=()
  ak_get "$@" && [[ $AK_K == map ]] || return 1
  IFS=, read -r -a AK_E <<< "$expected"
  ak_keys "$@"; ak_kplain
  ak_cmp
}
fga_value() { # JSON 스칼라(문자열/수/불리언 구별) · 문서 · 경로
  local expected=$1 tag
  shift
  case $expected in
    '"'* ) tag='!!str' ;;
    true|false) tag='!!bool' ;;
    *) tag='!!int' ;;
  esac
  ak_get "$@" && [[ $AK_K == scalar && $AK_G == "$tag" && $AK_V == "$expected" ]]
}

# 16.0 FGA-render — OpenFGA 차트 index와 tgz. 운영 경로와 함수 하네스가 같은 다운로드,
# 상대 URL 풀이, 형식 · 크기 · 해시 판정을 쓴다(설계 C-18 · D5-1 · D5-3).
FGA_TMP_DIR=''
fga_pin_valid() { # <chart|image> <기록값> — chart는 hex만, image는 sha256:까지
  local LC_ALL=C
  case $1 in
    chart) [[ $2 =~ ^[0-9a-f]{64}$ ]] ;;
    image) [[ $2 =~ ^sha256:[0-9a-f]{64}$ ]] ;;
    *) return 1 ;;
  esac
}
fga_tmp_cleanup() {
  if [[ -n ${FGA_TMP_DIR:-} && -d $FGA_TMP_DIR && $FGA_TMP_DIR == */validate-fga-chart.* ]]; then
    rm -f -- "$FGA_TMP_DIR/index.yaml" "$FGA_TMP_DIR/chart.tgz"
    rmdir -- "$FGA_TMP_DIR"
  fi
  FGA_TMP_DIR=''
}
fga_chart_tgz() { # <kustomization 절대 경로> → FGA_CHART_TXT(PASS 줄 조각) · FGA_CHART_VER(그 판 — 16.5가 라벨과 대조한다)
  local kfile=$1 rk rows n repo ver subj want iurl url disp line nu b64 rc sz got org
  local -a sha=()
  rk=$(rel "$kfile"); FGA_CHART_VER=''; FGA_CHART_TXT=''
  # shellcheck disable=SC2016
  if ! rows=$(yq -N 'explode(.) | ((.helmCharts | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.name // "") | tostring) == strenv(FGA_CHART_NAME)) | [ ((.repo // "") | tostring), ((.version // "") | tostring) ] | join(strenv(YQ_SEP))' "$kfile" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    fail "16.0 FGA-render" "$rk: yq 추출 실패(helmCharts) — 차트 tgz를 대조할 수 없다(fail-closed · ⓪)"
    return 0
  fi
  if [[ -z $rows ]]; then FGA_CHART_TXT="chart tgz 대조 0(helmCharts '$FGA_CHART_NAME' 없음 — 렌더 사본)"; return 0; fi
  n=$(printf '%s\n' "$rows" | wc -l | tr -d '[:space:]')
  if [[ $n != 1 ]]; then fail "16.0 FGA-render" "$rk helmCharts '$FGA_CHART_NAME': 항목 ${n}개 — 정확히 하나(판을 정할 수 없다 · fail-closed · ⓪)"; return 0; fi
  repo=${rows%%"$YQ_SEP"*}; ver=${rows#*"$YQ_SEP"}
  subj="$rk helmCharts '$FGA_CHART_NAME' ${ver:-(version 없음)}"
  if [[ -z $ver || $ver == *"$YQ_SEP"* ]]; then fail "16.0 FGA-render" "$subj: version을 읽지 못했다 — 판을 정할 수 없다(fail-closed · 12.2와 같은 결함 · ⓪)"; return 0; fi
  FGA_CHART_VER=$ver
  if ! ak_row "$FGA_CHART_PINS" "$ver"; then
    fail "16.0 FGA-render" "$subj: 차트 tgz 기록값 없음 — tests/validate.sh FGA_CHART_PINS에 판 '$ver' 행이 정확히 하나 있어야 한다(판 올림 PR이 같은 대입 문자열 안에 한 줄 더한다 · ⓪)"
    return 0
  fi
  want=$AK_ROW
  if ! fga_pin_valid chart "$want"; then fail "16.0 FGA-render" "$subj: FGA_CHART_PINS '$ver' 행의 값이 64자리 소문자 hex가 아니다(fail-closed · ⓪)"; return 0; fi
  if [[ $repo != https://* ]]; then fail "16.0 FGA-render" "$subj: tgz 받기 실패 — repo '$repo'가 https://로 시작하지 않는다(받지 않는다 · ⓪)"; return 0; fi
  if [[ -z ${TOOL_OK[curl]:-} ]]; then detect_tool curl; fi
  if ! need_tool "16.0 FGA-render" curl; then fail '16.0 FGA-render' "$subj: curl 없음 — 차트 tgz를 대조할 수 없다(⓪)"; return 0; fi
  if command -v sha256sum >/dev/null 2>&1; then sha=(sha256sum); elif command -v shasum >/dev/null 2>&1; then sha=(shasum -a 256)
  else fail "16.0 FGA-render" "$subj: sha256 도구 없음(sha256sum · shasum) — 차트 tgz를 대조할 수 없다(fail-closed · ⓪)"; return 0; fi
  fga_tmp_cleanup
  if ! FGA_TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/validate-fga-chart.XXXXXX" 2>/dev/null) || [[ ! -d $FGA_TMP_DIR ]]; then
    FGA_TMP_DIR=''
    fail "16.0 FGA-render" "$subj: tgz 받기 실패 — 임시 디렉터리를 만들 수 없다(${TMPDIR:-/tmp}/validate-fga-chart.XXXXXX · ⓪)"
    return 0
  fi
  trap 'fga_tmp_cleanup; crd_schema_cleanup' EXIT
  iurl="${repo%/}/index.yaml"
  rc=0
  curl -q -fsSL --proto =https --proto-redir =https --max-time "$FGA_CURL_MAX_TIME" --max-filesize "$FGA_INDEX_MAX_BYTES" -o "$FGA_TMP_DIR/index.yaml" "$iurl" >/dev/null 2>&1 || rc=$?
  if [[ $rc != 0 ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — index.yaml $iurl(curl 종료 코드 $rc · ⓪)"; return 0; fi
  sz=$(wc -c < "$FGA_TMP_DIR/index.yaml" | tr -d '[:space:]')
  if [[ ! $sz =~ ^[0-9]+$ || $sz -gt $FGA_INDEX_MAX_BYTES ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — index.yaml ${sz}바이트 > 상한 $FGA_INDEX_MAX_BYTES(⓪)"; return 0; fi
  # urls[0]을 base64로 받아 끝 줄바꿈 · NUL도 보존해 제어 문자로 거부한다(15.0과 같은 규칙).
  # shellcheck disable=SC2016
  if ! line=$(FGA_V_WANT=$ver yq -N '((.entries | select(kind == "map") | .[strenv(FGA_CHART_NAME)] | select(kind == "seq")) // []) | .[] | select(kind == "map") | select(((.version // "") | tostring) == strenv(FGA_V_WANT)) | [ ((((.urls | select(kind == "seq")) // []) | length) | tostring), ((((.urls | select(kind == "seq")) // [])[0] | select(tag == "!!str") | @base64) // "-") ] | join(strenv(YQ_SEP))' "$FGA_TMP_DIR/index.yaml" 2>/dev/null | tr -d '\r' | sed '/^[[:space:]]*$/d'); then
    fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — index.yaml 판독 실패($iurl · ⓪)"; return 0
  fi
  if [[ -z $line ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — index.yaml($iurl)에 '$FGA_CHART_NAME' $ver 항목 없음(⓪)"; return 0; fi
  if [[ $line == *$'\n'* ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — index.yaml($iurl)에 '$FGA_CHART_NAME' $ver 항목 둘 이상(⓪)"; return 0; fi
  nu=${line%%"$YQ_SEP"*}; b64=${line#*"$YQ_SEP"}
  if [[ ! $nu =~ ^[1-9][0-9]*$ || -z $b64 || $b64 == - || $b64 == *"$YQ_SEP"* ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — index.yaml '$FGA_CHART_NAME' $ver 항목의 urls[0]이 문자열이 아니다(urls ${nu}개 · ⓪)"; return 0; fi
  if ! url=$(printf '%s' "$b64" | base64 -d 2>/dev/null | LC_ALL=C tr '\000' '\001' && printf x); then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — urls[0] 판독 실패(⓪)"; return 0; fi; url=${url%x}
  if [[ $url =~ ^[A-Za-z][A-Za-z0-9+.-]*: ]]; then :                         # 절대 URL(스킴이 있다 — RFC 3986)
  elif [[ $url == //* ]]; then url="${repo%%:*}:$url"                     # 네트워크 경로 참조 — repo의 스킴
  elif [[ $url == /* ]]; then
    org=${repo#*://}; org="${repo%%://*}://${org%%[/?#]*}"; url="$org$url"  # 절대 경로 참조 — repo의 스킴 · 호스트
  else url="${repo%/}/$url"                                               # 상대 경로 참조 — repo URL 끝에 `/` 하나
  fi
  disp=$(printf '%s' "$url" | LC_ALL=C tr '[:cntrl:]' '?')
  if [[ $url != https://* ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — URL $disp 이 https://로 시작하지 않는다(받지 않는다 · ⓪)"; return 0; fi
  if [[ $url != "$disp" ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — URL $disp 에 제어 문자(받지 않는다 · ⓪)"; return 0; fi
  rc=0
  curl -q -fsSL --proto =https --proto-redir =https --max-time "$FGA_CURL_MAX_TIME" --max-filesize "$FGA_TGZ_MAX_BYTES" -o "$FGA_TMP_DIR/chart.tgz" "$url" >/dev/null 2>&1 || rc=$?
  if [[ $rc != 0 ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — $disp(curl 종료 코드 $rc · ⓪)"; return 0; fi
  sz=$(wc -c < "$FGA_TMP_DIR/chart.tgz" | tr -d '[:space:]')
  if [[ ! $sz =~ ^[0-9]+$ || $sz -gt $FGA_TGZ_MAX_BYTES ]]; then fga_tmp_cleanup; fail "16.0 FGA-render" "$subj: tgz 받기 실패 — $disp ${sz}바이트 > 상한 $FGA_TGZ_MAX_BYTES(⓪)"; return 0; fi
  got=$("${sha[@]}" "$FGA_TMP_DIR/chart.tgz" 2>/dev/null | cut -c1-64) || got=''
  fga_tmp_cleanup
  if [[ ! $got =~ ^[0-9a-f]{64}$ ]]; then fail "16.0 FGA-render" "$subj: 차트 tgz sha256 계산 실패($disp · ⓪)"; return 0; fi
  if [[ $got != "$want" ]]; then fail "16.0 FGA-render" "$subj: 차트 tgz sha256 $got ≠ 기록값 $want(FGA_CHART_PINS '$ver' 행) — $disp(⓪)"; return 0; fi
  FGA_CHART_TXT="chart tgz = 기록값($ver · sha256 ${want:0:12}…)"
}

# 16.1 · 16.7 · 16.14 — 공백으로 구분한 key=value 목록과 맵의 키·문자열 값이 각각 정확히 같아야 한다.
fga_labels() {
  local pairs=$1 entry keys=''
  local -a entries
  shift
  read -r -a entries <<< "$pairs"
  for entry in "${entries[@]}"; do
    keys+="${keys:+,}${entry%%=*}"
    fga_value "\"${entry#*=}\"" "$@" "${entry%%=*}" || return 1
  done
  fga_keys "$keys" "$@"
}

fga_service() {
  local d i n name port count=0 subject="$AK_L Service/-/$FGA_SERVICE"
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[d]} == Service ]] || continue
    count=$((count + 1))
    fga_subj "$d"
    if [[ ${AK_DNAME[d]} != "$FGA_SERVICE" ]]; then fga_fail 1 "$AK_S" "Service 이름 ≠ $FGA_SERVICE"; fi
    if ak_get "$d" spec type && [[ $AK_V != '"ClusterIP"' && $AK_V != '""' ]]; then
      fga_fail 1 "$AK_S" 'spec.type — ClusterIP 또는 빈 값이어야 한다'
    fi
    for name in externalIPs loadBalancerIP loadBalancerSourceRanges externalTrafficPolicy; do
      if ak_get "$d" spec "$name"; then fga_fail 1 "$AK_S" "spec.$name 노출 필드가 있다"; fi
    done
    fga_labels "$FGA_SVC_SELECTOR" "$d" spec selector || fga_fail 1 "$AK_S" 'spec.selector가 서버의 선택 라벨과 다르다'
    ak_seqlen "$d" spec ports || true
    n=$AK_N; AK_A=()
    for ((i = 0; i < n; i++)); do
      if ak_get "$d" spec ports "$i" nodePort; then fga_fail 1 "$AK_S" "spec.ports[$i].nodePort 노출 필드가 있다"; fi
      ak_s "$d" spec ports "$i" name || true; name=$AK_SV
      if ak_get "$d" spec ports "$i" port && [[ $AK_G == '!!int' ]]; then port=$AK_V; else port='?'; fi
      ak_s "$d" spec ports "$i" targetPort || true
      AK_A+=("$name:$port:$AK_SV")
    done
    read -r -a AK_E <<< "$FGA_SVC_PORTS"
    ak_cmp || fga_fail 1 "$AK_S" 'spec.ports의 이름·포트·targetPort가 FGA_SVC_PORTS와 다르다'
  done
  if [[ $count != 1 ]]; then fga_fail 1 "$subject" "Service ${count}개 — 정확히 하나여야 한다"; fi
}

# 16.2 — Role 규칙의 순서와 verbs 순서는 자유다. 각 규칙이 정확히 한 번 일치해야 한다.
fga_role_rules() {
  local d=$1 i j r n match groups resources names group resource verbs rn rule_keys
  local -a remaining
  read -r -a remaining <<< "$FGA_ROLE_RULES"
  ak_seqlen "$d" rules && [[ $AK_N == ${#remaining[@]} ]] || return 1
  n=$AK_N
  for ((i = 0; i < n; i++)); do
    ak_jlist "$d" rules "$i" apiGroups; groups=$AK_JL
    ak_jlist "$d" rules "$i" resources; resources=$AK_JL
    ak_jlist "$d" rules "$i" resourceNames; names=$AK_JL
    match=''
    for r in "${!remaining[@]}"; do
      IFS='|' read -r group resource verbs rn <<< "${remaining[r]}"
      [[ $groups == "[\"$group\"]" && $resources == "[\"$resource\"]" ]] || continue
      rule_keys=apiGroups,resources,verbs
      if [[ $rn == - ]]; then
        [[ $names == 없음 ]] || continue
      else
        [[ $names == "[\"$rn\"]" ]] || continue
        rule_keys+=,resourceNames
      fi
      match=$r
      break
    done
    [[ -n $match ]] || return 1
    unset 'remaining[match]'
    fga_keys "$rule_keys" "$d" rules "$i" || return 1
    IFS=',' read -r -a AK_E <<< "$verbs"
    ak_seqlen "$d" rules "$i" verbs && [[ $AK_N == ${#AK_E[@]} ]] || return 1
    AK_A=()
    for ((j = 0; j < ${#AK_E[@]}; j++)); do
      ak_s "$d" rules "$i" verbs "$j" || return 1
      AK_A+=("$AK_SV")
    done
    ak_cmp || return 1
  done
  [[ ${#remaining[@]} == 0 ]]
}

fga_automount() { # <FGA_SA 행 값> <문서> [파드 spec 경로]
  local expected=$1
  shift
  if [[ $expected == - ]]; then ! ak_get "$@" automountServiceAccountToken
  else fga_value "$expected" "$@" automountServiceAccountToken
  fi
}

fga_binding() {
  local d=$1 kind name ns
  IFS='|' read -r kind name ns <<< "$FGA_RB_SUBJECT"
  fga_value '"rbac.authorization.k8s.io"' "$d" roleRef apiGroup &&
    fga_value '"Role"' "$d" roleRef kind &&
    fga_value "\"$FGA_ROLE\"" "$d" roleRef name &&
    ak_seqlen "$d" subjects && [[ $AK_N == 1 ]] &&
    fga_value "\"$kind\"" "$d" subjects 0 kind &&
    fga_value "\"$name\"" "$d" subjects 0 name &&
    fga_value "\"$ns\"" "$d" subjects 0 namespace || return 1
  if ak_get "$d" subjects 0 apiGroup; then [[ $AK_V == '""' ]]; fi
}

fga_rbac() {
  local d kind name row
  local -a identities=() accounts
  read -r -a accounts <<< "$FGA_SA"
  for ((d = 0; d < AK_NDOC; d++)); do
    kind=${AK_DKIND[d]}; name=${AK_DNAME[d]}
    case $kind in
      ServiceAccount|Role|RoleBinding|ClusterRole|ClusterRoleBinding) identities+=("$kind/$name"); fga_subj "$d" ;;
      *) continue ;;
    esac
    case $kind in
      ServiceAccount)
        if ! ak_row "$FGA_SA" "$name" || ! fga_automount "$AK_ROW" "$d"; then
          fga_fail 2 "$AK_S" 'ServiceAccount 이름 또는 automountServiceAccountToken이 FGA_SA와 다르다'
        fi ;;
      Role) fga_role_rules "$d" || fga_fail 2 "$AK_S" 'rules의 권한·이름 제한이 FGA_ROLE_RULES와 다르다' ;;
      RoleBinding) fga_binding "$d" || fga_fail 2 "$AK_S" 'roleRef 또는 subjects가 operator Role·SA 한 쌍과 다르다' ;;
      ClusterRole|ClusterRoleBinding) fga_fail 2 "$AK_S" '클러스터 범위 RBAC 객체가 있다' ;;
    esac
  done
  AK_A=("${identities[@]}")
  AK_E=("Role/$FGA_ROLE" "RoleBinding/$FGA_ROLE")
  for row in "${accounts[@]}"; do AK_E+=("ServiceAccount/${row%%=*}"); done
  ak_cmp || fga_fail 2 "$AK_L Role/$FGA_RELEASE_NS/$FGA_ROLE" 'ServiceAccount·Role·RoleBinding의 이름 또는 개수가 다르다'
  for row in "${accounts[@]}"; do
    name=${row%%=*}; d=${AK_DI[$name]}; fga_subj "$d"
    fga_value "\"$name\"" "$d" spec template spec serviceAccountName || fga_fail 2 "$AK_S" "serviceAccountName ≠ $name"
    fga_automount "${row#*=}" "$d" spec template spec || fga_fail 2 "$AK_S" '파드 automountServiceAccountToken이 FGA_SA와 다르다'
  done
}

fga_container_security() {
  local -a context=("$@" securityContext)
  fga_value false "${context[@]}" allowPrivilegeEscalation &&
    fga_value true "${context[@]}" runAsNonRoot &&
    fga_value true "${context[@]}" readOnlyRootFilesystem &&
    fga_value '"RuntimeDefault"' "${context[@]}" seccompProfile type || return 1
  ak_jlist "${context[@]}" capabilities drop
  [[ $AK_JL == '["ALL"]' ]] || return 1
  if ak_get "${context[@]}" privileged && [[ $AK_V != false ]]; then return 1; fi
  ! ak_get "${context[@]}" capabilities add
}

fga_container_ports() { # <Deployment 이름> <문서> <컨테이너 경로...>
  local dep=$1 i n name row
  local -a rows
  shift
  read -r -a rows <<< "$FGA_CPORTS"
  AK_E=(); AK_A=()
  for row in "${rows[@]}"; do
    if [[ ${row%%|*} == "$dep" ]]; then AK_E+=("${row#*|}"); fi
  done
  ak_seqlen "$@" ports && [[ $AK_N == ${#AK_E[@]} ]] || return 1
  n=$AK_N
  for ((i = 0; i < n; i++)); do
    if ak_get "$@" ports "$i" hostPort; then return 1; fi
    ak_s "$@" ports "$i" name || return 1; name=$AK_SV
    ak_get "$@" ports "$i" containerPort && [[ $AK_G == '!!int' ]] || return 1
    AK_A+=("$name|$AK_V")
  done
  ak_cmp
}

fga_probes() { # <Deployment 이름> <문서> <컨테이너 경로...> — 시간·임계 값은 자유다.
  local dep=$1 row owner probe handler arg port key
  local -a rows
  shift
  read -r -a rows <<< "$FGA_PROBES"
  if ak_get "$@" startupProbe; then return 1; fi
  for row in "${rows[@]}"; do
    IFS='|' read -r owner probe handler arg port <<< "$row"
    [[ $owner == "$dep" ]] || continue
    ak_keys "$@" "$probe"; ak_kplain
    for key in "${AK_A[@]}"; do
      case $key in
        "$handler"|initialDelaySeconds|periodSeconds|timeoutSeconds|successThreshold|failureThreshold|terminationGracePeriodSeconds) ;;
        *) return 1 ;;
      esac
    done
    case $handler in
      grpc)
        fga_keys port "$@" "$probe" grpc &&
          fga_value "$arg" "$@" "$probe" grpc port || return 1 ;;
      httpGet)
        fga_keys path,port "$@" "$probe" httpGet &&
          fga_value "\"$arg\"" "$@" "$probe" httpGet path &&
          fga_value "\"$port\"" "$@" "$probe" httpGet port || return 1 ;;
      *) return 1 ;;
    esac
  done
  return 0
}

fga_psa() {
  local dep d cn i n mi expected
  local -a deploys args container pod=(spec template spec)
  read -r -a deploys <<< "$FGA_DEPLOYS"
  for dep in "${deploys[@]}"; do
    d=${AK_DI[$dep]}; fga_subj "$d"
    fga_keys "${FGA_SPEC_KEYS// /,}" "$d" spec || fga_fail 3 "$AK_S" 'Deployment spec 키 집합이 다르다'
    if ! ak_row "$FGA_POD_KEYS" "$dep" || ! fga_keys "$AK_ROW" "$d" "${pod[@]}"; then
      fga_fail 3 "$AK_S" '파드 spec 키 집합이 다르다'
    fi
    if ! fga_value true "$d" "${pod[@]}" securityContext runAsNonRoot ||
       ! fga_value '"RuntimeDefault"' "$d" "${pod[@]}" securityContext seccompProfile type; then
      fga_fail 3 "$AK_S" '파드 securityContext의 runAsNonRoot 또는 seccompProfile.type이 다르다'
    fi
    ak_row "$FGA_CONTAINERS" "$dep" || true; cn=$AK_ROW
    ak_seqlen "$d" "${pod[@]}" containers || true; n=$AK_N
    if [[ $n != 1 ]]; then fga_fail 3 "$AK_S" "컨테이너 ${n}개 — '$cn' 하나여야 한다"; fi
    mi=-1
    for ((i = 0; i < n; i++)); do
      if ak_s "$d" "${pod[@]}" containers "$i" name && [[ $AK_SV == "$cn" ]]; then mi=$i; break; fi
    done
    AK_MI[$dep]=$mi
    if [[ $mi == -1 ]]; then fga_fail 3 "$AK_S" "컨테이너 '$cn' 없음"; continue; fi
    container=("$d" "${pod[@]}" containers "$mi")
    if ! ak_row "$FGA_CONTAINER_KEYS" "$cn" || ! fga_keys "$AK_ROW" "${container[@]}"; then
      fga_fail 3 "$AK_S" "컨테이너 '$cn' 키 집합이 다르다"
    fi
    fga_container_security "${container[@]}" || fga_fail 3 "$AK_S" "컨테이너 '$cn' securityContext가 다르다"
    ak_row "$FGA_ARGS" "$dep" || true
    IFS=',' read -r -a args <<< "$AK_ROW"
    expected=''
    for i in "${args[@]}"; do expected+="${expected:+,}\"$i\""; done
    ak_jlist "${container[@]}" args
    if [[ $AK_JL != "[$expected]" ]]; then fga_fail 3 "$AK_S" "컨테이너 '$cn' args의 값 또는 순서가 다르다"; fi
    fga_container_ports "$dep" "${container[@]}" || fga_fail 3 "$AK_S" "컨테이너 '$cn' ports가 다르거나 hostPort가 있다"
    fga_probes "$dep" "${container[@]}" || fga_fail 3 "$AK_S" "컨테이너 '$cn' 프로브 처리기가 다르다"
  done
  return 0
}

# 16.4 — 모든 컨테이너의 비밀 참조를 센다. 값은 진단 줄에 싣지 않는다.
fga_secret_refs() {
  local d group count i j n name wanted
  local server=${FGA_DEPLOYS%% *}
  local -a pod=() env=() refs=()
  for ((d=0; d<AK_NDOC; d++)); do
    ak_podspec "$d" || continue
    read -r -a pod <<< "$AK_PSP"
    fga_subj "$d"
    for group in containers initContainers ephemeralContainers; do
      ak_seqlen "$d" "${pod[@]}" "$group" || continue
      count=$AK_N
      for ((i=0; i<count; i++)); do
        if ak_get "$d" "${pod[@]}" "$group" "$i" envFrom; then
          fga_fail 4 "$AK_S" "$group[$i].envFrom 금지"
        fi
        ak_seqlen "$d" "${pod[@]}" "$group" "$i" env || continue
        n=$AK_N
        for ((j=0; j<n; j++)); do
          env=("${pod[@]}" "$group" "$i" env "$j")
          name=''
          if ak_s "$d" "${env[@]}" name; then name=$AK_SV; fi
          if ak_row "$FGA_ENV_REFS" "$name"; then
            wanted=$AK_ROW
            if ak_get "$d" "${env[@]}" value; then
              fga_fail 4 "$AK_S" "env $name 리터럴 금지"
            fi
          else
            wanted=''
          fi
          ak_get "$d" "${env[@]}" valueFrom secretKeyRef || continue
          if [[ -z $wanted ]]; then
            fga_fail 4 "$AK_S" "$group[$i].env[$j]에 허용하지 않은 secretKeyRef"
            continue
          fi
          if [[ $d != "${AK_DI[$server]}" || $group != containers || $i != "${AK_MI[$server]:--1}" ]]; then
            fga_fail 4 "$AK_S" "$name secretKeyRef는 컨테이너 $server 전용"
            continue
          fi
          refs+=("$name=$wanted")
          if ! fga_keys 'name,valueFrom' "$d" "${env[@]}" ||
             ! fga_keys 'secretKeyRef' "$d" "${env[@]}" valueFrom ||
             ! fga_keys 'key,name' "$d" "${env[@]}" valueFrom secretKeyRef ||
             ! fga_value "\"${wanted%/*}\"" "$d" "${env[@]}" valueFrom secretKeyRef name ||
             ! fga_value "\"${wanted#*/}\"" "$d" "${env[@]}" valueFrom secretKeyRef key; then
            fga_fail 4 "$AK_S" "$name secretKeyRef ≠ $wanted (optional · 리터럴 금지)"
          fi
        done
      done
    done
  done
  AK_A=("${refs[@]}"); read -r -a AK_E <<< "$FGA_ENV_REFS"
  if ! ak_cmp; then
    fga_subj "${AK_DI[$server]}"
    fga_fail 4 "$AK_S" "컨테이너 $server 비밀 참조 ≠ FGA_ENV_REFS 각 한 번"
  fi
}

fga_secret() {
  local d name target key path property
  local -a expected=() actual=()
  local -A records=()
  local row
  for row in $FGA_ES_DATA; do
    name=${row%%|*}
    records["$name"]=${row#*|}
    expected+=("$name")
  done
  for ((d=0; d<AK_NDOC; d++)); do
    fga_subj "$d"
    case ${AK_DKIND[d]} in
      Secret|ConfigMap) fga_fail 4 "$AK_S" "렌더의 Secret · ConfigMap 금지" ;;
      ExternalSecret)
        name=${AK_DNAME[d]}
        actual+=("$name")
        [[ -n $name && -n ${records["$name"]:-} ]] || continue
        IFS='|' read -r target key path property <<< "${records["$name"]}"
        if ! fga_keys 'creationPolicy,name' "$d" spec target ||
           ! fga_value "\"$target\"" "$d" spec target name ||
           ! fga_value '"Owner"' "$d" spec target creationPolicy; then
          fga_fail 4 "$AK_S" "spec.target ≠ name $target · creationPolicy Owner"
        fi
        if ak_get "$d" spec dataFrom || ! ak_seqlen "$d" spec data || [[ $AK_N != 1 ]] ||
           ! fga_keys 'remoteRef,secretKey' "$d" spec data 0 ||
           ! fga_keys 'key,property' "$d" spec data 0 remoteRef ||
           ! fga_value "\"$key\"" "$d" spec data 0 secretKey ||
           ! fga_value "\"$path\"" "$d" spec data 0 remoteRef key ||
           ! fga_value "\"$property\"" "$d" spec data 0 remoteRef property; then
          fga_fail 4 "$AK_S" "spec.data ≠ FGA_ES_DATA의 한 항목 또는 dataFrom 존재"
        fi
        if ! fga_value '"ClusterSecretStore"' "$d" spec secretStoreRef kind ||
           ! fga_value '"vault-platform"' "$d" spec secretStoreRef name ||
           ! fga_value '"0"' "$d" metadata annotations argocd.argoproj.io/sync-wave; then
          fga_fail 4 "$AK_S" "store는 ClusterSecretStore vault-platform, sync-wave는 문자열 0이어야 한다"
        fi ;;
    esac
  done
  AK_A=("${actual[@]}"); AK_E=("${expected[@]}")
  if ! ak_cmp; then fga_fail 4 "$AK_L" "ExternalSecret 이름 집합 ≠ FGA_ES_DATA 각 한 번"; fi
  fga_secret_refs
}

# 16.5 — 두 태그와 판별 기록값을 각각 대조한다. 하위 차트 판은 서버 차트 판과 독립이다.
fga_image() {
  local deploy d mi repo pins version digest chart prefix
  local semver='^[0-9]+\.[0-9]+\.[0-9]+([-+_][0-9A-Za-z._+-]+)?$'
  for deploy in $FGA_DEPLOYS; do
    d=${AK_DI[$deploy]}; mi=${AK_MI[$deploy]:--1}
    fga_subj "$d"
    if [[ $deploy == "${FGA_DEPLOYS%% *}" ]]; then
      repo=$FGA_IMAGE_REPO; pins=$FGA_IMAGE_PINS; prefix=$FGA_CHART_NAME-
    else
      repo=$FGA_OP_IMAGE_REPO; pins=$FGA_OP_IMAGE_PINS; prefix=$deploy-
    fi
    if ! ak_s "$d" metadata labels helm.sh/chart || [[ $AK_SV != "$prefix"* || ! ${AK_SV#"$prefix"} =~ $semver ]]; then
      fga_fail 5 "$AK_S" "helm.sh/chart ≠ $prefix<차트 판>"
    elif [[ $deploy == "${FGA_DEPLOYS%% *}" ]]; then
      chart=${AK_SV#"$prefix"}
      if ! ak_row "$FGA_CHART_PINS" "$chart" || ! fga_pin_valid chart "$AK_ROW" ||
         [[ -n $FGA_CHART_VER && $FGA_CHART_VER != "$chart" ]]; then
        fga_fail 5 "$AK_S" "helm.sh/chart 판 ≠ 차트 기록값 행 또는 helmCharts 판"
      fi
    fi
    if [[ $mi -lt 0 ]]; then fga_fail 5 "$AK_S" "이미지를 대조할 컨테이너 없음"; continue; fi
    if ! ak_s "$d" metadata labels app.kubernetes.io/version || ! ak_row "$pins" "$AK_SV" || ! fga_pin_valid image "$AK_ROW"; then
      fga_fail 5 "$AK_S" "app.kubernetes.io/version에 대응하는 이미지 digest 기록값 없음 또는 형식 오류"
    else
      version=$AK_SV; digest=$AK_ROW
      if ! fga_value "\"$repo:$version@$digest\"" "$d" spec template spec containers "$mi" image; then
        fga_fail 5 "$AK_S" "컨테이너 이미지의 저장소 · 태그 · digest가 기록값과 다름"
      fi
    fi
    if ! fga_value '"IfNotPresent"' "$d" spec template spec containers "$mi" imagePullPolicy; then
      fga_fail 5 "$AK_S" "imagePullPolicy ≠ IfNotPresent"
    fi
  done
}

# 16.6 — env 순서는 자유다. '*'도 리터럴이며 두 참조의 키와 짝은 16.4에서 확인한다.
fga_env() {
  local deploy d mi n i name value table row
  local -a rows=() expected=() actual=() env=()
  local -A values=()
  for deploy in $FGA_DEPLOYS; do
    d=${AK_DI[$deploy]}; mi=${AK_MI[$deploy]:--1}
    fga_subj "$d"
    if [[ $mi -lt 0 ]]; then fga_fail 6 "$AK_S" "env를 대조할 컨테이너 없음"; continue; fi
    if [[ $deploy == "${FGA_DEPLOYS%% *}" ]]; then table=$FGA_ENV; else table=$FGA_OP_ENV; fi
    read -r -a rows <<< "$table"
    expected=(); actual=(); values=()
    for row in "${rows[@]}"; do
      name=${row%%=*}; expected+=("$name"); values["$name"]=${row#*=}
    done
    if ! ak_seqlen "$d" spec template spec containers "$mi" env; then
      fga_fail 6 "$AK_S" "컨테이너 env가 목록이 아님"
      continue
    fi
    n=$AK_N
    for ((i=0; i<n; i++)); do
      env=(spec template spec containers "$mi" env "$i")
      if ! ak_s "$d" "${env[@]}" name; then fga_fail 6 "$AK_S" "env[$i].name을 읽을 수 없음"; continue; fi
      name=$AK_SV; actual+=("$name")
      [[ -n $name && -n ${values["$name"]+present} ]] || continue
      value=${values["$name"]}
      case $value in
        @)
          if ! fga_keys 'name,valueFrom' "$d" "${env[@]}" || ! ak_get "$d" "${env[@]}" valueFrom || [[ $AK_K != map ]]; then
            fga_fail 6 "$AK_S" "env $name ≠ valueFrom"
          fi ;;
        fieldRef:*)
          if ! fga_keys 'name,valueFrom' "$d" "${env[@]}" ||
             ! fga_keys 'fieldRef' "$d" "${env[@]}" valueFrom ||
             ! fga_value "\"${value#fieldRef:}\"" "$d" "${env[@]}" valueFrom fieldRef fieldPath; then
            fga_fail 6 "$AK_S" "env $name ≠ $value"
          fi ;;
        *)
          if ! fga_keys 'name,value' "$d" "${env[@]}" || ! fga_value "\"$value\"" "$d" "${env[@]}" value; then
            fga_fail 6 "$AK_S" "env $name 리터럴이 계약과 다름"
          fi ;;
      esac
    done
    AK_A=("${actual[@]}"); AK_E=("${expected[@]}")
    if ! ak_cmp; then fga_fail 6 "$AK_S" "env 이름 집합이 계약과 다름 (각 이름 한 번)"; fi
  done
}

# 16.7–16.12 — 검사 16이 읽은 렌더의 노드 표를 사용한다.
fga_nodesel() {
  local name d field
  for name in $FGA_DEPLOYS; do
    d=${AK_DI[$name]}; fga_subj "$d"
    if ! fga_labels "$FGA_NODE_SELECTOR" "$d" spec template spec nodeSelector; then
      fga_fail 7 "$AK_S" "nodeSelector ≠ {$FGA_NODE_SELECTOR}(⑦)"
    fi
    for field in affinity tolerations topologySpreadConstraints; do
      if ak_get "$d" spec template spec "$field"; then fga_fail 7 "$AK_S" "파드 $field 금지(⑦)"; fi
    done
  done
}

fga_annot() {
  local name d row key expected pattern keys path
  local -a rules pod_keys
  read -r -a rules <<< "$FGA_DEPLOY_ANNOT"
  read -r -a pod_keys <<< "$FGA_POD_ANNOT"
  for name in $FGA_DEPLOYS; do
    d=${AK_DI[$name]}; fga_subj "$d"
    if [[ $name == "$FGA_SERVICE" ]]; then
      keys=''
      for row in "${rules[@]}"; do
        key=${row%%=*}; expected=${row#*=}; keys+=${keys:+,}$key
        if [[ $expected == '~'* ]]; then
          pattern=${expected#'~'}
          if ! ak_s "$d" metadata annotations "$key" || [[ ! $AK_SV =~ $pattern ]]; then
            fga_fail 8 "$AK_S" "어노테이션 $key 값의 형식 불일치(⑧)"
          fi
        elif ! fga_value "\"$expected\"" "$d" metadata annotations "$key"; then
          fga_fail 8 "$AK_S" "어노테이션 $key ≠ '$expected'(⑧)"
        fi
      done
      if ! fga_keys "$keys" "$d" metadata annotations; then fga_fail 8 "$AK_S" "metadata.annotations 키 집합 ≠ FGA_DEPLOY_ANNOT(⑧)"; fi
      keys=''
      for key in "${pod_keys[@]}"; do keys+=${keys:+,}$key; done
      if ! fga_keys "$keys" "$d" spec template metadata annotations; then fga_fail 8 "$AK_S" "파드 템플릿 어노테이션 키 집합 ≠ FGA_POD_ANNOT(⑧)"; fi
    else
      for path in 'metadata' 'spec template metadata'; do
        if ak_get "$d" $path annotations && ! fga_keys '' "$d" $path annotations; then
          fga_fail 8 "$AK_S" "operator $path 어노테이션은 0개여야 한다(⑧)"
        fi
      done
    fi
  done
}

fga_hook() {
  local d path key
  local -a paths
  for ((d = 0; d < AK_NDOC; d++)); do
    fga_subj "$d"
    case ${AK_DKIND[d]} in Job|CronJob|Pod) fga_fail 9 "$AK_S" "렌더에 ${AK_DKIND[d]} 금지(⑨)" ;; esac
    paths=(metadata)
    if ak_podspec "$d" && [[ $AK_PSP != spec ]]; then paths+=("${AK_PSP% spec} metadata"); fi
    for path in "${paths[@]}"; do
      ak_keys "$d" $path annotations; ak_kplain
      for key in "${AK_A[@]}"; do
        if [[ $key == helm.sh/hook* || $key == argocd.argoproj.io/hook ]]; then fga_fail 9 "$AK_S" "$path 훅 어노테이션 금지(⑨)"; fi
      done
    done
  done
}

fga_objects() {
  local row group kind ns name id d want_ns
  local -A namespaces=() seen=()
  for row in $FGA_OBJECTS; do
    IFS=/ read -r group kind ns name <<< "$row"
    namespaces["$group/$kind/$name"]=$ns
  done
  for ((d = 0; d < AK_NDOC; d++)); do
    fga_subj "$d"; ap_gk "${AK_DAPI[d]}" "${AK_DKIND[d]}"
    id="$AP_GK/${AK_DNAME[d]}"; want_ns=${namespaces["$id"]:-}
    if [[ -z $want_ns ]]; then fga_fail 10 "$AK_S" "FGA_OBJECTS에 없는 객체(⑩)"; continue; fi
    if [[ -n ${seen["$id"]:-} ]]; then fga_fail 10 "$AK_S" "같은 객체가 둘 이상(⑩)"; fi
    seen["$id"]=1
    # -|identity인 두 객체는 namespace 키 생략만 허용한다. 빈 문자열이나 리터럴 '-'는 생략이 아니다.
    if [[ ${AK_DHASNS[d]} == 0 && $want_ns == '-|'* ]]; then continue; fi
    if [[ ${AK_DHASNS[d]} == 0 || ${AK_DNS[d]} != "${want_ns#'-|'}" ]]; then
      fga_fail 10 "$AK_S" "metadata.namespace ≠ FGA_OBJECTS의 $want_ns(⑩)"
    fi
  done
  for row in $FGA_OBJECTS; do
    IFS=/ read -r group kind ns name <<< "$row"
    if [[ -z ${seen["$group/$kind/$name"]:-} ]]; then
      fga_fail 10 "$AK_L $kind/${ns%%|*}/$name" "FGA_OBJECTS의 객체 없음(⑩)"
    fi
  done
}

fga_resources() {
  local name d mi row workload section fields
  for name in $FGA_DEPLOYS; do
    d=${AK_DI[$name]}; mi=${AK_MI[$name]:--1}; fga_subj "$d"
    if ! fga_value "$FGA_REPLICAS" "$d" spec replicas; then fga_fail 11 "$AK_S" "replicas ≠ $FGA_REPLICAS(⑪)"; fi
    if [[ $mi -lt 0 ]]; then fga_fail 11 "$AK_S" "resources를 검사할 지정 컨테이너 없음(⑪)"; continue; fi
    for row in $FGA_RESOURCES; do
      IFS='|' read -r workload section fields <<< "$row"
      [[ $workload == "$name" ]] || continue
      if ! fga_labels "${fields//,/ }" "$d" spec template spec containers "$mi" resources "$section"; then
        fga_fail 11 "$AK_S" "컨테이너 resources.$section ≠ {$fields}(⑪)"
      fi
    done
  done
}

fga_volumes() {
  local name d mi row workload part volume value detail nv nm
  local -a path pod=(spec template spec)
  for name in $FGA_DEPLOYS; do
    d=${AK_DI[$name]}; mi=${AK_MI[$name]:--1}; fga_subj "$d"
    nv=0; nm=0
    for row in $FGA_MOUNTS; do
      IFS='|' read -r workload part volume value detail <<< "$row"
      [[ $workload == "$name" ]] || continue
      case $part in
        vol)
          path=("${pod[@]}" volumes "$nv"); nv=$((nv + 1))
          if ! fga_keys "name,$value" "$d" "${path[@]}" ||
             ! fga_value "\"$volume\"" "$d" "${path[@]}" name ||
             ! fga_keys 'secretName' "$d" "${path[@]}" "$value" ||
             ! fga_value "\"$detail\"" "$d" "${path[@]}" "$value" secretName; then
            fga_fail 12 "$AK_S" "볼륨 $volume ≠ Secret $detail(secretName만 · ⑫)"
          fi ;;
        mnt)
          path=("${pod[@]}" containers "$mi" volumeMounts "$nm"); nm=$((nm + 1))
          [[ $mi -ge 0 ]] || continue
          if ! fga_keys 'name,mountPath,readOnly' "$d" "${path[@]}" ||
             ! fga_value "\"$volume\"" "$d" "${path[@]}" name ||
             ! fga_value "\"$value\"" "$d" "${path[@]}" mountPath ||
             [[ $detail != ro ]] || ! fga_value true "$d" "${path[@]}" readOnly; then
            fga_fail 12 "$AK_S" "마운트 $volume ≠ $value(readOnly · subPath 없음 · ⑫)"
          fi ;;
      esac
    done
    if ! ak_seqlen "$d" "${pod[@]}" volumes || [[ $AK_N != "$nv" ]]; then fga_fail 12 "$AK_S" "파드 볼륨 수 ≠ $nv(⑫)"; fi
    if [[ $mi -lt 0 ]]; then fga_fail 12 "$AK_S" "마운트를 검사할 지정 컨테이너 없음(⑫)"; continue; fi
    if ! ak_seqlen "$d" "${pod[@]}" containers "$mi" volumeMounts || [[ $AK_N != "$nm" ]]; then fga_fail 12 "$AK_S" "컨테이너 마운트 수 ≠ $nm(⑫)"; fi
  done
}

# 16.2 · 16.13 · 16.15 — 렌더마다 한 번만 추출한다. ES는 모든 store가 대상이다.
# D/X/F 행은 data/extract/find의 경로를 JSON으로 싣는다. Secret 값, 어노테이션 값은 추출하지 않는다.
# ClusterExternalSecret은 spec.externalSecretSpec을 ES spec처럼 읽는다(E · D · X · F) — 만들어지는 ES 이름은 externalSecretName
#   (없거나 비면 CES 이름)이고 실효 target은 target.name(없거나 비면 그 ES 이름)이다. ES의 빈 target.name도 이름 생략과 같다.
# P행의 파드 템플릿 kind는 ak_podspec과 같은 목록이다(ReplicationController 포함).
YQ_FGA_CROSS='select(kind == "map" and (.kind | tag) == "!!str") |
  document_index as $doc | (.apiVersion // "-") as $api | .kind as $k | (.metadata.namespace // "-") as $ns | (.metadata.name // "-") as $n |
  (
    (select($k == "Role" or $k == "RoleBinding" or $k == "ServiceAccount" or $k == "Secret") | ["N", ($doc | tostring), $api, $k, $ns, $n]),
    (select($k == "RoleBinding" or $k == "ClusterRoleBinding") |
      .subjects[]? | select(.kind == "ServiceAccount") | ["B", ($doc | tostring), $api, $k, $ns, $n, (.namespace // "-"), (.name // "-")]),
    (select($k == "ExternalSecret" or $k == "ClusterExternalSecret") |
      ((select($k == "ClusterExternalSecret") | .spec.externalSecretName | select(. != "")) // $n) as $esName |
      ((select($k == "ExternalSecret") | .spec), (select($k == "ClusterExternalSecret") | .spec.externalSecretSpec)) |
      ((["E", ($doc | tostring), $api, $k, $ns, $n, ((.target.name | select(. != "")) // $esName)]),
       (.data[]? | select(kind == "map" and has("remoteRef")) | ["D", ($doc | tostring), $api, $k, $ns, $n, (.remoteRef.key | to_json(0))]),
       (.dataFrom[]? | select(kind == "map" and has("extract")) | ["X", ($doc | tostring), $api, $k, $ns, $n, (.extract.key | to_json(0))]),
       (.dataFrom[]? | select(kind == "map" and has("find")) | ["F", ($doc | tostring), $api, $k, $ns, $n, (.find.path | to_json(0))]))),
    (select((.metadata.annotations // {} | keys | any_c(. == (strenv(FGA_XR_ANNOT_PREFIX) + "*")))) | ["A", ($doc | tostring), $api, $k, $ns, $n]),
    (select($k == "Deployment") | .metadata.labels | select(kind == "map") | . as $lbl |
      select(strenv(FGA_XR_SELECT_LABELS) | split(" ") | all_c(split("=") as $pair | $lbl[$pair[0]] == $pair[1])) | ["L", ($doc | tostring), $api, $k, $ns, $n]),
    (((select($k == "Pod") | .metadata.labels),
      (select($k == "Deployment" or $k == "StatefulSet" or $k == "DaemonSet" or $k == "ReplicaSet" or $k == "ReplicationController" or $k == "Job") | .spec.template.metadata.labels),
      (select($k == "CronJob") | .spec.jobTemplate.spec.template.metadata.labels)) | select(kind == "map") | . as $lbl |
      select(strenv(FGA_NP_SELECTOR) | split(" ") | all_c(split("=") as $pair | $lbl[$pair[0]] == $pair[1])) | ["P", ($doc | tostring), $api, $k, $ns, $n])
  ) | join(strenv(YQ_SEP))'

fga_kv_dir_allowed() { # <렌더 디렉터리> <허용 경로들> — * 한 개는 정확히 한 마디
  local pattern i
  local -a actual patterns parts
  IFS=/ read -r -a actual <<< "$1"
  read -r -a patterns <<< "$2"
  for pattern in "${patterns[@]}"; do
    IFS=/ read -r -a parts <<< "$pattern"
    [[ ${#actual[@]} == "${#parts[@]}" ]] || continue
    for ((i = 0; i < ${#parts[@]}; i++)); do
      [[ ${actual[i]} == ${parts[i]} ]] || break
    done
    [[ $i != "${#parts[@]}" ]] || return 0
  done
  return 1
}

fga_kv_ref() { # <D|X|F> <경로 JSON> <렌더 디렉터리> <객체 표시>
  local type=$1 path_json=$2 dir=$3 subject=$4 key norm prefix allowed='' find_hit=0
  local -a env_prefixes
  if [[ $path_json == null ]]; then
    if [[ $type == F ]]; then fga_fail 13 "$subject" 'dataFrom.find.path 없음 — 보호 경로 전체가 검색 범위에 든다(⑬)'; fi
    return 0
  fi
  if ! ap_unjson "$path_json"; then fga_fail 13 "$subject" 'ExternalSecret 키 판독 실패(⑬)'; return 0; fi
  key=$AP_S
  if ak_badseg "$key"; then fga_fail 13 "$subject" 'ExternalSecret 키에 빈 마디 · . · ..가 있다(⑬)'; fi
  ak_clean "$key"
  norm=$AK_CLEAN
  read -r -a env_prefixes <<< "$FGA_KV_ENV_PREFIXES"
  if [[ $norm == "$FGA_KV_OWNER" ]]; then allowed=$FGA_KV_OWNER_DIRS
  elif [[ $norm == "$FGA_KV_PATH" || $norm == "$FGA_KV_PATH"/* ]]; then allowed=$FGA_DIR
  else
    for prefix in "${env_prefixes[@]}"; do
      if [[ $norm == "$prefix" || $norm == "$prefix"/* ]]; then allowed=$FGA_KV_ENV_DIRS; break; fi
    done
  fi
  case $type in
    D)
      if [[ -n $allowed ]] && ! fga_kv_dir_allowed "$dir" "$allowed"; then
        fga_fail 13 "$subject" 'data[].remoteRef.key의 소비자가 허용 디렉터리 밖이다(⑬)'
      fi ;;
    X)
      if [[ -n $allowed ]]; then fga_fail 13 "$subject" 'dataFrom.extract가 보호 경로를 읽는다(⑬)'; fi ;;
    F)
      for prefix in "$FGA_KV_PATH" "$FGA_KV_OWNER" "${env_prefixes[@]}"; do
        if [[ $prefix == "$norm"/* ]]; then find_hit=1; break; fi
      done
      if [[ $norm == . || -n $allowed || $find_hit == 1 ]]; then
        fga_fail 13 "$subject" 'dataFrom.find가 보호 경로를 검색한다(⑬)'
      fi ;;
  esac
}

fga_cross_render() {
  local i dir type doc api group kind ns name val other subject server operator
  local object expected reason owner doc_id check_id
  local -a objects
  local -A owner_group=() owner_ns=() seen_doc=() checked_doc=()
  local -x FGA_XR_SELECT_LABELS="$FGA_XR_SELECT_LABELS" FGA_NP_SELECTOR="$FGA_NP_SELECTOR" FGA_XR_ANNOT_PREFIX="$FGA_XR_ANNOT_PREFIX"
  read -r server operator <<< "$FGA_DEPLOYS"
  read -r -a objects <<< "$FGA_OBJECTS"
  for object in "${objects[@]}"; do
    IFS=/ read -r group kind ns name <<< "$object"
    owner_group["$kind/$name"]=$group
    owner_ns["$kind/$name"]=$ns
  done
  for ((i = 0; i < SRC_N; i++)); do
    [[ ${SRC_KIND[i]} == rendered ]] || continue
    dir=${SRC_PATH[i]}
    if ! ap_extract "$i" "$YQ_FGA_CROSS" 'N=5 B=7 E=6 D=6 X=6 F=6 A=5 L=5 P=5'; then
      fga_fail 0 "${SRC_LABEL[i]}" '저장소 렌더 간 참조 yq 추출 실패(② · ⑬ · ⑮)'
      continue
    fi
    while IFS=$YQ_SEP read -r type doc api kind ns name val other; do
      [[ -n $type ]] || continue
      subject="${SRC_LABEL[i]} $kind/$ns/$name"
      expected=''; reason=''
      case $type in
        D|X|F) fga_kv_ref "$type" "$val" "$dir" "$subject" ;;
        B)
          # RoleBinding의 SA 주체가 namespace를 생략하면 그 바인딩의 ns를 쓴다.
          if [[ $kind == RoleBinding && ( -z $val || $val == - ) ]]; then val=$ns; fi
          if [[ $FGA_STATE == ok && $val == "$FGA_RELEASE_NS" && $other == "$server" ]]; then
            fga_fail 2 "$subject" '서버 ServiceAccount가 바인딩의 주체다(②)'
          fi
          if [[ $val/$other == "$FGA_XR_OP_SA" ]]; then
            expected="RoleBinding/$FGA_ROLE"; reason='operator ServiceAccount 바인딩'
          fi ;;
        N)
          if [[ $kind == Secret && " $FGA_XR_ES_TARGETS " == *" $name "* ]]; then
            fga_fail 15 "$subject" '예약한 ExternalSecret target과 이름이 같은 Secret(⑮)'
          elif [[ $kind != Secret && $name == "$operator" && $dir != "$FGA_DIR" ]]; then
            fga_fail 15 "$subject" 'operator 이름을 가진 Role · RoleBinding · ServiceAccount가 다른 렌더에 있다(⑮)'
          fi ;;
        E)
          [[ -n $val ]] || val=$name
          if [[ " $FGA_XR_ES_TARGETS " == *" $val "* ]]; then
            expected="ExternalSecret/$val"; reason='예약 Secret의 ExternalSecret'
          fi ;;
        A|L)
          expected="Deployment/$server"; reason='operator가 보는 라벨 또는 어노테이션' ;;
        P)
          expected="Deployment/$operator"; reason='operator 정책 선택자와 일치하는 파드 라벨' ;;
      esac
      [[ -n $expected ]] || continue
      # 한 객체가 두 조건(A/L)에 맞거나 한 바인딩에 같은 SA가 두 번 있어도 문서는 하나다.
      # namespace를 생략한 서버와 identity를 명시한 서버는 소유자가 같고 문서가 다르다.
      doc_id="$i:$doc"; check_id="$doc_id $expected"
      [[ -z ${checked_doc[$check_id]:-} ]] || continue
      checked_doc[$check_id]=1
      group=''; [[ $api != */* ]] || group=${api%/*}
      owner="$kind/$name"
      if [[ $dir != "$FGA_DIR" || $owner != "$expected" || -z ${owner_ns[$expected]:-} ||
            $group != "${owner_group[$expected]:-}" || "|${owner_ns[$expected]:-}|" != *"|$ns|"* ]]; then
        fga_fail 15 "$subject" "$reason — 허용 객체 $expected의 렌더·group·namespace·이름을 벗어난다(⑮)"
      elif [[ -n ${seen_doc[$expected]:-} && ${seen_doc[$expected]} != "$doc_id" ]]; then
        fga_fail 15 "$subject" "$reason — 허용 객체 $expected에 해당하는 문서가 둘 이상이다(⑮)"
      else
        seen_doc[$expected]=$doc_id
      fi
    done <<< "$AP_X"
  done
}

# 16.14 — cidr 문자열이 IPv4 CIDR로 읽히는가(RE_CIDR · 옥텟 ≤ 255 · 접두 ≤ 32).
fga_np_ipv4_cidr() {
  local cidr=$1 a b c d
  [[ $cidr =~ $RE_CIDR ]] || return 1
  ((10#${cidr##*/} <= 32)) || return 1
  IFS=. read -r a b c d <<< "${cidr%/*}"
  ((10#$a <= 255 && 10#$b <= 255 && 10#$c <= 255 && 10#$d <= 255))
}

# 16.14 — IPv4 노드와 무관한 IPv6 CIDR인가: 16진 그룹(1–4자리)만으로 된 주소(`::`는 한 번 이하 · 그룹 8개, `::`가 있으면 7개 이하) ·
#   접두 ≤ 128 · 주소가 IPv4 대응 대역(::ffff:0:0/96) 밖. 점 표기 IPv4가 든 꼴과 IPv4 대응 꼴은 IPv4 주소로 풀리므로
#   (Go net.ParseCIDR · IP.To4) 여기서 거짓이고, 호출자는 판독 실패(닿음)로 본다.
fga_np_ipv6_other() {
  local cidr=$1 addr head tail i
  local g='[0-9A-Fa-f]{1,4}'
  local re="^$g(:$g)*\$" re8="^$g(:$g){7}\$"
  local -a groups=() hg=() tg=()
  [[ $cidr =~ ^([0-9A-Fa-f:]+)/([0-9]{1,3})$ ]] || return 1
  addr=${BASH_REMATCH[1]}
  ((10#${BASH_REMATCH[2]} <= 128)) || return 1
  if [[ $addr == *::* ]]; then
    head=${addr%%::*}; tail=${addr#*::}
    [[ ( -z $head || $head =~ $re ) && ( -z $tail || $tail =~ $re ) ]] || return 1
    if [[ -n $head ]]; then IFS=: read -r -a hg <<< "$head"; fi
    if [[ -n $tail ]]; then IFS=: read -r -a tg <<< "$tail"; fi
    ((${#hg[@]} + ${#tg[@]} <= 7)) || return 1
    groups=("${hg[@]}")
    for ((i = ${#hg[@]} + ${#tg[@]}; i < 8; i++)); do groups+=(0); done
    groups+=("${tg[@]}")
  else
    [[ $addr =~ $re8 ]] || return 1
    IFS=: read -r -a groups <<< "$addr"
  fi
  for ((i = 0; i < 5; i++)); do
    if ((16#${groups[i]} != 0)); then return 0; fi
  done
  ((16#${groups[5]} != 16#ffff))
}

# 16.14 — IPv4 CIDR의 비트 접두를 비교한다. 노드 주소와 대역 값은 진단에 싣지 않는다. IPv4 CIDR로 읽히지 않으면 1이므로
#   목적지 판정에는 fga_np_ipv4_cidr로 판독 실패를 먼저 가른다(except 항목에서는 판독 실패 = 빼지 않음).
fga_np_contains_node() {
  local cidr=$1 network target prefix a b c d
  fga_np_ipv4_cidr "$cidr" || return 1
  prefix=$((10#${cidr##*/}))
  IFS=. read -r a b c d <<< "${cidr%/*}"
  network=$(((10#$a << 24) | (10#$b << 16) | (10#$c << 8) | 10#$d))
  IFS=. read -r a b c d <<< "${NODE_A_PRIVATE_CIDR%/*}"
  target=$(((10#$a << 24) | (10#$b << 16) | (10#$c << 8) | 10#$d))
  (( (network >> (32 - prefix)) == (target >> (32 - prefix)) ))
}

# Kubernetes는 YAML null을 키가 없는 것과 같게 읽는다(디코드 결과가 같다). 선택 목록은 누락 · null 모두 길이 0이고,
#   목록도 null도 아닌 꼴은 판독 실패(1)다.
fga_np_list_length() {
  if ak_seqlen "$@"; then return 0; fi
  [[ $AK_G == '!!null' ]] || return 1
  AK_N=0
}

# ports 항목 하나가 FGA_NP_PORTS(TCP/6443)를 덮는가. 덮거나 판독할 수 없으면 0(fail-closed).
#   protocol 없음 · null = TCP · 문자열 UDP · SCTP만 덮지 않는다(그 밖의 꼴은 덮는다고 본다).
#   port 없음 · null = 전 포트 · 정수가 아닌 값(이름 포트 포함)은 덮는다고 본다 — 이름 포트는 노드 주소 쪽에서 풀어 볼 수 없다.
#   endPort 없음 · null = 단일 포트 · 정수가 아니거나 범위가 거꾸로면 덮는다고 본다.
fga_np_port_covers() { # <문서> <ports 항목 경로 세그먼트>...
  local proto=${FGA_NP_PORTS%/*} port=${FGA_NP_PORTS#*/} start end
  ak_get "$@" && [[ $AK_K == map ]] || return 0
  if ak_get "$@" protocol && [[ $AK_G != '!!null' ]]; then
    if [[ $AK_G == '!!str' && $AK_V =~ ^\"(TCP|UDP|SCTP)\"$ && $AK_V != "\"$proto\"" ]]; then return 1; fi
  fi
  if ! ak_get "$@" port || [[ $AK_G == '!!null' ]]; then return 0; fi
  [[ $AK_G == '!!int' && $AK_V =~ ^[0-9]{1,5}$ ]] || return 0
  start=$((10#$AK_V)); end=$start
  if ak_get "$@" endPort && [[ $AK_G != '!!null' ]]; then
    [[ $AK_G == '!!int' && $AK_V =~ ^[0-9]{1,5}$ ]] || return 0
    end=$((10#$AK_V))
  fi
  ((1 <= start && start <= end && end <= 65535)) || return 0
  ((start <= port && port <= end))
}

# 다른 identity 정책의 egress 한 규칙(⑭ 배타) — 포트 축과 목적지 축을 따로 판정한다.
#   ports · to가 없거나 null이면 전체다. ipBlock.except는 그 peer만 좁힌다. ports가 목록이 아니면 포트 축은 덮는다고 보고,
#   to가 목록이 아니거나 peer · ipBlock · cidr를 판독할 수 없으면 닿는다고 본다(판독하지 못한 규칙을 「닿지 않음」으로 통과시키지 않는다).
#   cidr는 IPv4 CIDR로 읽히면 노드를 담는지 비교하고, IPv4 대응이 아닌 IPv6 CIDR이면 노드가 아니며, 그 밖의 문자열(앞자리 0 옥텟 ·
#   세 자리 접두 · IPv4 대응 IPv6 · 꼴이 틀린 값)은 판독 실패라 닿는다고 본다(계약 ⑭ 「읽을 수 없는 cidr — IPv6만 노드 아님」).
#   ipBlock이 없거나 null인 peer는 파드 · 네임스페이스 선택자라 노드 주소가 아니다.
fga_np_reaches_api() {
  local d=$1 rule=$2 i j n nex port_ok=0 excluded
  local -a path=(spec egress "$rule")
  if ! fga_np_list_length "$d" "${path[@]}" ports || ((AK_N == 0)); then
    port_ok=1
  else
    n=$AK_N
    for ((i = 0; i < n && port_ok == 0; i++)); do
      if fga_np_port_covers "$d" "${path[@]}" ports "$i"; then port_ok=1; fi
    done
  fi
  ((port_ok)) || return 1
  fga_np_list_length "$d" "${path[@]}" to || return 0
  n=$AK_N
  if ((n == 0)); then return 0; fi
  for ((i = 0; i < n; i++)); do
    ak_get "$d" "${path[@]}" to "$i" && [[ $AK_K == map ]] || return 0
    if ! ak_get "$d" "${path[@]}" to "$i" ipBlock || [[ $AK_G == '!!null' ]]; then continue; fi
    [[ $AK_K == map ]] && ak_s "$d" "${path[@]}" to "$i" ipBlock cidr || return 0
    if ! fga_np_ipv4_cidr "$AK_SV"; then
      if fga_np_ipv6_other "$AK_SV"; then continue; fi
      return 0
    fi
    fga_np_contains_node "$AK_SV" || continue
    fga_np_list_length "$d" "${path[@]}" to "$i" ipBlock except || return 0
    nex=$AK_N; excluded=0
    for ((j = 0; j < nex; j++)); do
      if ak_s "$d" "${path[@]}" to "$i" ipBlock except "$j" && fga_np_contains_node "$AK_SV"; then excluded=1; break; fi
    done
    if ((excluded == 0)); then return 0; fi
  done
  return 1
}

fga_np_spec() {
  local d=$1
  fga_keys "${FGA_NP_SPEC_KEYS// /,}" "$d" spec &&
    fga_keys matchLabels "$d" spec podSelector &&
    fga_labels "$FGA_NP_SELECTOR" "$d" spec podSelector matchLabels &&
    ak_jlist "$d" spec policyTypes && [[ $AK_JL == "[\"$FGA_NP_POLICYTYPES\"]" ]] &&
    ak_seqlen "$d" spec egress && [[ $AK_N == 1 ]] &&
    fga_keys "${FGA_NP_RULE_KEYS// /,}" "$d" spec egress 0 &&
    ak_seqlen "$d" spec egress 0 to && [[ $AK_N == 1 ]] &&
    fga_keys ipBlock "$d" spec egress 0 to 0 &&
    fga_keys cidr "$d" spec egress 0 to 0 ipBlock &&
    fga_value "\"$NODE_A_PRIVATE_CIDR\"" "$d" spec egress 0 to 0 ipBlock cidr &&
    ak_seqlen "$d" spec egress 0 ports && [[ $AK_N == 1 ]] &&
    fga_keys port,protocol "$d" spec egress 0 ports 0 &&
    fga_value "\"${FGA_NP_PORTS%/*}\"" "$d" spec egress 0 ports 0 protocol &&
    fga_value "${FGA_NP_PORTS#*/}" "$d" spec egress 0 ports 0 port
}

fga_np() {
  local i idx=-1 d name n=0 rule nr subject policy
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[$i]} == rendered && ${SRC_PATH[$i]} == platform/policies ]]; then idx=$i; break; fi
  done
  ((idx >= 0)) || return 0
  # openfga 렌더의 operator가 있을 때만 파드 템플릿을 대조한다.
  if [[ -n ${AK_DI[openfga-operator]+present} ]]; then
    d=${AK_DI[openfga-operator]}
    if ! fga_labels "$FGA_NP_SELECTOR" "$d" spec template metadata labels; then
      fga_subj "$d"; fga_fail 14 "$AK_S" "operator 파드 라벨 집합이 $FGA_NP_NAME 선택자와 다르다"
    fi
    if [[ -n ${AK_DI[openfga]+present} ]]; then
      d=${AK_DI[openfga]}
      if ak_row "$FGA_NP_SELECTOR" app.kubernetes.io/name && fga_value "\"$AK_ROW\"" "$d" spec template metadata labels app.kubernetes.io/name; then
        fga_subj "$d"; fga_fail 14 "$AK_S" "서버 파드의 app.kubernetes.io/name이 operator와 같다"
      fi
    fi
  fi
  local -A AK_T=() AK_CH=()
  local AK_NDOC=0
  local -x FGA_POLICY_NS=$FGA_RELEASE_NS
  local YQ_AK_TREE="select(.kind == \"NetworkPolicy\" and .metadata.namespace == strenv(FGA_POLICY_NS)) | $YQ_AK_TREE"
  policy="${SRC_LABEL[$idx]} NetworkPolicy/$FGA_RELEASE_NS/$FGA_NP_NAME"
  if ! ak_load "$idx"; then fga_fail 14 "$policy" "정책 렌더의 yq 추출 실패"; return 0; fi
  for ((d = 0; d < AK_NDOC; d++)); do
    # 선택되지 않은 문서의 번호는 비어 있다.
    ak_get "$d" kind || continue
    if ! ak_s "$d" metadata name; then fga_fail 14 "$policy" "정책 이름 판독 실패"; continue; fi
    name=$AK_SV
    if [[ $name == "$FGA_NP_NAME" ]]; then
      n=$((n + 1))
      fga_np_spec "$d" || fga_fail 14 "$policy" "spec 불일치 — operator 선택자와 단일 노드 /32 대상 $FGA_NP_PORTS 규칙을 요구한다"
      continue
    fi
    subject="${SRC_LABEL[$idx]} NetworkPolicy/$FGA_RELEASE_NS/$name"
    # spec.egress가 없거나 null이면 규칙 0이다(Kubernetes 디코드와 같다). 목록도 null도 아니면 판독 실패다.
    if ! fga_np_list_length "$d" spec egress; then fga_fail 14 "$subject" "egress 규칙 목록 판독 실패"; continue; fi
    nr=$AK_N
    for ((rule = 0; rule < nr; rule++)); do
      if fga_np_reaches_api "$d" "$rule"; then fga_fail 14 "$subject" "egress[$rule]가 노드 API($FGA_NP_PORTS)에 닿는다"; fi
    done
  done
  if ((n != 1)); then fga_fail 14 "$policy" "정책이 ${n}개 — 정확히 하나여야 한다"; fi
  return 0
}

fga_local_render() {
  local kfile idx=-1 i d name nd=0 invalid=0
  local -A counts=()
  local -a deploys=()
  read -r -a deploys <<< "$FGA_DEPLOYS"
  if ! kfile=$(kust_file_in "$ROOT/$FGA_DIR"); then
    if [[ $ROOT == "$REPO_ROOT" ]]; then fga_fail 0 "$AK_L" 'kustomization 없음 — 저장소 루트에 필수'
    else FGA_STATE=none-dir; fi
    return 0
  fi
  # ⓪ 차트 캐시: 커밋된 charts/ 캐시는 fga_chart_tgz의 tgz 대조를 비켜 간다 — 판정 · 진단 문구는 15.0과 공용인 chart_cache_ok(검사 15 앞)
  if ! chart_cache_ok "$FGA_DIR"; then fga_fail 0 "$FGA_DIR/charts" "$CHART_CACHE_WHY"; return 0; fi
  if grep -Eq '^[[:space:]]*helmCharts:' "$kfile" && ! need_tool "16 FGA" helm; then FGA_STATE=skip; return 0; fi
  for ((i = 0; i < SRC_N; i++)); do
    if [[ ${SRC_KIND[i]} == rendered && ${SRC_PATH[i]} == "$FGA_DIR" ]]; then idx=$i; break; fi
  done
  if [[ $idx == -1 ]]; then fga_fail 0 "$AK_L" '렌더 결과 없음 — 검사 1의 kustomize build 진단 참조'; return 0; fi
  if ! ak_load "$idx" || ! ak_objects; then fga_fail 0 "$AK_L" 'yq 추출 실패 — kind · apiVersion · metadata.name 또는 노드 행을 판독할 수 없음'; return 0; fi
  fga_chart_tgz "$kfile"
  for ((d = 0; d < AK_NDOC; d++)); do
    [[ ${AK_DKIND[d]} == Deployment ]] || continue
    nd=$((nd + 1))
    for name in "${deploys[@]}"; do
      if [[ ${AK_DNAME[d]} == "$name" ]]; then
        counts[$name]=$((${counts[$name]:-0} + 1))
        AK_DI[$name]=$d
      fi
    done
  done
  if [[ $nd == 0 ]]; then
    if [[ $ROOT == "$REPO_ROOT" ]]; then fga_fail 0 "$AK_L" 'Deployment 0개 — 저장소 루트에 필수'
    else FGA_STATE=none-deploy; fi
    return 0
  fi
  for name in "${deploys[@]}"; do
    case ${counts[$name]:-0} in
      0) fga_fail 0 "$AK_L" "Deployment $name 없음"; invalid=1 ;;
      1) ;;
      *) fga_fail 0 "$AK_L" "Deployment $name ${counts[$name]}개 — 정확히 하나"; invalid=1 ;;
    esac
  done
  [[ $invalid == 0 ]] || return 0
  FGA_STATE=ok
  fga_service; fga_rbac; fga_psa; fga_secret; fga_image; fga_env
  fga_nodesel; fga_annot; fga_hook; fga_objects; fga_resources; fga_volumes
}

check_16_openfga() {
  header 16 'OpenFGA 렌더, ExternalSecret 소비자, operator 정책과 권한(계약 §validate.yml 4 ⓪–⑮)'
  need_tool "16 FGA" yq || return 0
  need_tool "16 FGA" kustomize || return 0
  local before=$N_FAIL message='' FGA_STATE=fail FGA_CHART_VER='' FGA_CHART_TXT=''
  local AK_L="$FGA_DIR (rendered)"
  local -A AK_DI=() AK_MI=()
  fga_local_render
  fga_np
  fga_cross_render
  case $FGA_STATE in
    ok) message="객체 $AK_NDOC개 · 서버와 operator 계약 · $FGA_CHART_TXT" ;;
    none-dir) message="$FGA_DIR 없음 — 부분 트리(픽스처)라 대상 없음" ;;
    none-deploy) message='Deployment 0개 — 부분 트리(픽스처)라 대상 없음' ;;
    *) return 0 ;;
  esac
  finish_group "16 FGA" "$FGA_DIR (rendered): $message · 저장소 전체 소비자 · 정책 · 참조 검사" "$before"
}

# -----------------------------------------------------------------------------
# 실행
# -----------------------------------------------------------------------------
if [[ $ONLY_AUTHOR == 1 ]]; then
  # --only-author(T047): 검사 6 하나만. 요약 머리와 결과 줄의 문구가 전체 실행과 다르다 — 이 모드의 exit 0이 전체 통과로 읽히지 않게
  check_6_author
  printf '\n== 요약(작성자 검사만 실행 — 검사 6 외의 검사는 돌지 않았다) ==\n'
  printf 'PASS %d · FAIL %d · WARN %d · SKIP %d\n' "$N_PASS" "$N_FAIL" "$N_WARN" "$N_SKIP"
  if [[ ${#FAIL_LINES[@]} -gt 0 ]]; then
    printf '실패 목록:\n'
    for l in "${FAIL_LINES[@]}"; do printf '  - %s\n' "$l"; done
  fi
  if [[ $N_FAIL -gt 0 ]]; then
    printf '결과(작성자 검사만 실행): FAIL\n'
    exit 1
  fi
  printf '결과(작성자 검사만 실행): PASS\n'
  exit 0
fi
load_wave_table
helm_src_scan        # 12.1–12.3 사전 판정(출력 없음) — 걸린 kustomization을 검사 1이 렌더하지 않게 검사 1보다 먼저 돈다. 줄은 검사 12가 찍는다
check_1_kustomize
check_1b_plain       # 검사 1 뒤 — 같은 KC_ARGS로 검사 1(패스 1.5)이 파생한 CRD 스키마를 본다(T053)
check_2_app_ssa
check_3_externalsecrets
check_3_workloads
check_3_cnpg_retain  # 3.8(T054) — 검사 3의 all 관례(파일 + 렌더)로 postgresql.cnpg.io Database·DatabaseRole의 ensure·reclaim 값을 본다
check_3_es_app       # 3.9(T075) — apps/** ExternalSecret 규약 + overlay 렌더의 pod 표
check_4_images
check_5_policies
check_6_author
check_7_sync_wave
check_7_app_source
check_7_argocd_placeholder   # 7.5(T075) — platform/argocd = 자리표시(7.1의 argocd 갈래 = bootstrap/argocd 하나와 함께)
check_8_gitleaks
check_9_clustersecretstores
check_10_reloader
check_11_formats
check_11_dirsource_files  # 11.6 FMT-dirsource-files(T075 보정 2026-11-18) — clusters/oci-k3s/apps 바로 아래 *.yaml · *.yml · README.md만
check_11_kust_keys        # 11.7 FMT-kust-keys(T075 보정 2026-11-18 · 번호 정정) — kustomization 키(최상위 · 중첩: 대소문자 · 유니코드 접기 · 중복 · 앵커)
check_12_helm
check_13_rbac
check_13_appproject  # 13.7(T075) — AppProject의 자리와 dev/prod 꼴(전 렌더 · 부분 트리에서도 그대로)
check_14_app         # 14.0–14.8(T075) — 앱 렌더 검사(pod 표)
check_15_authentik   # 15.0–15.13(T080) — platform/authentik 렌더 검사 · 15.11은 저장소 렌더 전체
check_16_openfga     # 16.0–16.15(T082)
check_17_monitoring  # 17.0–17.14(T098) — platform/monitoring 렌더 검사 · ② 뒤쪽 · ⑬은 저장소 렌더 전체

printf '\n== 요약 ==\n'
printf 'PASS %d · FAIL %d · WARN %d · SKIP %d\n' "$N_PASS" "$N_FAIL" "$N_WARN" "$N_SKIP"
if [[ ${#FAIL_LINES[@]} -gt 0 ]]; then
  printf '실패 목록:\n'
  for l in "${FAIL_LINES[@]}"; do printf '  - %s\n' "$l"; done
fi
if [[ $N_SKIP -gt 0 ]]; then
  printf '주의: SKIP %d개 — 도구가 없어 건너뛴 검사가 있으므로 이 결과는 CI 기준으로 불완전하다.\n' "$N_SKIP"
fi
if [[ $N_FAIL -gt 0 ]]; then
  printf '결과: FAIL\n'
  exit 1
fi
printf '결과: PASS\n'
exit 0
