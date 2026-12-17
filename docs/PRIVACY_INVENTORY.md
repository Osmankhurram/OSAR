# Data inventory and proposed App Store privacy answers

Reviewed against the intended architecture on 13 November 2026. Verify against the final executable and deployed services before publishing. Apple distinguishes on-device processing from data transmitted off device; optional collection still needs the applicable disclosures. [Apple app privacy details](https://developer.apple.com/app-store/app-privacy-details/)

| Data | Where and why | Retention / control | Proposed disclosure if cloud is enabled |
|---|---|---|---|
| Camera frames and training clips | iPhone only, for preview, capture, and Vision movement estimates | Discard after analysis by default; retaining video requires opt-in plus saving the session. Leaving an unsaved review removes it; interrupted-session orphans are cleaned on a later launch. Kept files are excluded from backups. | On-device-only video is not collected by the developer |
| Movement landmarks while analyzing | Memory on iPhone | Discard after result computation | Not collected if they never leave the device |
| Exercise, time, score/metrics, short cues | Protected local history; optional Supabase account history | User deletes rows/account; operator must set backup retention | Fitness data, linked to user, app functionality |
| Supabase user ID, Apple subject | Account creation, secure login, owning history | Until account deletion; restricted provider logs/backups need defined periods | User ID, linked, app functionality |
| Apple-provided email, when requested | Supabase Auth identity record; account support | Minimize requested scopes; until deletion | Email address, linked, app functionality |
| Apple-provided display name | Device Keychain only in this implementation | Until local account deletion/sign-out | Not collected by the developer unless future profile sync sends it |
| Access/refresh tokens | Device Keychain; Supabase Auth; encrypted Apple refresh token on server | Sign-out/local deletion; account deletion revokes Apple authorization | Authentication handling; account data inventory must include this even though labels have no token category |
| Face ID / Touch ID | OS local authentication only | App receives success/failure; no face template | No biometric template collected |
| Complimentary exercise usage | Device-only Keychain: guest-used and guest-transfer flags, SHA-256 hashes of Apple subjects for signed-in usage on this device, and completed result UUIDs for idempotency; no video, scores, or cues in this ledger | Persists across sign-out and history/account deletion; may survive reinstall. Not synced to Supabase or iCloud, or migrated to another device. Operator must review retention/deletion disclosure before release. | On-device only in the current implementation |
| Subscription entitlement | StoreKit / Apple | Apple account purchase controls; app reads verified entitlement | Audit whether any purchase history is sent to your own server; current backend has no entitlement table |
| Support email you send | Operator mailbox/provider | Operator must choose retention, access, deletion process | Customer support content; assess optional disclosure exception against actual process |
| IP addresses and service access logs | Supabase, hosting, email provider as configured | Set a real retention period before launch | Audit provider logs and diagnostics classifications; do not claim none without checking |
| KIE prompts and generated demonstrations | Developer tooling only | Provider account / local assets | No end-user recording or identifier is sent to KIE by this implementation |

There are no ads, tracking SDKs, data-broker integrations, or third-party AI video uploads in this scope. Do not add analytics, crash attachments, remote video processing, or advertising without revisiting consent, policy, labels, and security controls.

The draft hosted privacy page still contains operator/contact/retention placeholders. A selectable cloud feature makes “Data Not Collected” an inaccurate blanket statement. The older public support site's offline-only statement must not be used for this release.

Guest history and each account's local history are separate. Signing in does not upload guest history, and deleting an account does not erase separate guest history. The separate complimentary-exercise ledger is also retained: a completed guest exercise transfers to the first subsequently signed-in Apple identity on this device; a completed signed-in exercise also marks guest access used. Distinct signed-in identities can each receive a local free exercise. This is device-local eligibility, not global one-person enforcement. A server-side entitlement ledger and verified identity would be needed to enforce eligibility across devices.

Exported history leaves the app's protection boundary when the user shares it. Explain that choice at export, avoid embedding bearer credentials or local file paths, and do not automatically attach training clips to support requests.
