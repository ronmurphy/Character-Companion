# Explore's fog (Gabe, the DM, 2026-12-14: "a way to make the entire map a fog, and only the
# player's lights is seen, or in the case of dark vision, a small radius, like a fog of war, that is
# uncovered as the players move"; the user's pick A of mockups/shots/app/explore-fog-options.jpg):
# what the players' tokens see lifts it, for everyone, for good (core/walls.gd lift), the host does
# it as tokens move (core/table_net.gd), the phones get it, and a player's screen shows where the
# party has been in grey (ui/fx/map_shade.gd).
#   godot --headless --path app -s res://tests/explore_check.gd -- OUTDIR
extends SceneTree

const Walls := preload("res://core/walls.gd")
const Net := preload("res://core/table_net.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

# A map 20 × 10 squares, a wall down its middle (x = 10), the fog on in Explore.
func _rec(place := "day") -> Dictionary:
	return {"map": "/maps/keep.jpg", "table": true, "grid": {"x": 0.0, "y": 0.0, "w": 0.05, "h": 0.1, "feet": 5},
		"walls": [Walls.make(Vector2(10, 0), Vector2(10, 10))], "fog": true, "explore": true, "light": place, "tokens": []}

# Lifted at a point (squares)?
func _lifted(rec: Dictionary, p: Vector2) -> bool:
	return Walls.fog_seen(Walls.fog_image(rec, Vector2.ZERO, Vector2(20, 10)), Vector2.ZERO, Vector2(20, 10), p)

func _initialize() -> void:
	# ---- 1. what a token sees lifts the fog ----
	var day := _rec("day")
	ok("Explore on: the whole map fogged at first", Walls.explore_on(day) and not _lifted(day, Vector2(5, 5)) and not _lifted(day, Vector2(15, 5)))
	ok("1. daylight: lifted as far as the token sees", Walls.lift(day, [{"at": Vector2(5, 5), "eyes": 1.5}], []))
	ok("1. its side of the wall lifted, the far side not", [_lifted(day, Vector2(2, 2)), _lifted(day, Vector2(9.5, 8)), _lifted(day, Vector2(12, 5))] == [true, true, false])
	ok("1. nothing new: false", not Walls.lift(day, [{"at": Vector2(5, 5), "eyes": 1.5}], []))
	var dark := _rec("dark")
	Walls.lift(dark, [{"at": Vector2(5, 5), "eyes": 1.5}], [])
	ok("2. in the dark, no light: only round the token (night eyes)", [_lifted(dark, Vector2(5.5, 5)), _lifted(dark, Vector2(8, 5))] == [true, false])
	var torch := [{"at": Vector2(5, 5), "bright": 4.0, "dim": 8.0}]
	Walls.lift(dark, [{"at": Vector2(5, 5), "eyes": 1.5}], torch)
	ok("2. a torch: where its light falls, not past the wall", [_lifted(dark, Vector2(8, 5)), _lifted(dark, Vector2(1, 5)), _lifted(dark, Vector2(12, 5))] == [true, true, false])
	var dv := _rec("dark")
	Walls.lift(dv, [{"at": Vector2(5, 5), "eyes": 12.0}], [])
	ok("2. darkvision 60 ft: as far as it reaches, not past the wall", [_lifted(dv, Vector2(9.5, 1)), _lifted(dv, Vector2(12, 5))] == [true, false])
	# ---- 3. it stays lifted ----
	Walls.lift(dark, [{"at": Vector2(1.5, 1.5), "eyes": 1.5}], [])
	ok("3. the token walked on: where it was stays lifted", [_lifted(dark, Vector2(8, 5)), _lifted(dark, Vector2(1.5, 1.5))] == [true, true])
	var share := Walls.seen_share(dark)
	ok("3. how much is seen, for the DM's bar", share > 0.05 and share < 0.6, share)
	ok("3. what goes to the phones comes back the same", Walls.clean_seen(dark.seen) == dark.seen and Walls.clean_seen({"d": 5}).size() == 5 and Walls.clean_seen("x").is_empty())
	var moved := dark.duplicate(true)
	moved.grid["x"] = -0.05  # the DM moved the grid a square: the lifted squares stay where they were
	Walls.lift(moved, [{"at": Vector2(1.5, 1.5), "eyes": 1.5}], [])
	ok("3. the grid moved: still lifted", _lifted(moved, Vector2(8, 5)), Walls.seen_cells(moved).get("c0"))
	Walls.cover_all(dark)
	ok("3. Cover it all again: all fog", not _lifted(dark, Vector2(8, 5)) and Walls.seen_share(dark) == 0.0)
	var rooms := _rec("day")
	rooms["explore"] = false
	ok("Rooms (not Explore): a map without rooms isn't fogged, as before", _lifted(rooms, Vector2(5, 5)) and not Walls.explore_on(rooms))

	# ---- 4. the host lifts it as tokens move, and sends it ----
	var net = Net.new()
	net.role = "host"
	net.shared_file = "keep.jpg"
	var host := _rec("dark")
	host.tokens = [{"id": "a", "name": "Eri", "me": true, "c": 4, "r": 4}, {"id": "b", "name": "Tam", "owner": "dev-b", "c": 14, "r": 4},
		{"id": "g", "name": "Goblin", "c": 16, "r": 8}]
	net.ch = {"id": "eri", "maps": [host], "modifiers": [{"type": "sense", "subType": "darkvision", "value": 60}], "items": []}
	net.peers = {7: {"state": "in", "device": "dev-b", "dv": 0}}
	ok("4. the host lifts where its players see", net._lift_seen(host))
	ok("4. its own player's darkvision (60 ft); the other's night eyes; not round the goblin", [_lifted(host, Vector2(9.5, 9)), _lifted(host, Vector2(15, 5)), _lifted(host, Vector2(18, 5)), _lifted(host, Vector2(16.5, 8.5))] == [true, true, false, false])
	var guest = Net.new()
	guest.role = "guest"
	var phone := _rec("dark")
	phone.erase("explore")
	guest.ch = {"id": "tam", "maps": [phone]}
	guest._guest_message({"t": "walls", "file": "keep.jpg", "walls": host.walls, "rooms": [], "fog": true, "light": "dark", "lights": [], "dv": "rules", "nogo": [], "explore": true, "seen": host.seen})
	ok("4. a phone gets Explore and what's lifted with the walls", Walls.explore_on(phone) and _lifted(phone, Vector2(9.5, 9)))
	host.tokens[1].c = 16
	host.tokens[1].r = 2
	net._lift_seen(host)
	guest._guest_message({"t": "seen", "file": "keep.jpg", "seen": host.seen})
	ok("4. Tam walked on: the phone gets the new part", _lifted(phone, Vector2(17, 2.5)))
	guest._guest_message({"t": "seen", "file": "keep.jpg", "seen": {}})
	ok("4. covered again: none on the phone either", not phone.has("seen"))
	net.role = ""
	guest.role = ""
	net.free()
	guest.free()

	# ---- 5. a player's screen: unlifted is fog, a monster in the dark where the party has been isn't shown, the memory in grey ----
	var view := _rec("dark")
	view.tokens = [{"id": "a", "name": "Eri", "me": true, "c": 4, "r": 4}, {"id": "g", "name": "Goblin", "c": 7, "r": 4}, {"id": "g2", "name": "Goblin 2", "c": 15, "r": 4}]
	Walls.lift(view, [{"at": Vector2(5, 5), "eyes": 1.5}], [{"at": Vector2(5, 5), "bright": 4.0, "dim": 8.0}])
	var img := Image.create(200, 100, false, Image.FORMAT_RGB8)
	var shade = MapShade.new()
	root.add_child(shade)
	shade.renew(view, view.tokens, ImageTexture.create_from_image(img), Vector2.ZERO, Vector2(20, 10), false, view.tokens[0], 0)
	ok("5. the goblin where the party's been, in the dark now, isn't shown; the one past the wall neither", [shade.unseen.has(1), shade.unseen.has(2), shade.unseen.has(0)] == [true, true, false], shade.unseen)
	ok("5. the light layer has the memory (grey where the party has been)", float((shade._light.material as ShaderMaterial).get_shader_parameter("has_memo")) == 1.0)
	shade.renew(view, view.tokens, ImageTexture.create_from_image(img), Vector2.ZERO, Vector2(20, 10), true, {}, 0)
	ok("5. the DM: no memory layer", float((shade._light.material as ShaderMaterial).get_shader_parameter("has_memo")) == 0.0)
	shade.free()

	print("explore: %d failed" % fails)
	quit(1 if fails else 0)
