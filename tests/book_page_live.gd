# Live check of Add from my book (core/page_reader.gd, core/book_page.gd): fetches a page, asks the wizard set
# up in the settings file CC_AGENT_CFG names (kind "claude" here when there's none), and prints what the app
# makes of it. Uses the internet and a real wizard's allowance; the page and the answer aren't kept.
# Run: godot --headless --path app -s res://tests/book_page_live.gd -- species|backgrounds|subclasses|feats URL ["Which"]
extends SceneTree
const Reader := preload("res://core/page_reader.gd")
const BP := preload("res://core/book_page.gd")
const Prefs := preload("res://core/agent_prefs.gd")

func _initialize() -> void:
	_run.call_deferred()

func _ask(kind: String, question: String) -> String:
	var t0 := Time.get_ticks_msec()
	var said := [null]
	Reader.ask(root, BP.brief(kind), question, func(r): said[0] = r)
	while said[0] == null:
		await create_timer(0.2).timeout
	print("answered in %.0f s%s" % [(Time.get_ticks_msec() - t0) / 1000.0, ": " + str(said[0].why) if not said[0].ok else ""])
	return str(said[0].get("text", ""))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind: String = args[0]
	if str(Prefs.value("kind", "none")) == "none":
		Prefs.set_values({"kind": "claude"})
	var got := [null]
	Reader.fetch(root, args[1], func(r): got[0] = r)
	while got[0] == null:
		await process_frame
	if not got[0].ok:
		print("page: ", got[0].why)
		quit(1)
		return
	var which := args[2] if args.size() > 2 else ""
	var text := BP.cut(got[0].markdown, which)
	print("%s: %d characters, %d of them asked about" % [got[0].title, got[0].markdown.length(), text.length()])
	var a := BP.answer(kind, await _ask(kind, BP.question(kind, args[1], got[0].title, text, which)))
	if not a.has("draft"):
		print("no draft: ", a)
		quit(1)
		return
	var d: Dictionary = a.draft
	d.url = args[1]
	var near := BP.copied(d, got[0].markdown)
	print("too close to the page: ", near.map(func(i): return d.traits[i].name))
	if near.size():
		BP.reworded(d, near, await _ask(kind, BP.reword(d, near)), got[0].markdown)
		print("still without words: ", d.traits.filter(func(x): return x.text == "").map(func(x): return x.name))
	var top := d.duplicate()
	top.erase("traits")
	print(JSON.stringify(top, "", false))
	for x in d.traits:
		print("  [%d] %s: %s\n       → %s" % [x.level, x.name, x.text, ", ".join(BP.chips(x))])
	print("not on the Spells tab: ", BP.unknown_spells(d))
	var r := BP.build(d)
	print("in the book: ", r.ok, " ", r.get("why", ""))
	await create_timer(0.3).timeout
	quit(0 if r.ok else 1)
