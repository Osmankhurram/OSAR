import { createClient, type User } from "npm:@supabase/supabase-js@2.95.3";
import { createRemoteJWKSet, importPKCS8, jwtVerify, SignJWT } from "npm:jose@6.1.3";

export class RequestError extends Error {
  constructor(public status: number, public code: string) { super(code); }
}

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new RequestError(503, "service_not_configured");
  return value;
}

export function response(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

export function failure(error: unknown): Response {
  // Never return upstream payloads, bearer tokens, authorization codes, or PII.
  if (error instanceof RequestError) return response(error.status, { error: error.code });
  return response(500, { error: "request_failed" });
}

export async function jsonBody(req: Request, byteLimit = 8192): Promise<Record<string, unknown>> {
  if (req.method !== "POST") throw new RequestError(405, "method_not_allowed");
  if (!(req.headers.get("Content-Type") ?? "").startsWith("application/json")) {
    throw new RequestError(415, "json_required");
  }
  const reader = req.body?.getReader();
  if (!reader) return {};
  const chunks: Uint8Array[] = [];
  let count = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    count += value.length;
    if (count > byteLimit) { await reader.cancel(); throw new RequestError(413, "request_too_large"); }
    chunks.push(value);
  }
  const bytes = new Uint8Array(count);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
  try {
    const body = JSON.parse(new TextDecoder().decode(bytes));
    if (!body || typeof body !== "object" || Array.isArray(body)) throw new Error();
    return body;
  } catch { throw new RequestError(400, "invalid_json"); }
}

export function adminClient() {
  return createClient(required("SUPABASE_URL"), required("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

export async function authenticate(req: Request): Promise<User> {
  const header = req.headers.get("Authorization") ?? "";
  if (!header.startsWith("Bearer ") || header.length > 8192) throw new RequestError(401, "unauthorized");
  const { data, error } = await adminClient().auth.getUser(header.slice(7));
  if (error || !data.user) throw new RequestError(401, "unauthorized");
  return data.user;
}

async function appleClientSecret(): Promise<string> {
  const clientID = required("APPLE_CLIENT_ID");
  const key = await importPKCS8(required("APPLE_PRIVATE_KEY").replace(/\\n/g, "\n"), "ES256");
  return new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: required("APPLE_KEY_ID") })
    .setIssuer(required("APPLE_TEAM_ID"))
    .setSubject(clientID)
    .setAudience("https://appleid.apple.com")
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(key);
}

const appleJWKS = createRemoteJWKSet(new URL("https://appleid.apple.com/auth/keys"));

export async function exchangeAppleCode(user: User, code: unknown): Promise<string> {
  if (typeof code !== "string" || code.length < 10 || code.length > 4096) {
    throw new RequestError(400, "authorization_code_required");
  }
  const tokenResponse = await fetch("https://appleid.apple.com/auth/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: required("APPLE_CLIENT_ID"),
      client_secret: await appleClientSecret(),
      grant_type: "authorization_code",
      code,
    }),
    signal: AbortSignal.timeout(15000),
  });
  if (!tokenResponse.ok) throw new RequestError(409, "apple_reauthentication_required");
  const tokens = await tokenResponse.json();
  if (typeof tokens.id_token !== "string" || typeof tokens.refresh_token !== "string") {
    throw new RequestError(502, "apple_token_exchange_failed");
  }
  const { payload } = await jwtVerify(tokens.id_token, appleJWKS, {
    issuer: "https://appleid.apple.com",
    audience: required("APPLE_CLIENT_ID"),
    algorithms: ["RS256"],
  });
  const identity = user.identities?.find((item) => item.provider === "apple");
  const subject = identity?.identity_data?.sub ?? identity?.id;
  if (!subject || payload.sub !== subject) throw new RequestError(403, "apple_identity_mismatch");
  return tokens.refresh_token;
}

function bytesToBase64(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes));
}

function encryptionKey(): Promise<CryptoKey> {
  let decoded: Uint8Array<ArrayBuffer>;
  try { decoded = Uint8Array.from(atob(required("APPLE_TOKEN_ENCRYPTION_KEY")), (c) => c.charCodeAt(0)); }
  catch { throw new RequestError(503, "service_not_configured"); }
  if (decoded.length !== 32) throw new RequestError(503, "service_not_configured");
  return crypto.subtle.importKey("raw", decoded, "AES-GCM", false, ["encrypt", "decrypt"]);
}

export async function persistAppleToken(userID: string, token: string): Promise<void> {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const encrypted = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: new TextEncoder().encode(userID) }, await encryptionKey(), new TextEncoder().encode(token));
  const ciphertext = `v1.${bytesToBase64(iv)}.${bytesToBase64(new Uint8Array(encrypted))}`;
  const { error } = await adminClient().from("apple_credentials").upsert({ user_id: userID, encrypted_refresh_token: ciphertext, updated_at: new Date().toISOString() });
  if (error) throw new RequestError(503, "token_storage_failed");
}

export async function storedAppleToken(userID: string): Promise<string> {
  const { data, error } = await adminClient().from("apple_credentials").select("encrypted_refresh_token").eq("user_id", userID).maybeSingle();
  if (error) throw new RequestError(503, "token_storage_unavailable");
  if (!data) throw new RequestError(409, "apple_reauthentication_required");
  const [version, nonce, ciphertext] = data.encrypted_refresh_token.split(".");
  if (version !== "v1" || !nonce || !ciphertext) throw new RequestError(503, "token_storage_unavailable");
  const plaintext = await crypto.subtle.decrypt({ name: "AES-GCM", iv: Uint8Array.from(atob(nonce), (c) => c.charCodeAt(0)), additionalData: new TextEncoder().encode(userID) }, await encryptionKey(), Uint8Array.from(atob(ciphertext), (c) => c.charCodeAt(0)));
  return new TextDecoder().decode(plaintext);
}

export async function revokeAppleToken(token: string): Promise<void> {
  const result = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: required("APPLE_CLIENT_ID"), client_secret: await appleClientSecret(), token, token_type_hint: "refresh_token" }),
    signal: AbortSignal.timeout(15000),
  });
  if (!result.ok) throw new RequestError(503, "apple_revocation_unavailable");
}
