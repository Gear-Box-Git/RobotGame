# RobotGame

Build a robot from parts, then drive it into the arena against friends on your network or against bots.
Made with [Godot 4.7](https://godotengine.org).

## Play

Start `RobotGame.exe`. No install is needed.

* **Play vs Bots** starts a match on your own.
* **Garage** is where you build. Click a part, click the robot. Q and E turn the part.
* **Host LAN Game** opens a room. Everyone else picks **Join LAN Game** and sees it in the list.
  All players need the same version of the game, on the same network.

The first time you host, Windows asks whether RobotGame may use the network. Allow it on private networks.
If a game does not show up in the list, type the host's IP address, which the host's lobby shows.
The game uses UDP port 24680, and 24681 to 24683 to find games.

| Control | Key |
| --- | --- |
| Drive | W A S D |
| Aim and fire | Mouse, left button |
| Secondary weapons (rockets, mortar, mines, drum, blade, hammer, flipper) | Right button or E |
| Boost (needs thrusters) | Shift |
| Flip upright | R |
| Scores | Tab |
| Show or hide the controls | H |

If the game runs slowly, choose **Settings > Video > Graphics quality: Low**.

## Develop

Open the folder in Godot 4.7.2. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the code fits together.

* `tools/test.sh` runs the tests (needs `godot` on the path).
* `godot --headless --path . res://tests/net/journey.tscn` plays a whole LAN evening in about a minute: a host and three
  guests in separate processes, one of them over a bad line, using the real screens. It compares what everyone saw.
* `godot --headless --path . res://tests/net/processes.tscn` (refusals, cheating and broken clients) and `tests/match/run.sh` test real network play between processes.
* `godot --headless --fixed-fps 60 --path . res://tools/balance/balance.tscn` lets the preset robots fight each other and prints statistics.
* `godot --headless --fixed-fps 60 --path . res://tools/soak/soak.tscn` plays bot matches in every arena and reports stuck, spinning or escaped robots; `res://tools/soak/drive.tscn` drives every preset over every ramp.
* `godot --headless --fixed-fps 60 --path . res://tools/hud/hud_cost.tscn` plays a bot match and prints what each piece of the HUD costs a frame.
* `godot --headless --path . --export-release Windows` writes `build/RobotGame.exe`.
