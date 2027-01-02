class_name RoomCode
extends RefCounted
## A room code, and the secrets made from it. Whoever knows the code can find the room and read the notes
## about it. The services that pass the notes on see neither the code nor the players' addresses.

## No I, O, 0 or 1, which are easily mixed up.
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const LENGTH := 8
const MAX_NOTE_BYTES := 4096
## Makes trying out all codes against an overheard note take far longer than a room exists. About 0.1 s here.
const STRETCH := 100000

var text := ""
## The name under which the services know the room.
var topic := ""

var _cipher_key: PackedByteArray
var _seal_key: PackedByteArray
var _crypto := Crypto.new()


## `code` must have gone through clean().
func _init(code: String) -> void:
	text = code
	# The old name stays: changing it would hide rooms of older versions instead of reporting the version.
	var secret := ("RobotGame room " + code).to_utf8_buffer()
	for i in STRETCH:
		var hashing := HashingContext.new()
		hashing.start(HashingContext.HASH_SHA256)
		hashing.update(secret)
		secret = hashing.finish()
	topic = "robotgame/1/" + _derive(secret, "topic").slice(0, 16).hex_encode()
	_cipher_key = _derive(secret, "cipher")
	_seal_key = _derive(secret, "seal")


static func generate() -> String:
	var out := ""
	for byte in Crypto.new().generate_random_bytes(LENGTH):
		out += ALPHABET[byte % ALPHABET.length()]
	return out


## Accepts any spacing, dashes and lower case. "" when it cannot be a code.
static func clean(typed: String) -> String:
	var out := ""
	for letter in typed.left(40).to_upper():
		if ALPHABET.contains(letter):
			out += letter
		elif not letter in [" ", "-", "\t", "\n", "\r"]:
			return ""
	return out if out.length() == LENGTH else ""


static func pretty(code: String) -> String:
	return code.left(4) + "-" + code.substr(4)


func seal(note: Dictionary) -> PackedByteArray:
	var plain := JSON.stringify(note).to_utf8_buffer()
	var padding := 16 - plain.size() % 16
	for i in padding:
		plain.append(padding)
	var iv := _crypto.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, _cipher_key, iv)
	var body := iv + aes.update(plain)
	aes.finish()
	return _crypto.hmac_digest(HashingContext.HASH_SHA256, _seal_key, body) + body


## Null for anything that was not sealed with this code.
func open(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 64 or bytes.size() > MAX_NOTE_BYTES or bytes.size() % 16 != 0:
		return null
	var body := bytes.slice(32)
	if not _crypto.constant_time_compare(bytes.slice(0, 32), _crypto.hmac_digest(HashingContext.HASH_SHA256, _seal_key, body)):
		return null
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, _cipher_key, body.slice(0, 16))
	var plain := aes.update(body.slice(16))
	aes.finish()
	var padding := plain[-1]
	if padding < 1 or padding > 16:
		return null
	var json := JSON.new()
	if json.parse(plain.slice(0, plain.size() - padding).get_string_from_utf8()) != OK or not json.data is Dictionary:
		return null
	return json.data


func _derive(secret: PackedByteArray, purpose: String) -> PackedByteArray:
	return _crypto.hmac_digest(HashingContext.HASH_SHA256, secret, purpose.to_utf8_buffer())
