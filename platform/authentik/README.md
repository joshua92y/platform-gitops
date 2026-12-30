# platform/authentik/ — 운영자 절차 (T080)

Authentik 2026.11.0을 ns `identity`에 둔다. 차트 `authentik` 2026.11.0(`helmCharts` — 저장소 `https://charts.goauthentik.io`)이 **`Deployment` 2**(`authentik-server` · `authentik-worker` — replica 1 · 노드
`role=platform`) · 차트 **`Secret` `authentik`**(비밀 아닌 설정 17키) · **`Service` `authentik-server`**(ClusterIP · `http` 9000 → 9000 · `https` 443 → 9443)를 만들고, 이 디렉터리의 순수 매니페스트가
**`ExternalSecret` 2**(store `vault-platform`) · 빈 자리표시 **`ConfigMap` 3**(블루프린트 — T081이 같은 이름으로 채운다) · **`Ingress` `authentik`**(G2 공개 진입점 `auth.joshuatech.dev` — §4)을
더한다. 합계 **10장**(G2 트리 — G1 동안은 ES `authentik-bootstrap`까지 10장 · Ingress 0이었고, 정리 PR(PR-D)이 그 ES와 worker env 셋을 지워 9장이 된 뒤(§8) G2 PR-B가 Ingress를 더했다).
Argo CD Application **`platform-authentik` 하나**가 이 디렉터리를 적용한다(계약 `gitops-repo.md` §sync-wave 단일 표의 `authentik` 행). 값 · 꼴의 정본은 모노레포
`specs/003-platform-foundation/design/t080-design.md`(D4 · D5 · C-1–C-31)와 계약 `gitops-repo.md` §validate.yml 4 「(T080) `platform/authentik` 렌더」 줄(검사 15 AK)이다.

| 파일 | 내용 |
|---|---|
| `kustomization.yaml` | `resources` 3(ES · CM · Ingress) + `helmCharts` authentik 2026.11.0(`releaseName: authentik` · ns `identity` · `includeCRDs: false` · values는 모두 `valuesInline`). 차트 함정 · 만들지 않는 것 · 되돌리기 요약은 머리 주석 |
| `externalsecrets.yaml` | ExternalSecret 2(리소스 wave `"0"`): `authentik-db-owner` ← `platform/db/authentik/owner` `password` · `authentik-secret-key` ← `platform/authentik` `secret_key` — template 없음 · Owner · Periodic 5m. G1 전용이던 `authentik-bootstrap`(← `platform/authentik` `bootstrap_password` · `bootstrap_token`)은 G2 전 정리 PR이 지웠다(§8 — 클러스터에 남은 ES는 운영자가 LX4에서 지운다) |
| `configmaps-blueprints.yaml` | ConfigMap 3(리소스 wave `"0"`): `ak-bp-core` · `ak-bp-providers` · `ak-bp-events` — `data` 없음(블루프린트 적용 0) · worker가 `/blueprints/mounted/cm-<이름>`으로 마운트한다(optional 없음) |
| `ingress.yaml` | Ingress `authentik`(G2 — PR-B · 리소스 wave 표시 없음): `ingressClassName: traefik` · host `auth.joshuatech.dev` · 경로 `/` Prefix 하나 · 백엔드 Service `authentik-server` 포트 **이름** `http`(9000) · 어노테이션 둘뿐(`router.entrypoints: websecure` · `router.tls: "true"`) · `spec.tls` 없음(TLSStore default 와일드카드). 관리 UI `/if/admin/*`만 엣지(Access 앱 `auth-admin`)가 막는다 — 받아들인 위험 · 되돌리기는 머리 주석(§5 · §8) |

> **머지 → 자동 sync → wave "0"(ES 2 SecretSynced · CM 3 · 차트 Secret · Service · Ingress(G2 — 표시 없음 = `"0"`)) → wave "1"(Deployment 2 — 마지막 wave) → 기동(migrate) → Ready.**
> G1 첫 배포는 ES 3 · 첫 기동 bootstrap이었다. 정리 뒤의 이 트리에는 bootstrap env가 없다 — 빈 DB에 새로 배포하면 OOBE가 열린다(§5 「빈 DB 갈래」 · 다시 설치는 §5 「bootstrap 정리는 되돌리지 않는다」).
> G2 트리에는 Ingress가 있어 그 OOBE가 **공개 호스트**에 열린다 — §1 「G2 뒤」 표대로 곧바로 공개 경로를 닫는다(§5 「공개 경로 닫기」).
> **머지 = 배포다**(automated). 머지 **전** 관문은 PR마다 다르다 — G1 첫 배포 · 다시 설치 = §0의 선행 조건 전부 · G2 PR-B = §4 관문(설계 D10 — §0에서는 P4의 차트 digest 재대조만
> 가져다 쓴다) · 판 올림 = §6 체크리스트. G1 첫 배포 · 다시 설치에서 **P1(kv `platform/authentik` 시드)** 전에 머지하면 wave "0"의 ES가 `SecretSyncedError`로 그 sync가 Failed가 되고,
> 같은 리비전으로는 다시 시작하지 않는다(`platform/dragonfly/README.md` §1 증상표 첫 행과 같은 꼴).
> G1에는 Ingress가 없었다(공개 경로 0). 이 트리는 bootstrap 정리(§8) 뒤의 G2(PR-B · §4)다 — Ingress `authentik`이 `auth.joshuatech.dev`를 공개하므로 **PR-B 머지 = 공개다**
> (§4 관문을 모두 충족한 뒤에만 머지한다).

- **이 저장소에 비밀은 없다.** 매니페스트에는 kv **경로 · 키 이름**과 Secret **이름**만 있다. `secret_key` · DB 비밀번호는 kv에만 있고(운영자 블록 시드 — bootstrap 두 값은 G1 동안만 있었다 · §8), ESO가 만드는 Secret 2장에서
  env `secretKeyRef`로만 들어간다. 차트 Secret `authentik`에는 비밀 아닌 설정만 실린다(`authentik.secret_key` · `authentik.postgresql.password`를 두지 않는다 — 비운 값은 차트 Secret에서 빠진다 · 검사 15.4).
- **전역 `namespace:` 변환기 · `commonLabels`가 없다.** 순수 매니페스트는 각자 `metadata.namespace: identity`를 적는다(vault · reloader · cnpg-databases 선례).
- 로컬 재현(리뷰어용 — 차트 내려받기에 네트워크가 필요하다):
  ```bash
  kustomize build --enable-helm platform/authentik   # 문서 10(ConfigMap 3 · Deployment 2 · ExternalSecret 2 · Ingress 1 · Secret 1 · Service 1)
  bash tests/validate.sh                             # FAIL 0 · 검사 15 AK 그룹 PASS 한 줄
  ```
- **sync-wave 숫자는 여기 적지 않는다.** 정본은 계약 `gitops-repo.md` §sync-wave **단일 표**, 코드 사본은 `tests/validate.sh`의 `WAVE_TABLE` 하나뿐이다.
  매니페스트의 `argocd.argoproj.io/sync-wave` `"0"` · `"1"`은 **그 표의 숫자가 아니라** 이 Application 안의 리소스 적용 순서다(§1).
- 단계 이름(L1–L19 · 정리 LX0–LX11)은 모노레포 런북 `docs/runbooks/bootstrap.md` §3 T080과 설계 D9의 이름이다.

---

## 0. 선행 조건(G1 첫 배포 · 다시 설치의 머지 전 — 하나라도 미충족이면 머지하지 않는다)

이 표는 G1 첫 배포(이미 끝났다 — 그 뒤 정리 §8)와 다시 설치의 관문이다. **G2 PR-B의 관문은 §4다**(설계 D10) — PR-B는 이 표를 다시 보지 않고 P4의 차트 digest 재대조만 §4 관문 6으로 본다.
정리(§8) 뒤에는 P1의 기대 출력이 나오지 않는 것이 맞고(kv는 `secret_key`만 — P1 칸), P2 스냅샷 3종은 Authentik 차트(helmCharts 블록)를 건드리는 PR의 몫이다(PR 템플릿 — PR-B는 「해당 없음」).
판 올림은 §6이 P2 · P4를 가져다 쓴다.

| # | 전제 | 확인 |
|---|---|---|
| P1 | kv `platform/authentik` 세 키(`secret_key` · `bootstrap_password` · `bootstrap_token` — bootstrap 둘은 G2 전 정리까지 · §8) · `kv/platform/db/authentik/owner` 키 셋(이미 있음 — 2026-10-15) | 모노레포 블록 R → W → R(`specs/003-platform-foundation/design/t080-blocks/r1-kv-judge.ps1` · `w1-kv-seed.ps1` — 검토된 파일을 절대 경로로 실행) — 마지막 R의 출력 `r1=present(keys=bootstrap_password,bootstrap_token,secret_key, version=1)`. 값은 블록 W가 강한 무작위로 만든다(값 출력 0 · `secret_key`는 첫 설치 뒤 바꾸지 않는다). **정리(§8) 뒤 기대** = `r1=purged(keys=secret_key, version=<n+1>, destroyed=1-<n>)`(§8 LX10 — 2026-12-24 실측 version=2 · destroyed=1-1) — 이 상태에서 블록 W는 멈춘다(`absent`일 때만 쓴다 · 다시 설치는 §5 「bootstrap 정리는 되돌리지 않는다」 · 사람 판단) |
| P2 | 스냅샷 3종 | 블록 W **뒤** · **머지 전 24시간 안**: 운영자 `sudo /usr/local/bin/platform-backup.sh --pre-upgrade`(노드 A — K3s SQLite + Vault raft · exit 0) + CNPG 최근 성공 백업 ≤ 24h. 24시간을 넘기면 다시 뜬다 |
| P3 | 시각 · 재질문 조건 | **2026-12-18 10:00 KST 뒤**(차트 index `created` + 14일을 정시로 올림) · 일요일 03:00–05:00 · 02:00–02:45 KST 밖. 그 전에 2026.11.x 새 패치나 2026.11.0에 해당하는 GHSA가 나오면 머지하지 않고 사용자에게 다시 여쭌다(14일 숙성이 다시 시작될 수 있다) |
| P4 | 공급망 대조 | 이미지 digest 재조회 = `sha256:2621c13c611ef730d1c8bbc807bd4d7e2e786738347352f1c9cc05dcbd005398`(= `tests/validate.sh` `AK_IMAGE_PINS`의 2026.11.0 행 · kustomization `global.image.digest`) · 차트 index.yaml의 2026.11.0 digest 재대조 = `7717d892931d6fa94026e5b175efdfed37c502a5edacd9854d503eb0326ef360`(= `AK_CHART_PINS`의 2026.11.0 행 · kustomization 주석) · attestation **필수**: 운영자 `gh attestation verify oci://ghcr.io/goauthentik/server@sha256:2621c13c611ef730d1c8bbc807bd4d7e2e786738347352f1c9cc05dcbd005398 --repo goauthentik/authentik --signer-workflow goauthentik/authentik/.github/workflows/release-publish.yml --source-ref refs/tags/version/2026.11.0 --deny-self-hosted-runners` — 실패하면 머지하지 않는다(이 digest의 attestation 실재는 이 명령이 처음 잰다). 같은 subject 이름(`ghcr.io/goauthentik/server`)에 distroless 변형 digest가 하나 더 있다 — 명령의 digest는 `AK_IMAGE_PINS`의 2026.11.0 값만 쓰고, 다른 digest의 통과를 이 판의 통과로 읽지 않는다. 플래그는 gh 2.93.0 원문으로 확인했다 — 운영자 `gh --version`이 다르면 그 판의 `--help`로 확인한다 |
| P5 | 머지 뒤 1시간 agent-view 창(np-7 — 이벤트 TTL 1h) | 머지 시각에 agent-view 창이 열려 있다 |

---

## 1. 첫 배포 순서 · 증상표

순서: wave `"0"`(ES 2(G1 첫 배포는 3) · CM 3 · 차트 Secret `authentik` · Service `authentik-server` · Ingress `authentik`(G2 — PR-B · G1 첫 배포에는 없었다)) → wave `"1"`(Deployment `authentik-server` · `authentik-worker`). ES가 SecretSynced(Healthy)여야 wave `"1"`이
적용된다 — 두 Deployment의 리소스 wave `"1"`은 values `global.deploymentAnnotations`에서 온다(차트 Secret · Service · CM · Ingress는 wave 표시 없음 또는 `"0"`).

첫 배포(G1):

| 증상 | 원인 | 대응 |
|---|---|---|
| ES `SecretSyncedError` · sync Failed | kv 시드 없음(P1) | 시드(블록 R → W → R) → 운영자(관리자 kubeconfig)가 ES에 `force-sync` 어노테이션 → retry를 다 썼으면 전체 수동 Sync(`platform/kafka-topics/README.md` §1 증상표 첫 행과 같은 절차) |
| worker `FailedMount` | 블루프린트 CM 이름(values `blueprints.configMaps` ↔ `configmaps-blueprints.yaml`) 불일치 · CM 없음 — `optional`이 없다 | 이름을 맞춘다(검사 15.9 · 15.13이 CI에서 먼저 잡는다) |
| `CreateContainerConfigError` | env `secretKeyRef`의 Secret 이름 · 키가 없다(ES 미동기 · 이름 · 키 오타) | ES 상태 · `target.name` · `data[].secretKey` 확인(검사 15.4 ③ · ⑧) |
| CrashLoop + 로그 `certificate verify failed` | CA 마운트(`/etc/pg` ← Secret `pg-main-ca`) · DB host SAN(`pg-main-rw.data.svc`) | `pg-main-ca` 미러(`platform/kafka-topics`) · host 값 확인 — `verify-full`을 낮추지 않는다 |
| CrashLoop + 로그 `No base URL is configured` | Setup이 끝났는데 설정 `base_url`이 비었다 — 2026.11.0은 이때 기동을 거부한다(Authentik 2026.11 `core/setup/signals.py`:63–67). 기동 때 DB 값이 비어 있으면 env `AUTHENTIK_WEB__BASE_URL`이 채운다(UI 값 우선) | `AUTHENTIK_WEB__BASE_URL`(values `global.env`)을 지우지 않는다 — 지워졌으면 되돌리고, 그 밖이면 멈추고 사용자 판단 |
| startupProbe 실패 반복(재시작) | 첫 migrate가 길다(설계 C-27) | **값을 바꾸기 전에 멈춘다** — 로그 패턴 · 재시작 수 · 시각을 모아 사용자 판단(U-2) |
| PodSecurity 위반 이벤트 | securityContext 4항목(`runAsNonRoot` · `allowPrivilegeEscalation: false` · `capabilities.drop [ALL]` · `seccompProfile RuntimeDefault`) 누락 | values 확인(검사 15.3) |
| worker 로그 `Instance is already setup, skipping` 또는 블록 S0 `STOP oobe-preempted?` | OOBE 선점 — 선점이 있어도 bootstrap 토큰은 블루프린트 발견 경로로 생길 수 있다. akadmin `login` 이벤트 신호는 운영자의 첫 UI 로그인 전에만 판정한다 — UI에 들어간 뒤의 S0는 `$env:JT_S0_UI_LOGGED_IN='1'`로 돌리고 그 수는 정보로만 본다 | 멈추고 사용자 판단 |
| `HEAD /setup` = 200(블록 V `g1` Setup 판정) | Setup 플래그 캐시는 프로세스별이고 시간 상한이 없다 — 첫 Setup 직후의 프로세스가 옛 값을 볼 수 있다 | 한 번이면 ≥ 20 s 뒤 다시 본다(블록 V가 한다). 그래도 200이면 STOP — 멈추고 사용자 판단 |
| 블록 S0 · S1 `STOP token-unrecognized`(정리 LX6 전) | 401 · 403(토큰 미인식 — S0 version GET은 403 전부 · S1은 `detail` = `Token invalid/expired`) — bootstrap 미적용 · 토큰 불일치 · akadmin 비활성 | 멈추고 사용자 판단 |

위 표의 증상은 모두 **G2 금지**다 — 보안 사건 여부와 재설치는 사용자 판단이다.

bootstrap 정리(§8 — LX0–LX11) 중:

| 증상 | 원인 | 대응 |
|---|---|---|
| 정리 PR 머지 뒤 동기화 **전체**가 `waiting for pruning confirmation of …/authentik-bootstrap`에서 멈춘다(worker도 미적용) | Application `syncOptions` `Prune=confirm` — git에서 뺀 객체가 하나라도 prune 대기면 그 동기화 전체가 확인을 기다린다(2026-12-24 PR-D LX2 실측 · 이전 문구 「Application `OutOfSync`(ES `authentik-bootstrap` 하나) — `prune: false` — git에서 뺀 ES가 클러스터에 남는다(기대)」는 설계 가정이었고 틀렸다) | 사람 판단으로 Application에 `argocd.argoproj.io/deletion-approved` 주석(그때 사용자 결정 A — worker 롤아웃 · `prune: false`라 prune 0 · selfHeal 새 op는 같은 메시지로 다시 대기) → LX4에서 운영자가 ES를 지우면 `Synced` · `Healthy`(§8) |
| ES가 `property not found`로 `SecretSyncedError` | Vault 키를 ES보다 먼저 지웠다(순서 위반) | 멈추고 사용자 판단 |
| LX6 뒤 블록 S0 · S1 `STOP token-unrecognized` | 정리가 bootstrap 토큰을 지웠다(**기대** — 보안 사건 아님) | S0 = L9 · LX5 · S1 = L9 · RV = L11 · LX7에서만 쓴다(§3) — LX6 뒤에는 S0 · S1을 돌리지 않는다 |
| LX8 psql `changed_after_revoke` = `f` | LX7(비밀번호 교체)이 끝나지 않았거나 LX6보다 먼저 했다 | LX7부터 다시(`revoked-at`이 ` (client-clock)`이면 PC 시계도 본다 · 사람 판단) — Vault 정리(LX9) · G2 금지 |
| LX8 psql `akadmin_sessions` > 0 | akadmin UI 세션 행이 남았다 — 2026.11.0은 UI 로그아웃 뒤에도 세션 행을 지우지 않는다(2026-12-24 PR-D LX8 실측: LX7의 사생활 창 · 원래 창을 로그아웃한 뒤 `akadmin_sessions` = `2`) | port-forward UI에 보통 창으로 akadmin 로그인 → 관리 인터페이스 → 디렉터리 → 사용자 → akadmin → 「Sessions」 탭에서 세션을 **모두** 지운다(지금 세션은 마지막 — 그 창은 로그아웃 상태가 된다) → LX8 다시(`0` 확인 — 2026-12-24 다시 친 LX8 = `t` · `0` · `0`). 그 전까지 Vault 정리(LX9) · G2 금지. (T081 정정 2026-12-30 — 모노레포 런북 `docs/runbooks/bootstrap.md` §3 T080 LX7 행(T080 보정 2026-12-24)과 같은 뜻 · 이전 문구: 원인 칸 「로그아웃하지 않은 akadmin UI 세션이 남았다」 · 대응 칸 「UI에서 로그아웃하거나(LX7의 사생활 창 · 원래 창 둘 다) 관리 인터페이스 akadmin → 「Credentials / Tokens」 → 「Sessions」(또는 사용자 목록에서 akadmin을 골라 「Revoke Sessions」)에서 그 세션을 지운다 — 그 화면에 들어간 로그인도 세션 하나를 만드니 끝에 로그아웃한 뒤 LX8 다시. …」) |
| LX8 psql `bootstrap_tokens` ≥ 1 | bootstrap 토큰 행이 남았다 — 블록 X의 403이 비활성 사용자 꼴이었거나 bootstrap 재적용으로 다시 생겼다 | STOP — 멈추고 사용자(보안 사건 여부는 사용자 판단 · §8 6). 그 전까지 Vault 정리(LX9) · G2 금지 |
| LX9 뒤 블록 RV `rv=FAIL read` | Vault에 bootstrap 값이 없다(**기대**) | 정리 뒤 관리 UI는 운영자 비밀번호 관리자의 새 값으로 들어간다(§8) — RV를 쓰지 않는다 |

**기대** 행 밖은 정리를 멈추고(다음 LX로 가지 않는다) 사용자 판단이다 — G2 금지.

G2 뒤:

| 증상 | 원인 | 대응 |
|---|---|---|
| `HEAD https://auth.joshuatech.dev/setup` ≠ 503 또는 `GET /`의 Location = `/setup` | Authentik이 빈 DB로 떠 OOBE(`/if/flow/initial-setup/`)가 **공개 호스트**에 열렸다 — 정리 뒤에는 bootstrap env가 없다 | **곧바로 공개 경로를 닫는다**(§5 「공개 경로 닫기」 1 · 2 — 운영자가 Cloudflare 대시보드에서 WAF 사용자 정의 규칙 `(http.host wildcard "auth.joshuatech.dev*")`(대소문자 · 끝 점 · 포트 꼴 포함) · 동작 Block → 익명 `HEAD https://auth.joshuatech.dev/setup`과 끝 점 Host 꼴 `HEAD https://auth.joshuatech.dev./setup`이 둘 다 403(`cf-mitigated: challenge` 아님) 확인 · 그 규칙은 OpenTofu 소유 entrypoint에 더하는 것이라 그 규칙이 있는 동안 모노레포 `infra/cloudflare`를 apply하지 않는다 — §5 「공개 경로 닫기」 4)(T081 정정 2026-12-30 — 이전 문구 「(§5 「공개 경로 닫기」 1 · 2 — 운영자가 Cloudflare 대시보드에서 WAF 사용자 정의 규칙 `(http.host eq "auth.joshuatech.dev")` · 동작 Block → 익명 `HEAD https://auth.joshuatech.dev/setup` = 403(`cf-mitigated: challenge` 아님) 확인)」). `kubectl delete ingress`부터 하지 않는다 — `ingress.yaml`이 git에 있는 동안 Application의 selfHeal이 곧바로 되살린다(Ingress는 제거 PR 머지 뒤에만 지운다 — §5 「공개 경로 닫기」 3). 그 뒤 사용자 판단(보안 사건 여부 · 먼저 마친 쪽이 akadmin을 가진다 · Ingress까지 없앨지 — §5 「공개 경로 닫기」 3) |

---

## 2. values 대조(렌더 결과에서)

차트에 `values.schema.json`이 없어 하위 키 오타가 조용히 무시되고 렌더는 성공한다 — 방어는 **렌더**를 보는 검사 15 AK(`tests/validate.sh` · 계약 「(T080)」 줄이 정본 · 코드 상수 `AK_*`는 그
사본)다. 기록값 셋(`AK_CHART_PINS` · `AK_IMAGE_PINS` · `AK_CHART_SECRET_KEYS`)만 계약 밖이다(§6).

| id | 보는 것 |
|---|---|
| 15.0 AK-render | 렌더 있음(차트 가드 · 허용 목록 차단 = FAIL) · Deployment `authentik-server` · `authentik-worker` 정확히 하나씩 · 차트 tgz sha256 = `AK_CHART_PINS`의 그 판 값 |
| 15.1 AK-svc | 렌더의 모든 Service: type ClusterIP(빈 값 포함) · `externalIPs` · `loadBalancerIP` · `loadBalancerSourceRanges` · `externalTrafficPolicy` · `nodePort` 0 / `authentik-server` 포트 = 정확히 {`http` 9000 → 9000, `https` 443 → 9443} |
| 15.2 AK-sa | ServiceAccount · Role · RoleBinding · ClusterRole · ClusterRoleBinding 0 · 두 Deployment `automountServiceAccountToken: false` · `serviceAccountName`은 없거나 `default` |
| 15.3 AK-psa | 파드 · 컨테이너 securityContext 4항목 · `privileged` · `capabilities.add` 0 · host 이름공간 · `hostPort` 0 · 컨테이너 꼴(Deployment마다 주 컨테이너 하나 · initContainers 0 · `command` 0 · `args` = [`server`] / [`worker`]) · `lifecycle` 0 · 프로브 처리기 = `AK_PROBES` |
| 15.4 AK-secret | 차트 Secret 키 = `AK_CHART_SECRET_KEYS`의 그 판 행(deny 낱말 0 · `stringData` 0) · 이름에 `SECRET_KEY` · `PASSWORD` · `TOKEN`이 든 env = `secretKeyRef`만(`optional` ≠ true) · 짝 = `AK_ENV_REFS` · 필수 둘 정확히 한 번 · `envFrom` = [secretRef `authentik`] · ConfigMap 키 deny 낱말 0 · bootstrap 단계(`worker-only` = worker만) · ES 내용 = `AK_ES_DATA`(`spec.target` 키 = {`creationPolicy`, `name`} · `Owner` · `dataFrom` · `template` 0) |
| 15.5 AK-image | image = `ghcr.io/goauthentik/server:<판>@sha256:<64 hex>` · 판 = `helm.sh/chart` 라벨 = kustomization `version` · digest = `AK_IMAGE_PINS` |
| 15.6 AK-env | `AUTHENTIK_POSTGRESQL__SSLMODE` `verify-full` · `AUTHENTIK_POSTGRESQL__SSLROOTCERT` `/etc/pg/ca.crt` · `AUTHENTIK_OUTPOSTS__DISCOVER` `"false"` 정확히 한 번씩 · `CONN_OPTIONS` 0 · `/etc/pg` ← `pg-main-ca`(ro) · env 이름 집합 = `AK_ENV_NAMES`(+ worker `AK_BOOTSTRAP_ENV`) |
| 15.7 AK-node | `nodeSelector` = 정확히 {`role: platform`} |
| 15.8 AK-reload | Deployment 어노테이션 `reloader.stakater.com/auto: "true"` · `argocd.argoproj.io/sync-wave: "1"` |
| 15.9 AK-bp | worker `configMap` 볼륨의 ConfigMap이 같은 렌더에 있다 |
| 15.10 AK-objects | 객체 (group, kind, ns, 이름) = `AK_OBJECTS`(단계 표식별) · 모든 객체 ns `identity` · 그 밖 객체 0 · Ingress 꼴(G2) |
| 15.11 AK-consumer | 저장소 전체: `vault-platform` ES가 `platform/authentik`(· 그 아래)을 읽는 자리 = 이 디렉터리만 · `platform/db/authentik/owner` = {`platform/cnpg-databases`, 이 디렉터리}만 · `dataFrom`으로 잡기 0 · 키 마디(빈 마디 · `.` · `..`) 0 |
| 15.12 AK-res | replicas 1 · requests = {cpu `100m`, memory `512Mi`} · limits = {memory `1Gi`(server) · `1536Mi`(worker)} · CPU limit 0 |
| 15.13 AK-vol | 볼륨 · 마운트 = `AK_MOUNTS`(subPath 0 · 그 밖 0) |

**15 AK가 보지 않는 것**(받아들인 잔여 — **PR 리뷰가 막는다**):

- **파드 spec의 그 밖 키** — `hostAliases` · `dnsPolicy` / `dnsConfig` · `priorityClassName` · `runtimeClassName` · `tolerations` · `schedulerName` 등. 15.x는 정해진 필드(securityContext ·
  host 이름공간 · 컨테이너 꼴 · 프로브 · 볼륨 · nodeSelector · SA)만 보고 파드 spec 키를 정확 집합으로 묶지 않는다 — 차트 값이나 kustomize 패치로 더해도 검사 15가 반응하지 않는다.
  NetworkPolicy(외부 53 · 외부 5432 없음)와 `verify-full`이 `hostAliases` · `dnsConfig` 우회 일부를 막지만, `priorityClassName`은 노드 A에서 다른 파드를 선점할 수 있다.
- **env 리터럴 값** — `AUTHENTIK_WEB__BASE_URL` · `AUTHENTIK_DISABLE_STARTUP_ANALYTICS`. 15.6은 env 이름 집합과 값 셋(`SSLMODE` · `SSLROOTCERT` · `DISCOVER`)만 본다.
- **차트 Secret 값** — 오류 보고(`AUTHENTIK_ERROR_REPORTING__ENABLED`) · PII 전송(`AUTHENTIK_ERROR_REPORTING__SEND_PII`) 등. 15.4는 차트 Secret의 키 이름 집합만 본다.

이 값 · 키를 바꾸는 PR은 리뷰어가 렌더(아래 체크리스트)에서 직접 본다. 값 · 키 고정(계약 「(T080)」 줄 ③ · ④ · ⑥)은 T116 경화 후보로 넘긴다 — 계약을 먼저 고친 뒤 검사 상수 · 사례를 더한다.

손 대조 체크리스트(렌더 결과에서 — yq v4 · 문서마다 한 줄 · 고르지 않은 문서는 빈 줄):

```bash
R=$(mktemp); kustomize build --enable-helm platform/authentik > "$R"
yq 'select(.kind == "Deployment") | [.metadata.name, .spec.template.spec.containers[0].image] | join(" ")' "$R"                                   # 이미지 = :2026.11.0@sha256:2621c13c…
yq 'select(.kind == "Service") | [.metadata.name, (.spec.type // "-"), (.spec.ports | to_json(0))] | join(" ")' "$R"                               # Service type · 포트
yq 'select(.kind == "Deployment") | [.metadata.name, (.spec.template.spec.automountServiceAccountToken | tostring), (.spec.template.spec.serviceAccountName // "-")] | join(" ")' "$R"   # automount
yq 'select(.kind == "Deployment") | [.metadata.name, (.spec.template.spec.securityContext | to_json(0)), (.spec.template.spec.containers[0].securityContext | to_json(0))] | join(" ")' "$R"   # securityContext
yq 'select(.kind == "Deployment") | [.metadata.name, ([.spec.template.spec.containers[0].env[].name] | join(",")), (.spec.template.spec.containers[0].envFrom | to_json(0))] | join(" ")' "$R"   # env 이름 · envFrom
yq 'select(.kind == "Deployment") | [.metadata.name, (.spec.template.spec.volumes | to_json(0)), (.spec.template.spec.containers[0].volumeMounts | to_json(0))] | join(" ")' "$R"   # 볼륨 · 마운트
yq 'select(.kind == "Deployment") | [.metadata.name, (.metadata.annotations | to_json(0)), (.spec.template.spec.nodeSelector | to_json(0))] | join(" ")' "$R"   # 어노테이션 · nodeSelector
yq 'select(.kind == "Deployment") | [.metadata.name, (.spec.replicas | tostring), (.spec.template.spec.containers[0].resources | to_json(0))] | join(" ")' "$R"   # replicas · resources
```

---

## 3. G1 운영자 설정(G1 머지 · 점검 뒤)

블록 S0(`pre`) → 블록 S1 → 블록 S0(`post`) — 모노레포 `specs/003-platform-foundation/design/t080-blocks/s0-settings-judge.ps1` · `s1-settings-apply.ps1`(절차 = 모노레포 런북
`docs/runbooks/bootstrap.md` §3 T080):

- S1이 `PATCH /api/v3/admin/settings/` — 이벤트 보존 90일 · Avatars `initials` · Impersonation 끔 · Base URL 확인(비었으면 `base_url`). S0는 앞뒤로 판정만 한다(쓰기 0).
- 자격 = bootstrap 토큰(Vault에서 블록 메모리로 · 값 출력 0).
- 선택: UI port-forward로 akadmin TOTP 등록 — `kubectl -n identity port-forward --address 127.0.0.1 svc/authentik-server <port>:9000`. 비밀번호는 모노레포 블록 RV `rv1-pw-reveal.ps1`이
  클립보드에 잠시 올린다(화면 · 기록 0). 브라우저의 비밀번호 저장 제안은 거절한다(L11 · LX7 · 정리 뒤 로그인 공통 — 받으면 브라우저가 둘째 사본이 된다). 끝나면 UI에서 로그아웃한다.
  정리(§8)의 LX6 전에 이 port-forward 로그인을 한 번은 해 둔다(VD-T080-pf — LX6 뒤 관리 길은 port-forward UI뿐이다).
- 블록마다 쓰는 단계: **S0 = L9 · LX5 · S1 = L9 · RV = L11 · LX7.** 정리(§8)가 bootstrap 토큰을 지운 뒤(LX6)에는 S0 · S1은 `STOP token-unrecognized`가 기대이고(돌리지 않는다),
  RV는 LX7(옛 비밀번호로 UI에 들어가 akadmin 비밀번호를 바꾼다)에 한 번 더 쓰며 Vault 정리(LX9) 뒤에는 `rv=FAIL read`가 기대다.

---

## 4. G2 공개(`auth.joshuatech.dev` — PR-B)

G2 = `ingress.yaml`(Ingress `authentik` · 엔트리포인트 `websecure` · 경로 `/` Prefix 하나 · 백엔드 `authentik-server` 포트 이름 `http`)과 kustomization `resources` 한 줄을 더한 PR-B다.
PR-B 트리는 정리 PR(PR-D) 머지 뒤의 main에서 만들었다 — 단계 `g2 · none`(`AK_INGRESS_PHASE='g2'` · `AK_BOOTSTRAP_PHASE='none'` — `none`은 정리 PR이 이미 바꿨고 PR-B는
`AK_INGRESS_PHASE`만 바꿨다) · 객체 10(정리 뒤 9 + Ingress `authentik`). Application이 automated라 **PR-B 머지 = 공개다** — 그래서 관문은 머지 전에 모두 본다.

- 관문(모두 충족해야 PR-B를 머지한다 — 설계 D10 · 컨트롤러 판정(L13) 뒤 운영자가 머지한다 · §0 표는 G1 첫 배포 · 다시 설치 몫이라 PR-B는 아래 일곱만 본다 — §0 머리):
  아래 일곱은 설계 D10 1–8의 요약이다(정본 = 설계 D10 · 컨트롤러 L13 판정 — D10-3은 3에 · D10-4는 4에 · D10-8은 3에 담았다).
  1. 라이브 Traefik ≥ 3.7.18 — 셋을 함께 본다: Deployment `kube-system/traefik`의 `.status.observedGeneration` = `.metadata.generation` · `updatedReplicas` = `replicas` =
     `availableReplicas` · 실행 파드(그 Deployment selector로 고른 파드)의 판(`containerStatuses[].image` 태그) ≥ 3.7.18. 롤아웃 중이거나 종료 중인 파드가 있으면 기다리고, 판 미달이면 멈춘다.
  2. G1 점검 통과 — OOBE 닫힘(블록 V `g1` Setup 판정) · 보존 90일 · DB TLS `verify-full` · K8s 통합 꺼짐.
  3. **bootstrap 정리 끝**(§8 — 정리 PR 머지 · ES `authentik-bootstrap` · Secret 부재 · bootstrap 토큰 거부 · akadmin 새 비밀번호(LX7 — 운영자 비밀번호 관리자의 생성기 값 ·
     무작위 48자 이상 · 사본 = 그 항목 하나 — 설계 D10-3) · kv 두 키 부재 — LX 끝 줄이 모두 PASS — 설계 D10-8).
     **정리 전에는 PR-B를 머지하지 않는다.**
  4. 모노레포 계약 커밋 ① · ①′ · ②-D push 끝 · 커밋 ②′의 단계 표식 `g2`(계약 「(T080)」 줄 → `tests/validate.sh` `AK_INGRESS_PHASE='g2'` — 계약 먼저)가 PR-B보다 먼저 push됐다 ·
     ②′가 identity 하네스를 바꿨으므로 짝 하네스 × 2 초록(설계 D10-4 · D12).
  5. PR-B CI 초록(자기검사 포함 — `tests/validate.sh`가 바뀐다) · 렌더 코멘트 = `platform/authentik` Ingress 1 추가뿐 · PR 템플릿 스냅샷 「해당 없음 — helmCharts 블록 불변」.
  6. 차트 index.yaml의 2026.11.0 digest 재대조 = `7717d892931d6fa94026e5b175efdfed37c502a5edacd9854d503eb0326ef360`(§0 P4 — 같은 판 재푸시 탐지).
  7. G1 뒤 새 Authentik 판(2026.11.x) · 해당 GHSA가 나왔으면 머지 전에 사용자에게 알린다(판 올림은 별도 PR — §6).
- 공개 뒤 확인(익명 공개 요청 — 블록 V `g2`): `GET /` 302(Location ≠ `/setup`) · `HEAD /setup` 503 · `/if/admin/` 엣지 302(Access 앱 `auth-admin`) · `/-/health/live/` 200 · 52x 0.
  `HEAD /setup` ≠ 503이거나 `GET /`의 Location = `/setup`이면 §1 「G2 뒤」 표대로 곧바로 공개 경로를 닫는다(§5 「공개 경로 닫기」).
- 엣지 생존 판정 문구 변경(W-14 — `platform/traefik/README.md`와 같은 PR · 같은 날): G2 뒤 `auth.joshuatech.dev`는 Traefik 404(라우터 없음)가 아니라 Authentik이 답한다(`/` 302 ·
  `/-/health/live/` 200 · 모르는 경로 = Authentik 404). 그래서 엣지 생존 판정은 「오리진이 만든 응답(200 · 302 · Authentik 404) · 52x 아님」이다(`platform/traefik/README.md` §3 ④ · §5 ·
  §9.2 D5(ii) ② · ④ — 302는 `Location`이 Access(`*.cloudflareaccess.com`)가 아닐 때만 오리진 응답이다 · 같은 문서 머리 메모).

---

## 5. 되돌리기

Application `platform-authentik`은 `automated: {prune: false, selfHeal: true}`다 — revert 머지는 객체를 지우지 않고, git에 남아 있는 객체를 손으로 지우면 selfHeal이 곧바로 되살린다
(`platform/cnpg-cluster/README.md` §5와 같은 원리). 그래서 손으로 지우는 일은 늘 그 객체를 git에서 뺀 PR을 머지한 **뒤**다.

**공개 경로 닫기**(G2 뒤 · 순서 고정):

1. 운영자가 Cloudflare 대시보드에서 존 `joshuatech.dev`의 WAF 사용자 정의 규칙(단계 `http_request_firewall_custom`) 하나를 그 단계의 존 entrypoint에 **더한다** — 식
   `(http.host wildcard "auth.joshuatech.dev*")` · 동작 **Block** · 그 entrypoint에 이미 있는 규칙(`auth_block_encoded_path_separators` — OpenTofu 소유 · 4)은 건드리지 않는다.
   호스트 조건은 그 규칙과 같은 꼴이다 — wildcard는 대소문자를 무시하고 끝 점(`auth.joshuatech.dev.`) · 포트 꼴까지 덮는다(모노레포 계약 hna:45 · `infra/cloudflare/security.tf`).
   끝 점 Host 요청은 엣지를 지나 Authentik에 닿는다(2026-12-28 컨트롤러 익명 GET — `/` 302 `/flows/…` · 모노레포 build-notes 「T080 결과」 〔80-22〕) — `eq` 꼴이 그 요청까지
   막는지는 미실측이라 쓰지 않는다 · 이 단계가 Free에서 wildcard를 받는 것은 2026-12-28 L18b apply가 보였다.
   즉시 닫히고 코드 변경이 없는 길이다(`auth` DNS 레코드 · Access 앱 `auth-admin` · Rate Limiting 규칙은 OpenTofu 소유라 대시보드에서 바꿔도 다음 `tofu apply`가
   되돌린다 · 새 Access 앱은 응답이 로그인 리다이렉트라 닫힘 확인이 덜 곧다 · `auth.`는 터널 호스트가 아니다). 이 단계의 entrypoint도 OpenTofu 소유라 이 비상 규칙이 있는 동안은
   모노레포 `infra/cloudflare`를 apply하지 않는다(4). 그동안 `auth.` 전부가 닫힌다(로그인 · OIDC discovery 포함 — 의도).
   (T081 정정 2026-12-30 — 2026-12-28 L18b apply부터 이 단계의 entrypoint를 OpenTofu가 소유한다(4) · 식의 호스트 조건을 `eq`에서
   `auth_block_encoded_path_separators`와 같은 wildcard 꼴로 바꿨다(모노레포 런북 `docs/runbooks/bootstrap.md` §3 T080 공개 OOBE 증상 행 ①과 같은 글) · 이전 문구
   「하나를 만든다 — 식 `(http.host eq "auth.joshuatech.dev")` ·
   동작 **Block**. 즉시 닫히고 OpenTofu와 가장 덜 묶인 길이다(`auth` DNS 레코드 · …)」)
2. 닫힘 확인(공개 요청으로만 — 블록 V `g1`의 Setup 판정은 port-forward라 공개 쪽을 보지 못한다): 익명 `HEAD https://auth.joshuatech.dev/setup`(자격 헤더 0)이 403이고
   `cf-mitigated: challenge`가 아니다(그 값이면 챌린지라 닫힌 것이 아니다 — 동작을 Block으로) · 같은 꼴 `GET https://auth.joshuatech.dev/-/health/live/`도 403(Authentik이면 `/setup`
   503 · 200 · health 200) · 끝 점 Host 꼴 하나(`HEAD https://auth.joshuatech.dev./setup`)도 403 — 보낸 요청의 Host에 끝 점이 남았는지 함께 본다(도구가 끝 점을 지우면
   표준 꼴과 같은 표본이다 · 추론) · 대시보드 Security → Events에 그 규칙의 Block이 보인다. Block 응답의 헤더 꼴 · 응답 코드 · 전파 시간은 라이브 미실측이다 — 첫 사용 때
   기록한다. (T081 보정 2026-12-30 — 끝 점 Host 표본 · 1의 호스트 조건과 짝 · 모노레포 런북 같은 행 ②)
3. Ingress까지 없앨 때만(G2 되돌리기): 계약 「(T080)」 줄의 Ingress 단계를 `g1`로 먼저 고치고(이전 문구를 남긴다 · 오래 닫으면 hna:25 공개 경로 문장도 같은 커밋) gitops PR(PR-B의 역 —
   `tests/validate.sh`의 `AK_INGRESS_PHASE='g1'` · 머리 표 한 줄 · `ingress.yaml` 삭제 · kustomization `resources` 한 줄 삭제 · 이 README §4 · §5 · `platform/traefik/README.md` 엣지 판정
   문구(W-14 — G1 꼴 `auth` 404로))을 머지한 **뒤에** `kubectl --kubeconfig <관리자 kubeconfig> -n identity delete ingress authentik`(prune false라 머지만으로는 남고, git에 없으면
   selfHeal이 되살리지 않는다 → Application Synced · 공개 응답은 Traefik 404 — G1과 같다). 역 PR 머지와 `kubectl delete` 사이에는 동기화가
   `waiting for pruning confirmation of …/authentik`(Ingress)에서 멈추는 것이 **기대**다 — Application `Prune=confirm`(§1 정리 표 첫 행 · PR-D LX2 실측 2026-12-24). 그 PR의
   배포 쪽 변경은 Ingress 삭제뿐이라 멈춰도 놓치는 적용이 없고, `kubectl delete`로 prune 대기 객체가 없어지면 풀린다(PR-D LX4 꼴 — 삭제 뒤 `Synced` · `Healthy`). `deletion-approved`
   주석은 쓰지 않는다(`prune: false`라 주석을 달아도 Ingress는 지워지지 않는다).
4. 1의 비상 규칙은 OpenTofu가 소유한 entrypoint 안에 들어간다 — 모노레포 `infra/cloudflare/security.tf`의 `cloudflare_ruleset.waf_custom`(룰셋 `joshuatech-waf-custom` · 규칙
   `auth_block_encoded_path_separators` — `auth.` 경로의 `%2F` · `%5C` · `%3B` · `;` = 엣지 403)이 단계 `http_request_firewall_custom`의 존 entrypoint를 통째로 소유한다(2026-12-28
   L18b apply부터 · 모노레포 계약 `hostnames-and-access.md` 「auth-admin」 항목의 「(T080 보정 2026-12-28 ②)」 — hna:45). 그래서 비상 규칙이 있는 동안 `tofu -chdir=infra/cloudflare plan`에는
   `cloudflare_ruleset.waf_custom` 제자리 변경(비상 규칙을 지우는 drift)이 보이고, apply하면 비상 규칙이 지워져 공개 경로가 다시 열린다 — **그동안 그 스택은 apply하지 않는다**
   (비상 규칙을 지운 뒤, 또는 계약을 먼저 고쳐 코드로 옮긴 뒤). 만든 · 지운 시각과 규칙 이름 · 닫힘 확인 응답을 모노레포 런북 §4 T080 기록 칸에 적고, 다시 열 때(블록 V `g1`
   Setup 판정 503 뒤) 또는 3 뒤에 대시보드에서 **비상 규칙 하나만** 지운다 — `auth_block_encoded_path_separators`(OpenTofu 소유)는 그대로 두고, 그 뒤 `infra/cloudflare` plan에
   `waf_custom` 변경이 없어야 한다.
   (T081 정정 2026-12-30 — 모노레포 계약 hna:45 「(T080 보정 2026-12-28 ②)」 · 런북 `docs/runbooks/bootstrap.md` §3 T080 공개 OOBE 증상 행과 같은 뜻으로 맞췄다(이 정정 전에는 그 런북 행을 따랐다 —
   모노레포 build-notes 「T080 결과」 인계) · 이전 문구 「규칙은 OpenTofu 밖이다 — 모노레포 `infra/cloudflare`는 그 단계를 선언하지 않아(`security.tf`는 `http_ratelimit` ·
   `http_request_firewall_managed`만) `tofu plan` · `apply`가 보지도 지우지도 않는다. … 대시보드에서 지운다 — OpenTofu로 옮기지 않는다(그 단계의 entrypoint 전체를 소유하게 되고
   import가 먼저 든다).」)

- **G2만**: 위 「공개 경로 닫기」 1–4.
- **전체**: (G2 뒤라면 「공개 경로 닫기」 1 · 2 먼저) → 전체 revert 머지 **뒤에**(git에 남은 채 지우면 selfHeal이 되살린다) Ingress(있으면) → Deployment 둘 → ES 둘(Secret이 GC된다 —
  LX4 전이면 클러스터에 남은 `authentik-bootstrap`까지 · §8) → CM 셋 · 차트 Secret · Service → 「공개 경로 닫기」 4(Ingress가 없어진 뒤). PVC 없음. 그 사이 동기화가
  `waiting for pruning confirmation`에서 멈추는 것도 기대다(`Prune=confirm` — 위 3과 같다 · 손으로 다 지우면 prune 대기 객체가 없어져 풀린다 — 추론 · PR-D LX4의 한 객체 실측을 넓힌 것).
- **bootstrap 정리는 되돌리지 않는다.** 다시 설치할 때 bootstrap이 필요하면 계약 「(T080)」 줄을 `worker-only`로 먼저 고치고 새 값으로 시드한 뒤 정리 PR의 역(worker env 셋 · ES
  `authentik-bootstrap` · `AK_BOOTSTRAP_PHASE='worker-only'`)을 머지한다 — kustomization 주석 「다시 넣지 않는다」의 유일한 예외다(블록 W는 `absent`일 때만 쓴다 — 정리 뒤 kv는
  `secret_key`만이라 W가 멈춘다 · 사람 판단).
- DB `authentik`은 retain(`platform/cnpg-databases`) — **지우지 않는다**(지우면 모든 `sub`가 바뀐다 — TenantMembership 고아 · ADR 0007:30). 다시 설치하면 같은 `secret_key`를 쓴다.
- **빈 DB 갈래**: DB `authentik`를 비우거나 새로 만들거나 정리 · bootstrap 이전 시점으로 되돌리는 모든 갈래는 **먼저 공개 경로를 닫는다**(「공개 경로 닫기」 1 · 2 — DB 일을 하기 전에 ·
  3은 하지 않아도 된다. 다만 1 · 2의 닫힘은 우리 존을 지나는 길 기준이다 — 계정 교차 우회(hna:100 — AOP CA는 모든 Cloudflare 계정이 공유해 「우리 존에서 왔다」를 보증하지 않는다 ·
  받아들인 잔여)는 3(Ingress 제거)만 닫는다 · 작업이 길면 3은 사용자 판단 · 다른 계정이 그 Host로 오리진에 닿는 실현성은 미확인(추론)). 정리 뒤에는 bootstrap env가 없어 빈 DB면 Setup이
  거짓이고 akadmin에 쓸 수 있는 비밀번호가 없어 OOBE(`/if/flow/initial-setup/`)가 열린다. 다시 열기 전에 새 bootstrap 절차(사람 판단 · 계약 줄 `worker-only` 먼저) 또는 port-forward로
  운영자가 OOBE를 마치고, 블록 V `g1`의 Setup 판정(`HEAD /setup` 503)을 본 뒤 「공개 경로 닫기」 4로 규칙을 지운다(그 뒤 공개 `HEAD /setup` 503).
- **K3s 번들 갈래**: 정리 이전 **K3s 번들**을 복원하면 정리 PR 전 worker(bootstrap env) · ES · Secret `authentik-bootstrap`이 되살아나 재적용이 지운 토큰을 같은 키로 다시 만든다(DB를
  복원하지 않아도) — ES를 지우고(§8 LX4 꼴) 토큰을 관리 UI(새 비밀번호) 또는 복구 링크로 지운 뒤 블록 V `x`(설계 §5-2 7).

---

## 6. 판 올림 · 긴급 패치

판 올림 체크리스트(하나의 PR · FR-048 창):

1. 차트 `version` = `global.image.tag`(같은 판).
2. 이미지 digest 재조회 → `global.image.digest` + `tests/validate.sh` `AK_IMAGE_PINS`에 새 판 한 줄(검사 15.5).
3. 차트 tgz sha256 → kustomization 주석 + `tests/validate.sh` `AK_CHART_PINS`에 새 판 한 줄(검사 15.0).
4. 새 판 렌더로 차트 Secret 키를 다시 재서 `AK_CHART_SECRET_KEYS`에 새 판 한 줄(`<판>=<키 목록>`)을 더한다 — 판 키 꼴 · 옛 판 줄은 남겨 둔다. 판을 바꾸지 않고 키를 늘리거나 줄이는
   values 변경은 판 올림이 아니다 — 계약 「(T080)」 줄 ④에 그 키 이름을 먼저 적는다.
   - 판 올림 PR은 values `authentik.*` 키를 함께 늘리거나 줄이지 않는다 — 그 변경은 따로(판을 바꾸지 않는 PR), 계약 「(T080)」 줄 ④ 먼저.
   - 차트 기본 키를 빈 값으로 빼는 values 변경(빈 값은 차트 Secret에서 빠진다 — 머리 「이 저장소에 비밀은 없다」)도 키 집합이 바뀌므로 그 키 이름을 계약 「(T080)」 줄 ④에 먼저 적는다.
   - 기록값 셋(`AK_CHART_PINS` · `AK_IMAGE_PINS` · `AK_CHART_SECRET_KEYS`)의 「한 줄 더한다」 = **같은 대입 문자열 안에 공백으로 행 하나**(`AK_CHART_PINS='<옛 판>=<sha> <새 판>=<sha>'`).
     새 대입 줄(`AK_CHART_PINS=…` 둘째 줄)이나 `+=` 줄을 쓰지 않는다 — 자기검사의 표식 사본 장치가 `^AK_CHART_PINS=` · `^AK_CHART_SECRET_KEYS=` 줄을 정확히 하나로 보므로
     사본 준비가 `fail_case`로 멈추고(`+=` 줄은 사본이 바꾸지 못한다), `AK_IMAGE_PINS`는 뒤 대입이 앞 행을 지운다(`tests/validate.sh` 머리 주석).
   - **옛 판 기록값 행은 픽스처 전용이다 — 판 내림 PR 금지.** 옛 판 행(자기검사의 렌더 사본 · helm 꼴 픽스처의 판)이 남아 있어 검사 15 AK는 kustomization을 옛 판으로 되돌리는 PR도
     지나간다. Authentik도 판 내림을 경고만 하고(Authentik 2026.11 `lifecycle/migrate.py`:97–103) 옛 판 코드의 판 건너뛰기 검사가 새 판 DB에서 기동을 멈출 수 있다(Authentik `lifecycle/migrate.py`:105–121 — 추론).
5. 컨테이너 꼴(`AK_CONTAINERS` — Deployment마다 주 컨테이너 이름 · `args`) · 컨테이너 env 이름 · 비밀 짝(`AK_ENV_NAMES` · `AK_ENV_REFS`) · 객체 · 마운트(`AK_OBJECTS` · `AK_MOUNTS`) ·
   프로브 처리기(`AK_PROBES` — 경로 · 포트 이름 · exec 명령)가 그대로인지 확인한다 — 바뀌어야 하면 계약 「(T080)」 줄 먼저(`AK_CONTAINERS` · `AK_PROBES`는 그 줄 ③).
6. attestation(§0 P4 — 서명 주체 고정 · `--deny-self-hosted-runners` · `--source-ref`의 태그만 바꾼다 · digest는 새 판의 `AK_IMAGE_PINS` 값 — 같은 subject의 distroless 변형 digest와
   섞지 않는다) · 스냅샷 3종(§0 P2).
7. 판 건너뛰기 금지 — 차례로(2026.11 다음 판만).
8. 모노레포 블록 · 하네스의 판 묶인 값을 새 판 원문으로 다시 대조한다(설계 R-26): 블록 S0 · S1 · X `$akVer` · 블록 V `$akPin` · 블록 V 로그 문구(`$pPre` 등 — 음성 판정이라 문구가 바뀌면
   조용히 PASS한다 · 블록 V `x` ④의 음성 문구 `Configuring authentik through bootstrap environment variables` · `Instance is already setup, skipping`도) · 블록 V `ak-ip`가 읽는
   Authentik server 요청 로그 필드 `remote`(이름이 바뀌면 분류가 모두 `unknown`이 된다) · 하네스 `$AK_VER` · `$AK_PIN`.
9. repo-server 재시작은 **같은 판 재푸시가 의심될 때만**(판 올림은 캐시 미스 — kustomization 머리 주석 「차트 캐시」).

Renovate는 사실상 수동(ruleset-branches) — GHSA를 사람이 본다.

**긴급 패치(C10)**: 우리 구성에 해당하는 Critical · High 공지 → FR-048 창 밖 예외로 수동 PR(위 체크리스트 전부) · 운영자 머지 · 모노레포 build-notes · report 편차에 기록. 절차 런북화는 T116.

---

## 7. T081 인계

- 자리표시 CM 이름 셋(`ak-bp-core` · `ak-bp-providers` · `ak-bp-events`)은 바꾸지 않는다 — configMapGenerator로 바꾸면 `disableNameSuffixHash: true`(이름이 helm values 안에 있어 kustomize
  nameReference가 해시 접미를 따라 고치지 않는다).
- 기본 흐름 약점(MFA SKIP · `show_matched_user` true)은 T081 전까지 그대로다.
- embedded outpost는 server 9000 `/outpost.goauthentik.io/`(T084).
- 블루프린트 적용 꼴 = 마운트 + worker 파일 감시(dm:213 문면과 다름 — W-20).
- 신뢰 CIDR · Reputation IP 축 자료(VD-T080-ip · 브리프 Q11).
- 2026.11.0 사실(블루프린트 · 표현식): 매핑은 dict를 돌려준다 · 표현식에서 `user.set_password()`를 부르지 않는다(NotImplementedError — `PasswordDevice.set_password()`) ·
  `request.http_request.tenant` 대신 `get_system_settings()` · 블루프린트 해시에 `!Env` · `!File` 값이 들어간다(env 값이 바뀌면 재적용) · 열린 upstream 이슈 #26418(감시 스레드) ·
  #27964(실패인데 successful).

---

## 8. 받아들인 위험 · 정리

**정리 상태**: **정리됨 2026-12-24** — 정리 PR(PR-D — worker env 셋 · ES `authentik-bootstrap` 제거 · 단계 표식 `none`) 머지 뒤 라이브 정리의 끝 줄이 아래 차례대로 모두
PASS한 날(LX0–LX11 · LX11 = 2026-12-24)이다. 「진행 중」이던 이 줄은 G2 PR-B(§4)가 바꿨고, 아래 복원 주의 기한도 그 날로 채웠다.

- **LX 끝 줄 차례**(모두 PASS여야 「정리됨」 — 설계 합격선 10a · 설계 D10-8 = §4 관문 3):
  LX3 `v1 x PASS prune-pending` →
  LX4 `kubectl --kubeconfig <관리자 kubeconfig> -n identity get secret authentik-bootstrap -o name` = `NotFound` →
  LX5 `v1 x PASS pruned`(`INFO revision server=<n> worker=<n>`) · `s0 post PASS` →
  LX6 `x1 revoke PASS identifier=authentik-bootstrap-token sessions-deleted=<n> after=403(Token invalid/expired) others=<접두:수>`(앞 줄 `INFO revoked-at=<UTC ISO-8601>`) →
  LX7 운영자 기록(`rv=DONE …` · 「Set password」 · 사생활 창 새 비밀번호 로그인 · 사생활 창 · 원래 창 로그아웃 · 값 0) →
  LX8 psql `changed_after_revoke` = `t` · `akadmin_sessions` = `0` · `bootstrap_tokens` = `0` →
  LX9 `r1=present(keys=bootstrap_password,bootstrap_token,secret_key, version=<n>)` · `x2=PASS kv/platform/authentik v<n+1> keys=secret_key readback=match destroyed=1-<n>`(앞 줄 `INFO put-at=<…>`) →
  LX10 `r1=purged(keys=secret_key, version=<n+1>, destroyed=1-<n>)` →
  LX11 `v1 x PASS purged`(LX9 끝 ≥ 6분 뒤).
- **복원 주의 조건부 기한**: 2026-12-24 + ≈ 90일 ≈ **2027-03-24** — 정리 이전 백업이 만료될 때까지(가장 긴 보존 — CNPG 베이스 백업 · WAL 30일 + 버킷 이전 판 60일 · Vault 스냅샷 30 + 60일 · K3s 번들 7 + 60 ≈ 67일 —
  설계 §5-2 6). 그동안 아래 8(빈 DB · K3s 번들 갈래 — §5)이 선다. 빈 DB 갈래(공개 경로를 먼저 닫는다)는 기한이 없다.
- **Q4(bootstrap)는 G1 전용이었다** — 만료 없는 superuser API 토큰 · akadmin 평문 비밀번호(`authentik-bootstrap`). 사본 범위 = 설계 §5-1 R-1(G1 동안 `externalsecrets.yaml` 머리 주석에 있던
  요약 — 정리 PR이 그 ES와 함께 지웠다): Vault kv(판 이력) · ES가 만든 Secret(읽는 주체 — 클러스터 전 Secret 권한 컨트롤러 · argocd-server · Traefik · Reloader · 관리자 — 설계 §5-1 R-1) · worker env · DB `authentik`(토큰 평문 · 비밀번호 해시) → CNPG 베이스 백업 · WAL(≈ 90일) · 플랫폼 백업
  버킷(K3s 번들 ≈ 67일 · Vault 스냅샷 ≈ 90일 — 둘 다 age 암호화).
  정리는 G1 점검 뒤 · G2 전이고 순서가 고정이다(설계 §5-2 · D9 LX0–LX11 · 절차 = 모노레포 런북 `docs/runbooks/bootstrap.md` §3 T080). **정리 전에는 G2를 하지 않는다**(§4).
  1. LX0 스냅샷 3종(정리 PR 머지 전 24시간 안 — 정리 PR은 helmCharts 블록을 바꾼다) → LX1 선행 조건 → LX2 정리 PR(PR-D — worker env 셋 · ES `authentik-bootstrap` 제거 · 단계 표식
     `none`) 머지 → LX3 블록 V `x` `prune-pending`.
  2. LX4 운영자 `kubectl --kubeconfig <관리자 kubeconfig> -n identity delete externalsecret authentik-bootstrap` → 30초 안에
     `kubectl --kubeconfig <관리자 kubeconfig> -n identity get secret authentik-bootstrap -o name` = `NotFound`(Secret GC — `-n identity` · `-o name`을 빼지 않는다 · Secret에 `-o yaml` ·
     `-o json` · `describe` 금지: 값이나 키가 화면에 나온다). 30초 뒤에도 있으면 한 번 더 보고, 그래도 있으면 멈춘다(Secret을 손으로 지우지 않는다 · 사람 판단).
  3. LX5 블록 V `x` `pruned` · 블록 S0 `post`(토큰이 사라지기 전 마지막 읽기 판정).
  4. LX6 블록 X `revoke` — akadmin 세션 전부 삭제 · bootstrap 토큰 삭제 · 같은 토큰 403 재확인 · `INFO revoked-at`(전제: §3의 port-forward 로그인 기록 — VD-T080-pf). 이 뒤 관리 길은
     port-forward UI뿐이다.
  5. LX7 운영자 UI 교체(필수 · 사람 손): 블록 RV로 옛 비밀번호 → port-forward UI에 **보통 창**으로 akadmin 로그인 → 관리 인터페이스 akadmin 「Set password」에 운영자 비밀번호 관리자의
     생성기가 만든 새 값(무작위 · 48자 이상 — 저장 · 동기화한 뒤 그 항목을 다시 열어 복사) → **그 창은 열어 둔 채** 사생활(시크릿) 창에서 같은 URL로 새 값 로그인 확인(사생활 창에
     **로그인 화면이 떠야** 증명이다 — 곧바로 관리 화면이 열리면 그 창을 닫고 다른 브라우저로 확인한다) → 사생활 창 · 원래 창 로그아웃 → 클립보드 비움. 확인이 안 되면 원래 창은
     로그아웃하지 않고 그 창에서 다시 바꾼 뒤 다시 확인한다 — 그래도 안 되면 STOP(클립보드는 비우고 원래 창은 연 채 사용자에게 여쭌다 — 복구 링크는 마지막 길). 브라우저의 비밀번호
     저장 제안은 거절한다.
     (T081 보정 2026-12-30) 2026.11.0은 이 UI 로그아웃(사생활 창 · 원래 창) 뒤에도 akadmin 세션 행이 남는다(2026-12-24 PR-D LX8 실측 `akadmin_sessions` = `2`) — 로그아웃으로
     LX8의 세션 `0`을 기대하지 않는다. LX8이 `0`이 아니면 §1 정리 표 그 행대로 관리 화면 「Sessions」 탭에서 세션을 모두 지운 뒤 LX8을 다시 친다(모노레포 런북 LX7 행과 같은 뜻).
  6. LX8 운영자 psql(관리자 kubeconfig · 토큰 0): akadmin 비밀번호 장치의 `password_change_date` > `revoked-at`(`changed_after_revoke` = `t`) · akadmin 세션 = `0` · bootstrap 토큰 행
     (`authentik_core_token`의 이름 `authentik-bootstrap-token` — 이름 · 수만 · 토큰 값 0) = `0`(`bootstrap_tokens`) — 기대 `t` · `0` · `0`. 아니면 STOP: `f` · 세션 > 0 = §1 정리 표 ·
     `bootstrap_tokens` ≥ 1 = 토큰 행이 남았다(블록 X의 403이 비활성 사용자 꼴이었거나 bootstrap 재적용으로 다시 생겼다) — 멈추고 사용자(보안 사건 여부는 사용자 판단).
  7. LX9 블록 R 기본 → 블록 X2(LX8 `t` · `0` · `0`을 본 뒤에만 · Vault의 토큰이 이미 거부되는지 확인 → `kv put -cas=<현재 판>`(`secret_key`만 같은 값) → 되읽기 → `kv destroy -versions=<이전 판들>`)
     → LX10 블록 R `purged` → LX11 블록 V `x` `purged`.
  8. 복원 주의(빈 DB · K3s 번들 갈래 — §5): 정리 이전 시점의 DB · Vault · K3s 번들을 복원하면 토큰 · ES · Secret이 되살아난다 — 정리 이전 백업이 만료될 때까지(정리일 2026-12-24 + ≈ 90일 ≈ 2027-03-24) 조건부다.

  차례를 바꾸지 않는다 — env · ES(LX2–LX5) → 토큰(LX6) → 비밀번호(LX7) → 확인(LX8) → Vault(LX9). 토큰을 env보다 먼저 지우면 env의 토큰 값으로 재적용 때 되살아나고, Vault를 ES보다
  먼저 정리하면 ES가 「property 없음」으로 멈춘다(§1 정리 표).
- **Q6(Rate Limiting 공백)** — **닫힘: 사용자 결정 2026-12-28 Q6 = A**(모노레포 build-notes 「T080 결과」): 존 Rate Limiting 규칙(Free 1개 · `ip.src` + `cf.colo.id` · 10 s에
  60회 · block 10 s)에 Authentik 실행기 절을 더했고(L18), 같은 날 E1이 그 절을 경로 토큰 일치 `(http.request.uri.path wildcard "*flows*executor*")`로 바꿨다(호스트 조건 없음 ·
  wildcard = 대소문자 무시 · `*`는 `/`도 넘는다 — `%2F` · `;` 꼴 실행기 경로도 센다 · L18b). 같은 L18b에서 WAF 사용자 정의 규칙 W(`auth_block_encoded_path_separators` —
  `auth.` 경로의 `%2F` · `%5C` · `%3B` · `;` = 엣지 403 · §5 「공개 경로 닫기」 4)를 더했다. 정본 = 모노레포 `infra/cloudflare/security.tf` · 계약 hna:45. 받아들인 잔여: 규칙이
  실행기 요청을 세는지는 구성 증거(apply 수락 · 다음 plan No changes · 식 읽기 대조)뿐이다 — 이벤트 관찰 0 · 부하 시험 없음(VD-T080-rl). Authentik은 모든 클라이언트를 사설 IP
  하나로 보므로(VD-T080-ip — 갈래 (나) 뭉침) 클라이언트별 제한은 이 엣지 규칙(`ip.src`)뿐이다(실제 IP = T081). (T081 정정 2026-12-30 — 이전 문구 「자격 POST에 엣지 Rate
  Limiting 없음 — 측정 뒤 결정(VD-T080-ip).」)
- **Q7** — G2부터 T081까지 hna:45 보상 통제 넷 가운데 서 있는 것은 Rate Limiting(`/if/flow/*` · 실행기 절 — E1 wildcard `*flows*executor*`)뿐이고, 엣지 통제 W(인코딩 구분자 ·
  `;` 차단 — Q6)가 더해졌다(`platform-admin` WebAuthn · Reputation 바인딩 · 서비스 계정 권한 한정 = T081 · T083). 그 사이 관리 UI의 실제 장벽은 Authentik 로그인(강한 akadmin
  비밀번호)이고 Access(`/if/admin/*`)는 그 앞의 겹이다 — W 적용 전에는 `/if%2Fadmin/` · `/if/;x/admin/` 꼴이 Access 없이 관리 SPA 껍데기를 냈고(관리 데이터 `/api/v3`는 원래 공개라
  Authentik 로그인만 지켰다) W 뒤 그 꼴은 엣지 403이다(계약 hna:45). (T081 정정 2026-12-30 — 이전 문구 「Rate Limiting(`/if/flow/*` — SPA 경로만)뿐이다 · 그 사이 관리 UI는
  Access(`/if/admin/*`)에, 로그인은 강한 akadmin 비밀번호에 기댄다.」)
