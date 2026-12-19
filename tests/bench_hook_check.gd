# A test script put into the app's own folder (main.gd _bench, for tools/bench_3d_device.gd on a real
# device: Godot 4.8 drops the command line of an app started from outside, so -s can't start it there).
# A debug build runs it in place of its screens, once (the file is gone before it runs); a script that
# doesn't load as a Node is dropped and the app starts as usual.
#   godot --headless --path app -s res://tests/bench_hook_check.gd   (HOME in /tmp: all.sh)
extends SceneTree

const BENCH := "user://bench_3d_device.gd"

var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "" if got == null else ": got %s" % [got])

func _initialize() -> void:
	_run.call_deferred()

func _put(src: String) -> void:
	var f := FileAccess.open(BENCH, FileAccess.WRITE)
	f.store_string(src)
	f.close()

func _start() -> Control:
	var main = load("res://main.gd").new()
	root.add_child(main)
	for i in 3:
		await process_frame
	return main

func _run() -> void:
	ok("0. a debug build (the checks' Godot)", OS.is_debug_build())
	_put("extends Node\nfunc _ready() -> void:\n\tget_tree().root.set_meta(\"cc_bench_ran\", int(get_tree().root.get_meta(\"cc_bench_ran\", 0)) + 1)\n")
	var m1: Control = await _start()
	ok("1. the script in the app's folder ran", int(root.get_meta("cc_bench_ran", 0)) == 1, root.get_meta("cc_bench_ran", 0))
	ok("2. and is gone, so the next start is the app", not FileAccess.file_exists(BENCH))
	ok("3. in place of the app's screens", m1.turn_ui == null and m1.screen == null and m1.get_node_or_null("Bench") != null, [m1.turn_ui, m1.screen])
	m1.queue_free()
	await process_frame
	var m2: Control = await _start()
	ok("4. the next start is the app, the script not run again", m2.turn_ui != null and m2.screen != null and int(root.get_meta("cc_bench_ran", 0)) == 1)
	m2.queue_free()
	await process_frame
	# One that doesn't load as a Node script: dropped, the app as usual.
	_put("extends Control\nfunc _ready() -> void:\n\tget_tree().root.set_meta(\"cc_bench_ran\", 99)\n")
	var m3: Control = await _start()
	ok("5. a Control script: not run, deleted, the app starts", int(root.get_meta("cc_bench_ran", 0)) == 1 and not FileAccess.file_exists(BENCH) and m3.screen != null)
	m3.queue_free()
	await process_frame
	_put("extends Node\nfunc _ready( -> void:\n")
	var m4: Control = await _start()
	ok("6. one that doesn't compile: deleted, the app starts", not FileAccess.file_exists(BENCH) and m4.screen != null)
	m4.queue_free()
	await process_frame
	print("%d failed" % fails if fails else "all passed")
	quit(1 if fails else 0)
