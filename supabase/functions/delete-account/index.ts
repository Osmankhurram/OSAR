import { adminClient, authenticate, exchangeAppleCode, failure, jsonBody, persistAppleToken, response, revokeAppleToken, storedAppleToken } from "../_shared/security.ts";

Deno.serve(async (req: Request) => {
  try {
    const body = await jsonBody(req);
    const user = await authenticate(req);
    if (user.identities?.some((identity) => identity.provider === "apple")) {
      // A fresh code repairs accounts whose initial token-registration request
      // failed. Persist first so a transient deletion error can be retried.
      if (body.authorization_code) {
        const token = await exchangeAppleCode(user, body.authorization_code);
        await persistAppleToken(user.id, token);
      }
      await revokeAppleToken(await storedAppleToken(user.id));
    }
    // Hard delete. Foreign keys cascade profile, history, and encrypted token.
    const { error } = await adminClient().auth.admin.deleteUser(user.id, false);
    if (error) return response(503, { error: "account_deletion_unavailable" });
    return response(200, { deleted: true });
  } catch (error) { return failure(error); }
});
