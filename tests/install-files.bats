#!/usr/bin/env bats

# Checks the files that install.yaml copies into a project. Needs no DDEV.

setup() {
  DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
}

@test "every installed file has the #ddev-generated signature" {
  # Without this exact text, DDEV won't update the file on reinstall.
  files="$(awk '/^project_files:/ {found=1; next} /^[^ ]/ {found=0} found && /^ *- / {print $2}' "${DIR}/install.yaml")"
  [ -n "${files}" ]

  missing=""
  for file in ${files}; do
    grep -q '#ddev-generated' "${DIR}/${file}" || missing="${missing} ${file}"
  done
  echo "Missing #ddev-generated:${missing}"
  [ -z "${missing}" ]
}
