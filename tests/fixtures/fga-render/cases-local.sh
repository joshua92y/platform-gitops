# D5-4 16.1–16.6. tests/validate.tests.sh가 함수를 정의한 뒤 이 표를 읽는다.
# 배열 인덱스는 base의 고정 chart-render.yaml 순서다. 값 인자는 JSON 스칼라 또는 객체다.
# 형제가 여럿인 배열 색인(Service 포트 · Role 규칙 · env · args · 주체 · 컨테이너 포트)의 변이는 JSON6902 `test`로 그 색인이
# 가리키는 대상을 먼저 확인한다(리뷰 cases F5). base를 다시 뽑아 순서가 바뀌면 렌더가 실패해(16.0) 사례가 빨개진다 —
# 같은 하위 검사 번호로 계속 FAIL하며 다른 필드를 시험하는 조용한 표류를 막는다.
fga_field_case() {
  local id=$1 expected=$2 kind=$3 name=$4 op=$5 path=$6 value=""
  if [[ $# -eq 7 ]]; then value=",\"value\":$7"; fi
  fga_mut "$id" "$expected" "$kind" "$name" "[{\"op\":\"$op\",\"path\":\"$path\"$value}]"
}
fga_pinned_case() { # <id> <기대> <kind> <이름> <test 경로> <test 값 JSON> <op> <경로> [값 JSON]
  local id=$1 expected=$2 kind=$3 name=$4 tpath=$5 tvalue=$6 op=$7 path=$8 value=""
  if [[ $# -eq 9 ]]; then value=",\"value\":$9"; fi
  fga_mut "$id" "$expected" "$kind" "$name" \
    "[{\"op\":\"test\",\"path\":\"$tpath\",\"value\":$tvalue},{\"op\":\"$op\",\"path\":\"$path\"$value}]"
}

fga_local_cases() {
  local pod=/spec/template/spec container=/spec/template/spec/containers/0
  local es=openfga-datastore op=openfga-operator dir=platform/openfga
  local z64=0000000000000000000000000000000000000000000000000000000000000000
  # 색인 고정(F5) — base 렌더의 그 자리 값
  local env_uri="$container/env/1/name" env_cors="$container/env/8/name" env_playground="$container/env/12/name"
  local env_logfmt="$container/env/14/name" env_cache="$container/env/17/name"
  local rule_jobs_read='{"apiGroups":["batch"],"resources":["jobs"],"verbs":["get","list","watch","create"]}'
  local rule_jobs_named='{"apiGroups":["batch"],"resourceNames":["openfga-migrate"],"resources":["jobs"],"verbs":["delete","patch"]}'
  local rule_cm_update='{"apiGroups":[""],"resourceNames":["openfga-migration-status"],"resources":["configmaps"],"verbs":["update"]}'
  local rule_lease_create='{"apiGroups":["coordination.k8s.io"],"resources":["leases"],"verbs":["create"]}'

  # ① Service
  fga_field_case svc-lb 1 Service openfga replace /spec/type '"LoadBalancer"'
  fga_field_case svc-externalips 1 Service openfga add /spec/externalIPs '["192.0.2.1"]'
  fga_mut svc-lbfields 1 Service openfga '[
    {"op":"add","path":"/spec/loadBalancerIP","value":"192.0.2.1"},
    {"op":"add","path":"/spec/loadBalancerSourceRanges","value":["192.0.2.0/24"]},
    {"op":"add","path":"/spec/externalTrafficPolicy","value":"Local"}]'
  fga_pinned_case svc-nodeport 1 Service openfga /spec/ports/1/name '"http"' add /spec/ports/1/nodePort 30080
  fga_field_case svc-port-playground 1 Service openfga add /spec/ports/- '{"name":"playground","port":3000,"targetPort":"playground"}'
  fga_pinned_case svc-port-num 1 Service openfga /spec/ports/1/name '"http"' replace /spec/ports/1/port 8082
  fga_pinned_case svc-target 1 Service openfga /spec/ports/1/name '"http"' replace /spec/ports/1/targetPort 8080
  fga_field_case svc-selector-extra 1 Service openfga add /spec/selector/extra '"fixture"'
  fga_add svc-extra '1 10' "$dir" 'apiVersion: v1
kind: Service
metadata: {name: fixture-extra}
spec: {ports: [{name: http, port: 8080, targetPort: http}]}'
  fga_drop svc-missing '1 10' Service openfga

  # ② SA, Role, 바인딩과 Deployment의 서비스 계정
  fga_field_case sa-automount-true 2 ServiceAccount openfga replace /automountServiceAccountToken true
  fga_field_case sa-automount-missing 2 ServiceAccount openfga remove /automountServiceAccountToken
  fga_field_case opsa-automount-false 2 ServiceAccount "$op" add /automountServiceAccountToken false
  fga_field_case role-extra-rule 2 Role "$op" add /rules/- '{"apiGroups":[""],"resources":["secrets"],"verbs":["get"]}'
  fga_pinned_case role-verb-star 2 Role "$op" /rules/2 "$rule_jobs_read" replace /rules/2/verbs '["*"]'
  fga_pinned_case role-rn-missing 2 Role "$op" /rules/5 "$rule_cm_update" remove /rules/5/resourceNames
  fga_pinned_case role-rn-extra 2 Role "$op" /rules/3 "$rule_jobs_named" add /rules/3/resourceNames/- '"fixture-extra"'
  fga_mut role-rule-merged 2 Role "$op" "[
    {\"op\":\"test\",\"path\":\"/rules/2\",\"value\":$rule_jobs_read},
    {\"op\":\"test\",\"path\":\"/rules/3\",\"value\":$rule_jobs_named},
    {\"op\":\"replace\",\"path\":\"/rules/2/verbs\",\"value\":[\"get\",\"list\",\"watch\",\"create\",\"delete\",\"patch\"]},
    {\"op\":\"remove\",\"path\":\"/rules/3\"}]"
  fga_pinned_case role-rule-missing 2 Role "$op" /rules/6 "$rule_lease_create" remove /rules/6
  fga_pinned_case rb-subject-ns-empty 2 RoleBinding "$op" /subjects/0/name '"openfga-operator"' replace /subjects/0/namespace '""'
  fga_field_case rb-subject-user 2 RoleBinding "$op" add /subjects/- '{"kind":"User","apiGroup":"rbac.authorization.k8s.io","name":"fixture-reader"}'
  fga_field_case rb-roleref-clusterrole 2 RoleBinding "$op" replace /roleRef/kind '"ClusterRole"'
  fga_add clusterrole-present '2 10' "$dir" 'apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata: {name: fixture-reader}
rules: []'
  fga_add crb-present '2 10' "$dir" 'apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata: {name: fixture-reader}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: fixture-reader}
subjects: [{kind: ServiceAccount, namespace: identity, name: fixture-reader}]'
  fga_field_case dep-sa-default 2 Deployment openfga replace "$pod/serviceAccountName" '"default"'
  fga_field_case dep-automount-missing '2 3' Deployment openfga remove "$pod/automountServiceAccountToken"
  fga_field_case opdep-automount-false '2 3' Deployment "$op" add "$pod/automountServiceAccountToken" false
  fga_add sa-openfga-bound 2 platform/extra 'apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: fixture-reader, namespace: identity}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: fixture-reader}
subjects: [{kind: ServiceAccount, namespace: identity, name: openfga}]'

  # ③ 파드·컨테이너 권한, 기동 인자, 프로브, 정확 키 집합
  fga_field_case pod-runasnonroot-missing 3 Deployment openfga remove "$pod/securityContext/runAsNonRoot"
  fga_field_case pod-seccomp-missing 3 Deployment openfga remove "$pod/securityContext/seccompProfile"
  fga_field_case c-ape-true 3 Deployment openfga replace "$container/securityContext/allowPrivilegeEscalation" true
  fga_field_case c-drop-missing 3 Deployment openfga remove "$container/securityContext/capabilities/drop"
  fga_field_case c-ro-false 3 Deployment openfga replace "$container/securityContext/readOnlyRootFilesystem" false
  fga_field_case c-privileged 3 Deployment openfga add "$container/securityContext/privileged" true
  fga_field_case c-cap-add 3 Deployment openfga add "$container/securityContext/capabilities/add" '["CHOWN"]'
  fga_field_case host-network 3 Deployment openfga add "$pod/hostNetwork" true
  fga_pinned_case hostport 3 Deployment openfga "$container/ports/0/name" '"grpc"' add "$container/ports/0/hostPort" 8081
  fga_field_case container-extra 3 Deployment openfga add "$pod/containers/-" '{"name":"sidecar","image":"fixture:example"}'
  fga_field_case container-rename '3 4 5 6 11 12' Deployment openfga replace "$container/name" '"server"'
  fga_field_case initc-present 3 Deployment openfga add "$pod/initContainers" '[{"name":"wait-for","image":"fixture:example"}]'
  fga_field_case command-present 3 Deployment openfga add "$container/command" '["openfga"]'
  fga_field_case args-extra 3 Deployment openfga add "$container/args/-" '"--playground-enabled"'
  fga_pinned_case opargs-watchns-missing 3 Deployment "$op" "$container/args/1" '"--watch-namespace=identity"' remove "$container/args/1"
  fga_pinned_case opargs-metrics-on 3 Deployment "$op" "$container/args/2" '"--metrics-bind-address=0"' \
    replace "$container/args/2" '"--metrics-bind-address=:8080"'
  fga_field_case lifecycle-present 3 Deployment openfga add "$container/lifecycle" '{"postStart":{"exec":{"command":["true"]}}}'
  fga_field_case cports-extra 3 Deployment openfga add "$container/ports/-" '{"name":"metrics","containerPort":2112}'
  fga_field_case probe-startup-present 3 Deployment openfga add "$container/startupProbe" '{"grpc":{"port":8081}}'
  fga_field_case probe-readiness-http 3 Deployment openfga replace "$container/readinessProbe" '{"httpGet":{"path":"/","port":"http"}}'
  fga_field_case opprobe-path 3 Deployment "$op" replace "$container/readinessProbe/httpGet/path" '"/metrics"'
  fga_field_case pod-hostaliases 3 Deployment openfga add "$pod/hostAliases" '[{"ip":"192.0.2.1","hostnames":["fixture.invalid"]}]'
  fga_mut pod-dnsconfig 3 Deployment openfga '[
    {"op":"add","path":"/spec/template/spec/dnsPolicy","value":"None"},
    {"op":"add","path":"/spec/template/spec/dnsConfig","value":{"nameservers":["192.0.2.1"]}}]'
  fga_field_case pod-priorityclass 3 Deployment openfga add "$pod/priorityClassName" '"fixture"'
  fga_field_case pod-pullsecrets 3 Deployment openfga add "$pod/imagePullSecrets" '[{"name":"fixture"}]'
  fga_mut c-tty 3 Deployment openfga '[
    {"op":"add","path":"/spec/template/spec/containers/0/stdin","value":true},
    {"op":"add","path":"/spec/template/spec/containers/0/tty","value":true}]'
  fga_field_case dep-spec-paused 3 Deployment openfga add /spec/paused true

  # ④ 차트 datastore.uri가 만드는 Secret의 uri는 합성 문자열 "fixture"의 base64다.
  fga_add secret-present '4 10' "$dir" 'apiVersion: v1
kind: Secret
metadata:
  name: openfga-datastore-secret
  labels:
    app.kubernetes.io/component: authorization-controller
    app.kubernetes.io/instance: openfga
    app.kubernetes.io/managed-by: Helm
    app.kubernetes.io/name: openfga
    app.kubernetes.io/part-of: openfga
    app.kubernetes.io/version: v1.23.0
    helm.sh/chart: openfga-0.4.3
data: {uri: Zml4dHVyZQ==}'
  fga_add configmap-present '4 10' "$dir" 'apiVersion: v1
kind: ConfigMap
metadata: {name: fixture-config}'
  fga_field_case envfrom-present '4 3' Deployment openfga add "$container/envFrom" '[{"secretRef":{"name":"fixture"}}]'
  fga_pinned_case ref-uri-wrongkey 4 Deployment openfga "$env_uri" '"OPENFGA_DATASTORE_URI"' \
    replace "$container/env/1/valueFrom/secretKeyRef/key" '"url"'
  fga_pinned_case ref-optional 4 Deployment openfga "$env_uri" '"OPENFGA_DATASTORE_URI"' \
    add "$container/env/1/valueFrom/secretKeyRef/optional" true
  # +16.6(넓힘 — ⑥ 서버 env 이름은 정확히 스물하나: 셋째 비밀 참조의 env 이름 EXTRA_REF가 그 밖 env다)
  fga_field_case ref-extra '4 6' Deployment openfga add "$container/env/-" '{"name":"EXTRA_REF","valueFrom":{"secretKeyRef":{"name":"fixture","key":"sample"}}}'
  fga_pinned_case uri-literal '4 6' Deployment openfga "$env_uri" '"OPENFGA_DATASTORE_URI"' \
    replace "$container/env/1" '{"name":"OPENFGA_DATASTORE_URI","value":"fixture"}'
  fga_field_case es-property-missing 4 ExternalSecret "$es" remove /spec/data/0/remoteRef/property
  fga_field_case es-datafrom 4 ExternalSecret "$es" add /spec/dataFrom '[{"extract":{"key":"platform/fixture/sample"}}]'
  fga_field_case es-template 4 ExternalSecret "$es" add /spec/target/template '{"type":"Opaque"}'
  fga_field_case es-target-extra-key 4 ExternalSecret "$es" add /spec/target/deletionPolicy '"Retain"'
  fga_field_case es-creationpolicy-merge 4 ExternalSecret "$es" replace /spec/target/creationPolicy '"Merge"'
  fga_field_case es-store-other 4 ExternalSecret "$es" replace /spec/secretStoreRef/name '"vault-data"'
  fga_field_case es-wave-missing 4 ExternalSecret "$es" remove /metadata/annotations/argocd.argoproj.io~1sync-wave
  fga_field_case es-data-two-items 4 ExternalSecret "$es" add /spec/data/- '{"secretKey":"extra","remoteRef":{"key":"platform/fixture/sample","property":"example"}}'

  # ⑤ 버전 라벨, 두 이미지의 저장소·태그·다이제스트, pullPolicy
  local server_digest=sha256:2a1b4ef95f2f27e6d420f11cf14390b4f537e699de8d18b6a07d8b355e11cf02
  local operator_digest=sha256:bb0c5c12c9c70e1c030d7830a492f5dc13d44f6042340b397c7ea589c5b4fd78
  fga_field_case image-tag-only 5 Deployment openfga replace "$container/image" '"openfga/openfga:v1.23.0"'
  fga_field_case image-digest-wrong 5 Deployment openfga replace "$container/image" "\"openfga/openfga:v1.23.0@sha256:$z64\""
  fga_field_case image-repo-other 5 Deployment openfga replace "$container/image" "\"fixture/openfga:v1.23.0@$server_digest\""
  fga_field_case opimage-digest-wrong 5 Deployment "$op" replace "$container/image" "\"ghcr.io/openfga/openfga-operator:0.1.0@sha256:$z64\""
  fga_field_case opimage-latest 5 Deployment "$op" replace "$container/image" "\"ghcr.io/openfga/openfga-operator:latest@$operator_digest\""
  fga_field_case pullpolicy-always 5 Deployment openfga replace "$container/imagePullPolicy" '"Always"'
  fga_field_case chart-label-mismatch 5 Deployment openfga replace /metadata/labels/helm.sh~1chart '"openfga-0.4.2"'
  fga_field_case chart-label-form 5 Deployment openfga replace /metadata/labels/helm.sh~1chart '"0.4.3"'

  # ⑥ 이름과 리터럴, 중복, operator env
  fga_field_case env-extra 6 Deployment openfga add "$container/env/-" '{"name":"OPENFGA_PROFILER_ENABLED","value":"true"}'
  fga_pinned_case env-missing 6 Deployment openfga "$env_logfmt" '"OPENFGA_LOG_FORMAT"' remove "$container/env/14"
  fga_pinned_case env-value 6 Deployment openfga "$env_cache" '"OPENFGA_CHECK_QUERY_CACHE_ENABLED"' \
    replace "$container/env/17/value" '"false"'
  fga_field_case env-dup 6 Deployment openfga add "$container/env/-" '{"name":"OPENFGA_LOG_FORMAT","value":"json"}'
  fga_pinned_case env-playground-true 6 Deployment openfga "$env_playground" '"OPENFGA_PLAYGROUND_ENABLED"' \
    replace "$container/env/12/value" '"true"'
  fga_field_case openv-extra 6 Deployment "$op" add "$container/env/-" '{"name":"EXTRA","value":"fixture"}'
  fga_pinned_case env-cors-literal 6 Deployment openfga "$env_cors" '"OPENFGA_HTTP_CORS_ALLOWED_ORIGINS"' \
    replace "$container/env/8/value" '"https://x.example"'
}

fga_local_cases
