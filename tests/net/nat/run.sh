#!/bin/bash
# Joins by room code through simulated home routers (Linux network namespaces, needs root):
#   tests/net/nat/run.sh [case ...]
# Kinds of router:
#   normal   one public port for one local port, and only lets in whoever was written to first
#   strict   another public port for every destination, as on mobile networks
#   forward  strict, but passes UDP port 24680 on to the PC, as after UPnP or by hand
cd "$(dirname "$0")/../../.." || exit 2
[ "$(id -u)" = 0 ] || exec sudo env "PATH=$PATH" "$0" "$@"
work=$(mktemp -d)
spaces=()
cleanup() {
	for space in "${spaces[@]}"; do
		ip netns pids "$space" | xargs -r kill 2>/dev/null
		ip netns del "$space"
	done
	rm -rf "$work"
}
trap cleanup EXIT

space() { ip netns add "$1" && spaces+=("$1") && ip -n "$1" link set lo up; }

# wire <space> <name> <address> <space> <name>: a cable whose second end joins the bridge "hub", if there is one
wire() {
	ip -n "$1" link add "$2" type veth peer name "$5" netns "$4"
	ip -n "$1" addr add "$3" dev "$2"
	ip -n "$1" link set "$2" up
	ip -n "$4" link set "$5" master hub up
}

# hub <space> <address>: a switch that is also a machine with this address
hub() {
	ip -n "$1" link add hub type bridge
	ip -n "$1" addr add "$2" dev hub
	ip -n "$1" link set hub up
}

# router <space> <internet> <public address> <kind>
router() {
	space "$1"
	hub "$1" 192.168.1.1/24
	wire "$1" wan "$3/24" "$2" "$1"
	local options=()
	[ "$4" = normal ] || options=(--random-fully)
	ip netns exec "$1" sh -c '
		echo 1 >/proc/sys/net/ipv4/ip_forward
		iptables -P INPUT DROP
		iptables -P FORWARD DROP
		iptables -A FORWARD -i hub -j ACCEPT
		iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED,DNAT -j ACCEPT
		iptables -t nat -A POSTROUTING -o wan -j MASQUERADE "$@"' sh "${options[@]}"
	[ "$4" != forward ] || ip netns exec "$1" iptables -t nat -A PREROUTING -i wan -p udp --dport 24680 -j DNAT --to 192.168.1.2
}

# pc <space> <router> <address>
pc() {
	space "$1"
	wire "$1" lan "$3/24" "$2" "$1"
	ip -n "$1" route add default via 192.168.1.1
}

game() {
	local where=$1 data=$2
	shift 2
	ip netns exec "$where" env XDG_DATA_HOME="$data" timeout 60 "${GODOT:-godot}" --headless --path . res://tests/net/nat/nat.tscn -- "$@"
}

# play <case> <host's router> <guest's router, or "same"> <joined|refused>
play() {
	local id=$1 folder=$work/$1 net=n$1
	mkdir "$folder"
	space "${net}i"
	hub "${net}i" 203.0.113.1/24
	router "${net}a" "${net}i" 203.0.113.10 "$2"
	pc "${net}h" "${net}a" 192.168.1.2
	if [ "$3" = same ]; then
		pc "${net}g" "${net}a" 192.168.1.3
	else
		router "${net}b" "${net}i" 203.0.113.20 "$3"
		# On purpose the same address as the host has at home.
		pc "${net}g" "${net}b" 192.168.1.2
	fi
	game "${net}i" "$folder/s" services 203.0.113.1 >"$folder/services.log" 2>&1 &
	sleep 1
	(
		game "${net}h" "$folder/h" host 203.0.113.1 "$folder" "$4" >"$folder/host.log" 2>&1 &
		game "${net}g" "$folder/g" guest 203.0.113.1 "$folder" "$4" >"$folder/guest.log" 2>&1
		guest=$?
		wait $! && [ $guest = 0 ] && ! grep -q "SCRIPT ERROR" "$folder"/*.log && touch "$folder/passed"
	) &
	running+=($!)
}

declare -A cases=(
	[1]="normal normal joined"
	[2]="normal same joined"
	[3]="forward strict joined"
	[4]="forward normal joined"
	[5]="strict normal refused"
	[6]="normal strict refused"
)
wanted=("$@")
[ $# -gt 0 ] || wanted=(1 2 3 4 5 6)
running=()
for id in "${wanted[@]}"; do play "$id" ${cases[$id]}; done
wait "${running[@]}"
result=0
for id in "${wanted[@]}"; do
	read -r host guest outcome <<<"${cases[$id]}"
	echo "== host behind $host, guest behind $guest: $outcome"
	grep -hE '^(ok|FAIL|  )|ERROR' "$work/$id"/{host,guest}.log
	[ -f "$work/$id/passed" ] || { result=1; echo "   NOT PASSED"; }
done
exit $result
