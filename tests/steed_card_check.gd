# The steed's card fits on a phone, every form and look in both years: a long title wraps (2024's "Your steed: Otherworldly
# Steed (Warhorse)" pushed the card off the right edge; seen 2026-12-29). And after the cast "Ride it" stays till it's
# answered (the user's pick B, 2026-12-29). Through tests/all.sh (steed_card): its own settings.
extends SceneTree
const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const Steed := preload("res://core/steed.gd")
const SrdSpells := preload("res://core/srd_spells.gd")
const Channel := preload("res://tests/channel_check.gd")  # its hero()

func _initialize() -> void:
	_run.call_deferred()

var failed := 0

# The turn strip (ui/turn_ui.gd), as far as a message asks it.
class Strip extends Control:
	var top := INF
	func covered_top(_r: Rect2) -> float:
		return top

func ok(what: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + what + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _tap(c: Control) -> void:
	while c is Label or c is MarginContainer:
		c = c.get_parent()  # (the button's panel hears it, not its words)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

# The words of the message that's up, "" without one.
static func said(sh) -> String:
	if not is_instance_valid(sh._toast_node) or sh._toast_node.is_queued_for_deletion():
		return ""
	return " / ".join(sh._toast_node.find_children("*", "Label", true, false).map(func(l): return str(l.text)))

static func btn(sh, n: String) -> Control:
	return sh._toast_node.find_child(n, true, false) if said(sh) != "" else null

func _sheet(ch: Dictionary) -> Control:
	var sh = Sheet.new()
	sh.setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 915) * K.S
	await _frames()
	return sh

# Cast for real: the form and the type tapped in their questions.
func _cast(sh, form: String) -> void:
	sh._cast(0, 2)
	for pick in [form, "Celestial"]:
		await _frames()
		for l in root.find_children("*", "Label", true, false):
			if str(l.text).to_lower() == pick.to_lower() and l.is_visible_in_tree():
				_tap(l)
				break
	await _frames(6)

func _asked(year: String) -> void:
	var spell: Dictionary = SrdSpells.find("Find Steed", year).duplicate(true).merged({"source": "Paladin", "prepared": true}, true)
	var ch: Dictionary = Channel.hero("Paladin", 5, [], year, {"speeds": {"walk": 30}, "spells": [spell], "abilities": {"str": {"base": 16}, "cha": {"base": 16}},
		"spellSlots": {"standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 2, "used": 0}]}})
	var sh = await _sheet(ch)
	sh.tab = "Spells"
	sh.rebuild()
	await _frames()
	await _cast(sh, "Warhorse")
	ok(year + ": cast on the Spells tab, it asks", not Steed.of(ch).is_empty() and btn(sh, "ToastRideIt") != null and btn(sh, "ToastNotNow") != null and "lightning bolt" in said(sh), said(sh))
	if btn(sh, "ToastRideIt") == null:
		sh.queue_free()
		return
	var r: Rect2 = sh._toast_node.get_child(0).get_global_rect()
	ok(year + ": …within the phone's width", r.position.x >= 0.0 and r.end.x <= sh.size.x + 0.5, r)
	ok(year + ": …and doesn't fade", sh._toast_node.modulate.a == 1.0 and sh._toast_node.has_meta("asks"))
	sh.tab = "Sheet"
	sh.rebuild()
	await _frames()
	ok(year + ": another tab: still asked", btn(sh, "ToastRideIt") != null, said(sh))
	sh._toast_now("Longsword", "17 to hit", "17", 0.1)
	await _frames()
	ok(year + ": another message takes its place…", "17 to hit" in said(sh) and btn(sh, "ToastRideIt") == null, said(sh))
	var t0 := Time.get_ticks_msec()
	while btn(sh, "ToastRideIt") == null and Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	ok(year + ": …and it's back after that one", btn(sh, "ToastRideIt") != null, said(sh))
	# What its review found (2026-12-29): a window open, the layer in use, the turn strip, the steed gone meanwhile.
	sh._rest_menu()
	await _frames()
	ok(year + ": a window opens: out of its way", is_instance_valid(sh._toast_node) and not sh._toast_node.is_visible_in_tree())
	sh._toast_now("Longsword", "17 to hit", "17", 0.1)
	await create_timer(0.8).timeout
	ok(year + ": …nor over it when another message ends", not is_instance_valid(sh._toast_node) or not sh._toast_node.is_visible_in_tree(), said(sh))
	sh._lift.get_parent().queue_free()
	await _frames()
	ok(year + ": …back as it closes", btn(sh, "ToastRideIt") != null and sh._toast_node.is_visible_in_tree(), said(sh))
	var host := Control.new()
	host.size = sh.size
	root.add_child(host)
	sh.toast_host = host
	await _frames()
	ok(year + ": the sheet folded: over the map", btn(sh, "ToastRideIt") != null and sh._toast_node.get_parent() == host)
	var strip := Strip.new()
	strip.add_to_group("cc_turn_ui")
	root.add_child(strip)
	strip.top = host.size.y - 300 * K.S
	await _frames()
	ok(year + ": …the turn strip comes: above it", sh._toast_node.get_child(0).get_global_rect().end.y <= strip.top, [sh._toast_node.get_child(0).get_global_rect(), strip.top])
	strip.top = INF
	await _frames()
	ok(year + ": …and down again as it goes", sh._toast_node.get_child(0).get_global_rect().end.y > host.size.y - 60 * K.S)
	strip.queue_free()
	var kept: Dictionary = ch.state.steed
	ch.state.steed = kept.merged({"id": "gone"}, true)
	await _frames()
	ok(year + ": …the steed gone: the question too", said(sh) == "", said(sh))
	ch.state.steed = kept
	sh._steed_asks({"id": str(kept.id), "title": "Find Steed", "lines": [["Your steed", Color.WHITE]]})
	await _frames()
	host.visible = false
	await _frames()
	ok(year + ": the sheet docked again: on the sheet", btn(sh, "ToastRideIt") != null and sh._toast_node.get_parent() == sh.overlay)
	host.queue_free()
	await _frames()
	sh.queue_free()  # the phone turned: a new sheet
	sh = await _sheet(ch)
	await _frames()
	ok(year + ": the phone turned: still asked", btn(sh, "ToastRideIt") != null, said(sh))
	if btn(sh, "ToastRideIt") != null:
		_tap(btn(sh, "ToastRideIt"))
	await _frames()
	ok(year + ": Ride it: on its back, at its speed", Steed.riding(ch) and Steed.speeds(ch).size() > 0 and "You're riding it" in said(sh) and "To get off" in said(sh), said(sh))
	var bolts: Array = sh.status_list().filter(func(x): return x.key == "effect")
	var off := []
	for x in bolts:
		x.info.call()
		await _frames()
		off.append(sh._lift.find_children("*", "Label", true, false).any(func(l): return str(l.text) == "Get off"))
		sh._lift.get_parent().queue_free()
		await _frames(2)
	ok(year + ": …every lightning bolt on the Sheet tab has Get off", bolts.size() == 2 and not false in off, [bolts.map(func(x): return x.name), off])
	sh._toast_node.queue_free()
	sh.rebuild()
	await _frames()
	ok(year + ": …and not asked again", said(sh) == "", said(sh))
	await _cast(sh, "Warhorse")
	ok(year + ": cast again: a new one, not ridden, asked again", not Steed.riding(ch) and btn(sh, "ToastNotNow") != null, said(sh))
	if btn(sh, "ToastNotNow") != null:
		_tap(btn(sh, "ToastNotNow"))
	sh.rebuild()
	await _frames()
	ok(year + ": Not now: gone for good, still off it", said(sh) == "" and not Steed.riding(ch) and not Steed.of(ch).is_empty(), said(sh))
	ch.spellSlots.standard[1].used = 0
	await _cast(sh, "Warhorse")
	sh.steed_info()
	await _frames()
	for l in sh._lift.find_children("*", "Label", true, false):
		if str(l.text) == "Dismiss":
			_tap(l)
	await _frames(6)
	ok(year + ": dismissed on its card: no longer asked", Steed.of(ch).is_empty() and said(sh) == "", said(sh))
	sh.queue_free()
	await _frames()

func _run() -> void:
	await _asked("2014")
	await _asked("2024")
	var asked := failed
	var ran := 0
	for w in [360, 412]:
		for year in ["2014", "2024"]:
			var ch: Dictionary = Channel.hero("Paladin", 5, [], year, {"abilities": {"str": {"base": 16}, "cha": {"base": 16}}})
			var sh = Sheet.new()
			sh.setup(ch)
			root.add_child(sh)
			sh.size = Vector2(w, 915) * K.S
			for i in 3:
				await process_frame
			for form in Steed.choices(ch).forms:
				Steed.start(ch, Steed.make(ch, str(form), "Celestial", 2, 6), "sd1")
				sh.steed_info()
				for i in 3:
					await process_frame
				var card: Control = sh._lift
				var r := card.get_global_rect()
				ran += 1
				if r.position.x < 0.0 or r.end.x > sh.get_global_rect().end.x + 0.5 or r.size.x < 100.0:
					failed += 1
					print("FAIL the %s steed's card, %s, on a phone %d wide: %s" % [year, form, w, r])
				else:
					print("PASS the %s steed's card, %s, fits a phone %d wide" % [year, form, w])
				card.get_parent().queue_free()
				await process_frame
			sh.queue_free()
			await process_frame
	print("asked: %d failed, cards: %d failed" % [asked, failed - asked])
	if ran < 8:
		failed += 1
		print("FAIL only %d cards were looked at" % ran)
	print("steed_card: %d failed" % failed)
	quit(1 if failed else 0)
