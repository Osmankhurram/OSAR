import { authenticate, exchangeAppleCode, failure, jsonBody, persistAppleToken, response } from "../_shared/security.ts";

Deno.serve(async (req: Request) => {
  try {
    const body = await jsonBody(req);
    const user = await authenticate(req);
    const token = await exchangeAppleCode(user, body.authorization_code);
    await persistAppleToken(user.id, token);
    return response(200, { registered: true });
  } catch (error) { return failure(error); }
});
