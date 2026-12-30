# The steed's card fits on a phone, every form and look in both years: a long title wraps (2024's "Your steed: Otherworldly
# Steed (Warhorse)" pushed the card off the right edge; seen 2026-12-29). Through tests/all.sh (steed_card): its own settings.
extends SceneTree
const K := preload("res://ui/kit.gd")
const Sheet := preload("res://ui/sheet.gd")
const Steed := preload("res://core/steed.gd")
const Channel := preload("res://tests/channel_check.gd")  # its hero()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var failed := 0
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
	if ran < 8:
		failed += 1
		print("FAIL only %d cards were looked at" % ran)
	print("steed_card: %d failed" % failed)
	quit(1 if failed else 0)
