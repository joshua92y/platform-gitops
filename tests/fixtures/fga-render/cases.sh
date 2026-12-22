# D5-4. 같은 양성 렌더를 복사하고 해당 사례가 지정한 변이만 적용한다.
# 분리한 절의 모든 사례는 validate.tests.sh의 run_case 및 부분 실행 필터를 그대로 쓴다.
FGA_L='platform/openfga (rendered)'
FGA_OK="+[PASS] 16 FGA — $FGA_L:"
FGA_NONE='+부분 트리(픽스처)라 대상 없음'
FGA_NO='-[PASS] 16 FGA'
FGA_NOF='-[FAIL] 16.'

fga_case() { # <id> <트리> <k|kh> <기대 FAIL 번호 목록>
  local id=$1 root=$2 need=$3 expected=$4 n e
  local -a args=(--script "$FGA_TEST_SCRIPT") assertions=()
  if [[ -n $FGA_TEST_CWD ]]; then args+=(--cwd "$FGA_TEST_CWD"); fi
  for e in "${FGA_TEST_ENV[@]}"; do args+=(--env "$e"); done
  if ! command -v kustomize >/dev/null 2>&1 || { [[ $need == kh ]] && ! command -v helm >/dev/null 2>&1; }; then
    assertions=('+16 FGA — 도구 없음')
  elif [[ -z $expected ]]; then
    assertions=("$FGA_OK" "$FGA_NOF" "${FGA_TEST_ASSERTS[@]}")
  else
    assertions=("$FGA_NO" "${FGA_TEST_ASSERTS[@]}")
    for ((n = 0; n <= 15; n++)); do
      if [[ " $expected " == *" $n "* ]]; then assertions+=("+[FAIL] 16.$n ")
      else assertions+=("-[FAIL] 16.$n "); fi
    done
  fi
  # 부분 트리는 다른 검사의 FAIL도 있다. 해당 번호 뒤 공백까지 보아 16.1과 16.10을 구별한다.
  run_case "fga-$id" "$root" 1 "${args[@]}" "${assertions[@]}"
}

fga_custom() { # <id> <기대 FAIL 번호> <k|kh> <base|helm|empty> <준비 함수> [준비 함수 인자...]
  local id=$1 expected=$2 need=$3 tree=$4 setup=$5
  shift 5
  if ! any_selected "fga-$id"; then skip_cases "fga-$id"; return 0; fi
  local root="$TMP/fga-cases/$id" FGA_TEST_SCRIPT=$VALIDATE FGA_TEST_CWD=''
  local -a FGA_TEST_ASSERTS=() FGA_TEST_ENV=()
  if ! mkdir -p "$root" || { [[ $tree != empty ]] && ! cp -R -- "$FIX/fga-render/$tree/platform" "$root/"; } ||
     ! "$setup" "$root" "$@"; then
    fail_case "fga-$id" '변이 트리를 준비할 수 없음'
    return 0
  fi
  fga_case "$id" "$root" "$need" "$expected"
}

fga_test_patch() {
  local file="$1/platform/openfga/kustomization.yaml"
  FGA_TEST_KIND=$2 FGA_TEST_NAME=$3 FGA_TEST_PATCH=$4 yq -i \
    '.patches += [{"target":{"kind":strenv(FGA_TEST_KIND),"name":strenv(FGA_TEST_NAME)},"patch":strenv(FGA_TEST_PATCH)}]' "$file"
}
fga_mut() {
  fga_custom "$1" "$2" k base fga_test_patch "$3" "$4" "$5"
}
fga_test_add() {
  local dir="$1/$2" manifest=$3
  shift 3
  FGA_TEST_ASSERTS+=("$@")
  mkdir -p "$dir" || return 1
  printf '%s\n' "$manifest" > "$dir/extra.yaml" || return 1
  if [[ -f $dir/kustomization.yaml ]]; then
    yq -i '.resources += ["extra.yaml"]' "$dir/kustomization.yaml"
  else
    printf '%s\n' 'apiVersion: kustomize.config.k8s.io/v1beta1' 'kind: Kustomization' 'resources: [extra.yaml]' > "$dir/kustomization.yaml"
  fi
}
fga_add() {
  fga_custom "$1" "$2" k base fga_test_add "${@:3}"
}
fga_test_drop() {
  local dir="$1/platform/openfga" kind=$2 name=$3 file
  shift 3
  FGA_TEST_ASSERTS+=("$@")
  for file in "$dir/chart-render.yaml" "$dir/externalsecrets.yaml" "$dir/serviceaccount.yaml"; do
    FGA_TEST_KIND=$kind FGA_TEST_NAME=$name yq -i \
      'select(.kind != strenv(FGA_TEST_KIND) or .metadata.name != strenv(FGA_TEST_NAME))' "$file" || return 1
  done
}
fga_drop() {
  fga_custom "$1" "$2" k base fga_test_drop "${@:3}"
}
fga_test_no_deploy() {
  yq -i 'select(.kind != "Deployment")' "$1/platform/openfga/chart-render.yaml" || return 1
  FGA_TEST_ASSERTS+=("$FGA_NONE" '+Deployment 0개')
}
fga_test_no_dir() {
  FGA_TEST_ASSERTS+=("$FGA_NONE" '+platform/openfga 없음')
}
# FGA_OK 앞부분은 대상 없음 두 갈래의 PASS 줄에도 맞는다 — 양성은 로컬 렌더 계약까지 돌았음을 단언한다(리뷰 cases F9).
#   「대상 없음」 금지는 검사 16의 두 갈래 줄로 좁힌다(다른 검사 — 3.8 · 15 AK 등 — 도 같은 출력에 「대상 없음」을 찍는다).
fga_test_ok() {
  FGA_TEST_ASSERTS+=("+[PASS] 16 FGA — $FGA_L: 객체 9개 · 서버와 operator 계약"
    "-16 FGA — $FGA_L: platform/openfga 없음" "-16 FGA — $FGA_L: Deployment 0개")
}

fga_custom ok '' k base fga_test_ok
fga_custom no-deploy '' k base fga_test_no_deploy
fga_custom no-dir '' k empty fga_test_no_dir
source "$FIX/fga-render/cases-local.sh"
source "$FIX/fga-render/cases-render.sh"
source "$FIX/fga-render/cases-global.sh"
source "$FIX/fga-render/cases-tgz.sh"
