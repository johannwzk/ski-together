# Server protocol, version 1

JSON over HTTPS plus one WebSocket. Data types are defined once, in
[`packages/core/lib/src/protocol.dart`](../packages/core/lib/src/protocol.dart);
app and server both use that file. Times are UTC milliseconds since epoch.

Authenticated calls send `Authorization: Bearer <token>`; the token belongs to one
member of one group. Errors are `{"error": "<code>", "message": "<English text>"}` with a
fitting HTTP status. Codes: `bad_request`, `unauthorized`, `wrong_create_code`,
`not_found`, `group_full`, `too_many_requests`, `too_large`, `internal`.

| Call | Auth | Body | Answer |
|---|---|---|---|
| `GET /api/info` | – | – | `{name, serverVersion, protocol, createCodeRequired}` |
| `POST /api/groups` | – | `{groupName, memberName, color, maxDifficulty?, createCode?, expiresAt}` | `Membership` |
| `GET /api/invites/{code}` | – | – | `{groupName, memberCount, expiresAt}` |
| `POST /api/join` | – | `{code, memberName, color, maxDifficulty?}` | `Membership` |
| `GET /api/group` | ✓ | – | `GroupState` |
| `PATCH /api/me` | ✓ | any of `{name, color, paused, maxDifficulty}` | `GroupState` |
| `POST /api/position` | ✓ | `LivePosition` | `{}` |
| `PUT /api/meet` | ✓ | `{lat, lon, label, at?}` | `GroupState` |
| `DELETE /api/meet` | ✓ | – | `GroupState` |
| `POST /api/leave` | ✓ | – | `{}` |
| `POST /api/lift-times` | ✓ | `{rides: [{liftId, seconds}]}` | `{}` |
| `POST /api/lift-times/query` | – | `{liftIds: [..]}` (max 1000) | `{times: [LiftTime]}` |
| `GET /j/{code}` | – | – | web page: opens the app, or downloads it when missing |
| `GET /.well-known/assetlinks.json` | – | – | lets Android open invite links in the app directly |

`GET /api/ws` upgrades to a WebSocket (same bearer header). The server sends
`{"type": "group", "group": GroupState}` at once and again whenever anything changes,
at most about once a second. `{"type": "ended"}` means the group is over. The client sends
nothing; both sides use WebSocket pings to notice a dead connection.

## Rules the server keeps

- `LivePosition.pace` is optional: how fast this person skis compared with a relaxed skier, 0.5 to
  2, learned on their own phone. Other phones use it for arrival times and take 1 without it.
- Only the newest position of a member is held, in memory only; it is never written to disk.
- Setting `paused` deletes the member's position at once. Positions sent while paused are dropped.
- Positions older than six hours are deleted. When a group expires, the group, its members
  and positions are deleted.
- `expiresAt` may be at most 14 days ahead.
- Lift rides are stored with the lift id and duration only: no member, group or time of day.
- No IP addresses or positions in logs.
