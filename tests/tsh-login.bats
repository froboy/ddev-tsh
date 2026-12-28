#!/usr/bin/env bats

# Tests the web tsh-login script against stub tsh and kubectl commands, so they
# need neither DDEV nor a Teleport proxy.

setup() {
  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-support

  SCRIPT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)/commands/web/tsh-login"

  export TELEPORT_USER=testuser
  export TELEPORT_PROXY=teleport.example.com:443
  export TELEPORT_CLUSTER=teleport.example.com
  export KUBE_CLUSTER_PRD=prd-example
  unset DDEV_TSH_SKIP_LOGIN

  export CLIENT_VERSION=18.8.1
  export PROXY_VERSION=18.11.10
  export KUBECTL_OUTPUT="Server Version: v1.31.0"

  mkdir "${BATS_TEST_TMPDIR}/bin"
  cat > "${BATS_TEST_TMPDIR}/bin/tsh" <<'STUB'
#!/usr/bin/env bash
if [ "$1" = "version" ]; then
  [ -n "${CLIENT_VERSION}" ] || exit 1
  echo "Teleport v${CLIENT_VERSION} git:v${CLIENT_VERSION}-0-g0000000 go1.26.10"
  if [ -n "${PROXY_VERSION}" ]; then
    echo "Proxy version: ${PROXY_VERSION}"
    echo "Proxy: teleport.example.com:443"
  fi
fi
STUB
  cat > "${BATS_TEST_TMPDIR}/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
echo "${KUBECTL_OUTPUT}"
STUB
  chmod +x "${BATS_TEST_TMPDIR}/bin/tsh" "${BATS_TEST_TMPDIR}/bin/kubectl"
  export PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

@test "tsh-login succeeds without a warning when the major versions match" {
  run bash "${SCRIPT}"
  assert_success
  assert_output --partial "Successfully logged in"
  refute_output --partial "WARNING"
}

@test "tsh-login warns when the major versions differ" {
  export PROXY_VERSION=19.1.0
  run bash "${SCRIPT}"
  assert_success
  assert_output --partial "WARNING: The tsh client is v18, but the Teleport proxy is v19."
  assert_output --partial "Successfully logged in"
}

@test "tsh-login still works when the versions can't be read" {
  export PROXY_VERSION=
  run bash "${SCRIPT}"
  assert_success
  refute_output --partial "WARNING"

  export CLIENT_VERSION=
  run bash "${SCRIPT}"
  assert_success
  refute_output --partial "WARNING"
}

@test "tsh-login reports a failed cluster check" {
  export KUBECTL_OUTPUT="Client Version: v1.31.0"
  run bash "${SCRIPT}"
  assert_failure
  assert_output --partial "Failed to log in to Teleport or Kubernetes cluster (prd-example)."
}
