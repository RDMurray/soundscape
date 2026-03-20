<!-- Copyright (c) Soundscape Community Contributers. -->

# Language Modularization Plan

Last updated: 2026-03-20

## Summary
`SSLanguage` is established as the portable home for shared language/localization helpers and package-owned helper resources.
This plan is now maintenance-oriented: keep shared language behavior in `apps/common`, keep app-locale/UI-specific behavior in `apps/ios`, and preserve the localization boundary with the existing validation tooling.

## Scope
In scope:
- Maintain `SSLanguage` as the owner of portable language/localization helpers
- Keep shared helper resources in `apps/common/Sources/SSLanguage/Resources`
- Keep the iOS/`SSLanguage` localization boundary enforced in docs and tooling

Out of scope:
- Broad migration of app-specific UI/XIB strings into `apps/common`
- New language-module architecture work unless a genuinely portable helper family appears
- Moving app-locale persistence, accessibility wiring, or app-bundle localization behavior out of iOS

## Current Status
Current assessment as of 2026-03-20:
- `SSLanguage` is extracted and in active use from iOS call sites.
- Shared helper strings and portable language resources live in `apps/common`.
- iOS retains app-locale persistence, notifications, accessibility language wiring, UI/XIB localization behavior, and other app-bundle-specific composition.
- `apps/ios/Scripts/LocalizationLinter/main.swift` enforces the boundary across both iOS assets and `SSLanguage` resources.

The remaining work is maintenance, not another large extraction wave.

## Progress Updates
- 2026-03-20: Reset this plan from an extraction log to a maintenance-state plan so it reflects the current reality: `SSLanguage` is landed, and future work is boundary discipline rather than an open-ended migration queue.
- 2026-03-11: Completed the last broad shared phrase-family move for named-location and junction-summary callouts, with validation through the localization linter plus common/iOS test/build flows.
- 2026-03-10: Landed `SSLanguage` in `apps/common`, moved the portable helper/resource surface there, and converted iOS compatibility files into app-side composition wrappers instead of duplicate implementations.

## Next Steps
1. Keep app-owned UI/XIB localization, locale persistence, and accessibility wiring in `apps/ios`.
2. Keep `apps/ios/Scripts/LocalizationLinter/main.swift` aligned with the current ownership boundary whenever new shared helper-key families move into `SSLanguage`.
3. Only expand `SSLanguage` when a helper/resource family is clearly portable and shared; do not treat it as a sink for arbitrary app strings.
