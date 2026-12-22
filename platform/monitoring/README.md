# platform/monitoring/ — 운영자 절차 (T098)

Grafana Cloud 수집기를 ns `monitoring`에 둔다. 차트 `k8s-monitoring` **4.5.0**(`helmCharts` — 저장소 `https://grafana.github.io/helm-charts` · release `k8s-monitoring` ·
`includeCRDs: true`)이 **CRD 1**(`alloys.collectors.grafana.com` — 삭제 보호 패치) · **alloy-operator**(Deployment · ns `monitoring`만 감시 · 차트 RBAC 끔) · **kube-state-metrics** ·
**node-exporter**(DaemonSet · hostNetwork) · **`Alloy` CR 2**(`k8s-monitoring-alloy-metrics` · `k8s-monitoring-alloy-logs`)와 그 설정 ConfigMap · release-info ConfigMap을 만들고,
이 디렉터리의 순수 매니페스트가 RBAC **6장**을 더한다 — `rbac-alloy.yaml`(Alloy 인스턴스 4장: ClusterRole/CRB `k8s-monitoring-alloy` · Role/RB `k8s-monitoring-alloy-credentials`) ·
`rbac-operator.yaml`(alloy-operator 2장: Role/RB `k8s-monitoring-alloy-operator` — T098 보정 2026-12-15 리뷰 r1 A-6). 합계 렌더 **23장**(차트 17 + 정적 6 · 렌더 sha256
`a823d79497629960fdb06513269162e4cdb6487ea8f72d5911d537e6d0349282` — 2026-12-15). 수집기 워크로드(StatefulSet `k8s-monitoring-alloy-metrics` · DaemonSet
`k8s-monitoring-alloy-logs` · 그 Service · SA)는 **렌더에 없다** — alloy-operator가 런타임에 두 `Alloy` CR에서 만든다(그래서 CR `spec`이 수집기의 계약이고, 검사 17 ⑫가 그
`spec`을 판별 기록값 · 키 집합으로 통째로 고정한다).
Argo CD Application **`platform-monitoring` 하나**가 이 디렉터리를 적용한다(계약 `gitops-repo.md` §sync-wave 단일 표의 `monitoring` 행). 값 · 꼴의 정본은 모노레포 계약
`gitops-repo.md` §validate.yml 4 「(T098) `platform/monitoring` 렌더」 줄(검사 17 MON) · `network-policy.md` §hostNetwork · 호스트 네임스페이스 예외 · `data-model.md` §8
(kv `platform/grafana-cloud`)이고, 설계 근거는 모노레포 `.superpowers/t098/research/brief.md` ⑩(결정 1–15)와 컨트롤러 판단 DJ-1–DJ-6이다.

| 파일 | 내용 |
|---|---|
| `kustomization.yaml` | `resources` 2(정적 RBAC) + `helmCharts` k8s-monitoring 4.5.0(values는 모두 `valuesInline`) + `patches` 1(CRD 삭제 보호). 차트 함정 · 만들지 않는 것 · 되돌리기 요약은 머리 주석 |
| `rbac-alloy.yaml` | Alloy 인스턴스 RBAC 정적 4장 — ClusterRole `k8s-monitoring-alloy`(발견 · replicasets · `nodes/metrics` — **`secrets` 없음**) + CRB · Role `k8s-monitoring-alloy-credentials`(ns `monitoring` · Secret `grafana-cloud-credentials` 하나 `get`) + RB. 주체 = 두 Alloy SA |
| `rbac-operator.yaml` | alloy-operator RBAC 정적 2장 — Role `k8s-monitoring-alloy-operator`(ns `monitoring` · 규칙 다섯: `alloys`(+status · finalizers) · `secrets` · `serviceaccounts` · `services` · `apps` `daemonsets` · `statefulsets` · `leases` · `events` — **`rbac.authorization.k8s.io` · `bind` · `escalate` · networking · autoscaling · policy 없음**) + RB(주체 = operator SA). 근거(차트 file:line · 내장 alloy 차트 렌더)는 파일 머리 주석 |

> **머지 = 배포다(automated).** 머지 **전** §0의 선행 조건을 전부 확인한다 — 특히 **P1 · P2**(kv 시드와 G-PR1의 ExternalSecret `grafana-cloud-credentials` SecretSynced):
> Secret이 없으면 Alloy의 `remote.kubernetes.secret`이 실패해 수집기가 Unhealthy로 남는다(Argo는 CR health를 모른다 — Application은 Synced/Healthy로 보일 수 있다 · §1).

- **이 저장소에 비밀은 없다.** 목적지 셋(prometheus · loki · otlp)의 URL · basic auth username · 토큰은 모두 Secret `grafana-cloud-credentials`(ESO · kv `platform/grafana-cloud` 키 7)의
  **키 이름**으로만 가리킨다(`destinations.*.secret.create: false` · `urlFrom` · `usernameKey` · `passwordKey: token`). 그 ExternalSecret은 이 디렉터리가 아니라 `secrets/monitoring/`
  (배달자 `platform/secrets` — 검사 7.3 단일 소유)에 있다.
- **전역 `namespace:` 변환기 · `commonLabels`가 없다**(클러스터 범위 객체에 ns가 찍힌다 — cert-manager · cnpg · kafka 선례).
- 로컬 재현(리뷰어용 — 차트 내려받기에 네트워크가 필요하다):
  ```bash
  kustomize build --enable-helm platform/monitoring   # 문서 23(CRD 1 · SA 3 · ConfigMap 3 · ClusterRole 2 · CRB 2 · Role 2 · RB 2 · Service 3 · DaemonSet 1 · Deployment 2 · Alloy 2)
  bash tests/validate.sh                              # 검사 17 MON 그룹 PASS 한 줄(저장소 루트 — G-PR1의 ES가 있어야 ② 뒤쪽이 통과한다)
  ```
- **sync-wave 숫자는 여기 적지 않는다.** 정본은 계약 `gitops-repo.md` §sync-wave **단일 표**, 코드 사본은 `tests/validate.sh`의 `WAVE_TABLE` 하나뿐이다. 이 디렉터리는 리소스 수준
  wave를 쓰지 않는다 — CRD는 Argo의 kind 순서로 먼저 적용되고 CR 둘은 Application의 `SkipDryRunOnMissingResource=true`로 첫 sync의 dry-run을 지난다(브리프 ⑩-6).

## 0. 선행 조건(머지 전 — 하나라도 미충족이면 머지하지 않는다)

| # | 조건 | 확인 |
|---|---|---|
| P1 | 운영자가 kv `platform/grafana-cloud`에 **키 7**(`metrics_url` · `metrics_username` · `logs_url` · `logs_username` · `traces_url` · `traces_username` · `token`)을 시드했다 — Grafana Cloud 스택 Access Policy(scope `metrics:write` · `logs:write` · `traces:write`) 토큰 하나 + 신호마다 instance/user ID + URL 셋(data-model §8). 값은 화면 · argv · 파일에 0(JSON stdin · `-cas=0` — 모노레포 운영자 블록) | 운영자 블록의 키 이름 대조(값 0) |
| P2 | **G-PR1**(gitops `secrets/monitoring/` ExternalSecret `grafana-cloud-credentials` + 배달자 한 줄 + `monitoring` egress 정책 두 행 — kube-system traefik 9100 · 노드 A·B 9100)이 머지됐고 ES가 `SecretSynced`, Secret 키가 7개다(값은 보지 않는다) | `kubectl -n monitoring get externalsecret grafana-cloud-credentials` · `kubectl -n monitoring get secret grafana-cloud-credentials -o 'go-template={{range $k,$v := .data}}{{$k}}{{"\n"}}{{end}}'` — **키 이름만** 찍는다(값을 찍는 `-o jsonpath='{.data}'` · `-o yaml` · `describe`를 쓰지 않는다 — T098 보정 2026-12-15 리뷰 r1 F2 · ES 파일 머리 주석과 같은 명령). agent-view에 `secrets` get이 없으면 운영자가 돌린다 |
| P3 | PR-A(#66 — `platform/authentik` · 검사 15)가 main에 있다(이 브랜치의 base) | `git log main` |
| P4 | `bash tests/validate.sh` FAIL 0 · 검사 17 MON 그룹 PASS(저장소 루트) | CI `validate` |
| P5 | 노드 A RAM 여유 — 예상 증가 A ≈ 0.4–0.6 GiB · B ≈ 0.2–0.35 GiB(브리프 ⑥ · ⑩-7) | 모노레포 `ram-budget` 하네스(T097) |

## 1. 첫 배포 순서 · 증상표

머지 → 자동 sync → CRD(kind 순서상 먼저) · RBAC · ConfigMap · Service · Deployment(operator · KSM) · DaemonSet(node-exporter) · `Alloy` CR 2 → operator가 CR을 조정해
StatefulSet `k8s-monitoring-alloy-metrics`(노드 A) · DaemonSet `k8s-monitoring-alloy-logs`(노드 둘)와 그 Service · SA를 만든다 → Alloy가 Secret을 읽고 목적지로 보낸다.

| 증상 | 원인 · 조치 |
|---|---|
| operator 로그에 `forbidden` · CR이 조정되지 않음 | VD-T098-c(권고 B — `WATCH_NAMESPACE=monitoring` + Alloy `rbac.create: false` + **operator 차트 RBAC 끔 · 정적 Role 다섯 규칙**(T098 보정 2026-12-15 리뷰 r1 A-6))가 실제로 모자란 경우다. `forbidden`의 리소스 · 동사가 `rbac.authorization.k8s.io`(또는 `bind` · `escalate`) **밖**이면: 계약 검사 17 MON ④ 줄 → `rbac-operator.yaml` → `tests/validate.sh` `MON_RBAC_RULES` 순서로 **그 리소스 · 동사만** 더한다(별도 PR). `rbac.authorization.k8s.io` · `bind` · `escalate`가 필요해 보이면 **여기서 멈추고 여쭌다**(DJ-3 — 차트 기본 RBAC로 되돌리는 것은 사전 승인하지 않았다) |
| Alloy UI · 로그에 `remote.kubernetes.secret` 오류(`forbidden` · `not found`) | P2 미충족(Secret 없음) 또는 VD-T098-b(이름 지정 `get`만으로 부족 — `list` · `watch` 필요). 후자면 계약 검사 17 ④ 줄 → `rbac-alloy.yaml` 순서로 고친다 |
| 수집기 파드 없음 · Application은 Healthy | Argo는 `Alloy` CR health를 모른다(VD-i) — `kubectl -n monitoring get alloys.collectors.grafana.com,sts,ds,pods`로 본다 |
| node-exporter `CreateContainerError`(seccomp) | 컨트롤러 판단 VD — `containerSecurityContext.seccompProfile: RuntimeDefault`가 hostNetwork node-exporter에서 실패하면 **그 키만** 빼고 기록한다(`Unconfined`로 바꾸지 않는다) |
| 스크레이프 timeout(traefik 9100 · node-exporter 9100) | G-PR1의 egress 행(VD-T098-d — kube-router가 ipBlock 규칙으로 통과시키는가) |

## 2. values 대조(렌더 결과에서 — 검사 17 MON이 기계로 본다)

| 요구 | values | 렌더에서 보이는 것 · 검사 |
|---|---|---|
| 목적지 셋 · 자격 = Secret 하나 | `destinations.{prometheus,loki,otlp}`(`secret.create: false` · `urlFrom` · `usernameKey` · `passwordKey: token`) · otlp `protocol: http` · traces만 | Secret 0 · `remote.kubernetes.secret` 3 = `grafana-cloud-credentials`/`monitoring` · ConfigMap data 키 정확 · 내보내기 컴포넌트 9 · 목적지 주소 3 · `headers` 2 = 기록 · 자격 참조는 그 목적지 컴포넌트 안에서만(17.2 — r1) |
| 앱 파드 자동 발견 · SA 토큰 0 | `annotationAutodiscovery`(ns `jt-dev` · `jt-prod` · 포트 이름 `web-metrics\|metrics` · `bearerToken.enabled: false` · `outbox_.*`) | 비지 않은 `bearer_token_file`은 kubelet · kubelet_resources · cadvisor 직속뿐 · `_file` 속성 · SA 토큰 경로 · `http_headers` · `local.file` · `oauth2` 0 · 플랫폼 스크레이프 `honor_labels = true`(17.3 — r1) |
| Alloy 설정 전체(r2 — 리뷰 rr1 N1–N4) | `collectors.*.extraConfig` · `extraDiscoveryRules` · `extraLogProcessingStages`와 values 전부(설정 글자를 만든다) | 두 `config.alloy` sha256 = 판별 기록값 · 컴포넌트(경로 · 이름 · 라벨) · 대상 재작성 rule · kubelet 계열 토큰 대상 출처 · 파일 읽기 컴포넌트 · 경로 rule = 기록 · 점 옆 공백 판독 실패 · 주소 · 자격 참조 = 모든 컴포넌트 · SA 토큰 경로 해독 · 글롭(17.14 · 17.0 · 17.2 — 고치는 절차 §9) |
| 최소 권한 | `alloy-operator.ownNamespaceOnly: true` · `rbac.create: false`(r1) · `rbac.createClusterRoles: false` · `collectorCommon.alloy.rbac.create: false` · KSM `collectors` 12(secrets · configmaps 없음) + 정적 `rbac-alloy.yaml` · `rbac-operator.yaml` | ClusterRole 둘 · 모든 역할 규칙 = 기록(KSM 열둘 · operator 다섯) · `impersonate` · `bind` · `escalate` · `nodes/proxy` · `pods/exec` · `serviceaccounts/token` · `*` 0 · 바인딩 넷 · 파드 SA 고정 · `WATCH_NAMESPACE=monitoring`(17.4 — r1) |
| 호스트 접근 최소 | node-exporter `hostPID: false` · textfile hostPath 읽기 전용 · `extraArgs`(기본 fs-types-exclude 포함) · alloy-logs `mounts.dockercontainers: false` | hostPath 넷 읽기 전용 · `HostToContainer` 하나(17.5) |
| 컨테이너 강화 | `collectorCommon.alloy.alloy.securityContext`(drop ALL + NET_BIND_SERVICE · RuntimeDefault) · `enableReporting: false` · node-exporter drop ALL · RuntimeDefault | 17.6 |
| 배치 | alloy-metrics `[small, statefulset, singleton]` · `role: platform` / alloy-logs `[small, filesystem-log-reader, daemonset]` / operator · KSM `role: data` | 17.7 |
| OTLP 수신(트레이스만) | `applicationObservability.receivers.otlp.{grpc 4317, http 4318}` · `destinations: [prometheus, otlp]` · logs 끔 · **metrics 끔**(r1 A-5) | CR extraPorts 둘(항목 키 정확 — hostPort · nodePort 0) · Service 셋 spec 정확(17.8) · receiver output = traces만(17.11) · validate 5.4 HELM_PORT_KEYS |
| 수집기 워크로드의 꼴 | `collectorCommon` · `collectors.*`(이미지 · RBAC · 강화 · mounts · 배치 · resources) | CR `spec` = 판별 기록값(`MON_CR_SPECS` — 글자) · 키 집합(계약) — extraContainers · initContainers · serviceAccount · service · envFrom · extraEnv · configMap 내용/이름/키 0(17.12 — r1) |
| 훅 0 | `alloy-operator.waitForAlloyRemoval.enabled: false` | Job · 훅 어노테이션 0(17.9) |
| CRD 하나 + 삭제 보호 | `includeCRDs: true` + kustomize 패치 | 17.10 |
| 기능 범위 | 클러스터 지표 · 호스트 지표 · 자동 발견 · 앱 관측(OTLP) · 파드 로그(costMetrics · profiling · clusterEvents 끔) | release-info feature 다섯 · `prometheus.operator.*` 0(17.11) |
| 이미지 digest | KSM `image.sha` · node-exporter · operator `image.digest` · `collectorCommon.alloy.image` · `configReloader.image` | 17.1(CR spec 포함 — validate 4b가 못 보는 자리) |

### 플랫폼 스크레이프 허용 목록(T098 보정 2026-12-15 — 리뷰 r1 F4 · F5 · F6)

`collectors.alloy-metrics.extraConfig`의 `prometheus.scrape "platform"`(`honor_labels = true` — 신뢰하는 플랫폼 파드가 노출한 `namespace` 라벨을 대상 라벨이 덮지 않는다)
→ `prometheus.relabel "platform"` keep(`<job>;<지표 이름>` 정규식 — 소스마다 **소비하는 지표만**). 대상 (ns · `app.kubernetes.io/name` · 포트)은 라이브 실측
(2026-12-14 agent-view)과 맞췄다. 소비처 = 모노레포 `infra/grafana/alert-rules.json`(경보 13 · `MetricsAbsent` 조건 6) · `infra/grafana/dashboards/*.json`(셋) ·
`specs/003-platform-foundation/plan.md` §Observability 표. 지표를 더 쓰려면 소비처(경보 · 대시보드)와 이 표 · keep 정규식을 같은 PR에서 바꾼다(활성 시리즈 예산 VD-e).

| 소스(job) | ns · 포트 | keep(지표) | 근거(소비처) |
|---|---|---|---|
| `platform/argocd-application-controller` | argocd 8082 | `argocd_app_info` | 경보 `ArgoAppOutOfSync` · `ArgoAppUnhealthy` · `MetricsAbsent`(absent(argocd_app_info)) |
| `platform/traefik` | kube-system 9100 | `traefik_service_request_duration_seconds_count` | 대시보드 pod-error-rate(5xx 비율 · 코드별 요청률) |
| `platform/postgresql` | data 9187 | `cnpg_collector_last_available_backup_timestamp` · `barman_cloud_cloudnative_pg_io_.*` | 경보 `CnpgBackupStale` · `MetricsAbsent` / plugin-barman-cloud 백업 지표 가족(F4 — 플러그인 백업이라 in-tree 지표는 비거나 0일 수 있다: 경보가 어느 이름을 쓸지는 **T096 라이브에서 확정**(VD) — 그때까지 두 가족을 함께 보낸다) |
| `platform/cloudnative-pg` | cnpg-system 8080 | (`up`만) | 소비 지표 없음 — 대상 단절 감시만 |
| `platform/kafka` | data 9404 | `kafka_server_replicamanager_underreplicatedpartitions` | 대시보드 outbox-kafka(under-replicated) |
| `platform/external-secrets` | external-secrets 8080 | `externalsecret_status_condition` | 대시보드 pod-error-rate(ES Ready=False) · plan 「알림 없는 대시보드 지표」 |
| `platform/cert-manager` | cert-manager 9402 | `certmanager_certificate_expiration_timestamp_seconds` | 경보 `CertExpiringSoon` · `MetricsAbsent` |
| `platform/vault` | vault 8200 `/v1/sys/metrics?format=prometheus` | `vault_core_unsealed` | 경보 `VaultSealed` · `MetricsAbsent` |
| 모든 대상 | — | `up` | 스크레이프 단절(대상 health) |

그 밖의 소스(이 표 밖 — 차트 기본 허용 목록 · `includeMetrics`): kubelet · cadvisor(`kubelet_volume_stats_*` → `PvcUsageHigh` · `container_memory_working_set_bytes` → node-ram-budget) ·
kube-state-metrics(`kube_resourcequota` → `QuotaNearLimit` · `kube_job_status_failed` → `UpgradeJobFailed` · `kube_pod_*` · `kube_node_status_allocatable` → 대시보드 ·
`kube_pod_status_ready` 추가) · node-exporter(`node_memory_*` · `node_filesystem_*` → `NodeMemoryHigh` · `NodeDiskLow` · `node_uname_info` · `platform_backup_last_success_timestamp`
추가 → `PlatformBackupStale` · `MetricsAbsent`) · 앱 자동 발견(`outbox_.*` → `OutboxOldestPending` · 대시보드). ⚠ `honor_labels = true`이므로 플랫폼 대상이 노출한 지표에
`job` 라벨이 있으면 keep 판정의 `job`이 바뀌어 그 지표가 떨어진다 — 지금 여덟 대상의 keep 지표에는 없다고 보고 있다(VD-h와 함께 라이브 확인).

## 3. 배포 뒤 확인(읽기 전용 — agent-view)

```bash
kubectl -n monitoring get alloys.collectors.grafana.com,deploy,sts,ds,pods -o wide   # operator · KSM(노드 B) · alloy-metrics(노드 A) · alloy-logs · node-exporter(노드 둘) Ready
kubectl -n monitoring logs deploy/k8s-monitoring-alloy-operator --tail=50            # forbidden 0(VD-c)
kubectl -n monitoring logs sts/k8s-monitoring-alloy-metrics -c alloy --tail=100      # remote.kubernetes.secret · remote_write 오류 0(VD-a · VD-b)
kubectl top pods -n monitoring                                                       # VD-f(alloy-metrics RAM · CPU 500m throttling)
```
판정은 모노레포 하네스(T096 `observability` · `cluster.tests.ps1` mon-1)와 Grafana Cloud `grafanacloud_instance_active_series`(VD-e — 8000 미만 · 넘으면 브리프 ⑩-11 축소안).

## 4. 로그 수집 메모

- 파드 로그 전부 → Loki(라벨 `app` = `app.kubernetes.io/name` — T096 선택자 `{app="identity-admin"}`). Vault 감사 로그는 stdout으로 이미 나간다(`docs/runbooks/bootstrap.md`).
- drop(INFO 이하): ns `argocd` 전체 · ns `data`의 Strimzi 컨테이너(`kafka` · `topic-operator` · `user-operator` · `strimzi-cluster-operator`). Strimzi는 **컨테이너 이름**으로 고른다 —
  operator 파드에는 `app.kubernetes.io/name` 라벨이 없다(라이브 실측: `name=strimzi-cluster-operator`뿐). pg · dragonfly 로그는 남긴다. Traefik 4xx/5xx 필터는 원천(노드 A
  `traefik-config.yaml` accessLog filters)에 있어 여기서 다시 거르지 않는다.
- (T098 보정 2026-12-15 — 리뷰 r1 F7) Strimzi 규칙 = `^\S+ \S+ (INFO|DEBUG|TRACE)\s`(Alloy 문자열에서는 `\\S` · `\\s`) — **대소문자를 가리고** log4j 수준 자리(세 번째 낱말)에
  고정한다. 세 파드의 log4j2 꼴은 모두 「<날짜> <시각> <수준> …」이다: operator = 차트 `050-ConfigMap-strimzi-cluster-operator.yaml`의 `%d{yyyy-MM-dd HH:mm:ss} %-5p %c{1}:%L - %m%n` ·
  브로커 = Strimzi 기본 `%d{yyyy-MM-dd HH:mm:ss,SSS} %p %m (%c) [%t]%n` · 엔터티 operator = Strimzi 기본 `%d{yyyy-MM-dd HH:mm:ss} %-5p [%t] %c{1}:%L - %m%n`(브로커 · 엔터티
  꼴은 operator 내장 기본값 — 2026-12-15 agent-view 토큰 만료(00:02 KST)로 표본 대조를 하지 못했다 → **VD-T098-g**). 전에는 `(?i)` · 공백 사이 수준 낱말이라 메시지 본문의
  「info」 글자로 WARN/ERROR 줄도 버렸다. 여러 줄 스택 트레이스의 이어진 줄은 맞지 않아 남는다.
- Alloy 문자열 안의 정규식 단어 경계는 `\\b`로 적는다(Alloy 문자열 이스케이프 `\b`는 백스페이스다 — 사전 조사 초안 v4의 argocd 규칙이 이 결함으로 아무것도 거르지 못했다).

## 5. 되돌리기 · 삭제 순서

(T098 보정 2026-12-15 — 리뷰 r1 F3) Application은 `prune: false` · `selfHeal: true`다 — revert 머지는 객체를 지우지 않고, **git에 아직 있는 객체를 손으로 지우면 Argo가 곧바로
다시 만든다**. 수집기 워크로드(StatefulSet · DaemonSet · Service · SA)는 operator가 CR에서 만들므로 operator가 CR보다 먼저 사라지면 CR이 finalizer에 걸려 남고 워크로드가
고아가 된다(제거 훅 Job을 껐으므로 순서는 이 절차가 맡는다). 순서:

1. **revert PR을 먼저 머지한다**(이 디렉터리를 G-PR2 전 꼴로 — `platform-monitoring`이 이 객체들을 더 이상 원하지 않게). Argo가 리비전을 잡아 객체들을 「지워야 할 것(prune 대기)」으로
   보이는지 확인한다(`prune: false`라 지우지 않는다 · 다시 만들지도 않는다).
2. `Alloy` CR 둘을 지운다 — operator가 **살아 있는 동안**:
   `kubectl -n monitoring delete alloys.collectors.grafana.com k8s-monitoring-alloy-metrics k8s-monitoring-alloy-logs --wait=false`
   operator(helm-operator)가 릴리스를 지우며 StatefulSet · DaemonSet · Service · SA · 릴리스 Secret(`sh.helm.release.v1.k8s-monitoring-alloy-*`)을 거두고 finalizer를 뗀다
   (CR의 `helm.sdk.operatorframework.io/uninstall-wait` 어노테이션).
3. 다음이 모두 비어 있을 때까지 기다린다: `kubectl -n monitoring get alloys.collectors.grafana.com,sts,ds,svc,sa -o name | grep -E 'alloy-(metrics|logs)'`.
4. 그다음 operator Deployment `k8s-monitoring-alloy-operator` → 나머지(KSM · node-exporter · RBAC · ConfigMap · Service).
5. CRD `alloys.collectors.grafana.com`은 `Delete=false,Prune=false`(계약 §삭제 보호)라 Argo가 지우지 않는다 — CR이 남아 있으면 지우지 않는다(CR과 수집기가 함께 사라진다).

- ⚠ **CR이 없어지기 전에 Application `platform-monitoring`을 지우지 않는다** — `resources-finalizer.argocd.argoproj.io`의 cascade가 operator와 CR을 순서 없이 함께 지워 CR이
  finalizer에 걸린다(`Delete=confirm`이 승인 어노테이션 한 겹을 더 요구하지만 순서는 지키지 않는다).
- **고착 복구**(operator가 먼저 사라져 CR이 `Terminating`으로 남은 경우): `kubectl -n monitoring patch alloys.collectors.grafana.com <이름> --type merge -p '{"metadata":{"finalizers":null}}'`
  로 finalizer를 뗀 뒤, 고아가 된 StatefulSet `k8s-monitoring-alloy-metrics` · DaemonSet `k8s-monitoring-alloy-logs` · 같은 이름의 Service · SA · 릴리스 Secret
  `sh.helm.release.v1.k8s-monitoring-alloy-*`를 지운다(`kubectl -n monitoring get secret -o name | grep sh.helm.release.v1.k8s-monitoring-alloy` — 이름만 본다).
- 운영자 명령이다(에이전트는 `delete` · `patch`를 하지 않는다).

## 6. 편차 · 받아들인 위험(report · build-notes에 옮긴다)

| 항목 | 내용 | 후속 |
|---|---|---|
| CPU limit | preset `small`이 Alloy CPU limit 500m을 강제한다(values `cpu: null`로 지워지지 않는다 — 실측). 저장소 관례(CPU limit 없음)의 편차 | VD-f(throttling) · 차트 판 올림 때 다시 본다 |
| Argo `controller.metrics` | 과제 문면의 「Argo `controller.metrics` 어노테이션」은 전제 불성립 — Argo CD는 upstream `install.yaml`로 설치돼 helm 값이 없고 metrics Service 셋이 이미 있다 | 없음 |
| Traefik 4xx/5xx | Alloy가 아니라 Traefik 원천(accessLog filters `statuscodes: "400-599"`)에서 거른다 | 없음 |
| CVE-2026-75889 | Alloy v1.18.1(4.5.0 고정 판)은 영향 판이지만 전제(`prometheus.operator.servicemonitors` + ServiceMonitor 쓰기)가 없다 — 기능 끔 · CRD 없음 · 검사 17 ⑪이 `prometheus.operator.*` 0을 고정 | Renovate PR(4.6.x · Alloy ≥ 1.19) — 과제 완료 뒤(DJ-2 · UD-13a′) |
| Alloy root 실행(리뷰 r1 A-8) | 두 CR 모두 이미지 기본 root(alloy-logs는 노드 로그 파일을 읽는 데 필요) · `readOnlyRootFilesystem` 없음 · 보완 통제 = drop ALL + NET_BIND_SERVICE · RuntimeDefault · privileged 아님 · CR spec 고정(⑫) | alloy-metrics 비루트(UID 473) · readOnlyRootFilesystem = T116 후보 |
| operator 권한(리뷰 r1 A-6 — 해소) | 전에는 ns `monitoring` 안 Role에 RBAC `bind` · `escalate` · networking · autoscaling · policy 쓰기를 받아들였다. r1에서 차트 RBAC를 끄고 정적 Role 다섯 규칙으로 좁혔다 — 남는 것은 ns `monitoring` 안 `secrets` 생성 · 읽기(helm 릴리스 저장소 — 같은 ns의 `grafana-cloud-credentials`도 읽을 수 있다)와 StatefulSet · DaemonSet 쓰기(그 ns의 SA로 파드를 띄울 수 있다) | VD-T098-c(라이브 forbidden 0) · VAP(아래) |
| **UD-10 — 액세스 로그 · OpenFGA 원문을 거르지 않고 보낸다**(리뷰 r1 A-1 · 사용자 결정 2026-12-15 「그대로 보낸다」 — 권고는 「지운다」였다) | Traefik 4xx/5xx 액세스 로그 줄의 쿼리 문자열(`/session/check?sub=&sid=` — 사용자 UUID · 세션 해시, T075 실측)과 접속 IP(`Cf-Connecting-Ip` · ClientHost), OpenFGA 로그의 `raw_request` · `raw_response`(T082 R-14)가 **필터 없이 Grafana Cloud Loki(외부 SaaS · 보존 30일)** 로 간다. 개인 식별 가능 정보가 외부에 30일 남는다는 위험을 사용자 결정으로 받아들였다 | report 위험 줄 · build-notes(UD-10 · R-14 닫힘). 거르기로 바꾸면 `podLogsViaLoki.extraLogProcessingStages`에 `stage.replace`(쿼리 · IP 가림)를 더하는 PR |
| 앱 자동 발견 `honor_labels`(리뷰 r1 A-7) | 차트 annotationAutodiscovery의 `prometheus.scrape`는 `honor_labels = true`가 하드코딩이다 — 앱 파드(jt-dev · jt-prod)가 노출 지표에 `namespace` · `cluster` 같은 라벨을 넣으면 env 경계 라벨을 위조할 수 있다(dev 지표가 prod로 보이게) | 받아들임 — 앱 지표는 `outbox_.*`(+ `up`)만 keep · T116 후보(차트 values로 끌 수 있게 되면 · 또는 relabel로 `exported_*` 정규화) |
| 차트 재다운로드 digest 미검증(리뷰 r1 A-9) | Argo repo-server는 렌더 때마다 차트 tgz를 저장소에서 다시 받고 digest를 대조하지 않는다(검사 17 ⓪의 tgz sha256 대조는 CI에서만) — 기존 helmCharts 꼴(authentik · openfga · cnpg · kafka 등)과 같다 | T116 후보(OCI 차트 digest 핀 · 미러) |
| Argo가 `Alloy` CR health를 모름(리뷰 r1 F10 · VD-i) | Application은 Synced/Healthy인데 수집기 파드가 없을 수 있다 — 판정은 §3 · 모노레포 하네스 | argocd-cm `resource.customizations.health.collectors.grafana.com_Alloy` Lua = 관문 경로(`platform/argocd` 자리표시 · bootstrap) 변경이라 T116 후보 |
| VAP 백스톱(리뷰 r1 제안) | 검사 17은 저장소 렌더를 본다 — 클러스터에서 operator · 누군가가 ns `monitoring`에 직접 만드는 객체는 못 본다. ValidatingAdmissionPolicy로 ns `monitoring`의 RoleBinding · 파드 SA · `Alloy` spec 키를 막는 백스톱 | T111 / T116 후보 |
| node-exporter `seccompProfile` | 컨트롤러 판단으로 RuntimeDefault를 더했다(차트 기본 없음) | 라이브 VD — 실패하면 그 키만 뺀다 |
| 공용 `chart_cache_ok` | `tests/validate.sh`의 함수는 T082(검사 16)의 같은 함수와 바이트까지 같았다 — G-PR2를 main `3ed1a73` 위로 옮길 때(2026-12-22) G-PR2 쪽 사본을 지우고 main 정의 하나를 15.0 · 16.0 · 17.0이 함께 쓴다 | 해소(2026-12-22) |
| Alloy 설정 기록 갱신(리뷰 rr1 N1–N4 — r2 · 재리뷰 rr2 R2-3 — r3) | 설정 sha256(ⓐ)은 **변경을 드러낼 뿐** 막지 않는다 — 같은 PR이 기록값을 고치면 통과한다. 그래서 ⓑ–ⓔ(허용 이름 · 대상 재작성 · 토큰 출처 · r3 토큰 전송 보안 · 디텍터 컴포넌트 · 파일 읽기 · SA 토큰 경로 · 주소 이름 꼴)가 의미로 막는다. **허용 컴포넌트 안의 값 변경은 ⓐ만 잡는다**(r3 기록 = kubelet 계열 셋 `scheme` · `tls_config` 값 · `otelcol.processor.resourcedetection` 내용 전부뿐 — 그 밖 값: 예 `discovery.kubernetes "platform_pods"` namespaces 확대 · `remote_write` external_labels에 `sys.env(…)` · keep 정규식 · 앱 자동 발견 대상의 SSRF). 목적지는 정규 Grafana Cloud지만 보내는 범위 · 데이터가 바뀐다 | §9 절차 — `MON_CFG_SHA`를 고치는 PR은 본문에 옛 → 새 `config.alloy` diff를 **반드시** 붙이고 리뷰어가 §9 점검표로 본다(CI가 diff 검토를 강제하지는 않는다) |
| SA 토큰 경로 판정의 한계(r2 ⓔ) | 문자열을 함수로 만드는 꼴(`string.join` · `string.format` · `sys.env`)은 해독 판정이 따라가지 못한다 — 파일을 읽는 자리(ⓔ 파일 읽기 컴포넌트 · `_file` 속성 ③)는 기록 정확 일치라 막히고, 그 밖 자리의 경로 글자는 읽히지 않는다 | 없음(파일을 읽는 자리가 모두 기록) |
| 묵시적 자격 읽기(재리뷰 rr2 R2-1 — r3) | 설정 글자에 경로 문자열 없이 SA 토큰 파일을 읽는 컴포넌트는 ⓔ가 보지 못한다 — 예: `otelcol.processor.resourcedetection`의 디텍터 `openshift`(기본 토큰 = `/var/run/secrets/kubernetes.io/serviceaccount/token` · `address`로 Authorization 헤더 전송 — contrib `internal/openshift/config.go`) · `consul`(`address` · 자기 `token`) · 클러스터 안 기본 인증을 쓰는 `discovery.kubernetes` · `otelcol.processor.k8sattributes`(목적지는 `api_server` 금지 · 주소 속성 대조로 클러스터 API에 묶인다) | 지키는 것 = 컴포넌트 허용 목록(ⓑ) · resourcedetection 내용 전부 기록 · kubelet 셋 값 기록(ⓓ r3) · 주소 이름 꼴 대조(② r3) — 새 종류는 계약 ⑭ ⓑ를 먼저 고치는 결정이다 |

## 7. 판 올림

- 4.5.1 이후는 **Renovate PR로만**(VD-7 옵션 A). 판 올림 PR은 ① `kustomization.yaml` version · tgz sha256 주석 ② `tests/validate.sh` 기록값 넷(`MON_CHART_PINS` · `MON_ALLOY_TAGS` ·
  `MON_IMAGE_PINS` — 같은 대입 문자열 안에 새 판 행을 더하고 옛 판 행은 남긴다 · `MON_CR_SPECS` — 새 판의 `<판>/<CR 이름>=<spec JSON>` 줄 둘을 더한다) ③ 이미지 digest 다섯(values)
  ④ 렌더 사본 `tests/fixtures/mon-render/ok`를 함께 바꾼다. values(resources 등)만 바꾸는 PR도 CR spec이 바뀌면 `MON_CR_SPECS`의 그 판 행을 고친다.
  ⑤ (r2) Alloy 설정 기록(§9 — `MON_CFG_SHA`에 새 판 행 `<판>/<ConfigMap>` 둘을 더하고 옛 판 행은 남긴다 · ⓑ–ⓔ 기록 행은 렌더대로 고친다).
  렌더 꼴(객체 · RBAC 규칙 · CR spec 키 · Service · 내보내기 컴포넌트 · 기능 · r2: Alloy 컴포넌트 이름 · 파일 읽기 종류)이 바뀌면 **계약 검사 17 MON 줄을 먼저** 고친다(차트 tgz ·
  이미지 digest · CR spec 기록값 · r2 Alloy 설정 sha256 · ⑭ 기록 행만 계약 밖이다).
- 내장 alloy 차트(operator 이미지 안 — 1.11.1)는 operator 판과 함께 바뀐다 — 판 올림 때 `helm template`으로 두 CR spec의 렌더(지금 SA · Service · StatefulSet / DaemonSet)를
  다시 보고, 객체 종류가 늘면 `rbac-operator.yaml` · 계약 ④를 먼저 고친다.
- 차트 캐시: kustomize는 차트를 `charts/k8s-monitoring-<판>/`에 둔다(`.gitignore`). 같은 판 문자열의 재푸시만 캐시에 가려진다 — 대조 수단은 검사 17 ⓪의 tgz sha256이다.

## 8. 검증 후 결정(VD — 라이브 배포 때)

VD-T098-a(외부 Secret에 없는 키 `tenantId` · `ca` · `cert` · `key`를 Alloy가 무시하는가) · b(`remote.kubernetes.secret`이 이름 지정 `get`만 쓰는가) · c(권고 B가 조정되는가 —
**r1 보정: 좁힌 operator Role(`rbac-operator.yaml` 다섯 규칙)로 operator 로그 `forbidden` 0 · 두 CR 조정 · 내장 차트 판(1.11.1 — operator 이미지 안 · 지금은 values 대조로 본 추론)**) ·
d(kube-router가 hostNetwork 9100 · traefik 9100 egress를 통과시키는가 — G-PR1) · e(active series · 로그 · 트레이스 용량) · f(alloy-metrics RAM · CPU throttling · 노드 A ≤ 9 GiB) ·
g(drop 정규식이 Argo · Strimzi 로그 꼴에 맞는가 — 표본 · **r1: Strimzi 세 파드의 실제 줄이 「<날짜> <시각> <수준>」 꼴인가 — 2026-12-15 토큰 만료로 미대조**) · h(Strimzi 지표 이름 ·
**r1: 플랫폼 keep 지표에 `job` 라벨 없음 — honor_labels**) · i(Argo가 수집기 워크로드를 추적하지 않음) · j(ES Secret이 Alloy 기동 전에 있는가) · k(Traefik OTLP 내보내기 오류 해소) ·
node-exporter seccomp(§6) · **r1 추가: l(CNPG 백업 시각 경보가 쓸 이름 — `cnpg_collector_last_available_backup_timestamp` vs `barman_cloud_cloudnative_pg_io_*` — T096 라이브에서
확정 · T099 경보 식을 그에 맞춘다)**. 근거 = 브리프 ⑫ · 리뷰 r1(컨트롤러 결정 기록 「쌓은 트리 검증 · 독립 리뷰 · 사용자 결정 UD-10」).

## 9. Alloy 설정 기록 — 바꾸는 절차(T098 보정 2026-12-15 — 리뷰 r2 · r3 · 계약 검사 17 ⑭)

values · `extraConfig`(`collectors.alloy-metrics.extraConfig`) · `extraDiscoveryRules` · `extraLogProcessingStages` · 차트 판은 모두 두 Alloy 설정(`config.alloy` — ConfigMap
`k8s-monitoring-alloy-metrics` · `k8s-monitoring-alloy-logs`)의 글자를 바꾼다. 검사 17.14 MON-cfg는 그 글자를 층마다 따로 본다:

| 층 | 무엇을 | 기록(`tests/validate.sh`) | 계약 |
|---|---|---|---|
| ⓐ 고정 | 설정 글자 sha256(바이트 그대로) | `MON_CFG_SHA` `<판>/<ConfigMap>` | 값은 계약 밖 |
| ⓑ 컴포넌트 | 컴포넌트 자리 블록(뿌리 · `declare` 바로 아래 · 라벨 있는 블록)의 경로 · 이름 · 라벨 | `MON_CFG_COMPONENTS`(행) · `MON_CFG_KINDS`(이름 — 계약 사본) | 이름 목록 = ⑭ ⓑ |
| ⓒ 참조 정규화 | 점 옆 공백 꼴 = 판독 실패(17.0) · 주소 속성 · 자격 참조 = 모든 컴포넌트(17.2 — r3: 이름이 `url` · `endpoint` · `address` · `addr` · `host` · `server`로 끝나는 속성 · 복수형 포함) | `MON_CFG_URLS`(내보내기 밖 = 수신기 endpoint 둘) · `MON_CFG_ADDR_RE`(이름 꼴 — 계약 사본) | ② ③ 「r2」 · ② 「r3」 |
| ⓓ 대상 재작성 | `__address__` · `__scheme__` · `__metrics_path__` · `__param_*` · `__scrape_*` · `labelmap` · 글자 그대로가 아닌 rule · kubelet 계열 셋의 대상 출처 · 속성 경로 · 전송 속성 0 · r3: kubelet 계열 셋 `scheme` · `tls_config` 값 · `otelcol.processor.resourcedetection` 내용 전부(`detectors` · 하위 블록 · 속성 · 값) | `MON_CFG_RULES` · `MON_CFG_TOKEN_CHAIN` · `MON_CFG_TOKEN_SRC` · `MON_CFG_TOKEN_ATTRS` · r3 `MON_CFG_TOKEN_TLS` · `MON_CFG_RESDET` | ⑭ ⓓ(「r3」 두 문장) |
| ⓔ 파일 읽기 | 파일 읽기 종류의 컴포넌트 · 그 모든 속성 · `__path__` rule · 글자 `__path` · SA 토큰 경로(해독 · 글롭) | `MON_CFG_FILES` · `MON_CFG_PATH_RULES` · `MON_CFG_FILE_KINDS_RE`(계약 사본) | ⑭ ⓔ |

**정당한 변경의 절차**(같은 PR 하나에서 — 자기검사 `mon-cfg-legit` · `mon-cfg-legit-pinned`이 이 순서를 재현한다):

1. `kustomization.yaml`을 고친다(예: `prometheus.relabel "platform"` keep 정규식에 지표 하나 더하기).
2. `bash tests/validate.sh`(저장소 루트)를 돌린다 — `[FAIL] 17.14 MON-cfg — … ConfigMap/monitoring/<이름>: 설정 sha256 <새 값> ≠ 판별 기록값 <옛 값>`이 나온다(그 줄만
   나오면 ⓑ–ⓔ가 아는 위험 꼴은 없다는 뜻이다). 같은 값은 손으로도 낼 수 있다:
   ```bash
   kustomize build --enable-helm platform/monitoring \
     | yq 'select(.kind == "ConfigMap" and .metadata.name == "k8s-monitoring-alloy-metrics") | .data["config.alloy"] | @base64' | base64 -d | sha256sum
   ```
3. **설정 diff를 PR 본문에 붙인다**(r3 — 필수 · 계약 ⑭ ⓐ 「r3」) — CI render-diff 출력에서 옮기거나 아래 손 명령으로 옛(기준 브랜치의 렌더 사본) → 새(이 PR의 렌더) `config.alloy`
   글자를 두 ConfigMap 모두 `diff -u`로 뽑는다. 이 단계가 ⓐ의 몫이다(기록값을 고치는 것 자체는 막지 않는다 — CI는 diff 검토를 강제하지 않는다):
   ```bash
   for cm in k8s-monitoring-alloy-metrics k8s-monitoring-alloy-logs; do
     diff -u <(git show origin/main:tests/fixtures/mon-render/ok/platform/monitoring/render.yaml | CM=$cm yq 'select(.kind == "ConfigMap" and .metadata.name == strenv(CM)) | .data["config.alloy"]') \
             <(kustomize build --enable-helm platform/monitoring | CM=$cm yq 'select(.kind == "ConfigMap" and .metadata.name == strenv(CM)) | .data["config.alloy"]')
   done
   ```
   **리뷰어 점검표**(그 diff에서 — 하나라도 보이면 의미를 확인하고, 계약 ⑭ 밖이면 계약 결정으로 돌린다):
   - 주소: 이름이 `url` · `endpoint` · `address` · `addr` · `host` · `server`로 끝나는 속성 · `targets`의 `__address__` · `proxy_*`.
   - 디텍터: `otelcol.processor.resourcedetection`의 `detectors` 값 · 디텍터 하위 블록(`openshift` · `consul` 등 — 자격을 묵시적으로 읽어 `address`로 보낸다).
   - scheme/TLS: `scheme` · `tls_config` · `tls`의 `insecure*` · `server_name` · `ca_*` — 특히 SA 토큰을 싣는 kubelet 계열 셋.
   - 파일 경로: `path` · `__path__` · `*_file` · `directory` · 글롭.
   - 문자열 함수: `sys.env` · `string.*` · `encoding.*`(값을 숨기거나 조립하는 꼴) · `remote.*` · `import.*` 참조.
   - 묵시적 읽기: 설정 글자에 경로 없이 SA 토큰 · 자격을 읽는 컴포넌트(디텍터 · 클러스터 안 기본 인증)는 ⓔ 경로 판정이 보지 못한다 — 컴포넌트 허용 목록(ⓑ)과 값 고정(ⓓ r3)이 지키므로, 그 기록 행을 고치는 PR은 특히 본다.
4. ⓑ–ⓔ 줄이 함께 나오면: 계약 ⑭의 이름 목록 · 판정 문장 밖(새 컴포넌트 **종류** · 파일 읽기 종류 · 전송 속성)이면 **계약 줄을 먼저** 고친다(별도 결정 — `remotecfg` ·
   `import.*` · `discovery.http` 같은 꼴은 리뷰 rr1이 막은 것이다). 이름 목록 안의 변경(라벨 · 경로 · rule · 파일 속성)이면 FAIL 줄의 「더 있음 · 빠짐」 글자(행 = 경로 ·
   `rule#<순번>{<속성 이름=값 · 정렬 · 「 · 」로>}` 꼴 — 행 사이는 「, 」이고 행 안에도 「, 」가 들 수 있으니 행 머리로 나눈다)대로 그 기록 행을 고친다. 행 값에 작은따옴표(`'`)가
   들면 기록에 적을 수 없다 — 그런 글자를 쓰지 않는다.
5. `tests/validate.sh` `MON_CFG_SHA`의 그 행을 새 값으로 고치고(판 올림이면 새 판 행을 더한다), 렌더 사본 `tests/fixtures/mon-render/ok/platform/monitoring/render.yaml`을
   `kustomize build --enable-helm platform/monitoring` 결과로 바꾼다(자기검사 `mon-ok`과 저장소 루트가 같은 기록값을 본다).
6. `bash tests/validate.sh` PASS · 자기검사(`VALIDATE_TESTS_ONLY='^mon-'` 반복 → 마무리 전체)를 확인한다.

- 기록값을 바꾸는 PR은 본문에 붙인 설정 diff(step 3)를 사람 리뷰가 점검표대로 본다는 전제다 — 허용 컴포넌트 안의 값 변경(r3 기록 밖)은 ⓐ만 잡기 때문이다(§6 위험 표).
  봇 PR(Renovate 판 올림)은 설정 글자가 바뀌면 검사 17.14가 FAIL한다 — 기록값을 고치는 커밋을 사람이 더하고 diff를 붙여 본 뒤에만 통과한다.
- 설정 글자 sha256은 렌더 ConfigMap의 **해독된 문자열**이다 — YAML 표기(블록 스칼라 · 줄 끝 공백 처리)가 아니라 Alloy가 읽는 바이트다. 끝 빈 줄 하나만 달라도 값이 바뀐다.
