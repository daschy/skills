# Deployment state

`/mnt/apps-my/<name>/state/deployment.json` is atomically written after the
production image digest and health check pass, before any Caddy reload. It
records schema/name, version and commit/tree identities, image
digest/platforms, config checksum, dev/prod ports, previous release identity,
current/previous public markers and path, Homarr sync status, and
`caddy_reload_pending`. Set the flag only for a real staged route change awaiting
activation; unchanged active routes need no reload. Clear it after activation
and public DNS, HTTPS, and identity checks pass. A dev-only pending route does
not invalidate independently verified prod feature acceptance. Failed deployment recovery
restores the backed-up prior record. Secrets are never recorded.

`dev_port` and `prod_port` are independent. Legacy `port` is read as `prod_port`
until the next successful deploy/rollback. Legacy records without previous
public markers require those markers as rollback arguments; rollback must stop
if the previous release identity cannot be verified. Missing `homarr_sync` is
treated as pending and retried on the next prod operation.

Rollback records retain the verified prior version/digest and public markers,
not the newer release's source or approval evidence. Because prior commit/tree
and approval provenance are not saved, `rollback-record` sets `accepted_commit`,
`release_commit`, `app_tree` and `release_provenance` to null and marks
`provenance_status: "unavailable"`. This is not a claim of prior Dev acceptance
or merged-release approval. Rollback eligibility and runtime verification still
require the recorded previous digest, health and public identity; the unchanged
production configuration checksum and ports remain available for future releases.
