# Half and three-quarters cover (core/cover.gd; SRD 5.1 and 5.2 "Cover"): +2 or +5 to AC and DEX
# saves, seen from the map (walls, a creature between), one tap on the DM's card to change it.
# godot --headless --path . -s res://tests/cover_check.gd -- OUT_DIR
extends SceneTree

const Cover := preload("res://core/cover.gd")
const Rules := preload("res://core/engine.gd")
const Monsters := preload("res://core/monsters.gd")
const TableNet := preload("res://core/table_net.gd")
const TargetPick := preload("res://ui/target_pick.gd")
const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func n_of(walls: Array, toks: Array, low := [], rec := {}) -> int:
	return int(Cover.between({"walls": walls}.merged(rec), toks, toks[0], toks[1], low).n)

static func wall(a: Array, b: Array, k := "wall") -> Dictionary:
	return {"a": a, "b": b, "k": k, "open": false}

static func named(n: Node, nm: String) -> Node:
	for c in n.find_children(nm, "", true, false):
		if not c.is_queued_for_deletion():
			return c
	return null

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	# ---------- what the map says ----------
	var a := {"id": "a", "name": "Archer", "c": 0, "r": 5}
	var b := {"id": "b", "name": "Holt", "c": 10, "r": 5}
	ok("open ground: none", n_of([], [a, b]) == 0)
	var ally := {"id": "g", "name": "Grik", "c": 5, "r": 5, "hp": 7}
	var got := Cover.between({}, [a, b, ally], a, b)
	ok("a creature right between: half, and who it is", int(got.n) == 2 and str(got.why) == "Grik is between them", got)
	ok("…next to the archer, or next to the target: the same", n_of([], [a, b, ally.merged({"c": 1}, true)]) == 2 and n_of([], [a, b, ally.merged({"c": 9}, true)]) == 2)
	ok("two between: still half, never added", n_of([], [a, b, ally, ally.merged({"id": "h", "c": 6}, true)]) == 2)
	ok("one square off the line: none", n_of([], [a, b, ally.merged({"r": 6}, true)]) == 0)
	ok("behind the target: none", n_of([], [a, b, ally.merged({"c": 11}, true)]) == 0)
	ok("down, prone or a floating weapon: hides nobody", n_of([], [a, b, ally.merged({"hp": 0}, true)]) == 0 and n_of([], [a, b, ally], ["g"]) == 0
		and n_of([], [a, b, ally.merged({"of": "dev1"}, true)]) == 0)
	var giant := {"id": "b", "name": "Giant", "c": 10, "r": 4, "size": "Huge"}
	ok("a person before a Huge giant: too small", n_of([], [a, giant, ally]) == 0)
	ok("a Large one before a Medium: half", n_of([], [a, b, ally.merged({"size": "Large"}, true)]) == 2)
	# A wall standing in front of part of a Gargantuan creature, four squares tall: rows 3 to 6.
	var big := {"id": "b", "name": "Big", "c": 20, "r": 3, "size": "Gargantuan"}
	ok("a wall over a quarter of it: none", n_of([wall([19, 6], [19, 7.5])], [a, big]) == 0, n_of([wall([19, 6], [19, 7.5])], [a, big]))
	ok("over half: half", n_of([wall([19, 4.8], [19, 7.5])], [a, big]) == 2, n_of([wall([19, 4.8], [19, 7.5])], [a, big]))
	ok("over three-quarters: three-quarters", n_of([wall([19, 3.8], [19, 7.5])], [a, big]) == 5, n_of([wall([19, 3.8], [19, 7.5])], [a, big]))
	ok("three-quarters and a creature: only the best counts", n_of([wall([19, 3.8], [19, 7.5])], [a, big, ally.merged({"size": "Gargantuan", "c": 8, "r": 3}, true)]) == 5)
	ok("the wall beside them both, not between: none", n_of([wall([0, 4], [12, 4])], [a, b]) == 0)
	ok("a window: half; a portcullis: three-quarters; an open door: none", n_of([wall([5, 0], [5, 10], "window")], [a, b]) == 2
		and n_of([wall([5, 0], [5, 10], "door").merged({"tex": "grate"})], [a, b]) == 5 and n_of([wall([5, 0], [5, 10], "door")], [a, b], [], {"door_tex": "grate"}) == 5
		and n_of([wall([5, 0], [5, 10], "door").merged({"open": true}, true)], [a, b]) == 0)
	ok("a Fireball: from where it lands, not from the caster", int(Cover.from_point({}, [a, b, ally], Vector2(8, 5), b).n) == 0 and int(Cover.from_point({}, [a, b, ally], Vector2(2, 5.5), b).n) == 2)
	ok("the tap: none, half, three-quarters, none", Cover.next(0) == 2 and Cover.next(2) == 5 and Cover.next(5) == 0)
	# ---------- what pays no heed to it ----------
	var ch := {"identity": {"name": "Tess"}, "features": [], "items": [{"name": "Wand of the War Mage, +2", "equipped": true, "attuned": true, "requiresAttunement": true}]}
	ok("a Wand of the War Mage: half, on spell attacks only", Cover.ignores(ch, "spell") == 2 and Cover.ignores(ch, "ranged") == 0)
	ch.items[0].attuned = false
	ch.features = [{"name": "Far Eye", "description": "You rarely miss. Your shots with a ranged weapon ignore half cover and three-quarters cover."}]
	ok("a feature's own words: a bow, not a spell nor a sword; the wand not attuned: nothing", Cover.ignores(ch, "ranged") == 5 and Cover.ignores(ch, "spell") == 0 and Cover.ignores(ch, "melee") == 0)
	var SrdSpells = load("res://core/srd_spells.gd")
	for y in ["2014", "2024"]:
		var sf: Dictionary = SrdSpells.find("Sacred Flame", y)
		var fb: Dictionary = SrdSpells.find("Fireball", y)
		ok(y + " Sacred Flame ignores it, Fireball doesn't", Cover.spell_ignores(sf) == 5 and Cover.spell_ignores(fb) == 0 and not fb.is_empty(), [sf.get("description", ""), fb.is_empty()])
	# ---------- a player's save ----------
	var net = TableNet.get_net(self)
	var me := {"identity": {"name": "Holt"}, "classes": [{"name": "Fighter", "level": 5}], "abilities": {"dex": {"base": 14}, "con": {"base": 14}}, "hp": {"base": 40}, "state": {}}
	net.ch = me
	await process_frame
	var dex := int(Rules.compute(me).saves.dex.total)
	var con := int(Rules.compute(me).saves.con.total)
	net.take_hit({"id": "s1", "from": "Dragon", "dmg": 10, "type": "fire", "save_ab": "dex", "dc": 12 + dex, "save_d": 10, "half": true, "cover": 2})
	var e: Dictionary = net.log_entry("s1")
	ok("a DEX save with half cover: +2 makes it, and it says so", e.get("saved", false) == true and str(e.get("note", "")).contains("+ 2 cover") and str(e.save_roll.t).contains("+ 2 cover = %d" % (12 + dex)), e)
	net.take_hit({"id": "s2", "from": "Dragon", "dmg": 10, "type": "fire", "save_ab": "dex", "dc": 12 + dex, "save_d": 10, "half": true})
	ok("…without: failed", net.log_entry("s2").get("saved", true) == false)
	net.take_hit({"id": "s3", "from": "Dragon", "dmg": 10, "type": "cold", "save_ab": "con", "dc": 12 + con, "save_d": 10, "half": true, "cover": 5})
	ok("a CON save: cover adds nothing", net.log_entry("s3").get("saved", true) == false and not str(net.log_entry("s3").note).contains("cover"), net.log_entry("s3"))
	for x in root.get_node("HitCards/Box").get_children():
		x.queue_free()
	var asks = load("res://ui/save_ask.gd").new()
	asks.setup(Themes.get_theme("obsidian"), me, {"ask": true, "attack": "Fire Breath", "save_ab": "dex", "dc": 15, "cover": 5}, "dex", dex + 5)
	ok("the player's card: +5, added already", named(asks, "SaveCover") != null and named(asks, "SaveCover").text == "Three-quarters cover: +5, added already.")
	asks.free()
	# ---------- the DM's cards, on the table's map ----------
	var img := Image.create(400, 400, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("m.png"))
	var gob := {"id": "g1", "name": "Goblin", "art": "goblin", "hp": 7, "hp_max": 7, "ac": 15, "target": "holt", "c": 10, "r": 10}
	var grik := {"id": "g2", "name": "Grik", "art": "goblin", "hp": 7, "hp_max": 7, "ac": 15, "c": 12, "r": 10}
	var holt := {"id": "holt", "name": "Holt", "owner": "dev1", "target": "g1", "c": 14, "r": 10}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [gob, grik, holt]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "guest"  # the DM at someone else's table (as tests/layer_check.gd)
	net._dm = net.device_id()
	net.sheets["dev1"] = me
	var mv = MapView.new().setup(net.ch, Themes.get_theme("obsidian"))
	root.add_child(mv)
	await process_frame
	var DmCard = load("res://ui/dm_card.gd")
	var stat: Dictionary = Monsters.stats("goblin")
	var bow: Dictionary = stat.actions.filter(func(x): return str(x.name) == "Shortbow")[0]
	var scim: Dictionary = stat.actions.filter(func(x): return str(x.name) == "Scimitar")[0]
	var st := {"target": "Holt", "target_dev": "dev1", "lines": [], "typing": -1}
	var am: Dictionary = DmCard.adv_for(mv, gob, stat, bow, st)
	ok("a goblin's bow past its friend: Holt's AC + 2", int(am.cover) == 2 and int(DmCard._ac_for({"ac": 16}, am).ac) == 18, am)
	ok("its scimitar, still out of reach: it walks first, so none", int(DmCard.adv_for(mv, gob, stat, scim, st).cover) == 0)
	var box: Control = DmCard._adv_box(mv, gob, stat, [bow], st)
	root.add_child(box)
	ok("the card says why", named(box, "CoverWhy") != null and named(box, "CoverWhy").text == "Half cover (+2 AC): Grik is between them." and int(named(box, "CoverChip").get_meta("n")) == 2, named(box, "CoverWhy"))
	box.free()
	st["cov_dm"] = 0
	st["cov_on"] = DmCard._cover_key(mv, gob)
	am = DmCard.adv_for(mv, gob, stat, bow, st)
	ok("the DM's tap wins", int(am.cover) == 0 and int(DmCard._ac_for({"ac": 16}, am).ac) == 16)
	ok("…and the card says what the map says", DmCard.cover_said(0, am.rules.cover, true) == "Your call: no cover. The map says half cover: Grik is between them.", DmCard.cover_said(0, am.rules.cover, true))
	holt.r = 11
	holt.c = 15
	ok("Holt steps aside: the tap is over, the map is looked at again", int(DmCard.adv_for(mv, gob, stat, bow, st).cover) == 0 and DmCard._cover_dm(mv, gob, st) == -1)
	holt.r = 10
	holt.c = 14
	st.erase("cov_dm")
	var lines: Array = DmCard._roll(stat, bow, mv, st, gob)
	ok("rolled: a line for the cover", lines.any(func(x): return str(x[0]).begins_with("Half cover (+2 AC)")), lines)
	# A breath, a DEX save: cover from the monster; a spell at a point it picks: only the DM's tap.
	var send := {"dc_ab": "DEX", "dc_n": 13, "from_it": DmCard._from_it({"desc": "The dragon exhales fire in a 30-foot cone. Each creature in that area makes a save."})}
	ok("its breath: half cover on Holt's save", int(DmCard.save_cover(mv, gob, st, send, "holt").n) == 2, DmCard.save_cover(mv, gob, st, send, "holt"))
	ok("a burst at a point: the DM says", DmCard._from_it({"desc": "A burst of fire at a point it can see within 120 feet."}) == false)
	ok("a CON breath: none", int(DmCard.save_cover(mv, gob, st, send.merged({"dc_ab": "CON"}, true), "holt").n) == 0)
	# Holt's arrow at the goblin behind Grik: 16 against 15 + 2 misses; a tap says no cover, it hits.
	var HitCard = load("res://ui/hit_card.gd")
	var th: Dictionary = Themes.get_theme("obsidian")
	HitCard.player_attack(self, th, {"who": "Holt", "dev": "dev1", "to_id": "g1", "attack": "Longbow", "dmg": 5, "type": "piercing", "roll": 16, "rolls": [{"t": "to hit d20 (10) + 6 = 16"}]}, net)
	var hb: Node = root.get_node("HitCards/Box")
	var holder: Node = hb.get_child(hb.get_child_count() - 1)
	var s: Dictionary = holder.get_meta("s")
	ok("16 against AC 15 behind Grik: a miss", int(gob.hp) == 7 and str(s.how) == "16 vs AC 17 (half cover)" and int(s.pick) == 1, [gob.hp, s.how])
	ok("History has it, the reason on the card", str(net.log_entry(str(s.log_id)).rolls[0].vs) == "AC 17 (half cover)" and named(holder, "CoverWhy") != null)
	HitCard._dm_cover(self, th, net, s, holder, 0)
	ok("tapped to no cover: it hits, 5 off", int(gob.hp) == 2 and str(s.how) == "16 vs AC 15" and str(net.log_entry(str(s.log_id)).rolls[0].vs) == "AC 15" and net.log_entry(str(s.log_id)).miss == false, [gob.hp, s.how])
	HitCard._dm_cover(self, th, net, s, holder, 5)
	ok("three-quarters: a miss again, its hit points back", int(gob.hp) == 7 and str(s.how) == "16 vs AC 20 (3/4 cover)", [gob.hp, s.how])
	HitCard.player_attack(self, th, {"who": "Tess", "dev": "dev1", "to_id": "g1", "attack": "Bow", "dmg": 1, "type": "piercing", "roll": 16, "no_cover": 5}, net)
	ok("an attack that ignores cover: a hit", int(gob.hp) == 6)
	HitCard.player_attack(self, th, {"who": "Ann", "dev": "dev1", "to_id": "g1", "attack": "Longsword", "dmg": 1, "type": "slashing", "roll": 17, "crit": true}, net)
	# DEX +2 for a goblin: a d20 of 9 is 11, 13 with half cover.
	var b0: int = Monsters.save_bonus(Monsters.of(gob), "dex")
	HitCard.player_attack(self, th, {"who": "Mira", "dev": "dev1", "to_id": "g1", "attack": "Fireball", "dmg": 4, "type": "fire", "save": true, "save_ab": "dex", "dc": 11 + b0, "half": true, "origin": [14, 10.5], "nofx": true}, net, 9)
	var s2: Dictionary = hb.get_child(hb.get_child_count() - 1).get_meta("s")
	ok("its DEX save with half cover from the blast: made, half", int(s2.pick) == 1 and int(s2.applied) == 2 and str(s2.how).contains("+ 2 cover = %d vs DC %d" % [11 + b0, 11 + b0]) and str(s2.rolls[0].t).contains("+ 2 cover"), [s2.how, s2.applied])
	HitCard.player_attack(self, th, {"who": "Mira2", "dev": "dev1", "to_id": "g1", "attack": "Fireball", "dmg": 2, "type": "fire", "save": true, "save_ab": "dex", "dc": 11 + b0, "half": true, "origin": [10, 12], "nofx": true}, net, 9)
	var s3: Dictionary = hb.get_child(hb.get_child_count() - 1).get_meta("s")
	ok("the blast on its own side: no cover, failed", int(s3.pick) == 0 and not str(s3.how).contains("cover"), s3.how)
	# ---------- the table's rule ----------
	net.house = {"cover": "off"}
	ok("\"Only when I say\": the map suggests nothing, the tap still works", int(DmCard.adv_for(mv, gob, stat, bow, st).cover) == 0
		and int(DmCard.adv_for(mv, gob, stat, bow, st.merged({"cov_dm": 5, "cov_on": DmCard._cover_key(mv, gob)})).cover) == 5)
	net.house = {}
	var ids: Array = net.call_save(["dev1"], {"what": "A falling beam", "ab": "DEX", "dc": 12, "cover": 2})
	var ids2: Array = net.call_save(["dev1"], {"what": "Poison", "ab": "CON", "dc": 12, "cover": 2})
	ok("the DM's call for a save: cover on a DEX one, kept in its line", int(net.log_entry(ids[0]).get("cover", 0)) == 2 and int(net.log_entry(ids2[0]).get("cover", 0)) == 0)
	# ---------- the player's list ----------
	holt.erase("owner")
	holt["me"] = true
	net._dm = "someone"
	var p = TargetPick.new()
	ok("the list opens", p.setup(self, th, "Longbow", 80))
	root.add_child(p)
	var said := p.find_children("Cover", "Label", true, false).map(func(x): return x.text)
	ok("the player sees it before they shoot: the goblin behind Grik", said == ["Half cover (+2 AC)"], said)
	p.free()
	print("%d failed" % failed)
	quit(1 if failed else 0)
