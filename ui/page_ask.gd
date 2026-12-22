# A page somebody gave a link to, read by the wizard: what the creator's two readers share (a build,
# ui/make_build.gd; something from the player's book, ui/my_book.gd). The waiting, "Which one?", what went
# wrong, and setting up a wizard when there's none. The fetching and asking: core/page_reader.gd.
# q: ui/make_quick.gd, whose parts and windows these are.
extends RefCounted

const K := preload("res://ui/kit.gd")
const U := preload("res://core/util.gd")
const Reader := preload("res://core/page_reader.gd")
const AgentLink := preload("res://core/agent_link.gd")
const FreeWizard := preload("res://ui/free_wizard.gd")

var q: Control
var t: Dictionary
var _doing := {}  # the page being read: {url, title, md, which}
var _asking: Node
var fetch: Callable = Reader.fetch  # a check gives its own page and its own wizard
var ask: Callable = Reader.ask
var has_wizard: Callable = AgentLink.set_up

func _init(quick: Control) -> void:
	q = quick
	t = q.t

func _again() -> void:
	q.show_page()

# Each reader's own: a link read (which: of several on the page), and whether that one was read before.
func read_one(_url: String, _title: String, _which := "") -> void:
	pass

func _had(_which: String) -> bool:
	return false

func _chosen(_which: String) -> void:
	pass

func _no_wizard() -> Control:
	return K.P({"fill": Color(t.accent, 0.12), "radius": 12, "border": Color(t.accent, 0.7), "bw": 1.0},
		K.HB(10, [K.expand(q._l("A wizard reads the page for you, and none is set up yet.", 14, null, {"wrap": true})), K.center_v(q._chip("Set one up", true, _wizard_win, 13.5))]), [13, 10, 10, 11])

func _wizard_win() -> void:
	var f = FreeWizard.new()
	f.t = t
	f.intro = "Reading a page needs a wizard. It's free with an account you may already have, and it takes a minute:"
	f.outro = "Other ways are behind the gear on the character list."
	f.done.connect(func(_p):
		AgentLink.reset_all(q.get_tree())
		q._close_win()
		_again())
	q._window("Set up your wizard", [f])

func _row_of(title: String, had: bool, fn: Callable) -> Control:
	var x := K.P({}, K.HB(8, [K.expand(q._l(title, 15, null, {"wrap": true}))] + ([K.center_v(q._l("Read", 12, t.success))] if had else []) + [K.center_v(K.icon("chevron", t.text2, 12))]), [0, 9, 0, 10])
	x.set_meta("say", title)
	return K.on_tap(x, fn)

func _field(name_: String, text: String, hint: String, fn: Callable) -> LineEdit:
	var le := LineEdit.new()
	le.name = name_
	le.text = text
	le.max_length = 60
	le.placeholder_text = hint
	K.field(le, t, 15, 8)
	le.text_changed.connect(fn)
	return le

# What's going on, with the seconds: a page takes the wizard ten seconds or a minute.
func _wait_win(words: String) -> void:
	var secs: Label = q._dim("")
	var at := Time.get_ticks_msec()
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(func(): secs.text = "%d seconds" % int((Time.get_ticks_msec() - at) / 1000.0))
	q._on_close = Callable()
	q._window(str(_doing.which) if str(_doing.which) != "" else (str(_doing.title) if str(_doing.title) != "" else "Reading the page"),
		[q._l(words, 16, null, {"wrap": true}), secs, q._ghost("Stop", q._close_win), tick])
	q._win.set_meta("stays", true)  # a tap beside it doesn't stop the reading: Stop, × and Back do
	q._on_close = _let_go

func _let_go() -> void:
	_doing = {}
	if is_instance_valid(_asking):
		_asking.cancel()
	_asking = null

func _which_win(names: Array) -> void:
	var rows := K.VB(0)
	for i in names.size():
		var n := str(names[i])
		if i > 0:
			rows.add_child(K.line(Color(t.text2, 0.14)))
		rows.add_child(_row_of(n, _had(n), _chosen.bind(n)))
	q._on_close = Callable()
	q._window("Which one?", [q._dim("The page has %d." % names.size()), rows])
	q._on_close = _let_go

func _failed(why: String) -> void:
	var url := str(_doing.url)
	var title := str(_doing.title)
	var which := str(_doing.which)
	_doing = {}
	q._on_close = Callable()
	q._window("Couldn't read it", [q._l(why, 15, null, {"wrap": true}),
		K.HB(10, [K.expand(q._ghost("Open the page", func(): OS.shell_open(url))), K.expand(q._gold("Try again", read_one.bind(url, title, which)))])])
