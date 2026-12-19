# Validation and remaining release gates

## Flo’s expressions and exercise previews — 19 December 2026

- Reviewed the [new portrait](../output/flo-seated-portrait.png) and [motion sample](../output/flo-motion-preview.mp4). The [Home greeting](../output/screenshots/flo/expressive-greeting.png), [exercise library](../output/screenshots/flo/movement-library.png) and [guided close-up](../output/screenshots/flo/guided-march-preview.png) were captured on an iPhone 17 Pro simulator.
- Checked the moving joints through a full repetition of each exercise at the card, player and reel aspect ratios. Verified the blink and smile cycle and open eyes at all 60 tutorial preview poses. Sampled seven frames per clip, checked each loop duration and matched all 20 movies and posters in the simulator and unsigned iOS Release builds to the exported files.
- Across the simulator suite and focused rerun, 61 unit tests and 16 interface tests passed. One existing StoreKitTest case skipped on this runtime. The first interface run flagged a stale label on the preview button. After adding visible Play and Pause text, the control test and all 21 simulation tests passed in the rerun. Physical-device performance and feedback from older adults remain unverified for this revision.

## Step-by-step tutorials — 19 December 2026

- Checked all 60 tutorial steps across 20 exercises against Flo’s rig, including starting posture, joint positions in paused previews, and the stopping point of each action. Checked Replay, changes of speed, and camera angle retention.
- The [arm raise recording](../output/flo-step-by-step.mp4) shows the highlighted instruction, the end pose, Replay and the transition to lowering. The [full movement view](../output/screenshots/flo/tutorial-full.png) uses a single cue for the whole exercise.
- The simulator passed 57 unit tests and 10 focused interface tests. The existing StoreKitTest case was skipped. The signed development build was installed on the connected iPhone. The interaction checks ran on the simulator.

## Flo, 20 movements, Camera Coach and free practice — 19 December 2026

- Built for iPhone 17 Pro on the iOS 26.5 simulator with Xcode 27.2. The unsigned Release build for generic iOS also passed. Verified that WebRTC, Google Mobile Ads and User Messaging Platform are packaged with their privacy manifests.
- 51 unit tests passed. One existing StoreKitTest case skipped on this simulator runtime. Tests cover ad eligibility, account mismatches, subscription errors and per-set consent. Animation checks cover all 20 exercises at 1×, elapsed time across dropped frames and speed changes, pause and resume, Reduce Motion, angle changes, joint movement and support contact. A projection test supplies the rig's own 3D landmarks to the 2D rules at six samples per second, repeating short loops to cover the two-second minimum. These idealized inputs cannot establish performance with real people, occlusion or different camera positions.
- All 11 UI tests passed. They cover dragging from front to back while paused and to a side while playing, the angle menu, program filters, playback, multiple local camera attempts without purchase, large text and paywall disclosures. A free user can open the Pro offer without starting the camera or microphone. The separate consent test checks that sharing starts off, names OpenAI and GPT-Live-1.2 and stays off after a decline.
- Saw Google native test ads beside Flo on [Home](../output/screenshots/flo/home-test-ad.png) and beside exercise cards on the simulator. The AdMob native validator reported no implementation issues on Home. The diagnostic popup was then switched off so it would not cover Train Now. Paid ad delivery and regional consent flows are unverified.
- Generated a local WebRTC offer with audio, H.264 video and a data channel. It fits the broker request limit with a maximum-length StoreKit proof. Deno type checking, lint and all 18 backend tests passed, including rejection of unpaid sessions and refusal to switch models on quota failure. All 46 PGlite checks passed, including account isolation, subscription binding, quotas and deletion. These tests use local data and mocked services.
- The [motion reel](../assets/flo/overview.mp4) contains five pages of four animations over 50 seconds at the same 1× speed used in the app. Verified frames from each page, including opposite marching steps at 0.4 and 1.2 seconds. The generated hashes match the rig, assets and all 20 posters bundled in both builds. [Simulator captures](../output/screenshots/flo/) show the home, chair program, side angle and unconfigured preparation screen.
- Live testing remains blocked. The OpenAI project exposed the requested model but returned `429 credit_balance_exhausted` to a signaling-only request. No camera or microphone data was sent. The local Supabase host did not resolve and the app has no local backend configuration. Deploy the [backend](BACKEND_SETUP.md#optional-live-coaching) with Apple verification and working API credits before testing real subscriptions, spoken feedback, media interruptions and consent reset on a physical iPhone. Exercise review by a qualified professional and user testing with older adults are outstanding.

## Full-frame photos and category taps — 13 November 2026

- Reproduced the reported bug with a screen-coordinate tap on Mobility: it opened the first exercise (`output/test-results/FilterHitAreaBefore.xcresult`). The scaled photo's touch area extended beyond its visible frame.
- Cards now define their touch shape explicitly, decorative posters do not handle touches, and category buttons include their padded area. The final regression checks center and interior-edge taps on all four filters, repeated selections, and opening an exercise by tapping its photo. It passes with no failures (`output/test-results/CategoryFilterTapsFinal.xcresult`).
- The six existing UI flows also passed on the final app implementation in `output/test-results/EdgeToEdgePhotosAndFilters.xcresult`. These cover Home shortcuts, playback, preparation, free camera access, largest-text navigation, and paywall disclosures.
- All six supplied 1448×1086 photos replace the earlier portrait previews and fill the matching 4:3 panels edge to edge. Source, repository, and built-app file hashes match. Reviewed simulator captures are in `output/screenshots/edge-to-edge-cards/`.

## Polished exercise cards and minimal training flow — 13 November 2026

- Ad-hoc signed Debug build and all **6 UI tests passed**, with no failures or skips, on iPhone 17 Pro / iOS 26.5 (`output/test-results/PolishedExerciseUI.xcresult`).
- Exercise cards preserve complete poses in consistent 4:3 panels, with rounded photographs, softly blurred backdrops, and quieter metadata. Reviewed captures of all three categories are in `output/screenshots/polished-ui/`.
- The final preparation step has concise copy, an immediately available Open camera action, and Review steps. The acknowledgement switch and repeated explanatory paragraphs are removed. Tests cover forward/back navigation, complimentary camera access, playback controls, and largest-text navigation.
- The camera removes the dashed framing outline, framing caption, and repeated instructions. It keeps the exercise title, close control, Save video preference, countdown/timer, Start/Finish, analysis progress, and actionable error states.
- Simulator captures verify the preparation screen and camera-unavailable recovery. Physical-device camera preview and recording remain unverified by this UI pass.

## Simplified home and exercise playback — 13 November 2026

- Ad-hoc signed Debug build passed on iPhone 17 Pro / iOS 26.5.
- All **6 UI tests passed**, with no failures or skips (`output/test-results/SimplifiedUIFinal.xcresult`). Coverage includes the three Home shortcuts and selected filters, training-focus text, video above instructions and visible on entry, Pause/Play, removal of Mirror, all six playback speeds, speed selection, Previous/Next, readiness consent, the complimentary camera path, full-width playback controls and navigation at the largest text size, and subscription disclosures.
- Refreshed real screenshots in `output/screenshots/` show the simplified Home, library, borderless demonstration, and larger accessibility text. The home illustration and marketing text, extra exercise heading, demonstration mirror setting, and green media padding have been removed.
- This UI pass uses the existing bundled media and does not validate physical-device recording or live billing.

## Step-by-step light interface and complimentary exercise — 13 November 2026

- Final ad-hoc signed iPhone simulator build passes; all six video and six poster hashes match the bundled app. Refreshed real screenshots, including the arm-raise page and largest accessibility text size, are in `output/screenshots/`.
- Debug iPhone simulator build passes with the one-instruction-per-screen flow, light palette, 30pt scaled instruction text, Previous/Next controls, and a separate readiness step. Large accessibility text uses vertically stacked navigation controls.
- Unit suite: 31 executed, 30 passed, 1 existing StoreKitTest runtime skip, 0 failures (`output/test-results/step-flow-unit-summary.txt`). Seven new tests cover complimentary-session completion, relaunch, ungraded retries, subscriber exemption, guest-to-account transfer, separate account eligibility, and protected-storage failure/recovery.
- UI suite: 3 tests passed, 0 failures (`build/Logs/Test/Test-ComboFlow-2026.11.13_00-58-43--0400.xcresult`). Covers Next/Previous text progression, disabled initial Previous, required readiness consent, accessibility-size navigation, and retained subscription disclosures. An initial run exposed an inherited accessibility identifier; the final run verifies the corrected identifier.
- A separate, ad-hoc signed simulator test passed a real Keychain write/read/delete roundtrip using a disposable key (`build/Logs/Test/Test-ComboFlow-2026.11.13_01-07-18--0400.xcresult`). The genuine new-user free-exercise banner is visible with signing enabled. Simulator build/test commands and CI now use ad-hoc signing; unsigned hosts lack the application entitlement needed for Keychain access. No existing trial ledger was reset.
- A signed UI test also passed the complete instruction/readiness flow for **arm raises**, entering the camera without a purchase screen (`build/Logs/Test/Test-ComboFlow-2026.11.13_01-25-03--0400.xcresult`). The free path now opens independently of StoreKit product loading. No recording or invented feedback was used.
- Six fallback posters and motion previews were re-rendered in the light studio. Preview videos are 1376×768 at 60 fps, with continuous-acceleration easing. Contact sheet: `output/rig-light-contact-sheet.jpg`.
- All six accepted KIE-derived videos and matching posters are bundled. Current outputs were reviewed with exact-time frame extraction; side steps additionally passed a 40-frame check for leg crossing, weight shifts keep shoes planted, and the derived mini-squat is limited to its approved shallow segment. Rejected motions are excluded. See `docs/ASSET_PROVENANCE.md` and `assets/generation/tasks.json` for exact models, prompts, edits, review limits, and costs. These visual checks do not constitute exercise-professional validation.
- Free exercise means one usable feedback result, not payment enrollment. Guest status is local to an iPhone; signed-in status is scoped by Apple identity on that iPhone. Cross-device enforcement is not implemented. No camera results were fabricated for screenshots or tests.
- Camera recording/feedback still requires a physical iPhone; this simulator run does not validate real-camera performance. The existing live StoreKit purchase/expiry test remains skipped on iOS 26.5.


## Senior exercise scope change — 13 November 2026

The app now targets seniors with Balance, Strength, and Mobility exercises. Renewal prices in the local StoreKit catalog are $15/week, $30/month, and $252/year, with one seven-day introductory trial per eligible subscription group. StoreKit purchase/entitlement and account/history infrastructure remain unchanged. The current build and checks must be recorded separately from the historical results below. Those older results do not validate the new exercise motions, feedback rules, pricing, screenshots, or release archive. Live App Store Connect price/offer configuration and physical-device exercise validation remain required. The new `202611130001_senior_exercise_catalog.sql` migration must also be deployed before cloud sync can store the new exercise IDs; legacy history remains supported.

Current checks completed on 13 November 2026:

- Unsigned Debug simulator build passed, including the final bundled exercise artwork.
- **25 app tests passed, 1 skipped** on iPhone 17 Pro / iOS 26.5: 15 exercise-feedback checks, 4 history tests, 4 billing-policy/configuration checks, and 2 interface flows. Result: `output/test-results/SeniorScope.xcresult` (excluded from Git). The existing StoreKit transaction test remains skipped on this affected runtime; live trial, charge, cancellation, and expiry acceptance are not established by the passing configuration tests.
- **17 database behavior checks passed** using PGlite, including all six new exercise IDs, retained legacy rows, unsupported-ID rejection, account isolation, and deletion behavior. The new 9-assertion `supabase/tests/exercise_catalog.sql` is included for the real Supabase CI suite; it has not been run locally against Docker.
- The exact SceneKit rig's projected joint movements matched all six exercise evidence checks in a standalone probe. Six full-body posters, six MP4s, six GIFs, and the new app icon were exported and visually reviewed. Asset hashes and bundled poster consistency passed. These checks do not validate real-camera recognition accuracy or exercise suitability.
- Current screenshots are captured from the real Debug app without seeded results in `output/screenshots/`. The paywall capture uses unavailable-store preview prices, not evidence of a working checkout. The exercise demonstration was also inspected at accessibility-medium text size; full-body motion and playback controls remain visible. Four store compositions were refreshed from the actual current screenshots.

## Historical checks before the senior exercise scope change

Seven-day trial update checked 13 November 2026, Xcode 27.2 / iOS 26.5 simulator:

- Unsigned simulator build and **20 tests passed**. Four new billing checks cover the requested prices and one-week offers on all three plans in one group, eligible versus ineligible customers, rejecting paid or differently sized offers, and refusing to promise a trial or unlock access without loaded products. The paywall UI check verifies trial billing and cancellation disclosures alongside restore and policy links.
- Result: `output/test-results/FreeTrial2.xcresult` (excluded from Git). The StoreKit purchase test remains explicitly skipped on this affected runtime. It now checks verified seven-day trial access, cancellation/expiry, and the absence of another introductory offer across the group. These transaction assertions and trial-to-paid conversion still require a working StoreKit test runtime or App Store sandbox; the passing policy/configuration tests do not establish live billing acceptance.
- App Store Connect must have a **Free / 1 Week** introductory offer on each of the three products before live trials are available. Local configuration, paywall checks, in-app help, bundled/hosted terms drafts, and listing/setup documentation have been updated together. No live offers have been published by this change.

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
