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
  if [[ "${DDEV_VERSION:-}" == tag:v1.24.10 && "${BATS_TEST_DESCRIPTION}" != "install from "* ]]; then
    # The old image's Corepack cannot launch pnpm 12. Keep Apache fixtures
    # on its bundled default until the project-pinned pnpm feature lands.
    mkdir -p .ddev/web-build
    echo 'ENV COREPACK_DEFAULT_TO_LATEST=0' > .ddev/web-build/Dockerfile.apache-fixture
  fi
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

exercise_generated_site() {
  ddev add-on get "$DIR"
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
  exercise_generated_site
}

@test "generated Apache site serves backend-craft/web" {
  start_project backend-craft/web
  exercise_generated_site
}

@test "shared Apache policy frames successful and missing resources and accepts a project override" {
  start_project web
  ddev add-on get "$DIR"
  echo ok > web/check.txt
  ddev restart -y
  check_frame_headers SAMEORIGIN
  printf '%s\n' 'Header always set X-Frame-Options "DENY"' > .ddev/apache/zz-project-framing.conf
  ddev restart -y
  check_frame_headers DENY
}

check_frame_headers() {
  for resource in check.txt absent.txt; do
    run curl --resolve "${PROJNAME}.ddev.site:443:127.0.0.1" -ksS -D - -o /dev/null "https://${PROJNAME}.ddev.site/${resource}"
    assert_success
    if [[ "$resource" == check.txt ]]; then
      assert_line --regexp '^HTTP/[^ ]+ 200'
    else
      assert_line --regexp '^HTTP/[^ ]+ 404'
    fi
    actual=$(printf '%s\n' "$output" | tr -d '\r' | awk 'tolower($1) == "x-frame-options:" {print $2}')
    assert_equal "$actual" "$1"
  done
}

@test "generated Apache site accepts one Cookie field up to the configured boundary" {
  start_project web
  ddev add-on get "$DIR"
  echo ok > web/check.txt
  ddev restart -y
  check_cookie_limit 16380
  # DDEV preserves a project-owned virtual host file across restart.
  sed -e '/#ddev-generated/d' -e 's/LimitRequestFieldSize 16380/LimitRequestFieldSize 8192/g' \
    .ddev/apache/apache-site.conf > site.tmp
  mv site.tmp .ddev/apache/apache-site.conf
  ddev restart -y
  check_cookie_limit 8192
}

check_cookie_limit() {
  # Apache counts the seven bytes of "Cookie:" and the field value.
  for delta in -1 1; do
    field=$(printf '%*s' "$(($1 + delta - 7))" '' | tr ' ' a)
    run ddev exec curl -ksS --http1.1 -o /dev/null -w '%{http_code}' -H "Cookie: $field" https://localhost/check.txt
    assert_success
    if [[ "$delta" == -1 ]]; then
      assert_output 200
    else
      assert_output 400
    fi
  done
}

@test "shared Apache redirects HTTP and preserves routed HTTPS" {
  start_project web
  ddev add-on get "$DIR"
  mkdir -p web/assets
  echo ok > web/assets/index.html
  echo '<?php echo $_SERVER["HTTPS"] ?? "off";' > web/scheme.php
  ddev restart -y
  host="${PROJNAME}.ddev.site"
  run curl -sS --resolve "$host:80:127.0.0.1" -o /dev/null -w '%{http_code} %{redirect_url}' "http://$host/scheme.php?a=1&b=2"
  assert_success
  assert_output "301 https://$host/scheme.php?a=1&b=2"
  run curl -sS --resolve "$host:80:127.0.0.1" -o /dev/null -w '%{http_code}' "http://$host/phpstatus"
  assert_success
  assert_output 301
  run curl -ksSf --resolve "$host:443:127.0.0.1" "https://$host/scheme.php?a=1&b=2"
  assert_success
  assert_output on
  run curl -ksS --resolve "$host:443:127.0.0.1" -o /dev/null -w '%{redirect_url}' "https://$host/assets"
  assert_success
  assert_output "https://$host/assets/"
  run ddev exec curl -sS -o /dev/null -w '%{http_code}' http://127.0.0.1/scheme.php
  assert_success
  assert_output 301

  run ddev exec curl -sS -o /dev/null -w '%{http_code}' -H 'X-Forwarded-Proto: https' http://127.0.0.1/scheme.php
  assert_success
  assert_output 301

  # The optional peer uses an exact address. Opt in to a local test proxy.
  printf '%s\n' 'web_environment:' '  - ENVSA_APACHE_TRUSTED_PROXY=127.0.0.1' > .ddev/config.proxy.yaml
  ddev restart -y
  run ddev exec curl -fsS -H 'X-Forwarded-Proto: https' http://127.0.0.1/scheme.php
  assert_success
  assert_output on
}

@test "Craft HTML and direct Blitz hits expand request-time SSI" {
  start_project web
  ddev add-on get "$DIR"
  cp -R "${DIR}/tests/fixtures/blitz/config" "${DIR}/tests/fixtures/blitz/templates" .
  cp "${DIR}/tests/fixtures/blitz/web/.htaccess" web/
  bash "${DIR}/tests/fixtures/blitz/install.sh"
  ddev restart -y
  host="${PROJNAME}.ddev.site"
  request=(curl -ksSf --resolve "$host:443:127.0.0.1")
  run "${request[@]}" "https://$host/page"
  assert_success
  assert_output --partial craft-secure
  assert_output --partial 'fragment alpha &amp; beta'
  assert_output --partial critical-inline
  cache="web/cache/blitz/$host/page/index.html"
  ddev exec grep -q '<!--#include virtual=' "$cache"
  # Only the direct file contains this marker, so PHP cannot satisfy this check.
  echo 'direct-cache-hit' | ddev exec tee -a "$cache" >/dev/null
  for cookie in loaded empty; do
    run "${request[@]}" -b "critical=$cookie" "https://$host/page"
    assert_success
    assert_output --partial direct-cache-hit
    assert_output --partial 'fragment alpha &amp; beta'
    if [[ "$cookie" == loaded ]]; then
      assert_output --partial critical-loaded
      refute_output --partial critical-inline
    else
      assert_output --partial critical-inline
      refute_output --partial critical-loaded
    fi
  done
  run "${request[@]}" "https://$host/control"
  assert_success
  assert_output --partial '<!--#echo var="DOCUMENT_URI" -->'
}

@test "upgrade preserves legacy Apache until retry and respects project file ownership" {
  start_project web
  legacy="${DIR}/tests/fixtures/legacy-apache"
  # The released add-on installs its unmarked blank file on a generated site.
  ddev add-on get "$legacy"
  ddev restart -y
  run ddev add-on get "$DIR"
  assert_failure
  assert_output --partial 'Remove .ddev/apache/apache-site.conf'
  cmp "$legacy/apache/apache-site.conf" .ddev/apache/apache-site.conf
  cmp "$legacy/apache/apache-envsa.conf" .ddev/apache/apache-envsa.conf
  rm .ddev/apache/apache-site.conf
  ddev add-on get "$DIR"
  echo ok > web/check.txt
  ddev restart -y
  check_frame_headers SAMEORIGIN
  grep -q '<VirtualHost' .ddev/apache/apache-site.conf
  sed '/#ddev-generated/d' .ddev/apache/apache-site.conf > site.saved
  cp site.saved .ddev/apache/apache-site.conf
  echo '# managed edit' >> .ddev/apache/apache-envsa.conf
  ddev add-on get "$DIR"
  cmp site.saved .ddev/apache/apache-site.conf
  cmp "$DIR/apache/apache-envsa.conf" .ddev/apache/apache-envsa.conf
  sed '/#ddev-generated/d' .ddev/apache/apache-envsa.conf > supplement.saved
  cp supplement.saved .ddev/apache/apache-envsa.conf
  run ddev add-on get "$DIR"
  assert_success
  assert_output --partial 'apache/apache-envsa.conf'
  cmp supplement.saved .ddev/apache/apache-envsa.conf
  ddev restart -y
  cmp site.saved .ddev/apache/apache-site.conf
  check_frame_headers SAMEORIGIN
}
