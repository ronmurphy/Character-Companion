#!/bin/bash
# Every headless check at once, side by side (shards), leaving 2 threads free for the user (the
# user, 2026-12-07: "just leave 2 threads, or 1 core, on the laptop for me").
#   tests/all.sh            all of them; prints one line each, and the failures' output
#   tests/all.sh dice hit   only those whose name has one of the words
# Each check gets its own folder in /tmp, deleted afterwards. The two table checks use their own
# ports (CC_TABLE_PORTS 100 to 500), so they never meet a real table or each other.
# Not here: the renders (they need a window: godot-offscreen.sh), the *_live checks (the internet or
# an agent) and the relay checks (Plasma LLM's relay).
# Table checks shift their ports by CC_TABLE_PORTS, 20000 down (27231…): below Linux's
# ports for outgoing connections (32768–60999), which a browser can be holding (2026-12-12:
# Zen held 48032, and the notes check couldn't open its table).
# The test character (tests/test_char.gd): CC_SAMPLE=<file> for one of your own (the app's
# <id>.dndv.json, or a D&D Beyond JSON), made absolute before the cd.
[ -n "$CC_SAMPLE" ] && CC_SAMPLE=$(realpath -- "$CC_SAMPLE") && export CC_SAMPLE
# In a network of its own (only this run's loopback), so two runs at once, or a run beside a real table, never meet.
# Where Linux doesn't allow it, as before. CC_OWN_NET: set once inside (or by you, to stay out of it).
if [ -z "$CC_OWN_NET" ] && unshare -rn sh -c 'ip link set lo up' 2> /dev/null; then
	export CC_OWN_NET=1
	exec unshare -rn sh -c 'ip link set lo up; exec bash "$@"' sh "$0" "$@"
fi
cd "$(dirname "$0")/.." || exit 1
JOBS=${CC_JOBS:-$(( $(nproc) - 2 ))}; [ "$JOBS" -lt 1 ] && JOBS=1
TMP=$(mktemp -d /tmp/cc-tests.XXXXXX)
# The owner's test character and PDFs are in ../samples, kept out of the repo (book text outside the
# free rules, account details). Without them a check that needs them is skipped, not failed:
#   own   the owner's character itself (its features and numbers: Healing Light, the PDF answer key)
#   pdfs  D&D Beyond's PDFs in ../samples
#   char  any character: the owner's, or CC_SAMPLE
OWN_SAMPLE=../samples/ddb-100000001.json
SAMPLE=${CC_SAMPLE:-$OWN_SAMPLE}
OWN=0; [ -f "$OWN_SAMPLE" ] && [ "$SAMPLE" -ef "$OWN_SAMPLE" ] && OWN=1
HAVE=0; [ -f "$SAMPLE" ] && HAVE=1
PDFS=0; ls ../samples/*.pdf > /dev/null 2>&1 && PDFS=1
declare -A NEED
for k in unit bonus bonus_ui edition hit hp_rest; do NEED[$k]=own; done
for k in pdf pdf_text srd_spells; do NEED[$k]=pdfs; done
for k in strip_sheet rest_fight gear_width roll_log pickers fight_end mcp links phone_table dm_ask theme two_device riders history sheet_audit panel_min; do NEED[$k]=char; done
# Each check keeps the agent's chats, names and settings in its own folder (CC_AGENT_FILES,
# CC_AGENT_CFG), not the app's; and its own home (HOME, XDG_*), so the app's user:// (characters,
# dm.json, app.cfg) and Documents (maps, play histories) are the check's, never the user's.
# CC_NO_WATCH: an open sheet doesn't look for tables by itself (core/table_net.gd watch), or the checks would
# find each other's; join_call is the one that does.
G="HOME=\$D/home XDG_DATA_HOME=\$D/home/.local/share XDG_CONFIG_HOME=\$D/home/.config CC_AGENT_FILES=\$D/agent_files CC_AGENT_CFG=\$D/agent.cfg CC_NO_WATCH=1 timeout 240 godot --headless --path ."

declare -A CMD
CMD[unit]="$G -s res://tests/run_tests.gd"
CMD[dice]="$G -s res://tests/dice_check.gd"
CMD[hit]="$G -s res://tests/hit_check.gd -- $SAMPLE"
CMD[layer]="$G -s res://tests/layer_check.gd -- \$D"
CMD[cover]="$G -s res://tests/cover_check.gd -- \$D"
CMD[surprise]="$G -s res://tests/surprise_check.gd -- \$D"
CMD[monster_book]="$G -s res://tests/monster_book_check.gd"
CMD[dm_part]="CC_TABLE_PORTS=-19152 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/dm_part_check.gd"
CMD[house_rules]="$G -s res://tests/house_rules_check.gd -- \$D"
CMD[materials]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/materials_check.gd"
CMD[map_roster]="$G -s res://tests/map_roster_check.gd -- \$D"
CMD[encounter]="$G -s res://tests/encounter_check.gd -- \$D"
CMD[enc_budget]="$G -s res://tests/enc_budget_check.gd -- \$D"
CMD[enc_whole]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/enc_whole_check.gd -- \$D"
CMD[fight_room]="$G -s res://tests/fight_room_check.gd -- \$D"
CMD[split_fights]="$G -s res://tests/split_fights_check.gd -- \$D"
CMD[game_night]="$G -s res://tests/game_night_check.gd -- \$D"
CMD[switches]="CC_TABLE_PORTS=-27520 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/switches_check.gd"
CMD[walk_turns]="$G -s res://tests/walk_turns_check.gd -- \$D"
CMD[your_move]="CC_TABLE_CFG=\$D/t.cfg CC_TABLE_ID=dev-holt $G -s res://tests/your_move_check.gd -- \$D"
CMD[walk_rounds]="$G -s res://tests/walk_rounds_check.gd -- \$D"
CMD[away_turns]="$G -s res://tests/away_turns_check.gd -- \$D"
CMD[landing]="$G -s res://tests/landing_check.gd -- \$D"
CMD[turn_kept]="$G -s res://tests/turn_kept_check.gd"
CMD[speed_why]="$G -s res://tests/speed_why_check.gd"
CMD[party_order]="$G -s res://tests/party_order_check.gd -- \$D"
CMD[door_turn]="$G -s res://tests/door_turn_check.gd -- \$D"
CMD[dice_shapes]="$G -s res://tests/dice_shapes_check.gd -- \$D"
CMD[dice_throws]="$G -s res://tests/dice_throws_check.gd -- \$D"
CMD[dice_tray]="$G -s res://tests/dice_tray_check.gd -- \$D"
CMD[dice_hand]="$G -s res://tests/dice_hand_check.gd -- \$D"
CMD[dice_feats]="$G -s res://tests/dice_feats_check.gd -- \$D"
CMD[move_speed]="$G -s res://tests/move_speed_check.gd -- \$D"
CMD[review3]="$G -s res://tests/review3_check.gd -- \$D"
CMD[fight_save]="$G -s res://tests/fight_save_check.gd -- \$D"
CMD[fight_resume]="$G -s res://tests/fight_resume_check.gd -- \$D"
CMD[downsides]="$G -s res://tests/downsides_check.gd -- \$D"
CMD[review4]="$G -s res://tests/review4_check.gd -- \$D"
CMD[dm_rail]="$G -s res://tests/dm_rail_check.gd -- \$D"
CMD[loot_table]="$G -s res://tests/loot_table_check.gd -- \$D"
CMD[dm_do]="CC_TABLE_PORTS=-19210 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/dm_do_check.gd -- \$D"
CMD[npc]="$G -s res://tests/npc_check.gd -- \$D"
CMD[heal_back]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/heal_back_check.gd"
CMD[help]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/help_check.gd"
CMD[help_out]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/help_out_check.gd"
CMD[map_notes]="$G -s res://tests/map_notes_check.gd -- \$D"
CMD[map_colours]="$G -s res://tests/map_colours_check.gd -- \$D"
CMD[links]="$G -s res://tests/links_check.gd"
CMD[mcp]="$G -s res://tests/mcp_check.gd"
CMD[bonus]="$G -s res://tests/bonus_check.gd -- $SAMPLE"
CMD[bonus_ui]="$G -s res://tests/bonus_ui_check.gd -- $SAMPLE"
CMD[strip_sheet]="$G -s res://tests/strip_sheet_check.gd -- $SAMPLE"
CMD[rest_fight]="$G -s res://tests/rest_fight_check.gd -- $SAMPLE"
CMD[gear_width]="$G -s res://tests/gear_width_check.gd -- $SAMPLE"
CMD[roll_log]="$G -s res://tests/roll_log_check.gd -- $SAMPLE"
CMD[sheet_audit]="$G -s res://tests/sheet_audit_check.gd -- $SAMPLE"
CMD[back_rule]="$G -s res://tests/back_rule_check.gd -- \$D"
CMD[bench_hook]="$G -s res://tests/bench_hook_check.gd"
CMD[fog_shader]="$G -s res://tests/fog_shader_check.gd"
CMD[walls_fill]="$G -s res://tests/walls_fill_check.gd"
CMD[seen_walls]="$G -s res://tests/seen_walls_check.gd"
CMD[things]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/things_check.gd -- \$D"
CMD[walls_shots]="$G -s res://tests/walls_shots_check.gd"
CMD[nameless]="$G -s res://tests/nameless_check.gd"
CMD[panel_min]="$G -s res://tests/panel_min_check.gd -- $SAMPLE"
CMD[map_pack]="$G -s res://tests/map_pack_check.gd"
CMD[slow_log]="$G -s res://tests/slow_log_check.gd -- \$D"
CMD[textures_3d]="$G -s res://tests/textures_3d_check.gd"
CMD[figures]="$G -s res://tests/figures_check.gd -- \$D"
CMD[settings_fit]="$G -s res://tests/settings_fit_check.gd -- \$D"
CMD[backup]="$G -s res://tests/backup_check.gd -- \$D"
CMD[portrait_late]="$G -s res://tests/portrait_late_check.gd -- \$D"
CMD[device_kind]="$G -s res://tests/device_kind_check.gd"
CMD[map_fallback]="$G -s res://tests/map_fallback_check.gd -- \$D"
CMD[explore]="$G -s res://tests/explore_check.gd -- \$D"
CMD[edition]="$G -s res://tests/edition_check.gd -- $SAMPLE"
CMD[pickers]="CC_TABLE_PORTS=-19170 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/pickers_check.gd -- $SAMPLE \$D"
CMD[fight_end]="CC_TABLE_PORTS=-19160 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/fight_end_check.gd -- $SAMPLE \$D"
CMD[walls]="CC_TABLE_PORTS=-19140 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/walls_check.gd -- \$D"
CMD[move]="CC_TABLE_PORTS=-19130 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/move_check.gd -- \$D"
CMD[rough_ground]="CC_TABLE_PORTS=-19460 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/rough_ground_check.gd -- \$D"
CMD[start_area]="CC_TABLE_PORTS=-18820 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/start_area_check.gd -- \$D"
CMD[map_swap]="CC_TABLE_PORTS=-18830 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/map_swap_check.gd -- \$D"
CMD[reminders]="CC_TABLE_PORTS=-19420 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/reminders_check.gd -- \$D"
CMD[moments]="CC_TABLE_PORTS=-19430 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/moments_check.gd -- \$D"
CMD[nights]="CC_HISTORY_DIR=\$D/h CC_AGENT_CFG=\$D/agent.cfg CC_TABLE_PORTS=-19450 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/nights_check.gd -- \$D"
CMD[turn_bar]="CC_TABLE_PORTS=-19440 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/turn_bar_check.gd -- \$D"
CMD[hp_rest]="CC_TABLE_PORTS=-19150 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/hp_rest_check.gd -- $SAMPLE \$D"
CMD[pdf]="$G -s res://tests/pdf_check.gd -- ../samples"
CMD[pdf_text]="$G -s res://tests/pdf_text_check.gd -- ../samples"
CMD[srd_spells]="CC_MY_SPELLS=\$D/my_spells.json $G -s res://tests/srd_spells_check.gd -- ../samples"
CMD[srd_data]="$G -s res://tests/srd_data_check.gd"
CMD[level_up]="$G -s res://tests/level_up_check.gd"
CMD[fill_in]="$G -s res://tests/fill_in_check.gd"
CMD[species_op]="$G -s res://tests/species_op_check.gd"
CMD[worn_attunes]="$G -s res://tests/worn_attunes_check.gd -- \$D"
CMD[item_rules]="$G -s res://tests/item_rules_check.gd"
CMD[item_play]="$G -s res://tests/item_play_check.gd"
CMD[spell_add]="$G -s res://tests/spell_add_check.gd"
CMD[switch_char]="CC_TABLE_PORTS=-19400 $G -s res://tests/switch_char_check.gd"
CMD[trail]="CC_TABLE_PORTS=-19070 $G -s res://tests/trail_check.gd"
CMD[map_photo_draw]="$G -s res://tests/map_photo_draw_check.gd"
CMD[launch]="CC_TABLE_PORTS=-19060 $G -s res://tests/launch_check.gd"
CMD[attack_read]="CC_TABLE_PORTS=-19940 $G -s res://tests/attack_read_check.gd"
CMD[own_dice]="CC_TABLE_PORTS=-19930 $G -s res://tests/own_dice_check.gd"
CMD[text_size]="CC_TABLE_PORTS=-19410 $G -s res://tests/text_size_check.gd"
CMD[join_close]="$G -s res://tests/join_close_check.gd -- \$D"
CMD[card_scroll]="$G -s res://tests/card_scroll_check.gd -- \$D"
CMD[still_pic]="$G -s res://tests/still_pic_check.gd -- \$D"
CMD[revive]="$G -s res://tests/revive_check.gd -- \$D"
CMD[smite]="$G -s res://tests/smite_check.gd"
CMD[conc]="CC_TABLE_PORTS=-19230 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/conc_check.gd -- \$D"
CMD[srd_fixes]="$G -s res://tests/srd_fixes_check.gd"
for k in 0 1 2 3 4 5 6 7; do CMD[maker_$k]="$G -s res://tests/maker_check.gd -- $k 8"; done  # all of them: every class at every level
CMD[steer]="$G -s res://tests/steer_check.gd"
CMD[make_quick]="$G -s res://tests/make_quick_check.gd"
CMD[tool_picks]="$G -s res://tests/tool_picks_check.gd"
CMD[make_build]="$G -s res://tests/make_build_check.gd"
CMD[make_book]="$G -s res://tests/make_book_check.gd"
CMD[page_helper]="$G -s res://tests/page_helper_check.gd"
CMD[keyboard]="$G -s res://tests/keyboard_check.gd"
CMD[my_book]="$G -s res://tests/my_book_check.gd"
CMD[build_page]="$G -s res://tests/build_page_check.gd"
CMD[made_sheet]="$G -s res://tests/made_sheet_check.gd"
CMD[srd_fixes2]="$G -s res://tests/srd_fixes2_check.gd"
CMD[sneak_innate]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/sneak_innate_check.gd"
CMD[lay_hands]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/lay_hands_check.gd"
CMD[mastery]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/mastery_check.gd -- \$D"
CMD[fortitude]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/fortitude_check.gd -- \$D"
CMD[play_test]="CC_TABLE_PORTS=-19870 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/play_test_check.gd -- \$D"
CMD[play_test_keep]="CC_TABLE_PORTS=-19890 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/play_test_keep_check.gd -- \$D"
CMD[adventure]="CC_TABLE_PORTS=-19880 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/adventure_check.gd -- \$D"
CMD[multiclass]="$G -s res://tests/multiclass_check.gd"
CMD[srd_making]="$G -s res://tests/srd_making_check.gd"
CMD[srd_origins]="$G -s res://tests/srd_origins_check.gd"
CMD[gifts]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/gifts_check.gd -- \$D"
CMD[class_play]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/class_play_check.gd -- \$D"
CMD[druid_fighter_monk]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/druid_fighter_monk_check.gd -- \$D"
CMD[beast_hits]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/beast_hits_check.gd -- \$D"
CMD[paladin_ranger_rogue]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/paladin_ranger_rogue_check.gd -- \$D"
CMD[class_leftovers]="CC_TABLE_PORTS=-19000 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/class_leftovers_check.gd -- \$D"
CMD[duet30_cast]="CC_TABLE_PORTS=-18970 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet30_cast_check.gd -- \$D"
CMD[sorcerer_warlock_wizard]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/sorcerer_warlock_wizard_check.gd -- \$D"
CMD[spells_low]="CC_TABLE_PORTS=-18990 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spells_low_check.gd -- \$D"
CMD[cantrips]="CC_TABLE_PORTS=-18960 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/cantrips_check.gd -- \$D"
CMD[roll_box]="CC_TABLE_PORTS=-26200 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/roll_box_check.gd -- \$D"  # the box before a player's roll, with real taps
CMD[spells_two]="CC_TABLE_PORTS=-18950 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spells_two_check.gd"
CMD[duet_spells]="CC_TABLE_PORTS=-24100 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_spells_check.gd"
CMD[duet_1227]="CC_TABLE_PORTS=-24700 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_1227_check.gd"
CMD[srd_1228_sheet]="CC_TABLE_PORTS=-24900 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_1228_sheet_check.gd"
CMD[wizard_spells]="CC_TABLE_PORTS=-24400 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/wizard_spells_check.gd"
CMD[wizard_casts]="CC_MY_SPELLS=\$D/my_spells.json CC_TABLE_PORTS=-24500 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/wizard_casts_check.gd"
CMD[duet_options]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_options_check.gd -- \$D"
CMD[checks_combat]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/checks_combat_check.gd -- \$D"
CMD[table_rules]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/table_rules_check.gd -- \$D"
CMD[moves]="CC_TABLE_PORTS=-19010 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/moves_check.gd -- \$D"
CMD[turn_ways]="CC_TABLE_PORTS=-19030 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/turn_ways_check.gd -- \$D"
CMD[monsters_play]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monsters_play_check.gd -- \$D"
CMD[monster_magic]="CC_TABLE_PORTS=-19040 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_magic_check.gd -- \$D"
CMD[magic_items]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/magic_items_check.gd -- \$D"
CMD[item_powers]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/item_powers_check.gd -- \$D"
CMD[items_small]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/items_small_check.gd -- \$D"
CMD[score_books]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/score_books_check.gd -- \$D"
CMD[regen_clock]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/regen_clock_check.gd -- \$D"
CMD[equipment]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/equipment_check.gd -- \$D"
CMD[gear_in_use]="CC_TABLE_CFG=\$D/t.cfg CC_TABLE_PORTS=-19020 $G -s res://tests/gear_in_use_check.gd -- \$D"
CMD[spellcasting]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spellcasting_check.gd -- \$D"
CMD[spells_three]="CC_TABLE_PORTS=-18930 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spells_three_check.gd -- \$D"
CMD[everyday]="CC_TABLE_PORTS=-24600 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/everyday_check.gd -- \$D"
CMD[small_rules]="CC_TABLE_PORTS=-25000 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/small_rules_check.gd -- \$D"
CMD[eight_rules]="CC_TABLE_PORTS=-25200 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/eight_rules_check.gd -- \$D"
CMD[charge]="CC_TABLE_PORTS=-25300 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/charge_check.gd -- \$D"
CMD[attune_leap]="CC_TABLE_PORTS=-25400 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/attune_leap_check.gd -- \$D"
CMD[monster_slots]="CC_TABLE_PORTS=-25500 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_slots_check.gd -- \$D"
CMD[monster_cast]="CC_TABLE_PORTS=-25900 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_cast_check.gd -- \$D"
CMD[lying]="CC_TABLE_PORTS=-27100 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/lying_check.gd -- \$D"
CMD[light_cast]="CC_TABLE_PORTS=-27400 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/light_cast_check.gd -- \$D"
CMD[spell_light]="CC_TABLE_PORTS=-27200 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spell_light_check.gd -- \$D"
CMD[clash_tags]="CC_TABLE_PORTS=-27360 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/clash_tags_check.gd -- \$D"
CMD[spell_walls]="CC_TABLE_PORTS=-27120 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spell_walls_check.gd -- \$D"
CMD[monster_zones]="CC_TABLE_PORTS=-26900 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_zones_check.gd -- \$D"
CMD[monster_entry]="CC_TABLE_PORTS=-26880 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_entry_check.gd -- \$D"
CMD[after_review]="CC_TABLE_PORTS=-25600 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/after_review_check.gd -- \$D"
CMD[skill_tools]="CC_TABLE_PORTS=-25100 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/skill_tools_check.gd -- \$D"
CMD[channel]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/channel_check.gd -- \$D"
CMD[build_plan]="$G -s res://tests/build_plan_check.gd"
CMD[build_level]="$G -s res://tests/build_level_check.gd"
CMD[invocations]="$G -s res://tests/invocations_check.gd"
CMD[swap_option]="$G -s res://tests/swap_option_check.gd"
CMD[duet02_maker]="$G -s res://tests/duet02_maker_check.gd"
CMD[srd_druid]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_druid_check.gd"
CMD[srd_saves]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_saves_check.gd"
CMD[srd_casts]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_casts_check.gd"
CMD[steed_card]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/steed_card_check.gd"
CMD[ride]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/ride_check.gd -- \$D"
CMD[srd_inspire]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_inspire_check.gd"
CMD[again]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/again_check.gd"
CMD[slots_back]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/slots_back_check.gd"
CMD[after_hit]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/after_hit_check.gd -- \$D"
CMD[monster_saves]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_saves_check.gd -- \$D"
CMD[duet_monsters]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_monsters_check.gd -- \$D"
CMD[monster_ways]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_ways_check.gd -- \$D"
CMD[more_fold]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/more_fold_check.gd -- \$D"
CMD[monster_hold]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/monster_hold_check.gd -- \$D"
CMD[duet_1227m]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_1227m_check.gd -- \$D"
CMD[duet_1229]="CC_TABLE_PORTS=-26300 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_1229_check.gd -- \$D"
CMD[duet_1229b]="CC_TABLE_PORTS=-26400 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_1229b_check.gd -- \$D"
CMD[duet_1229c]="CC_TABLE_PORTS=-26500 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_1229c_check.gd -- \$D"
CMD[duet_1229d]="CC_TABLE_PORTS=-26600 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet_1229d_check.gd -- \$D"
CMD[duet30_char]="CC_TABLE_PORTS=-26650 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet30_char_check.gd -- \$D"
CMD[xmas]="CC_TABLE_PORTS=-26700 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/xmas_check.gd -- \$D"
CMD[turn_start]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/turn_start_check.gd -- \$D"
CMD[dec30_rules]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/dec30_rules_check.gd -- \$D"
CMD[lasting]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/lasting_check.gd -- \$D"
CMD[resave]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/resave_check.gd -- \$D"
CMD[duet30_fight]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet30_fight_check.gd -- \$D"
CMD[duet31_fight]="CC_TABLE_PORTS=-27440 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet31_fight_check.gd -- \$D"
CMD[duet02_fight]="CC_TABLE_PORTS=-27640 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet02_fight_check.gd -- \$D"
CMD[duet02_rules]="CC_TABLE_PORTS=-27680 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet02_rules_check.gd"
CMD[duet31_sheet]="CC_TABLE_PORTS=-27480 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet31_sheet_check.gd -- \$D"
CMD[duet02_spells]="CC_TABLE_PORTS=-27560 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/duet02_spells_check.gd -- \$D"
CMD[resave_three]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/resave_three_check.gd -- \$D"
CMD[save_spell]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/save_spell_check.gd -- \$D"
CMD[drift]="CC_TABLE_PORTS=-18890 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/drift_check.gd -- \$D"  # copies of one job that had drifted apart
CMD[drift2a]="CC_TABLE_PORTS=-18870 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/drift2a_check.gd -- \$D"  # …round 2: the sheet and the table
CMD[drift2b]="CC_TABLE_PORTS=-18850 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/drift2b_check.gd -- \$D"  # its second round: maps, links, makers
CMD[lasting_fixes]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/lasting_fixes_check.gd -- \$D"
CMD[hit_back]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/hit_back_check.gd -- \$D"
CMD[don]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/don_check.gd -- \$D"
CMD[item_hit]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/item_hit_check.gd -- \$D"
CMD[dark_fight]="CC_TABLE_PORTS=-18840 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/dark_fight_check.gd -- \$D"
CMD[veils]="CC_TABLE_PORTS=-18840 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/veils_check.gd -- \$D"
CMD[srd_1228_table]="CC_TABLE_PORTS=-24800 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_1228_table_check.gd -- \$D"
CMD[hide]="CC_TABLE_PORTS=-18980 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/hide_check.gd -- \$D"
CMD[fight_moves]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/fight_moves_check.gd -- \$D"
CMD[cunning]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/cunning_check.gd -- \$D"
CMD[oath]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/oath_check.gd -- \$D"
CMD[srd_duet_1223]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_duet_1223_check.gd"
CMD[srd_duet_1224]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_duet_1224_check.gd"
CMD[review5]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/review5_check.gd"
CMD[srd_second]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_second_check.gd"
CMD[spells_high]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spells_high_check.gd"
CMD[srd_area]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_area_check.gd"
CMD[metamagic]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/metamagic_check.gd"
CMD[spells_mid]="CC_TABLE_PORTS=-18940 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/spells_mid_check.gd"
CMD[srd_kinds]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_kinds_check.gd"
CMD[srd_review2]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_review2_check.gd"
CMD[srd_damage]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/srd_damage_check.gd"
CMD[faces]="CC_FACES_DIR=\$D/faces $G -s res://tests/faces_check.gd"
CMD[history]="CC_TABLE_PORTS=-19600 CC_HISTORY_DIR=\$D/history CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/history_check.gd"
CMD[theme]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/theme_check.gd"
CMD[riders]="CC_MY_SPELLS=\$D/my_spells.json CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/rider_check.gd"
CMD[dm_ask]="CC_TABLE_PORTS=-19500 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/dm_ask_check.gd -- \$D"
CMD[map_bar]="CC_TABLE_PORTS=-19120 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/map_bar_check.gd -- \$D"
CMD[map_3d]="CC_TABLE_PORTS=-19090 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/map_3d_check.gd -- \$D"
CMD[guard_look]="CC_TABLE_PORTS=-18920 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/guard_look_check.gd -- \$D"
CMD[look_everyone]="CC_TABLE_PORTS=-24300 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/look_everyone_check.gd -- \$D"
CMD[map_eye]="CC_TABLE_PORTS=-18910 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/map_eye_check.gd -- \$D"
CMD[dm_column]="CC_TABLE_PORTS=-19300 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/dm_column_check.gd -- \$D"
CMD[turn_back]="$G -s res://tests/turn_back_check.gd -- \$D"
CMD[clock]="CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/clock_check.gd -- \$D"
CMD[bodies]="CC_TABLE_PORTS=-19310 CC_TABLE_CFG=\$D/t.cfg CC_AGENT_FILES=\$D/af $G -s res://tests/bodies_check.gd -- \$D"
CMD[walk]="$G -s res://tests/walk_check.gd"
CMD[tracker_b]="CC_TABLE_PORTS=-19080 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/tracker_b_check.gd -- \$D"
CMD[ammo]="CC_TABLE_PORTS=-19220 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/ammo_check.gd -- \$D"
CMD[free_wizard]="$G -s res://tests/free_wizard_check.gd"
CMD[familiars]="$G -s res://tests/familiars_check.gd"
CMD[sfx]="$G -s res://tests/sfx_check.gd"
CMD[grapple]="$G -s res://tests/grapple_check.gd"
CMD[update]="$G -s res://tests/update_check.gd"
CMD[dm_profile]="CC_TABLE_PORTS=-19800 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/table_dm_profile_check.gd -- \$D"
CMD[two_device]="(CC_FACES_DIR=\$D/faces-host CC_REPORT_DIR=\$D/reports CC_TABLE_PORTS=-19900 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/table_net_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_FACES_DIR=\$D/faces-guest CC_TABLE_PORTS=-19900 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/table_net_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[notes]="(CC_TABLE_PORTS=-19200 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/notes_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_TABLE_PORTS=-19200 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/notes_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[display_unit]="CC_TABLE_PORTS=-19530 CC_TABLE_CFG=\$D/t.cfg CC_TABLE_ID=aaaa CC_TABLE_ASK=127.0.0.1 $G -s res://tests/display_check.gd -- unit \$D"
CMD[display]="(mkdir -p \$D/board; (timeout 90 python3 -I tests/pico_board.py Pi2w/display.py \$D/board 27720 85 > \$D/board.log 2>&1 &)
	CC_TABLE_PORTS=-19520 CC_TABLE_CFG=\$D/t.cfg CC_TABLE_ID=aaaa CC_TABLE_ASK=127.0.0.1 $G -s res://tests/display_check.gd -- link \$D; r=\$?; touch \$D/board/stop; [ \$r = 0 ] || tail -8 \$D/board.log; exit \$r)"
NEED[display]=python
CMD[handouts_unit]="CC_TABLE_PORTS=-19320 CC_TABLE_CFG=\$D/t.cfg CC_HANDOUTS_DIR=\$D/ho $G -s res://tests/handouts_check.gd -- unit \$D"
CMD[handouts_home]="CC_TABLE_PORTS=-19330 CC_TABLE_CFG=\$D/t.cfg CC_HANDOUTS_DIR=\$D/ho $G -s res://tests/handouts_check.gd -- home \$D"
CMD[handouts]="(CC_HANDOUTS_DIR=\$D/ho-h CC_TABLE_PORTS=-19240 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/handouts_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_HANDOUTS_DIR=\$D/ho-g CC_TABLE_PORTS=-19240 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/handouts_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[rewards_unit]="$G -s res://tests/rewards_check.gd -- unit"
CMD[loot_unit]="$G -s res://tests/loot_check.gd -- unit"
CMD[turn_lock]="CC_TABLE_PORTS=-19100 CC_TABLE_CFG=\$D/t.cfg $G -s res://tests/turn_lock_check.gd"
CMD[under_bar]="CC_TABLE_PORTS=-19970 $G -s res://tests/under_bar_check.gd"
CMD[update_bar]="CC_TABLE_PORTS=-19950 $G -s res://tests/update_bar_check.gd -- app"
CMD[update_table]="(CC_TABLE_PORTS=-19960 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/update_bar_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; HOME=\$D/g XDG_DATA_HOME=\$D/g/d XDG_CONFIG_HOME=\$D/g/c CC_TABLE_PORTS=-19960 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/update_bar_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[rewards]="(CC_TABLE_PORTS=-19190 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/rewards_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_TABLE_PORTS=-19190 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/rewards_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[loot]="(CC_TABLE_PORTS=-19110 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/loot_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_TABLE_PORTS=-19110 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/loot_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[save_call_unit]="$G -s res://tests/save_call_check.gd -- unit"
CMD[save_call]="(CC_TABLE_PORTS=-19180 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/save_call_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_TABLE_PORTS=-19180 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/save_call_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[check_call_unit]="$G -s res://tests/check_call_check.gd -- unit"
CMD[check_call]="(CC_TABLE_PORTS=-19185 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/check_call_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_TABLE_PORTS=-19185 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=bbbb $G -s res://tests/check_call_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[phone_table]="(CC_TABLE_PORTS=-19700 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/table_phone_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 2; CC_TABLE_PORTS=-19700 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=cccc $G -s res://tests/table_phone_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"
CMD[join_call]="(CC_TABLE_PORTS=-19050 CC_TABLE_CFG=\$D/h.cfg CC_TABLE_ID=aaaa $G -s res://tests/join_call_check.gd -- host \$D > \$D/host.txt 2>&1 &
	sleep 1; CC_TABLE_PORTS=-19050 CC_TABLE_ASK=127.0.0.1 CC_TABLE_CFG=\$D/g.cfg CC_TABLE_ID=cccc ${G/CC_NO_WATCH=1/} -s res://tests/join_call_check.gd -- guest \$D; r=\$?; wait \$!; h=\$?; cat \$D/host.txt | grep -E '^(PASS|FAIL|SCRIPT ERROR)'; [ \$r = 0 ] && [ \$h = 0 ]; exit \$?)"

# A name that fits no check stops it before it starts: beside a good one it was never missed.
for w in "$@"; do
	printf '%s\n' "${!CMD[@]}" | grep -qF -- "$w" || { echo "No check has a name like: $w"; rm -rf "$TMP"; exit 2; }
done
pick=()
for k in "${!CMD[@]}"; do
	if [ $# -eq 0 ]; then pick+=("$k"); else for w in "$@"; do [[ "$k" == *"$w"* ]] && pick+=("$k") && break; done; fi
done

# The longest first, so that none of them is left running alone at the end.
first=()
rest=()
for k in "${pick[@]}"; do
	case "$k" in two_device|make_book|species_op|multiclass|maker_*) first+=("$k") ;; *) rest+=("$k") ;; esac
done
pick=("${first[@]}" "${rest[@]}")

# Why a check can't run here, or "".
why_skip() {
	case "${NEED[$1]}" in
		own) [ $OWN = 0 ] && echo "needs the owner's test character (../samples isn't public)" ;;
		pdfs) [ $PDFS = 0 ] && echo "needs D&D Beyond PDFs in ../samples (not public)" ;;
		python) command -v python3 > /dev/null || echo "needs python3 (the pretend display)" ;;
		char) [ $HAVE = 0 ] && echo "needs a test character: CC_SAMPLE=<your character file> (tests/test_char.gd)" ;;
	esac
}

run() {
	local k=$1 D="$TMP/$1"
	mkdir -p "$D"
	local t0=$SECONDS
	eval "D=$D; ${CMD[$k]}" > "$TMP/$k.log" 2>&1
	local r=$?
	echo "$r $((SECONDS - t0))" > "$TMP/$k.result"
}

# The memory limit of the app this runs in (Plasma LLM's, shared with its other agents' runs), if there's one: past it
# the kernel kills checks (2026-12-30, "exit 137"). Another one starts while under 65% of it is in use.
CG=/sys/fs/cgroup$(sed -n 's/^0:://p' /proc/self/cgroup 2> /dev/null)
while [ "$CG" != /sys/fs/cgroup ] && [ -n "$CG" ] && ! grep -q '[0-9]' "$CG/memory.max" 2> /dev/null; do CG=${CG%/*}; done
[ -f "$CG/memory.max" ] || CG=
used() { [ -z "$CG" ] && echo 0 || echo $(( $(sed -n 's/^anon //p' "$CG/memory.stat") * 100 / $(cat "$CG/memory.max") )); }

start=$SECONDS
for k in "${pick[@]}"; do
	[ -n "$(why_skip "$k")" ] && continue
	while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n; done
	while [ "$(used)" -ge 65 ] && [ "$(jobs -rp | wc -l)" -gt 0 ]; do sleep 1; done
	run "$k" &
	[ "$(used)" -ge 45 ] && sleep 1  # (it takes a moment to fill its own)
done
wait

bad=0
skipped=0
for k in $(printf '%s\n' "${pick[@]}" | sort); do
	w=$(why_skip "$k")
	if [ -n "$w" ]; then
		skipped=$((skipped + 1))
		printf "skip  %-11s       %s\n" "$k" "$w"
		continue
	fi
	r="none: it never finished"  # (its shell was killed, or the disk is full: the one before it isn't its answer)
	secs="?"
	[ -s "$TMP/$k.result" ] && read -r r secs < "$TMP/$k.result"
	summary=$(grep -E "passed|[0-9]+ failed" "$TMP/$k.log" | tail -1)
	[ -z "$summary" ] && summary="$(grep -c '^PASS' "$TMP/$k.log") passed"
	# A script error ends the function it's in: the checks after it never run, and "0 failed" is no pass.
	# (bench_hook hands the app a broken script on purpose.)
	if [ "$r" = 0 ] && [ "$k" != bench_hook ] && grep -q "^SCRIPT ERROR" "$TMP/$k.log"; then
		r="0, but a script error"
	fi
	if [ "$r" = 0 ]; then
		printf "ok    %-11s %3ss  %s\n" "$k" "$secs" "$summary"
	else
		bad=$((bad + 1))
		printf "FAIL  %-11s %3ss  exit %s  %s\n" "$k" "$secs" "$r" "$summary"
		{ grep "FAIL" "$TMP/$k.log"; grep "ERROR" "$TMP/$k.log" | grep -v "FAIL"; } | head -20 | sed 's/^/      /'
	fi
done
ran=$(( ${#pick[@]} - skipped ))
echo "$(( ran - bad )) of $ran checks ok in $((SECONDS - start)) s ($JOBS at a time)$([ $skipped -gt 0 ] && echo ", $skipped skipped")"
rm -rf "$TMP"
[ "$ran" -gt 0 ] || { echo "Nothing ran: every check was skipped."; exit 2; }
[ "$bad" = 0 ]
