#!/usr/bin/env bash
#
# Copyright (c) Soundscape Community Contributers.
#
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
readonly REALM_DIR="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Infrastructure/Realm"
readonly HOOK_FILE="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Spatial Data/RealmBackendHooks.swift"
readonly SECONDARY_ROADS_FILE="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Spatial Data/SecondaryRoadsContext.swift"
readonly DEFAULTS_FILE="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Spatial Data/SpatialDataDefaults.swift"
readonly CANDIDATE_DOC="${REPO_ROOT}/docs/plans/artifacts/2026-03-11-realm-backend-candidate.md"

readonly -a BACKEND_READY_FILES=(
  "Address.swift"
  "GDASpatialDataResultEntity.swift"
  "Intersection.swift"
  "IntersectionRoadId.swift"
  "OsmTag.swift"
  "RealmHelper.swift"
  "RealmMigrationTools.swift"
  "RealmReferenceEntity.swift"
  "RealmRoute.swift"
  "RealmRouteWaypoint.swift"
  "RealmSpatialReadContract.swift"
  "RealmSpatialWriteContract.swift"
  "RealmString.swift"
  "Route+Realm.swift"
  "RouteRealmError.swift"
  "SpatialDataCache.swift"
  "TileData.swift"
)

readonly -a RUNTIME_OWNED_FILES=(
  "DataContractRegistry+RealmDefaults.swift"
  "Samplable.swift"
  "SpatialDataContext.swift"
)

readonly -a REQUIRED_HOOK_PATTERNS=(
  "enum SpatialDataMigration"
  "enum RouteRuntime"
  "enum ReferenceEntityRuntime"
)

readonly -a REQUIRED_SUPPORT_FILE_PATTERNS=(
  "${SECONDARY_ROADS_FILE}:enum SecondaryRoadsContext"
  "${DEFAULTS_FILE}:enum SpatialDataDefaults"
)

readonly -a ISOLATED_HOOK_USAGES=(
  "RealmMigrationTools.swift:SpatialDataMigration"
  "Route+Realm.swift:RouteRuntime"
  "RealmReferenceEntity.swift:ReferenceEntityRuntime"
)

readonly -a FORBIDDEN_BACKEND_PATTERNS=(
  "SpatialDataContext."
  "SpatialSearchBootstrap"
  "ReverseGeocoderLookup"
  "SpatialPreviewSamples"
  "SpatialPreviewEnvironment"
  "SpatialDataContextRuntime"
  "DataRuntimeProviderRegistry"
  "UIRuntimeProviderRegistry"
  "AppContext"
)

fail() {
  echo "check_realm_backend_candidate.sh: $*" >&2
  exit 1
}

ensure_file_exists() {
  local path="$1"
  [[ -f "${path}" ]] || fail "missing required file: ${path}"
}

ensure_pattern_exists() {
  local path="$1"
  local pattern="$2"
  rg -n --fixed-strings "${pattern}" "${path}" >/dev/null || fail "missing required pattern '${pattern}' in ${path}"
}

ensure_pattern_absent_in_paths() {
  local pattern="$1"
  shift
  if rg -n --fixed-strings "${pattern}" "$@" >/dev/null; then
    fail "forbidden pattern '${pattern}' found in backend candidate files"
  fi
}

ensure_isolated_hook_usage() {
  local expected_file="$1"
  local hook_symbol="$2"
  local found_expected=0
  local candidate_file

  for candidate_file in "${BACKEND_READY_FILES[@]}"; do
    local candidate_path="${REALM_DIR}/${candidate_file}"
    if rg -n --fixed-strings "${hook_symbol}" "${candidate_path}" >/dev/null; then
      if [[ "${candidate_file}" != "${expected_file}" ]]; then
        fail "hook symbol '${hook_symbol}' must only appear in ${expected_file}, found in ${candidate_file}"
      fi
      found_expected=1
    fi
  done

  [[ "${found_expected}" -eq 1 ]] || fail "hook symbol '${hook_symbol}' was not found in ${expected_file}"
}

main() {
  ensure_file_exists "${CANDIDATE_DOC}"
  ensure_file_exists "${HOOK_FILE}"
  ensure_file_exists "${SECONDARY_ROADS_FILE}"
  ensure_file_exists "${DEFAULTS_FILE}"

  local actual_files=()
  while IFS= read -r line; do
    actual_files+=("${line}")
  done < <(find "${REALM_DIR}" -maxdepth 1 -type f -name '*.swift' -print | xargs -n1 basename | LC_ALL=C sort)

  local accounted_files=()
  while IFS= read -r line; do
    accounted_files+=("${line}")
  done < <(printf '%s\n' "${BACKEND_READY_FILES[@]}" "${RUNTIME_OWNED_FILES[@]}" | LC_ALL=C sort)

  local duplicate_files
  duplicate_files="$(printf '%s\n' "${accounted_files[@]}" | uniq -d || true)"
  [[ -z "${duplicate_files}" ]] || fail "candidate/runtime file lists overlap:\n${duplicate_files}"

  local actual_joined accounted_joined
  actual_joined="$(printf '%s\n' "${actual_files[@]}")"
  accounted_joined="$(printf '%s\n' "${accounted_files[@]}")"

  if [[ "${actual_joined}" != "${accounted_joined}" ]]; then
    echo "Unexpected Realm file classification drift." >&2
    echo "Classified files:" >&2
    printf '%s\n' "${accounted_files[@]}" >&2
    echo "Actual files:" >&2
    printf '%s\n' "${actual_files[@]}" >&2
    exit 1
  fi

  [[ "${#BACKEND_READY_FILES[@]}" -eq 17 ]] || fail "expected 17 backend-ready files, found ${#BACKEND_READY_FILES[@]}"
  [[ "${#RUNTIME_OWNED_FILES[@]}" -eq 3 ]] || fail "expected 3 runtime-owned files, found ${#RUNTIME_OWNED_FILES[@]}"

  local pattern
  for pattern in "${REQUIRED_HOOK_PATTERNS[@]}"; do
    ensure_pattern_exists "${HOOK_FILE}" "${pattern}"
  done

  local support_entry support_path support_pattern
  for support_entry in "${REQUIRED_SUPPORT_FILE_PATTERNS[@]}"; do
    support_path="${support_entry%%:*}"
    support_pattern="${support_entry#*:}"
    ensure_pattern_exists "${support_path}" "${support_pattern}"
  done

  local candidate_paths=()
  local candidate_file
  for candidate_file in "${BACKEND_READY_FILES[@]}"; do
    candidate_paths+=("${REALM_DIR}/${candidate_file}")
  done

  local isolated_hook_usage expected_file hook_symbol
  for isolated_hook_usage in "${ISOLATED_HOOK_USAGES[@]}"; do
    expected_file="${isolated_hook_usage%%:*}"
    hook_symbol="${isolated_hook_usage#*:}"
    ensure_isolated_hook_usage "${expected_file}" "${hook_symbol}"
  done

  for pattern in "${FORBIDDEN_BACKEND_PATTERNS[@]}"; do
    ensure_pattern_absent_in_paths "${pattern}" "${candidate_paths[@]}"
  done

  echo "Realm backend candidate is classified and consistent."
  echo "Backend-ready files: ${#BACKEND_READY_FILES[@]}"
  echo "Runtime-owned files: ${#RUNTIME_OWNED_FILES[@]}"
  echo "Support surface:"
  printf '  - %s\n' "${REQUIRED_HOOK_PATTERNS[@]}"
  printf '  - %s\n' "enum SecondaryRoadsContext"
  printf '  - %s\n' "enum SpatialDataDefaults"
  echo "Isolated hook usage:"
  printf '  - %s\n' "${ISOLATED_HOOK_USAGES[@]}"
  echo "Candidate document: ${CANDIDATE_DOC}"
}

main "$@"
