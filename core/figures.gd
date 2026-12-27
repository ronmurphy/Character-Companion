extends RefCounted
# 3D figures on the 3D map (a player's idea, 2026-12-26: "a hidden app secret"): models the player puts in
# Documents/CharacterCompanion/Figures themselves, on this device only. Every .glb in there counts;
# the app has no list of names. One stands in for a token when its name fits the token's:
#   goblin.glb       "Goblin", "Goblin 3", "Goblin Archer"
#   goblin boss.glb  "Goblin Boss" (more words fit, so it goes before goblin.glb)
#   fighter.glb      a player whose class it is, when nothing fits the character's own name
# Panel Maker makes each person in three looks: Joking (big head), Every day, Boss fight (tall, serious).
# Its files say which ("style"), and call themselves goblin-joking.glb and goblin-boss.glb: the same
# goblin, so that word isn't part of the name. The player picks the look; one that's missing falls back
# to the nearest. Boss fight at first, so the table keeps a serious look (the user, 2026-12-26).
# The name inside the file (Panel Maker writes one) counts as well, so a renamed file still fits.
# A model is made light once (core/lighten.gd) and that copy kept in user://figures: the player's own
# file is never changed.

const Lighten := preload("res://core/lighten.gd")

const WANT := 12000   # triangles ("the 12k is good for the maps", the user, 2026-12-26)
const PX := 512       # the widest picture on one
const MADE := 5       # raise it when a kept copy has to be made again
const LOOKS := {1: "Joking", 2: "Every day", 3: "Boss fight"}
const LOOK_WORDS := {1: "joking", 3: "boss"}  # at the end of the file's name
const BIGGEST := 80 * 1024 * 1024  # bytes: a larger file isn't opened (a phone could run out of memory)
const TRIES := 2      # the app died this often while making one: that file is left alone from then on

static var dir_for_test := ""
static var keep_dir := "user://figures"

static func folder() -> String:
	if dir_for_test != "":
		return dir_for_test
	return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("CharacterCompanion").path_join("Figures")

# What's in the folder: [{path, words, inside, look, key}], by file name. look: 0 when the file has none.
# `bad` gets the names of the .glb files that can't be opened.
static func all(bad := []) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(folder()):
		return out
	for f in DirAccess.get_files_at(folder()):
		if f.get_extension().to_lower() != "glb":
			continue
		var p := folder().path_join(f)
		var h := head(p)
		if h.is_empty():
			bad.append(f)
			continue
		var look := int(h.get("look", 0))
		var called := words(f.get_basename())
		if called.size() > 1 and LOOK_WORDS.has(look) and called[-1] == LOOK_WORDS[look]:
			called.remove_at(called.size() - 1)
		out.append({"path": p, "words": called, "inside": words(str(h.get("name", ""))), "look": look,
			"key": "%s|%d|%d|%d" % [f, h.size, FileAccess.get_modified_time(p), MADE]})
	return out

# Copies models into the folder; what to tell the player. The same name again takes the old one's place
# (a newer model of the same person).
static func take_in(paths: PackedStringArray) -> String:
	var got := PackedStringArray()
	var bad := PackedStringArray()
	DirAccess.make_dir_recursive_absolute(folder())
	for p in paths:
		var h := head(p)
		var called := name_for(p, h)
		if h.is_empty():
			bad.append("%s isn't a 3D model this can open (a .glb, up to %d MB)." % [called if called != "" else "One", BIGGEST / 1048576])
			continue
		if called == "":
			bad.append("One has no name to go by: call its file after its token (goblin.glb), then add it again.")
			continue
		var to := folder().path_join(called.validate_filename())
		_forgive(to.get_file())
		if FileAccess.file_exists(to) and FileAccess.get_md5(to) == FileAccess.get_md5(p):
			got.append(to.get_file())  # it's there already
			continue
		var part := to + ".adding"  # whole or not at all: the old one stays until the new one is all there
		var bytes := FileAccess.get_file_as_bytes(p)
		var f := FileAccess.open(part, FileAccess.WRITE) if not bytes.is_empty() else null
		var saved := f != null and f.store_buffer(bytes)
		if f != null:
			f.close()
		if not (saved and _put(part, to)):
			if FileAccess.file_exists(part):
				DirAccess.remove_absolute(part)
			bad.append("%s couldn't be saved in Documents/CharacterCompanion/Figures." % to.get_file())
			continue
		got.append(to.get_file())
	if got.size():
		bad.insert(0, "Added: %s." % ", ".join(got))
	return " ".join(bad)

# A finished file into its place. (Android can refuse to rename onto a file that's there.)
static func _put(part: String, to: String) -> bool:
	if DirAccess.rename_absolute(part, to) == OK:
		return true
	if FileAccess.file_exists(to):
		DirAccess.remove_absolute(to)
	return DirAccess.rename_absolute(part, to) == OK

# What a model picked is called in the folder: its own file name; without one (Android's picker gives
# links, some only a number) the name inside the model. "" when neither has a word in it: no token could
# ever fit.
static func name_for(path: String, h: Dictionary) -> String:
	var file := path.get_file()
	if path.begins_with("content://"):
		file = _android_name(path)
		if file == "":
			file = path.uri_decode().get_file()
			file = file.get_slice(":", file.get_slice_count(":") - 1)
	var glb := file.get_extension().to_lower() == "glb"
	var stem := file.get_basename() if glb else file
	var inside := " ".join(words(str(h.get("name", ""))))
	if h.is_empty() or (glb and (inside != "" or not words(stem).is_empty())):
		return file
	if inside != "":
		return inside + ("-" + str(LOOK_WORDS[h.look]) if LOOK_WORDS.has(h.get("look", 0)) else "") + ".glb"
	return stem + ".glb" if not words(stem).is_empty() else ""

# A picked file's own name, asked of Android: its link often has only a number.
static func _android_name(link: String) -> String:
	if not Engine.has_singleton("AndroidRuntime"):
		return ""
	var uri: JavaObject = JavaClassWrapper.wrap("android.net.Uri").parse(link)
	var app: JavaObject = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	var c: JavaObject = app.getContentResolver().query(uri, PackedStringArray(["_display_name"]), "", PackedStringArray(), "", null)
	if JavaClassWrapper.get_exception() != null or c == null:
		return ""
	var out := str(c.getString(0)) if c.moveToFirst() else ""
	c.close()
	return out

# "Goblin-Boss 2" -> ["goblin", "boss"]: small letters, no numbers, no signs.
static func words(s: String) -> PackedStringArray:
	var clean := ""
	for ch in s.to_lower().replace("'", "").replace("’", ""):
		clean += ch if ch.to_upper() != ch else " "  # a letter, of any language with small ones
	return clean.split(" ", false)

# The figure for a token called one of `names`, {} for none. The one whose name fits with the most
# words; the file's own name goes before the one inside it; then the look asked for, or the nearest to
# it; then the shorter file name.
static func pick(figs: Array, names: Array, look := 3) -> Dictionary:
	var best := {}
	var top := 0.0
	for nm in names:
		var have := words(str(nm))
		for f in figs:
			var k := 0.0
			if _within(f.words, have):
				k = f.words.size()
			elif _within(f.inside, have):
				k = f.inside.size() - 0.5 - 0.001 * f.words.size()
			if k > 0.0 and f.look > 0:
				k += 0.3 - 0.1 * absi(f.look - look) + 0.01 * f.look
			if k > top:
				top = k
				best = f
		if not best.is_empty():
			return best
	return best

static func _within(few: PackedStringArray, many: PackedStringArray) -> bool:
	if few.is_empty():
		return false
	for w in few:
		if not w in many:
			return false
	return true

# A GLB's first part, without opening the model: {size, name, look, height, faces}. {} when it isn't one,
# or when its parts point at each other in a way that would take the app down.
static func head(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 20 or f.get_length() > BIGGEST:
		return {}
	if f.get_32() != 0x46546C67:  # "glTF"
		return {}
	f.get_32()
	f.get_32()
	var n := f.get_32()
	if f.get_32() != 0x4E4F534A or n > f.get_length():  # "JSON"
		return {}
	var j := JSON.new()  # quiet about a broken file
	if j.parse(f.get_buffer(n).get_string_from_utf8()) != OK or not j.data is Dictionary or not _sound(j.data):
		return {}
	var out := {"size": f.get_length()}
	out.merge(told(j.data))
	return out

# Every number that names another part names one that's there, and no part is inside itself: Godot's own
# reader trusts them, and a file that lies ends the app.
static func _sound(json: Dictionary) -> bool:
	for k in ["nodes", "meshes", "skins", "animations", "scenes"]:
		if not json.get(k, []) is Array or not json.get(k, []).all(func(x): return x is Dictionary):
			return false
	var nodes: Array = json.get("nodes", [])
	var fits := func(x, many: int) -> bool: return x is float and x >= 0 and x < many and x == floorf(x)
	var fit_nodes := func(d: Dictionary, k: String) -> bool:
		return d.get(k, []) is Array and d.get(k, []).all(fits.bind(nodes.size()))
	var up := PackedInt32Array()  # a node's parent
	up.resize(nodes.size())
	up.fill(-1)
	for i in nodes.size():
		var nd: Dictionary = nodes[i]
		if nd.has("mesh") and not fits.call(nd.mesh, json.get("meshes", []).size()):
			return false
		if nd.has("skin") and not fits.call(nd.skin, json.get("skins", []).size()):
			return false
		if not fit_nodes.call(nd, "children"):
			return false
		for c in nd.get("children", []):
			if up[int(c)] >= 0:
				return false  # in two places
			up[int(c)] = i
	for i in nodes.size():
		var at := i
		for step in nodes.size() + 1:
			at = up[at]
			if at < 0:
				break
		if at >= 0:
			return false  # round and round
	for sk in json.get("skins", []):
		if not fit_nodes.call(sk, "joints") or (sk.has("skeleton") and not fits.call(sk.skeleton, nodes.size())):
			return false
	for sc in json.get("scenes", []):
		if not fit_nodes.call(sc, "nodes"):
			return false
	for an in json.get("animations", []):
		for ch in an.get("channels", []) if an.get("channels", []) is Array else []:
			var to = ch.get("target") if ch is Dictionary else null
			if not to is Dictionary or (to.has("node") and not fits.call(to.node, nodes.size())):
				return false
	return true

# What Panel Maker writes beside a model: its name, its height, and the face each pose has.
static func told(json: Dictionary) -> Dictionary:
	var nodes = json.get("nodes")
	if nodes is Array:
		for nd in nodes:
			var x = nd.get("extras") if nd is Dictionary else null
			if not (x is Dictionary and x.has("faces")):
				continue
			var faces = JSON.parse_string(str(x.faces))
			var away = JSON.parse_string(str(x.get("away", "{}")))
			return {"name": str(x.get("name", str(nd.get("name", "")).get_slice(".", 0))), "height": float(x.get("height", 0.0)),
				"look": clampi(int(x.get("style", 2)), 1, 3),  # Every day goes without saying
				"faces": faces if faces is Dictionary else {}, "away": away if away is Dictionary else {}}
	return {}

# The figure ready to stand on the map, as a scene to copy; null when the file can't be read. Slow the
# first time (call it in a thread), then its kept copy opens at once.
static func ready_scene(fig: Dictionary) -> PackedScene:
	var kept := kept_path(fig)
	if FileAccess.file_exists(kept):
		var had = ResourceLoader.load(kept, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
		if had is PackedScene:
			return had
	if not _begin(str(fig.key)):
		return null
	var root := make(str(fig.path))
	_end(str(fig.key))
	if root == null:
		return null
	for n in root.find_children("*", "", true, false):
		n.owner = root
	var ps := PackedScene.new()
	var err := ps.pack(root)
	root.free()
	if err != OK:
		return null
	var part := kept.get_basename() + ".part.scn"  # (its ending tells the saver what to write)
	if ResourceSaver.save(ps, part, ResourceSaver.FLAG_COMPRESS) != OK or not _put(part, kept):
		DirAccess.remove_absolute(part)
	return ps

# A file that takes the whole app down (or a phone's memory) would do it every time the map opens: which
# one is being made is written down first, and rubbed out after. Found there TRIES times: left alone.
static func _begin(key: String) -> bool:
	var tries := _tries()
	if int(tries.get(key, 0)) >= TRIES:
		return false
	tries[key] = int(tries.get(key, 0)) + 1
	_keep_tries(tries)
	return true

static func _end(key: String) -> void:
	var tries := _tries()
	tries.erase(key)
	_keep_tries(tries)

# The player put it in again: another chance.
static func _forgive(file: String) -> void:
	var tries := _tries()
	for k in tries.keys():
		if str(k).get_slice("|", 0) == file:
			tries.erase(k)
			_keep_tries(tries)

static func _tries() -> Dictionary:
	var f := FileAccess.open(keep_dir.path_join("making.json"), FileAccess.READ)
	var j := JSON.new()
	return j.data if f != null and j.parse(f.get_as_text()) == OK and j.data is Dictionary else {}

static func _keep_tries(tries: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(keep_dir)
	var f := FileAccess.open(keep_dir.path_join("making.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(tries))

static func kept_path(fig: Dictionary) -> String:
	return keep_dir.path_join(str(fig.key).md5_text() + ".scn")

# Kept copies whose model is gone or changed.
static func tidy(figs: Array) -> void:
	var mine := {}
	for f in figs:
		mine[kept_path(f).get_file()] = true
	var tries := _tries()
	var gone := tries.keys().filter(func(k): return not figs.any(func(f): return f.key == k))
	for k in gone:
		tries.erase(k)
	if gone.size():
		_keep_tries(tries)
	if not DirAccess.dir_exists_absolute(keep_dir):
		return
	for f in DirAccess.get_files_at(keep_dir):
		if f.get_extension() == "scn" and not mine.has(f):
			DirAccess.remove_absolute(keep_dir.path_join(f))

# Opens and thins one. Its feet stand on 0, its middle over 0; metas: "tall" (its height standing, in
# its own measure), "wide", "poses" (the animations it has), "faces" (pose -> [eyes, brow, mouth]).
static func make(path: String) -> Node3D:
	if head(path).is_empty():
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK or Lighten.stop:  # (the app is closing)
		return null
	var about := told(st.json)
	var faces: Dictionary = about.get("faces", {})
	var named := PackedStringArray()
	for an in st.json.get("animations", []):
		named.append(str(an.get("name", "")))
	var first := {}  # the face it stands with: only that one counts towards the triangles
	for part in face_parts(faces, best_pose(named, "stand")):
		first[part] = true
	# Colours and thinning before the scene is made: afterwards each part would have to be fetched back
	# from the graphics card, a frame of the running app every time (a second for one figure).
	_true_colours(st)
	Lighten.file(st, WANT, PX, func(n: String) -> bool: return not is_face(n) or faces.is_empty() or first.has(n))
	if Lighten.stop:
		return null
	var plain := {}  # a part's name -> its mesh as plain numbers, to measure
	for nd in st.get_nodes():
		if nd.mesh >= 0:
			plain[String(nd.resource_name)] = st.get_meshes()[nd.mesh].mesh
	# The last false keeps the joints that stand still in a pose (Panel Maker found a foot stayed behind).
	var model := doc.generate_scene(st, 30, false, false) as Node3D
	if model == null:
		return null
	if Lighten.stop:
		model.free()
		return null
	var poses := PackedStringArray()
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		poses.append_array(ap.get_animation_list())
	var used := {}  # the face parts any pose on the map shows
	for p in POSES:
		for part in face_parts(faces, best_pose(poses, p)):
			used[part] = true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if is_face(String(mi.name)) and not faces.is_empty() and not used.has(String(mi.name)):
			mi.get_parent().remove_child(mi)
			mi.free()
	for other in model.find_children("*", "Light3D", true, false) + model.find_children("*", "Camera3D", true, false):
		other.get_parent().remove_child(other)
		other.free()
	var root := Node3D.new()
	root.name = "Figure"
	model.name = "Model"
	root.add_child(model)
	root.set_meta("poses", poses)
	root.set_meta("faces", faces)
	root.set_meta("away", about.get("away", {}))
	pose(root, "stand")
	var box := _box(root, plain)
	if box.size.y <= 0.0001:
		root.free()
		return null
	# A model made to stand on its own middle keeps it (a big nose or a sword would shift the box's).
	var mid := Vector2(box.get_center().x, box.get_center().z)
	if absf(mid.x) < box.size.x * 0.4 and absf(mid.y) < box.size.z * 0.4:
		mid = Vector2.ZERO
	model.position -= Vector3(mid.x, box.position.y, mid.y)
	root.set_meta("tall", box.size.y)
	root.set_meta("wide", maxf(box.size.x, box.size.z))
	# A person's height when the file tells it: a goblin then stays shorter than a hero.
	root.set_meta("height", float(about.get("height", 0.0)))
	return root

const POSES := ["stand", "attack", "hurt"]
# Our three moments -> what a model may call them, best first.
const POSE_NAMES := {
	"stand": ["stand", "idle", "sit", "rest"],
	"attack": ["attack", "aim", "threaten", "reach", "point", "slash", "strike"],
	"hurt": ["hurt", "hit", "groan", "sneak"],
}

static func best_pose(poses: PackedStringArray, moment: String) -> String:
	for want in POSE_NAMES.get(moment, []):
		for p in poses:
			if want in p.to_lower():
				return p
	return "" if moment != "stand" or poses.is_empty() else poses[0]

static func is_face(n: String) -> bool:
	return n.get_slice("_", 0) in ["eyes", "brow", "mouth"] and n.get_slice_count("_") == 2

static func face_parts(faces: Dictionary, p: String) -> Array:
	var f = faces.get(p) if p != "" or faces.is_empty() else faces.values()[0]  # no pose at all: its first face
	if not (f is Array and f.size() == 3):
		return []
	return ["eyes_" + str(f[0]), "brow_" + str(f[1]), "mouth_" + str(f[2])]

# Puts a figure (made by make, or a copy of it) in one of our moments. A pose is one drawing, not a film.
static func pose(root: Node3D, moment: String) -> void:
	var poses: PackedStringArray = root.get_meta("poses", PackedStringArray())
	var p := best_pose(poses, moment)
	if p == "":
		p = best_pose(poses, "stand")
	if p != "":
		for sk in root.find_children("*", "Skeleton3D", true, false):
			sk.reset_bone_poses()
	for ap: AnimationPlayer in root.find_children("*", "AnimationPlayer", true, false):
		if ap.has_animation(p):
			_set_pose(ap, ap.get_animation(p))
	var on := face_parts(root.get_meta("faces", {}), p)
	var away: Dictionary = root.get_meta("away", {})  # a pose -> the parts it leaves out (an arrow, a shut book)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if is_face(n) and not on.is_empty():
			mi.visible = n in on
		for q in away:
			if away[q] is Array and n in away[q]:
				mi.visible = not (away.get(p) is Array and n in away[p])
				break

# The first moment of an animation, set by hand: an AnimationPlayer only plays inside the scene.
static func _set_pose(ap: AnimationPlayer, an: Animation) -> void:
	var top := ap.get_node_or_null(ap.root_node)
	if top == null:
		return
	for k in an.get_track_count():
		if an.track_get_key_count(k) == 0:
			continue
		var at := an.track_get_path(k)
		var n := top.get_node_or_null(NodePath(at.get_concatenated_names()))
		var v = an.track_get_key_value(k, 0)
		var b := (n as Skeleton3D).find_bone(at.get_concatenated_subnames()) if n is Skeleton3D and at.get_subname_count() > 0 else -1
		match an.track_get_type(k):
			Animation.TYPE_POSITION_3D:
				if b >= 0: n.set_bone_pose_position(b, v)
				elif n is Node3D: n.position = v
			Animation.TYPE_ROTATION_3D:
				if b >= 0: n.set_bone_pose_rotation(b, v)
				elif n is Node3D: n.quaternion = v
			Animation.TYPE_SCALE_3D:
				if b >= 0: n.set_bone_pose_scale(b, v)
				elif n is Node3D: n.scale = v

# How much room it takes as it stands now, bones and all.
static func _box(root: Node3D, plain := {}) -> AABB:
	var box := AABB()
	var got := false
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null:
			continue
		var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var xf := _to(root, mi)
		var bones := []
		if sk != null and mi.skin != null:
			xf = _to(root, sk)
			for i in mi.skin.get_bind_count():
				var bn := mi.skin.get_bind_bone(i)
				if mi.skin.get_bind_name(i) != &"":
					bn = sk.find_bone(mi.skin.get_bind_name(i))
				bones.append(sk.get_bone_global_pose(maxi(bn, 0)) * mi.skin.get_bind_pose(i))
		for s in mi.mesh.get_surface_count():
			var a: Array = plain[String(mi.name)].get_surface_arrays(s) if plain.has(String(mi.name)) else mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bi = a[Mesh.ARRAY_BONES]
			var bw = a[Mesh.ARRAY_WEIGHTS]
			var each: int = bi.size() / vs.size() if bi != null and vs.size() > 0 else 0
			for i in range(0, vs.size(), 3):  # every third corner is plenty
				var v := vs[i]
				if each > 0 and not bones.is_empty():
					v = Vector3.ZERO
					for e in each:
						var w: float = bw[i * each + e]
						if w > 0.0:
							v += (bones[bi[i * each + e]] * vs[i]) * w
				v = xf * v
				if not got:
					box = AABB(v, Vector3.ZERO)
					got = true
				else:
					box = box.expand(v)
	return box

static func _to(root: Node3D, n: Node) -> Transform3D:
	var xf := Transform3D()
	while n != null and n != root:
		if n is Node3D:
			xf = n.transform * xf
		n = n.get_parent()
	return xf

# Colours painted on the corners themselves (Panel Maker's faces) are stored in linear light, and the
# Compatibility renderer shows them as they are: brows nearly black. Its material is called "face";
# what glows (eyes, a sword's edge) looked washed out when converted, so only that one is.
static func _true_colours(st: GLTFState) -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	for gm in st.get_meshes():
		var old: ImporterMesh = gm.mesh
		var made := ImporterMesh.new()
		var changed := false
		for s in old.get_surface_count():
			var m := old.get_surface_material(s)
			var a := old.get_surface_arrays(s)
			if m is BaseMaterial3D and m.resource_name == "face" and m.vertex_color_use_as_albedo and a[Mesh.ARRAY_COLOR] != null:
				var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
				for k in c.size():
					c[k] = c[k].linear_to_srgb()
				a[Mesh.ARRAY_COLOR] = c
				changed = true
			made.add_surface(old.get_surface_primitive_type(s), a, [], {}, m, old.get_surface_name(s), old.get_surface_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		if changed and old.get_blend_shape_count() == 0:
			made.resource_name = old.resource_name
			gm.mesh = made
