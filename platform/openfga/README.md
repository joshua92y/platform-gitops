# OpenFGA

OpenFGA v1.23.0은 `identity`에서 인가 요청을 처리한다. Helm 차트 `openfga` 0.4.3이 서버와 마이그레이션 operator 0.1.0을 배포한다. 호출자는 Service `openfga`의 HTTP 8080을 사용하고, 서버는 CNPG 데이터베이스 `openfga`에 TLS `verify-full`로 연결한다.

## 0. 머지 전 조건

Application의 자동 동기화는 머지와 함께 시작된다. 운영자는 다음 조건을 차례로 확인한다. 운영자 블록과 관문의 정본은 모노레포 `specs/003-platform-foundation/design/t082-design.md` D8·D12이다.

| 조건 | 확인 방법 |
|---|---|
| P1 preshared 키 | R′ `pre` → W′1 → R′ `pre`를 실행한다. W′1이 `platform/openfga/preshared` v1을 만들고, 마지막 읽기가 `present(43)`를 반환해야 한다. |
| P2 데이터베이스 | R′의 `owner=ok`로 `platform/db/openfga/owner`의 `url` 형식을 확인한다. ES와 `pg-main-ca`가 준비되어야 서버와 마이그레이션 Job이 접속할 수 있다. |
| P3 계약과 정책 | `contracts/gitops-repo.md` 검사 16과 `contracts/network-policy.md`의 `allow-kube-api` 행을 확인한다. 두 정책 선택 라벨을 모두 가진 operator 파드만 노드 API의 TCP 6443으로 나간다. |
| P4 이미지 서명 | L2에서 아래 두 digest를 각각 검증한다. 운영자는 14일 숙성된 cosign 릴리스와 체크섬을 대조하고, cosign 판·실행 파일 SHA-256·인증서 주체·Rekor 색인을 기록한다. 어느 쪽이든 실패하면 머지를 보류한다. |
| P5 버전 재확인 | 머지 전 0.4.x 차트 또는 v1.23.x 서버 새 패치, 고정한 서버·operator·Go에 해당하는 공개 보안 권고가 나오면 Q1을 다시 결정한다. |

```sh
cosign verify openfga/openfga@sha256:2a1b4ef95f2f27e6d420f11cf14390b4f537e699de8d18b6a07d8b355e11cf02 \
  --certificate-identity https://github.com/openfga/openfga/.github/workflows/release.yaml@refs/tags/v1.23.0 \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com

cosign verify ghcr.io/openfga/openfga-operator@sha256:bb0c5c12c9c70e1c030d7830a492f5dc13d44f6042340b397c7ea589c5b4fd78 \
  --certificate-identity https://github.com/openfga/helm-charts/.github/workflows/operator.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-github-workflow-sha 26010b54fbcb614ed1ce37978871ffff0ca7a4e4
```

## 1. 객체와 적용 순서

아래 wave는 한 번의 동기화 안에서 리소스를 적용하는 순서다. Application 간 순서는 모노레포 `contracts/gitops-repo.md`의 sync-wave 표에서 관리한다.

| wave | 종류 | 이름과 용도 |
|---|---|---|
| 0 | ServiceAccount × 2 | `openfga`는 서버와 마이그레이션 Job용이며 토큰 자동 마운트를 끈다. `openfga-operator`는 operator용이다. |
| 0 | Role · RoleBinding | `openfga-operator`는 `identity`의 같은 이름 SA에만 바인딩한다. |
| 0 | Service | `openfga` ClusterIP. 호출자는 HTTP 8080을 쓴다. 차트가 고정하는 gRPC 8081에는 네트워크 매트릭스의 호출자 행이 없다. kubelet은 파드의 8081 포트를 직접 검사한다. |
| 0 | Deployment | `openfga-operator`가 `identity`를 감시하고 리더 Lease를 획득한다. |
| 0 | ExternalSecret × 2 | `openfga-datastore`는 DB 소유자 URL을 `uri`로, `openfga-preshared`는 인증 키를 `keys`로 동기화한다. |
| 1 | Deployment | `openfga`가 두 Secret을 읽고 프로브를 시작한다. |

렌더는 9객체다. operator는 이후 런타임에 Job `openfga-migrate`, ConfigMap `openfga-migration-status`, Lease `openfga-operator-leader`를 사용한다. Argo는 이 런타임 객체를 추적하지 않는다. Job과 상태 ConfigMap은 서버 Deployment를 ownerReference로 가리킨다.

Role 패치의 JSON6902 `test`는 차트 규칙 여섯을 확인한다. 패치 후 아홉 규칙은 Deployment·Job·ConfigMap 캐시 읽기, Job·ConfigMap·Lease 생성, 이벤트 생성·패치, 이름을 제한한 네 종류의 쓰기로 구성된다. `deployments/status` 패치는 `openfga`, Job 삭제·패치는 `openfga-migrate`, ConfigMap 변경은 `openfga-migration-status`, Lease 조회·변경은 `openfga-operator-leader`에 한정된다. 차트 변경으로 `test`가 실패하면 판 올림 PR에서 규칙과 이름을 다시 검토한다.

## 2. 마이그레이션과 실패 확인

operator는 Deployment의 `openfga.dev/migration-trigger`와 성공 기록을 비교해 Job을 생성한다. Job은 서버와 같은 이미지·환경변수·securityContext·리소스·SA·노드 선택자·CA 마운트를 사용해 `migrate`를 실행한다. 파드 수준 automount는 복사하지 않으므로 Job의 토큰 마운트는 SA에서 차단한다. 새 DB의 스키마가 최소 리비전 4에 도달할 때까지 서버 gRPC readiness는 `NOT_SERVING`이다. 기존 스키마가 최소 리비전을 만족하는 업그레이드에서는 서버와 Job이 함께 기동할 수 있다.

| 관찰 | 운영자 판정 |
|---|---|
| 서버 Ready · `MigrationFailed` 없음 또는 False | 상태 ConfigMap의 controller ownerReference UID를 서버 Deployment UID와 대조한다. `version`은 서버 이미지의 `sha256:…`, `trigger`는 현재 Deployment 어노테이션과 일치해야 한다. 라벨 `app.kubernetes.io/{part-of,component,managed-by}`가 각각 `openfga`, `migration`, `openfga-operator`이며 `migratedAt`과 `jobName`이 기록됐는지 확인한다. 성공 Job은 300초 후 정리되므로 ConfigMap이 지속 증거다. |
| Job 파드가 실패해 재시도 한도 3 소진 | `MigrationFailed=True`와 `MigrationJobFailed` 조건을 확인한다. operator는 실패 Job을 약 60초 보존한 뒤 재생성한다. 새 DB에서는 서버가 NotReady로 남고 약 3분마다 재시작할 수 있다. Deployment 진행 제한을 넘기면 Argo는 Degraded가 된다. |
| Job에 실행 가능한 파드가 없음 | PSA 거부·Secret 참조·이미지·스케줄링 원인을 확인한다. 이 Job은 스스로 실패로 끝나지 않을 수 있으므로 검증 블록 V가 시간 초과와 원인 필드를 기록한다. |
| 첫 동기화에서 ES가 `SecretSyncedError` | 운영자가 시드를 확인하고 동기화를 다시 시작한다. 실패한 동기화는 같은 리비전에서 자동 재시작하지 않는다. |

완료된 마이그레이션을 다시 요청하려면 값 PR에서 `migration.trigger`를 바꾸거나 운영자가 상태 ConfigMap을 지워 재조정을 유도한다. 실행 중인 Job은 operator가 중단시키지 않는다. 멈춘 경우에만 운영자가 `kubectl -n identity delete job openfga-migrate`로 정리한다. 006의 `CONCURRENTLY` 실행이 끊기면 무효 인덱스가 남고 다음 실행이 이를 건너뛸 수 있으므로 인덱스 상태를 확인한다.

## 3. 차트 설정과 판 올림

| 차트 동작 | 이 디렉터리의 설정 또는 검사 |
|---|---|
| 하위 차트가 Release namespace를 리소스와 RoleBinding 주체에 적는다. | `helmCharts[].namespace: identity`를 지정한다. 본 차트 Service·서버 Deployment의 namespace는 Argo destination에서 채운다. |
| operator를 끄면 훅 Job·wait-for initContainer·이전 RBAC가 돌아온다. | operator와 `datastore.applyMigrations`를 켜고 Helm test Pod를 뺀다. 마이그레이션 추가 볼륨·SA 등의 어노테이션도 Job을 바꾸므로 검사 16.8이 키 집합을 제한한다. |
| 기본 SA 생성은 서버 SA를 중복시키고, 차트는 automount 값을 제공하지 않는다. | `serviceAccount.create: false`, 순수 SA, 서버 파드 패치를 함께 유지한다. |
| playground는 기본 활성이고 preshared와 함께 켜면 서버가 기동을 거부한다. | playground·metrics는 끈다. profiler·playground 컨테이너 포트와 Prometheus 어노테이션은 렌더에 남는다. Service에는 HTTP와 gRPC만 둔다. |
| 차트가 datastore 입력으로 16자리 마이그레이션 트리거를 만든다. | 검사 16.8은 소문자 hex 형식을 검사한다. 값 PR은 생성된 트리거와 ConfigMap을 함께 확인한다. |
| 스키마가 최상위 키 오타를 거부한다. 일부 하위 값은 별도 검사가 필요하다. | 차트·서버·operator 버전 라벨과 렌더 전체를 검사 16으로 대조한다. 서버 replica 1·IfNotPresent·연결 풀 10/5·캐시 활성·내부 CORS 설정을 함께 점검한다. |

판 올림 PR은 `tests/validate.sh`의 `FGA_CHART_PINS`, `FGA_IMAGE_PINS`, `FGA_OP_IMAGE_PINS`에 새 판을 더하고 기존 픽스처의 기록을 유지한다. `charts/openfga-<판>/`은 kustomize의 로컬 차트 캐시다. 새 판 tgz로 다시 렌더해 Role의 upstream 여섯 규칙과 패치 후 아홉 규칙, 이미지 라벨·digest, 환경변수 계약을 대조한다. 렌더 계약이 달라지면 먼저 `contracts/gitops-repo.md` ②·⑤·⑥ 등 해당 조항을 고친 뒤 검사·픽스처를 함께 변경한다. 버전과 digest만 바뀌면 새 기록 행으로 대조한다. 머지 전 두 이미지 서명을 §0의 새 릴리스 주체로 확인한다.

멈춘 마이그레이션 Job은 §2의 절차에 따라 정리한다.

## 4. 수용한 위험과 preshared 키 교체

- operator의 `jobs create`는 `identity`의 Secret이나 SA를 쓰는 파드를 만들 수 있는 권한이다. Secret 직접 읽기 권한은 없지만, Job 쓰기·캐시 읽기와 이름 없는 생성 동사는 남는다. 이미지 digest·서명, PSA restricted, 네임스페이스 제한, 이름을 좁힌 Role, operator 전용 API 정책을 함께 적용한다.
- ESO·Reloader·Argo와 마이그레이션 Job은 직간접적으로 Secret에 접근한다. `identity` 내부 통신과 외부 HTTPS 정책도 서버와 Job에 적용된다. 전역 preshared 하나가 dev·prod store를 모두 열며 dev 검사용 키도 범위가 같다.
- DB 복원 뒤 상태 ConfigMap·스키마·store ID가 어긋날 수 있다. 복원 절차에서 트리거·store ID·시드를 다시 대조한다. Check 캐시는 최대 약 10초간 이전 결과를 줄 수 있다.
- CORS `*`는 클러스터 내부 호출에 적용한다. 공개 호스트와 operator metrics 수집 경로는 없다. 서버·operator 이미지의 Go 툴체인 위험은 수용하고 §0의 공개 권고 재확인을 거친다. 두 digest의 서명은 L2(2026-12-22)에서 §0의 정확한 신원으로 확인했다. 서버는 `release.yaml@refs/tags/v1.23.0`, operator는 `operator.yml@refs/heads/main`과 워크플로 SHA로 확인했다.
- 반복되는 마이그레이션 실패는 §2의 재시작과 Degraded를 일으킨다. 검사 16은 CI 실행 시간을 더 사용한다. 첫 CI 실측(PR #67 · 33분 19초)이 32분을 넘어 validate job 한도를 40분에서 45분으로 올렸고(T098 G-PR1), PR #68 실측 36분 24초가 36분을 넘어 검사 17 사례 81개의 예상 시간을 더해 55분으로 다시 올렸다(T098 G-PR2 — 식은 `.github/workflows/validate.yml`의 validate job 주석). 실측이 44분을 넘으면 다시 계산한다.
- API `info` 로그에는 요청 본문에 든 튜플 식별자가 남을 수 있다. 로그의 접근·보존은 T098에서 정했다. 사용자 결정 UD-10(2026-12-15)에 따라 `raw_request`·`raw_response`를 포함한 로그를 거르지 않고 Grafana Cloud Loki로 보내 30일 보존한다. 이는 받아들인 위험이다(`platform/monitoring/README.md` §6). 읽기 전용 루트 파일시스템에서 서버의 임시 소켓 디렉터리 생성이 실패해 TCP로 전환되는 경고는 설계 §5의 허용된 동작이다.

T084 전 키 유출 시 운영자는 W′1 형식으로 새 43자 값을 만들어 같은 작업 창에서 `platform/openfga/preshared`와 dev·prod 사본을 각각 현재 판 CAS로 교체한다. 값을 로그에 남기지 않는다. ES 갱신(최대 5분)과 Reloader 롤아웃 동안 호출 실패를 감수한다. R′ `post`에서 세 값의 일치를 확인한다. 키를 겹쳐 쓰는 회전은 T084 계약 변경 뒤에 적용한다.

## 5. 되돌리기

변경을 revert해 동기화한 뒤 운영자가 잔여 리소스를 정리한다. Application이 `prune: false`이므로 서버 Deployment → operator Deployment → ES 둘(생성한 Secret은 GC) → Role·RoleBinding → SA 둘 → Service 순으로 삭제한다. `identity`의 operator 전용 정책은 `platform/policies` 변경을 함께 되돌린다. CNPG Database의 retain 정책에 따라 DB와 그 안의 store·튜플이 남는다.

리더 선출 Lease `openfga-operator-leader`에는 소유자 참조가 없어 operator Deployment를 삭제해도 남는다. 필요하면 운영자가 정리한다.

## 6. 상태 확인

읽기 전용 `agent-view`로 아래 상태를 확인한다. 이벤트 보존은 약 1시간이며 마이그레이션 성공 판정에는 §2의 ConfigMap·Deployment·Ready 상태를 사용한다.

```sh
kubectl -n identity get deploy,job,cm -l app.kubernetes.io/part-of=openfga
kubectl -n identity get cm openfga-migration-status -o yaml
kubectl -n identity get deploy openfga -o jsonpath='{.status.conditions}'
kubectl -n identity get events --field-selector involvedObject.name=openfga
```
