# Store listing draft — owner review required

Name: **Combo Flow**

Subtitle: **Move well. Every day.**

Primary category: Health & Fitness. iPhone first. Confirm the final age rating, storefront prices, and declarations against the shipped product.

Promotional text:

> Gentle exercise for seniors, at your pace. Explore balance, strength, and mobility with clear animated demonstrations and on-device movement feedback.

Description:

> A little movement. A comfortable routine.
>
> Combo Flow brings simple exercises, animated demonstrations, camera practice, and a personal activity log together. Large controls and minimal setup help you get started. No exercise equipment is required.
>
> CHOOSE YOUR FOCUS
> Explore Balance, Strength, and Mobility programs. Practice weight shifts, side steps, mini squats, heel raises, marching, and arm raises. Choose a comfortable range and pace; keep stable support nearby if needed.
>
> WATCH THE MOVEMENT
> Follow a clear, faceless 3D demonstrator and read one large-text instruction at a time. Use Next and Previous at your own pace, pause the demonstration, then practice a short set. Choose any exercise for your first complete session with feedback, free without payment or a subscription. Poor tracking or an interrupted recording does not use the free exercise. Further completed exercises require Pro access.
>
> GET MOVEMENT FEEDBACK
> Set your phone securely and keep your body in frame. Apple Vision processes camera movement on your iPhone. Review short observations about visible movement; when visibility is insufficient, the result stays ungraded. Feedback is an experimental fitness aid, not a medical assessment or a validated accuracy or safety grade. Videos are not uploaded to our servers.
>
> KEEP YOUR PROGRESS IN VIEW
> Save activity by exercise. Optional account backup stores your results without uploading videos. Export or delete your data using the app's privacy controls.
>
> SUBSCRIPTIONS
> The complimentary exercise does not start a subscription or require cancellation. Combo Flow Pro separately offers weekly, monthly, and annual plans with the same access. Target US prices are $15 per week, $30 per month, and $252 per year. Annual saves $108 (30%) compared with twelve $30 monthly payments. Eligible subscribers start with a 7-day free trial, then pay the selected subscription price unless canceled. One introductory offer is available per Apple Account in the Combo Flow Pro subscription group. Local pricing is shown before purchase. Payment is charged to your Apple Account after an eligible trial, or on confirmation if no trial applies. All plans renew automatically. Cancel anytime through Manage subscription in the app or Apple account settings. To avoid the next charge, cancel at least 24 hours before the trial or current billing period ends. Deleting the app or account does not cancel a subscription.
>
> Privacy: {{PRIVACY_URL}}
> Terms: {{TERMS_URL}}
> Support: {{SUPPORT_URL}}

Before publishing: replace target prices with the actual configured storefront amounts, remove “target,” and ensure backup, savings, trial, and feature statements match the live service. Local StoreKit configuration does not publish App Store Connect prices or offers. Keep within Apple's character limits after localization.

Keywords draft: seniors,exercise,balance,strength,mobility,gentle,fitness,movement,walking,healthy aging

Support URL: `{{SUPPORT_URL}}`
Privacy URL: `{{PRIVACY_URL}}`
Marketing URL, optional: `{{MARKETING_URL}}`
Copyright: `{{YEAR}} {{LEGAL_OPERATOR_NAME}}`

## Review notes template

Combo Flow is an iPhone exercise app for seniors. Choose an exercise, preview its animated demonstration, confirm a clear exercise space, and enter camera practice. One complete exercise with usable feedback can be tried free, choosing any exercise; no payment or subscription is required. The complimentary exercise is consumed only when analysis produces a graded result. Ungraded or interrupted sessions can be retried. Guest usage is local to the iPhone; signed-in usage is keyed to a hash of the Apple subject on that device, with completed result UUIDs retained for idempotency. Sign-in after a guest exercise does not award another free exercise. This build does not enforce one trial per person across devices. Camera analysis runs on device using Apple Vision. Recordings stay local; optional account backup contains only activity results. The app does not assess fall risk, measure strength, diagnose a condition, or provide a validated movement-accuracy grade.

Camera feedback requires a physical iPhone, camera permission, good lighting, and the relevant body joints in frame. A simulator cannot validate real movement feedback. Results remain ungraded when the movement or visibility is uncertain.

Settings contains Restore Purchases, Manage Subscription, privacy information, support, data export/deletion, Sign in with Apple, and optional local device authentication. In-app account deletion removes cloud history and revokes Apple sign-in authorization. Sign-in is optional for local use. Check reviewer steps and exact labels against the final build.

The no-payment exercise is separate from the existing seven-day subscription introductory offers. Subscription group: Combo Flow Pro. Weekly: `combo.flow.weekly`; monthly: `combo.flow.monthly`; annual: `combo.flow.annual`. All provide the same entitlement. Preserve these identifiers for existing purchases. Configure a Free / 1 Week introductory offer on each product before release. The local StoreKit configuration includes the requested prices and offers; live App Store Connect setup is still required. The paywall advertises a trial only when StoreKit confirms both the one-week free offer and customer eligibility. Verify eligible and previously-used-trial accounts, cancellation, paid conversion, restore, and expiry before submission. Provide actual sandbox/review access instructions if required; never include production secrets or real user credentials here.

Review contact: `{{REVIEW_CONTACT_NAME}}`, `{{REVIEW_CONTACT_EMAIL}}`, `{{REVIEW_CONTACT_PHONE}}`.

## Screenshot sequence

1. Exercise home: “Move well. Every day.”
2. Exercise library: “Balance. Strength. Mobility.”
3. Exercise preview: “Watch. Pause. Practice.”
4. Camera practice: “Move at your pace.”
5. Personal log: “Keep your progress in view.”

Use actual screenshots of the current senior exercise build. Prior boxing screenshots and store composites are historical. Do not fabricate results or present generated UI as evidence of shipped functionality. Regenerate composites using `scripts/assets_store.py`; it uses a neutral background and current exercise copy.

## Demonstration release note

The current development build includes six reviewed KIE-derived exercise videos with matching posters, light studio backgrounds, and full-body framing. Five use complete Grok Imagine 1.5 outputs; mini squats use a smoothly retimed shallow segment and reversed return from a KIE output, excluding its later deep squat. Weight shifts and side steps use reviewed pose keyframes to preserve planted feet and prevent leg crossing. Bundled videos are silent 1280×720 at 24 fps; the native rig remains a fallback. Earlier rejected, superseded, and failed generation attempts are excluded from normal playback.

A qualified professional familiar with older-adult exercise must still review these demonstrations before public release. Do not claim validated technique, injury prevention, clinical benefits, or medical accuracy without evidence. See ASSET_PROVENANCE.md for exact models, source processing, review notes, and generation spend.
