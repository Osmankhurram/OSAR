import { Environment, SignedDataVerifier, Status, Type } from "npm:@apple/app-store-server-library@3.1.0";
import { RequestError } from "../_shared/security.ts";
import { hasCoachSubscription, type SubscriptionServices } from "./subscription.ts";

function assert(value: boolean, message: string) {
  if (!value) throw new Error(message);
}

const user = "aaaaaaaa-1111-4111-8111-111111111111";
const transaction = {
  bundleId: "com.example.app", environment: Environment.PRODUCTION,
  originalTransactionId: "123", transactionId: "456", productId: "combo.flow.weekly",
  type: Type.AUTO_RENEWABLE_SUBSCRIPTION, appAccountToken: user.toUpperCase(),
  expiresDate: Date.now() + 3_600_000,
};
const status = {
  bundleId: transaction.bundleId, environment: transaction.environment, appAppleId: 1234,
  data: [{ lastTransactions: [{ originalTransactionId: "123", status: Status.ACTIVE, signedTransactionInfo: "server" }] }],
};
const store: SubscriptionServices = {
  bundleID: transaction.bundleId, appID: status.appAppleId, environment: Environment.PRODUCTION,
  verify: () => Promise.resolve(transaction),
  status: (id) => {
    assert(id === transaction.originalTransactionId, "Apple lookup uses the verified subscription");
    return Promise.resolve(status);
  },
  link: (id, fingerprint) => Promise.resolve(id === user && /^[0-9a-f]{64}$/.test(fingerprint)),
};

Deno.test("all three Apple plans work for a subscriber, including guest purchases later linked to the account", async () => {
  for (const productId of ["combo.flow.weekly", "combo.flow.monthly", "combo.flow.annual"]) {
    for (const appAccountToken of [transaction.appAccountToken, undefined]) {
      assert(await hasCoachSubscription(user, "phone", {
        ...store, verify: () => Promise.resolve({ ...transaction, productId, appAccountToken }),
      }), "valid subscription");
    }
  }
  assert(!await hasCoachSubscription(user, "phone", {
    ...store, link: () => Promise.resolve(false),
  }), "replaying another account's transaction fails");
});

Deno.test("reject untrusted receipts, unrelated products and another account before Apple status lookup", async () => {
  const verifier = new SignedDataVerifier([], false, Environment.PRODUCTION, store.bundleID, store.appID);
  let queried = false;
  const blocked = { ...store, status: () => { queried = true; return Promise.resolve(status); } };
  assert(!await hasCoachSubscription(user, "forged.jws.signature", {
    ...blocked, verify: (proof) => verifier.verifyAndDecodeTransaction(proof),
  }), "invalid signature");
  for (const change of [
    { productId: "other" }, { type: Type.CONSUMABLE }, { environment: Environment.SANDBOX },
    { bundleId: "another.app" }, { isUpgraded: true }, { revocationDate: Date.now() },
    { appAccountToken: "bbbbbbbb-1111-4111-8111-111111111111" }, { originalTransactionId: undefined },
  ]) {
    assert(!await hasCoachSubscription(user, "phone", {
      ...blocked, verify: () => Promise.resolve({ ...transaction, ...change }),
    }), "invalid claim");
  }
  assert(!queried, "no App Store requests for invalid claims");
});

Deno.test("only Apple-confirmed billing grace can extend an expired transaction", async () => {
  for (const state of [Status.ACTIVE, Status.BILLING_RETRY, Status.EXPIRED, Status.REVOKED, Status.BILLING_GRACE_PERIOD]) {
    const snapshot = structuredClone(status);
    snapshot.data[0].lastTransactions[0].status = state;
    const allowed = await hasCoachSubscription(user, "phone", {
      ...store, verify: () => Promise.resolve({ ...transaction, expiresDate: Date.now() - 1000 }),
      status: () => Promise.resolve(snapshot),
    });
    assert(allowed === (state === Status.BILLING_GRACE_PERIOD), "honor the current App Store status");
  }
});

Deno.test("reject stale or revoked transactions, wrong app and mismatched status without binding", async () => {
  let linked = false;
  const blocked = { ...store, link: () => { linked = true; return Promise.resolve(true); } };
  for (const change of [
    { data: [] }, { appAppleId: 999 }, { bundleId: "other" }, { environment: Environment.SANDBOX },
    { data: [{ lastTransactions: [{ ...status.data[0].lastTransactions[0], status: Status.REVOKED }] }] },
  ]) {
    assert(!await hasCoachSubscription(user, "phone", {
      ...blocked, status: () => Promise.resolve({ ...status, ...change }),
    }), "invalid subscription status");
  }
  for (const change of [
    { transactionId: "457" }, { originalTransactionId: "789" }, { revocationDate: Date.now() }, { isUpgraded: true },
  ]) {
    assert(!await hasCoachSubscription(user, "phone", {
      ...blocked, verify: (proof) => Promise.resolve(proof === "phone" ? transaction : { ...transaction, ...change }),
    }), "reject superseded or revoked proof");
  }
  assert(!linked, "invalid subscriptions remain unlinked");
});

Deno.test("App Store outage fails closed with a bounded response", async () => {
  try {
    await hasCoachSubscription(user, "phone", {
      ...store, status: () => Promise.reject(new Error("private upstream details")),
    });
    throw new Error("unexpected approval");
  } catch (error) {
    assert(error instanceof RequestError && error.status === 503 && error.code === "coach_unavailable", "sanitized error");
  }
});
