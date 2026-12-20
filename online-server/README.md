# Grill Boxing room relay

Small Cloudflare Worker + Durable Object that creates named two-player rooms and relays the guest's inputs to the host and the host's game snapshots back to the guest. The host remains authoritative for the bout. No player accounts or database are needed.

## Deploy

1. Install Node.js LTS and Wrangler: `npm install --global wrangler`.
2. From this folder, run `wrangler login` once and approve the Cloudflare login in your browser.
3. Run `wrangler deploy`.
4. Copy the `workers.dev` HTTPS URL. The game will use the matching secure WebSocket URL (`wss://...`).

Cloudflare creates the Durable Object binding and SQLite migration from `wrangler.jsonc`. `/health` should return `{"ok":true,"service":"grill-boxing-rooms"}`.

## WebSocket protocol

- `wss://<worker>/room/<room-name>/create` — reserve a room as host.
- `wss://<worker>/room/<room-name>/join` — join an existing room as guest.
- Server messages: `connected`, `peer_connected`, `room_ready`, `start`, `peer_disconnected`, `error`.
- Both clients send `{"type":"ready"}` after their WebSocket opens.
- Host sends `{"type":"start"}` after `room_ready`.
- Guest sends `{"type":"input","seq":N,"data":...}`. Server forwards it only to host.
- Host sends `{"type":"state","seq":N,"data":...}` and optional `event` packets. Server forwards those only to guest.

Room names are case-insensitive, 3–16 characters, and limited to letters, digits, `_` and `-`. Rooms are ephemeral and disappear after both sockets disconnect. The relay limits each packet to 64 KiB.

The public relay is deployed at `https://grill-boxing-rooms.artemmelashych-bf5.workers.dev` (WebSocket: `wss://grill-boxing-rooms.artemmelashych-bf5.workers.dev`). The Godot client uses this endpoint for room creation and joining.

## Lobby timeout and pause

- Clients send a heartbeat every 5 seconds. A connection silent for 30 seconds is closed.
- After both players connect, fighter selection and starting the bout have a 30-second inactivity deadline. A ready/selection action restarts that deadline.
- Each player can request one pause per bout. The pause is shared by both players and ends after 30 seconds; either player may resume it sooner.
