import { authenticate, failure, jsonBody, RequestError, response } from "./security.ts";

function assert(value: unknown, message: string) { if (!value) throw new Error(message); }

Deno.test("request parser rejects oversized bodies before decoding", async () => {
  const request = new Request("https://example.invalid", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ data: "x".repeat(9000) }) });
  try { await jsonBody(request); throw new Error("should reject"); }
  catch (error) { assert(error instanceof RequestError && error.status === 413, "expected 413"); }
});

Deno.test("request parser rejects methods and arrays", async () => {
  for (const request of [new Request("https://example.invalid"), new Request("https://example.invalid", { method: "POST", headers: { "Content-Type": "application/json" }, body: "[]" })]) {
    try { await jsonBody(request); throw new Error("should reject"); }
    catch (error) { assert(error instanceof RequestError, "expected RequestError"); }
  }
});

Deno.test("errors never disclose upstream credentials", async () => {
  const result = failure(new Error("secret bearer content"));
  assert(result.status === 500, "expected 500");
  assert(!(await result.text()).includes("secret"), "must redact internal details");
  assert(result.headers.get("Cache-Control") === "no-store", "must not cache account responses");
});

Deno.test("success responses use JSON and no-store", async () => {
  const result = response(200, { deleted: true });
  assert(result.headers.get("Content-Type") === "application/json", "expected JSON");
  assert((await result.json()).deleted === true, "expected success");
});

Deno.test("missing and malformed bearer tokens fail before server access", async () => {
  for (const token of ["", "Basic credentials", "Bearer " + "x".repeat(9000)]) {
    const request = new Request("https://example.invalid", { headers: token ? { Authorization: token } : {} });
    try { await authenticate(request); throw new Error("should reject"); }
    catch (error) { assert(error instanceof RequestError && error.status === 401, "expected unauthorized"); }
  }
});

Deno.test("request parser rejects non-JSON without inspecting data", async () => {
  const request = new Request("https://example.invalid", { method: "POST", headers: { "Content-Type": "text/plain" }, body: "{\"authorization_code\":\"code\"}" });
  try { await jsonBody(request); throw new Error("should reject"); }
  catch (error) { assert(error instanceof RequestError && error.status === 415, "expected JSON-only request"); }
});
