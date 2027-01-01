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
| `PUT /api/route` | admin | `{name, stops: [RouteStop], startAt?, for?: [id]}` (1 to 60 stops) | `GroupState` |
| `DELETE /api/route` | admin | – | `GroupState`; ends the route the caller sees |
| `PATCH /api/me` | ✓ | any of `{name, color, paused, away, maxDifficulty}` | `GroupState` |
| `POST /api/position` | ✓ | `LivePosition` | `{expiresAt, news}`, so that a phone in a pocket hears of an extension, and asks for the group only when something is new |
| `PUT /api/meet` | ✓ | `{lat, lon, label, at?}` | `GroupState` |
| `DELETE /api/meet` | ✓ | – | `GroupState` |
| `PUT /api/me/message` | ✓ | `{kind, lat?, lon?, ele?}` | `GroupState` |
| `DELETE /api/me/message` | ✓ | – | `GroupState` |
| `PUT /api/me/help/{id}` | ✓ | `{at, lat?, lon?, ele?, accuracy?}` | `GroupState` |
| `DELETE /api/me/help/{id}` | ✓ | – | `GroupState` |
| `POST /api/leave` | ✓ | – | `{}` |
| `POST /api/lift-times` | ✓ | `{rides: [{liftId, seconds}]}` | `{}` |
| `POST /api/lift-times/query` | – | `{liftIds: [..]}` (max 1000) | `{times: [LiftTime]}` |
| `GET /j/{code}` | – | – | invite page. On Android it opens the app, or explains in three steps how to get it (always with `?get`); elsewhere it is the page below |
| `GET /f/{code}` | – | – | page for following in the browser |
| `GET /web/{version}/{file}` | – | – | what that page consists of |
| `GET /.well-known/assetlinks.json` | – | – | lets Android open invite links in the app directly |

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
  and sets `paused` when they stop. A closed page or a locked phone cannot do that, so the place
  of a follower goes by itself after ten minutes.
- Every JSON answer has a `server-time` header, in milliseconds since 1970. The page goes by it,
  because positions with a time too long ago are dropped, and a phone's clock may be wrong.

## Messages and help

Servers that know them say `canMessage: true` in the `GroupState`; older ones (up to 0.3.0)
don't, and apps then don't offer them.

- `kind` is one of `waiting`, `onBreak`, `goingOn`, `comeToMe`, `onMyWay`. A member's newest
  message is in the group's state for five minutes (`goingOn`, `onMyWay`) or at most half an
  hour (the others, which go as soon as the person has stood somewhere and then clearly skied
  or ridden away; for that the server remembers where they stood, in memory only, until the
  message goes). An `onMyWay` sent after a call for help stays for half an hour while the
  call lasts. Up to 0.4.1 servers keep all of them for half an hour. Four can be sent at once, then one every two
  minutes; more get `too_many_requests`. The same one again within 30 seconds is not a new one.
- A call for help reaches the group only, not the rescue service. Its `id` is chosen by the
  phone, which repeats the same request until it gets an answer, and later to move the place.
  A call that was taken back stays so, even when an older request arrives late. After 12 hours it
  ends by itself.
- `news` is a number that changes whenever a phone in a pocket has something to look at: the
  meeting point, a message, a call for help.
- Like positions, the places of messages and calls are never written to disk.

## Routes

The first stop is where the route begins, with the lift or piste as `featureId` if it begins at
one. Every further stop is a lift ridden or a piste skied, and its place is where the group leaves
it: a piste may be left halfway. The ways between are not sent; each phone finds them on its own map
for what its owner skis. `startAt` is when the group means to set off; without it, right away. It
may be at most a day in the past and not after `expiresAt`.

Without `for` a route is for everybody, also for those who join later, and replaces all others.
With `for`, the ids of some members, only they get it, so two parts of a group can each have their
own. The server keeps them all and puts one into the state of each member: the newest that is for
them. Its `for` then names the members who have it now, and is missing when all do. So members
may get different states, and an app that knows nothing of this shows the right route.

- A route that is nobody's newest any more is forgotten.
- Ending one shows its people the group's route again, if there is one.
- One for some ends by itself 12 hours after its start.
- Servers that can do this say `routesForSome: true` in the `GroupState`. Older ones (up to 0.4.1)
  ignore `for` and would give the route to everybody, so an app must not send it to them.

## Rules the server keeps

- `LivePosition.pace` is optional: how fast this person skis compared with a relaxed skier, 0.5 to
  2, learned on their own phone. Other phones use it for arrival times and take 1 without it.
- `LivePosition.batterySaver` is optional and true while the battery saver of the phone stops its GPS
  together with the screen. It is sent at once, and tells the others why a position gets old.
- `LivePosition.possibleAccident` is optional and true while the person has not moved since a hard
  knock on the way down. It is a guess of their phone. The others show it only while nobody stands
  with them, and it ends when they ride on.
- `LivePosition.activity.down` is optional and true while riding a lift down.
- Only the newest position of a member is held, in memory only; it is never written to disk.
- Setting `paused` deletes the member's position at once. Positions sent while paused are dropped.
- Positions older than six hours are deleted, those of a `follower` after ten minutes. When a group expires, the group, its members
  and positions are deleted.
- `expiresAt` may be at most 14 days ahead.
- Lift rides are stored with the lift id and duration only: no member, group or time of day.
- No IP addresses or positions in logs.
