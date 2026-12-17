# Private account and history service

The app works locally without an account. Optional cloud history uses Supabase Auth, Postgres, and two Edge functions. Videos and camera frames are never sent to this service. KIE is used by the developer's asset-generation scripts, not to analyze users.

## Provisioning

1. Create a Supabase project in an appropriate region. Review the provider agreement, data processing terms, retention, backups, incident response, and transfer arrangements for your launch countries.
2. Install the Supabase CLI and Docker for local integration tests. Run `supabase start`, `supabase db reset`, and `supabase test db` from this repository. These actions operate on the local development stack. The SQL suites in `supabase/tests/` cover account isolation, deletion, and the exercise catalog.
3. Link your intended project with `supabase link --project-ref YOUR_PROJECT_REF`, inspect the target, then run `supabase db push` to apply all pending migrations. Do not point development tests at production.
4. Enable Apple in Supabase Authentication → Providers. Configure the native bundle ID as an allowed client ID. Register the same App ID with Sign in with Apple in Apple Developer. Native Apple authentication uses the hashed nonce for Apple's request and the raw nonce when exchanging the ID token with Supabase. See [Supabase's native Apple guide](https://supabase.com/docs/guides/auth/social-sign-in/auth-apple).
5. Fill the app's `SUPABASE_URL` and `SUPABASE_ANON_KEY` build configuration. The public client key is safe only with the supplied RLS policies. Never ship the service-role key, Apple private key, Apple token encryption key, or KIE key in the app.
6. Set server secrets from a local ignored file through `supabase secrets set --env-file PATH_TO_IGNORED_FILE`. Required names: `APPLE_CLIENT_ID` (native bundle ID), `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (PKCS#8 .p8 contents), and `APPLE_TOKEN_ENCRYPTION_KEY` (base64 encoding of 32 cryptographically random bytes). Supabase supplies `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to hosted Edge functions. Store a recoverable encryption key in your secret manager; losing it requires Apple reauthentication for existing users. Rotate by decrypting and reencrypting records before replacing the active key.
7. Deploy `register-apple-revocation` and `delete-account` with `supabase functions deploy register-apple-revocation` and `supabase functions deploy delete-account`. Gateway `verify_jwt` is disabled intentionally: each function calls Auth `getUser` with the actual bearer token before any privileged operation. This supports current asymmetric signing keys and rejects deleted/revoked accounts.
8. Configure Auth rate limits and Edge request limits. Keep request/response body logging disabled. Establish alerts for repeated authentication, revocation, and deletion failures without logging tokens or movement data.

## Wire contract

| Operation | Request | Result |
|---|---|---|
| Apple login | `POST /auth/v1/token?grant_type=id_token`, public `apikey`, JSON `provider: apple`, `id_token`, `nonce` | Supabase access and rotating refresh token; Keychain storage on device |
| Save/read history | `/rest/v1/training_results`, public `apikey` and bearer access token | Own rows only; RLS also validates inserts and updates |
| Register revocation | `POST /functions/v1/register-apple-revocation`, bearer access token, JSON `authorization_code` | `{registered:true}` after verified Apple identity and encrypted refresh-token storage |
| Delete account | `POST /functions/v1/delete-account`, bearer access token, JSON `{}` or fresh `authorization_code` | `{deleted:true}` only after Apple token revocation and hard delete |

The history schema is `id`, `user_id`, `technique_id`, `created_at`, nullable `score`, `cues` array, `metrics` array, and `analysis_note`. It deliberately has no video/blob/filename column. The client must not serialize local recording filenames into metrics or free text.

Native Apple authorization codes are single-use and short-lived: register the code immediately after exchanging the identity token with Supabase. The server verifies Apple's signed ID token and checks its subject against the authenticated Supabase user's Apple identity before storing the refresh token. AES-256-GCM binds ciphertext to the user ID. Only the service role can access the ciphertext table.

## Deletion and recovery

Apple-connected accounts revoke authorization before deletion. If token registration was missed, deletion returns `409 apple_reauthentication_required`; the app should request a fresh Apple authorization and retry with its code. Misconfigured secrets return `503 service_not_configured`. Other upstream errors return bounded public codes without sensitive details. A failed deletion must never display a success state. See [Apple's account deletion requirements](https://developer.apple.com/support/offering-account-deletion-in-your-app/) and [token revocation API](https://developer.apple.com/documentation/signinwithapplerestapi/revoke-tokens).

Deleting an Auth user cascades the profile, training rows, and encrypted Apple token. The app also clears local history, clips, and Keychain credentials after confirmation of server success. Deletion does not cancel an App Store subscription: the interface must separately open Apple's subscription management. Cloud backups and provider access logs are subject to the operator's configured retention; finalize and disclose those periods before launch. Verify restoration procedures never resurrect deleted accounts into active service.

## Validation required before launch

- Run RLS tests against the local stack; prove anonymous access and cross-user read/write/delete fail.
- With two real Apple sandbox accounts, verify native login, token registration, refresh after expiry, reinstall, sign-out/account switching, and Sign in with Apple revocation.
- Delete an account and independently inspect Auth, history, profile, and token tables. Retry a stale JWT and verify rejection. Test Apple outage and missing secrets: neither may falsely report success.
- Test history import/export, offline edits, pagination, duplicate IDs, and deletion propagation across two devices. Deletion tombstones prevent stale upserts from recreating deleted session IDs. The client must fetch every tombstone page and remove matching local records. Do not advertise continuous background synchronization; backup is user-controlled.
- Confirm no video bytes reach Supabase, KIE, logs, or crash reports using a network capture on a physical device.

This backend source is deployable infrastructure, not evidence that a live Supabase project or Apple provider is configured.

## Deletion tombstones

`training_result_deletions(id,user_id,deleted_at)` is readable only by its owner and writable only by database triggers/service role. Deleting a result records a tombstone; stale inserts/updates for the same UUID are ignored. Clients must fetch tombstones with pagination and remove matching local records before merging cloud history. The records live until account deletion so an old offline device cannot recreate deleted content. Account deletion cascades tombstones too.

## Senior exercise catalog update

Apply `202611130001_senior_exercise_catalog.sql` to the intended Supabase project before releasing this app update. It expands the `training_results.technique_id` constraint to accept `weight-shift`, `side-step`, `mini-squat`, `heel-raise`, `march`, and `arm-raise`. The original six boxing IDs remain accepted, so historical rows and older clients retain their original identifiers. No history rows are rewritten or deleted; RLS, account isolation, tombstones, and the wire contract remain unchanged. Without this migration, the server will reject new senior exercise results during cloud sync.

The local database check applies the first two migrations, inserts legacy history, then applies the catalog migration. It verifies all six new IDs, retained legacy data, rejection of unsupported IDs, owner isolation, deletion tombstones, and account-deletion cascades:

```sh
COMBO_FLOW_SQL_TOOLS=/tmp/combo-flow-sql-check node scripts/release_database_check.mjs
```
