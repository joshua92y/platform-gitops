# platform/monitoring/ — 운영자 절차 (T098)

Grafana Cloud 수집기를 ns `monitoring`에 둔다. 차트 `k8s-monitoring` **4.5.0**(`helmCharts` — 저장소 `https://grafana.github.io/helm-charts` · release `k8s-monitoring` ·
`includeCRDs: true`)이 **CRD 1**(`alloys.collectors.grafana.com` — 삭제 보호 패치) · **alloy-operator**(Deployment · ns `monitoring`만 감시 · Role 셋) · **kube-state-metrics** ·
**node-exporter**(DaemonSet · hostNetwork) · **`Alloy` CR 2**(`k8s-monitoring-alloy-metrics` · `k8s-monitoring-alloy-logs`)와 그 설정 ConfigMap · release-info ConfigMap을 만들고,
이 디렉터리의 순수 매니페스트 `rbac-alloy.yaml`이 Alloy 인스턴스 RBAC **4장**(ClusterRole/CRB `k8s-monitoring-alloy` · Role/RB `k8s-monitoring-alloy-credentials`)을 더한다.
합계 렌더 **27장**. 수집기 워크로드(StatefulSet `k8s-monitoring-alloy-metrics` · DaemonSet `k8s-monitoring-alloy-logs` · 그 Service · SA)는 **렌더에 없다** — alloy-operator가
런타임에 두 `Alloy` CR에서 만든다(그래서 CR `spec`이 수집기의 계약이다).
Argo CD Application **`platform-monitoring` 하나**가 이 디렉터리를 적용한다(계약 `gitops-repo.md` §sync-wave 단일 표의 `monitoring` 행). 값 · 꼴의 정본은 모노레포 계약
`gitops-repo.md` §validate.yml 4 「(T098) `platform/monitoring` 렌더」 줄(검사 17 MON) · `network-policy.md` §hostNetwork · 호스트 네임스페이스 예외 · `data-model.md` §8
(kv `platform/grafana-cloud`)이고, 설계 근거는 모노레포 `.superpowers/t098/research/brief.md` ⑩(결정 1–15)와 컨트롤러 판단 DJ-1–DJ-6이다.

| 파일 | 내용 |
|---|---|
| `kustomization.yaml` | `resources` 1(정적 RBAC) + `helmCharts` k8s-monitoring 4.5.0(values는 모두 `valuesInline`) + `patches` 1(CRD 삭제 보호). 차트 함정 · 만들지 않는 것 · 되돌리기 요약은 머리 주석 |
| `rbac-alloy.yaml` | Alloy 인스턴스 RBAC 정적 4장 — ClusterRole `k8s-monitoring-alloy`(발견 · replicasets · `nodes/metrics` — **`secrets` 없음**) + CRB · Role `k8s-monitoring-alloy-credentials`(ns `monitoring` · Secret `grafana-cloud-credentials` 하나 `get`) + RB. 주체 = 두 Alloy SA |

> **머지 = 배포다(automated).** 머지 **전** §0의 선행 조건을 전부 확인한다 — 특히 **P1 · P2**(kv 시드와 G-PR1의 ExternalSecret `grafana-cloud-credentials` SecretSynced):
> Secret이 없으면 Alloy의 `remote.kubernetes.secret`이 실패해 수집기가 Unhealthy로 남는다(Argo는 CR health를 모른다 — Application은 Synced/Healthy로 보일 수 있다 · §1).

- **이 저장소에 비밀은 없다.** 목적지 셋(prometheus · loki · otlp)의 URL · basic auth username · 토큰은 모두 Secret `grafana-cloud-credentials`(ESO · kv `platform/grafana-cloud` 키 7)의
  **키 이름**으로만 가리킨다(`destinations.*.secret.create: false` · `urlFrom` · `usernameKey` · `passwordKey: token`). 그 ExternalSecret은 이 디렉터리가 아니라 `secrets/monitoring/`
  (배달자 `platform/secrets` — 검사 7.3 단일 소유)에 있다.
- **전역 `namespace:` 변환기 · `commonLabels`가 없다**(클러스터 범위 객체에 ns가 찍힌다 — cert-manager · cnpg · kafka 선례).
- 로컬 재현(리뷰어용 — 차트 내려받기에 네트워크가 필요하다):
  ```bash
  kustomize build --enable-helm platform/monitoring   # 문서 27(CRD 1 · SA 3 · ConfigMap 3 · ClusterRole 2 · CRB 2 · Role 4 · RB 4 · Service 3 · DaemonSet 1 · Deployment 2 · Alloy 2)
  bash tests/validate.sh                              # 검사 17 MON 그룹 PASS 한 줄(저장소 루트 — G-PR1의 ES가 있어야 ② 뒤쪽이 통과한다)
  ```
- **sync-wave 숫자는 여기 적지 않는다.** 정본은 계약 `gitops-repo.md` §sync-wave **단일 표**, 코드 사본은 `tests/validate.sh`의 `WAVE_TABLE` 하나뿐이다. 이 디렉터리는 리소스 수준
  wave를 쓰지 않는다 — CRD는 Argo의 kind 순서로 먼저 적용되고 CR 둘은 Application의 `SkipDryRunOnMissingResource=true`로 첫 sync의 dry-run을 지난다(브리프 ⑩-6).

## 0. 선행 조건(머지 전 — 하나라도 미충족이면 머지하지 않는다)

| # | 조건 | 확인 |
|---|---|---|
| P1 | 운영자가 kv `platform/grafana-cloud`에 **키 7**(`metrics_url` · `metrics_username` · `logs_url` · `logs_username` · `traces_url` · `traces_username` · `token`)을 시드했다 — Grafana Cloud 스택 Access Policy(scope `metrics:write` · `logs:write` · `traces:write`) 토큰 하나 + 신호마다 instance/user ID + URL 셋(data-model §8). 값은 화면 · argv · 파일에 0(JSON stdin · `-cas=0` — 모노레포 운영자 블록) | 운영자 블록의 키 이름 대조(값 0) |
| P2 | **G-PR1**(gitops `secrets/monitoring/` ExternalSecret `grafana-cloud-credentials` + 배달자 한 줄 + `monitoring` egress 정책 두 행 — kube-system traefik 9100 · 노드 A·B 9100)이 머지됐고 ES가 `SecretSynced`, Secret 키가 7개다(값은 보지 않는다) | `kubectl -n monitoring get externalsecret grafana-cloud-credentials` · `kubectl -n monitoring get secret grafana-cloud-credentials -o jsonpath='{.data}'`의 **키 이름만**(agent-view는 `secrets` get이 없으면 운영자) |
| P3 | PR-A(#66 — `platform/authentik` · 검사 15)가 main에 있다(이 브랜치의 base) | `git log main` |
| P4 | `bash tests/validate.sh` FAIL 0 · 검사 17 MON 그룹 PASS(저장소 루트) | CI `validate` |
| P5 | 노드 A RAM 여유 — 예상 증가 A ≈ 0.4–0.6 GiB · B ≈ 0.2–0.35 GiB(브리프 ⑥ · ⑩-7) | 모노레포 `ram-budget` 하네스(T097) |

## 1. 첫 배포 순서 · 증상표

머지 → 자동 sync → CRD(kind 순서상 먼저) · RBAC · ConfigMap · Service · Deployment(operator · KSM) · DaemonSet(node-exporter) · `Alloy` CR 2 → operator가 CR을 조정해
StatefulSet `k8s-monitoring-alloy-metrics`(노드 A) · DaemonSet `k8s-monitoring-alloy-logs`(노드 둘)와 그 Service · SA를 만든다 → Alloy가 Secret을 읽고 목적지로 보낸다.

| 증상 | 원인 · 조치 |
|---|---|
| operator 로그에 `forbidden`(clusterroles · …) · CR이 조정되지 않음 | VD-T098-c(권고 B — `WATCH_NAMESPACE=monitoring` + Alloy `rbac.create: false`)가 실제로 동작하지 않는 경우다. **여기서 멈추고 여쭌다**(DJ-3 — 차트 기본 ClusterRole(전역 escalate · bind)로 되돌리는 것은 사전 승인하지 않았다) |
| Alloy UI · 로그에 `remote.kubernetes.secret` 오류(`forbidden` · `not found`) | P2 미충족(Secret 없음) 또는 VD-T098-b(이름 지정 `get`만으로 부족 — `list` · `watch` 필요). 후자면 계약 검사 17 ④ 줄 → `rbac-alloy.yaml` 순서로 고친다 |
| 수집기 파드 없음 · Application은 Healthy | Argo는 `Alloy` CR health를 모른다(VD-i) — `kubectl -n monitoring get alloys.collectors.grafana.com,sts,ds,pods`로 본다 |
| node-exporter `CreateContainerError`(seccomp) | 컨트롤러 판단 VD — `containerSecurityContext.seccompProfile: RuntimeDefault`가 hostNetwork node-exporter에서 실패하면 **그 키만** 빼고 기록한다(`Unconfined`로 바꾸지 않는다) |
| 스크레이프 timeout(traefik 9100 · node-exporter 9100) | G-PR1의 egress 행(VD-T098-d — kube-router가 ipBlock 규칙으로 통과시키는가) |

## 2. values 대조(렌더 결과에서 — 검사 17 MON이 기계로 본다)

| 요구 | values | 렌더에서 보이는 것 · 검사 |
|---|---|---|
| 목적지 셋 · 자격 = Secret 하나 | `destinations.{prometheus,loki,otlp}`(`secret.create: false` · `urlFrom` · `usernameKey` · `passwordKey: token`) · otlp `protocol: http` · traces만 | Secret 0 · `remote.kubernetes.secret` 3 = `grafana-cloud-credentials`/`monitoring`(17.2) |
| 앱 파드 자동 발견 · SA 토큰 0 | `annotationAutodiscovery`(ns `jt-dev` · `jt-prod` · 포트 이름 `web-metrics\|metrics` · `bearerToken.enabled: false` · `outbox_.*`) | 비지 않은 `bearer_token_file`은 kubelet · kubelet_resources · cadvisor뿐(17.3) |
| 최소 권한 | `alloy-operator.ownNamespaceOnly: true` · `rbac.createClusterRoles: false` · `collectorCommon.alloy.rbac.create: false` · KSM `collectors` 12(secrets · configmaps 없음) | ClusterRole 둘 · 규칙 · 바인딩 여섯 · `WATCH_NAMESPACE=monitoring`(17.4) |
| 호스트 접근 최소 | node-exporter `hostPID: false` · textfile hostPath 읽기 전용 · `extraArgs`(기본 fs-types-exclude 포함) · alloy-logs `mounts.dockercontainers: false` | hostPath 넷 읽기 전용 · `HostToContainer` 하나(17.5) |
| 컨테이너 강화 | `collectorCommon.alloy.alloy.securityContext`(drop ALL + NET_BIND_SERVICE · RuntimeDefault) · `enableReporting: false` · node-exporter drop ALL · RuntimeDefault | 17.6 |
| 배치 | alloy-metrics `[small, statefulset, singleton]` · `role: platform` / alloy-logs `[small, filesystem-log-reader, daemonset]` / operator · KSM `role: data` | 17.7 |
| OTLP 수신 | `applicationObservability.receivers.otlp.{grpc 4317, http 4318}` · `destinations: [prometheus, otlp]` · logs 끔 | CR extraPorts 둘(17.8) · validate 5.4 HELM_PORT_KEYS |
| 훅 0 | `alloy-operator.waitForAlloyRemoval.enabled: false` | Job · 훅 어노테이션 0(17.9) |
| CRD 하나 + 삭제 보호 | `includeCRDs: true` + kustomize 패치 | 17.10 |
| 기능 범위 | 클러스터 지표 · 호스트 지표 · 자동 발견 · 앱 관측(OTLP) · 파드 로그(costMetrics · profiling · clusterEvents 끔) | release-info feature 다섯 · `prometheus.operator.*` 0(17.11) |
| 이미지 digest | KSM `image.sha` · node-exporter · operator `image.digest` · `collectorCommon.alloy.image` · `configReloader.image` | 17.1(CR spec 포함 — validate 4b가 못 보는 자리) |

플랫폼 스크레이프(`collectors.alloy-metrics.extraConfig` — 소스별 keep): argocd `argocd-application-controller` 8082(`argocd_app_.*`) · kube-system traefik 9100(`traefik_.*`) ·
cnpg-system operator 8080 · data `postgresql` 9187(`cnpg_.*`) · data `kafka` 9404(`kafka_server_replicamanager_underreplicatedpartitions`) · external-secrets 8080
(`externalsecret_status_condition`) · cert-manager 9402(`certmanager_certificate_expiration_timestamp_seconds`) · vault 8200 `/v1/sys/metrics?format=prometheus`(`vault_core_unsealed`) +
`up`. 대상 (ns · `app.kubernetes.io/name` · 포트)은 라이브 실측(2026-12-14 agent-view)과 맞췄다. 지표 이름의 정본은 모노레포 `infra/grafana`(T099 대시보드 · 경보).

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
- Alloy 문자열 안의 정규식 단어 경계는 `\\b`로 적는다(Alloy 문자열 이스케이프 `\b`는 백스페이스다 — 사전 조사 초안 v4의 argocd 규칙이 이 결함으로 아무것도 거르지 못했다).

## 5. 되돌리기 · 삭제 순서

- Application은 `prune: false`다 — revert 머지는 객체를 지우지 않는다(같은 꼴: `platform/authentik/README.md` §5).
- **지울 때는 CR 먼저, operator 나중**(제거 훅 Job을 껐으므로 순서는 이 절차가 맡는다):
  1. `kubectl -n monitoring delete alloys.collectors.grafana.com k8s-monitoring-alloy-metrics k8s-monitoring-alloy-logs` — operator가 StatefulSet · DaemonSet · Service · SA를 거둔다
     (CR의 `helm.sdk.operatorframework.io/uninstall-wait` 어노테이션). `kubectl -n monitoring get sts,ds`에 `k8s-monitoring-alloy-*`가 없어질 때까지 기다린다.
  2. operator Deployment → KSM · node-exporter · RBAC · ConfigMap · Service.
  3. CRD `alloys.collectors.grafana.com`은 `Delete=false,Prune=false`(계약 §삭제 보호)라 Argo가 지우지 않는다 — CR이 남아 있으면 지우지 않는다(CR과 수집기가 함께 사라진다).
- 운영자 명령이다(에이전트는 `delete`를 하지 않는다).

## 6. 편차 · 받아들인 위험(report · build-notes에 옮긴다)

| 항목 | 내용 | 후속 |
|---|---|---|
| CPU limit | preset `small`이 Alloy CPU limit 500m을 강제한다(values `cpu: null`로 지워지지 않는다 — 실측). 저장소 관례(CPU limit 없음)의 편차 | VD-f(throttling) · 차트 판 올림 때 다시 본다 |
| Argo `controller.metrics` | 과제 문면의 「Argo `controller.metrics` 어노테이션」은 전제 불성립 — Argo CD는 upstream `install.yaml`로 설치돼 helm 값이 없고 metrics Service 셋이 이미 있다 | 없음 |
| Traefik 4xx/5xx | Alloy가 아니라 Traefik 원천(accessLog filters `statuscodes: "400-599"`)에서 거른다 | 없음 |
| CVE-2026-75889 | Alloy v1.18.1(4.5.0 고정 판)은 영향 판이지만 전제(`prometheus.operator.servicemonitors` + ServiceMonitor 쓰기)가 없다 — 기능 끔 · CRD 없음 · 검사 17 ⑪이 `prometheus.operator.*` 0을 고정 | Renovate PR(4.6.x · Alloy ≥ 1.19) — 과제 완료 뒤(DJ-2 · UD-13a′) |
| Alloy root 실행 | 두 CR 모두 이미지 기본 root(alloy-logs는 노드 로그 파일을 읽는 데 필요) · 보완 통제 = drop ALL + NET_BIND_SERVICE · RuntimeDefault · privileged 아님 | alloy-metrics 비루트(UID 473) = T116 후보 |
| operator Role의 `bind` · `escalate` | ns `monitoring` 안으로 좁힌 받아들인 범위(계약 검사 17 ④ · (T047) 「보지 않는 것」) | 없음 |
| node-exporter `seccompProfile` | 컨트롤러 판단으로 RuntimeDefault를 더했다(차트 기본 없음) | 라이브 VD — 실패하면 그 키만 뺀다 |
| 공용 `chart_cache_ok` | `tests/validate.sh`의 함수는 T082 브랜치의 같은 함수와 바이트까지 같다 — 둘 중 나중에 머지하는 쪽이 rebase에서 하나를 지운다 | rebase 때 |

## 7. 판 올림

- 4.5.1 이후는 **Renovate PR로만**(VD-7 옵션 A). 판 올림 PR은 ① `kustomization.yaml` version · tgz sha256 주석 ② `tests/validate.sh` 기록값 셋(`MON_CHART_PINS` · `MON_ALLOY_TAGS` ·
  `MON_IMAGE_PINS` — 같은 대입 문자열 안에 새 판 행을 더하고 옛 판 행은 남긴다) ③ 이미지 digest 다섯(values) ④ 렌더 사본 `tests/fixtures/mon-render/ok`를 함께 바꾼다.
  렌더 꼴(객체 · RBAC 규칙 · CR spec · 기능)이 바뀌면 **계약 검사 17 MON 줄을 먼저** 고친다(차트 tgz · 이미지 digest 기록값만 계약 밖이다).
- 차트 캐시: kustomize는 차트를 `charts/k8s-monitoring-<판>/`에 둔다(`.gitignore`). 같은 판 문자열의 재푸시만 캐시에 가려진다 — 대조 수단은 검사 17 ⓪의 tgz sha256이다.

## 8. 검증 후 결정(VD — 라이브 배포 때)

VD-T098-a(외부 Secret에 없는 키 `tenantId` · `ca` · `cert` · `key`를 Alloy가 무시하는가) · b(`remote.kubernetes.secret`이 이름 지정 `get`만 쓰는가) · c(권고 B가 조정되는가) ·
d(kube-router가 hostNetwork 9100 · traefik 9100 egress를 통과시키는가 — G-PR1) · e(active series · 로그 · 트레이스 용량) · f(alloy-metrics RAM · CPU throttling · 노드 A ≤ 9 GiB) ·
g(drop 정규식이 Argo · Strimzi 로그 꼴에 맞는가 — 표본) · h(Strimzi 지표 이름) · i(Argo가 수집기 워크로드를 추적하지 않음) · j(ES Secret이 Alloy 기동 전에 있는가) ·
k(Traefik OTLP 내보내기 오류 해소) · node-exporter seccomp(§6). 근거 = 브리프 ⑫.
