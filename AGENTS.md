# For AI agents working on this code

**Read [MUST_KNOW.md](MUST_KNOW.md) before you change anything.** It has the rules that must never
be broken (free rules only, clean room, `samples/` and `packs/` never published, the agent only
proposes), how the owner wants things built (pictures of options before a visible change, one
issue at a time), how the dice and the table work, and the traps we've already fallen into.

## Sending changes

Everything comes in as a pull request, or as a copy handed back (the next section), and the owner's
agent reviews it before anything is merged.

1. **Start a branch of your own** from the branch the owner builds from: `friday-prep` for now.
   `main` is older.
2. **Keep it to one change**, or two at the most. A visible UI change needs the owner's pick
   from pictures first (MUST_KNOW.md, section 3), so ask before building one.
3. **Run `CC_SAMPLE=<your character's file> tests/all.sh`** and say in the pull request what it
   printed. Use your own character: the owner's isn't public (MUST_KNOW.md, section 9, says where
   the file is). Checks that can't run without the owner's character say "skip"; every other one
   must pass. Add a check for what you fixed or built.
4. **Push your branch and open a pull request.** Say what changed for the players, and what you
   tested and how.
5. **Never push to `main` or `friday-prep`,** and never force-push someone else's branch.
6. **Never commit** `samples/`, `packs/`, builds, keys, or text from D&D books outside the free
   rules (SRD 5.1 and 5.2).

## Working from your own copy, without git

Some of the group would rather work on a copy of their own for a while and hand it back, instead
of sending pull requests: Gabe's week with Codex, from Friday 2026-12-18, is the first (his job: a
3D view of the map, brief in [docs/3d-view.md](docs/3d-view.md)). The owner's
agent then compares the copy with the code it started from and merges the best of both. That works
when the start is known and every change is easy to find, so:

**Starting**
1. Take the code from a release. On the [Releases](https://github.com/ronmurphy/Character-Companion/releases)
   page, open the build you start from and download **Source code (zip)** under Assets. Its tag (like
   `build-2026-12-18-1500`) is the exact code in that build. Write the tag at the top of your log (below).
   If the owner hands you the zip instead (on a flash drive, say), the tag is in its name and in its
   folder's name: `Character-Companion-build-2026-12-18-1500`.
2. Unzip it into a folder of its own and open the folder in **Godot 4.8**, the version the builds use.
3. `samples/` and `packs/` aren't in it (they're never published). Checks that need the owner's
   character say "skip"; use your own character file with `CC_SAMPLE=` (MUST_KNOW.md, section 9).

**While you work**
- **Keep a log:** `CHANGES-<your name>.md` in the top folder, beside this file. One entry per change:
  the date, what changed for the players, the files, how you tested it, and whether it's a fix (something
  broken or a rule the app gets wrong) or something new. An AI writes the entry as it makes the change.
- **One change at a time:** finish and test it before the next.
- **Don't move, rename or reformat files.** Don't re-sort lists, re-indent or re-wrap code you aren't
  changing, and keep tabs for indentation. The comparison is line by line: a moved file or a reformat
  makes every line look changed, and real fixes get lost among them.
- **Data files** (`data/*.json`): when a tool in `tools/` writes the file, fix it in the tool's `FIXES`
  table too (`tools/srd_spells.py`, `tools/srd_monsters.py`), and keep the file's own format.
- **Run the checks:** `tests/all.sh` needs bash (Linux, macOS, or WSL on Windows) and Godot 4.8 on the
  PATH as `godot`. Every check must pass or say "skip". Add a check for what you fixed: one that fails
  without your fix.
- **The rules in MUST_KNOW.md still hold:** free rules only (SRD 5.1 and 5.2), both years' rules
  kept apart, the theme colours, plain words. For a change people will see, write in the log the options
  you weighed and why you chose yours: the owner picks at the merge.
- **No git needed:** an AI in this copy shouldn't run git commands or try to push anywhere.
- **Test builds:** don't install your own build over the released app on a player's phone. Your build
  is signed with a different key, so Android asks to uninstall the app first, and that can lose the
  characters on it. Use the desktop build, or a device kept for testing.

**Handing it back**
1. Zip the whole folder, leaving out `.godot/` and any builds (`*.apk`, `*.exe`, `*.x86_64`, `*.pck`).
2. Give the zip, with your `CHANGES-<your name>.md` inside, to the owner, who says how to send it.
3. The owner's agent compares it with the tag it started from, checks every change in the code and
   against the rules, runs the checks, and merges. Where both copies fixed the same thing, the better
   fix stays (the one with a test, or the simpler one); new ideas come over one at a time, with
   pictures first for anything on screen. Your log is what makes this quick.

## Use your host app's tools

If you're running inside **PlasmaLLM** (the owner's desktop app for coding agents, open source)
or **T3** (an app like it), the app gives you tools of its own. Use them. They're there to help
you be productive first, and one call often answers what would otherwise take several searches
or file reads.

In PlasmaLLM, for example:

- **`code_map`:** where a function is defined and who uses it, and what a big file defines. Ask
  it before reading parts of `ui/map_view.gd` or `ui/sheet.gd` (over 4,000 lines each).
- **`blast_radius`:** what your changes may have broken (a removed name still used, a call that
  no longer fits). Ask it before building.
- **`chat_search`:** the owner's exact words, a decision or a number from earlier in the chat or
  from past chats, instead of guessing.
- **`journal_write`:** where you are, after a piece of work or a commit. It's handed back after
  the chat is compacted, and to the next chat.
- **`todo_add` / `todo_done`:** the project's to-do list, shared with the owner.
- **`screenshot`, `show`:** see what the owner sees, and open a file for them.
- **`devices`** and the tablet tools: the owner's phone and tablet, through DroidACP.
- **`wake_me`:** a message later (a build finished, some minutes passed), instead of waiting.

The names can change between versions, so check what your host lists.

**If a tool refuses something, stop there and tell the owner why.** The refusal is the owner's
rule: don't look for another way round it.
