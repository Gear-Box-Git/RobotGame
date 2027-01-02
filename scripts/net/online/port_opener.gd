class_name PortOpener
extends RefCounted
## Asks the router over UPnP to pass a UDP port on to this PC, and takes that back at the end.
## Everything happens on a thread because each question can take seconds.

const LEASE_SECONDS := 7200
const DISCOVER_MS := 2000

var _thread := Thread.new()
var _lock := Mutex.new()
var _stop := false
## [public ip, public port] once open. The ip may be "" when the router does not know it.
var _opened: Array = []


func _init(port: int) -> void:
	_thread.start(_run.bind(port))


func opened() -> Array:
	_lock.lock()
	var out := _opened.duplicate()
	_lock.unlock()
	return out


## Returns at once. Keep the object until is_finished(), then call finish().
func stop() -> void:
	_lock.lock()
	_stop = true
	_lock.unlock()


func is_finished() -> bool:
	return not _thread.is_alive()


## Waits for the thread.
func finish() -> void:
	stop()
	_thread.wait_to_finish()


func _stopping() -> bool:
	_lock.lock()
	var out := _stop
	_lock.unlock()
	return out


func _run(port: int) -> void:
	var upnp := UPNP.new()
	if upnp.discover(DISCOVER_MS, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or _stopping():
		return
	var gateway := upnp.get_gateway()
	if gateway == null or not gateway.is_valid_gateway():
		return
	# The same port is taken when someone else in this home is hosting too.
	for public_port: int in [port, port + 10, port + 20]:
		if _open(upnp, port, public_port):
			_keep_open(upnp, port, public_port)
			return


func _open(upnp: UPNP, port: int, public_port: int) -> bool:
	# Some routers only know mappings without an end.
	return (upnp.add_port_mapping(public_port, port, "Last Bot Running", "UDP", LEASE_SECONDS) == UPNP.UPNP_RESULT_SUCCESS
		or upnp.add_port_mapping(public_port, port, "Last Bot Running", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS)


func _keep_open(upnp: UPNP, port: int, public_port: int) -> void:
	var ip := upnp.query_external_address()
	_lock.lock()
	_opened = [ip, public_port]
	_lock.unlock()
	var renew_at := Time.get_ticks_msec() + LEASE_SECONDS * 500
	while not _stopping():
		OS.delay_msec(100)
		if Time.get_ticks_msec() > renew_at:
			_open(upnp, port, public_port)
			renew_at = Time.get_ticks_msec() + LEASE_SECONDS * 500
	upnp.delete_port_mapping(public_port, "UDP")
