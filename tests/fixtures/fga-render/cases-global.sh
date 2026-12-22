# 검사 16.13–16.15. validate.tests.sh에서 불러온다.
# 소스 디렉터리 이름은 계약의 일부다. ExternalSecret의 저장소는 경로 허용 여부를 정하지 않는다.
fga_test_es() { # <이름> <spec의 data/dataFrom> [target]
  local target='target: {creationPolicy: Owner}'
  if [[ $# -eq 3 ]]; then target=$3; fi
  cat <<EOF
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata: {name: $1, namespace: identity}
spec:
  secretStoreRef: {kind: ClusterSecretStore, name: vault-data}
  $2
  $target
EOF
}

fga_test_data() {
  fga_test_es fixture-kv "data: [{secretKey: item, remoteRef: {key: '$1', property: item}}]"
}

fga_add kv-badseg '13' platform/fixture "$(fga_test_data 'platform/test/../example')"
fga_add kv-preshared-elsewhere '13' platform/fixture "$(fga_test_data 'platform/openfga/preshared')"
fga_add kv-owner-elsewhere '13' platform/fixture "$(fga_test_data 'platform/db/openfga/owner')"
fga_add kv-env-elsewhere '13' platform/x "$(fga_test_data 'dev/openfga/store_id')"
fga_add kv-find-root '13' platform/fixture \
  "$(fga_test_es fixture-kv 'dataFrom: [{find: {name: {regexp: "fixture"}}}]')"
# find.path가 보호 경로의 접두(상위 경로)면 그 경로 전체가 검색 범위에 든다 — 접두 비교의 방향을 고정한다(리뷰 cases F6).
fga_add kv-find-prefix '13' platform/fixture \
  "$(fga_test_es fixture-kv 'dataFrom: [{find: {path: platform, name: {regexp: "fixture"}}}]')"
fga_add kv-find-prefix-env '13' platform/fixture \
  "$(fga_test_es fixture-kv 'dataFrom: [{find: {path: dev, name: {regexp: "fixture"}}}]')"
fga_add kv-find-other '' platform/fixture \
  "$(fga_test_es fixture-kv 'dataFrom: [{find: {path: platform/other, name: {regexp: "fixture"}}}]')"
fga_add kv-extract '13' platform/fixture \
  "$(fga_test_es fixture-kv 'dataFrom: [{extract: {key: prod/openfga/preshared}}]')"
fga_add kv-ok-cnpg '' platform/cnpg-databases "$(fga_test_data 'platform/db/openfga/owner')"
fga_add kv-ok-apps '' apps/identity-admin/overlays/prod "$(fga_test_data 'prod/openfga/store_id')"
fga_add kv-ok-base '' apps/identity-admin/base "$(fga_test_data 'dev/openfga/store_id')"
fga_add kv-glob-deep '13' apps/a/b/base "$(fga_test_data 'dev/openfga')"

fga_test_resource_dir() { # <임시 디렉터리> <한 파일의 문서>
  mkdir -p "$1" &&
    printf '%s\n' "$2" > "$1/resource.yaml" &&
    printf '%s\n' 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' \
      'resources: [resource.yaml]' > "$1/kustomization.yaml"
}

fga_test_glob_cwd() {
  # 허용되는 소비자는 identity-admin/dev, cwd의 실제 디렉터리는 x/y다.
  # 따옴표 없는 glob이 cwd에서 먼저 펼쳐지면 정상 소비자도 거부한다.
  FGA_TEST_CWD="$1/fixture-cwd"
  mkdir -p "$FGA_TEST_CWD/apps/x/overlays/y" &&
    fga_test_resource_dir "$1/apps/identity-admin/overlays/dev" "$(fga_test_data 'dev/openfga/store_id')"
}
fga_custom kv-glob-cwd '' k base fga_test_glob_cwd

# 노드 주소는 양성 정책의 기존 계약값을 그대로 사용한다. 실패 진단에 주소를 출력하지 않는다.
fga_test_np() { # <임시 루트> <변이>
  local root=$1 mutation=$2 dir=$1/platform/policies policy extra expression=''
  policy=$(yq -N -e 'select(.kind == "NetworkPolicy" and .metadata.name == "allow-kube-api" and .metadata.namespace == "identity")' \
    "$FIX/positive/platform/policies/policies-common.yaml") || return 1
  fga_test_resource_dir "$dir" "$policy" || return 1
  case $mutation in
    missing) expression='.metadata.namespace = "other"' ;;
    selector-extra-label) expression='.spec.podSelector.matchLabels.fixture = "extra"' ;;
    selector-expressions) expression='.spec.podSelector.matchExpressions = [{"key":"fixture","operator":"Exists"}]' ;;
    selector-other-value) expression='.spec.podSelector.matchLabels."app.kubernetes.io/name" = "fixture"' ;;
    dup)
      # kustomize는 동일 GVK·ns·이름을 두 번 받지 않는다. 같은 정책의 구 API 판을
      # 함께 렌더하면 kind·ns·이름이 같은 두 객체를 검사할 수 있다.
      extra=$(printf '%s\n' "$policy" | yq '.apiVersion = "networking.k8s.io/v1beta1"') || return 1
      printf '\n---\n%s\n' "$extra" >> "$dir/resource.yaml" ;;
    op-label-drift)
      # selector와 template을 함께 바꾸어 Deployment 자체의 선택자는 계속 유효하다.
      local chart="$root/platform/openfga/chart-render.yaml"
      yq -i 'with(select(.kind == "Deployment" and .metadata.name == "openfga-operator");
        .spec.selector.matchLabels."app.kubernetes.io/name" = "fixture" |
        .spec.template.metadata.labels."app.kubernetes.io/name" = "fixture")' "$chart" ;;
    egress-port-extra) expression='.spec.egress[0].ports += [{"protocol":"TCP","port":10250}]' ;;
    egress-cidr-other) expression='.spec.egress[0].to[0].ipBlock.cidr = "192.0.2.1/32"' ;;
    ingress-added) expression='.spec.policyTypes += ["Ingress"] | .spec.ingress = [{}]' ;;
    second-kubeapi)
      extra=$(printf '%s\n' "$policy" | yq '.metadata.name = "fixture-second-api" | .spec.podSelector = {}') || return 1
      printf '\n---\n%s\n' "$extra" >> "$dir/resource.yaml" ;;
    policytypes) expression='del(.spec.policyTypes)' ;;
    except-present) expression='.spec.egress[0].to[0].ipBlock.except = ["192.0.2.1/32"]' ;;
    endport) expression='.spec.egress[0].ports[0].endPort = 6450' ;;
    partial-ok) ;;
    partial-bad) expression='.spec.egress[0].ports[0].endPort = 6450' ;;
    *) return 1 ;;
  esac || return 1
  if [[ -n $expression ]]; then yq -i "$expression" "$dir/resource.yaml"; fi
}
for fga_np_mut in missing selector-extra-label selector-expressions selector-other-value dup \
  egress-port-extra egress-cidr-other ingress-added second-kubeapi policytypes except-present endport; do
  fga_custom "np-$fga_np_mut" '14' k base fga_test_np "$fga_np_mut"
done
fga_custom op-label-drift '14' k base fga_test_np op-label-drift
fga_custom np-partial-ok '' k empty fga_test_np partial-ok
fga_custom np-partial-bad '14' k empty fga_test_np partial-bad

# ⑭ 배타 — identity의 둘째 정책(operator 선택자 없음 · podSelector {})에 egress 규칙 하나를 둔다(리뷰 contract F1 · cases F1 · sec SEC-1).
#   Kubernetes는 null을 키가 없는 것과 같게 읽는다: to · ports = 전체 · protocol = TCP · port = 전 포트 · endPort = 단일 포트 ·
#   except = 없음. 목록 · 맵 · 정수 · 문자열 자리에 다른 꼴이 오면 닿는다고 본다(fail-closed — 이름 포트는 노드 쪽에서 풀 수 없다).
#   기준 규칙은 `{ports: [{protocol: TCP, port: 6443}]}`(np-second-no-to — to 없음 = 전 목적지)이고 사례마다 한 자리를 바꾼다.
#   NODE · NODE_NET(노드의 /24) · NODE_OTHER(같은 /24의 .0/32 — 노드가 아니다)는 실행 때 양성 정책의 cidr에서 만든다(파일에 주소 0).
#   판독할 수 없는 cidr 꼴도 실행 때 만든다: NODE_ZEROPAD(첫 옥텟을 네 자리로 0 채움) · NODE_PREFIX032(접두 /032) ·
#   NODE_MAPPED_DOT(::ffff:<노드>/128) · NODE_MAPPED_HEX(같은 주소의 16진 IPv4 대응 꼴).
fga_test_second_egress() { # <임시 루트> <spec.egress 값(YAML 흐름 꼴)> <기대 번호> [FAIL 문구]
  local root=$1 egress=$2 message=${4-} policy cidr addr net other lead p032 mapped hex a b c d
  [[ -n $message ]] || message='egress[0]가 노드 API(TCP/6443)에 닿는다'
  policy=$(yq -N -e 'select(.kind == "NetworkPolicy" and .metadata.name == "allow-kube-api" and .metadata.namespace == "identity")' \
    "$FIX/positive/platform/policies/policies-common.yaml") || return 1
  cidr=$(printf '%s\n' "$policy" | yq -e '.spec.egress[0].to[0].ipBlock.cidr') || return 1
  addr=${cidr%/*}
  [[ $cidr == */32 && $addr != *.0 && $addr =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  net="${cidr%.*}.0/24"; other="${cidr%.*}.0/32"
  IFS=. read -r a b c d <<< "$addr"
  printf -v lead '%04d.%s' "$((10#$a))" "${cidr#*.}"
  p032="$addr/032"; mapped="::ffff:$addr/128"
  printf -v hex '::ffff:%x:%x/128' "$(((10#$a << 8) | 10#$b))" "$(((10#$c << 8) | 10#$d))"
  egress=${egress//NODE_NET/$net}
  egress=${egress//NODE_OTHER/$other}
  egress=${egress//NODE_ZEROPAD/$lead}
  egress=${egress//NODE_PREFIX032/$p032}
  egress=${egress//NODE_MAPPED_DOT/$mapped}
  egress=${egress//NODE_MAPPED_HEX/$hex}
  egress=${egress//NODE/$cidr}
  if [[ $3 == 14 ]]; then FGA_TEST_ASSERTS+=("+fixture-second-api: $message"); fi
  fga_test_resource_dir "$root/platform/policies" "$policy
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: fixture-second-api, namespace: identity}
spec:
  podSelector: {}
  policyTypes: [Egress]
  egress: $egress"
}
fga_second_egress() { # <id> <기대 번호> <규칙>
  fga_custom "$1" "$2" k empty fga_test_second_egress "[$3]" "$2"
}
fga_second_egress_value() { # <id> <기대 번호> <spec.egress 값> [FAIL 문구]
  fga_custom "$1" "$2" k empty fga_test_second_egress "$3" "$2" "${4-}"
}
fga_np_tcp='{protocol: TCP, port: 6443}'
fga_np_node='[{ipBlock: {cidr: NODE}}]'
# null = 키 없음(지금 코드 이전에는 다섯 다 「닿지 않음」으로 통과했다)
fga_second_egress np-null-to '14' "{to: null, ports: [$fga_np_tcp]}"
fga_second_egress np-null-to-tilde '14' "{to: ~, ports: [$fga_np_tcp]}"
fga_second_egress np-null-ports '14' '{ports: null}'
fga_second_egress np-null-both '14' '{to: null, ports: null}'
fga_second_egress np-null-endport '14' "{to: $fga_np_node, ports: [{protocol: TCP, port: 6443, endPort: null}]}"
fga_second_egress np-null-protocol '14' "{to: $fga_np_node, ports: [{protocol: null, port: 6443}]}"
fga_second_egress np-null-port '14' "{to: $fga_np_node, ports: [{protocol: TCP, port: null}]}"
fga_second_egress np-null-except '14' "{to: [{ipBlock: {cidr: NODE_NET, except: null}}], ports: [$fga_np_tcp]}"
# 판독할 수 없는 꼴 = 닿음
fga_second_egress np-bad-to '14' "{to: fixture, ports: [$fga_np_tcp]}"
fga_second_egress np-bad-peer '14' "{to: [fixture], ports: [$fga_np_tcp]}"
fga_second_egress np-bad-ipblock '14' "{to: [{ipBlock: fixture}], ports: [$fga_np_tcp]}"
fga_second_egress np-bad-ports '14' "{to: $fga_np_node, ports: fixture}"
fga_second_egress np-bad-port-item '14' "{to: $fga_np_node, ports: [6443]}"
fga_second_egress np-bad-protocol '14' "{to: $fga_np_node, ports: [{protocol: {}, port: 6443}]}"
fga_second_egress np-bad-endport '14' "{to: $fga_np_node, ports: [{protocol: TCP, port: 6440, endPort: fixture}]}"
fga_second_egress np-port-named '14' "{to: $fga_np_node, ports: [{protocol: TCP, port: https}]}"
# 계약 ⑭의 갈래(ports 없음 · endPort 범위 · to 없음 · 주소를 담는 넓은 CIDR) — 닿음
fga_second_egress np-second-no-to '14' "{ports: [$fga_np_tcp]}"
fga_second_egress np-second-no-ports '14' "{to: $fga_np_node}"
fga_second_egress np-second-proto-absent '14' "{to: $fga_np_node, ports: [{port: 6443}]}"
fga_second_egress np-second-endport-range '14' "{to: $fga_np_node, ports: [{protocol: TCP, port: 6440, endPort: 6450}]}"
fga_second_egress np-second-wide-cidr '14' "{to: [{ipBlock: {cidr: NODE_NET}}], ports: [$fga_np_tcp]}"
# 닿지 않음(양성) — 다른 프로토콜 · except로 뺀 노드 · 다른 포트 · 단일 포트의 null endPort · 다른 주소 · 파드 선택자 peer의 이름 포트
fga_second_egress np-second-udp '' "{to: $fga_np_node, ports: [{protocol: UDP, port: 6443}]}"
fga_second_egress np-second-except-node '' "{to: [{ipBlock: {cidr: NODE_NET, except: [NODE]}}], ports: [$fga_np_tcp]}"
fga_second_egress np-second-port-443 '' "{to: $fga_np_node, ports: [{protocol: TCP, port: 443}]}"
fga_second_egress np-null-endport-443 '' "{to: $fga_np_node, ports: [{protocol: TCP, port: 443, endPort: null}]}"
fga_second_egress np-null-ports-other '' '{to: [{ipBlock: {cidr: NODE_OTHER}}], ports: null}'
fga_second_egress np-port-named-pods '' '{to: [{podSelector: {}}], ports: [{protocol: TCP, port: https}]}'
# cidr 판독(계약 ⑭ 보정 — 읽을 수 없는 cidr = 닿음 · IPv6만 노드 아님) — 앞자리 0 옥텟 · 접두 /032 · IPv4 대응 IPv6(점 · 16진 꼴)는
#   레거시 파서 · Go net이 노드 주소로 풀 수 있어 닿는다고 본다. 꼴이 틀린 IPv6도 판독 실패다. 양성 = IPv4 대응이 아닌 IPv6 대역.
fga_second_egress np-bad-cidr '14' "{to: [{ipBlock: {cidr: 'NODE_ZEROPAD'}}], ports: [$fga_np_tcp]}"
fga_second_egress np-bad-cidr-prefix '14' "{to: [{ipBlock: {cidr: 'NODE_PREFIX032'}}], ports: [$fga_np_tcp]}"
fga_second_egress np-bad-cidr-mapped '14' "{to: [{ipBlock: {cidr: 'NODE_MAPPED_DOT'}}], ports: [$fga_np_tcp]}"
fga_second_egress np-bad-cidr-mapped-hex '14' "{to: [{ipBlock: {cidr: 'NODE_MAPPED_HEX'}}], ports: [$fga_np_tcp]}"
fga_second_egress np-bad-cidr-v6 '14' "{to: [{ipBlock: {cidr: '2001:db8::1::/64'}}], ports: [$fga_np_tcp]}"
fga_second_egress np-ipv6-other '' "{to: [{ipBlock: {cidr: '2001:db8::/32'}}], ports: [$fga_np_tcp]}"
# spec.egress 자체 — null · ~ = 규칙 0(Kubernetes 디코드와 같다) · [null] = 빈 규칙 하나(전 목적지 · 전 포트) · 목록도 null도 아닌 꼴 = 판독 실패.
fga_second_egress_value np-null-egress '' 'null'
fga_second_egress_value np-tilde-egress '' '~'
fga_second_egress_value np-null-egress-item '14' '[null]'
fga_second_egress_value np-bad-egress '14' 'fixture' 'egress 규칙 목록 판독 실패'

fga_test_binding() { # <RoleBinding | ClusterRoleBinding>
  local refkind=${1%Binding}
  local ns=', namespace: identity'
  if [[ $1 == ClusterRoleBinding ]]; then ns=''; fi
  cat <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: $refkind
metadata: {name: fixture-reader$ns}
rules: [{apiGroups: [""], resources: [secrets], verbs: [get]}]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: $1
metadata: {name: fixture-test$ns}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: $refkind, name: fixture-reader}
subjects: [{kind: ServiceAccount, name: openfga-operator, namespace: identity}]
EOF
}
fga_add xr-rb-opsa '15' platform/fixture "$(fga_test_binding RoleBinding)"
fga_add xr-crb-opsa '15' platform/fixture "$(fga_test_binding ClusterRoleBinding)"
fga_add xr-role-elsewhere '15' platform/fixture 'apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata: {name: openfga-operator, namespace: identity}
rules: []'
fga_test_safe_data='data: [{secretKey: item, remoteRef: {key: platform/test/fixture, property: item}}]'
fga_add xr-es-target-preshared '15' platform/fixture \
  "$(fga_test_es fixture-test "$fga_test_safe_data" 'target: {name: openfga-preshared, creationPolicy: Merge}')"
fga_add xr-es-name-default '15' platform/fixture \
  "$(fga_test_es openfga-preshared "$fga_test_safe_data")"
fga_add xr-secret-preshared '15' platform/fixture 'apiVersion: v1
kind: Secret
metadata: {name: openfga-preshared, namespace: fixture}
type: Opaque'

fga_test_deployment() { # <Deployment metadata 필드> <파드 라벨>
  cat <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fixture-test
  namespace: identity
$1
spec:
  selector: {matchLabels: $2}
  template:
    metadata: {labels: $2}
    spec: {containers: [{name: fixture, image: example.invalid/fixture}]}
EOF
}
fga_add xr-deploy-optin '15' platform/fixture \
  "$(fga_test_deployment '  labels: {app.kubernetes.io/part-of: openfga, app.kubernetes.io/component: authorization-controller}
  annotations: {openfga.dev/migration-enabled: "true", openfga.dev/migration-service-account: fixture}' '{app: fixture}')"
fga_add xr-annot-elsewhere '15' platform/fixture 'apiVersion: v1
kind: ConfigMap
metadata: {name: fixture-test, namespace: identity, annotations: {openfga.dev/example: fixture}}'
fga_test_operator_labels='{app.kubernetes.io/name: openfga-operator, app.kubernetes.io/instance: openfga}'
fga_add xr-podlabels-npsel '15' platform/fixture "$(fga_test_deployment '' "$fga_test_operator_labels")"
fga_add xr-cronjob-npsel '15' platform/fixture "apiVersion: batch/v1
kind: CronJob
metadata: {name: fixture-test, namespace: identity}
spec:
  schedule: '@daily'
  jobTemplate:
    spec:
      template:
        metadata: {labels: $fga_test_operator_labels}
        spec: {restartPolicy: Never, containers: [{name: fixture, image: example.invalid/fixture}]}"
fga_test_xr_none() {
  fga_test_resource_dir "$1/platform/fixture" "$(fga_test_deployment '' '{app: fixture}')"
}
fga_custom xr-none-ok '' k empty fga_test_xr_none

# ⑮ 갈래를 하나씩 단독으로 판정한다(리뷰 cases F3) — 어노테이션 없이 선택 라벨 둘만(L행) · 라벨 하나(양성) ·
#   operator 이름의 ServiceAccount · RoleBinding(N행 — 주체는 다른 SA라 B행이 아니다).
fga_add xr-deploy-labels-only '15' platform/fixture \
  "$(fga_test_deployment '  labels: {app.kubernetes.io/part-of: openfga, app.kubernetes.io/component: authorization-controller}' '{app: fixture}')"
fga_add xr-deploy-one-label '' platform/fixture \
  "$(fga_test_deployment '  labels: {app.kubernetes.io/part-of: openfga}' '{app: fixture}')"
fga_add xr-sa-elsewhere '15' platform/fixture 'apiVersion: v1
kind: ServiceAccount
metadata: {name: openfga-operator, namespace: identity}'
fga_add xr-rb-name-elsewhere '15' platform/fixture 'apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: openfga-operator, namespace: identity}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: fixture-reader}
subjects: [{kind: ServiceAccount, name: fixture-reader, namespace: identity}]'
# P행의 파드 템플릿 kind = ak_podspec 목록 — ReplicationController가 NP 선택 라벨 둘과 operator SA를 달아도 잡는다(리뷰 bypass F1).
fga_add xr-rc-npsel '15' platform/fixture "apiVersion: v1
kind: ReplicationController
metadata: {name: fixture-rc, namespace: identity}
spec:
  selector: $fga_test_operator_labels
  template:
    metadata: {labels: $fga_test_operator_labels}
    spec:
      serviceAccountName: openfga-operator
      containers: [{name: fixture, image: example.invalid/fixture}]"

# ⑬ · ⑮ ClusterExternalSecret(리뷰 bypass F6) — spec.externalSecretSpec은 선택된 ns마다 ES를 만든다. 그 ES의 키와 실효 target을
#   ES와 같은 규칙으로 본다: 만들어지는 ES 이름 = externalSecretName(없으면 CES 이름) · 실효 target = target.name(없으면 그 ES 이름).
fga_test_ces() { # <CES 이름> <spec 추가 줄 | ''> <externalSecretSpec의 data/dataFrom> [target]
  cat <<EOF
apiVersion: external-secrets.io/v1
kind: ClusterExternalSecret
metadata: {name: $1}
spec:
  namespaceSelectors: [{matchLabels: {kubernetes.io/metadata.name: identity}}]
  $2
  externalSecretSpec:
    secretStoreRef: {kind: ClusterSecretStore, name: vault-data}
    $3
    ${4-}
EOF
}
# 리뷰 재현(x08) — 다른 디렉터리의 CES가 preshared를 읽어 identity의 openfga-preshared로 Merge한다(⑬ 소비자 · ⑮ 예약 target).
fga_add xr-ces '13 15' platform/fixture \
  "$(fga_test_ces fixture-ces '' "data: [{secretKey: item, remoteRef: {key: platform/openfga/preshared, property: key}}]" \
    'target: {name: openfga-preshared, creationPolicy: Merge}')"
fga_add kv-ces-data '13' platform/fixture \
  "$(fga_test_ces fixture-ces '' "data: [{secretKey: item, remoteRef: {key: platform/openfga/preshared, property: key}}]")"
fga_add kv-ces-extract '13' platform/fixture \
  "$(fga_test_ces fixture-ces '' 'dataFrom: [{extract: {key: prod/openfga/preshared}}]')"
fga_add kv-ces-find '13' platform/fixture \
  "$(fga_test_ces fixture-ces '' 'dataFrom: [{find: {path: dev, name: {regexp: "fixture"}}}]')"
fga_add xr-ces-target '15' platform/fixture \
  "$(fga_test_ces fixture-ces '' "$fga_test_safe_data" 'target: {name: openfga-preshared, creationPolicy: Merge}')"
fga_add xr-ces-external-name '15' platform/fixture \
  "$(fga_test_ces fixture-ces 'externalSecretName: openfga-preshared' "$fga_test_safe_data")"
fga_add xr-ces-name-default '15' platform/fixture \
  "$(fga_test_ces openfga-datastore '' "$fga_test_safe_data")"
fga_add xr-ces-target-override '' platform/fixture \
  "$(fga_test_ces openfga-preshared 'externalSecretName: openfga-datastore' "$fga_test_safe_data" 'target: {name: fixture-safe}')"
# 빈 문자열 이름은 생략과 같다(ESO: 빈 target.name → ES 이름 · 빈 externalSecretName → CES 이름) — 「""」가 실효 이름이 되어
#   예약 이름 판정을 비켜 가지 않음을 고정한다(리뷰 fix-check r1 cases N1).
fga_add xr-es-target-empty '15' platform/fixture "apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata: {name: openfga-preshared, namespace: fixture}
spec:
  secretStoreRef: {kind: ClusterSecretStore, name: vault-data}
  $fga_test_safe_data
  target: {name: '', creationPolicy: Owner}"
fga_add xr-ces-external-name-empty '15' platform/fixture \
  "$(fga_test_ces openfga-preshared "externalSecretName: ''" "$fga_test_safe_data")"
fga_add xr-ces-target-empty '15' platform/fixture \
  "$(fga_test_ces fixture-ces 'externalSecretName: openfga-preshared' "$fga_test_safe_data" "target: {name: '', creationPolicy: Merge}")"
