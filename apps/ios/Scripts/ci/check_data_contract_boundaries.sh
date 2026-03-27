#!/usr/bin/env bash
#
# Copyright (c) Soundscape Community Contributers.
#
set -euo pipefail

readonly IOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly APP_CODE_DIR="${IOS_DIR}/GuideDogs/Code"
readonly UNIT_TESTS_DIR="${IOS_DIR}/UnitTests"
readonly REMOVED_APP_REGISTRY_FILE="${IOS_DIR}/GuideDogs/Code/Data/Contracts/Storage/DataContractRegistry.swift"
readonly ALLOWED_APP_FILES=(
  "${IOS_DIR}/GuideDogs/Code/Data/Infrastructure/Realm/DataContractRegistry+RealmDefaults.swift"
)
readonly FORBIDDEN_PRODUCTION_PATTERNS=(
  '\bDataContractRegistry\b'
  '\bCompositeSpatialDataContract\b'
  '\bGRDBSpatialReadContract\b'
  '\bRealmSpatialWriteContract\b'
  '\bRealmSpatialMaintenanceWriteContract\b'
)

fail() {
  echo "check_data_contract_boundaries.sh: $*" >&2
  exit 1
}

main() {
  [[ ! -f "${REMOVED_APP_REGISTRY_FILE}" ]] || fail "production app target still owns DataContractRegistry.swift"

  local pattern
  for pattern in "${FORBIDDEN_PRODUCTION_PATTERNS[@]}"; do
    local hits=()
    while IFS= read -r line; do
      [[ -z "${line}" ]] && continue

      local allowed=0
      local allowed_file
      for allowed_file in "${ALLOWED_APP_FILES[@]}"; do
        if [[ "${line%%:*}" == "${allowed_file}" ]]; then
          allowed=1
          break
        fi
      done

      if [[ "${allowed}" -eq 0 ]]; then
        hits+=("${line#${IOS_DIR}/}")
      fi
    done < <(rg -n --glob '*.swift' --pcre2 "${pattern}" "${APP_CODE_DIR}" || true)

    if [[ ${#hits[@]} -gt 0 ]]; then
      echo "Contract bridge symbol leaked back into production app code." >&2
      printf '  %s\n' "${hits[@]}" >&2
      exit 1
    fi
  done

  rg -n --glob '*.swift' --pcre2 '\b(DataContractRegistry|CompositeSpatialDataContract|GRDBSpatialReadContract|RealmSpatialWriteContract|RealmSpatialMaintenanceWriteContract)\b' "${UNIT_TESTS_DIR}" >/dev/null \
    || fail "expected contract-bridge support to live under UnitTests"

  echo "Data contract boundary is production-clean."
  echo "Bridge registry/adapters are confined to UnitTests support."
}

main "$@"
