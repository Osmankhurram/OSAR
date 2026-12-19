# Accounts, history and live coaching

Local practice works without an account. Supabase handles optional history sync and sign-in. The Camera Coach Edge function checks the signed-in user’s Pro subscription and negotiates a connection to OpenAI for an opted-in set. Camera video and microphone audio travel directly over WebRTC to OpenAI. KIE is used solely for developer asset generation.

## Provisioning

1. Create a Supabase project in an appropriate region. Review the provider agreement, data processing terms, retention, backups, incident response, and transfer arrangements for your launch countries.
2. Install the Supabase CLI and Docker for local integration tests. Run `supabase start`, `supabase db reset`, and `supabase test db` from this repository. These actions operate on the local development stack. The SQL suites in `supabase/tests/` cover account isolation, deletion, and the exercise catalog.
3. Link your intended project with `supabase link --project-ref YOUR_PROJECT_REF`, inspect the target, then run `supabase db push` to apply all pending migrations. Do not point development tests at production.
4. Enable Apple in Supabase Authentication → Providers. Configure the native bundle ID as an allowed client ID. Register the same App ID with Sign in with Apple in Apple Developer. Native Apple authentication uses the hashed nonce for Apple's request and the raw nonce when exchanging the ID token with Supabase. See [Supabase's native Apple guide](https://supabase.com/docs/guides/auth/social-sign-in/auth-apple).
5. Copy `ios/Config.example.xcconfig` to `ios/Config.local.xcconfig`. Use the active project's URL for `SUPABASE_URL` and its publishable key for `SUPABASE_ANON_KEY`. Preserve the URL escaping shown in the example. Xcode does not read the root `.env` file. The public client key requires the supplied RLS policies. Never ship the service-role key, Apple private key, Apple token encryption key, OpenAI key or KIE key in the app.
6. Set server secrets from a local ignored file through `supabase secrets set --env-file PATH_TO_IGNORED_FILE`. Required names: `APPLE_CLIENT_ID` (native bundle ID), `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (PKCS#8 .p8 contents), and `APPLE_TOKEN_ENCRYPTION_KEY` (base64 encoding of 32 cryptographically random bytes). Supabase supplies `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to hosted Edge functions. Store a recoverable encryption key in your secret manager; losing it requires Apple reauthentication for existing users. Rotate by decrypting and reencrypting records before replacing the active key.
7. Deploy `register-apple-revocation` and `delete-account` with `supabase functions deploy register-apple-revocation` and `supabase functions deploy delete-account`. Gateway `verify_jwt` is disabled intentionally: each function calls Auth `getUser` with the actual bearer token before any privileged operation. This supports current asymmetric signing keys and rejects deleted/revoked accounts.
8. Configure Auth rate limits and Edge request limits. Keep request/response body logging disabled. Establish alerts for repeated authentication, revocation, and deletion failures without logging tokens or movement data.

## Optional live coaching

1. Apply all migrations in order, including `202612190001_expanded_exercise_catalog.sql`, `202612190002_live_coach_limits.sql` and `202612190003_live_coach_subscriptions.sql`. The last two add the service-only start counter and account binding.
2. Use a dedicated OpenAI project with access to [GPT-Live-1.2](https://developers.openai.com/api/docs/models/gpt-live-1.2) and available API credits. Set `OPENAI_API_KEY` in Supabase Edge Function secrets using the ignored file method above. Scope the key to Live session creation. Set usage alerts and project limits before testing paid sessions.
3. Set the following server secrets for [Apple’s App Store Server Library](https://github.com/apple/app-store-server-library-node). Keep the signing key out of the app and separate from the Sign in with Apple key.

   | Secret | Value |
   | --- | --- |
   | `APPLE_CLIENT_ID` | Same native bundle ID used for Apple sign-in |
   | `APP_STORE_APP_ID` | Numeric Apple ID of this app in App Store Connect |
   | `APP_STORE_ISSUER_ID`, `APP_STORE_KEY_ID`, `APP_STORE_PRIVATE_KEY` | App Store Connect issuer ID, In-App Purchase key ID and matching PKCS#8 .p8 contents. Literal escaped newlines are accepted. |
   | `APP_STORE_ROOT_CERTIFICATES` | Comma-separated Base64 encodings of the trusted [Apple root certificates](https://www.apple.com/certificateauthority/) in DER format, one continuous string per certificate |
   | `APP_STORE_ENVIRONMENT` | Defaults to `Production`. Use `Sandbox` only on a separate test deployment. Xcode local purchases cannot authorize a call. |

4. Run `supabase functions deploy live-coach` against the intended project. The function checks the Supabase bearer token, linked Apple identity, signed transaction and current subscription status before contacting OpenAI. Verify the app bundle, environment, plan, account and latest transaction match. An active subscription, including an introductory trial, or an Apple billing grace period qualifies. Test expired, refunded, revoked, upgraded and replayed transactions. History sync can remain off.
5. On a physical iPhone, sign in with Apple, activate a matching subscription, enable Camera Coach for a set and allow camera and microphone access. Test both silent practice and spoken questions. Check that the voice refers to the chosen movement and acknowledges an unclear view. Verify that finishing, dismissing, switching accounts or leaving the app ends media sharing. Check local practice with coaching disabled, a missing key, microphone denial, an interrupted connection and an exhausted quota.

Signed-in purchases use the Supabase user UUID as the StoreKit `appAccountToken`. Guest or older transactions without a token bind on first approved use. The database links a hash of the environment, bundle and original transaction ID to one account. The broker does not save the signed transaction or forward it to OpenAI. Keep the full request out of logs. Account deletion removes the database link. A purchase with an existing Apple account token can still require support if the customer creates a new account.

The function passes the [WebRTC offer](https://developers.openai.com/api/docs/guides/voice-webrtc) and an exercise-specific prompt to `POST /v1/live/sessions`. It requests `gpt-live-1.2`, sets [session storage](https://developers.openai.com/api/reference/resources/live/methods/create/) to `false` and permits only `session.close` as a client command. The server controls prompts and tool access. The app receives just the SDP answer, with audio, H.264 video and a data channel. SDP may include network addresses. Keep signaling, captions, prompts, video and audio out of logs. Disabling session storage does not remove provider abuse-monitoring retention. Review [OpenAI data controls](https://developers.openai.com/api/docs/guides/your-data) and disclose the applicable terms before launch.

The phone checks `session.model` in the [`session.started` event](https://developers.openai.com/api/reference/resources/live/primary-websocket#session-started) before it attaches the camera feed or enables the microphone. A missing or different model ends the call and leaves local review available. The live indicator appears only after the phone sends video.

The service-role RPC allows up to 30 attempts per account in an hour starting at the first attempt, with at least ten seconds between attempts. Reservation precedes the Apple status lookup and OpenAI request, so failed checks and upstream failures count. The counter records the account ID, window start, last start and count. This limits session creation. Review call duration, costs and abuse monitoring before rollout.

## Wire contract

| Operation | Request | Result |
|---|---|---|
| Apple login | `POST /auth/v1/token?grant_type=id_token`, public `apikey`, JSON `provider: apple`, `id_token`, `nonce` | Supabase access and rotating refresh token; Keychain storage on device |
| Save/read history | `/rest/v1/training_results`, public `apikey` and bearer access token | Own rows only; RLS also validates inserts and updates |
| Register revocation | `POST /functions/v1/register-apple-revocation`, bearer access token, JSON `authorization_code` | `{registered:true}` after verified Apple identity and encrypted refresh-token storage |
| Camera Coach | `POST /functions/v1/live-coach`, public `apikey`, bearer access token, JSON `{"technique_id":"march","sdp":"<offer>","store_transaction":"<StoreKit JWS>"}` up to 64 KiB, including up to 16 KiB for the JWS | `200 {"sdp":"<answer>"}` on success. `403` indicates a missing linked Apple identity or rejected subscription, `429` a rate limit, `503` a setup, Apple service or database problem and `502` an OpenAI failure. |
| Delete account | `POST /functions/v1/delete-account`, bearer access token, JSON `{}` or fresh `authorization_code` | `{deleted:true}` only after Apple token revocation and hard delete |

The history schema is `id`, `user_id`, `technique_id`, `created_at`, nullable `score`, `cues` array, `metrics` array, and `analysis_note`. It deliberately has no video/blob/filename column. The client must not serialize local recording filenames into metrics or free text.

Native Apple authorization codes are single-use and short-lived: register the code immediately after exchanging the identity token with Supabase. The server verifies Apple's signed ID token and checks its subject against the authenticated Supabase user's Apple identity before storing the refresh token. AES-256-GCM binds ciphertext to the user ID. Only the service role can access the ciphertext table.

## Deletion and recovery

Apple-connected accounts revoke authorization before deletion. If token registration was missed, deletion returns `409 apple_reauthentication_required`; the app should request a fresh Apple authorization and retry with its code. Misconfigured secrets return `503 service_not_configured`. Other upstream errors return bounded public codes without sensitive details. A failed deletion must never display a success state. See [Apple's account deletion requirements](https://developer.apple.com/support/offering-account-deletion-in-your-app/) and [token revocation API](https://developer.apple.com/documentation/signinwithapplerestapi/revoke-tokens).

Deleting an Auth user cascades the profile, training rows, live coaching counter, subscription binding and encrypted Apple token. The app clears local history, clips and Keychain credentials after confirmation of server success. Users manage subscriptions separately in the App Store. Confirm provider retention for backups and access logs before launch. Verify restoration procedures never resurrect deleted accounts into active service.

## Validation required before launch

- Run `deno check supabase/functions/*/index.ts` and `deno test supabase/functions/` for request validation and mocked coach exchanges. Run `supabase test db` on the local stack for RLS and rate limits.
- With two real Apple sandbox accounts, verify native login, token registration, refresh after expiry, reinstall, sign-out/account switching, and Sign in with Apple revocation.
- Delete an account and independently inspect Auth, history, profile, and token tables. Retry a stale JWT and verify rejection. Test Apple outage and missing secrets: neither may falsely report success.
- Test history import/export, offline edits, pagination, duplicate IDs, and deletion propagation across two devices. Deletion tombstones prevent stale upserts from recreating deleted session IDs. The client must fetch every tombstone page and remove matching local records. Do not advertise continuous background synchronization; backup is user-controlled.
- Confirm no video bytes reach Supabase, KIE, logs, or crash reports using a network capture on a physical device.

This backend source is deployable infrastructure, not evidence that a live Supabase project or Apple provider is configured.

## Deletion tombstones

`training_result_deletions(id,user_id,deleted_at)` is readable only by its owner and writable only by database triggers/service role. Deleting a result records a tombstone; stale inserts/updates for the same UUID are ignored. Clients must fetch tombstones with pagination and remove matching local records before merging cloud history. The records live until account deletion so an old offline device cannot recreate deleted content. Account deletion cascades tombstones too.

## Senior exercise catalog update

Apply `202611130001_senior_exercise_catalog.sql` followed by `202612190001_expanded_exercise_catalog.sql` before releasing the expanded library. Together these accept all 20 current IDs and the six legacy boxing IDs. They leave existing rows, RLS, tombstones and the history wire contract unchanged. Without both migrations, cloud sync will reject some exercises.

The local database check seeds legacy history before both catalog migrations and verifies all 20 exercises, retained legacy data, rejection of unsupported IDs, owner isolation, tombstones and account-deletion cascades.

```sh
COMBO_FLOW_SQL_TOOLS=/tmp/combo-flow-sql-check node scripts/release_database_check.mjs
```
