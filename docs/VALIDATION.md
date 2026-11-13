# Validation and remaining release gates

iPhone checks on 12 November 2026, Xcode 27.2 / iOS 26.5 simulator:

- Unsigned Debug simulator build **passed**.
- **16 tests passed**: 10 pose-feedback checks, 4 protected-history/deletion checks, and 2 UI flows for technique selection/safety and subscription disclosures.
- One StoreKit purchase/expiry test is explicitly skipped on iOS 26.3–26.5 because Apple's test runtime returns `SKInternalErrorDomain Code=3` before product loading. The failing initial run was investigated against [Apple's acknowledged StoreKitTest issue](https://developer.apple.com/forums/thread/826971), not treated as a passing purchase test. A fixed runtime or actual App Store sandbox acceptance is still required.
- An isolated follow-up on the local iOS 18.5 runtime loaded all three configured products, then stalled in raw `Transaction.currentEntitlements` before the app's subscription service was constructed. Billing acceptance remains **unverified**; this is recorded as an unresolved test-environment result, not a successful purchase or evidence that production billing is complete. Hosted test startup now avoids accessing StoreKit before the test configures its environment, and test time limits prevent indefinite CI jobs.
- Unsigned Release archive **passed** for generic iOS. Artifact: `output/release/ComboFlow.xcarchive`. It is not signed for installation or submission.
- Four opaque **1206 × 2622** App Store compositions use real app screenshots and the requested Nano Banana 2 artwork. Six native motion MP4s were checked for dimensions, duration, and visible movement. No user performance was fabricated for screenshots.
- The final local suite result is `output/test-results/Acceptance.xcresult` (excluded from Git). Source is compiled in Swift 5 mode; CameraService currently emits concurrency-migration warnings that must be resolved before switching to Swift 6 strict concurrency.

Backend checks completed during implementation on 12 November 2026:

- Both account Edge functions passed Deno type checking with pinned Supabase and JOSE imports.
- **6 request-security tests passed:** body-size bounds, method/JSON-shape rejection, error redaction, noncacheable responses, malformed bearer rejection, and JSON-only enforcement.
- **10 PostgreSQL behavior checks passed** against the actual migrations using PGlite: owner isolation, cross-account mutation denial, restricted Apple-token access, deletion tombstones, blocked resurrection, and account-deletion cascades.
- The privacy manifest passed `plutil -lint`. Source review identified app-owned UserDefaults usage; no covered timestamp, uptime, or free-space API use was found at review time.
- Static release preflight correctly fails while operator, support, policy, and retention fields remain unfinished.

The [first GitHub Actions run](https://github.com/arturR18/Fighting-APP/actions/runs/43362410001) passed all three jobs on 13 November: iPhone build/tests, Edge functions, and a real local Supabase stack. Its two pgTAP files passed **13 assertions**. The iPhone job passed the same 16 tests and explicitly skipped the one StoreKitTest case on its affected runtime.

The independent code review covered account isolation/deletion, camera failure recovery, subscription prices and entitlements, motion accessibility, and policy consistency. Findings were sent to the implementation owner for correction. Review is not a substitute for the device and service checks below.

Reproduce backend checks:

```sh
npx --yes deno check supabase/functions/register-apple-revocation/index.ts supabase/functions/delete-account/index.ts
npx --yes deno test supabase/functions/_shared/security_test.ts
npm install --prefix /tmp/combo-flow-sql-check @electric-sql/pglite@0.3.14
COMBO_FLOW_SQL_TOOLS=/tmp/combo-flow-sql-check node scripts/release_database_check.mjs
python3 scripts/release_preflight.py
```

Not validated here: deployed Supabase and Apple code exchange/revocation; real App Store sandbox billing; signed physical-device camera, biometric, interruption, and storage-failure behavior; TestFlight; signed archive validation; or independent coach/legal review. Supabase pgTAP suites ran successfully in GitHub CI; local Docker was unavailable. PGlite tests use a minimal Auth schema and do not validate Supabase's production gateway, provider configuration, or backups.

CI builds and tests against the selected runner simulator SDK. A green simulator job does not certify a signed submission archive or compliance with Apple's then-current minimum submission SDK. Verify the final archive's Xcode/SDK versions and complete [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) before release.
