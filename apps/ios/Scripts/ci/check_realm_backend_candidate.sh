#!/usr/bin/env bash
#
# Copyright (c) Soundscape Community Contributers.
#
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
readonly REALM_DIR="${REPO_ROOT}/apps/ios/GuideDogs/Code/Data/Infrastructure/Realm"
readonly HOOK_FILE="${REALM_DIR}/RealmBackendHooks.swift"
readonly HOOK_FILE_NAME="$(basename "${HOOK_FILE}")"
readonly CANDIDATE_DOC="${REPO_ROOT}/docs/plans/artifacts/2026-03-11-realm-backend-candidate.md"
readonly PROJECT_FILE="${REPO_ROOT}/apps/ios/GuideDogs.xcodeproj/project.pbxproj"
readonly APP_CODE_DIR="${REPO_ROOT}/apps/ios/GuideDogs/Code"

readonly SOUNDSCAPE_TARGET_BLOCK='D3D7CFC71B3D96460020B5E9 /* Soundscape */ = {'
readonly SOUNDSCAPE_FRAMEWORKS_BLOCK='D3D7CFC51B3D96460020B5E9 /* Frameworks */ = {'
readonly SOUNDSCAPE_SOURCES_BLOCK='D3D7CFC41B3D96460020B5E9 /* Sources */ = {'

readonly -a BACKEND_READY_FILES=(
  "Address.swift"
  "GDASpatialDataResultEntity.swift"
  "GRDBEstimatedAddressService.swift"
  "GRDBPointOfInterestStorageService.swift"
  "GRDBReferenceStorageService.swift"
  "GRDBRouteStorageService.swift"
  "GRDBSpatialCacheMaintenanceService.swift"
  "GRDBSpatialGraphReadService.swift"
  "GRDBUserDataStore+Realm.swift"
  "Intersection.swift"
  "IntersectionRoadId.swift"
  "OsmTag.swift"
  "PointOfInterestMaterializer.swift"
  "RealmBackend.swift"
  "RealmBackendHooks.swift"
  "RealmHelper.swift"
  "RealmMigrationTools.swift"
  "RealmReferenceEntity.swift"
  "RealmRoute.swift"
  "RealmRouteWaypoint.swift"
  "RealmString.swift"
  "Route+Realm.swift"
  "SpatialDataDefaults.swift"
)

readonly -a RUNTIME_OWNED_FILES=(
  "DataContractRegistry+RealmDefaults.swift"
  "Samplable.swift"
  "SpatialDataContext.swift"
)

readonly -a PACKAGE_SUPPORT_FILES=(
  "Array+Extensions.swift"
  "MKCoordinateRegion+Extensions.swift"
  "RealmPOISupport.swift"
  "SortStyle.swift"
  "SpatialDataEntityDebugRuntime.swift"
)

readonly -a REQUIRED_HOOK_PATTERNS=(
  "enum RouteRuntime"
  "enum ReferenceEntityRuntime"
)

readonly -a ISOLATED_HOOK_USAGES=(
  "RealmBackend.swift:RouteRuntime"
  "GRDBRouteStorageService.swift:RouteRuntime"
  "Route+Realm.swift:RouteRuntime"
  "RealmBackend.swift:ReferenceEntityRuntime"
  "GRDBReferenceStorageService.swift:ReferenceEntityRuntime"
  "RealmReferenceEntity.swift:ReferenceEntityRuntime"
)

readonly -a FORBIDDEN_BACKEND_PATTERNS=(
  "SpatialDataContext."
  "SpatialSearchBootstrap"
  "ReverseGeocoderLookup"
  "SpatialPreviewSamples"
  "SpatialPreviewEnvironment"
  "RoadAdjacentDataStoreAdapter"
  "SpatialDataDestinationEntityStore"
  "LocationDetailStoreAdapter"
  "SpatialDataContextRuntime"
  "DataRuntimeProviderRegistry"
  "UIRuntimeProviderRegistry"
  "AppContext"
)

readonly -a APPROVED_REALM_FALLBACK_FILES=(
  "App/Framework Extensions/Geo Extensions/MKCoordinateRegion+Extensions.swift"
  "Data/Models/Extensions/OSM Entity/GDASpatialDataResultEntity+Distance.swift"
)

readonly -a APPROVED_SOUNDSCAPE_IOS_REALM_IMPORT_FILES=(
  "Data/Infrastructure/Realm/DataContractRegistry+RealmDefaults.swift"
  "Data/Models/Extensions/OSM Entity/GDASpatialDataResultEntity+Distance.swift"
)

fail() {
  echo "check_realm_backend_candidate.sh: $*" >&2
  exit 1
}

extract_project_block() {
  local marker="$1"
  awk -v marker="${marker}" '
    index($0, marker) { in_block = 1 }
    in_block { print }
    in_block && $0 ~ /^\t\t};$/ { exit }
  ' "${PROJECT_FILE}"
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

ensure_project_block_contains() {
  local marker="$1"
  local pattern="$2"
  local description="$3"
  extract_project_block "${marker}" | rg -n --fixed-strings "${pattern}" >/dev/null \
    || fail "project drift: missing ${description}"
}

ensure_project_block_absent() {
  local marker="$1"
  local pattern="$2"
  local description="$3"
  if extract_project_block "${marker}" | rg -n --fixed-strings "${pattern}" >/dev/null; then
    fail "project drift: unexpected ${description}"
  fi
}

ensure_allowed_hook_usage() {
  local hook_symbol="$1"
  shift
  local allowed_files=("$@")
  local found_allowed=0
  local candidate_file

  for candidate_file in "${BACKEND_READY_FILES[@]}"; do
    if [[ "${candidate_file}" == "${HOOK_FILE_NAME}" ]]; then
      continue
    fi

    local candidate_path="${REALM_DIR}/${candidate_file}"
    if rg -n --fixed-strings "${hook_symbol}" "${candidate_path}" >/dev/null; then
      local is_allowed=0
      local allowed_file
      for allowed_file in "${allowed_files[@]}"; do
        if [[ "${candidate_file}" == "${allowed_file}" ]]; then
          is_allowed=1
          break
        fi
      done

      if [[ "${is_allowed}" -ne 1 ]]; then
        fail "hook symbol '${hook_symbol}' found in disallowed backend file ${candidate_file}"
      fi
      found_allowed=1
    fi
  done

  [[ "${found_allowed}" -eq 1 ]] || fail "hook symbol '${hook_symbol}' was not found in allowed backend files"
}

main() {
  ensure_file_exists "${CANDIDATE_DOC}"
  ensure_file_exists "${HOOK_FILE}"
  ensure_file_exists "${PROJECT_FILE}"

  local actual_files=()
  while IFS= read -r line; do
    actual_files+=("${line}")
  done < <(find "${REALM_DIR}" -maxdepth 1 -type f -name '*.swift' -print | xargs -n1 basename | LC_ALL=C sort)

  local accounted_files=()
  while IFS= read -r line; do
    accounted_files+=("${line}")
  done < <(printf '%s\n' "${BACKEND_READY_FILES[@]}" "${RUNTIME_OWNED_FILES[@]}" "${PACKAGE_SUPPORT_FILES[@]}" | LC_ALL=C sort)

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

  [[ "${#BACKEND_READY_FILES[@]}" -eq 23 ]] || fail "expected 23 backend-ready files, found ${#BACKEND_READY_FILES[@]}"
  [[ "${#RUNTIME_OWNED_FILES[@]}" -eq 3 ]] || fail "expected 3 runtime-owned files, found ${#RUNTIME_OWNED_FILES[@]}"
  [[ "${#PACKAGE_SUPPORT_FILES[@]}" -eq 5 ]] || fail "expected 5 package-support files, found ${#PACKAGE_SUPPORT_FILES[@]}"

  local pattern
  for pattern in "${REQUIRED_HOOK_PATTERNS[@]}"; do
    ensure_pattern_exists "${HOOK_FILE}" "${pattern}"
  done

  ensure_pattern_exists "${PROJECT_FILE}" 'XCLocalSwiftPackageReference "."'
  ensure_pattern_exists "${PROJECT_FILE}" 'productName = SoundscapeIOSData;'
  ensure_pattern_exists "${PROJECT_FILE}" 'productName = SoundscapeIOSRealm;'

  ensure_project_block_contains "${SOUNDSCAPE_TARGET_BLOCK}" 'SoundscapeIOSData' 'Soundscape target package dependency on SoundscapeIOSData'
  ensure_project_block_contains "${SOUNDSCAPE_TARGET_BLOCK}" 'SoundscapeIOSRealm' 'Soundscape target package dependency on SoundscapeIOSRealm'
  ensure_project_block_contains "${SOUNDSCAPE_FRAMEWORKS_BLOCK}" 'SoundscapeIOSData in Frameworks' 'Soundscape frameworks link to SoundscapeIOSData'
  ensure_project_block_contains "${SOUNDSCAPE_FRAMEWORKS_BLOCK}" 'SoundscapeIOSRealm in Frameworks' 'Soundscape frameworks link to SoundscapeIOSRealm'

  local candidate_paths=()
  local candidate_file
  for candidate_file in "${BACKEND_READY_FILES[@]}"; do
    candidate_paths+=("${REALM_DIR}/${candidate_file}")
  done

  local package_owned_file
  for package_owned_file in "${BACKEND_READY_FILES[@]}" "${PACKAGE_SUPPORT_FILES[@]}"; do
    case "${package_owned_file}" in
      "Array+Extensions.swift"|"MKCoordinateRegion+Extensions.swift")
        continue
        ;;
    esac
    ensure_project_block_absent "${SOUNDSCAPE_SOURCES_BLOCK}" "${package_owned_file} in Sources" "direct Soundscape target source ownership of ${package_owned_file}"
  done

  local isolated_hook_usage expected_file hook_symbol
  for isolated_hook_usage in "${ISOLATED_HOOK_USAGES[@]}"; do
    expected_file="${isolated_hook_usage%%:*}"
    hook_symbol="${isolated_hook_usage#*:}"
    local allowed_files=()
    while IFS= read -r candidate; do
      allowed_files+=("${candidate}")
    done < <(printf '%s\n' "${ISOLATED_HOOK_USAGES[@]}" | awk -F: -v symbol="${hook_symbol}" '$2 == symbol { print $1 }')
    ensure_allowed_hook_usage "${hook_symbol}" "${allowed_files[@]}"
  done

  for pattern in "${FORBIDDEN_BACKEND_PATTERNS[@]}"; do
    ensure_pattern_absent_in_paths "${pattern}" "${candidate_paths[@]}"
  done

  local actual_fallback_files=()
  while IFS= read -r line; do
    actual_fallback_files+=("${line}")
  done < <(rg -l --fixed-strings '#if !canImport(SoundscapeIOSRealm)' "${APP_CODE_DIR}" \
    | sed "s#${APP_CODE_DIR}/##" \
    | LC_ALL=C sort)

  local approved_fallback_files=()
  while IFS= read -r line; do
    approved_fallback_files+=("${line}")
  done < <(printf '%s\n' "${APPROVED_REALM_FALLBACK_FILES[@]}" | LC_ALL=C sort)

  local actual_fallback_joined approved_fallback_joined
  actual_fallback_joined="$(printf '%s\n' "${actual_fallback_files[@]}")"
  approved_fallback_joined="$(printf '%s\n' "${approved_fallback_files[@]}")"

  if [[ "${actual_fallback_joined}" != "${approved_fallback_joined}" ]]; then
    echo "Unexpected SoundscapeIOSRealm fallback compatibility drift." >&2
    echo "Approved fallback files:" >&2
    printf '%s\n' "${approved_fallback_files[@]}" >&2
    echo "Actual fallback files:" >&2
    printf '%s\n' "${actual_fallback_files[@]}" >&2
    exit 1
  fi

  local actual_realm_import_files=()
  while IFS= read -r line; do
    actual_realm_import_files+=("${line}")
  done < <(rg -l --fixed-strings 'import SoundscapeIOSRealm' "${APP_CODE_DIR}" \
    | sed "s#${APP_CODE_DIR}/##" \
    | LC_ALL=C sort)

  local approved_realm_import_files=()
  while IFS= read -r line; do
    approved_realm_import_files+=("${line}")
  done < <(printf '%s\n' "${APPROVED_SOUNDSCAPE_IOS_REALM_IMPORT_FILES[@]}" | LC_ALL=C sort)

  local actual_realm_import_joined approved_realm_import_joined
  actual_realm_import_joined="$(printf '%s\n' "${actual_realm_import_files[@]}")"
  approved_realm_import_joined="$(printf '%s\n' "${approved_realm_import_files[@]}")"

  if [[ "${actual_realm_import_joined}" != "${approved_realm_import_joined}" ]]; then
    echo "Unexpected app-owned SoundscapeIOSRealm import drift." >&2
    echo "Approved import files:" >&2
    printf '%s\n' "${approved_realm_import_files[@]}" >&2
    echo "Actual import files:" >&2
    printf '%s\n' "${actual_realm_import_files[@]}" >&2
    exit 1
  fi

  echo "Realm backend candidate is classified and consistent."
  echo "Backend-ready files: ${#BACKEND_READY_FILES[@]}"
  echo "Runtime-owned files: ${#RUNTIME_OWNED_FILES[@]}"
  echo "Package-support files: ${#PACKAGE_SUPPORT_FILES[@]}"
  echo "Support surface:"
  printf '  - %s\n' "${REQUIRED_HOOK_PATTERNS[@]}"
  echo "Isolated hook usage:"
  printf '  - %s\n' "${ISOLATED_HOOK_USAGES[@]}"
  echo "Approved app-owned SoundscapeIOSRealm fallback files:"
  printf '  - %s\n' "${APPROVED_REALM_FALLBACK_FILES[@]}"
  echo "Approved app-owned SoundscapeIOSRealm import files:"
  printf '  - %s\n' "${APPROVED_SOUNDSCAPE_IOS_REALM_IMPORT_FILES[@]}"
  echo "Candidate document: ${CANDIDATE_DOC}"
}

main "$@"
