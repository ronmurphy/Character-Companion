# Two ends of a connection inside one app, with a socket's calls (StreamPeerTCP's, as core/table_net.gd
# uses them): what one end puts in, the other reads. The test party's players (core/play_test.gd) sit at
# the host's table through these, so everything between them and the host is what goes over the Wi-Fi.
extends RefCounted

var _other: WeakRef
var _in := PackedByteArray()
var _open := true

# [the host's end, the player's end]
static func pair() -> Array:
	var a = new()
	var b = new()
	a._other = weakref(b)
	b._other = weakref(a)
	return [a, b]

func poll() -> void:
	pass

func get_status() -> int:
	return StreamPeerTCP.STATUS_CONNECTED if _open else StreamPeerTCP.STATUS_NONE

func get_available_bytes() -> int:
	return _in.size()

func get_partial_data(n: int) -> Array:
	var out := _in.slice(0, n)
	_in = _in.slice(n)
	return [OK, out]

func put_partial_data(part: PackedByteArray) -> Array:
	var o = _other.get_ref()
	if not _open or o == null:
		return [ERR_CONNECTION_ERROR, 0]
	o._in.append_array(part)
	return [OK, part.size()]

func disconnect_from_host() -> void:
	_open = false
	var o = _other.get_ref()
	if o != null:
		o._open = false
