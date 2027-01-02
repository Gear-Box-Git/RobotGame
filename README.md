# Last Bot Running

Build a robot from parts, then drive it into the arena against friends, over the internet or on your network, or against bots.
Made with [Godot 4.7](https://godotengine.org).

## Play

Download the Windows zip from the [latest release](https://github.com/Gear-Box-Git/robotgame/releases/latest), unzip it and start
`LastBotRunning.exe`. No install is needed.

* **Play vs Bots** starts a match on your own.
* **Garage** is where you build. Click a part, click the robot. Q and E turn the part.
* **Host Online Game** opens a room and shows a room code. Friends anywhere pick **Join Game** and type the code.
* **Host LAN Game** opens a room for your own network only. Everyone else picks **Join Game** and sees it in the list.

All players need the same version of the game.

The first time you host, Windows asks whether Last Bot Running may use the network. Allow it on private networks.
If a game does not show up in the list, type the host's IP address, which the host's lobby shows.
The game uses UDP port 24680, and 24681 to 24683 to find games.

| Control | Key |
| --- | --- |
| Drive | W A S D |
| Aim and fire | Mouse, left button |
| Secondary weapons (rockets, mortar, mines, drum, blade, hammer, flipper) | Right button or E |
| Zoom (when railguns are the only weapons left) | Hold right button or E |
| Boost (needs thrusters) | Shift |
| Flip upright | R |
| Scores | Tab |
| Show or hide the controls | H |

With a railgun, a circle shows where the gun really points while it catches up with the crosshair. Green: a shot hits
what the crosshair is on. White: a shot goes where the circle is. Red and crossed out: the gun cannot fire there.

A robot is out when its core is destroyed, or when it has lost everything it can drive and attack with: then it explodes.

**Licences**, at the bottom of the menu, shows the licences of Godot, its Open Sans font and the libraries inside it.

### Playing over the internet

The players' PCs connect directly to the host's PC, so the host should have the best connection. The host and each
guest can see each other's internet address, as in any peer-to-peer game. No account is needed.

Some routers, and most mobile hotspots, do not let two PCs connect directly. If a friend cannot join, the host
should turn on UPnP in the router, or forward UDP port 24680 to their PC.

Free public services introduce the PCs to each other: the MQTT brokers of EMQX, HiveMQ and Mosquitto pass on
encrypted notes, and the STUN servers of Google and Cloudflare tell each PC its internet address. They come
without guarantees and the brokers are meant for testing. Before publishing the game widely, put a broker of your own in
`scripts/net/online/online_services.gd`.

If the game runs slowly, choose **Settings > Video > Graphics quality: Low**.

## Develop

Open the folder in Godot 4.7.2. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the code fits together.

* `tools/test.sh` runs the tests (needs `godot` on the path).
* `godot --headless --path . res://tests/net/journey.tscn` plays a whole LAN evening in about a minute: a host and three
  guests in separate processes, one of them over a bad line, using the real screens. It compares what everyone saw.
* `godot --headless --path . res://tests/net/processes.tscn` (refusals, cheating and broken clients) and `tests/match/run.sh` test real network play between processes.
* `tests/net/nat/run.sh` joins by room code through simulated home routers (Linux, needs root).
* `godot --headless --path . res://tests/net/live/live.tscn -- services` checks that the public services for internet play answer.
* `godot --headless --fixed-fps 60 --path . res://tools/balance/balance.tscn` lets the preset robots fight each other and prints statistics.
* `godot --headless --fixed-fps 60 --path . res://tools/soak/soak.tscn` plays bot matches in every arena and reports stuck, spinning or escaped robots; `res://tools/soak/drive.tscn` drives every preset over every ramp.
* `godot --headless --fixed-fps 60 --path . res://tools/soak/routes.tscn` sends bots across every arena and reports who does not get to the enemy.
* `godot --headless --fixed-fps 60 --path . res://tools/hud/hud_cost.tscn` plays a bot match and prints what each piece of the HUD costs a frame.
* `godot --headless --path . --export-release Windows` writes `build/LastBotRunning.exe`.

### Release

GitHub Actions tests every pull request and builds the game for Windows. To release, raise `config/version` in
`project.godot` in a pull request. Once it is merged and the checks pass, Actions publishes that version under
[Releases](https://github.com/Gear-Box-Git/robotgame/releases). Merges that keep the version do not release anything.
