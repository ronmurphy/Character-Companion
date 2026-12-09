# Laptop tool: the real app (main.tscn, with the laptop's own characters, maps and known devices)
# opened as the DM and hosting a table, with no hands on it, so a phone can join it while the
# laptop is locked (run it through godot-offscreen.sh; cc-dm-host.sh does both).
#   godot --path app -s res://tools/dm_host.gd -- CONTROL_DIR
# Every 10 s it prints the table: who's in, who's waiting. In CONTROL_DIR: a file "shot" makes it
# save what the DM's screen shows as shot.png (then deletes "shot"); a file "stop" quits it.
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const TableNet := preload("res://core/table_net.gd")

var dir := ""

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[0] if args.size() else "/tmp/cc-dm-host"
	DirAccess.make_dir_recursive_absolute(dir)
	_go.call_deferred()

func _go() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for i in 20:
		await process_frame
	var home = _find(root)
	if home == null:
		main.show_dm()
		for i in 10:
			await process_frame
		home = _find(root)
	if home == null:
		print("no DM screen: quitting")
		quit(1)
		return
	home._host()  # "Host a table as DM"
	var net = TableNet.running(self)
	print("hosting: ", net.table_name if net != null else "?", " · ", net.status if net != null else "no table")
	var last := ""
	var t := 0.0
	while true:
		await create_timer(1.0).timeout
		t += 1.0
		if FileAccess.file_exists(dir.path_join("stop")):
			DirAccess.remove_absolute(dir.path_join("stop"))
			print("stop asked: quitting")
			root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			await create_timer(1.0).timeout
			quit(0)
			return
		if FileAccess.file_exists(dir.path_join("shot")):
			DirAccess.remove_absolute(dir.path_join("shot"))
			# Drawn now: the app sleeps between frames when nothing moves (low-processor mode), and
			# waiting for the next frame hung here (and stopped the table's 10 s lines).
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png(dir.path_join("shot.png"))
			print("shot saved")
		if net == null:
			net = TableNet.running(self)
		if net != null and fmod(t, 10.0) == 0.0:
			var now := "%s · players: %s" % [str(net.status), ", ".join(net.players().map(func(p): return str(p.get("name", "?")) + (" (away)" if p.get("away", false) else "")))]
			if now != last:
				print(Time.get_time_string_from_system(), " ", now)
				last = now

func _find(n: Node) -> Node:
	if n.get_script() == DmHome:
		return n
	for c in n.get_children():
		var f = _find(c)
		if f != null:
			return f
	return null
