# Store listing draft — owner review required

Name: **Combo Flow**

Subtitle: **Move well. Every day.**

Primary category: Health & Fitness. iPhone first. Confirm the final age rating, storefront prices, and declarations against the shipped product.

Promotional text:

> Explore 20 gentle exercises for seniors. Watch Flo demonstrate each move in 3D, try a short set and get feedback on your iPhone.

Description:

> A little movement. A comfortable routine.
>
> Combo Flow brings simple exercises, animated demonstrations, camera practice, and a personal activity log together. Large controls and minimal setup help you get started. Some movements use a sturdy chair or a stable support.
>
> CHOOSE YOUR FOCUS
> Choose Balance, Strength, Mobility or Chair exercises. Try seated marching, knee extensions, sit-to-stand, side steps or arm raises at a comfortable pace.
>
> WATCH THE MOVEMENT
> Follow Flo, your 3D guide, at real speed. Slow down or pause at any point. Drag left or right to turn the view a full 360° and see the movement from the front, sides or back.
>
> GET MOVEMENT FEEDBACK
> Practice any exercise as often as you like for free. Set your phone securely and keep your body in frame. Apple Vision reviews the movement on your iPhone. The tracking percentage shows how often the camera could see you clearly. If the movement is unclear, you’ll see no score.
>
> CAMERA COACH WITH FLO
> With Combo Flow Pro, sign in with Apple to get spoken AI cues as you move. Camera Coach requires an internet connection. With your permission, live video and microphone audio stream to OpenAI during that set. Usage limits apply. You can practice locally without an account. Feedback may be wrong and cannot confirm safe technique or provide a medical assessment.
>
> KEEP YOUR PROGRESS IN VIEW
> Save activity by exercise. Optional account backup stores your results without uploading videos. Export or delete your data using the app's privacy controls.
>
> SUBSCRIPTIONS
> Every Pro plan includes Camera Coach and removes ads. Choose weekly, monthly or annual billing. Target US prices are $15 per week, $30 per month, and $252 per year. Annual saves $108 (30%) compared with twelve $30 monthly payments. Eligible subscribers start with a 7-day free trial, then pay the selected subscription price unless canceled. One introductory offer is available per Apple Account in the Combo Flow Pro subscription group. Local pricing is shown before purchase. Payment is charged to your Apple Account after an eligible trial, or on confirmation if no trial applies. All plans renew automatically. Cancel anytime through Manage subscription in the app or Apple account settings. To avoid the next charge, cancel at least 24 hours before the trial or current billing period ends. Deleting the app or account does not cancel a subscription.
>
> Privacy: {{PRIVACY_URL}}
> Terms: {{TERMS_URL}}
> Support: {{SUPPORT_URL}}

Before publishing, replace target prices with the configured storefront amounts, remove “target,” and verify backup, savings and trial claims. Confirm Camera Coach works with a real signed-in subscription and the production service. Keep within Apple's character limits after localization.

This build has no paid ads. Only Debug builds may show Google AdMob native test ads. Omit the ad-removal claim from public copy if the shipping build has no ads. Before enabling paid ads, verify placement, privacy choices and disclosures against the release build and [Google’s SDK data disclosure](https://developers.google.com/admob/ios/privacy/data-disclosure).

Keywords draft: seniors,exercise,balance,strength,mobility,gentle,fitness,movement,walking,healthy aging

Support URL: `{{SUPPORT_URL}}`
Privacy URL: `{{PRIVACY_URL}}`
Marketing URL, optional: `{{MARKETING_URL}}`
Copyright: `{{YEAR}} {{LEGAL_OPERATOR_NAME}}`

## Review notes template

Combo Flow is an iPhone exercise app for seniors. As a guest, choose any exercise, drag horizontally around the 3D demonstration and try the slow playback control. Confirm a clear exercise space, then practice and retry without a subscription. Apple Vision reviews each silent recording on the device. The file stays on the phone. Optional account backup contains only activity results. The app does not assess fall risk, measure strength, diagnose a condition, or provide a validated movement-accuracy grade.

To review Camera Coach, sign in with Apple and purchase or restore a sandbox Pro subscription. Turn on Camera Coach for this set, allow microphone access and start recording. Supabase checks the signed StoreKit transaction against Apple's subscription status. The app streams camera video and microphone audio to OpenAI for spoken feedback via GPT-Live-1.2. Finishing the set or leaving the camera stops sharing. Progress sync and saving the silent video are independent options. Test local practice as a guest without microphone access.

Camera feedback requires a physical iPhone, camera permission, good lighting, and the relevant body joints in frame. A simulator cannot validate real movement feedback. Results remain ungraded when the movement or visibility is uncertain.

Settings contains Restore Purchases, Manage Subscription, privacy information, support, data export/deletion, Sign in with Apple, and optional local device authentication. In-app account deletion removes cloud history and revokes Apple sign-in authorization. Sign-in is optional for local use. Check reviewer steps and exact labels against the final build.

The Combo Flow Pro group includes `combo.flow.weekly`, `combo.flow.monthly` and `combo.flow.annual`. All grant the same benefits. Preserve these identifiers for existing purchases. Configure a Free / 1 Week introductory offer on each product before release. The local StoreKit configuration includes the requested prices and offers. Configure these separately in App Store Connect. The paywall advertises a trial only when StoreKit confirms both the one-week free offer and customer eligibility. Verify eligible and previously-used-trial accounts, cancellation, paid conversion, restore, and expiry before submission. Provide actual sandbox/review access instructions if required. Never include production secrets or real user credentials here.

Review contact: `{{REVIEW_CONTACT_NAME}}`, `{{REVIEW_CONTACT_EMAIL}}`, `{{REVIEW_CONTACT_PHONE}}`.

## Screenshot sequence

1. Exercise home: “Move well. Every day.”
2. Exercise library: “20 ways to move.”
3. Exercise preview: “Drag to see every side.”
4. Camera practice: “Move at your pace.”
5. Personal log: “Keep your progress in view.”

Use actual screenshots of the current senior exercise build. Prior boxing screenshots and store composites are historical. Do not fabricate results or present generated UI as evidence of shipped functionality. Review the copy in `scripts/assets_store.py` against the current programs before regenerating composites.

## Demonstration release note

All 20 exercise cards show Flo in the corresponding demonstration pose. The player animates the same character with SceneKit. Capture fresh screenshots from the release build.

A qualified professional familiar with older-adult exercise must still review these demonstrations before public release. Do not claim validated technique, injury prevention, clinical benefits, or medical accuracy without evidence. See [asset provenance](ASSET_PROVENANCE.md) for current and historical artwork.
