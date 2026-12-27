# apps/ — Application 1개/컴포넌트, app-of-apps (계약 gitops-repo.md §디렉터리·§Application 규약)

이름 규약 `platform-<component>` · `<pod>-<env>`(예외 1 = `platform-tests`). sync-wave는 계약 §sync-wave 단일 표가 정본(T041에서 어노테이션으로 작성). 표에 없는 디렉터리를 만들면 validate가 실패한다.

project: 플랫폼 컴포넌트 → `platform`, 앱 → `dev`·`prod`, `platform/policies/tests/` 검사 Job → `tests`(정의는 `../projects/`). root Application 자신도 T041 PR-A에서 `default` → `platform`으로 옮겼다 — `default`는 봉인되어 어떤 Application도 쓸 수 없다.

## 현재 파일

| 파일 | Application | source.path | 비고 |
|---|---|---|---|
| `platform-argocd.yaml` | `platform-argocd` | `bootstrap/argocd` | T041 PR-B1. Argo CD 자기 관리 — **finalizer 없음** · T043 PR-1부터 Ingress `argo.joshuatech.dev`(`bootstrap/argocd/ingress.yaml`)도 이 소스에 포함 |
| `platform-policies.yaml` | `platform-policies` | `platform/policies` | T041 PR-B2. **유일한 라이브 위험 구간**(argocd·cloudflared ns에 `default-deny`가 걸린다) · 적용은 운영자 수동 트리거 · **finalizer 없음** |

아래 17개는 T041 PR-C가 추가했다. wave·도착 네임스페이스는 계약 §sync-wave 단일 표에서 **읽어서** 넣으며 여기 옮겨 적지 않는다. 이 17개는 모두 finalizer(`resources-finalizer.argocd.argoproj.io`)를 갖는다 — finalizer를 빼는 것은 위 두 개뿐이다(cascade가 Argo CD 자신과 Namespace 14개를 지울 수 있어서).

| 파일 | Application | source.path | 비고 |
|---|---|---|---|
| `platform-cert-manager.yaml` | `platform-cert-manager` | `platform/cert-manager` | **T042 PR-1로 채워졌다.** kustomize `helmCharts` 인플레이트 = cert-manager v1.21.1(CRD 6장 + controller·webhook·cainjector). 전제는 argocd-cm `kustomize.buildOptions: --enable-helm`(PR-0). CRD 6장은 `Delete=false,Prune=false` 패치로 보호 |
| `platform-external-secrets.yaml` | `platform-external-secrets` | `platform/external-secrets` | **T045 G1로 채워졌다.** kustomize `helmCharts` 인플레이트 = ESO 2.10.0(CRD 25장 + Deployment 3 + `eso-*` SA 5 + `eso-ca-reader` RBAC). ESO가 ExternalSecret·ClusterSecretStore CRD 제공자라 시크릿 소비자보다 앞이다. **ClusterSecretStore는 여기 두지 않는다** — 아래 `platform-secret-stores.yaml` |
| `platform-vault.yaml` | `platform-vault` | `platform/vault` | **T044 G1·G2로 채워졌다.** Vault 2.0.4(Raft 1 replica · OCI KMS auto-unseal · 리스너 평문 8200) + Ingress `vault.joshuatech.dev` |
| `platform-cert-manager-issuers.yaml` | `platform-cert-manager-issuers` | `platform/cert-manager-issuers` | **T042 PR-2·PR-3으로 채워졌다.** ClusterIssuer 2종(LE staging·prod, DNS-01/Cloudflare) + 와일드카드 Certificate `wildcard-joshuatech-dev`(ns `kube-system`, apex SAN 포함). PR-3에서 prod 승격 완료. CRD 소비자라 `SkipDryRunOnMissingResource` 필수 |
| `platform-cnpg.yaml` | `platform-cnpg` | `platform/cnpg` | **T052로 채워졌다.** kustomize `helmCharts` 인플레이트 **2항목** = CNPG operator 1.30.0(차트 cloudnative-pg 0.29.0, CRD 11장) + plugin-barman-cloud v0.14.0(차트 0.7.1, CRD 1장 — operator와 **같은 ns**여야 발견된다) + ClusterImageCatalog `postgresql-standard-trixie`(upstream vendoring, 리소스 수준 sync-wave로 CRD·operator 뒤에 적용). 둘 다 `nodeSelector role=data`(노드 B). CRD 12장은 `Delete=false,Prune=false` 패치로 보호. `Cluster`·`ObjectStore`·`ScheduledBackup`은 여기 두지 않는다 — 아래 `platform-cnpg-cluster.yaml`(T053) |
| `platform-system-upgrade.yaml` | `platform-system-upgrade` | `platform/system-upgrade` | **첫 배포**(T037 SUC 컨트롤러 + CRD + Plan 2) — 확인 기준값은 파일 머리 주석·VD-SUC |
| `platform-cnpg-cluster.yaml` | `platform-cnpg-cluster` | `platform/cnpg-cluster` | **T053으로 채워졌다.** 순수 매니페스트 **3장**(ns `data`) = `ObjectStore oci-backups`(OCI Object Storage S3 호환 · `s3://joshuatech-backup/pg-main/` · 자격 Secret `oci-s3-backup` 키 참조 3 — Secret은 아래 표의 `platform-secrets.yaml` 행(Application `platform-secrets`)의 ES가 만든다) + `Cluster pg-main`(PostgreSQL 18 · 카탈로그 `postgresql-standard-trixie` major 18 · 인스턴스 1 · `nodeSelector role=data` · local-path 40Gi · 1 CPU/2Gi · superuser 비활성 · 플러그인 barman-cloud `isWALArchiver`) + `ScheduledBackup pg-main-daily`(`0 0 17 * * *` = 02:00 KST · `immediate`). 세 객체는 리소스 수준 sync-wave `"0"`·`"1"`·`"2"`로 ObjectStore → Cluster(Healthy 대기) → ScheduledBackup 순서로 적용된다 — Application 표의 숫자가 아니다. `Cluster pg-main` = **삭제 보호 1순위**(객체에 `Delete=false,Prune=false` · 하네스 argo-4-pg-main 대조 · ObjectStore에도 같은 어노테이션) — 이 Application의 `Prune=confirm`·`Delete=confirm`은 두 번째 겹. **Cluster 삭제 = 데이터 삭제**(local-path PVC) — 되돌리기 순서는 `../../../platform/cnpg-cluster/README.md` §5. 세 객체 전부 네임스페이스 범위라 AppProject whitelist 변경 없음. **syncPolicy 예외**(계약 §Application 규약 예외 2026-10-13 · 첫 사례 — 두 번째 사례는 아래 `platform-cnpg-databases.yaml` 행(T054)): `ApplyOutOfSyncOnly=true` + `retry`(limit 5 · 30s ×2 · 5m) — Argo 내장 CNPG Cluster health lua가 `Applying configuration`·in-place 재시작을 Degraded로 매핑해 다단계 wave sync가 Failed로 닫히기 때문. 자동 sync의 기본 retry(limit 5 · 5s ×2 · max 3m ≈ 2.6분)를 소진하면 같은 리비전으로 다시 시작하지 않으므로 `retry`는 그 기본값을 ≈12.5분 창으로 **대체**한다(근거·소스 판독은 파일 머리 주석 · 효과는 README VD-11) |
| `platform-kafka.yaml` | `platform-kafka` | `platform/kafka` | **T055로 채워졌다.** kustomize `helmCharts` 인플레이트 **1항목**(OCI `oci://quay.io/strimzi-helm` — 계약 차트 허용 목록 행 2026-10-16 · `includeCRDs: true`) = Strimzi Cluster Operator 1.2.0(CRD 10장 · ns `data` · `nodeSelector role=platform` 노드 A · `generateNetworkPolicy: false` · aggregate ClusterRole 0 · 이미지 digest 병기) + 순수 매니페스트 2장 `Kafka jt-kafka`(4.3.1 · KRaft · 리스너 `tls` 9093 SCRAM-SHA-512 하나 · authorization simple · 메트릭 리포터 9404 · EO) · `KafkaNodePool combined`(controller+broker · replicas 1 · local-path 20Gi · 1536Mi/2Gi · 노드 A). CR 2장은 리소스 수준 sync-wave `"1"`(차트 리소스 wave 0 Healthy 뒤 — Application 표의 숫자가 아니다). CRD 10 + CR 2에 `Delete=false,Prune=false`(하네스 argo-4-strimzi · kafka-1) — 이 Application의 `Prune=confirm`·`Delete=confirm`은 두 번째 겹 · **PVC 삭제 = 데이터 삭제**(되돌리기 순서 `../../../platform/kafka/README.md` §5). **syncPolicy 예외 없음**(계약 §Application 규약 표준 그대로): Argo v3.5.2 내장 `kafka.strimzi.io/Kafka` health.lua는 첫 배포를 Progressing(`Creating`)으로 두고 `NotReady`(reason ≠ Creating)만 Degraded인데, Kafka·KafkaNodePool이 **마지막 wave**라 Degraded 전이가 뒤 wave를 막지 않는다(KafkaNodePool은 health 없음 — 근거는 파일 머리 주석 · README §1·§4 · 실측 VD-1·VD-8). 클러스터 범위 kind는 CRD · ClusterRole · ClusterRoleBinding(기존 whitelist)이라 AppProject **whitelist 변경 없음** · 잔존 `sourceRepos` 2줄(`oci://quay.io/strimzi-helm` · `quay.io/strimzi-helm`)은 같은 PR에서 삭제(선례 D7 — T046·T052 · `../projects/platform.yaml` 주석 · 인플레이트는 sourceRepos 통제 밖). 이미지 digest는 operator Deployment `image:`와 env TO/UO/kafkaInit 3줄에 병기(결정 C1 · 브로커 이미지는 구조상 불가). `KafkaTopic`·`KafkaUser`·CA 미러는 아래 `platform-kafka-topics.yaml`(T056) |
| `platform-dragonfly.yaml` | `platform-dragonfly` | `platform/dragonfly` | **T057로 채워졌다.** 순수 매니페스트 **8장**(ns `data`) = ACL `ExternalSecret` 2(`dragonfly-<env>-acl` · store `vault-data` `{dev,prod}/dragonfly/acl` 키 `users.acl`(aclfile 전문) · template 없음) + `Service` 2(`dragonfly-<env>` · ClusterIP 6379) + `PersistentVolumeClaim` 2(`dragonfly-<env>-data` · local-path 2Gi · `Delete=false,Prune=false` — 하네스 argo-4-dragonfly) + `Deployment` 2(`dragonfly-dev` · `dragonfly-prod` — v1.40.1 태그 + 인덱스 digest · `command` 없음(tini → entrypoint) · `--maxmemory=768mb` · `--aclfile` · `--dir /data` · `--snapshot_cron` · `--dbfilename=dump` · `--primary_port_http_enabled=false` · `requirepass`·env·envFrom 없음 · tcpSocket 프로브 · Recreate · grace 60 · `role=data` · uid 999 · 읽기 전용 루트 + `/tmp`). 리소스 수준 sync-wave `"0"`(ES · Service) · `"1"`(PVC · Deployment — local-path WaitForFirstConsumer라 같은 wave · 마지막 wave) — Application 표의 숫자가 아니다. **syncPolicy 예외 없음**(hook 없음 · 마지막 wave의 Progressing·Degraded는 operation을 실패시키지 않는다 · wave 0 실패 경로 = kv 미시드는 머지 전 시드(kv 7경로)로 막는다 — 근거는 파일 머리 주석 · `../../../platform/dragonfly/README.md` §1). ⚠ **aclfile 파싱 오류 = 무인증 기동**(Dragonfly가 default nopass로 뜬다 — README §1 · §4). PVC는 Argo의 prune · cascade 삭제에서 빠진다(`kubectl delete`는 못 막는다 · PVC 삭제 = 스냅샷 삭제 — 캐시라 정본은 DB). 네임스페이스 범위 8장 · AppProject 변경 없음 |
| `platform-cnpg-databases.yaml` | `platform-cnpg-databases` | `platform/cnpg-databases` | **T054로 채워졌다.** 순수 매니페스트 **17장**(ns `data`) = 비밀번호 `ExternalSecret` 6(pod role 4 = store `vault-data` `{prod,dev}/db/<role 접두>/{owner,app}` · 공유 owner 2 = `vault-platform` `platform/db/{authentik,openfga}/owner` · template `kubernetes.io/basic-auth` + 라벨 `cnpg.io/reload`) + `DatabaseRole` 6(env마다 나눈 pod role 4 + 공유 owner 2 · `login: true` 전부 · pod owner만 `bypassrls: true` · reclaim `retain`) + `Database` 4(`identity_admin` · `dev_identity_admin` · `authentik` · `openfga` · owner `<db>_owner` · pod DB 2에 확장 `vector` · reclaim `retain`) + PostSync hook Job `cnpg-databases-access`(⓪ pod DB CONNECT 제한 — 과제 문면의 migrate Job T072 첫 단계와 이중 멱등(결정 C1 2026-10-14) · ① 공유 DB CONNECT 제한 · ② app role 세션 기본값 `ALTER ROLE CURRENT_USER SET` — init 2 + 본 컨테이너 1로 자격 격리). 리소스 수준 sync-wave `"0"`·`"1"`·`"2"`(ES → role → database) — Application 표의 숫자가 아니다. **CR 삭제 ≠ PG 객체 삭제**(retain — 되돌리기는 `../../../platform/cnpg-databases/README.md` §5) — 단 Database `ensure: absent`(reclaim 무관)와 reclaim `delete` + CR 삭제는 `DROP DATABASE`라 그 값을 바꾸는 PR은 데이터 삭제 PR이다(validate **3.8 `CNPG-retain`** 검사가 고정 — 계약 §validate.yml 3 하위 항목 「CNPG 데이터 보존」 · 2026-10-14 · 기대 PASS 줄 `[PASS] 3.8 CNPG-retain — postgresql.cnpg.io Database 8개(원본 4 · 렌더 4): … · DatabaseRole 12개(원본 6 · 렌더 6): …` — 전문은 그 README §0 P6). 17장 전부 네임스페이스 범위라 AppProject 변경 없음. **syncPolicy 예외**(계약 §Application 규약 예외 **두 번째 사례** 2026-10-14): `ApplyOutOfSyncOnly=true` + `retry`(limit 5 · 30s ×2 · 5m) — ESO `ExternalSecret` 내장 health(`SecretSyncedError` → Degraded)를 다단계 wave에 갖고 PostSync hook까지 있어, kv 시드 지연·hook 실패가 sync를 Failed로 닫고 기본 retry 소진 뒤 같은 리비전으로 다시 시작하지 않기 때문(근거·소스 판독은 파일 머리 주석 · 효과는 README VD-6). ⚠ hook 매니페스트만 바뀐 커밋은 OutOfSync를 만들지 않는다 — 전체 수동 Sync(리소스 선택 없음 · Apply only 끔). hook 결과는 sync·health 집계 밖이라 Job 실패가 Synced/Healthy에 가려진다 — 판정은 README §3 VD-4 |
| `platform-kafka-topics.yaml` | `platform-kafka-topics` | `platform/kafka-topics` | **T056으로 채워졌다.** 순수 매니페스트 **13장** = 비밀번호 `ExternalSecret` 2(ns `data` · store `vault-data` `{prod,dev}/kafka/identity-admin` 키 `password` · 이름 `kafka-user-<KafkaUser>` — UO가 만드는 자격 Secret(이름 = KafkaUser 이름)과 겹치지 않게 · template 없음) + `KafkaUser` 2(`identity-admin` · `dev-identity-admin` · scram-sha-512 + `password.valueFrom.secretKeyRef` · ACL topic prefix `identity-admin.` / `dev.identity-admin.` Read·Write·Describe + group prefix `identity-admin-` / `dev-identity-admin-` Read · cluster ACL 없음(KIP-679)) + `KafkaTopic` 4(`identity-admin.session.revoked` · `dev.identity-admin.session.revoked` · `identity-admin.dlq` · `dev.identity-admin.dlq` — partitions 3 · replicas 1 · retention 7d · delete · min.insync 1) + CA 미러 `ExternalSecret` 5(store `k8s-data-ca` · `ca.crt`만 · 이름 = 원본 이름 — `pg-main-ca` → identity·jt-dev·jt-prod · `jt-kafka-cluster-ca-cert` → jt-dev·jt-prod). 리소스 수준 sync-wave `"0"`(비밀번호 ES) · `"1"`(나머지 — 마지막 wave) — Application 표의 숫자가 아니다. **syncPolicy 예외 없음**(hook 없음 · wave 1이 마지막 wave라 KafkaUser·KafkaTopic·미러 ES의 Degraded가 operation을 실패시키지 않는다 · wave 0 실패 경로 = kv 미시드는 머지 전 시드로 막는다 — 근거는 파일 머리 주석 · `../../../platform/kafka-topics/README.md` §1). 13장 전부 계약 §삭제 보호 목록 밖 — **KafkaTopic 삭제 = Kafka 토픽 삭제**(TO finalizer) · KafkaUser 삭제 = 자격·ACL 삭제(README §5). 네임스페이스 범위 13장 · destinations에 data·identity·jt-dev·jt-prod가 있어 AppProject 변경 없음 |
| `platform-authentik.yaml` | `platform-authentik` | `platform/authentik` | **T080으로 채워졌다**(G1 PR-A #66 · bootstrap 정리 PR-D #71 · G2 공개 PR-B). 렌더 10객체(Deployment 2 · ExternalSecret 2 · ConfigMap 3 · 차트 Secret · Service · Ingress `auth.joshuatech.dev`). 블루프린트 · OIDC provider는 T081 |
| `platform-openfga.yaml` | `platform-openfga` | `platform/openfga` | **T082로 채워졌다.** 렌더 9객체. `openfga-operator`가 런타임 마이그레이션 Job `openfga-migrate`를 생성한다. |
| `platform-monitoring.yaml` | `platform-monitoring` | `platform/monitoring` | **T098 G-PR2로 채워졌다.** 렌더 23객체(k8s-monitoring 4.5.0 — `Alloy` CR 2 · CRD 1 포함). 수집기 StatefulSet · DaemonSet은 alloy-operator가 런타임에 CR에서 만든다. 자격 ExternalSecret은 `secrets/monitoring/`(배달자 `platform-secrets`). 이름은 `monitoring`(`observability` 금지) |
| `platform-cloudflared.yaml` | `platform-cloudflared` | `platform/cloudflared` | T039 배포분 **인수**(소유권 이동) — 확인 기준값은 파일 머리 주석 |
| `platform-reloader.yaml` | `platform-reloader` | `platform/reloader` | 뼈대 — T046(VD-9 scoped 모드) |
| `platform-traefik.yaml` | `platform-traefik` | `platform/traefik` | **T042 PR-4로 채워졌다.** 지금 sync하는 것은 TLSStore `default`(ns `kube-system`) 1장뿐 — 와일드카드를 동적 인증서(`spec.certificates[]`)로 적재한다. Traefik 본체는 K3s 관리(HelmChartConfig, T038). 계약 §디렉터리의 kind 화이트리스트는 Middleware·TLSOption·TLSStore지만 **TLSOption은 이 디렉터리에 두지 않는다** — 아래 각주 참조. Middleware는 아직 없다 |

**각주 — `platform/traefik/`에 TLSOption을 두지 않는 이유(정본과 provider 조건 구분은 `platform/traefik/README.md` §8).** 이름이 `default`인 TLSStore/TLSOption은 ns와 무관하게 전역 id로 승격되고, 두 개 이상 존재하면 Traefik이 그 이름의 항목을 삭제한다. 다만 **삭제되는 대상이 다르다.** TLSOption 중복은 옵션 객체 자체를 지우고 서버가 내장 기본값으로 되돌아가는데, 내장 기본에 `minVersion: VersionTLS12`는 있고 `sniStrict`·`clientAuth`는 **없다** — 그래서 그 둘만 조용히 사라진다. `sniStrict`는 2026-09-10에, `clientAuth`(AOP `RequireAndVerifyClientCert`)는 2026-09-11 승격으로 모노레포 `infra/bootstrap/traefik-config.yaml`의 `tlsOptions.default`에 **둘 다 실제로 투입됐으므로** 이것은 가정이 아니라 **살아 있는 보안 설정**이다 — 중복으로 둘이 사라지면 edge 클라이언트 인증서 검증(AOP)이 조용히 해제된다. 반대로 TLSStore 중복은 Store 설정(`defaultCertificate`·`defaultGeneratedCert`)만 지우고 `certificates:` 목록은 살아남아 계속 서빙된다. 양쪽 다 TLS 핸드셰이크는 성공하고 Error 로그 한 줄만 남으므로 **동작으로는 드러나지 않는다.** 그래서 소유권을 못박는다 — TLSOption `default`는 모노레포 HelmChartConfig 단독, TLSStore `default`는 `platform/traefik/` 단독, 각각 정확히 한 곳. 계약 `gitops-repo.md` §디렉터리는 **kind 화이트리스트**이고 같은 줄이 HelmChartConfig를 Traefik 자체 설정의 정본으로 지목하므로 이 배치는 계약과 충돌하지 않는다. (단 이 "내장 기본값 복귀"는 중복이 **같은 provider**(Kubernetes CRD) 안에서 일어날 때다 — 서로 다른 provider가 각각 `default`를 주면 집계기가 지우기만 하고 기본값을 넣지 않아 그 옵션에 의존하는 **라우터 초기화가 통째로 실패한다**. 오늘 배치는 둘 다 CRD provider라 결론은 바뀌지 않는다.)

아래 1개는 T045 G2가 추가했다(합계 20). finalizer·syncPolicy는 위 17개와 같은 플랫폼 표준이다.

| 파일 | Application | source.path | 비고 |
|---|---|---|---|
| `platform-secret-stores.yaml` | `platform-secret-stores` | `platform/secret-stores` | **T045 G2.** ClusterSecretStore 5장(vault provider 4 + kubernetes provider 1). `platform-external-secrets`와 **분리한** 이유는 **health 격리**다 — store `Ready=False`는 Argo 내장 health Lua가 Degraded로 보고 child health가 root로 전파되는데, store는 Vault가 살아 있어야 Ready라 한 Application에 두면 Vault 불가 구간에 **ESO Application 자체가** Degraded가 된다. 분리하면 ESO 쪽은 Healthy로 남는다. ⚠ root가 이 wave에서 **기다리지는 않는다** — 첫 operation에서 그 task만 Degraded로 실패하고 10초 뒤 retry부터 `ApplyOutOfSyncOnly`가 이미 만들어진 CR을 걸러내 다음 wave로 진행하며, root는 보통 `Synced/Degraded`로 끝난다(Argo v3.5.2 소스 판독 · 라이브 미실측 VD-11). 상세는 파일 머리 주석과 `../../../platform/secret-stores/README.md` §0 |

아래 1개는 T045 G3가 추가했다(합계 21). syncPolicy는 위와 같은 플랫폼 표준이고 finalizer도 있지만, **이 Application만은
cascade로 지워지는 객체가 0건**이다 — 소유 객체인 ExternalSecret에 `Delete=false`가 붙어 있기 때문이다(아래 행).

| 파일 | Application | source.path | 비고 |
|---|---|---|---|
| `platform-secrets.yaml` | `platform-secrets` | `platform/secrets` | **T045 G3**(Application) **· G4**(인수형 2장) **· T053 선행**(3장) **· T098 G-PR1**(4장). `secrets/<ns>/`의 ExternalSecret을 적용하는 **배달자** Application — 지금 **4장**이다: `cert-manager/cloudflare-dns-token`(G3) · `cloudflared/cloudflared-tunnel`(G4, ⚠ SSH·K8s API의 유일한 경로인 터널 커넥터의 자격이라 **잠금 위험 단계**로 따로 머지한다 — 사용자 입회·break-glass 확인 아래) · `data/oci-s3-backup`(T053 선행 · **신규** Secret = `creationPolicy: Owner`, 인수형이 아니다 · S3 백업 자격 — Secret 키 `ACCESS_KEY_ID`·`ACCESS_SECRET_KEY`·`REGION` · 소비자 `ObjectStore oci-backups`는 계약 §sync-wave 표의 `cnpg-cluster` 행이라 이 배달자보다 뒤 · ⚠ Owner라 ES 삭제 = Secret GC = 백업 중단 — 아래 "인수 해제" 절차의 대상이 아니다) · `monitoring/grafana-cloud-credentials`(T098 G-PR1 · **신규** Secret = `Owner` · Grafana Cloud 자격 — kv `platform/grafana-cloud` 키 7 = Secret 키 7 · 소비자 Alloy(`platform/monitoring`)는 계약 §sync-wave 표의 `monitoring` 행이라 이 배달자보다 뒤 · 머지 전 kv 시드 · ⚠ Owner라 ES 삭제 = Secret GC = Grafana Cloud 전송 중단 — "인수 해제" 절차의 대상이 아니다). 소비자 컴포넌트(`platform-cert-manager-issuers`·`platform-cloudflared`)의 소스에 ES를 넣지 않은 이유는 ESO webhook이 `failurePolicy: Fail`이기 때문이다 — 그렇게 하면 webhook 장애 중에 **터널 Deployment 수정도 Argo로 밀 수 없다**. 효과는 장애 제거가 아니라 **소비자 배포와 ExternalSecret 적용의 분리**다. ⚠ Vault·ESO 불가 시 이 Application과 root **health**는 Degraded가 되지만 root **sync**는 이 wave에서 기다리지 않는다(위 `platform-secret-stores` 행과 같은 성질). destination.namespace가 `kube-system`인 것은 표 3열이 `-`이기 때문이다(`platform-policies`와 같은 처리). ⚠ **이 Application을 지워도 ExternalSecret은 남는다** — ES에 `Delete=false`가 붙어 있어 cascade에서 빠지고(Argo v3.5.2 `shouldBeDeleted`가 리소스 어노테이션을 앱 수준 옵션보다 먼저 읽는다 · 소스 판독 · 라이브 미실측), 삭제 대상이 0건이라 승인 어노테이션도 요구되지 않는다. 남은 ES는 추적 없이 5분마다 조정을 계속하므로, 인수 해제는 `../../../platform/secrets/README.md` §5의 `kubectl delete externalsecret`으로만 된다. 상세는 파일 머리 주석과 `../../../platform/secrets/README.md` |

아래 1개는 T059가 추가했다(합계 22). finalizer·syncPolicy는 위와 같은 플랫폼 표준이고(예외 없음) project만 `tests`다. 이름 ↔ source.path 대응의 예외
(계약 §Application 규약 이름 행 · 검사 7.1의 `tests` 분기)라 아래 「Application 추가 절차」 2단계의 `platform-<component>.yaml` 모양을 따르지 않는다.

| 파일 | Application | source.path | 비고 |
|---|---|---|---|
| `platform-tests.yaml` | `platform-tests` | `platform/policies/tests` | **T059.** project `tests`(dev scope · `jt-dev`만) · 검사 Job `data-assert` · `kafka-assert`(`authz-assert`는 T085) · 이름 ↔ 경로 예외(계약 §Application 규약) · 재실행 모델 B. 렌더 5장(ConfigMap 1 · Job별 ExternalSecret 2 · Job 2 — 리소스 수준 sync-wave `"0"` → `"1"` · Application 표의 숫자가 아니다) · 상태 없음(PVC 0) · cascade 삭제 = 검사 산출물뿐. 상세는 파일 머리 주석과 `../../../platform/policies/tests/README.md` §Application `platform-tests` · §재실행 모델 |

아래 2개는 T075 GP-2가 추가한 앱 Application이다(합계 24). 꼴은 플랫폼 표준이 아니라 계약 §Application 규약 syncPolicy 행 「앱 Application의 정확한 꼴」이다 — finalizer 있음 · project = env · destination `jt-<env>` · syncOptions `[ServerSideApply=true]`뿐(`CreateNamespace` · `Prune=confirm` · `Delete=confirm` 없음) · dev는 prune true · prod는 prune false. 검사 14.0이 그 꼴과 파일 결합(파일 하나에 문서 하나 · 이름 = 파일 이름)을 고정한다. wave는 계약 §sync-wave 단일 표의 앱 행에서 읽어 넣으며(코드 사본 `tests/validate.sh`의 `APP_WAVE` · 대조는 검사 7.1) 여기 옮겨 적지 않는다. 역할 · 첫 배포 선행 조건 · hook ES 운영 성질 · (prod) 노출 축소 규칙은 파일 머리 주석과 모노레포 `docs/runbooks/bootstrap.md` §3 T075.

| 파일 | Application | source.path | project | 관문 |
|---|---|---|---|---|
| `identity-admin-dev.yaml` | `identity-admin-dev` | `apps/identity-admin/overlays/dev` | `dev` | 밖 — 이 파일과 dev overlay는 관문 대상이 아니고 꼴은 검사(14.0 · 14.x)가 막는다(`apps/identity-admin/base/**`는 관문 대상) |
| `identity-admin-prod.yaml` | `identity-admin-prod` | `apps/identity-admin/overlays/prod` | `prod` | 안 — 파일 이름 `<이름>-prod.yaml` · `prod-approval` 운영자 승인(overlay `apps/identity-admin/overlays/prod/**`도 관문 대상) |

## `platform-argocd` — 자기 관리 Application이 하는 일

root(app-of-apps)가 이 디렉터리를 읽어 child `platform-argocd`를 만들고, 그 Application이 `bootstrap/argocd`(Argo CD 본체 + AppProject 5종 + Argo CRD 어노테이션 패치 + Ingress `argo.joshuatech.dev`(T043))를 서버 사이드 적용으로 **인수**한다.

**인수의 의미 — 소유권만 옮긴다.** 대상 객체는 운영자가 T040·T041 PR-A에서 `kubectl apply --server-side --field-manager=operator-bootstrap` 로 이미 넣어 둔 것들이다. 이 단계는 그 객체들의 필드 소유자를 `operator-bootstrap` → `argocd-controller` 로 바꿀 뿐, 워크로드를 새로 만들거나 다시 굴리지 않는다(렌더 결과가 같으면 no-op). Argo CD의 SSA 경로는 항상 force conflicts 이므로(gitops-engine `pkg/utils/kube/resource_ops.go:469` — `o.ForceConflicts = serverSideApply`) 필드 소유권 충돌이 오류로 표면화되지 않고 그대로 넘어간다.

source.path가 `platform/argocd`가 아니라 `bootstrap/argocd`인 이유와 `manifest-generate-paths`에 `../../clusters/oci-k3s/projects`를 함께 적는 이유는 `platform-argocd.yaml` 머리 주석과 `../../../platform/argocd/kustomization.yaml` 주석에 있다.

### 운영자 적용

머지하면 root가 자동 sync(`automated` + `selfHeal`)로 child를 만든다 — 폴링 주기(argocd-cm `timeout.reconciliation`) 안에 반영된다. 즉시 당기려면:

```bash
kubectl -n argocd annotate app root argocd.argoproj.io/refresh=normal --overwrite
```

### 확인(기준값)

```bash
kubectl -n argocd get app root platform-argocd                 # 둘 다 Synced/Healthy
kubectl -n argocd get pods                                     # AGE·RESTARTS 불변 = no-op 인수
kubectl -n argocd get appproject platform \
  -o jsonpath='{.metadata.managedFields[*].manager}{"\n"}'     # argocd-controller 포함
kubectl get crd applications.argoproj.io \
  -o jsonpath='{.metadata.annotations.argocd\.argoproj\.io/sync-options}{"\n"}'   # Delete=false,Prune=false
# 런타임에 채워지는 Secret 보존 확인: port-forward svc/argocd-server → admin 로그인 성공
```

파드가 재생성되거나 RESTARTS가 늘면 인수가 아니라 스펙 차이다 — 되돌리기 전에 `kubectl -n argocd get app platform-argocd -o jsonpath='{.status.operationState.syncResult}'` 로 차이 필드를 먼저 기록한다(Server-Side Diff에서 계속 OutOfSync로 남는 필드는 `ignoreDifferences` 후보).

### 되돌리기

1. 이 파일을 제거하는 PR을 머지한다. root는 `prune: false`라 child Application 객체는 클러스터에 남는다(정책상 자동 삭제 없음).
2. 그래도 지워야 하면 `kubectl -n argocd delete app platform-argocd`. **finalizer가 없으므로 cascade가 없다** — Argo CD 본체·AppProject·CRD는 그대로 남고 소유권만 놓는다.
3. 자동 sync 자체를 멈춰야 하는 상황이면 child만 패치해서는 안 된다(root의 selfHeal이 되돌린다). 정지 스위치는 `kubectl -n argocd scale sts argocd-application-controller --replicas=0` 하나다.

**금지:** `kubectl delete -k bootstrap/argocd`(AppProject·Argo CRD까지 함께 지운다) · 이 Application에 finalizer 추가 · `argocd app sync --prune`.

## `platform-policies` — 유일한 라이브 위험 구간

root가 child `platform-policies`를 만들고, 그 Application이 `platform/policies`(Namespace 14 · NetworkPolicy 97 · ResourceQuota 2 · LimitRange 2 · agent-view RBAC 12 = **127객체**)를 적용한다. 구성·매트릭스 대응표·기대 권한표는 `../../../platform/policies/README.md`.

**왜 위험 구간인가.** 이 저장소의 다른 Application은 워크로드를 바꾸지 않거나(`platform-argocd` = 필드 소유권만 이전) 정책이 깔린 뒤에 배포된다. 이 Application만 클러스터의 **패킷 필터를 처음으로 켠다.** 첫 sync에서 `argocd`(정책을 되돌릴 컨트롤러·repo-server가 사는 곳)와 `cloudflared`(T039 이후 운영자의 **유일한** SSH·kubectl 경로)에 `default-deny`가 걸리므로, 허용 규칙이 실제 트래픽과 어긋나면 되돌릴 손이 함께 끊긴다. 알려진 두 경로는 `allow-kube-api`가 kube-proxy DNAT **뒤** 주소와 매칭되지 않는 경우와, `deny-imds`가 CoreDNS 업스트림(169.254.169.254 가능성)을 함께 막는 경우다.

**그래서 머지 = 적용이 아니다.** 두 가능성은 적용 전에 실측으로 닫고(프로브 네임스페이스 · 노드 resolv.conf/CoreDNS Corefile), 적용 시각은 운영자가 쥔다.

### 운영자 적용(사전 점검 → 트리거)

```bash
# 0) 사전 점검(하나라도 미통과면 머지 금지)
#    - 프로브 ns 실측: allow-kube-api가 DNAT 후 주소로 매칭 · 프로브 통과 · 외부 443 except 형식 확인 후 ns 삭제
#    - 노드 A·B resolv.conf 업스트림과 CoreDNS Corefile forward 대상 확인(IMDS면 계약 개정 선행)
#    - 노드 A 대화형 SSH 세션을 열어 두고 `sudo k3s kubectl get ns` 동작 확인(1차 break-glass, 창 내내 유지)
#    - 기준값 캡처: kubectl get networkpolicy -A(0) · -n cloudflared get pods -o wide(2/2) ·
#      -n argocd get pods -o wide(RESTARTS) · -n default get endpoints kubernetes · argocd admin 로그인
kubectl -n argocd patch app root --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'   # 머지가 곧 적용이 되지 않게
# (PR 머지) → git -C "$REPO" checkout main && git -C "$REPO" pull --ff-only → 사전 점검 재확인
kubectl apply -f "$REPO/bootstrap/root-app.yaml"     # automated 복원 = 적용 시작(3-way merge)
```

### 확인(기준값)

```bash
kubectl -n argocd get app root platform-argocd platform-policies   # 전부 Synced/Healthy
kubectl get networkpolicy -A --no-headers | wc -l                  # 97
kubectl get ns -L pod-security.kubernetes.io/enforce               # 14개 ns에 라벨(kube-system 포함)
kubectl -n cloudflared get pods -o wide                            # 파드 이름·RESTARTS 불변
kubectl -n cloudflared logs deploy/cloudflared --since=5m | grep -Ei 'error|Unregistered|failed'   # 0
# 별도 창에서 새 터널 세션: kubectl get nodes · ssh ssh-a true · ssh ssh-b true
kubectl -n argocd logs deploy/argocd-repo-server --since=2m | grep -Ei 'no such host|i/o timeout|dial tcp'   # 0
kubectl -n kube-system logs deploy/coredns --since=5m | grep -Eic 'i/o timeout|SERVFAIL'                     # 0
kubectl get events -A --field-selector reason=FailedCreate | grep -ci podsecurity                            # 0
kubectl create token agent-view -n kube-system --duration=8h > /dev/null && echo token-ok
```

### 정지 스위치 · 되돌리기

```bash
# ① freeze — root의 selfHeal이 정책을 되살리는 것을 먼저 막는다
kubectl -n argocd scale sts argocd-application-controller --replicas=0
#    (터널이 죽었으면 노드 A 대화형 SSH 세션에서 `sudo k3s kubectl -n argocd scale ...`)
# ② 정책 일괄 삭제 — kube-router가 즉시 full sync 한다
kubectl delete networkpolicy -A -l app.kubernetes.io/part-of=platform-policies
# ③ 접근 복구 확인 → 원인 수정 PR 머지 → kubectl -n argocd scale sts argocd-application-controller --replicas=1
```

- **child만 `automated: null`로 패치하는 것은 무효다** — 이 Application 객체를 root가 git에서 관리하고 root는 `selfHeal: true`이므로 라이브 패치가 되돌려지고 `default-deny`가 재생성된다. freeze를 쓸 수 없으면 root와 child를 **둘 다** 패치한다.
- 선택자가 `app.kubernetes.io/part-of`인 이유: 리소스 추적 방식이 어노테이션이라(`bootstrap/argocd/argocd-cm.yaml:16`) `argocd.argoproj.io/instance` 라벨은 객체에 **존재하지 않는다**. 이 라벨은 NetworkPolicy 97 · ResourceQuota 2 · LimitRange 2 = 101객체가 매니페스트에 직접 갖고 있고, Namespace와 agent-view RBAC에는 없다(비상 삭제가 tester 경로와 ns를 함께 지우지 않게 하려는 의도).
- `automated.prune: false`라 **`git revert`만으로는 정책이 클러스터에서 사라지지 않는다.** 롤백 경로는 위 3단계뿐이다.
- **금지:** 이 Application의 cascade 삭제(Namespace 14개 삭제 시도 — 그래서 finalizer가 없다) · `argocd app sync --prune`(agent-view RBAC까지 prune) · `kubectl delete networkpolicy -A --all`(kube-system 포함).

## Application 추가 절차

1. 계약 §sync-wave 단일 표에 컴포넌트 행이 있는지 확인한다. 없으면 **계약을 먼저 고친다**(그 다음 `tests/validate.sh`의 `WAVE_TABLE`, 마지막이 이 디렉터리 — 순서를 뒤집지 않는다).
2. `platform-<component>.yaml` 1파일. `metadata.annotations["argocd.argoproj.io/sync-wave"]`(문자열)과 `spec.destination.namespace`는 그 표에서 **읽어서** 넣는다. 값을 README·주석·PR 본문에 옮겨 적지 않는다(표의 3열이 `-`이면 destination은 `kube-system`).
3. syncPolicy는 계약 §Application 규약의 플랫폼 표준. 상태를 가진 컴포넌트는 `Prune=confirm`·`Delete=confirm`을 반드시 포함한다.
4. `bash tests/validate.sh` — 검사 2(APP-SSA)와 7.1(WAVE 이름·경로·값)이 새 파일을 인정하는지 확인한다. 사람이 표와 눈으로 대조하지 않는다. (T075) 14.0도 이 디렉터리의 파일을 본다 — 파일 하나에 Application 문서 하나 · `metadata.name` = 파일 이름(확장자 뺀) · `spec.project`가 `dev` · `prod`인 Application은 이름이 `<pod>-<env>`(= `^(.+)-<project>$` — 승인 관문이 `*-prod.yaml` 파일 이름으로 prod Application을 알아본다). 앱 Application(`<pod>-dev` · `<pod>-prod`)은 계약 §Application 규약의 앱 꼴(finalizer · project = env · destination `jt-<env>` · syncPolicy)을 따른다. 새 pod는 계약 §validate.yml 3의 pod 표(와 딸린 표)에 행을 먼저 더한다(`tests/validate.sh` 사본과 함께 — 없으면 14.2 FAIL) · 파일 이름 = `<pod>-<env>.yaml` · sync-wave는 계약 §sync-wave 단일 표의 앱 행에서 읽는다(코드 사본 `APP_WAVE`).
5. 이 디렉터리 바로 아래에는 `*.yaml` · `*.yml` 파일과 이 `README.md`만 둔다(검사 11.6 — T075 보정 2026-11-18). kustomization 파일(세 이름 · 대소문자 무관)이 하나 생기면 Argo CD가 이 디렉터리를 directory source가 아니라 kustomize 렌더로 읽고, 다른 확장자(`.json` · `.jsonnet`)는 directory source가 Application으로 읽으며, 하위 디렉터리는 어느 검사의 열거에도 들지 않는다 — 모두 승인 관문(`*-prod.yaml`)과 파일 검사를 비켜 가는 길이라 금지한다(승인 관문 `classify`도 그런 경로를 바꾼 PR을 `need`로 본다).
