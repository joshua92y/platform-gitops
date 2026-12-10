# T082 D5-4. fga_custom 준비 함수는 복사된 사례 트리만 편집한다.
fga_duplicate_server() {
  local dir="$1/platform/openfga"
  yq 'select(.kind == "Deployment" and .metadata.name == "openfga") | .metadata.namespace = "identity"' \
    "$dir/chart-render.yaml" > "$dir/duplicate.yaml" || return 1
  yq -i '.resources += ["duplicate.yaml"]' "$dir/kustomization.yaml" || return 1
  FGA_TEST_ASSERTS+=('+: Deployment openfga 2개')
}

fga_mutate_helm() { # <루트> <yq 식> [render-failure <원인 문구>]
  local kust="$1/platform/openfga/kustomization.yaml"
  yq -i "$2" "$kust" || return 1
  if [[ ${3:-} == render-failure ]]; then
    # 1 KUST 줄 꼬리에 실리는 kustomize 출력 끝 세 줄의 원인 문구까지 본다 — 차트를 받지 못한 일반 렌더 실패와 구별한다(리뷰 cases F7).
    FGA_TEST_ASSERTS+=('+[FAIL] 1 KUST — kustomize build 실패: platform/openfga' "+$4")
  fi
}

# ⓪ 같은 종류·이름은 네임스페이스가 다르면 kustomize가 모두 렌더한다.
# +16.15(넓힘 — ⑮ operator 선택 라벨 · openfga.dev/ 어노테이션을 가진 Deployment는 이 렌더의 openfga 하나뿐: 둘째 서버 문서)
fga_custom deploy-dup '0 15' k base fga_duplicate_server
fga_drop operator-missing '0' Deployment openfga-operator '+: Deployment openfga-operator 없음'
fga_drop server-missing '0' Deployment openfga '+: Deployment openfga 없음'
fga_custom helm-schema-typo '0' kh helm fga_mutate_helm \
  '.helmCharts[0].valuesInline |= with_entries(.key |= sub("^replicaCount$"; "replicaCounts"))' \
  render-failure "additional properties 'replicaCounts' not allowed"
fga_custom role-test-upstream '0' kh helm fga_mutate_helm \
  '.patches[1].patch |= (from_yaml | .[0].value[0].verbs[0] = "patch" | to_yaml)' \
  render-failure 'testing value /rules failed'
# YAML에서 읽을 수 있지만 JSON 문자열에 이스케이프가 남는 kind.
fga_add yq-bad '0' platform/openfga 'apiVersion: v1
kind: Bad\Kind
metadata: {name: unreadable-kind}' '+: yq 추출 실패'

# ⑦ nodeSelector 필수 키는 ③의 파드 spec 키 집합에도 속한다.
fga_mut nodesel-missing '7 3' Deployment openfga \
  '[{"op":"remove","path":"/spec/template/spec/nodeSelector"}]'
fga_mut nodesel-extra '7' Deployment openfga \
  '[{"op":"add","path":"/spec/template/spec/nodeSelector/extra","value":"fixture"}]'
fga_mut affinity-present '7 3' Deployment openfga \
  '[{"op":"add","path":"/spec/template/spec/affinity","value":{}}]'
fga_mut tolerations-present '7 3' Deployment openfga \
  '[{"op":"add","path":"/spec/template/spec/tolerations","value":[{"key":"fixture","operator":"Exists"}]}]'
fga_mut opnodesel-missing '7 3' Deployment openfga-operator \
  '[{"op":"remove","path":"/spec/template/spec/nodeSelector"}]'

# ⑧ vB의 migration-volumes 값, applyMigrations=false일 때 빠지는 차트 어노테이션 세 개.
fga_mut annot-reloader-missing '8' Deployment openfga \
  '[{"op":"remove","path":"/metadata/annotations/reloader.stakater.com~1auto"}]'
fga_mut annot-wave-missing '8' Deployment openfga \
  '[{"op":"remove","path":"/metadata/annotations/argocd.argoproj.io~1sync-wave"}]'
fga_mut annot-migration-volumes '8' Deployment openfga \
  '[{"op":"add","path":"/metadata/annotations/openfga.dev~1migration-volumes","value":"[{\"emptyDir\":{},\"name\":\"x\"}]"}]'
fga_mut annot-migration-sa '8' Deployment openfga \
  '[{"op":"add","path":"/metadata/annotations/openfga.dev~1migration-service-account","value":"fixture"}]'
fga_mut annot-trigger-form '8' Deployment openfga \
  '[{"op":"replace","path":"/metadata/annotations/openfga.dev~1migration-trigger","value":"short"}]'
fga_mut annot-migration-enabled-missing '8' Deployment openfga \
  '[{"op":"remove","path":"/metadata/annotations/openfga.dev~1migration-enabled"},
    {"op":"remove","path":"/metadata/annotations/openfga.dev~1container-name"},
    {"op":"remove","path":"/metadata/annotations/openfga.dev~1migration-trigger"}]'
fga_mut podannot-extra '8' Deployment openfga \
  '[{"op":"add","path":"/spec/template/metadata/annotations/fixture","value":"extra"}]'
fga_mut opannot-present '8' Deployment openfga-operator \
  '[{"op":"add","path":"/metadata/annotations","value":{"fixture":"extra"}}]'
fga_mut annot-container-name '8' Deployment openfga \
  '[{"op":"replace","path":"/metadata/annotations/openfga.dev~1container-name","value":"server"}]'

# ⑨ 훅은 파드 템플릿에도 적용된다. Job·Pod 추가는 ⑩ 객체 집합도 바꾼다.
fga_mut hook-helm '9' Service openfga \
  '[{"op":"add","path":"/metadata/annotations","value":{"helm.sh/hook":"pre-install"}}]'
fga_mut hook-argocd '9' ServiceAccount openfga \
  '[{"op":"add","path":"/metadata/annotations","value":{"argocd.argoproj.io/hook":"PreSync"}}]'
# vA (operator 비활성) 실측 렌더의 훅 Job 한 장.
# +16.4(넓힘 — ④ 모든 컨테이너의 secretKeyRef는 정확히 둘: vA Job의 OPENFGA_DATASTORE_URI 참조가 셋째다)
fga_add job-present '9 10 4' platform/openfga 'apiVersion: batch/v1
kind: Job
metadata:
  annotations:
    helm.sh/hook: post-install, post-upgrade, post-rollback, post-delete
    helm.sh/hook-delete-policy: before-hook-creation
    helm.sh/hook-weight: "-5"
  labels:
    app.kubernetes.io/component: authorization-controller
    app.kubernetes.io/instance: openfga
    app.kubernetes.io/managed-by: Helm
    app.kubernetes.io/name: openfga
    app.kubernetes.io/part-of: openfga
    app.kubernetes.io/version: v1.23.0
    helm.sh/chart: openfga-0.4.3
  name: openfga-migrate
spec:
  backoffLimit: 1
  template:
    metadata:
      annotations:
        helm.sh/hook: post-install, post-upgrade, post-rollback, post-delete
        helm.sh/hook-delete-policy: before-hook-creation
        helm.sh/hook-weight: "-5"
      labels:
        app.kubernetes.io/component: authorization-controller
        app.kubernetes.io/instance: openfga
        app.kubernetes.io/managed-by: Helm
        app.kubernetes.io/name: openfga
        app.kubernetes.io/part-of: openfga
        app.kubernetes.io/version: v1.23.0
        helm.sh/chart: openfga-0.4.3
    spec:
      containers:
      - args:
        - migrate
        env:
        - name: OPENFGA_DATASTORE_ENGINE
          value: postgres
        - name: OPENFGA_DATASTORE_URI
          valueFrom:
            secretKeyRef:
              key: uri
              name: openfga-datastore
        image: openfga/openfga:v1.23.0@sha256:2a1b4ef95f2f27e6d420f11cf14390b4f537e699de8d18b6a07d8b355e11cf02
        name: migrate-database
        resources: {}
        securityContext:
          allowPrivilegeEscalation: false
          capabilities:
            drop:
            - ALL
          readOnlyRootFilesystem: true
          runAsNonRoot: true
          seccompProfile:
            type: RuntimeDefault
      nodeSelector:
        role: platform
      restartPolicy: Never
      serviceAccountName: openfga'
fga_add pod-present '9 10' platform/openfga 'apiVersion: v1
kind: Pod
metadata: {name: fixture}
spec:
  containers: [{name: fixture, image: fixture}]'

# ⑩ v-nons(Release.Namespace가 default) · vC(중복 SA)는 실제 차트를 렌더한다.
fga_add obj-extra '10' platform/openfga 'apiVersion: networking.k8s.io/v1
kind: Ingress
metadata: {name: fixture}
spec:
  defaultBackend: {service: {name: openfga, port: {name: http}}}'
# +16.15(넓힘 — ⑮ NP 선택 라벨을 가진 워크로드는 이 렌더의 Deployment identity/openfga-operator 하나뿐: ns가 default로 바뀐 operator
#   파드 템플릿은 그 객체(⑩의 group · kind · ns · 이름)가 아니다 — 리뷰 cases F4 반박 결론)
fga_custom obj-ns-default '10 2 15' kh helm fga_mutate_helm 'del(.helmCharts[0].namespace)'
fga_mut obj-ns-other '10' Service openfga \
  '[{"op":"add","path":"/metadata/namespace","value":"monitoring"}]'
fga_custom obj-dup-sa '10 2' kh helm fga_mutate_helm '.helmCharts[0].valuesInline.serviceAccount.create = true'
fga_drop obj-missing-es '10 4' ExternalSecret openfga-preshared

# ⑪
fga_mut replicas-2 '11' Deployment openfga \
  '[{"op":"replace","path":"/spec/replicas","value":2}]'
fga_mut req-cpu '11' Deployment openfga \
  '[{"op":"replace","path":"/spec/template/spec/containers/0/resources/requests/cpu","value":"100m"}]'
fga_mut lim-cpu-present '11' Deployment openfga \
  '[{"op":"add","path":"/spec/template/spec/containers/0/resources/limits/cpu","value":"100m"}]'
fga_mut oplim-mem '11' Deployment openfga-operator \
  '[{"op":"replace","path":"/spec/template/spec/containers/0/resources/limits/memory","value":"256Mi"}]'

# ⑫ operator에는 volumes와 volumeMounts 키 자체가 없다(③).
fga_mut vol-extra '12' Deployment openfga \
  '[{"op":"add","path":"/spec/template/spec/volumes/-","value":{"name":"fixture","emptyDir":{}}}]'
fga_mut vol-optional '12' Deployment openfga \
  '[{"op":"test","path":"/spec/template/spec/volumes/0/name","value":"pg-ca"},
    {"op":"add","path":"/spec/template/spec/volumes/0/secret/optional","value":true}]'
fga_mut mount-subpath '12' Deployment openfga \
  '[{"op":"test","path":"/spec/template/spec/containers/0/volumeMounts/0/name","value":"pg-ca"},
    {"op":"add","path":"/spec/template/spec/containers/0/volumeMounts/0/subPath","value":"fixture"}]'
fga_mut mount-rw '12' Deployment openfga \
  '[{"op":"test","path":"/spec/template/spec/containers/0/volumeMounts/0/name","value":"pg-ca"},
    {"op":"replace","path":"/spec/template/spec/containers/0/volumeMounts/0/readOnly","value":false}]'
fga_mut opvol-present '12 3' Deployment openfga-operator \
  '[{"op":"add","path":"/spec/template/spec/volumes","value":[{"name":"fixture","emptyDir":{}}]},
    {"op":"add","path":"/spec/template/spec/containers/0/volumeMounts","value":[{"name":"fixture","mountPath":"/fixture"}]}]'
