# Security and training-risk model

Protected assets include camera recordings, live audio and video, fitness history, account identity, auth tokens, Apple authorization, subscriptions, coaching and asset-generation API budgets, and user trust in feedback.

| Threat | Implemented boundary | Evidence required before production |
|---|---|---|
| Unintended camera or microphone sharing | Local Vision uses a silent recording. Signed-in opt-in enables direct WebRTC media to OpenAI for the set. The Supabase broker handles signaling. | Verify no media during preview, countdown or local-only sets. Test stopping, retries, interruptions and backgrounding on a physical device. |
| Capture of bystanders and private conversations | Per-set sharing choice and privacy guidance. No saved microphone track or transcript in the app. | Verify visible sharing status and accessible stop control. Test in situations where other people enter the frame. |
| Retention of coaching content and connection details | Broker requests disabled session storage and has no media bucket. Quota table contains an account ID, times and count. Provider abuse monitoring may still retain content. | Confirm [provider retention](PRIVACY_INVENTORY.md), inspect logs for addresses, SDP, captions and credentials, and test account deletion. |
| Unauthorized cloud history access | Auth bearer validation and owner-only Postgres RLS; FK ownership | Two-user RLS suite and deployed smoke test |
| Secret leakage | Client contains only public Supabase config; Apple, KIE, OpenAI and service keys restricted to server or tooling | Secret scan working tree, Git history, app archive |
| Stolen device/session | OS file protection, Keychain, optional local authentication | Locked-device capture/history tests; app-switcher redaction and background lock review |
| Apple token theft | Service-only table plus AES-GCM encryption tied to user ID | Verify restricted grants, backup/secret separation, key rotation procedure |
| Forged deletion request | Auth getUser verification, user derived from JWT, no client-selected user ID | Invalid/expired/deleted JWT rejection; cross-account code rejection |
| Incomplete Apple deletion | Verified token exchange and revoke before hard delete | Real Apple account test and failure/retry test |
| Advertising exposure | StoreKit entitlement resolution and Google consent checks precede ad requests. Static native placements are limited to Home and the library. Requests exclude exercise data and account identifiers, with ad personalization disabled. | Inspect SDK traffic, test privacy choices, ensure no loads on Pro, check ad disclosure, reporting and accidental taps. |
| Unverified subscription unlock | StoreKit verifies current entitlements locally. The broker verifies signed transactions, active or grace status, account binding and the latest transaction with Apple before starting a session. | Test sandbox lifecycle, token mismatch, replay across users and account deletion. Keep production and sandbox separate. |
| Request abuse and unexpected OpenAI costs | Broker authenticates an Apple-linked user, validates the offer and exercise, fixes the model and limits coaching attempts per account. Only the close event is allowed from the client. | Check provider budgets and alerts. Evaluate duration controls separately from session creation limits. |
| Harmful or misleading coaching | Local results use visibility and confidence gates. Separately, the live coach is prompted to acknowledge uncertainty, avoid medical claims, decline unrelated requests and avoid unsafe advice. | Review with an older-adult exercise professional. Test occlusions, poor lighting, multiple people, misleading instructions in the scene and requests for safety guarantees. Prompts cannot guarantee behavior. |
| Incorrect demonstration | Native 3D rig and exercise-specific motion paths | Review all 20 movements, viewing angles, foot placement, support and chair contact with an exercise professional. |
| Sync resurrects removed records | Explicit user-controlled backup workflow | Two-device deletion/conflict testing; document until full sync exists |

Local practice is unlimited. The app no longer reads or writes the previous free-exercise ledger. Review any old Keychain entries when upgrading existing installs. Pro uses Apple's subscription lifecycle, including the seven-day introductory offers for eligible users.

This is a baseline threat review, not an independent security audit. Remaining operational work includes provider least-privilege access, MFA, recovery contacts, backup retention, incident triage, dependency updates, credential rotation, authorization-code failure recovery, deleted-user backup suppression, and production observability without personal video or secret logging.

Do not expose OpenAI or Supabase service keys through an app configuration file. Do not send user clips to KIE to improve demonstrations. Do not give a score when the body cannot be observed well enough, or call a relative 2D movement measure a medically meaningful percentage of muscle activation.
