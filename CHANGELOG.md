# Changelog

## SSH Manager v2.0 — testing

- Detect current session, parsed configuration and live listeners independently.
- Preserve all port configuration on empty input; accept comma-separated port sets.
- Edit the existing sole Port source; consolidate multiple sources only with confirmation.
- Default to disabling password authentication; preserve existing policy on explicit no.
- Add key validation, backup, staged connection tests and rollback.
- Integrate 16 isolated regression tests; real Debian/Ubuntu login tests remain pending.
- Restore original homepage and prepare Cloudflare Pages Git deployment.
