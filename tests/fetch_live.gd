# Live check of "import by link": downloads a public character and converts it.
# Run: godot --headless --path app -s res://tests/fetch_live.gd -- <link or id>
extends SceneTree

const Rules := preload("res://core/engine.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var link: String = args[0] if args.size() > 0 else "https://www.dndbeyond.com/characters/100000001/builder/whats-next"
	var f: Node = load("res://core/ddb_fetch.gd").new()
	root.add_child.call_deferred(f)
	f.finished.connect(func(ch: Dictionary, err: String):
		if err != "":
			print("ERROR: ", err)
			quit(1)
			return
		var s := Rules.compute(ch)
		var text := JSON.stringify(ch)
		print("%s · %s · AC %d · HP %d/%d · our format %d bytes" % [ch.identity.name, ch.meta.rules, s.armorClass.total, s.hitPoints.current, s.hitPoints.max, text.length()])
		quit(0))
	(func(): f.fetch(link)).call_deferred()
