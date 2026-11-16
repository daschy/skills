# Resume states

Continue at the earliest unmet gate. Verify current Git, PR/Actions, GHCR,
Compose, Caddy, and JSON evidence before resuming.

| State | Evidence | Next |
|---|---|---|
| `source-editing` | Project 7 branch and app directory on dev | `normal-pr` |
| `normal-pr` | Pushed branch and verified normal, non-draft PR with exact candidate SHA | `dev-starting` |
| `dev-starting` | Owned containers healthy | `dev-ready` or `awaiting-caddy-reload` |
| `awaiting-caddy-reload` | Healthy prod container, `deployment.json` records its version with `caddy_reload_pending: true`, plus a frozen release and validated Caddy snapshot | Resume after user reload; verify public identity and clear the flag |
| `dev-ready` | Public health and landing markers match | `accepted` |
| `accepted` | Valid `acceptance.json` | `release-checking` |
| `release-checking` | Merged app tree, digest, version, and both platforms match | `prod-mutating` |
| `prod-mutating` | Backup exists; only owned Compose services changed | `deployed`, `awaiting-caddy-reload`, or recovery |
| `deployed` | State record, digest, health, DNS, HTTPS, and public identity match | `dev-cleanup` |
| `dev-cleanup` | Prod remains healthy | `complete` or `cleanup-pending` |

## Recovery

- A Caddy pause means the image is running but public-route verification is
  pending. Resume the same frozen operation after the user reloads Caddy; keep
  its original snapshot, prior deployment record, and identity.
- If public verification fails after a confirmed reload, preserve the running
  release and pending manifest for troubleshooting; do not replace the live
  Caddy state by restoring only its file.
- A release-gate failure makes no prod changes. A failed prod operation restores
  Compose, config, Caddy, and deployment identity when safe; it never deletes prod
  data. Keep pending state if restoration is incomplete.
- A dev Caddy pause keeps branch, commit, tree, port, and public markers in
  `/opt/data/myapp-dev-pending-<name>.json`.
- A cleanup failure leaves prod deployed. Retry cleanup only.
- Recheck `latest` before release. If it moved, stop and get a new deploy approval.
- If source or accepted config changed, return to development and accept again.
