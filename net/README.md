# Online prototype (`net/`)

Milestone 3B building blocks on top of the existing `BikeState`, `BikeStateCodec`, `MovementCheck`, and `RemoteBikeBuffer`.

## Modules
- `net_protocol.gd`: Versioned binary framing (`VERSION = 1`). `PEER_STATE` is **48 bytes** (`<= 48 B` budget in `GAME_PLAN.md` §7A): 2 B header, 2 B peer ID, 1 B flags (`0x01` = ghosted; reserved bits rejected), 43 B `BikeStateCodec`. Every `decode()` validates version, type, exact length, strict UTF-8, string caps, non-zero peer IDs, reserved flags, and embedded `BikeStateCodec` payloads. Provides `sanitize_bike_id()` (against `BikeCatalog`, fallback `savanna_450`) and `clean_name()` (strips control, Unicode direction/invisible and markup characters until `CharacterName.clean` is on `main`).
  - Channel `0` (unreliable, unsequenced): `STATE`, `PEER_STATE`, `PING`, `PONG`.
  - Channel `1` (reliable): `JOIN`, `WELCOME`, `PEER_JOINED`, `PEER_LEFT`, `REJECT`, `RESPAWN` (45 B), `PEER_RESPAWN` (47 B).
- `server_peer_guard.gd`: Per-peer server authority combining:
  - Server clock check (`tick_ahead` > 18 ticks / 150 ms dropped without a strike unless continuous for > 5 s without a 1 s pause, `tick_behind` > 600 ticks / 5 s, replay `bad_tick`).
  - Token-bucket rate limiter (`45/s`, burst `12`) for `STATE` validation.
  - Reliable `REJECT` cap (`3/s`, burst `3`) so invalid traffic cannot amplify the outbox.
  - Physical movement check via `MovementCheck`.
  - `validate_respawn()` for reliable `RESPAWN`: allowed only when the last accepted state was crashed or almost at rest (`<= 1.5 m/s`), at most `60 m` away, and at most once every `2 s`; resets the anchor and broadcasts reliable `PEER_RESPAWN` (including back to the sender as confirmation). Anything else counts as `teleport`. A run of teleports within `1 s` counts as a single strike so a delayed `RESPAWN` does not ghost or kick an honest rider.
  - Sliding-window strikes: `ghosted` after 3 strikes (broadcast via `PEER_STATE` flag), `should_kick` after 10 strikes.
- `relay_server.gd`: Headless, transport-agnostic relay server.
  - Optional monotonic clock via `set_clock_fn()` / `sync_clock()` (`Time.get_ticks_usec()` by default).
  - One per-peer ingress budget covering every packet and byte (including malformed ones): `60 pkt/s` (burst `24`) and `7680 B/s` (burst `3072`). Burst surplus is dropped silently so stalled mobile links are not kicked; a peer is kicked only if sustained traffic over a 10 s window exceeds 2× the allowed budget (`> 1200` packets or `> 153600 B`).
  - Timeouts: unjoined connections disconnected after `5 s` (even if sending `PING`), joined riders with no valid packet dropped after `10 s`.
  - Second `JOIN` ignored without changing name/bike or replying.
  - Outbox caps sized from `max_players` and `max_nearby`, with a separate reliable reserve sized for `max_players * (max_players + 1)` packets (at least `512`) and `max_players * 2` per peer (at least `64`) so all riders joining in the same frame fit even when unreliable queues are full; if a reliable message still cannot fit, the target peer is disconnected.
  - Broadcasts accepted states (and ghosted flag transitions) at `send_hz` (default `30 Hz`) with optional `interest_radius` and `max_nearby` (default `31`).
- `enet_session.gd`: Direct `ENetConnection` wrapper (no `SceneTree.multiplayer` conflict) for host and client sessions. Uses `Time.get_ticks_usec()` (overridable via `set_clock_fn()` for tests) instead of accumulated `delta`. **Local-only safeguard:** `start_host()` and `start_client()` default to `127.0.0.1` and reject wildcard (`0.0.0.0`) or public addresses via `ENetSession.is_local_address()`. Clients enforce `max_players`, accept `PEER_STATE` only for announced peers, apply `ghosted` only from states newer than the newest in the buffer, clear the buffer on `PEER_RESPAWN` and drop pre-respawn `PEER_STATE`/stale `PEER_RESPAWN` by tick, hold outgoing `STATE` after `send_respawn()` until confirmed (or for at most `1 s`), ignore pre-`WELCOME` and duplicate `WELCOME` messages, track `is_peer_ghosted()`, and forget unanswered pings after `5 s` (capped at `16`).
- `tests/online/local_demo.gd` (excluded from exports by `tests/*`): Standalone split-screen playable proof in `TestPark` (1 host + 2 loopback ENet clients, each displaying the other's bike from network snapshots). Does not modify the main menu.

## Bandwidth estimate
At 30 Hz and 48 bytes per `PEER_STATE`:
- 31 nearby riders = `44,640 bytes/s` (`43.6 KB/s`) payload per player before UDP/ENet framing.
- 4-player race (3 others) = `4,320 bytes/s` (`4.2 KB/s`) payload per player.
