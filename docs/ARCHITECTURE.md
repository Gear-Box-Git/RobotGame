# Architecture

Godot 4.7, GDScript with static types, OpenGL "Compatibility" renderer so it runs on any PC.
Everything visible is built from code; there are no imported art files.

## Layout

| Folder | What it owns |
| --- | --- |
| `scripts/core` | Autoloads `GameEvents` (event bus), `Settings` (preferences, input map), `App` (screens); physics `Layers` |
| `scripts/parts` | `PartDef`, `PartCatalog` (all numbers), `PartVisuals` (models) |
| `scripts/robot` | `RobotBlueprint` (design data), `Garage` and `Presets`, `RobotInput`, `Robot` (simulation) |
| `scripts/combat` | `WeaponSystem`, projectiles, melee |
| `scripts/builder` | The builder screen |
| `scripts/net` | Autoload `Net`: sessions, LAN discovery, lobby roster. `online/`: joining over the internet by room code |
| `scripts/match` | `Match`: rounds, spawning, replication; camera and player input |
| `scripts/arena` | `Arena` and hazards |
| `scripts/ai` | `BotBrain` |
| `scripts/fx` | Autoloads `Fx` and `Sfx` |
| `scripts/ui` | Menu, lobby screen, HUD, theme |

## Axes and the part grid

* Metres. The robot's forward is -Z and up is +Y. A cell is 0.5 m; a part's position is its origin cell's centre.
* A part's local +Y points away from the surface it is mounted on and local -Z is its forward.
  A wheel's local +Y is therefore its axle, pointing outward. A hover pad or thruster pushes
  toward its mount: force acts along local -Y, exhaust leaves along local +Y.
* `rot` is 0..23: mount normal index * 4 + quarter turns.
* Structure and core join on every face, all other parts only by the underside of their origin cell.
* Blocks cut off from the core fall off with whatever linked them.

## Who decides what

The host simulates everything at 60 Hz. Clients send `RobotInput`, receive snapshots about 30 times
a second, and show puppets a moment in the past. Single player is a host with no network.
The robot a client drives is the exception: `RobotPrediction` simulates its driving on the client at
once and eases it towards what the host reports for the same tick. Collisions with other robots,
weapons and damage are still only the host's.
Never trust client data: use `RobotBlueprint.from_dict` + `validate` and `RobotInput.from_array`.

`GameEvents` separates simulation from presentation. Simulation emits on the server, `Match` repeats
the event on clients, and effects, sound and HUD only listen.

`Match` calls: `BotBrain.think`, then physics runs `Robot`, which calls `WeaponSystem.simulate_tick`.
`Robot` calls `WeaponSystem.visual_tick` every frame on every machine.

Projectiles are simulated on the server. Clients fly a visual copy from `projectile_spawned` until
`projectile_ended`. A mine is a projectile that sticks where it lands: every machine lets its own copy
land, the server decides when it goes off.

## Internet play

The session is the same as on the LAN; `scripts/net/online` only finds an address that ENet can connect to.

1. `StunProbe` learns the public address of the UDP port that ENet is about to use, then frees the port. This is why
   `Net.host_online` takes a moment and ends in a signal.
2. `NoteChannel` carries notes between host and guest through public MQTT brokers. `RoomCode` turns the code into the topic and
   the keys that seal the notes.
3. The guest sends its addresses, the host answers with its own, and both send packets at each other until one gets
   through (`OnlineHost`, `OnlineGuest`). The host does this from ENet's own socket. ENet ignores such packets because their first
   two bytes name a peer that cannot exist; keep that true for `PUNCH_MAGIC`.
4. The guest's ENet connects from the port that the router now lets pass. The usual joining step follows.

`PortOpener` also asks the host's router for the port over UPnP, which helps guests whose router is strict. When both routers
are strict there is no direct way; that would take a relay server, which the game does not have.

## Arenas

Twelve arenas are listed in `Arena.ARENAS`. To add one, extend `Arena`, build it with `ArenaKit` (and `ArenaTerrain`
for hilly ground) and add its line to that list; the lobby, tests and soak tool pick it up. Give it ramps in
`tools/soak/drive.gd` too. A hazard's pose and stage depend only on the clock, so nothing about it is sent over the
network. `danger()` tells bots where not to be, and `way_out()` leads them away from hazards too large to see the end of.

## How bots find their way

`Arena.routes` is a `RouteMap`: a grid of where robots can drive, measured from the collision shapes a few rows per tick
before the fight starts (the largest arena takes about four seconds), so new arenas need nothing extra. A hazard that is part of the floor must set `is_floor`. `BotBrain._next_point` asks it
for the next corner on the way to the goal, and `BotBrain._safest` picks the exact direction from what is close by.
A bot that gets stuck reports the spot, and all bots avoid it for ten seconds.

## Loading

`MatchLoader` prepares a match in steps with a drawn frame between them while `HudLoading` covers the screen.
Drawing something for the first time makes the driver build its shader, which can take seconds, so anything new
with a shader of its own should be drawn once in there. The host starts the first round when everyone has loaded,
or `Match.loading_timeout` after it has loaded itself.

## HUD

A `HudWidget` lists what its picture depends on in `look` every frame (`_refresh`) and draws only when that
list changes. Parts that change at different times are `HudLayer`s. Anything `_draw` reads that changes during
a match must be in `look`, or the screen shows an old value.

## Tests

`godot --headless --path . --import` once after adding a `class_name`, then
`godot --headless --path . res://tests/runner.tscn [-- name-filter]`.
Add `tests/test_<area>.gd` extending `TestCase`.
