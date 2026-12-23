class_name Link
## Thin message layer over ENet. A message is an Array whose first item is its name.
## No objects are ever decoded from the wire.

signal opened(peer: int)
signal closed(peer: int)
signal message(peer: int, msg: Array)

var enet := ENetMultiplayerPeer.new()
var live := false
var _up := {}  # connected peers

func listen(port: int, bind := "*") -> Error:
	enet.set_bind_ip(bind)
	var e := enet.create_server(port, 4000)
	return _setup(e)

func dial(host: String, port: int) -> Error:
	var e := enet.create_client(host, port)
	return _setup(e)

func _setup(e: Error) -> Error:
	if e != OK:
		return e
	enet.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	enet.peer_connected.connect(func(p: int) -> void:
		_up[p] = true
		enet.get_peer(p).set_timeout(32, 6000, 12000)
		opened.emit(p))
	enet.peer_disconnected.connect(func(p: int) -> void:
		_up.erase(p)
		closed.emit(p))
	live = true
	return OK

func up() -> Array:
	return _up.keys()

## Returns false once a dialled link is dead.
func poll() -> bool:
	if not live:
		return false
	enet.poll()
	while live and enet.get_available_packet_count() > 0:
		var p := enet.get_packet_peer()
		var bytes := enet.get_packet()
		if bytes.size() < 8:
			continue
		var m: Variant = bytes_to_var(bytes)
		if m is Array and m.size() > 0 and m[0] is String:
			message.emit(p, m)
	if live and enet.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		live = false
	return live

func send(peer: int, msg: Array, reliable := true) -> void:
	if not live or not _up.has(peer) or enet.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var ep := enet.get_peer(peer)
	if ep == null or ep.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return
	enet.set_target_peer(peer)
	enet.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	enet.put_packet(var_to_bytes(msg))

func kick(peer: int) -> void:
	if live and _up.has(peer):
		enet.disconnect_peer(peer)

func close() -> void:
	if live:
		live = false
		enet.close()

## True when m[1..] matches the given types (ints are accepted as floats).
static func ok(m: Array, types: Array) -> bool:
	if m.size() != types.size() + 1:
		return false
	for i in types.size():
		var t := typeof(m[i + 1])
		if t != types[i] and not (types[i] == TYPE_FLOAT and t == TYPE_INT):
			return false
		if t == TYPE_FLOAT and not is_finite(m[i + 1]):
			return false
	return true
