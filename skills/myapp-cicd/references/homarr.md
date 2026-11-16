# Homarr MyApps board

`homarr-sync.sh add <name>` runs after prod health passes and before Caddy
changes. It creates the catalog entry if needed, adds one tile to
`HOMARR_BOARD_NAME`, and verifies readback; it does not need the app's public
route. Later releases leave the tile unchanged.

After app removal from prod, `homarr-sync.sh remove <name>` removes only its tile
from MyApps and verifies the board; the catalog entry remains. Both actions use
the official API with `HOMARR_URL`, `HOMARR_BOARD_NAME`, and `HOMARR_API_KEY` from
the ignored Zosia `.env`. Never print the key or edit Homarr's database/files.

Missing credentials or failed readback means `Homarr sync pending`, not deploy
failure. Retry a pending add on the next prod operation.
