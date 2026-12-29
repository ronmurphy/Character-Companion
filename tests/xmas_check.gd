# What a round on the tablet found (2026-12-29), the small ones: a Spiritual Weapon isn't one of its attacks, and what's taken
# back leaves its turn's list; it's still out after the DM's app was closed; "No damage" before the save is rolled; the 3D
# map's buttons in a fight; the box that asked for a fight already picked up; the themes under the turn order; "(while on)"
# behind Pack Tactics; History under the turn strip. And from their review: a hit not sent yet isn't lost to Take it back, a
# save, a heal or another's turn. With tests/monster_cast_check.gd's table and helpers. Through
# tests/all.sh (xmas): its own settings. -- OUT_DIR
extends "res://tests/monster_cast_check.gd"

const FightPick := preload("res://ui/fight_pick.gd")
const TurnUi := preload("res://ui/turn_ui.gd")
const DmHome := preload("res://ui/dm_home.gd")
const Storage := preload("res://core/storage.gd")
const OF_THESE := 40

# The real turn panel (ui/turn_ui.gd) with a strip put where a check wants it, in the window.
func strip() -> Control:
	var tu := TurnUi.new()
	root.add_child(tu)
	tu.set_process(false)
	tu._strip = PanelContainer.new()
	tu._strip.visible = false
	tu.add_child(tu._strip)
	return tu

func put(tu: Control, r: Rect2) -> void:
	tu._strip.visible = r.size.x > 0
	tu._strip.size = r.size
	tu._strip.position = r.position

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_words_of()
	await _table()
	await _bonus()
	await _rays()
	await _unsent()
	await _after_close()
	await _due()
	await _drawer()
	await _pick()
	await _pad()
	mv.queue_free()
	await _frames()
	net.fight = {}
	net.role = ""
	await _themes()
	if ran != OF_THESE:
		print("FAIL %d checks ran, not %d: one crashed on the way (or OF_THESE is old)" % [ran, OF_THESE])
		failed += 1
	print("xmas: %d failed" % failed)
	quit(1 if failed else 0)

func _words_of() -> void:
	ok("Pack Tactics says itself what it hangs on", Play._why(["Pack Tactics: Pal is next to Grik"], "adv") == "Pack Tactics: Pal is next to Grik", Play._why(["Pack Tactics: Pal is next to Grik"], "adv"))
	ok("…Prone is still on", Play._why(["Prone"], "dis") == "Prone (while on)")
	ok("…both", Play._why(["Pack Tactics: Pal is next to Grik", "Reckless Attack", "next roll"], "adv") == "Reckless Attack (while on) and Pack Tactics: Pal is next to Grik and the one-roll advantage (used up now)",
		Play._why(["Pack Tactics: Pal is next to Grik", "Reckless Attack", "next roll"], "adv"))

# Its turn's list, a line each: "Bonus · Spiritual Weapon → Eri: MISS, 10 vs…".
func lines() -> Array:
	var p := DmCard.turn_panel(mv, gob)
	var got := p.find_children("Done*", "Control", true, false).map(func(c): return " ".join(words(c)))
	p.free()
	return got

func its_turn() -> void:
	mv.monster_turn = {}
	mv._sync_turn()

func again_later() -> void:
	net.fight.round = int(net.fight.round) + 1
	its_turn()

func _bonus() -> void:
	fresh("priest")
	its_turn()
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	ok("a priest's Spiritual Weapon: rolled, and none of its attacks made", DmCard.done_n(mv) == 1 and DmCard.attack_count(mv, gob) == [0, 1], [mv.monster_turn, DmCard.attack_count(mv, gob)])
	ok("…its answer is showing: not in the list as well", lines().is_empty(), lines())
	await child_tap("TakeBack")
	ok("…taken back: gone from the list", lines().is_empty() and DmCard.attack_count(mv, gob) == [0, 1], lines())
	await press("Spiritual Weapon, level 2")
	level_tap("cantrips")
	await press("Sacred Flame")
	var l := lines()
	ok("…cast again, then a Sacred Flame: the list has the second roll, as a bonus action", l.size() == 1 and str(l[0]).begins_with("Bonus · Spiritual Weapon"), l)
	var mace := -1
	var acts := DmCard._acts(Monsters.of(gob))
	for i in acts.size():
		if str(acts[i].name) == "Mace":
			mace = i
	state().lines = DmCard._roll(Monsters.of(gob), acts[mace], mv, state(), gob)
	ok("…its mace: the one attack it has", DmCard.attack_count(mv, gob) == [1, 1], DmCard.attack_count(mv, gob))
	state().lines = DmCard._roll(Monsters.of(gob), acts[mace], mv, state(), gob)
	ok("…a second one: over", DmCard.attack_count(mv, gob) == [2, 1] and lines().size() == 2 and str(lines()[1]).begins_with("1st · Mace"), lines())
	again_later()
	state().lines = []
	await child_tap("CastAgain")
	ok("…next turn, the weapon again: still none of its attacks", DmCard.done_n(mv) == 1 and DmCard.attack_count(mv, gob) == [0, 1], mv.monster_turn)

func _rays() -> void:
	# Any monster's spell with more than one ray: one attack for the cast, the rest beside it.
	for y in ["2014", "2024"]:
		for key in Monsters.all(y):
			for g in Cast.of(Monsters.stats(str(key), y)):
				for x in g.spells:
					if int(Cast.action(x, y, int(g.level)).get("times", 1)) < 2 or not Cast.action(x, y, int(g.level)).has("hit"):
						continue
					fresh(str(key), y)
					its_turn()
					state()["target"] = "Eri"
					await DmCast.cast(mv, gob, Monsters.of(gob), state(), g, x, y, false, false)
					await DmCast.cast(mv, gob, Monsters.of(gob), state(), g, x, y, false, true)
					ok("%s's %s, two rays: one attack made" % [key, x.name], DmCard.done_n(mv) == 2 and DmCard.attack_count(mv, gob)[0] == 1, mv.monster_turn)
					return
	ok("a monster with rays", false)

# The priest's mace, rolled again (a new turn) till it hits. first: what it does before, that turn.
func mace_hits(first := Callable()) -> void:
	for n in 200:
		fresh("priest")
		its_turn()
		if first.is_valid():
			await first.call()
		var mace: Dictionary = DmCard._acts(Monsters.of(gob)).filter(func(a): return str(a.name) == "Mace")[0]
		state().lines = DmCard._roll(Monsters.of(gob), mace, mv, state(), gob)
		mv._show_token_bar()
		if not state().send.get("miss", false):
			return

# Is the Mace's hit in its turn's list, with its Send?
func parked() -> bool:
	var p := DmCard.turn_panel(mv, gob)
	var got := p.find_children("Done*", "Control", true, false).filter(func(c): return has_word(words(c), "Mace") and c.find_child("SendParked", true, false) != null)
	p.free()
	return got.size() == 1

func _unsent() -> void:
	var weapon := func():
		level_tap("2nd level")
		await press("Spiritual Weapon, level 2")
	await mace_hits(weapon)
	var dmg: int = int(state().send.dmg)
	await child_tap("TakeBack")
	ok("a weapon cast, then its mace hits, the cast taken back: the mace's answer and Send stay", used("2nd level") == 0 and str(state().get("send", {}).get("attack", "")) == "Mace" and int(state().send.dmg) == dmg and state().lines.size() > 0 and lines().is_empty() and DmCard.attack_count(mv, gob) == [1, 1], [state(), lines()])
	await mace_hits()
	await weapon.call()
	await child_tap("TakeBack")
	ok("…the mace first: the weapon's answer goes, the mace waits in the list", state().lines.is_empty() and not state().has("send") and parked(), [state(), lines()])
	# The weapon with the DM's own dice, half typed and done.
	fresh("priest")
	its_turn()
	level_tap("2nd level")
	await child_tap("CastTyped")
	await child_tap("TakeBack")
	ok("…taken back before its dice are typed: no boxes left", int(state().typing) == -1 and used("2nd level") == 0, state())
	await child_tap("CastTyped")
	var r: Control = DmCard._result(mv, gob, Monsters.of(gob), DmCard._acts(Monsters.of(gob)), state())
	root.add_child(r)
	for le in r.find_children("*", "LineEdit", true, false):
		le.text = "19"
	tap(_up(r.find_children("*", "Label", true, false).filter(func(c): return c.text == "Done ›")[0]))
	await _frames()
	r.queue_free()
	var typed: bool = state().lines.size() > 0 and state().has("send")
	await child_tap("TakeBack")
	ok("…and after: its answer goes too", typed and state().lines.is_empty() and not state().has("send") and lines().is_empty(), [typed, state(), lines()])
	await mace_hits()
	DmCard._check_roll(mv, gob, state(), "WIS save", 3)
	ok("the mace hits, then its own save: the hit waits in the list", not state().has("send") and parked(), [state(), lines()])
	await mace_hits()
	level_tap("1st level")
	await press("Cure Wounds, level 1")
	ok("…a heal: too", has_word(state().lines.map(func(l): return l[0]), "Heals") and parked(), [state(), lines()])
	await mace_hits()
	var cur = net.fight.cur
	net.fight["cur"] = "eri"
	mv._sync_turn()
	mv.monster_turn["done"] = [{"a": "Bite", "to": "Eri", "w": "HIT", "after": ""}]
	DmCard._anew(mv, gob, state())
	ok("…a roll in another's turn: not in that one's list", not mv.is_turn_of(gob) and mv.monster_turn.done.size() == 1 and not mv.monster_turn.done[0].has("send"), [mv.monster_turn])
	net.fight["cur"] = cur
	# A guest DM's tokens come anew from the host while the DM picks a place or it walks.
	fresh("priest")
	its_turn()
	var x := {}
	var g := {}
	for gr in Cast.of(Monsters.of(gob)):
		for sp in gr.spells:
			if str(sp.name) == "Spiritual Weapon" and int(gr.level) == 2:
				x = sp
				g = gr
	gob.erase("keeps")
	var old: Dictionary = gob.duplicate(true)
	await DmCast.cast(mv, old, Monsters.of(gob), state(), g, x, "2014", false, false)
	ok("cast on a token that came anew since: the slot's gone from the one on the map", used("2nd level") == 1 and gob.get("keeps", {}).has("Spiritual Weapon") and not old.get("keeps", {}).has("Spiritual Weapon"), [gob.get("day"), old.get("day"), gob.get("keeps"), old.get("keeps")])

func _after_close() -> void:
	fresh("priest")
	its_turn()
	level_tap("2nd level")
	await press("Spiritual Weapon, level 2")
	# The app closed and opened: the map as it was saved, nothing of the card's own.
	var saved = JSON.parse_string(JSON.stringify(gob.get("keeps", {})))
	mv.card_state.clear()
	gob["keeps"] = saved
	ok("the same turn: not again", not shown("CastAgain"))
	again_later()
	ok("after the DM's app was closed: the weapon is still out", shown("CastAgain") and used("2nd level") == 1, [gob.get("keeps"), state().get("keeps")])
	await child_tap("CastAgain")
	ok("…and strikes, with no slot", used("2nd level") == 1 and state().lines.any(func(x): return str(x[0]).contains("Hit:")), state().lines)
	await child_tap("KeepsOver")
	mv.card_state.clear()
	ok("…over by the DM's word: it stays so", not shown("CastAgain"), gob.get("keeps"))
	gob["keeps"] = saved
	net.fight["id"] = "another"
	mv.card_state.clear()
	again_later()
	ok("…not in another fight", not shown("CastAgain"))
	# A guest DM's: the host keeps it, well formed.
	var hers := {"id": "g1", "c": gob.c, "r": gob.r, "keeps": saved}
	gob.erase("keeps")
	net._dm_tokens([hers], [])
	ok("a guest DM's: the host has it", gob.get("keeps") is Dictionary and gob.keeps.has("Spiritual Weapon") and str(gob.keeps["Spiritual Weapon"].g) == "2nd level", gob.get("keeps"))
	net._dm_tokens([hers.merged({"keeps": {}}, true)], [])
	ok("…and lets go of it", not gob.has("keeps"))

func _due() -> void:
	var th := Themes.get_theme("obsidian")
	var holder := MarginContainer.new()
	root.add_child(holder)
	var s := {"kind": "wait", "who": "Vex (Priest)", "what": "Sacred Flame", "to": "Eri", "hid": "", "dev": "dev1", "ab": "dex", "dc": 13, "bonus": 0,
		"half": false, "only": false, "applied": 0, "type": "", "done": false, "ev": "", "luck": ""}
	var c := HitCard._dm_group(self, th, net, [s], holder)
	ok("a save still to come: it says which, not \"No damage\"", has_word(words(c), "DEX save, DC 13") and not has_word(words(c), "No damage"), words(c))
	await _frames()
	c.queue_free()
	c = HitCard._dm_group(self, th, net, [s.merged({"done": true, "said": "DEX save: their d20 (15) + 2 = 17 vs DC 13: made it"}, true)], holder)
	ok("…made: no damage", has_word(words(c), "No damage"), words(c))
	await _frames()
	c.queue_free()
	holder.queue_free()
	await _frames()

func _drawer() -> void:
	mv.size = root.get_visible_rect().size
	await _frames()
	var tu := strip()
	CombatLog.toggle(mv)
	await _frames()
	var card: Control = mv.get_node("CombatLog").get_child(0)
	ok("History with no strip: to the bottom", absf(card.get_rect().end.y - mv.size.y) < 1.0, [card.get_rect(), mv.size])
	var y: float = mv.size.y - 90 * K.S
	put(tu, Rect2(100 * K.S, y, mv.size.x - 110 * K.S, 84 * K.S))
	mv.strip_moved.emit()
	ok("…on your turn: it ends above the strip", card.get_rect().end.y <= y and card.get_rect().end.y > y - 20 * K.S, [card.get_rect(), y])
	put(tu, Rect2(0, y, 60 * K.S, 84 * K.S))
	mv.strip_moved.emit()
	ok("…a strip beside it: to the bottom", absf(card.get_rect().end.y - mv.size.y) < 1.0, card.get_rect())
	# The strip says so itself when it comes and goes.
	var said := [0]
	var on := func(): said[0] += 1
	mv.strip_moved.connect(on)
	tu._map = mv
	put(tu, Rect2(100 * K.S, y, mv.size.x - 110 * K.S, 84 * K.S))
	tu._foot_said()
	tu._foot_said()
	ok("the strip came: said once, and History's shorter", said[0] == 1 and card.get_rect().end.y <= y, [said, card.get_rect()])
	tu._clear()
	ok("…it went: back to the bottom", said[0] == 2 and absf(card.get_rect().end.y - mv.size.y) < 1.0, [said, card.get_rect()])
	mv.strip_moved.disconnect(on)
	CombatLog.toggle(mv)
	tu.queue_free()
	await _frames()

func _pick() -> void:
	var f: Dictionary = net.fight
	net.fight = {}
	var p = FightPick.open(mv)
	await _frames()
	ok("Fight! asks where it is", is_instance_valid(p) and mv.area_place == p)
	net.fight = f
	net.fight_changed.emit()
	await _frames()
	ok("…picked up by the banner: the box closes", not is_instance_valid(p) and mv.area_place == null)
	p = FightPick.open(mv)
	await _frames()
	net.fight_changed.emit()
	await _frames()
	ok("…Another fight, with one on: it stays", is_instance_valid(p) and mv.area_place == p)
	if is_instance_valid(p):
		p._finish()
	await _frames()

func _pad() -> void:
	mv.set_view_mode("orbit")
	await _frames()
	await _frames()
	var v3 = mv._view3d
	var tu := strip()
	var low: float = v3.global_position.y + v3.size.y * 0.6
	put(tu, Rect2(8 * K.S, low, 200 * K.S, 60 * K.S))
	v3._place_overlays()
	var pad: Rect2 = v3._cam_pad.get_global_rect()
	ok("the turn order down the side: the map's buttons stay in their corner", pad.end.y > v3.get_global_rect().end.y - 20 * K.S, [pad, v3.size])
	put(tu, Rect2(pad.position.x, low, 200 * K.S, 60 * K.S))
	v3._place_overlays()
	pad = v3._cam_pad.get_global_rect()
	ok("…a strip over them: above it", pad.end.y <= low, [pad, low])
	tu.queue_free()
	mv.set_view_mode("2d")
	await _frames()

func _themes() -> void:
	DmHome.PATH = out.path_join("dm.json")
	var home: Control = DmHome.new().setup(Storage.new(out.path_join("chars")))
	root.add_child(home)
	home.set_deferred("size", root.get_visible_rect().size)
	await _frames()
	var tu := strip()
	var low := func() -> float:
		home._theme_menu()
		await _frames()
		var dim: Control = home.get_child(-1)
		var y: float = dim.get_child(0).get_child(0).get_global_rect().end.y
		dim.free()
		return y
	var end: float = home.get_global_rect().end.y
	var y0: float = await low.call()
	ok("the themes, no fight: along the bottom", y0 > end - 12 * K.S and y0 <= end, [y0, end])
	put(tu, Rect2(home.size.x * 0.3, end - 90 * K.S, home.size.x * 0.4, 60 * K.S))
	var y1: float = await low.call()
	ok("…over the turn order in a fight", y1 <= end - 90 * K.S and y1 > end - 110 * K.S, [y1, end])
	tu.queue_free()
	home.queue_free()
	await _frames()
