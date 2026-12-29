# Server protocol, version 1

JSON over HTTPS plus one WebSocket. Data types are defined once, in
[`packages/core/lib/src/protocol.dart`](../packages/core/lib/src/protocol.dart);
app and server both use that file. Times are UTC milliseconds since epoch.

Authenticated calls send `Authorization: Bearer <token>`; the token belongs to one
member of one group. Errors are `{"error": "<code>", "message": "<English text>"}` with a
fitting HTTP status. Codes: `bad_request`, `unauthorized`, `wrong_create_code`, `not_admin`,
`not_found`, `group_full`, `too_many_requests`, `too_large`, `internal`.

| Call | Auth | Body | Answer |
|---|---|---|---|
| `GET /api/info` | – | – | `{name, serverVersion, protocol, createCodeRequired}` |
| `POST /api/groups` | – | `{groupName, memberName, color, maxDifficulty?, createCode?, expiresAt}` | `Membership` |
| `GET /api/invites/{code}` | – | – | `{groupName, memberCount, expiresAt}` |
| `POST /api/join` | – | `{code, memberName, color, maxDifficulty?, follower?}` | `Membership` |
| `GET /api/group` | ✓ | – | `GroupState` |
| `PATCH /api/group` | admin | any of `{name, expiresAt}` | `GroupState` |
| `DELETE /api/group` | admin | – | `{}`; ends the group for everyone |
| `PATCH /api/members/{id}` | admin | any of `{admin: bool, away: bool}` | `GroupState` |
| `DELETE /api/members/{id}` | admin | – | `GroupState` with a new invite code |
| `PUT /api/route` | admin | `{name, stops: [RouteStop], startAt?}` (1 to 60 stops) | `GroupState` |
| `DELETE /api/route` | admin | – | `GroupState` |
| `PATCH /api/me` | ✓ | any of `{name, color, paused, away, maxDifficulty}` | `GroupState` |
| `POST /api/position` | ✓ | `LivePosition` | `{expiresAt}`, so that a phone in a pocket hears of an extension |
| `PUT /api/meet` | ✓ | `{lat, lon, label, at?}` | `GroupState` |
| `DELETE /api/meet` | ✓ | – | `GroupState` |
| `POST /api/leave` | ✓ | – | `{}` |
| `POST /api/lift-times` | ✓ | `{rides: [{liftId, seconds}]}` | `{}` |
| `POST /api/lift-times/query` | – | `{liftIds: [..]}` (max 1000) | `{times: [LiftTime]}` |
| `GET /j/{code}` | – | – | invite page. On Android it opens the app, or explains in three steps how to get it (always with `?get`); elsewhere it is the page below |
| `GET /f/{code}` | – | – | page for following in the browser |
| `GET /web/{version}/{file}` | – | – | what that page consists of |
| `GET /.well-known/assetlinks.json` | – | – | lets Android open invite links in the app directly |
| `GET /.well-known/apple-app-site-association` | – | – | the same for iPhones; 404 unless the server knows the Apple team |

`GET /api/ws` upgrades to a WebSocket (same bearer header). The server sends
`{"type": "group", "group": GroupState}` at once and again whenever anything changes,
at most about once a second. `{"type": "ended"}` means the group is over, or that
this member was removed. The client sends
nothing, or the server hangs up; both sides use WebSocket pings to notice a dead connection.
A slow phone may miss states in between, but gets the newest. A member can have three
connections; a fourth replaces the oldest.

## Members

- Whoever creates a group is its admin and can make others admin. When the last admin leaves,
  the person who has been in the group longest takes over.
- Setting the meeting point is open to everyone; admins manage the group and its route.
- `paused` hides somebody's position. `away` is different: the person sits out, for example
  during a break. They stay on the map, but meeting points and arrival times don't count them.
  Everyone sets it for themselves, admins also for others. `awaySince` in the state says since
  when; it ends by itself after 12 hours.
- A `follower` watches in the browser, for example on an iPhone. Followers are members like
  everyone else, so the others see who is watching. The page asks `GET /api/group` every five
  seconds while it is visible, because browsers cannot send the bearer header with a WebSocket.
  Followers may send positions too; the page does so while it is visible and its reader wants it,
  and sets `paused` when they stop.

## Routes

The first stop is where the route begins, with the lift or piste as `featureId` if it begins at
one. Every further stop is a lift ridden or a piste skied, and its place is where the group leaves
it: a piste may be left halfway. The ways between are not sent; each phone finds them on its own map
for what its owner skis. `startAt` is when the group means to set off; without it, right away. It
may be at most a day in the past and not after `expiresAt`.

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
