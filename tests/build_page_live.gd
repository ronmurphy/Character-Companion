# Live check of reading a build from its page (core/page_reader.gd, core/build_page.gd): fetches the page,
# asks the wizard set up in the settings file CC_AGENT_CFG names (kind "claude" here when there's none),
# and prints the plan and what the app says about it. Uses the internet and a real wizard's allowance.
# Run: godot --headless --path app -s res://tests/build_page_live.gd -- URL ["Which build"]
extends SceneTree
const Reader := preload("res://core/page_reader.gd")
const Page := preload("res://core/build_page.gd")
const Build := preload("res://core/build_plan.gd")
const Prefs := preload("res://core/agent_prefs.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if str(Prefs.value("kind", "none")) == "none":
		Prefs.set_values({"kind": "claude"})
	var got := [null]
	Reader.fetch(root, args[0], func(r): got[0] = r)
	while got[0] == null:
		await process_frame
	if not got[0].ok:
		print("page: ", got[0].why)
		quit(1)
		return
	var parts := Page.parts(got[0].markdown)
	var which := args[1] if args.size() > 1 else (str(parts[0]) if parts.size() else "")
	var text := Page.cut(got[0].markdown, which)
	print("%s: %d characters, %d of them asked about; builds: %s; reading: %s" % [got[0].title, got[0].markdown.length(), text.length(), parts, which])
	var t0 := Time.get_ticks_msec()
	var said := [null]
	Reader.ask(root, Page.BRIEF, Page.question(args[0], got[0].title, text, which), func(r): said[0] = r)
	while said[0] == null:
		await create_timer(0.2).timeout
	print("answered in %.0f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, said[0].why if not said[0].ok else ""])
	var a := Page.answer(str(said[0].get("text", "")))
	if not a.has("plan"):
		print("no plan: ", a, "\n", str(said[0].get("text", "")).left(1500))
		quit(1)
		return
	print(JSON.stringify(a.plan, "", false))
	var c := Build.clean(a.plan)
	print("clean: ", c.ok, " ", c.why)
	if c.ok:
		print(JSON.stringify(c.build, "", false))
		for l in Build.check(c.build).lines:
			print("  [%s] %s" % [l.kind, l.text])
	await create_timer(0.3).timeout
	quit(0 if c.ok else 1)
