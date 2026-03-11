#!/usr/bin/env bash
#
# Copyright (c) Soundscape Community Contributers.
#
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
readonly REALM_DIR="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Infrastructure/Realm"
readonly HOOK_FILE="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Spatial Data/SecondaryRoadsContext.swift"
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

main() {
  ensure_file_exists "${CANDIDATE_DOC}"
  ensure_file_exists "${HOOK_FILE}"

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

  echo "Realm backend candidate is classified and consistent."
  echo "Backend-ready files: ${#BACKEND_READY_FILES[@]}"
  echo "Runtime-owned files: ${#RUNTIME_OWNED_FILES[@]}"
  echo "App-side hook declarations:"
  printf '  - %s\n' "${REQUIRED_HOOK_PATTERNS[@]}"
  echo "Candidate document: ${CANDIDATE_DOC}"
}

main "$@"
