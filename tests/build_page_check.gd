# A build on somebody's page (core/build_page.gd) and the wizard reading it (core/page_reader.gd): what of
# a page is sent, "Which one?", the wizard's words as data, and a chat of its own with no tools, no sheet and
# nothing left behind, over a stand-in API here. The pages are made up; tests/build_page_live.gd reads real ones.
# godot --headless --path . -s res://tests/build_page_check.gd   (all.sh gives it a HOME of its own)
extends SceneTree
const Page := preload("res://core/build_page.gd")
const Reader := preload("res://core/page_reader.gd")
const Web := preload("res://core/web.gd")
const Prefs := preload("res://core/agent_prefs.gd")
const Tools := preload("res://core/agent_tools.gd")
const Build := preload("res://core/build_plan.gd")

var fails := 0
var n := 0
var srv := TCPServer.new()
var port := 0
var bodies := []
var reply := ""
var code := 200
var held := false

func ok(what: String, good: bool, got = null) -> void:
	n += 1
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_pages()
	_words()
	await _asking()
	print("%d checks, %d failed" % [n, fails])
	quit(1 if fails else 0)

func _pages() -> void:
	var why := "because of a long story told in many words, " .repeat(30)
	var spells := "1st Level: " + ", ".join(range(1, 60).map(func(i): return "spell number %d" % i))
	var html := "<html><head><title>Made Up &amp; Co</title></head><body><header>Menu</header><main><h1>Made Up</h1><ul><li>Level 1 Fighter</li><li>Equipment</li></ul>" \
		+ "<h3>Level 1 Fighter</h3><p><strong>Fighting Style –</strong> <a href=\"/styles\">Archery</a>. %s</p><p>%s</p><h4>Level 1 Strategy</h4><p>Stand at the back.</p>" % [why, spells] \
		+ "<h3>Equipment</h3><p>A long rope.</p><h4>Purchasing Goals</h4><p>A longer rope.</p><h3>Level 2 Fighter</h3><p>%s</p>" % why.repeat(4) \
		+ "<h2>2 Replies to “Made Up”</h2><p>First! Level 3 should be a wizard.</p></main></body></html>"
	var md: String = Web.html_to_markdown(html, "https://example.com/a/", 1000000).markdown
	var cut := Page.cut(md)
	ok("the levels and their picks are sent", cut.contains("### Level 1 Fighter") and cut.contains("Fighting Style – Archery.") and cut.contains("### Level 2 Fighter"), cut.left(400))
	ok("not the links, the shopping, how to play it, or the replies", ["example.com", "rope", "Stand at the back", "First!", "wizard"].all(func(w): return not cut.contains(w)), cut)
	ok("why it's good is cut short, a list of spells isn't", not cut.contains(why) and cut.contains("spell number 40"), cut.length())
	ok("one build on it: nothing to pick", Page.parts(md) == [], Page.parts(md))
	var long := "### Level 1\n" + (("Words, and more words. ".repeat(40) + "\n").repeat(12) + "### Level 2\n").repeat(10)
	ok("a very long page stays under the limit", Page.cut(long).length() <= Page.BUDGET and Page.cut(long).length() > 5000, Page.cut(long).length())
	var many := "# Rogues\n\nWords.\n\n## Changing them\n\nMore.\n\n## First Way\n\n### Race: Elf\n\n### Level 1\n\na\n\n### Level 3\n\nb\n\n### Level 4\n\nc\n\n## Second Way\n\n### Level 1\n\nd\n\n### Level 3\n\ne\n\n### Level 4\n\nf\n\n## Thanks\n\nBye.\n"
	ok("two builds: both by name", Page.parts(many) == ["First Way", "Second Way"], Page.parts(many))
	var second := Page.cut(many, "Second Way")
	ok("the one picked, alone", second.contains("Second Way") and second.contains("### Level 3") and not second.contains("First Way") and not second.contains("Bye"), second)
	ok("the list: only what's under its builds", Page.menu("<nav><a href='/a-guide/'>A guide</a><a href='/category/builds/'>Builds</a><a href='https://other.site/x/'>Elsewhere</a><a href='/one/'>One &amp; Only</a><a href='/tag/x/'>x</a><a href='/two/'>Two</a></nav>") == [{"title": "One & Only", "url": "https://tabletopbuilds.com/one/", "kind": "Builds"}], null)
	ok("no list there: none", Page.menu("<html><body>We moved</body></html>") == [])

func _words() -> void:
	ok("words and a fence around it", Page.json_in("Sure! {braces} here:\n```json\n{\"a\": {\"b\": \"}{\\\"\"}}\n``` Done.") == {"a": {"b": "}{\""}}, Page.json_in("Sure! {braces} here:\n```json\n{\"a\": {\"b\": \"}{\\\"\"}}\n``` Done."))
	ok("cut off in the middle: nothing", Page.json_in("{\"a\": [1, 2") == {} and Page.json_in("no") == {})
	ok("a plan, names, or why not", Page.answer("{\"levels\": [\"Rogue\"]}").has("plan") and Page.answer("{\"builds\": [\"A\", {\"name\": \"B\"}, \"\"]}") == {"builds": ["A", "B"]} and Page.answer("{\"none\": \"a cake recipe\"}") == {"none": "a cake recipe"} and Page.answer("{\"levels\": []}") == {})
	# What a wizard sends, as the plan takes it.
	var c: Dictionary = Build.clean({"year": "2014", "species": "Human", "lineage": "Variant", "skills": ["Animal Handling", "Swimming"], "up": {"cha": 2, "dex": 1, "con": 1},
		"levels": [{"class": "Warlock"}, {"class": "Warlock", "picks": {"invocations": ["Agonizing Blast", "Devil's Sight"]}}, {"class": "Warlock"}, {"class": "Warlock"},
			{"class": "Warlock", "picks": {"invocations": ["Agonizing Blast", "Devil's Sight", "Mask of Many Faces"]}}]}).build
	ok("a human, variant: not the free rules' human", c.species == "Human" and c.species_said == "Variant Human", c)
	ok("the whole list again at a later level: only what's new", c.levels[4].picks.invocations == ["Mask of Many Faces"], c.levels[4])
	ok("skills by the rules' names", c.skills == ["animal-handling"] and c.up == {"cha": 2, "dex": 1, "con": 1}, [c.get("skills"), c.up])
	for w in [["Elf", "High Elf", "High Elf"], ["High Elf", "", "High Elf"], ["Dwarf", "Hill", "Hill Dwarf"], ["Human", "Standard", "Human"]]:
		var s: Dictionary = Build.clean({"species": w[0], "lineage": w[1], "levels": ["Fighter"]}).build
		ok("%s + %s is the free rules' %s" % w, not s.has("species_said"), s)
	var red: Dictionary = Build.clean({"species": "Dragonborn", "lineage": "Gold", "levels": ["Fighter"]}).build
	ok("a gold dragonborn", red.get("dragon", "") == "Gold" and not red.has("species_said") and load("res://core/maker.gd").make(Build.choices(red)).made.dragon == "Gold", red)
	var again: Dictionary = Build.clean(Build.clean({"species": "Custom Lineage", "levels": ["Fighter"]}).build).build
	ok("cleaned twice: still what the page said", again.get("species_said", "") == "Custom Lineage", again)

# ---------- the wizard ----------

func _serve() -> void:
	while srv.is_listening():
		await process_frame
		if srv.is_connection_available():
			_one(srv.take_connection())

func _one(c: StreamPeerTCP) -> void:
	var got := PackedByteArray()
	while true:
		await process_frame
		c.poll()
		var have := c.get_available_bytes()
		if have > 0:
			got.append_array(c.get_data(have)[1])
		var s := got.get_string_from_utf8()
		var at := s.find("\r\n\r\n")
		if at < 0:
			continue
		var len_ := RegEx.create_from_string("(?i)content-length: (\\d+)").search(s)
		if len_ == null or got.size() >= at + 4 + int(len_.get_string(1)):
			bodies.append(JSON.parse_string(s.substr(at + 4)))
			break
	while held:
		await process_frame
	var out := JSON.stringify({"choices": [{"message": {"role": "assistant", "content": reply}}]} if code == 200 else {"error": {"message": "no"}}).to_utf8_buffer()
	c.put_data(("HTTP/1.1 %d X\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, out.size()]).to_utf8_buffer())
	c.put_data(out)
	for i in 5:
		await process_frame
	c.disconnect_from_host()

func _ask() -> Array:
	var got := []
	var r = Reader.ask(root, "BRIEF", "QUESTION", func(x): got.append(x))
	got.append(r)
	return got

func _until(good: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	while not good.call() and Time.get_ticks_msec() - t0 < 8000:
		await process_frame

func _left() -> bool:
	var base := OS.get_environment("CC_AGENT_FILES") if OS.get_environment("CC_AGENT_FILES") != "" else "user://agent_files"
	return DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(base.path_join("page-reader")))

func _asking() -> void:
	ok("a link as it's pasted", Reader.tidy(" example.com/x ") == "https://example.com/x" and Reader.tidy("http://a.b/c") == "http://a.b/c" and Reader.tidy("two words.") == "two words.")
	var no := []
	Reader.fetch(root, "http://192.168.1.4/x", func(r): no.append(r))
	Reader.fetch(root, "file:///etc/passwd", func(r): no.append(r))
	ok("only public pages", no.size() == 2 and not no[0].ok and not no[1].ok, no)
	# None set up.
	Prefs.set_values({"kind": "none"})
	var g := _ask()
	await _until(func(): return g.size() > 1)
	ok("no wizard: it says so", g.size() == 2 and not g[1].ok and str(g[1].why).contains("No wizard is set up"), g)
	port = 0
	for p in range(38211, 38240):
		if srv.listen(p, "127.0.0.1") == OK:
			port = p
			break
	_serve()
	Prefs.set_values({"kind": "api", "provider": "openai", "base_url": "http://127.0.0.1:%d/v1" % port, "model": "stand-in", "voice": true})
	Prefs.set_api_key("not-a-key")
	reply = "{\"levels\": [\"Rogue\"]}"
	g = _ask()
	await _until(func(): return g.size() > 1)
	ok("the answer comes back", g.size() == 2 and g[1].ok and g[1].text == reply, g)
	if bodies.size():
		var b: Dictionary = bodies[0]
		ok("no tools at all (an empty list is refused)", not b.has("tools"), b.keys())
		ok("only the brief and the question", b.messages == [{"role": "system", "content": "BRIEF"}, {"role": "user", "content": "QUESTION"}], b.messages)
	await _wait(6)
	ok("nothing of it stays", not _left() and root.find_child("AgentApi_*", false, false) == null, root.get_children())
	# The next page is a new chat.
	g = _ask()
	await _until(func(): return g.size() > 1)
	ok("the next one knows nothing of the last", bodies.size() == 2 and bodies[1].messages.size() == 2, bodies.size())
	code = 429
	g = _ask()
	await _until(func(): return g.size() > 1)
	ok("the API says no: why, in words", g.size() == 2 and not g[1].ok and str(g[1].why).contains("429"), g)
	code = 200
	# Stopped, and a window that went away.
	held = true
	g = _ask()
	await _until(func(): return bodies.size() == 4)
	g[0].cancel()
	await _wait(6)
	ok("stopped: no answer, nothing left", g.size() == 1 and not is_instance_valid(g[0]) and not _left() and root.find_child("AgentApi_*", false, false) == null, g)
	g = _ask()
	await _until(func(): return bodies.size() == 5)
	g[0].queue_free()
	await _wait(6)
	ok("the window closed: the same", g.size() == 1 and not _left() and root.find_child("AgentApi_*", false, false) == null, g)
	held = false
	ok("a character's own chat still has its tools and sheet", Tools.list_for({"id": "x", "identity": {}}).size() > 5 and Tools.list_for({"id": "x", "kind": "reader"}).is_empty())
	await _wait(10)
	srv.stop()

func _wait(k := 3) -> void:
	for i in k:
		await process_frame
