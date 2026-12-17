# Combo Flow

A native iPhone exercise app for seniors: choose a gentle exercise, watch a faceless 3D demonstration, record a short set, review movement cues, and keep a private activity log. No exercise equipment is required. Balance, Strength, and Mobility programs use the same camera, feedback, history, account, and subscription flow.

This is a new implementation in the requested `arturR18/Fighting-APP` repository, which was empty. It is a working development build with production integration code and release materials. **It is not yet a signed, deployed, validated, or App Store-approved product.** The owner configuration and real-device acceptance steps in [the release checklist](docs/RELEASE_CHECKLIST.md) are required before selling it.

## Run

1. Open `ios/ComboFlow.xcodeproj` in Xcode 26 or later.
2. Select `ComboFlow`, an iPhone simulator, and Run. The first completed exercise with usable feedback is free, for any exercise; no payment or subscription is required. A physical iPhone is necessary for camera recording.
3. To test subscriptions without spending real money, select the separate **ComboFlow-StoreKit** scheme. It uses `ios/ComboFlow.storekit`, including a seven-day trial on every plan. Use Xcode’s StoreKit transaction manager to clear local test transactions for a fresh eligible test customer, then open the paywall. After a trial has been used, switching plans must show regular pricing. The normal scheme uses actual App Store products and does not unlock access when products are unavailable. See the release checklist for live offer setup and sandbox acceptance.
4. For a device, copy `ios/Config.example.xcconfig` to `ios/Config.local.xcconfig`, set your Apple team and registered bundle identifier, and choose automatic signing.
5. Configure Apple sign-in and Supabase using [BACKEND_SETUP.md](docs/BACKEND_SETUP.md). The app shows accounts as unavailable until configured; it never pretends to sign someone in.

No package dependencies are required by the app. SwiftUI, SceneKit, AVFoundation, Vision, AuthenticationServices, Security, LocalAuthentication, Charts, and StoreKit are system frameworks. Minimum deployment is iOS 17; the app is portrait iPhone only.

## Included

- A simple home screen with a large Train Now action and Balance, Strength, and Mobility shortcuts. Exercise cards show concise training focus under each name, with larger text and high-contrast controls.
- A borderless demonstration at the top of each exercise, followed by large playback controls and one instruction at a time, with persistent Previous/Next controls, Dynamic Type text, progress, and a concise preparation screen with one Open camera action.
- One complimentary exercise with usable feedback, independent of StoreKit introductory offers. Camera errors, interrupted recordings, and unclear tracking do not spend it.
- Weight shifts, side steps, mini squats, heel raises, marching, and arm raises now each have a reviewed, bundled KIE-derived video and matching poster. A local 60 fps articulated fallback remains available if media is missing. Large Pause/Play controls, a six-option playback speed selector (0.25×–1.5×), and Reduce Motion support.
- Brief preparation guidance; silent front-camera recording, countdown, mirrored preview, local Vision body-pose analysis, confidence gating, and concise feedback. The camera keeps the preview clear, with a Save video option and one Start/Finish action.
- Exercise-specific 2D movement checks using Apple Vision on device. **These are experimental observations, not validated exercise-accuracy or safety grades.** They cannot diagnose a condition, assess fall risk, or measure strength. Low visibility or mismatched movement returns an ungraded result.
- Per-exercise history, trends, optional local video replay, export, and deletion. No fabricated training results.
- Optional Sign in with Apple, Keychain-backed session persistence, refresh/revocation handling, Face ID or device-passcode lock, and a window-level privacy cover over sheets and recordings when inactive.
- Optional account-scoped cloud history with RLS, deletion tombstones, paginated sync, encrypted Apple revocation tokens, and in-app account deletion. Video is never uploaded.
- StoreKit 2 verified entitlements, purchases, restore, transaction updates, and subscription management.
- Settings, in-app support and legal text, public-hostable legal drafts, privacy manifest, backend migrations, tests, CI, and release documentation.

## Complimentary exercise

Every new guest can try one complete exercise with feedback without entering payment details. The app uses protected, device-only Keychain storage, so deleting local history or signing out does not replenish it. An ungraded/unclear recording can be retried. After successful feedback, additional recordings require Pro; the earned feedback can still be saved or reviewed without purchasing.

For guests this is one trial per iPhone, not verified per human. Signed-in usage is keyed by a hash of the stable Apple identity on that iPhone, and a guest trial transfers on sign-in. A different signed-in person has their own local trial. Cross-device enforcement requires a server entitlement ledger and is not implemented. This free exercise does not enroll anyone in a subscription. The existing optional seven-day StoreKit introductory offers below remain separate.

## Pricing

| Product | Target US price | Billing |
| --- | ---: | --- |
| Weekly | $15.00 | Auto-renews weekly |
| Monthly | $30.00 | Auto-renews monthly |
| Annual | $252.00 | Auto-renews annually |

Annual saves $108, or 30%, against twelve $30 monthly payments ($360). The paywall computes savings from fetched localized prices. Every plan includes a **7-day free introductory trial for eligible subscribers**, followed by its regular auto-renewing price. Apple allows one introductory offer per subscription group. The paywall checks both the actual zero-price, one-week offer and Apple eligibility before showing the trial CTA. Customers can cancel anytime through You → Manage subscription; cancel at least 24 hours before the trial or billing period ends to avoid the next charge. Weekly is explicitly recurring, not a prepaid pass. All three products must be created in one App Store subscription group with the identifiers in `SubscriptionStore.swift`, and each must have a **Free / 1 Week** introductory offer in App Store Connect. The checked-in StoreKit configuration only sets up local testing; it does not create live offers. Apple controls available storefront price points and localized checkout pricing.

## Privacy architecture

```text
iPhone camera → private temporary video → Apple Vision on device
                                    → movement cues → private local log
                                    → discard video (default)
                                    → optional protected local video

Optional Apple sign-in → Supabase Auth → account-scoped scores/cues/dates
                                         (never video or pose frames)

Asset build script → KIE → developer-created demonstration videos / artwork
                    (build time only; no end-user recording or identity)
```

Local training files have complete iOS file protection and are excluded from backups. Authentication secrets are stored in ThisDeviceOnly Keychain entries. Guest and signed-in histories are kept separate; signing out does not expose another account's local history. See [THREAT_MODEL.md](docs/THREAT_MODEL.md) and [PRIVACY_INVENTORY.md](docs/PRIVACY_INVENTORY.md) for boundaries and remaining validation.

## Artwork and demonstrations

All six exercises now use reviewed KIE-derived MP4s bundled in `Resources/Media`. The mini-squat uses only the shallow portion of its source, retimed with an eased hold and return; corrected weight-shift and side-step videos use explicit pose conditioning. The player retains a local SceneKit fallback with continuous-acceleration easing at 60 fps if a clip is missing. The fallback studio and all posters use the light palette. New KIE generation uses a shared, proportioned faceless character in an ivory studio. Prior boxing artwork and rejected KIE attempts remain historical concept material. A qualified professional familiar with older-adult exercise must review the motions and cues before public release.

Exercise cards use the six user-supplied 1448×1086 photos bundled as `Resources/Media/{id}-preview.png`. The photographs fill matching 4:3 panels edge to edge, preserving full poses without cropping, inset borders, or blurred backdrops. Card touch areas stay within their visible bounds so the category filters remain independently tappable. These preview files are separate from the generated video posters, so animation exports preserve them; opening an exercise still plays its existing demonstration.

Current rig provenance, historical generation prompts, models, and limitations are recorded in [ASSET_PROVENANCE.md](docs/ASSET_PROVENANCE.md). Asset generation scripts read the ignored `.env` key only during asset creation. **Never embed a KIE key or Supabase service-role key in the app.**

## Build and verification

```sh
xcodebuild -project ios/ComboFlow.xcodeproj -scheme ComboFlow \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build

# Replace the destination with an installed simulator name or ID.
xcodebuild -project ios/ComboFlow.xcodeproj -scheme ComboFlow \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

Keep ad-hoc signing enabled for simulator builds: the complimentary-exercise ledger uses the app’s Keychain access, which is unavailable in an unsigned simulator host. This does not configure distribution signing.

The Xcode project is committed. After adding source files, regenerate it with `ruby scripts/generate_project.rb` (requires the `xcodeproj` Ruby gem). Backend validation and release-gate commands are documented in the scripts and [BACKEND_SETUP.md](docs/BACKEND_SETUP.md). See [VALIDATION.md](docs/VALIDATION.md) for tested behavior and the acknowledged StoreKitTest issue on iOS 26.3–26.5 simulators.

Current motion previews: `assets/rigged/` (PNG, MP4, and GIF for each exercise). Current real UI captures are in `output/screenshots/`, including a larger accessibility text preview. Four refreshed App Store compositions are in `assets/store/app-store/`, generated from these captures with `scripts/assets_store.py`. Capture the final signed release again before submission. Earlier test results and the old release archive remain historical. The earlier boxing concept generation used 491.3 KIE credits (approximately US$2.46); the native exercise rig requires no paid generation service.

## Before launch

Complete [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md), [APP_STORE_METADATA.md](docs/APP_STORE_METADATA.md), and the actual release gate. You still need your verified seller identity, support mailbox, hosted policies, final bundle ID, Apple Developer signing, App Store Connect products and agreements, deployed backend/Apple revocation credentials, TestFlight testing, older-adult exercise professional review, and truthful privacy/age-rating declarations. A software-development degree is not required to call yourself a software developer; Apple's seller identity still needs to be your verified legal individual or entity name.

If this replaces an already published app, preserve that app's bundle identifier, existing purchases, and user history. This scope change retains the app bundle identity, subscription product IDs, and history record format. Existing boxing history remains labeled with its original exercise names; it is not relabeled as senior exercise activity. Inspect and migrate any separately published app's schema and subscription catalog before treating this repository as its update.

The existing `Combo-Flow-Support` website describes different offline data practices. Do not point this new build at that old privacy policy until version-appropriate replacements are published. Legal documents here are drafts requiring operator-specific facts and review for intended launch regions.
