#!/usr/bin/env bats

# Bats is a testing framework for Bash
# Documentation https://bats-core.readthedocs.io/en/stable/
# Bats libraries documentation https://github.com/ztombol/bats-docs

# For local tests, install bats-core, bats-assert, bats-file, bats-support
# And run this in the add-on root directory:
#   bats ./tests
# To exclude release tests:
#   bats ./tests --filter-tags '!release'
# For debugging:
#   bats ./tests --show-output-of-passing-tests --verbose-run --print-output-on-failure

setup() {
  set -eu -o pipefail

  # Override this variable for your add-on:
  export GITHUB_REPO=froboy/ddev-tsh

  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME="test-$(basename "${GITHUB_REPO}")"
  mkdir -p ~/tmp
  export TESTDIR=$(mktemp -d ~/tmp/${PROJNAME}.XXXXXX)
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true
  cd "${TESTDIR}"
  run ddev config --project-name="${PROJNAME}" --project-tld=ddev.site

  # Set environment variables for Bats
  # Set the user on the project, so the developer's global value is untouched.
  run ddev config --web-environment-add="TELEPORT_USER=testuser"
  assert_success
  run ddev dotenv set .ddev/.env.web --customer-name=test-customer
  run ddev dotenv set .ddev/.env.web --teleport-base=teleport.example.com
  run ddev dotenv set .ddev/.env.web --kube-cluster-base=test-kube-cluster

  run ddev add-on get MurzNN/ddev-kubernetes
  assert_success
  run ddev start -y
  assert_success
}

# The add-on needs TELEPORT_BASE to install without prompting, but the example
# proxy does not exist, so clear it before building the image.
clear_teleport_base() {
  run ddev dotenv set .ddev/.env.web --teleport-base=
  assert_success
}

health_checks() {
  run ddev exec tsh version
  assert_success
  assert_output --partial "Teleport v"
}

teardown() {
  set -eu -o pipefail
  ddev delete -Oy ${PROJNAME} >/dev/null 2>&1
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
  echo "# ddev add-on get ${DIR} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${DIR}"
  assert_success
  clear_teleport_base
  run ddev restart -y
  assert_success
  health_checks
}

@test "tsh does not add keys to the SSH agent unless configured to" {
  set -eu -o pipefail
  # A value in the host shell would replace the default.
  unset TELEPORT_ADD_KEYS_TO_AGENT
  run ddev add-on get "${DIR}"
  assert_success
  clear_teleport_base
  run ddev restart -y
  assert_success
  run ddev exec printenv TELEPORT_ADD_KEYS_TO_AGENT
  assert_success
  assert_output "no"

  run ddev dotenv set .ddev/.env.web --teleport-add-keys-to-agent=auto
  assert_success
  run ddev restart -y
  assert_success
  run ddev exec printenv TELEPORT_ADD_KEYS_TO_AGENT
  assert_success
  assert_output "auto"
}

@test "build fails if the proxy is unreachable, unless a version is set" {
  set -eu -o pipefail
  unset TELEPORT_VERSION
  run ddev add-on get "${DIR}"
  assert_success
  run ddev dotenv set .ddev/.env.web --teleport-base=teleport.invalid
  assert_success
  run ddev restart -y
  assert_failure
  assert_output --partial "Could not read the Teleport version from teleport.invalid:443"

  # Use an older release, so this can't pass by installing the latest one.
  run ddev dotenv set .ddev/.env.web --teleport-version=18.8.1
  assert_success
  run ddev restart -y
  assert_success
  run ddev exec tsh version --client
  assert_success
  assert_output --partial "Teleport v18.8.1"
}

# bats test_tags=release
@test "install from release" {
  set -eu -o pipefail
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${GITHUB_REPO}"
  assert_success
  clear_teleport_base
  run ddev restart -y
  assert_success
  health_checks
}
