# Changelog

## SSH Manager v2.3.2 — testing

- Create private temporary backups under /var/tmp only on actual file changes; remove after successful commit or rollback, retain on rollback failure. Never touch older backups.
- Verify backup lifecycle and rollback failure in simulated workflows.

## SSH Manager v2.3.1 — testing

- Default both login confirmations to yes on explicit Enter; remove interactive read timeouts. Negative replies, terminal EOF and handled signals still trigger rollback.
- Regression coverage for blank confirmation in append, replacement and staged port changes; retain negative confirmation tests.

## SSH Manager v2.3 — testing

- Show complete public keys and choose append or replace immediately after key selection.
- Combine fallback trust confirmation with explicit key-management choice; blank cancels fallback/manual imports.
- Require one final login confirmation in normal workflows; retain an intermediate check before removing old listeners.
- Use terminal-aware ANSI colors, respect NO_COLOR, suppress raw curl errors and shorten connect timeout to 5 seconds.
- Skip unchanged ports, retain backup and rollback, and expand automated workflow coverage.

## SSH Manager v2.2 — testing

- Add GitHub-first public key retrieval, Cloudflare Pages Functions fallback, and manual public-key input with explicit fingerprint confirmation for fallback sources.
- Restrict relay to GET and validated usernames, fixed HTTPS GitHub upstream, no redirects, no caching, bounded response and no forwarded credentials.
- Add prominent compatibility and keep-current-SSH-window warnings to startup and README.
- Keep Bash-only VPS runtime and existing SSH configuration/rollback logic; add mocked fallback and relay regression tests.

## SSH Manager v2.1.1 — testing

- Restore GitHub key selection before port and password prompts; explicitly report automatic single-key selection.
- Add workflow regressions for multiple keys, invalid selection, fetch failure, empty valid-key list and prompt order.

## SSH Manager v2.1 — testing

- Replace the Python runtime implementation with Bash and standard system utilities; no automatic package installation.
- Preserve existing port detection, single-source edits, multi-source consolidation, comma-separated port sets and default password-authentication disabling.
- Keep staged key/port changes, backup, rollback, and actual-listener checks for standard ssh.service and supported ssh.socket setups.
- Reject ambiguous configuration and custom launch parameters before applying changes.
- Replace Python build tests with 25 Bash configuration/function checks and 6 simulated end-to-end workflow checks; all pass locally. Real Debian/Ubuntu SSH connection tests remain pending.

## SSH Manager v2.0 — testing

- Detect current session, parsed configuration and live listeners independently.
- Preserve all port configuration on empty input; accept comma-separated port sets.
- Edit the existing sole Port source; consolidate multiple sources only with confirmation.
- Default to disabling password authentication; preserve existing policy on explicit no.
- Add key validation, backup, staged connection tests and rollback.
- Integrate 16 isolated regression tests; real Debian/Ubuntu login tests remain pending.
- Restore original homepage and prepare Cloudflare Pages Git deployment.
