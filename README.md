# Combo Flow

Combo Flow is an iPhone exercise app for older adults. Flo demonstrates 20 gentle standing and seated movements in 3D. Practice as often as you like and review your movement on your iPhone for free. Combo Flow Pro removes ads and unlocks Camera Coach with GPT-Live-1.2.

[Watch all 20 exercises in 50 seconds](assets/flo/overview.mp4) · [Try the camera rotation preview](output/flo-camera-rotation.mp4) · [See the test ad placement](output/screenshots/flo/home-test-ad.png) · [Set up Camera Coach](docs/BACKEND_SETUP.md#optional-live-coaching)

This is a new implementation in the requested `arturR18/Fighting-APP` repository, which was empty. It is a working development build with production integration code and release materials. **It is not yet a signed, deployed, validated, or App Store-approved product.** The owner configuration and real-device acceptance steps in [the release checklist](docs/RELEASE_CHECKLIST.md) are required before selling it.

## Run

1. Open `ios/ComboFlow.xcodeproj` in Xcode 26 or later.
2. Select `ComboFlow`, an iPhone simulator, and Run. Drag across a demonstration to see it from any angle. A physical iPhone is necessary for camera recording.
3. To test subscriptions without spending real money, select the separate **ComboFlow-StoreKit** scheme. It uses `ios/ComboFlow.storekit`, including a seven-day trial on every plan. Use Xcode’s StoreKit transaction manager to clear local test transactions for a fresh eligible test customer, then open the paywall. After a trial has been used, switching plans must show regular pricing. The normal scheme uses actual App Store products and does not unlock access when products are unavailable. See the release checklist for live offer setup and sandbox acceptance.
4. For a device, copy `ios/Config.example.xcconfig` to `ios/Config.local.xcconfig`, set your Apple team and registered bundle identifier, and choose automatic signing.
5. Configure Apple sign-in and Supabase using [BACKEND_SETUP.md](docs/BACKEND_SETUP.md). The app shows accounts as unavailable until configured; it never pretends to sign someone in.

Xcode resolves the pinned [WebRTC package](https://github.com/stasel/WebRTC/tree/159.0.0) for live calls and [Google Mobile Ads](https://github.com/googleads/swift-package-manager-google-mobile-ads) with User Messaging Platform for ads and consent. The first build needs internet access. Minimum deployment is iOS 17 on iPhone in portrait orientation.

## Included

- Home has a large Train Now action and shortcuts for Balance, Strength, Mobility and Chair. Each exercise card shows the movement sequence and the muscles involved. The most visible card plays one complete repetition on a loop. Pause previews from the toolbar. Reduce Motion or disabling Auto-Play Video Previews keeps the cards still.
- [**Step by step**](output/screenshots/flo/seated-rows-pull.png) opens each tutorial at the starting position. Tap a numbered step below Flo or use the arrows on the animation. Flo shows the selected action once and holds the end pose. Tap the curved arrow to replay it. When paused, switching steps shows a key pose for the new instruction.
- Tap the sliders to change speed or choose **Full movement** for a continuous loop with a short overview. Tap the magnifying glass to switch between a close-up and a full-body view. The numbered list icon returns you to your previous step with your speed and angle intact. Both modes lead to a separate preparation screen before you open the camera.
- Unlimited free practice, retries, on-device review and history. Free users may see static ads beside Home and exercise library content.
- A native 3D coach with smooth, looping movement, a stable chair for six exercises and a rail for five supported exercises. Drag horizontally to rotate a full 360°, including while paused, or tap the globe to choose the suggested angle, front, either side or back. Each exercise starts at **1× Real time**. Choose 0.25×, 0.5× or 0.75× to slow it down, or 1.25× or 1.5× to speed it up. The controls affect only the demonstration. Reduce Motion starts it paused.
- Brief preparation guidance; silent front-camera recording, countdown, mirrored preview, local Vision body-pose analysis, confidence gating, and concise feedback. The camera shows the full frame. Save video controls local retention.
- Optional live coaching via [GPT-Live-1.2](https://developers.openai.com/api/docs/models/gpt-live-1.2). The app requests permission before sharing live camera and microphone input with OpenAI. The coach responds out loud, with temporary captions. Stop sharing keeps local recording going. Finishing or leaving the set stops sharing. A failed connection falls back to local review.
- Exercise-specific 2D movement checks using Apple Vision on device. **These are experimental observations, not validated exercise-accuracy or safety grades.** They cannot diagnose a condition, assess fall risk, or measure strength. Low visibility or mismatched movement returns an ungraded result.
- Per-exercise history, trends, optional local video replay, export, and deletion. No fabricated training results.
- Optional Sign in with Apple, Keychain-backed session persistence, refresh/revocation handling, Face ID or device-passcode lock, and a window-level privacy cover over sheets and recordings when inactive.
- Optional account-scoped cloud history with RLS, deletion tombstones, paginated sync, encrypted Apple revocation tokens, and in-app account deletion. History sync excludes recordings and coach transcripts.
- StoreKit 2 verified entitlements, purchases, restore, transaction updates, and subscription management.
- Settings, in-app support and legal text, public-hostable legal drafts, privacy manifest, backend migrations, tests, CI, and release documentation.

## Exercise library

| Program | Movements |
| --- | --- |
| Balance | Weight shifts, side steps, side toe taps, forward toe taps, supported knee lifts |
| Strength | Mini squats, heel raises, bicep curls, side leg raises, hamstring curls |
| Mobility | Gentle marching, gentle arm raises, front arm raises, shoulder shrugs |
| Chair | Seated march, knee extensions, sit to stand, seated side bends, seated reaches, seated rows |

The library is a starting set of common movements. The [NHS sitting exercises](https://www.nhs.uk/live-well/exercise/sitting-exercises/) and [strength exercises](https://www.nhs.uk/live-well/exercise/strength-exercises/) informed the selection. Some exercises need a stable chair without wheels or a fixed support. A professional familiar with exercise for older adults should review the animations and cues before public use. The AI can miss movements or suggest an incorrect cue. Neither the AI nor the tracking percentage can establish safety.

## Live coaching

Follow [the backend setup](docs/BACKEND_SETUP.md#optional-live-coaching) to configure Supabase, Apple sign-in, server-side subscription verification and OpenAI. On a physical iPhone with Pro, select an exercise and review the three steps. Sign in with Apple, choose **Camera Coach with Flo** before opening the camera or in the preview and confirm sharing for this set. Tap **Start with Flo**. The app checks for GPT-Live-1.2 before streaming. Speaking is optional. Keep other people out of view. History sync and local video saving are independent choices.

## Free practice and ads

All 20 demonstrations, local camera practice, retries, feedback and history are free. An active StoreKit subscription or eligible trial unlocks Camera Coach and removes ads. Local StoreKit testing can exercise the paywall and ad removal. The live service requires an App Store transaction in the configured environment.

Debug builds use [Google’s AdMob test ads](https://developers.google.com/admob/ios/test-ads). These generate no revenue. A static ad can appear beside Flo on Home and beside every fifth library card starting with the second. At larger text sizes it moves below the content. The player, camera, history and feedback screens stay ad-free. Placements collapse when no ad is available. The app checks StoreKit and Google’s consent status before loading ads. It disables ad personalization and sends no exercise, account or recording data in the request.

Release builds skip ad requests with the supplied demo IDs. See the [release checklist](docs/RELEASE_CHECKLIST.md#free-practice-and-ads) for setup and verification.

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

Camera Coach (Pro) → Supabase checks account and subscription with Apple, exchanges WebRTC offer/answer
                     → during the set, iPhone streams camera + mic directly to OpenAI
                     ← spoken movement cues + temporary captions
```

Local training files have complete iOS file protection and are excluded from backups. Authentication secrets are stored in ThisDeviceOnly Keychain entries. Guest and signed-in histories are kept separate; signing out does not expose another account's local history. See [THREAT_MODEL.md](docs/THREAT_MODEL.md) and [PRIVACY_INVENTORY.md](docs/PRIVACY_INVENTORY.md) for boundaries and remaining validation.

## Artwork and demonstrations

The app renders Flo locally with SceneKit. The same Swift rig drives the home greeting, all 20 demonstrations and the review reel. Run `python3 scripts/assets_render_rig.py --overview` on a Mac with Metal to export the reel, posters and silent card loops. Add `--videos` to render individual 60 fps clips and GIFs. These exports require no API key.

All 20 exercise cards use 4:3 renders. The exporter writes `Media/{id}-preview.png` and `Media/{id}-preview.mp4` with the same framing and starting pose. The six original photos are archived outside the app in `assets/generation/senior/card-photos/`. Earlier videos and their frame posters remain historical assets.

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

Keep ad-hoc signing enabled for simulator builds so the app can access its Keychain. Distribution signing is configured separately.

The Xcode project is committed. After adding source files, regenerate it with `ruby scripts/generate_project.rb` (requires the `xcodeproj` Ruby gem). Backend validation and release-gate commands are documented in the scripts and [BACKEND_SETUP.md](docs/BACKEND_SETUP.md). See [VALIDATION.md](docs/VALIDATION.md) for tested behavior and the acknowledged StoreKitTest issue on iOS 26.3–26.5 simulators.

See [Flo’s expressions and movement close-ups](output/flo-motion-preview.mp4) or [the new seated portrait](output/flo-seated-portrait.png). An earlier version of the model appears in the [previous comparison](output/flo-avatar-comparison.mp4).

Watch the [earlier animation comparison](output/flo-before-and-after.mp4), [playback speeds](output/flo-playback-speeds.mp4) or the [full exercise reel](assets/flo/overview.mp4). Current posters are in `assets/flo/`. The earlier `assets/rigged/` exports, previous store artwork and release archive are historical. Recapture the final signed app for store submission.

## Before launch

Complete [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md), [APP_STORE_METADATA.md](docs/APP_STORE_METADATA.md), and the actual release gate. You still need your verified seller identity, support mailbox, hosted policies, final bundle ID, Apple Developer signing, App Store Connect products and agreements, deployed backend/Apple revocation credentials, TestFlight testing, older-adult exercise professional review, and truthful privacy/age-rating declarations. A software-development degree is not required to call yourself a software developer; Apple's seller identity still needs to be your verified legal individual or entity name.

If this replaces an already published app, preserve that app's bundle identifier, existing purchases, and user history. This scope change retains the app bundle identity, subscription product IDs, and history record format. Existing boxing history remains labeled with its original exercise names; it is not relabeled as senior exercise activity. Inspect and migrate any separately published app's schema and subscription catalog before treating this repository as its update.

The existing `Combo-Flow-Support` website describes different offline data practices. Do not point this new build at that old privacy policy until version-appropriate replacements are published. Legal documents here are drafts requiring operator-specific facts and review for intended launch regions.
