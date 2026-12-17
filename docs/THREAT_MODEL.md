# Security and training-risk model

Assets: private camera recordings, fitness history, account identity, auth tokens, Apple authorization, subscriptions, asset-generation API budget, and user trust in feedback.

| Threat | Implemented boundary | Evidence required before production |
|---|---|---|
| Video exposure to developer/AI provider | No video storage bucket/API; camera and Vision run on phone | Device network capture and binary review |
| Unauthorized cloud history access | Auth bearer validation and owner-only Postgres RLS; FK ownership | Two-user RLS suite and deployed smoke test |
| Secret leakage | Client contains only public Supabase config; Apple/KIE/service keys server/tooling only | Secret scan working tree, Git history, app archive |
| Stolen device/session | OS file protection, Keychain, optional local authentication | Locked-device capture/history tests; app-switcher redaction and background lock review |
| Apple token theft | Service-only table plus AES-GCM encryption tied to user ID | Verify restricted grants, backup/secret separation, key rotation procedure |
| Forged deletion request | Auth getUser verification, user derived from JWT, no client-selected user ID | Invalid/expired/deleted JWT rejection; cross-account code rejection |
| Incomplete Apple deletion | Verified token exchange and revoke before hard delete | Real Apple account test and failure/retry test |
| Repeated complimentary exercises | Device-only Keychain ledger; a successful graded result consumes one exercise, duplicate result UUIDs are idempotent, ungraded/interrupted sessions remain retryable; guest use transfers to the first signed-in Apple-subject hash and sign-out does not reset use | Test relaunch, account switching, failed/locked/corrupt storage, and callback replay. This is a local boundary: another device can receive another trial, and local usage is not verified by a backend. A failed persistence write closes access in memory and retries; terminating before a successful write may lose that update. |
| Unverified subscription unlock | StoreKit verified transactions, expiry/revocation handling | Sandbox purchase lifecycle; no debug bypass in release |
| Request abuse | Strict methods, JSON/body-size bounds, input validation | Configure provider/gateway rate limits and alerting |
| Harmful or misleading coaching | Visibility/confidence gates, observable-movement cues, no muscle/force claims | Older-adult exercise professional review and real-device validation dataset |
| Generated motion errors | Original non-user assets, provenance and review | Inspect every generated movement and replace bad mechanics |
| Sync resurrects removed records | Explicit user-controlled backup workflow | Two-device deletion/conflict testing; document until full sync exists |

The complimentary exercise does not initiate a purchase or subscription. Existing seven-day StoreKit introductory offers remain a separate, Apple-managed subscription flow. The local trial ledger contains guest flags, hashed Apple subjects, and completed result IDs; it remains after history/account deletion and must be included in the final retention review.

This is a baseline threat review, not an independent security audit. Remaining operational work includes provider least-privilege access, MFA, recovery contacts, backup retention, incident triage, dependency updates, credential rotation, authorization-code failure recovery, deleted-user backup suppression, and production observability without personal video or secret logging.

Do not expose Supabase service keys through an app configuration file. Do not send user clips to KIE to improve demonstrations. Do not give a score when the body cannot be observed well enough, or call a relative 2D movement measure a medically meaningful percentage of muscle activation.
