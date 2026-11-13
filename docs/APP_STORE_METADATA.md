# Store listing draft — owner review required

Name: **Combo Flow**

Subtitle: **Watch. Practice. Improve.**

Primary category: Health & Fitness. Confirm suitability against the shipped product and App Store declarations. iPhone first; USD base storefront pricing confirmed by the owner.

Promotional text:

> Build a better boxing practice. Preview a movement, record your round, and keep your next improvement in focus.

Description:

> One movement. One clear next step.
>
> Combo Flow brings technique demonstrations, camera practice, and a personal training log into one focused routine.
>
> WATCH THE MOVEMENT
> Explore jabs, crosses, hooks, and combinations in a black-and-yellow technique library. Preview the demonstration before you train.
>
> PRACTICE ON CAMERA
> Set your phone down, fit your body in frame, and record a short round. Camera-based movement estimates are processed on your iPhone. Your training videos are not uploaded to our servers.
>
> KEEP THE NEXT CUE SIMPLE
> Review short observations about visible movement. When the camera cannot see enough, Combo Flow asks you to try again instead of inventing a score. Feedback is a fitness aid, not medical advice or a replacement for a qualified boxing coach.
>
> SEE YOUR PRACTICE HISTORY
> Keep results by technique. Optional account backup stores your training results without uploading your videos. Use the app's privacy controls to export or delete your data.
>
> SUBSCRIPTIONS
> Combo Flow Pro offers weekly, monthly, and annual subscriptions. In the US, target prices are $10 per week for “1 week cap,” $15 per month, and $126 per year. Eligible subscribers start any plan with a 7-day free trial, then pay the selected subscription price unless canceled. One introductory offer is available per Apple Account in the Combo Flow Pro subscription group. The weekly plan renews every week after any trial. The annual plan saves 30% compared with twelve $15 monthly payments. Local pricing is shown before purchase. Payment is charged to your Apple account after an eligible trial, or on confirmation if no trial applies. Subscriptions renew automatically. Cancel anytime in the app’s Manage subscription option or your Apple account settings. To avoid the next charge, cancel at least 24 hours before the trial or current billing period ends. Deleting the app or account does not cancel a subscription.
>
> Privacy: {{PRIVACY_URL}}
> Terms: {{TERMS_URL}}
> Support: {{SUPPORT_URL}}

Before publishing: replace target prices with the actual approved storefront amounts, remove “target,” and ensure backup/savings statements match live functionality. Do not advertise the free trial or cloud backup until each is configured and tested in the released service. Keep under Apple's character limit after localization.

Keywords draft: boxing,shadowboxing,technique,training,combo,jab,cross,hook,practice,fitness

Support URL: `{{SUPPORT_URL}}`
Privacy URL: `{{PRIVACY_URL}}`
Marketing URL, optional: `{{MARKETING_URL}}`
Copyright: `{{YEAR}} {{LEGAL_OPERATOR_NAME}}`

## Review notes template

Combo Flow is an iPhone boxing practice app. Start at Train, choose a technique, preview the demonstration, then enter camera practice. Camera analysis runs on device using Apple Vision. Recordings are stored locally; the optional account feature backs up only training results. The app does not measure muscle activation, force, or diagnose a condition.

Camera feedback requires a physical iPhone, camera permission, a well-lit space, and the user's body in frame. A simulator cannot validate camera grading. When visibility is inadequate, results remain ungraded.

Settings contains Restore Purchases, Manage Subscription, privacy information, support, data export/deletion, Sign in with Apple, and optional local device authentication. In-app account deletion removes cloud history and revokes Apple sign-in authorization. Sign-in is optional for local use. Reviewer steps and exact labels must be checked against the final build.

Subscription group: Combo Flow Pro. Weekly: `combo.flow.weekly`; monthly: `combo.flow.monthly`; annual: `combo.flow.annual`. All provide the same entitlement. Configure a Free / 1 Week introductory offer on each product before release. The local StoreKit configuration includes these offers; live App Store Connect setup is still required. The paywall only advertises the trial when StoreKit confirms both the one-week free offer and customer eligibility. Verify eligible and previously-used-trial accounts, cancellation, paid conversion, and expiry before submission. Provide the actual sandbox/review access instructions and account if required by Apple; never include production secrets or real user credentials here.

Review contact: `{{REVIEW_CONTACT_NAME}}`, `{{REVIEW_CONTACT_EMAIL}}`, `{{REVIEW_CONTACT_PHONE}}`.

## Screenshot sequence

1. Train home: “Make every move count.”
2. Technique library: “Find your next combination.”
3. Technique preview: “See it. Then feel it.”
4. Camera practice: “A focused round. A clear next cue.”
5. Personal log: “Keep your progress in view.”

Use screenshots of this build. Label any illustrative sample history clearly. Generated background art is decorative; do not use generated screens as evidence of functioning app UI or show an unsupported hip-activation percentage.

## Demonstration release note

The app uses deterministic native 3D motion for controllable previews. Generated KIE video outputs are concept assets pending movement-quality review; do not describe them as validated coaching demonstrations or replace native motion with them until reviewed. Nano Banana 2 artwork may be used as promotional decoration alongside real app screenshots.
