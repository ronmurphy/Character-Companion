# The player's Light button (the user, 2026-12-10: "the player's light source should be baised on
# their carried gear ... for the players, however, we could build in to the bar a "light" buttton,
# then they tap this, it shows like in A the carried gear, they choose. then they can tap the same
# Light button in the toolbar to extinguish it"; A of mockups/shots/app/torch-options.jpg). The
# button shows where it's dim or dark, or while you carry a light; tapped, the lights in your gear
# (Walls.gear_lights) in a small card under it; lit, a tap puts it out. The light shows on every
# screen (TableNet.light_my_token). The map sideways (ui/map_view.gd) and the phone held upright
# (ui/table_map.gd) both use it.
# Darkvision (the user, 2026-12-14: "if the player has darkvision, then let that be a light
# choice"; A of mockups/shots/app/darkvision-light-options.jpg): a character with darkvision has it
# as the card's first row, and the button says Darkvision while nothing's lit. The map shows the
# dark in grey on its own either way (Walls.sight_image); picking it puts your light out.
#   LightPick.wanted(net, rec, me_tk)   # show the button?
#   LightPick.content(t, lit, dv)       # the button's flame (or eye) and words, for the host's own chip
#   LightPick.left(ch, lit)             # its time left, short, by the DM's clock ("" none), for content too
#   LightPick.vision(ch)                # the character's darkvision in feet (0 none)
#   LightPick.tap(host, t, ch, net, rect, lit, after)  # host: the button's screen; rect: its place there
extends Control

const K := preload("res://ui/kit.gd")
const Walls := preload("res://core/walls.gd")
const GearUse := preload("res://core/gear_use.gd")
const Clock := preload("res://core/clock.gd")
const U := preload("res://core/util.gd")
const MapShade := preload("res://ui/fx/map_shade.gd")
const Edition := preload("res://core/edition.gd")
const Fight := preload("res://core/fight.gd")
const Effects := preload("res://core/effects.gd")
const ItemRules := preload("res://core/item_rules.gd")
const Shine := preload("res://core/shine.gd")
const Veils := preload("res://core/veils.gd")

const NAMES := {"torch": "Torch", "lantern": "Lantern", "candle": "Candle", "lamp": "Lamp", "brazier": "Brazier", "spell": "Light spell", "light": "Light spell", "flame": "Continual Flame", "flame+": "Continual Flame", "hood": "Hood down", "daylight": "Daylight", "invocation": "Candle of Invocation", "flame tongue": "Flame Tongue", "sun blade": "Sun Blade", "bright gem": "Gem of Brightness", "bright robe": "Robe of Scintillating Colors"}

var t: Dictionary
var _quit_back := true

# Shown to a player at the table, on its map, with a token there: where it's dim or dark, or while
# they carry a light (to put it out).
static func wanted(net, rec: Dictionary, me_tk: Dictionary) -> bool:
	if net == null or net.role == "" or net.is_dm() or me_tk.is_empty():
		return false
	return Walls.token_light(me_tk) != "" or Walls.place(rec) != "day"

# The character's darkvision in feet (0 none), from their sheet.
static func vision(ch: Dictionary) -> int:
	return MapShade.darkvision(ch)

# A small flame, then "Light" (out) or "Light · Torch" (lit, in the bar's dark words on gold). Out,
# with darkvision (dv, feet): an eye and "Darkvision", what you see by.
static func content(t: Dictionary, lit: String, dv := 0, sense := "Darkvision", time := "") -> Control:
	if lit == "" and dv > 0:
		return K.HB(5, [K.center_v(K.glyph("eye", t.text, 16)), K.center_v(K.L(sense, t.fb, 13, t.text))])
	var col: Color = t.bg.fill2 if lit != "" else t.text
	# Lit: the flame in a dark ring, to show on the gold.
	var fl := K.drawn(Vector2(16, 16), func(c: Control): MapShade.flame(c, c.size / 2 + (Vector2.ZERO if lit != "" else Vector2(0, 1) * K.S), (8 if lit != "" else 9) * K.S, lit != ""))
	fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := "Light" if lit == "" else "Light spell" if lit == "light" else "Light · " + str(NAMES.get(lit, "on"))
	if lit != "" and time != "":
		words += " · " + time
	return K.HB(5, [K.center_v(fl), K.center_v(K.L(words, t.fb, 13, col))])

static func left(ch: Dictionary, lit: String) -> String:
	var r: Dictionary = GearUse.light_of(ch)
	return Shine.badge(ch, r) if not r.is_empty() and str(r.get("k", "")) == lit else ""

# What lighting this one takes on your turn: SRD 5.1's Tinderbox "to light a torch ... takes an action", SRD 5.2's "to
# light a Candle, Lamp, Lantern, or Torch ... takes a Bonus Action" (nobody's asked for the Tinderbox itself). "cast": the
# Light cantrip, cast here. "": it shines already (a blade ablaze, Daylight cast from the sheet).
static func takes(ch: Dictionary, k: String, name: String) -> String:
	if k in ["torch", "candle", "lamp", "lantern", "hood"]:
		return "bonus" if Edition.of(ch) == "2024" else "action"
	if k == "invocation":
		return "action"
	return "cast" if k == "light" else ""

static func _cantrip(ch: Dictionary) -> Dictionary:
	for sp in U.ag(ch, "spells"):
		if sp is Dictionary and str(sp.get("name", "")).strip_edges().to_lower() == "light":
			return sp
	return {}

# Why it can't be lit now (the turn lock), or "".
static func _why(net, ch: Dictionary, cost: String) -> String:
	if cost == "cast":  # what casting it checks, as from the sheet (ui/sheet.gd _no_casting)
		var no := Effects.no_casting(ch, "Light", _cantrip(ch))
		if no != "":
			return no
		var worn := ItemRules.untrained(ch, [], true)
		if worn != "":
			return "You can't cast spells while wearing %s: you're not trained with it. Take it off first (Gear)." % worn
	return "" if cost == "" else net.act_block(cost, 0, {"spell": _cantrip(ch)} if cost == "cast" else {})

# Lit in a fight, on your turn: what it takes is spent, and the history says so.
static func _spend(net, ch: Dictionary, cost: String, name: String) -> void:
	if cost == "" or not net.is_my_turn():
		return
	var bonus := cost == "bonus"
	net.turn_use("bonus" if bonus else "action", ("Bonus: " if bonus else "") + "Light: " + name)
	if bonus:
		net.my_turn()["bonus_by"] = "Light: " + name
	if cost == "cast":
		net.spell_cast(Fight.spell_info(_cantrip(ch), ch))
	net.log_put({"k": "gear", "who": net.char_name(ch), "name": name, "to": "", "said": "lit: it takes the %s" % ("bonus action" if bonus else "action"), "at": Time.get_unix_time_from_system()})

# Lit: out. Out: the card with your gear's lights, under the button (over it near the bottom).
static func tap(host: Node, theme: Dictionary, ch: Dictionary, net, rect: Rect2, lit: String, after := Callable()) -> void:
	if net == null:
		return
	if lit != "":
		var glow := Walls.glow_of(ch)
		if glow != "" and lit == glow:
			net.say("light", "Your %s lights the way while it's on. Put it out in Status, or with a bonus action on your turn." % NAMES[glow], 5.0)
			return
		net.light_my_token("")
		if glow != "":
			net.light_my_token(glow)  # the blade under it
		if after.is_valid():
			after.call()
		return
	var vp := host.get_viewport()  # the card goes over the button's own screen
	var old := vp.get_node_or_null("LightPick")
	if old != null:
		old.free()
	var p = load("res://ui/light_pick.gd").new()
	p.name = "LightPick"
	p.t = theme
	vp.add_child(p)
	p._build(ch, net, rect, after)

func _enter_tree() -> void:
	add_to_group("cc_modal")
	_quit_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false

func _exit_tree() -> void:
	get_tree().quit_on_go_back = _quit_back

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and load("res://ui/back_rule.gd").once(self):  # Android 16 sends it twice
		queue_free()

func _build(ch: Dictionary, net, rect: Rect2, after: Callable) -> void:
	K.full(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := K.VB(4)
	v.name = "LightList"
	var dv := vision(ch)
	var head := "how you see in the dark" if dv > 0 else "from your gear"
	if net.is_my_turn():
		head = "lighting one takes %s" % ("a bonus action" if Edition.of(ch) == "2024" else "your action")
	v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, K.VB(0, [K.L("Light", t.fh, 17, t.text), K.L(head, t.fb, 12, t.text2)]), [8, 2, 8, 6]))
	# Darkvision first: no light, the dark in grey out to its range (gold-edged while nothing's lit:
	# the card opens only then).
	if dv > 0:
		var eye := K.glyph("eye", t.accent, 18)
		var drow := K.P({"fill": Color(t.text, 0.04), "radius": 8, "border": t.accent, "bw": 1.5}, K.HB(8, [K.center_v(eye), K.expand(K.L("Darkvision", t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})), K.center_v(K.L("%d ft, in grey" % dv, t.fb, 12, t.text2))]), [10, 9, 10, 9])
		drow.name = "Light_darkvision"
		K.on_tap(drow, func():
			net.light_my_token("")
			queue_free()
			if after.is_valid():
				after.call())
		drow.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(drow)
	var lights := Walls.gear_lights(ch)
	for g in lights:
		var k := str(g.k)
		var sz: Array = Walls.LIGHTS.get(k, [0, 0])
		var name := str(g.name) + (" ×%d" % int(g.n) if int(g.n) > 1 else "")
		var sub := "%d ft bright, %d dim" % [int(sz[0]), int(sz[1]) - int(sz[0])] if int(sz[0]) > 0 else "%d ft, dim" % int(sz[1])
		if k == "invocation":
			sub += ", an action to light"
		# By the DM's game clock it burns down (core/gear_use.gd light_on): a started one says what's left of it, a
		# lamp needs oil.
		var dry := false
		if net.the_clock().get("on", false) == true and GearUse.BURNS.has(k):
			var burns := GearUse.fuel(ch, k, str(g.name))
			dry = burns.is_empty()
			if dry:
				sub = "no oil left"
			elif int(U.num(burns.get("burnt", 0))) > 0:
				sub = "%s left" % Clock.left_words(int(GearUse.BURNS[k]) - int(U.num(burns.burnt)))
		var fl := K.drawn(Vector2(16, 18), func(c: Control): MapShade.flame(c, c.size / 2, 11 * K.S, false))
		var row := K.P({"fill": Color(t.text, 0.04), "radius": 8}, K.HB(8, [K.center_v(fl), K.expand(K.L(name, t.fb, 15, t.text, HORIZONTAL_ALIGNMENT_LEFT, {"clip": true})), K.center_v(K.L(sub, t.fb, 12, t.text2))]), [10, 9, 10, 9])
		row.name = "Light_" + k
		var cost := takes(ch, k, str(g.name))
		if dry or _why(net, ch, cost) != "":
			row.modulate.a = 0.5
		K.on_tap(row, func():
			if dry:
				return
			var why := _why(net, ch, cost)
			if why != "":
				net.say("turn", why, net.read_secs(why))
				return
			net.light_my_token(k, str(g.name))
			_spend(net, ch, cost, str(g.name))
			if cost == "cast":  # the Light cantrip, cast here: as the sheet's cast says it (ui/sheet.gd _lit_in_fog)
				# What casting ends, as from the sheet: hiding, an Invisibility.
				var said: Array = load("res://core/reactions.gd")._ended(ch, {"kind": "spell", "i": U.ag(ch, "spells").find(_cantrip(ch))}, 0) if not _cantrip(ch).is_empty() else []
				if said.size():
					net._saved()
					net._tell_sheets(0)
				for tk in net.table_tokens():
					if tk is Dictionary and net._mine_tk(tk):
						var foggy: String = load("res://core/spell_light.gd").fog_words(net.host_rec(), Veils.mid(tk))
						if foggy != "":
							said.append(foggy)
						break
				if said.size():
					net.say("light", " ".join(said), net.read_secs(" ".join(said)))
			queue_free()
			if after.is_valid():
				after.call())
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(row)
	if lights.is_empty():
		var l := K.L("Nothing in your gear gives light: no torch, lantern, candle or lamp. The DM can give you one with the Light tool.", t.fb, 14, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
		l.name = "NoLight"
		v.add_child(K.P({"fill": Color(0, 0, 0, 0)}, l, [8, 4, 8, 8]))
	var card := K.P(t.sheet, v, [12, 10, 12, 10])
	card.name = "LightCard"
	var w := 300 * K.S
	card.custom_minimum_size = Vector2(w, 0)
	add_child(card)
	# Under the button; over it when the button is low on the screen (the upright phone's, at the
	# picture's foot). Kept on the screen.
	var vp := get_viewport_rect().size
	var x := clampf(rect.position.x, 8 * K.S, maxf(8 * K.S, vp.x - w - 8 * K.S))
	var wcard: WeakRef = weakref(card)
	var place := func():
		var c2 = wcard.get_ref()
		if c2 == null:
			return
		var h: float = c2.get_combined_minimum_size().y
		var y := rect.end.y + 6 * K.S
		if y + h > vp.y - 8 * K.S:
			y = maxf(8 * K.S, rect.position.y - 6 * K.S - h)
		c2.position = Vector2(x, y)
		c2.size = Vector2(w, h)
	place.call()
	place.call_deferred()
	# Only a press outside the card closes it.
	gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and not card.get_global_rect().has_point(ev.global_position):
			queue_free())
