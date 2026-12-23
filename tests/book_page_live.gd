# Live check of Add from rulebooks (core/page_reader.gd, core/book_page.gd): fetches a page, asks the wizard set
# up in the settings file CC_AGENT_CFG names (kind "claude" here when there's none), and prints what the app
# makes of it. Uses the internet and a real wizard's allowance; the page and the answer aren't kept.
# Run: godot --headless --path app -s res://tests/book_page_live.gd -- species|backgrounds|subclasses|feats URL ["Which"]
# or, through the app's own page, everything ticked on a list ("" for the list only):
#                                                                 -- list URL "Name,Other name" [2024]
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
	if kind == "list":
		await _list(args[1], args[2] if args.size() > 2 else "", args[3] if args.size() > 3 else "2014")
		quit()
		return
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
		BP.reworded(d, near, await _ask(kind, BP.reword(d, near, got[0].markdown)), got[0].markdown)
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

func _list(url: String, want: String, year: String) -> void:
	var mq: Control = load("res://ui/make_quick.gd").new().setup(load("res://ui/themes.gd").get_theme("obsidian"), year)
	mq.page = "how"
	root.add_child(mq)
	mq.add_from_book("species", year)
	var p = mq.book
	var t0 := Time.get_ticks_msec()
	var secs := func() -> String: return "%.0f s" % ((Time.get_ticks_msec() - t0) / 1000.0)
	p.read_one(url, "")
	while not p._doing.has("found") and p._many.is_empty() and p.d.name == "" and p._doing.size() > 0:
		await create_timer(0.2).timeout
	if not p._doing.has("found"):
		print(secs.call(), ": no list: ", "\n".join(mq.find_children("*", "Label", true, false).map(func(l): return l.text)).right(400))
		return
	var found: Array = p._doing.found
	print("%s: %d on the list, for the %s rules" % [secs.call(), found.size(), p._doing.year])
	for x in found:
		print("  ", ", ".join([x.kind, x.name, x["class"], x.from, x.had, x.link].filter(func(s): return s != "")))
	var some := found.filter(func(x): return x.name in Array(want.split(",")))
	if some.is_empty():
		return
	t0 = Time.get_ticks_msec()
	p._take_these(some)
	while p._many["items"].any(func(x): return x.state in ["", "reading"]):
		await create_timer(0.2).timeout
	print("%s: read; had: %s" % [secs.call(), p._many.had])
	for x in p._many["items"]:
		print("== %s (%s), %s %s" % [x.name, x.from, x.state, x.get("why", "")])
		if x.state == "ready":
			var top: Dictionary = x.draft.duplicate()
			top.erase("traits")
			print(JSON.stringify(top, "", false), "\n   ", ", ".join(x.draft.traits.map(func(y): return "%s [%s]%s" % [y.name, ", ".join(BP.chips(y)), "" if y.text != "" else " NO WORDS"])), "\n    in the book: ", BP.build(x.draft).get("why", "yes"))
