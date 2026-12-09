#!/usr/bin/env bats

# Bats is a testing framework for Bash
# Documentation https://bats-core.readthedocs.io/en/stable/
# Bats libraries documentation https://github.com/ztombol/bats-docs

# For local tests, install bats-core, bats-assert, bats-file, bats-support
# And run this in the add-on root directory:
#   bats ./tests/test.bats
# To exclude release tests:
#   bats ./tests/test.bats --filter-tags '!release'
# For debugging:
#   bats ./tests/test.bats --show-output-of-passing-tests --verbose-run --print-output-on-failure

setup() {
  set -eu -o pipefail

  # Base config
  export GITHUB_REPO=envsa/ddev-envsa-config
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  export CI=true

  # Configure bats
  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH:-}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  # Configure project and directories
  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME="envsa-test-${BASHPID:-$$}-${BATS_TEST_NUMBER}"
  mkdir -p "${HOME}/tmp"
  TESTDIR="$(mktemp -d "${HOME}/tmp/${PROJNAME}.XXXXXX")"
  export TESTDIR

  # Ensure test project is a fresh one
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true

  # Configure DDEV project in the test dir
  cd "${TESTDIR}"
  run ddev config \
    --project-name="${PROJNAME}" \
    --project-tld=ddev.site \
    --webserver-type=apache-fpm \
    --docroot=web \
    --web-environment-add=PLAYWRIGHT_BROWSERS_PATH=/mnt/ddev-global-cache/playwright
  assert_success

  # Copy our fixtures over
  rsync -a --exclude='node_modules/' \
    "${DIR}/tests/fixtures/" "${TESTDIR}/"

  # Start DDEV
  run ddev start -y
  assert_success
}

health_checks() {
  # Port configuration checks
  _check_exposed_ports
  _check_describe_output
  _check_configurable_ports

  # Apache configuration checks
  _check_ssi_module
  _check_ssi_cookie
  _check_ssi_include
  _check_apache_symlinks
  _check_apache_headers
  _check_apache_override
  _check_apache_directory_listing

  # Dependency checks
  _check_required_dependencies
  _check_image_optimize_binaries

  # Playwright checks
  _check_playwright_browsers

  # PNPM checks
  _check_pnpm_versioning
  _check_pnpm_shared_directory
}

teardown() {
  set -eu -o pipefail
  [[ -n "${TESTDIR:-}" ]] || return 0

  if [[ "${KEEP_FAILED_PROJECT:-false}" == "true" && "${BATS_TEST_COMPLETED:-}" != "1" ]]; then
    echo "# Preserving failed DDEV project" >&3
    echo "# Project: ${PROJNAME}" >&3
    echo "# Directory: ${TESTDIR}" >&3
    echo "# URL: https://${PROJNAME}.ddev.site" >&3
    return 0
  fi
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1
  # Persist TESTDIR if running inside GitHub Actions. Useful for uploading test result artifacts
  # See example at https://github.com/ddev/github-action-add-on-test#preserving-artifacts
  if [ -n "${GITHUB_ENV:-}" ]; then
    [ -e "${GITHUB_ENV}" ] && echo "TESTDIR=${TESTDIR}" >> "${GITHUB_ENV}"
  else
    rm -rf "${TESTDIR}"
  fi
}

@test "install from directory" {
  set -eu -o pipefail
  echo "# ddev add-on get ${DIR} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

# bats test_tags=release
@test "install from release" {
  set -eu -o pipefail
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${GITHUB_REPO}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

_curl_host() {
  local url="${1:-https://${PROJNAME}.ddev.site/}"
  if (( $# > 0 )); then
    shift
  fi

  curl -fsS --retry 10 --retry-delay 1 --retry-all-errors "$@" "$url"
}

_check_pass() {
  printf '# [✓] %s\n' "$*" >&3
}

_check_exposed_ports() {
  local vite_https_port="${1:-5173}"
  local vite_http_port="${2:-5174}"
  local playwright_https_port="${3:-9323}"
  local playwright_http_port="${4:-9324}"
  local vite_pid playwright_pid

  # Vite environment variables
  run ddev exec printenv DDEV_VITE_PORT
  assert_success
  assert_output "${vite_https_port}"

  run ddev exec printenv DDEV_VITE_HTTPS_PORT
  assert_success
  assert_output "${vite_https_port}"

  run ddev exec printenv DDEV_VITE_HTTP_PORT
  assert_success
  assert_output "${vite_http_port}"

  # Playwright environment variables
  run ddev exec printenv DDEV_PLAYWRIGHT_PORT
  assert_success
  assert_output "${playwright_https_port}"

  run ddev exec printenv DDEV_PLAYWRIGHT_HTTPS_PORT
  assert_success
  assert_output "${playwright_https_port}"

  run ddev exec printenv DDEV_PLAYWRIGHT_HTTP_PORT
  assert_success
  assert_output "${playwright_http_port}"

  # Start temporary servers
  run ddev exec "nohup php -S 0.0.0.0:${vite_https_port} -t /var/www/html/web >/tmp/test-vite.log 2>&1 </dev/null & echo \$!"
  assert_success
  vite_pid="$output"

  run ddev exec "nohup php -S 0.0.0.0:${playwright_https_port} -t /var/www/html/web >/tmp/test-playwright.log 2>&1 </dev/null & echo \$!"
  assert_success
  playwright_pid="$output"

  local port
  # HTTPS
  for port in "${vite_https_port}" "${playwright_https_port}"; do
    run _curl_host "https://${PROJNAME}.ddev.site:${port}/"
    assert_success
  done

  # HTTP
  for port in "${vite_http_port}" "${playwright_http_port}" ; do
    run _curl_host "http://${PROJNAME}.ddev.site:${port}/"
    assert_success
  done

  run ddev exec kill "$vite_pid" "$playwright_pid"
  assert_success

  _check_pass "Vite and Playwright port accessibility${*:+ with ports $*}"
}

_check_configurable_ports() {
  local backup=".ddev/.env.bak"

  if [[ -f .ddev/.env ]]; then
    cp -p .ddev/.env "$backup"
  else
    : > "$backup"
  fi

  cat >> .ddev/.env <<EOF

DDEV_VITE_HTTPS_PORT=3000
DDEV_VITE_HTTP_PORT=3001
DDEV_PLAYWRIGHT_HTTPS_PORT=8080
DDEV_PLAYWRIGHT_HTTP_PORT=8081
EOF

  run ddev restart -y
  assert_success

  _check_exposed_ports 3000 3001 8080 8081
  _check_describe_output 3000 8080

  if [[ -s "$backup" ]]; then
    mv "$backup" .ddev/.env
  else
    rm .ddev/.env "$backup"
  fi

  run ddev restart -y
  assert_success
}

_check_describe_output() {
  local vite_https_port="${1:-5173}"
  local playwright_https_port="${2:-9323}"

  run ddev describe
  assert_success

  assert_output --partial "Routed URLs:"
  assert_output --partial "web:${vite_https_port} -> https://${PROJNAME}.ddev.site:${vite_https_port} (Vite)"
  assert_output --partial "web:${playwright_https_port} -> https://${PROJNAME}.ddev.site:${playwright_https_port} (Playwright)"

  _check_pass "DDEV describe output for Vite and Playwright definitions${*:+ with ports $*}"
}

_check_ssi_module() {
  run ddev exec apache2ctl -M
  assert_success
  assert_output --partial "include_module"

  _check_pass "SSI module installed"
}

_check_ssi_cookie() {
  run _curl_host
  assert_success
  assert_output --partial "SSI_COOKIE_ABSENT"
  refute_output --partial "SSI_COOKIE_PRESENT"

  # use empty string to use default URL
  run _curl_host "" --cookie "critical-css=1"
  assert_success
  assert_output --partial "SSI_COOKIE_PRESENT"
  refute_output --partial "SSI_COOKIE_ABSENT"

  _check_pass "SSI cookie detection (critical-css)"
}

_check_ssi_include() {
  run _curl_host
  assert_success
  assert_output --partial "SSI_INCLUDE_SUCCESS"

  _check_pass "SSI partials (blitz)"
}

_check_apache_symlinks() {
  run _curl_host "https://${PROJNAME}.ddev.site/symlink.txt"
  assert_success
  assert_output "symlink target reached"

  _check_pass "Apache configured to support symlinks"
}

_check_apache_headers() {
  # These header properties need to be lowercase because of curl's output
  local expected_headers=(
    x-frame-options: SAMEORIGIN
  )
  run _curl_host "" --head
  assert_success

  for header in "${expected_headers[@]}"; do
    assert_output --partial "$header"
  done

  _check_pass "Apache produces expected headers."
}

_check_apache_override() {
  run _curl_host "" --head
  assert_success
  assert_output --partial "x-fixture-overwrride: applied"

  _check_pass ".htaccess can override apache rules"
}

_check_apache_directory_listing() {
  # Use normal curl, our _curl_host uses -f which will treat 403 as a failure
  run curl -sS -o /dev/null -w '%{http_code}' \
    "https://${PROJNAME}.ddev.site/no-index/"
  assert_success
  assert_output "403"

  _check_pass "Directory without an index returns 403"
}

_check_required_dependencies() {
  local dependencies=(
    jpegoptim
    optipng
    svgo
    gifsicle
    cwebp
  )
  local dependency

  for dependency in ${dependencies[@]}; do
    if [[ "${dependency}" == "cwebp" ]]; then
      run ddev exec "${dependency}" -version
    else
      run ddev exec "${dependency}" --version
    fi

    assert_success
  done

  _check_pass "Required dependencies installed (${dependencies[*]})"
}

_check_image_optimize_binaries() {
  local binaries=(
    /usr/bin/jpegoptim
    /usr/bin/optipng
    /usr/bin/svgo
    /usr/bin/gifsicle
    /usr/bin/cwebp
  )
  local binary

  for binary in ${binaries[@]}; do
    run ddev exec test -x "${binary}"
    assert_success
  done

  _check_pass "Binaries paths available for ImageOptimize"
}

_check_playwright_browsers() {
  run ddev pnpm install
  assert_success

  local expected_browsers=(chromium firefox)

  _check_playwright_browser_resolution "${expected_browsers[@]}"
  _check_playwright_browser_installation "${expected_browsers[@]}"
  _check_playwright_browser_cache_reuse "${expected_browsers[@]}"
  _check_playwright_browser_launch
  _check_playwright_ui
}

_check_playwright_browser_resolution() {
  local browsers=("$@")
  run ddev pnpm exec playwright test \
    --list \
    --pass-with-no-tests \
    --reporter=./.ddev/envsa/scripts/playwright-browser-resolver.mjs
  assert_success
  assert_output "${browsers[*]}"

  _check_pass "Playwright browser resolution from project configuration"
}

_check_playwright_browser_installation() {
  local browsers=("$@")
  local browser executable_path

  run ddev pnpm e2e:install
  assert_success

  for browser in "${browsers[@]}"; do
    run ddev exec node playwright-executables.mjs "${browser}"
    assert_success
    assert_output --partial "/mnt/ddev-global-cache/playwright/"

    executable_path="${output}"

    run ddev exec test -x "${executable_path}"
    assert_success
  done

  _check_pass "Playwright browser installation (${browsers[*]})"
}

_check_playwright_browser_cache_reuse() {
  local browsers=("$@")
  local executable_paths=()
  local original_stats=()
  local browser i

  # Capture the current state of each browser executable
  # Shouldn't matter if they are already installed, we just
  # need to make sure that they are.
  for browser in "${browsers[@]}"; do
    run ddev exec node playwright-executables.mjs "${browser}"
    assert_success

    executable_paths+=("${output}")

    run ddev exec stat -c "%i:%Y:%Z" "${output}"
    assert_success

    original_stats+=("${output}")
  done

  # Reinstall browsers using the existing cache
  run ddev pnpm e2e:install
  assert_success
  refute_output --partial "Downloading"

  # Verify that the existing executables have not been replaced or modified
  for i in "${!executable_paths[@]}"; do
    run ddev exec stat -c "%i:%Y:%Z" "${executable_paths[$i]}"
    assert_success
    assert_output "${original_stats[$i]}"
  done

  _check_pass "Playwright browser cache reuse (${browsers[*]})"
}

_check_playwright_browser_launch() {
  run ddev pnpm exec playwright test --reporter=line
  assert_success
  assert_output --partial "3 passed"

  _check_pass "Playwright configured browser execution"
}

_check_playwright_ui() {
  local port

  run ddev exec printenv DDEV_PLAYWRIGHT_PORT
  assert_success
  port="$output"

  run ddev exec "nohup pnpm run test:e2e:ui >/tmp/playwright-ui.log 2>&1 </dev/null &"
  assert_success

  run _curl_host "https://${PROJNAME}.ddev.site:${port}/" --location
  assert_success
  assert_output --partial "<title>Playwright Test</title>"

  _check_pass "Playwright UI accessible from host browser"
}

_check_pnpm_versioning() {
  # check that version matches the fixture
  run ddev pnpm --version
  assert_success
  assert_output "10.3.0"

  run ddev exec pnpm --version
  assert_success
  assert_output "10.3.0"

  # update package manager version programmatically
  run ddev pnpm pkg set 'packageManager=pnpm@10.4.1'
  assert_success

  # check that version has updated
  run ddev pnpm --version
  assert_success
  assert_output "10.4.1"

  run ddev exec pnpm --version
  assert_success
  assert_output "10.4.1"

  _check_pass "PNPM version is configurable from package.json"
}

_check_pnpm_shared_directory() {
  run ddev pnpm store path
  assert_success
  assert_output --regexp '^/mnt/ddev-global-cache/pnpm/'

  _check_pass "PNPM install dir is globally accessible"
}
