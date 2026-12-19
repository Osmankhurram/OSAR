import { Buffer } from "node:buffer";
import {
  AppStoreServerAPIClient,
  Environment,
  type JWSTransactionDecodedPayload,
  SignedDataVerifier,
  Status,
  type StatusResponse,
  Type,
} from "npm:@apple/app-store-server-library@3.1.0";
import { adminClient, RequestError } from "../_shared/security.ts";

const plans = new Set(["combo.flow.weekly", "combo.flow.monthly", "combo.flow.annual"]);

export interface SubscriptionServices {
  bundleID: string;
  appID: number;
  environment: Environment.PRODUCTION | Environment.SANDBOX;
  verify(proof: string): Promise<JWSTransactionDecodedPayload>;
  status(originalID: string): Promise<StatusResponse>;
  link(userID: string, subscriptionKey: string): Promise<boolean>;
}

function required(name: string) {
  const value = Deno.env.get(name);
  if (!value) throw new RequestError(503, "service_not_configured");
  return value;
}

function appStore(): SubscriptionServices {
  const bundleID = required("APPLE_CLIENT_ID");
  const appID = Number(required("APP_STORE_APP_ID"));
  const environment = Deno.env.get("APP_STORE_ENVIRONMENT") ?? Environment.PRODUCTION;
  // Never select Xcode/local testing or trust a client-selected environment.
  if (!Number.isSafeInteger(appID) || appID <= 0 ||
      (environment !== Environment.PRODUCTION && environment !== Environment.SANDBOX)) {
    throw new RequestError(503, "service_not_configured");
  }
  const roots = required("APP_STORE_ROOT_CERTIFICATES").split(",").map((der) => Buffer.from(der.trim(), "base64"));
  try {
    // Verify the certificate chain at signing time. Separately ask Apple for current
    // entitlement status on every set, including refunds, revocations and billing grace.
    const verifier = new SignedDataVerifier(roots, false, environment, bundleID, appID);
    const api = new AppStoreServerAPIClient(
      required("APP_STORE_PRIVATE_KEY").replace(/\\n/g, "\n"),
      required("APP_STORE_KEY_ID"), required("APP_STORE_ISSUER_ID"), bundleID, environment,
    );
    return {
      bundleID, appID, environment,
      verify: (proof) => verifier.verifyAndDecodeTransaction(proof),
      status: (id) => api.getAllSubscriptionStatuses(id, [Status.ACTIVE, Status.BILLING_GRACE_PERIOD]),
      async link(userID, subscriptionKey) {
        const { data, error } = await adminClient().rpc("link_live_coach_subscription", {
          account_id: userID, subscription_key: subscriptionKey,
        });
        if (error || typeof data !== "boolean") throw new RequestError(503, "coach_unavailable");
        return data;
      },
    };
  } catch {
    throw new RequestError(503, "service_not_configured");
  }
}

function validPlan(transaction: JWSTransactionDecodedPayload, userID: string, store: SubscriptionServices) {
  return transaction.bundleId === store.bundleID && transaction.environment === store.environment &&
    transaction.type === Type.AUTO_RENEWABLE_SUBSCRIPTION && plans.has(transaction.productId ?? "") &&
    !transaction.isUpgraded && transaction.revocationDate == null &&
    (transaction.appAccountToken == null || transaction.appAccountToken.toLowerCase() === userID.toLowerCase());
}

export async function hasCoachSubscription(userID: string, proof: string, store = appStore()): Promise<boolean> {
  const claim = await store.verify(proof).catch(() => null);
  if (!claim || !validPlan(claim, userID, store)) return false;
  const id = claim.originalTransactionId;
  if (!id || !/^\d{1,32}$/.test(id) || !claim.transactionId) return false;

  const response = await store.status(id).catch(() => { throw new RequestError(503, "coach_unavailable"); });
  if (response.environment !== store.environment || response.bundleId !== store.bundleID ||
      (store.environment === Environment.PRODUCTION && response.appAppleId !== store.appID)) return false;
  const latest = response.data?.flatMap((group) => group.lastTransactions ?? [])
    .find((item) => item.originalTransactionId === id);
  if (!latest?.signedTransactionInfo ||
      (latest.status !== Status.ACTIVE && latest.status !== Status.BILLING_GRACE_PERIOD)) return false;
  const current = await store.verify(latest.signedTransactionInfo).catch(() => null);
  if (!current || !validPlan(current, userID, store) ||
      current.originalTransactionId !== id || current.transactionId !== claim.transactionId ||
      current.productId !== claim.productId || !current.expiresDate ||
      (latest.status === Status.ACTIVE && current.expiresDate <= Date.now())) return false;

  // Purchases made as a guest or before appAccountToken support bind on first live use.
  // A signed transaction must never unlock paid calls across multiple accounts.
  const identity = new TextEncoder().encode(`${store.environment}:${store.bundleID}:${id}`);
  const key = await crypto.subtle.digest("SHA-256", identity);
  return store.link(userID, Buffer.from(key).toString("hex"));
}
