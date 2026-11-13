# Combo Flow

A native iPhone training app: choose a technique, study a black-and-yellow 3D demonstration, record a short round, review movement cues, and keep a private training log.

This is a new implementation in the requested `arturR18/Fighting-APP` repository, which was empty. It is a working development build with production integration code and release materials. **It is not yet a signed, deployed, validated, or App Store-approved product.** The owner configuration and real-device acceptance steps in [the release checklist](docs/RELEASE_CHECKLIST.md) are required before selling it.

## Run

1. Open `ios/ComboFlow.xcodeproj` in Xcode 26 or later.
2. Select `ComboFlow`, an iPhone simulator, and Run. Guest jab training is free. A physical iPhone is necessary for camera recording.
3. To test subscriptions without spending real money, select the separate **ComboFlow-StoreKit** scheme. It uses `ios/ComboFlow.storekit`, including a seven-day trial on every plan. Use Xcode’s StoreKit transaction manager to clear local test transactions for a fresh eligible test customer, then open the paywall. After a trial has been used, switching plans must show regular pricing. The normal scheme uses actual App Store products and does not unlock access when products are unavailable. See the release checklist for live offer setup and sandbox acceptance.
4. For a device, copy `ios/Config.example.xcconfig` to `ios/Config.local.xcconfig`, set your Apple team and registered bundle identifier, and choose automatic signing.
5. Configure Apple sign-in and Supabase using [BACKEND_SETUP.md](docs/BACKEND_SETUP.md). The app shows accounts as unavailable until configured; it never pretends to sign someone in.

No package dependencies are required by the app. SwiftUI, SceneKit, AVFoundation, Vision, AuthenticationServices, Security, LocalAuthentication, Charts, and StoreKit are system frameworks. Minimum deployment is iOS 17; the app is portrait iPhone only.

## Included

- Home with a prominent Train action; vertical library showing two large technique cards at a time.
- Jab, cross, hook, one–two, jab–cross–hook, and slip–cross; each has a matching static pose and articulated 3D motion. Orthodox/southpaw selection, pause, and Reduce Motion support.
- Preflight instructions and clear-space acknowledgement; silent front-camera recording, countdown, mirrored preview, local Vision body-pose analysis, confidence gating, and concise feedback.
- A visible-guard percentage and technique-specific 2D movement checks. **This is an experimental estimate, not a validated boxing classifier.** It cannot measure muscle activation, power, or reliably verify combo order. Low visibility or mismatched movement returns an ungraded result.
- Per-technique history, trends, optional local video replay, export, and deletion. No fabricated training results.
- Optional Sign in with Apple, Keychain-backed session persistence, refresh/revocation handling, Face ID or device-passcode lock, and a window-level privacy cover over sheets and recordings when inactive.
- Optional account-scoped cloud history with RLS, deletion tombstones, paginated sync, encrypted Apple revocation tokens, and in-app account deletion. Video is never uploaded.
- StoreKit 2 verified entitlements, purchases, restore, transaction updates, and subscription management.
- Settings, in-app support and legal text, public-hostable legal drafts, privacy manifest, backend migrations, tests, CI, and release documentation.

## Pricing

| Product | Target US price | Billing |
| --- | ---: | --- |
| 1 week cap | $10.00 | Auto-renews weekly |
| Monthly | $15.00 | Auto-renews monthly |
| Annual | $126.00 | Auto-renews annually |

Annual saves $54, or 30%, against twelve $15 monthly payments. The paywall computes savings from fetched localized prices. Every plan includes a **7-day free introductory trial for eligible subscribers**, followed by its regular auto-renewing price. Apple allows one introductory offer per subscription group. The paywall checks both the actual zero-price, one-week offer and Apple eligibility before showing the trial CTA. Customers can cancel anytime through You → Manage subscription; cancel at least 24 hours before the trial or billing period ends to avoid the next charge. Weekly is explicitly recurring, not a prepaid pass. All three products must be created in one App Store subscription group with the identifiers in `SubscriptionStore.swift`, and each must have a **Free / 1 Week** introductory offer in App Store Connect. The checked-in StoreKit configuration only sets up local testing; it does not create live offers. Apple controls available storefront price points and localized checkout pricing.

## Privacy architecture

```text
iPhone camera → private temporary video → Apple Vision on device
                                    → movement cues → private local log
                                    → discard video (default)
                                    → optional protected local video

Optional Apple sign-in → Supabase Auth → account-scoped scores/cues/dates
                                         (never video or pose frames)

Asset build script → KIE → original promotional artwork / concept videos
                    (build time only; no end-user recording or identity)
```

Local training files have complete iOS file protection and are excluded from backups. Authentication secrets are stored in ThisDeviceOnly Keychain entries. Guest and signed-in histories are kept separate; signing out does not expose another account's local history. See [THREAT_MODEL.md](docs/THREAT_MODEL.md) and [PRIVACY_INVENTORY.md](docs/PRIVACY_INVENTORY.md) for boundaries and remaining validation.

## Artwork and demonstrations

The requested KIE key generated original Nano Banana 2 technique posters, an icon, and marketing artwork. KIE-generated video attempts were inspected and rejected as instructional footage because they mostly held poses. They are quarantined under `assets/generation/rejected/`, not shipped as teaching videos. The shipping demonstration uses a deterministic articulated SceneKit rig; card poses use the exact same rig. A qualified boxing coach must approve the motions and cues before release.

Generation prompts, models, task provenance, and limitations are recorded in [ASSET_PROVENANCE.md](docs/ASSET_PROVENANCE.md). `scripts/assets_generate.py` reads the ignored `.env` key only during asset creation. **Never embed a KIE key or Supabase service-role key in the app.**

## Build and verification

```sh
xcodebuild -project ios/ComboFlow.xcodeproj -scheme ComboFlow \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build

# Replace the destination with an installed simulator name or ID.
xcodebuild -project ios/ComboFlow.xcodeproj -scheme ComboFlow \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO test
```

The Xcode project is committed. After adding source files, regenerate it with `ruby scripts/generate_project.rb` (requires the `xcodeproj` Ruby gem). Backend validation and release-gate commands are documented in the scripts and [BACKEND_SETUP.md](docs/BACKEND_SETUP.md). See [VALIDATION.md](docs/VALIDATION.md) for tested behavior and the acknowledged StoreKitTest issue on iOS 26.3–26.5 simulators.

App Store artwork: `assets/store/app-store/` (four opaque 1206×2622 images). Actual UI captures: `output/screenshots/`. Motion previews: `assets/rigged/`. The local unsigned device archive is `output/release/ComboFlow.xcarchive`; it still needs your signing and App Store setup. Asset generation used 491.3 KIE credits (approximately US$2.46).

## Before launch

Complete [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md), [APP_STORE_METADATA.md](docs/APP_STORE_METADATA.md), and the actual release gate. You still need your verified seller identity, support mailbox, hosted policies, final bundle ID, Apple Developer signing, App Store Connect products and agreements, deployed backend/Apple revocation credentials, TestFlight testing, coach review, and truthful privacy/age-rating declarations. A software-development degree is not required to call yourself a software developer; Apple's seller identity still needs to be your verified legal individual or entity name.

If this replaces an already published app, preserve that app's bundle identifier, existing purchases, and user history. This empty-repository build does not include a migration from an older app's storage or subscription catalog. Inspect and migrate the existing production app before treating this as an update.

The existing `Combo-Flow-Support` website describes different offline data practices. Do not point this new build at that old privacy policy until version-appropriate replacements are published. Legal documents here are drafts requiring operator-specific facts and review for intended launch regions.
