# For AI agents working on this code

**Read [MUST_KNOW.md](MUST_KNOW.md) before you change anything.** It has the rules that must never
be broken (free rules only, clean room, `samples/` and `packs/` never published, the agent only
proposes), how the owner wants things built (pictures of options before a visible change, one
issue at a time), how the dice and the table work, and the traps we've already fallen into.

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
