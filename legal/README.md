# Public policy and support bundle

These are static, accessible HTML files with no scripts, trackers, forms, or remote assets. Host the directory over HTTPS when its content is approved. `index.html` is support, `privacy.html` is the privacy policy, `terms.html` is service terms alongside Apple's standard EULA, and `safety.html` is training guidance. The same files can be included as offline resources in the app.

**Not ready to publish:** replace every `{{...}}` field, remove draft notices only after review, and reconcile the text against the actual app and provider settings. The user plans a new support mailbox, so the old public support email is intentionally not reused. No legal entity, launch jurisdiction, retention period, provider region, or support commitment has been invented.

The user's existing support repository describes an older app. Preserve any policy needed for its current users and publish a dated, version-appropriate policy for this release. Do not claim “no data collected” when account-linked cloud history is enabled.

Check remaining fields:

```sh
rg '\{\{' legal
```

Owner inputs: legal operator and address; support and privacy emails; effective date; Supabase region; hosting and email providers; backup/log/support retention; cross-border safeguards; launch countries and legal review. The current drafts do not constitute jurisdiction-specific legal advice or a completeness certification.
