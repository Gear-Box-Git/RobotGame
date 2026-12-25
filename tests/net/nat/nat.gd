extends Node
## One PC of a router test; run.sh starts it inside a simulated home:
##   nat.tscn -- services <own ip>
##   nat.tscn -- host|guest <services ip> <folder shared by both> joined|refused

const FakeServices := preload("res://tests/net/fake_services.gd")
const SERVICES_PORT := 3478
const TIMEOUT := 45.0

var _args := OS.get_cmdline_user_args()
var _log := ""


func _ready() -> void:
	if _args[0] == "services":
		var services := FakeServices.new()
		add_child(services)
		services.start(SERVICES_PORT, _args[1])
		return
	FakeServices.use(_args[1], SERVICES_PORT)
	OnlineServices.use_upnp = false
	Settings._values["player_name"] = _args[0].capitalize()
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void: _finish(false, "gave up"))
	if _args[0] == "host":
		_host()
	else:
		_guest()


func _finish(good: bool, message: String) -> void:
	print("%s %s: %s" % ["ok  " if good else "FAIL", _args[0], message])
	Net.leave()
	get_tree().quit(0 if good else 1)


func _file(file_name: String) -> String:
	return _args[2].path_join(file_name)


func _host() -> void:
	Net.host_online()
	await Net.hosted
	while Net.online_status() == OnlineHost.Status.STARTING:
		await Net.online_changed
	var out := FileAccess.open(_file("code.part"), FileAccess.WRITE)
	out.store_string(Net.room_code())
	out.close()
	DirAccess.rename_absolute(_file("code.part"), _file("code"))
	print("     host: ", OnlineHost.Status.keys()[Net.online_status()], " ", Net._online_host.addresses())
	while not FileAccess.file_exists(_file("done")):
		await get_tree().create_timer(0.1).timeout
	_finish(true, "closed the room")


func _guest() -> void:
	while not FileAccess.file_exists(_file("code")):
		await get_tree().create_timer(0.1).timeout
	Net.joined.connect(func() -> void: _log = "joined")
	Net.join_failed.connect(func(reason: String) -> void: _log = reason)
	Net.session_ended.connect(func(reason: String) -> void: _log = "lost: " + reason)
	var began := Time.get_ticks_msec()
	Net.join_code(FileAccess.get_file_as_string(_file("code")))
	while _log == "":
		await get_tree().process_frame
	var seconds := (Time.get_ticks_msec() - began) / 1000.0
	var way := ""
	if _log == "joined":
		way = " via %s:%d" % [Net._enet.get_peer(1).get_remote_address(), Net._enet.get_peer(1).get_remote_port()]
		await get_tree().create_timer(4.0).timeout
	FileAccess.open(_file("done"), FileAccess.WRITE).close()
	var expected := _log == "joined" if _args[3] == "joined" else _log.contains("routers do not let")
	_finish(expected, "after %.1f s: %s%s" % [seconds, _log, way])
