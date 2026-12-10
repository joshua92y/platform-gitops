# 검사 16.0 — 실제 helm 사례는 받을 수 없을 때 나오는 일반 오류로도 통과하지 않도록
# sha 대조 · 판 행 없음 문구까지 확인한다. 사본은 자기검사의 임시 디렉터리에만 둔다.
fga_helm_pin_copy() {
  local version=$1 short=$2 zeros
  printf -v zeros '%064d' 0
  FGA_TEST_SCRIPT="$TMP/validate.fga-$short.sh"
  awk -v value="FGA_CHART_PINS='$version=$zeros'" '
    /^FGA_CHART_PINS=/ { print value; found++; next }
    { print }
    END { if (found != 1) exit 1 }
  ' "$VALIDATE" > "$FGA_TEST_SCRIPT"
}
fga_helm_ok() {
  FGA_TEST_ASSERTS+=('+chart tgz = 기록값(0.4.3 · sha256 8399df1a6d1b…)')
}
fga_helm_wrong_pin() {
  FGA_TEST_ASSERTS+=('+차트 tgz sha256 ' '+≠ 기록값 ')
  fga_helm_pin_copy 0.4.3 chart-pin
}
fga_helm_missing_pin() {
  FGA_TEST_ASSERTS+=('+차트 tgz 기록값 없음' '-curl 종료 코드')
  fga_helm_pin_copy 0.4.2 chart-pin-nover
}
fga_custom ok-helm '' kh helm fga_helm_ok
fga_custom chart-pin '0' kh helm fga_helm_wrong_pin
# +16.5(넓힘 — ⑤ 서버 차트 라벨 판(0.4.3)의 tgz 기록값 행이 있어야 한다: 사본 기록값 표에 0.4.3 행이 없다)
fga_custom chart-pin-nover '0 5' kh helm fga_helm_missing_pin

# 16.5의 기록값 배선 — 사본 validate.sh의 기록값 표만 바꾼다(렌더는 그대로).
fga_validate_copy() { # <사본 이름> <awk 프로그램> — 고친 줄이 정확히 하나여야 한다(END에서 found 확인)
  FGA_TEST_SCRIPT="$TMP/validate.fga-$1.sh"
  awk "$2" "$VALIDATE" > "$FGA_TEST_SCRIPT"
}
# ⑤ 「차트 판 = helmCharts[].version」만 단독으로 깨는 사례(리뷰 cases F2): 0.4.2 · 0.4.3 두 행이 모두 유효하고 라벨만 0.4.2다.
#   k 모드 base에는 helmCharts가 없어 FGA_CHART_VER가 비므로 이 갈래는 kh 트리에서만 돈다.
fga_test_chart_label_helmver() {
  local zeros
  printf -v zeros '%064d' 0
  fga_validate_copy chart-label-helmver "/^FGA_CHART_PINS='0[.]4[.]3=[0-9a-f]+'\$/ { sub(/'\$/, \" 0.4.2=$zeros'\"); found++ }
    { print }
    END { if (found != 1) exit 1 }" || return 1
  FGA_TEST_ASSERTS+=('+helm.sh/chart 판 ≠ 차트 기록값 행 또는 helmCharts 판')
  fga_test_patch "$1" Deployment openfga \
    '[{"op":"test","path":"/metadata/labels/helm.sh~1chart","value":"openfga-0.4.3"},{"op":"replace","path":"/metadata/labels/helm.sh~1chart","value":"openfga-0.4.2"}]'
}
fga_custom chart-label-helmver '5' kh helm fga_test_chart_label_helmver
# 기록값 꼴(64자리 소문자 hex) 판정의 16.5 쪽 배선(리뷰 cases F8 ①) — 서버 이미지 기록 · 차트 기록에서 한 자리를 뺀다.
fga_test_image_pin_form() {
  fga_validate_copy image-pin-form '/^FGA_IMAGE_PINS=/ { found += sub(/v1[.]23[.]0=sha256:[0-9a-f]/, "v1.23.0=sha256:") }
    { print }
    END { if (found != 1) exit 1 }' || return 1
  FGA_TEST_ASSERTS+=('+app.kubernetes.io/version에 대응하는 이미지 digest 기록값 없음 또는 형식 오류')
}
fga_custom image-pin-form '5' k base fga_test_image_pin_form
fga_test_chart_pin_form() {
  fga_validate_copy chart-pin-form '/^FGA_CHART_PINS=/ { found += sub(/0[.]4[.]3=[0-9a-f]/, "0.4.3=") }
    { print }
    END { if (found != 1) exit 1 }' || return 1
  FGA_TEST_ASSERTS+=('+helm.sh/chart 판 ≠ 차트 기록값 행 또는 helmCharts 판')
}
fga_custom chart-pin-form '5' k base fga_test_chart_pin_form

# ⓪ 차트 캐시(리뷰 bypass F2). kustomize는 <디렉터리>/charts/<차트>-<판>/<차트>가 있으면 받지 않고 그 사본을 렌더한다.
#   tracked: 실제 차트를 풀어 Service 템플릿에 검사 16이 보지 않는 필드(sessionAffinity)를 더한 캐시를 Git 인덱스에 넣는다 —
#   준비 단계에서 그 캐시로 렌더해 변조가 렌더에 실렸음을 먼저 확인한다(16.0은 받은 tgz만 대조해 이 캐시를 보지 못했다).
#   untracked: 같은 사본 트리를 Git 저장소로 두되 캐시는 추적하지 않는다(렌더가 만든 로컬 캐시 — 통과해야 한다).
#   unreadable: Git 작업 트리 안에서 인덱스를 읽지 못하면(GIT_DIR이 없는 경로) 추적 여부를 모르므로 실패한다.
fga_test_chart_cache() { # <루트> <tracked|untracked|unreadable>
  local root=$1 mode=$2 dir="$1/platform/openfga" cache rendered
  case $mode in
    unreadable)
      FGA_TEST_ENV+=("GIT_DIR=$root/no-such-git-dir")
      FGA_TEST_ASSERTS+=('+platform/openfga/charts: Git 인덱스를 읽을 수 없어')
      return 0 ;;
  esac
  git -C "$root" init -q || return 1
  # 도구가 없으면 fga_case가 「도구 없음」만 단언한다 — 캐시 준비를 건너뛴다.
  command -v kustomize >/dev/null 2>&1 && command -v helm >/dev/null 2>&1 || return 0
  kustomize build --enable-helm "$dir" > /dev/null || return 1
  cache="$dir/charts/openfga-0.4.3/openfga"
  [[ -f $cache/templates/service.yaml ]] || return 1
  if [[ $mode == untracked ]]; then
    FGA_TEST_ASSERTS+=('+chart tgz = 기록값(0.4.3 · sha256 8399df1a6d1b…)')
    return 0
  fi
  awk '{ print } /^spec:/ && !done { print "  sessionAffinity: ClientIP"; done = 1 } END { if (!done) exit 1 }' \
    "$cache/templates/service.yaml" > "$cache/templates/service.yaml.new" || return 1
  mv -- "$cache/templates/service.yaml.new" "$cache/templates/service.yaml" || return 1
  rendered=$(kustomize build --enable-helm "$dir") || return 1
  [[ ${rendered//$'\r'/} == *$'\n  sessionAffinity: ClientIP\n'* ]] || return 1
  # 변조한 템플릿 하나만 인덱스에 넣는다 — 규칙은 「추적 파일 0」이라 하나면 충분하고, 캐시 전체는 Windows 경로 길이를 넘는다.
  git -C "$root" -c core.autocrlf=false add -f -- platform/openfga/charts/openfga-0.4.3/openfga/templates/service.yaml || return 1
  FGA_TEST_ASSERTS+=('+platform/openfga/charts: Git 인덱스에 추적 파일이 있다' '-curl 종료 코드')
}
fga_custom chart-cache-tracked '0' kh helm fga_test_chart_cache tracked
fga_custom chart-cache-untracked '' kh helm fga_test_chart_cache untracked
fga_custom chart-cache-unreadable '0' k base fga_test_chart_cache unreadable

# AK의 함수 하네스와 같이 validate.sh에 있는 함수를 그대로 실행한다. 이 드라이버에
# 정의한 curl은 고정 인자를 검사하고 사전에 만든 파일만 복사한다(네트워크 0).
fga_tgz_driver() {
  local dst=$1
  cat > "$dst" <<'SCRIPT' || return 1
#!/usr/bin/env bash
set -euo pipefail
ROOT=$1
scenario=$2
repo='https://charts.example.invalid/sub'
base_url="$repo/dist/openfga.tgz"
FGA_CHART_VER=''; FGA_CHART_TXT=''; FGA_TMP_DIR=''; CRD_SCHEMA_DIR=''; AK_TMP_DIR=''
N_FAIL=0; FAIL_LINES=(); SKIP_TOOLS=0
declare -A TOOL_OK=([curl]=1) TOOL_HINT=()
curl() {
  local url=${!#} out='' previous='' rc=0
  local arg
  local -a args=()
  for arg in "$@"; do
    if [[ $previous == -o ]]; then out=$arg; args+=('<out>'); else args+=("$arg"); fi
    previous=$arg
  done
  printf '%s\n' "CALL ${args[*]}" >> "$ROOT/calls"
  [[ ${args[*]} == "-q -fsSL --proto =https --proto-redir =https --max-time 60 --max-filesize 1048576 -o <out> $url" ]] || return 97
  case "$url" in
    "$repo/index.yaml")
      if [[ $scenario == index-rc ]]; then return 22; fi
      cp -- "$ROOT/index.yaml" "$out" ;;
    "$base_url")
      case "$scenario" in
        redirect-http) rc=1 ;;  # 이 옵션에서 http 리다이렉트가 거부된 curl 종료 코드
        fetch-fail) rc=22 ;;
        big) head -c 1048577 /dev/zero > "$out" ;; # Content-Length가 없는 응답의 사후 상한
        sha) printf 'fixture different chart\n' > "$out" ;;
        *) cp -- "$ROOT/good.tgz" "$out" ;;
      esac
      return "$rc" ;;
    *) return 7 ;;
  esac
}
SCRIPT
  # 정의 시작부터 닫는 중괄호까지 가져간다. 구현이 없는 적색 실행도 사례별로 실패한다.
  awk '
    BEGIN {
      split("rel ak_row fga_pin_valid fga_tmp_cleanup fga_chart_tgz crd_schema_cleanup ak_tmp_cleanup need_tool report fail", names, " ")
      for (i in names) required[names[i]] = 1
    }
    /^(export )?(YQ_SEP|FGA_CHART_NAME|FGA_CURL_MAX_TIME|FGA_INDEX_MAX_BYTES|FGA_TGZ_MAX_BYTES)=/ {print; next}
    {
      if (!copy) {
        name = $0
        sub(/\(\) \{.*/, "", name)
        if (!(name in required)) next
        seen[name]++
        copy = 1
      }
      print
      if ($0 ~ /^}/ || $0 ~ /^[a-z_]+\(\) \{.*; }$/) copy = 0
    }
    END { for (name in required) if (seen[name] != 1) exit 1 }
  ' "$VALIDATE" >> "$dst" || return 1
  cat >> "$dst" <<'SCRIPT' || return 1
if [[ $scenario == pin-form ]]; then
  printf -v zeros '%064d' 0
  # 정상 두 꼴과 63자 · 대문자 · 이미지 접두 누락. chart는 접두가 없다.
  fga_pin_valid chart "$zeros" && fga_pin_valid image "sha256:$zeros" || exit 2
  if fga_pin_valid chart "${zeros:1}" || fga_pin_valid chart "A${zeros:1}" ||
     fga_pin_valid image "$zeros" || fga_pin_valid image "sha256:A${zeros:1}"; then exit 3; fi
fi
fga_chart_tgz "$ROOT/kustomization.yaml"
printf 'TXT=[%s]\n' "$FGA_CHART_TXT"
printf 'NCALL=%s\n' "$(wc -l < "$ROOT/calls" | tr -d '[:space:]')"
printf 'FAILS=%s\n' "$N_FAIL"
if compgen -G "$TMPDIR/validate-fga-chart.*" > /dev/null; then exit 4; fi
cat "$ROOT/calls"
SCRIPT
  bash -n "$dst"
}

fga_tgz_case() { # <시나리오> <기대 curl 횟수> <기대 16.0 FAIL 수> <있어야 할 문구> [없어야 할 문구]
  local scenario=$1 name="fga-tgz-$1" expected_calls=$2 expected_fails=$3 reason=$4 forbidden=${5:-}
  local version=0.4.3 urls='["dist/openfga.tgz"]' pins sha out rc=0 dir status
  if [[ $scenario == pin-form ]]; then name=fga-pin-form; fi
  selected "$name" || return 0
  dir="$TMP/$name"
  if [[ $FGAT_READY != 1 ]]; then fail_case "$name" '16.0의 판 기록 · 차트 검증 함수를 읽을 수 없음'; return 0; fi
  mkdir -p "$dir/tmp"
  printf 'fixture openfga chart\n' > "$dir/good.tgz"
  if command -v sha256sum >/dev/null 2>&1; then
    sha=$(sha256sum "$dir/good.tgz" | cut -c1-64)
  else
    sha=$(shasum -a 256 "$dir/good.tgz" | cut -c1-64)
  fi
  pins="0.4.3=$sha"
  # urls 값은 YAML 흐름 꼴이다 — 큰따옴표 안의 \x01 · \n · \0은 YAML 이스케이프로 제어 문자가 된다.
  case $scenario in
    http) urls='["http://example.invalid/openfga.tgz"]' ;;
    no-version) version=0.4.2 ;;
    urls-two) urls='["dist/openfga.tgz", "https://mirror.example.invalid/openfga.tgz"]' ;;
    pin-form) pins="0.4.3=${sha:1}" ;;
    pin-missing) pins="0.4.2=$sha" ;;
    abspath) urls='["/sub/dist/openfga.tgz"]' ;;
    netpath) urls='["//charts.example.invalid/sub/dist/openfga.tgz"]' ;;
    ctl) urls='["dist/openfga\x01.tgz"]' ;;
    trailing-nl) urls='["dist/openfga.tgz\n"]' ;;
    nul) urls='["dist/openfga\0.tgz"]' ;;
    notstr) urls='[12345]' ;;
  esac
  printf 'helmCharts:\n- name: openfga\n  repo: https://charts.example.invalid/sub\n  version: 0.4.3\n' > "$dir/kustomization.yaml"
  if [[ $scenario == kust-two ]]; then
    printf '%s\n' '- {name: openfga, repo: https://charts.example.invalid/sub, version: 0.4.3, releaseName: fixture}' >> "$dir/kustomization.yaml"
  fi
  case $scenario in
    index-big) head -c 1048577 /dev/zero > "$dir/index.yaml" ;;
    index-bad) printf '{{{\n' > "$dir/index.yaml" ;;
    *)
      printf 'entries:\n  openfga:\n    - version: %s\n      urls: %s\n' "$version" "$urls" > "$dir/index.yaml"
      if [[ $scenario == dup ]]; then printf '    - version: %s\n      urls: %s\n' "$version" "$urls" >> "$dir/index.yaml"; fi ;;
  esac
  : > "$dir/calls"
  out=$(FGA_CHART_PINS="$pins" TMPDIR="$dir/tmp" bash "$FGAT_DRV" "$dir" "$scenario" 2>&1) || rc=$?
  N=$((N + 1))
  # 받은 뒤 PASS면 PASS 조각, FAIL이면 빈 조각이어야 한다. 호출 수와 FAIL 수는 줄 전체로 대조한다(1과 10을 구별).
  status='TXT=[]'
  if [[ $expected_fails == 0 ]]; then status='TXT=[chart tgz = 기록값(0.4.3'; fi
  if [[ $rc == 0 && $out == *"$status"* && $out == *"$reason"* && ( -z $forbidden || $out != *"$forbidden"* ) &&
        $'\n'"$out"$'\n' == *$'\n'"NCALL=$expected_calls"$'\n'* && $'\n'"$out"$'\n' == *$'\n'"FAILS=$expected_fails"$'\n'* ]]; then
    printf '[PASS] %s\n' "$name"
  else
    NF=$((NF + 1)); FAILED+=("$name")
    printf '[FAIL] %s\n       - exit %s · 기대 curl %s회 · 16.0 FAIL %s개 · 문구 %s\n%s\n' "$name" "$rc" "$expected_calls" "$expected_fails" "$reason" "$out"
  fi
}
FGAT_DRV="$TMP/fga-tgz-driver.sh"
FGAT_READY=0
FGAT_CASES=(fga-tgz-http fga-tgz-relative fga-tgz-redirect-http fga-tgz-big fga-tgz-no-version fga-tgz-urls-two fga-tgz-sha
  fga-tgz-fetch-fail fga-pin-form fga-tgz-pin-missing fga-tgz-abspath fga-tgz-netpath fga-tgz-ctl fga-tgz-trailing-nl fga-tgz-nul
  fga-tgz-dup fga-tgz-notstr fga-tgz-index-rc fga-tgz-index-big fga-tgz-index-bad fga-tgz-kust-two)
if any_selected "${FGAT_CASES[@]}"; then
  mkdir -p "$TMP"
  if fga_tgz_driver "$FGAT_DRV"; then FGAT_READY=1; fi
fi
fga_tgz_case http 1 1 'https://로 시작하지 않는다'
fga_tgz_case relative 2 0 'TXT=[chart tgz = 기록값(0.4.3'
fga_tgz_case redirect-http 2 1 'curl 종료 코드 1 ·'
fga_tgz_case big 2 1 '1048577바이트 > 상한 1048576'
fga_tgz_case no-version 1 1 "'openfga' 0.4.3 항목 없음"
fga_tgz_case urls-two 2 0 'TXT=[chart tgz = 기록값(0.4.3'
fga_tgz_case sha 2 1 '≠ 기록값 '
fga_tgz_case fetch-fail 2 1 'curl 종료 코드 22 ·'
fga_tgz_case pin-form 0 1 '64자리 소문자 hex'
# AK 함수 하네스(ak-tgz-*)와 같은 갈래 — 사본 함수의 표류를 잡는다(리뷰 cases F8 ② ③).
#   pin-missing: 기록값 행이 없으면 받기 전에 FAIL(curl 0 — 네트워크가 되는 환경에서도 「받은 뒤 기록값 없음」으로 바뀌면 빨강).
fga_tgz_case pin-missing 0 1 "helmCharts 'openfga' 0.4.3: 차트 tgz 기록값 없음"
fga_tgz_case abspath 2 0 ' -o <out> https://charts.example.invalid/sub/dist/openfga.tgz'
fga_tgz_case netpath 2 0 ' -o <out> https://charts.example.invalid/sub/dist/openfga.tgz'
fga_tgz_case ctl 1 1 'URL https://charts.example.invalid/sub/dist/openfga?.tgz 에 제어 문자'
fga_tgz_case trailing-nl 1 1 'URL https://charts.example.invalid/sub/dist/openfga.tgz? 에 제어 문자'
fga_tgz_case nul 1 1 'URL https://charts.example.invalid/sub/dist/openfga?.tgz 에 제어 문자' 'null byte'
fga_tgz_case dup 1 1 "'openfga' 0.4.3 항목 둘 이상"
fga_tgz_case notstr 1 1 "'openfga' 0.4.3 항목의 urls[0]이 문자열이 아니다"
fga_tgz_case index-rc 1 1 'sub/index.yaml(curl 종료 코드 22 ·'
fga_tgz_case index-big 1 1 'index.yaml 1048577바이트 > 상한 1048576'
fga_tgz_case index-bad 1 1 'index.yaml 판독 실패(https://charts.example.invalid/sub/index.yaml'
fga_tgz_case kust-two 0 1 "helmCharts 'openfga': 항목 2개 — 정확히 하나"
