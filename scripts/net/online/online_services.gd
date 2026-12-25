class_name OnlineServices
## The outside help internet play uses to introduce two PCs. The match itself never passes through it.
## All of it is free, needs no account and comes without guarantees, so several are used at once.
## For a public release, run an MQTT broker of our own and put its address first.

## MQTT over WebSocket. They pass on encrypted notes of a few hundred bytes while somebody joins.
static var brokers: PackedStringArray = [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
	"wss://test.mosquitto.org:8081/mqtt",
]
## STUN servers tell a PC which address and port its router shows to the internet. Two are needed to
## notice a router that shows every destination another port.
static var stun_servers: PackedStringArray = [
	"stun.l.google.com:19302",
	"stun.cloudflare.com:3478",
	"stun1.l.google.com:19302",
]
## Whether to ask the router to open the port.
static var use_upnp := true
## Seconds to wait for a broker, and for the host's answer, before telling the player.
static var patience := 12.0


## Splits "address:port".
static func split_address(text: String) -> Array:
	return [text.get_slice(":", 0), text.get_slice(":", 1).to_int()]


## Null unless `raw` is [IPv4 address, port], as it comes from another machine.
static func clean_address(raw: Variant) -> Variant:
	if not raw is Array or raw.size() != 2 or not raw[0] is String or not (raw[1] is float or raw[1] is int):
		return null
	var ip: String = raw[0]
	var port := int(raw[1])
	if ip.length() > 15 or not ip.is_valid_ip_address() or ip.contains(":") or port < 1 or port > 65535:
		return null
	var first := ip.get_slice(".", 0).to_int()
	return null if first == 0 or first == 127 or first >= 224 else [ip, port]


static func clean_addresses(raw: Variant, limit: int) -> Array[Array]:
	var out: Array[Array] = []
	if raw is Array:
		for entry: Variant in (raw as Array).slice(0, limit):
			var address: Variant = clean_address(entry)
			if address != null and not out.has(address):
				out.append(address)
	return out


## False for addresses that only mean something inside a home or a provider's network.
static func is_public(ip: String) -> bool:
	var a := ip.get_slice(".", 0).to_int()
	var b := ip.get_slice(".", 1).to_int()
	return ip.is_valid_ip_address() and not (a == 0 or a == 10 or a == 127 or a >= 224 or (a == 172 and b >= 16 and b < 32)
		or (a == 192 and b == 168) or (a == 169 and b == 254) or (a == 100 and b >= 64 and b < 128))
