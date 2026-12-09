# Renders the Ask pill and the agent chat on a D&D Beyond character (phone, 2x, Obsidian).
# The agent's words are made up here: no agent runs.
# Needs a window: godot --path app -s res://tests/render_ask.gd -- <D&D Beyond JSON> <out dir> <spec>...
# spec: reading (an answer being read aloud, lit) | pill | low (scrolling: the pill over the tab row) | left | empty | short (one question) | chat (an answer and a change waiting for Yes / No) | yes (after Yes: one line, the slots lit up) | back (5 s later) | typed (after a typed "no") | swiped (a swipe left on the Sheet tab) | hint (the one-time swipe hint) | live (a real question to Claude through the agent link; a change it asks for gets a Yes after 1.5 s)
# (While the screen is locked, run it through ~/.config/plasmallm/tools/godot-offscreen.sh.)
extends SceneTree
const K := preload("res://ui/kit.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Sheet := preload("res://ui/sheet.gd")
const AgentDesk := preload("res://core/agent_desk.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false  # draw every frame: renders wait for one
	K.S = 2.0
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for spec in args.slice(2):
		var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(raw)))
		ch["display"] = {"theme": "obsidian"}
		ch["id"] = "render-ask-" + spec  # its own desk per picture
		var vp := SubViewport.new()
		vp.size = Vector2i(int(412 * K.S), int(915 * K.S))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		if spec == "restored":
			# A chat from before the app restarted: logged, then a new desk reads the log.
			var old = AgentDesk.new()
			old.ch = ch
			old.say("me", "Pay the ferryman 5 gold.")
			var pr: Dictionary = old.propose([{"op": "coins", "amount": 5, "coin": "gp"}], "The ferryman")
			old.answer(pr.id, true)
			old.agent_chunk("Paid: Tamsin has 375 gold left.")
			old.end_turn()
			old.say("me", "Thanks!")
			old.agent_chunk("Any time.")
			old.end_turn()
		var sh = Sheet.new()
		sh.tab = "Spells" if spec in ["low"] else "Sheet"
		sh.setup(ch)
		vp.add_child(sh)
		sh.size = Vector2(vp.size)
		for i in 3:
			await process_frame
		if spec == "left":
			sh._pill_side = "left"
			sh._pill_place()
		if spec == "low":
			sh.scroll.scroll_vertical = 300
			await process_frame
			sh._pill_down_low()
			sh._tuck_timer.stop()
		if spec == "swiped":
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.global_position = Vector2(330, 500) * K.S
			sh._swipe_input(ev)
			var up: InputEventMouseButton = ev.duplicate()
			up.pressed = false
			up.global_position = Vector2(120, 510) * K.S
			sh._swipe_input(up)
		if spec == "live":
			sh._ask_open(false)
			sh._chat.field.text = OS.get_environment("ASK_Q") if OS.get_environment("ASK_Q") != "" else "I cast Shield because an arrow hit me. Can you update my sheet?"
			sh._chat.send()
			var d = sh.desk()
			var t0 := Time.get_ticks_msec()
			var said_yes := false
			while Time.get_ticks_msec() - t0 < 150000:
				await create_timer(0.5).timeout
				if d.pending().size() and not said_yes:
					said_yes = true
					await create_timer(1.5).timeout
					sh._chat.answer(d.pending()[0], true)
				if not d.busy and d.messages.size() > 2 and Time.get_ticks_msec() - t0 > 4000:
					break
			await create_timer(6.5).timeout  # the 5 s highlight, then the chat comes back
			sh.get_tree().root.get_node("AgentLink_" + str(ch.id).validate_node_name()).stop()
		if spec in ["md", "reading"]:
			sh.desk().say("me", "Can Sela grapple the goblin while holding her staff?")
			sh.desk().say("agent", "**Yes**, as long as she has *one hand free*. In the 2024 rules a grapple is an **Unarmed Strike** option:\n\n- The goblin makes a Strength or Dexterity save (DC 8 + Sela's STR mod + proficiency).\n- On a fail it has the *Grappled* condition.\n\nSource: [SRD 5.2 · Unarmed Strike](https://open5e.com/rules) · the DM may rule otherwise.")
			sh._ask_open(false)
			if spec == "reading":  # read aloud: the answer lit (no sound: only the mark is set)
				var V = load("res://core/agent_voice.gd")
				V.Prefs.set_values({"voice": true})
				V._reading = sh.desk().messages[-1]
				sh._chat.refresh()
		if spec in ["fold", "open", "menu", "scrolled"]:
			# Folding: finished changes, rolls and the app's lines are one line each; the words stay.
			var d = sh.desk()
			d.say("me", "Roll Stealth for Sela, then take the shield off her pack list.")
			d.say("roll", "Stealth check: d20 (13) + 4 = 17", [], "Stealth check: 17")
			d.agent_chunk("**17** on Stealth: she slips past unless a guard has a passive Perception of 17 or more.")
			d.end_turn()
			var r: Dictionary = d.propose([{"op": "coins", "amount": 5, "coin": "gp"}], "Paid the ferryman")
			d.answer(r.id, true)
			d.messages.append({"who": "app", "text": "Journal saved", "detail": "We rolled Stealth (17) and paid the ferryman 5 gp.\nNext: nothing pending"})
			d.messages.append({"who": "app", "text": "Started fresh, from the journal", "detail": "[Sent automatically by the Character Companion app…]"})
			d.agent_chunk("I'm ready for anything else.")
			d.end_turn()
			if spec == "scrolled":
				for i in 6:
					d.say("me", "Question %d about the rules for something long?" % i)
					d.agent_chunk("An answer that runs to a few lines so the chat needs to scroll on a phone screen, number %d." % i)
					d.end_turn()
			sh._ask_open(false)
			if spec == "open":
				for m in d.messages:
					if m.who in ["roll", "change"] or m.get("text") == "Journal saved":
						m["open"] = true
				sh._chat.refresh()
			if spec == "menu":
				for i in 4:
					await process_frame
				sh._chat.journal_menu()
			if spec == "scrolled":
				for i in 6:
					await process_frame
				sh._chat.scroll.scroll_vertical = 0
				await process_frame
				d.say("me", "One more?")
				d.agent_chunk("Arrived while scrolled up.")
				for i in 6:
					await process_frame
		if spec == "hint":
			sh.show_swipe_hint()
		if spec == "short":
			sh.desk().say("me", "What's Sela's passive Perception?")
			sh.desk().say("agent", "11: 10 + her Wisdom modifier (+1). She isn't proficient in Perception.")
			sh._ask_open(false)
		if spec == "charmenu":
			# The character's menu with the frame choice (needs ASK_NAMED=1, see "times").
			if OS.get_environment("ASK_NAMED") != "":
				preload("res://core/agent_prefs.gd").set_values({"kind": "relay", "relay_host": "127.0.0.1:1"})
			if OS.get_environment("ASK_FRAME") != "":
				ch["display"]["frame"] = OS.get_environment("ASK_FRAME")
			# A stand-in portrait (deleted after), so the portrait frame choice shows.
			var Pt := preload("res://core/portraits.gd")
			DirAccess.make_dir_recursive_absolute(Pt.dir)
			var b := FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(load("res://core/agent_prefs.gd").wizard_pic(str(load("res://core/agent_prefs.gd").wizards()[0]))))
			Pt.save_bytes(str(ch.id), b)
			sh._refresh() if sh.has_method("_refresh") else null
			sh._menu()
			if OS.get_environment("ASK_FACEMENU") != "":
				sh._ask_open(false)
				sh._chat._face_menu()
			for i in 6:
				await process_frame
		if spec == "charmenu":
			for i in 6:
				await process_frame
			DirAccess.remove_absolute(ProjectSettings.globalize_path(preload("res://core/portraits.gd").path_for(str(ch.id))))
		if spec == "times":
			# Times in the chat: a divider when 20 minutes or more passed, or a new day began.
			# With an agent set up, so the title reads "Ask <its name>". Changes the agent settings:
			# back up user://agent.cfg first and put it back after (the render can't, as it quits).
			if OS.get_environment("ASK_FACE") != "":
				sh.ASK_FACE = OS.get_environment("ASK_FACE")
			if OS.get_environment("ASK_NAMED") != "":
				preload("res://core/agent_prefs.gd").set_values({"kind": "relay", "relay_host": "127.0.0.1:1"})
			var d = sh.desk()
			var today := Time.get_date_string_from_system()
			var yest := Time.get_date_string_from_unix_time(Time.get_unix_time_from_system() - 86400)
			var add := func(who: String, text: String, at: String, detail := ""):
				var m: Dictionary = d.say(who, text, [], "", detail)
				m["at"] = at
			add.call("me", "Which 3rd-level spell should Sela learn?", yest + " 21:30:00")
			add.call("agent", "**Counterspell**: it stops an enemy's spell as it's cast, and it's a reaction, so it costs her nothing on her turn.", yest + " 21:30:20")
			add.call("me", "ok, thank you!", yest + " 21:34:00")
			add.call("agent", "You're welcome! Good luck at the table.", yest + " 21:34:10")
			add.call("app", "Journal saved", today + " 18:12:00", "Counterspell chosen.\nNext: nothing pending")
			add.call("app", "Started fresh in the same tab", today + " 18:12:30", "…")
			add.call("agent", "Ready for anything else you'd like help with for Sela.", today + " 18:12:40")
			add.call("me", "Who is Morwen of the Ash Tower?", today + " 18:40:00")
			add.call("agent", "**Morwen of the Ash Tower** is the archmage your DM mentioned last session: she trained the guild's battle-mages.", today + " 18:40:15")
			add.call("me", "Should Sela adventure with a kender?", today + " 18:41:00")
			add.call("agent", "It could be a lot of fun! Just keep an eye on her **Wand of Magic Missiles**.", today + " 18:41:20")
			sh._ask_open(false)
			for i in 8:
				await process_frame
			if OS.get_environment("ASK_TOP") != "":
				sh._chat.scroll.scroll_vertical = 0
				for i in 3:
					await process_frame
		if spec == "longfold":
			# Older long answers show their first lines and "Show all"; the newest stays open.
			var d = sh.desk()
			var long := "**Counterspell** stops a spell as it's cast: a reaction, so it costs Sela nothing on her turn.\n\n- **Fly**: 10 minutes of flight for a friend or herself, concentration.\n- **Dispel Magic**: ends a spell already on a target, such as a curse or a charm.\n- **Haste**: doubles a friend's speed and gives an extra action.\n\nMy pick would be **Counterspell** plus either **Fly** or **Dispel Magic**. Your choice may depend on whether another party member already covers dispelling.\n\nSource: SRD 5.1."
			d.say("me", "Which 3rd-level spells should Sela learn?")
			d.say("agent", long)
			d.say("me", "And for level 4?")
			d.say("agent", long.replace("Counterspell", "Polymorph"))
			d.say("me", "ok, thank you!")
			d.say("agent", "You're welcome! " + long.replace("Counterspell", "Wall of Fire"))
			sh._ask_open(false)
			if OS.get_environment("ASK_OPEN") != "":
				d.messages[3]["open"] = true
				sh._chat.refresh()
			for i in 8:
				await process_frame
			sh._chat.scroll.scroll_vertical = 0
			for i in 3:
				await process_frame
		if spec == "longstatus":
			# The status line wraps instead of widening the sheet; the chat shrinks over the keyboard.
			var d = sh.desk()
			d.say("me", "do you know who Morwen is?")
			d.agent_chunk("Yes. **Morwen of the Ash Tower** is the archmage from your campaign's notes. " .repeat(4))
			d.end_turn()
			sh._ask_open(false)
			d.status_text = "Through my computer · disconnected (asks reconnect)"
			d.changed.emit()
			if OS.get_environment("ASK_KB") != "":
				sh._kb_fake = float(OS.get_environment("ASK_KB")) * K.S
				sh._chat.field.text = "testing something,"
			for i in 8:
				await process_frame
		if spec == "restored":
			sh._ask_open(false)
		if spec in ["empty", "chat", "yes", "back", "typed"]:
			var d = sh.desk()
			if spec != "empty":
				d.say("me", "Sela just got hit by an arrow. Can she still use Shield?")
				d.say("agent", "Yes. Shield is a reaction when you're hit: +5 AC until the start of your next turn, including against that arrow, so it may miss after all. Sela has 4 level-1 slots left.", [{"title": "SRD 5.1 · Shield"}])
				var r: Dictionary = d.propose([{"op": "cast", "spell": "Shield"}], "Cast Shield as a reaction (+5 AC until your next turn)")
				if not r.ok:
					r = d.propose([{"op": "use", "what": "Level 1 slots"}], "Cast Shield as a reaction (+5 AC until your next turn)")
				if not r.ok:  # no Shield, no level 1 slots (a warlock): a potion instead
					r = d.propose([{"op": "heal", "amount": 7}], "Drank a potion of healing")
				if not r.ok:
					printerr("render_ask: no change to ask for: ", r.get("error", ""))
			sh._ask_open(false)
			if spec in ["yes", "back"]:
				for i in 4:
					await process_frame
				sh._chat.answer(d.pending()[0], true)
			if spec == "back":
				await create_timer(5.6).timeout
			if spec == "typed":
				sh._chat.field.text = "no"
				sh._chat.send()
		for i in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(args[1] + "/ask-%s.png" % spec)
		if spec == "reading":
			load("res://core/agent_voice.gd").Prefs.set_values({"voice": false})  # back off after the picture
		vp.queue_free()
		await process_frame
	# The test characters' agent folders (chat logs) go too.
	for spec in args.slice(2):
		var dir := ProjectSettings.globalize_path("user://agent_files/render-ask-" + spec)
		var da := DirAccess.open(dir)
		if da:
			da.include_hidden = true
			for f in da.get_files():
				DirAccess.remove_absolute(dir.path_join(f))
			DirAccess.remove_absolute(dir)
	quit()
