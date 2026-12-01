setup() {
  set -eu -o pipefail

  export GITHUB_REPO=envsa/ddev-config

  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH:-}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME="envsa-test-${BASHPID:-$$}-${BATS_TEST_NUMBER}"
  mkdir -p "${HOME}/tmp"
  export TESTDIR="$(mktemp -d "${HOME}/tmp/${PROJNAME}.XXXXXX")"
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  cd "${TESTDIR}"
}

start_project() {
  docroot=$1
  mkdir -p "${docroot}"
  run ddev config --project-name="${PROJNAME}" --project-tld=ddev.site --webserver-type=apache-fpm --docroot="${docroot}"
  assert_success
  run ddev start -y
  assert_success
}

health_checks() {
  # Check that port 3000 is exposed for vite [✅]
  ddev describe -j | jq '.raw.services.web.exposed_ports' | grep 3000
  # Check that there is an environmnet variable set for VITE_PORT [✅]
  ddev exec env | grep "DDEV_VITE_PORT"
  # check that apache has include module enabled [✅]
  ddev exec apachectl -M | grep "include_module"
  # test all image optimize commands [✅]
  ddev exec /usr/bin/jpegoptim --version
  ddev exec /usr/bin/optipng --version
  ddev exec /usr/bin/svgo --version
  ddev exec /usr/bin/gifsicle --version
  ddev exec /usr/bin/cwebp -version
}

teardown() {
  set -eu -o pipefail
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1
  # Persist TESTDIR if running inside GitHub Actions. Useful for uploading test result artifacts
  # See example at https://github.com/ddev/github-action-add-on-test#preserving-artifacts
  if [ -n "${GITHUB_ENV:-}" ]; then
    [ -e "${GITHUB_ENV:-}" ] && echo "TESTDIR=${HOME}/tmp/${PROJNAME}" >> "${GITHUB_ENV}"
  else
    [ "${TESTDIR}" != "" ] && rm -rf "${TESTDIR}"
  fi
}

@test "install from directory" {
  set -eu -o pipefail
  start_project .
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
  start_project .
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  ddev add-on get "$GITHUB_REPO"
  assert_success
  ddev restart -y
  assert_success
  health_checks
}

check_generated_site() {
  ddev describe -j | jq -e '.raw.status == "running" and .raw.services.web.status == "running"'
  run ddev exec apachectl -S
  assert_success
  for port in 80 443; do
    printf '%s\n' "$output" | grep -E "^\*:${port}[[:space:]].*apache-site\.conf:"
  done
  refute_output --partial "apache-envsa.conf:"
  run ddev exec apachectl -t -D DUMP_INCLUDES
  assert_success
  assert_output --partial "apache-envsa.conf"
  run curl --resolve "${PROJNAME}.ddev.site:443:127.0.0.1" --fail --silent --show-error --insecure "https://${PROJNAME}.ddev.site/fixture.txt"
  assert_success
  assert_output "${docroot} static"
  run curl --resolve "${PROJNAME}.ddev.site:443:127.0.0.1" --fail --silent --show-error --insecure "https://${PROJNAME}.ddev.site/project-route"
  assert_success
  assert_output "${docroot} routed"
}

exercise_candidate() {
  cp "${DIR}/tests/fixtures/apache/apache-envsa.conf" .ddev/apache/apache-envsa.conf
  echo "${docroot} static" > "${docroot}/fixture.txt"
  echo "${docroot} routed" > "${docroot}/route.txt"
  printf '%s\n' 'RewriteEngine On' 'RewriteRule ^project-route$ route.txt [END]' > "${docroot}/.htaccess"
  ddev restart -y
  check_generated_site
  ddev restart -y
  check_generated_site
}

@test "generated Apache site serves web" {
  start_project web
  exercise_candidate
}

@test "generated Apache site serves backend-craft/web" {
  start_project backend-craft/web
  exercise_candidate
}
