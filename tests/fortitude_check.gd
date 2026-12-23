# Undead Fortitude (the SRD's Zombie and Ogre Zombie, both years): damage that takes one to 0 HP lets it
# make a CON save, DC 5 + the damage taken, and on a success it's at 1 HP instead; not for radiant damage,
# nor a critical hit. On the DM's card (ui/hit_card.gd _fort), without a card (core/table_net.gd
# hurt_token: Hellish Rebuke, the wizard), and the note where the DM takes hit points off by hand.
# Through tests/all.sh (fortitude): it needs its own settings. -- OUT_DIR
extends SceneTree

const Net := preload("res://core/table_net.gd")
const Fight := preload("res://core/fight.gd")
const Monsters := preload("res://core/monsters.gd")
const Themes := preload("res://ui/themes.gd")
const CombatLog := preload("res://ui/combat_log.gd")
const HitCard := preload("res://ui/hit_card.gd")
const DiceHand := preload("res://ui/dice_hand.gd")

const CHECKS := 24  # all of them: a crash half way isn't "0 failed"

var failed := 0
var ran := 0
var out := "/tmp"

func ok(name: String, cond: bool, got = null) -> void:
	ran += 1
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp"
	_rule()
	await _dm()
	if ran != CHECKS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or CHECKS is old)" % [ran, CHECKS])
		failed += 1
	print("fortitude: %d failed" % failed)
	quit(1 if failed else 0)

func _rule() -> void:
	for y in ["2014", "2024"]:
		for k in ["zombie", "ogre-zombie"]:
			ok("%s's %s has it" % [y, k], Monsters.fort_rolls(Monsters.stats(k, y), 10, 10, "slashing", false), Monsters.stats(k, y).get("traits"))
	var z := Monsters.stats("zombie", "2024")
	ok("a skeleton doesn't", not Monsters.fort_rolls(Monsters.stats("skeleton", "2024"), 10, 10, "slashing", false))
	ok("only damage that takes it to 0", not Monsters.fort_rolls(z, 10, 9, "slashing", false) and not Monsters.fort_rolls(z, 0, 9, "slashing", false))
	ok("not radiant, in a part of it either, nor a critical hit", not Monsters.fort_rolls(z, 5, 9, "Radiant", false) and not Monsters.fort_rolls(z, 5, 9, "slashing and radiant", false)
		and not Monsters.fort_rolls(z, 5, 9, "slashing", true))
	var got := Monsters.fort_save(z, 9, 11)
	ok("DC 5 + the damage, its CON +3: an 11 makes 14, a 10 doesn't", got.up and int(got.dc) == 14 and int(got.tot) == 14 and not Monsters.fort_save(z, 9, 10).up, got)

func _dm() -> void:
	var net = Net.get_net(self)
	var th: Dictionary = Themes.get_theme("obsidian")
	Image.create(400, 400, false, Image.FORMAT_RGB8).save_png(out.path_join("m.png"))
	var z := {"id": "z1", "name": "Zombie", "art": "zombie", "ed": "2024", "hp": 6, "hp_max": 15, "target": "eri", "c": 11, "r": 10}
	var eri := {"id": "eri", "name": "Eri", "owner": "dev1", "target": "z1", "c": 10, "r": 10}
	var rec := {"map": out.path_join("m.png"), "table": true, "grid": {"across": 40, "down": 40}, "tokens": [z, eri]}
	net.ch = {"id": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	net.shared_file = "m.png"
	net.role = "host"
	var mv = load("res://ui/map_view.gd").new().setup(net.ch, th)
	root.add_child(mv)
	for i in 4:
		await process_frame
	var hit := func(more := {}) -> Dictionary:
		HitCard.player_attack(self, th, {"who": "Eri", "dev": "dev1", "to_id": "z1", "attack": "Longsword", "dmg": 6, "type": "slashing", "roll": 18, "nofx": true}.merged(more, true), net)
		return root.get_node("HitCards/Box").get_child(-1).get_meta("s")
	var holder := func() -> Node: return root.get_node("HitCards/Box").get_child(-1)
	var clear := func():
		for c in root.get_node("HitCards/Box").get_children():
			c.free()
		z.hp = 6
	var said := func(s: Dictionary, dm := false) -> String: return CombatLog.words(net.log_entry(str(s.log_id)), th, dm)[1]
	# Hits until its d20 lands on the wanted side (DC 11 on a +3: an 8 or more).
	var until := func(up: bool, more := {}) -> Dictionary:
		for i in 200:
			var s: Dictionary = hit.call(more)
			if s.has("fort") and s.fort.get("up") == up:
				return s
			clear.call()
		return {}

	var s: Dictionary = until.call(true)
	ok("a save made: it's at 1 HP, still up", int(z.hp) == 1 and int(s.fort.d) + 3 >= 11, [z.hp, s.get("fort")])
	ok("everyone reads that it stays up, not its numbers", said.call(s).contains("Undead Fortitude: it stays up") and not said.call(s).contains("DC") and not net.log_entry(str(s.log_id)).get("down", false), said.call(s))
	ok("the dice are the DM's to see", net.log_entry(str(s.log_id)).rolls.any(func(r): return str(r.t).begins_with("Undead Fortitude, CON save d20") and str(r.vs) == "DC 11" and r.dm), net.log_entry(str(s.log_id)).rolls)
	var line: Label = holder.call().find_child("FortLine", true, false)
	ok("the card says so, with the DM's own call beside it", line != null and line.text.contains("DC 11: it stays up at 1 HP") and holder.call().find_child("FortCall", true, false) != null, line.text if line else null)
	HitCard._dm_fort(self, th, net, s, holder.call())
	ok("\"It goes down\": at 0, and said", int(z.hp) == 0 and net.log_entry(str(s.log_id)).down and said.call(s).contains("Undead Fortitude fails"), [z.hp, said.call(s)])
	HitCard._dm_fort(self, th, net, s, holder.call())
	ok("…and up again", int(z.hp) == 1)
	HitCard._dm_apply(self, th, net, s, holder.call(), 1)
	ok("\"It misses\": its hit points back, no save left in the line", int(z.hp) == 6 and not said.call(s).contains("Fortitude") and not net.log_entry(str(s.log_id)).rolls.any(func(r): return str(r.t).contains("Fortitude")), [z.hp, said.call(s)])
	clear.call()
	s = until.call(false)
	ok("a save failed: it's down", int(z.hp) == 0 and net.log_entry(str(s.log_id)).down, z.hp)
	clear.call()
	for w in [["a critical hit", {"crit": true}], ["one by a wider range, or on a paralyzed one", {"critical": true}], ["radiant damage", {"type": "radiant"}]]:
		var stood := false
		for i in 25:
			var x: Dictionary = hit.call(w[1])
			stood = stood or int(z.hp) > 0 or x.has("fort")
			clear.call()
		ok("%s: no save, down" % w[0], not stood)
	s = hit.call({"dmg": 5})
	ok("still up by itself: no save", int(z.hp) == 1 and not s.has("fort"))
	clear.call()

	# The monsters' 3D dice: it stands at 1 until they land, and they count though the card has gone.
	DiceHand.force = true
	DiceHand.set_pref("dice_monsters", "3d")
	var right := true
	var waited := true
	var seen := {}
	for i in 4:
		s = hit.call()
		waited = waited and s.fort.wait and int(z.hp) == 1 and not net.log_entry(str(s.log_id)).get("down", false) and str(s.fort_line).ends_with("save…")
		if i % 2 == 0:
			holder.call().free()
		var t0 := Time.get_ticks_msec()
		while not s.fort.has("d") and Time.get_ticks_msec() - t0 < 8000:
			await process_frame
		var up: bool = int(s.fort.get("d", 0)) + 3 >= 11
		seen[up] = true
		right = right and s.fort.has("d") and int(z.hp) == (1 if up else 0) and net.log_entry(str(s.log_id)).down == not up
		clear.call()
	ok("3D dice: at 1 until they land", waited)
	ok("…then as they say, the card there or not", right, [s, z.hp])
	DiceHand.set_pref("dice_monsters", "msg")
	DiceHand.force = false

	# No card: hurt_token rolls it, and the line says it.
	var ups := 0
	var fits := true
	for i in 60:
		z.hp = 6
		var r: Dictionary = net.hurt_token("z1", 6, "Hellish Rebuke (Eri)", "fire")
		ups += int(z.hp)
		var e: Dictionary = net.combat_log.filter(func(x): return x is Dictionary and str(x.get("from", "")).begins_with("Hellish"))[-1]
		fits = fits and str(e.get("fort", "")) == str(r.fort) and str(r.fort).ends_with("stays up") == (int(z.hp) == 1)
	ok("without a card it's rolled too (65% of the time it stays up)", ups > 15 and ups < 58 and fits, ups)

	# By hand: the DM's own save, said by the card.
	z.hp = 0
	var note: Control = load("res://ui/dm_card.gd")._down_switch(mv, z)
	ok("hit points taken off by hand: the card says the rule", note.find_child("FortNote", true, false) != null and note.find_child("FortNote", true, false).text.contains("CON save (+3)"), note)
	note.free()
	mv.queue_free()
	await process_frame
