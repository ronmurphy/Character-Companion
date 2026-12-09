# Live check of the agent's web tools (needs the internet): runs rules_lookup, web_search and
# web_fetch through the same path the agent uses, and prints the Markdown each returns.
#   godot --headless --path app -s res://tests/web_live.gd -- [query]
extends SceneTree

const Tools := preload("res://core/agent_tools.gd")
const WebGet := preload("res://core/web_get.gd")
const AgentDesk := preload("res://core/agent_desk.gd")

var left := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var q: String = args[0] if args.size() else "grapple"
	var desk = AgentDesk.for_character({"id": "web-live", "meta": {"rules": "2024"}, "identity": {"name": "Test"}})
	var calls := [["rules_lookup", {"query": q}], ["web_search", {"query": q + " 5e rules"}], ["web_fetch", {"url": "https://www.dndbeyond.com/srd"}]]
	left = calls.size()
	for c in calls:
		var r: Dictionary = Tools.run(desk, c[0], c[1])
		if not r.has("web"):
			_show(c[0], r)
			continue
		var t0 := Time.get_ticks_msec()
		WebGet.run(root, r.web, func(answers):
			_show("%s (%d ms)" % [c[0], Time.get_ticks_msec() - t0], Tools.web_result(desk, r.web, answers)))

func _show(label: String, r: Dictionary) -> void:
	var t: String = r.content[0].text
	print("\n===== %s%s, %d chars\n%s" % [label, " ERROR" if r.get("isError") else "", t.length(), t.substr(0, 1800)])
	left -= 1
	if left <= 0:
		quit()
