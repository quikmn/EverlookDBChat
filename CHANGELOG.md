# EverlookDB Chat

## v0.6.0 (2027-01-01)

- Search shows what it found. Every match is marked in the chat itself: the word on a bright box (in bright blue on a line that wraps), a faint band behind each line with a match and a blue band behind the one you are on. The box says "2 of 6", and up and down buttons next to it step through the matches (Enter and Shift+Enter still do). Closing the search takes the marks away.
- Results window: as you search, only the lines with your words show in a large window in the middle of the screen, with time, channel, sender in class colour and the word on a bright box. "6 results for 'everlookdb'" at the top; Older and Newer go from result to result. It can be turned off (Search: Results window as you search); the button next to the search box opens it then.
- Channels in the results: one chip per channel (General, Trade, Yell, LookingForGroup, ...) with how many lines it has. A click hides that channel's lines, Show all brings them back.
- Click a result to see it in the chat: the 3 lines before and after it, dimmed. Show in chat scrolls the chat window to it and flashes the line; the chat's search box keeps the search and its button brings the results back.
- Chat lines: the copy button, /copychat, /echat copy and its key binding open the same large window on that chat window's lines (all the lines it holds, size 14, in their colours). Click a line and Ctrl+C copies it as plain text. Select all and Select shown put the lines (or only the ones listed) in a box, selected, for Ctrl+C: plain text, an item link is [Item Name]. The window moves, resizes and remembers both.
- Reading and searching thousands of lines runs a few milliseconds per frame, so the game never stops. Nothing runs while the search and the window are closed.
- Copy text format (BBCode, HTML) is gone: copying gives plain text.
- New settings, in the same style as the other EverlookDB addons: every feature is a card with a switch, on three pages (Look, Messages, Tools). Click a card for its settings. The old settings window is gone.
- The settings are right on Chat's page in the EverlookDB window (/edb), with how many features are on in each tab. /echat opens the same pages in Chat's own window.
- Search settings finds every option, also on pages you haven't opened. `/echat search <words>` does the same from chat.
- Shorter names and plain descriptions. Long explanations moved to the end of their page.
- Chat windows are ticked in one line, a short channel name is one row with its switch, and long lists (fonts, sounds) scroll. A font shows itself in the list, and a sound plays when you choose it.
- Undo takes back the last change.
- Profiles have their own page: switch, make a new one, copy, delete or reset.
- Nothing changes in how your chat is set up: all your settings are kept.
- Less to load when you log in: three old settings libraries are no longer part of the addon.

## v0.5.1 (2026-12-23)

- Edit Mode: a chat placed with Move the chat no longer passes the addon on to Edit Mode, which led to errors on the party and target frames while Edit Mode was open.
- Commands typed in chat: opening and closing the chat box no longer marks it as changed by an addon, which could get /target or the Cancel button of /logout blocked. Not for players with the gamepad interface on; there it stays as it was.
- Hovering a battle pet link no longer causes an error.
- Substitutions (off by default): %tl (level of your target), %rnd and %ail caused an error; they work now. The game hides health, and usually mana, from addons: those codes stay as you typed them and the rest of the line is still sent.
- Substitutions: %tg shows your target's guild also when you are in no guild yourself.
- Alias: an alias for a chat command (gg for "g gratz") sends through the game's current chat box function; the old one it called is gone from the game's chat code.
- A Battle.net friend's broadcast in chat no longer causes an error.

## v0.5.0 (2026-12-22)

- Search button: a magnifier at the top right of each chat window, seen while the mouse is over it. A click opens the chat search (the same as Ctrl+F).
- Scroll bar: a thin bar on the right of each chat window, without arrows. Drag it to move through the whole chat history at once, or click it to jump there. It can be turned off under Buttons.
- Jump to newest: while the chat is scrolled up, a blue button under the scroll bar takes it back to the newest message in one click.

## v0.4.6 (2026-12-13)
- Speech bubbles in dungeons: when someone yells, the bubble's text can be hidden from addons there. Chat now leaves that text alone instead of running into errors, and one odd bubble no longer stops the others from being styled.

## v0.4.5 (2026-12-08)
- The copy chat window no longer jumps when you drag it: it follows your mouse and stays where you put it.

## v0.4.4 (2026-12-08)
- Move the chat: Esc now cancels and puts the chat (and a free chat box) back exactly where they were. Lock, or a right-click on the chat, keeps the new place.
- Lock sits on a small "Move the chat" panel that looks the same as in the other EverlookDB addons; you can drag it out of the way.

## v0.4.3 (2026-12-08)
- Move the chat has a Cancel button: it leaves the chat (and a free chat box) exactly where they were. Lock, Esc and right-click still keep the new place.
- Esc in the chat search (Ctrl+F) takes you back to where the chat was scrolled before you searched.
- "Give the chat back to Edit Mode" asks before it forgets your placement.

## v0.4.2 (2026-12-08)
- Opening Chat's page in /edb no longer unlocks the chat or opens Copy chat by itself. Move the chat and Copy chat sit top right and only run when you click them.

## v0.4.1 (2026-12-08)
- The Chat page in the EverlookDB window (/edb) has a picture at the top: a tavern at night, friends talking by the window.

## v0.4.0 (2026-12-08)

- Has its own page in the EverlookDB window (/edb): how many modules are on, and Move the chat, Copy chat, the module switches and all chat settings in one click.

## v0.3.4 (2026-12-06)

- Fixed: an open window could sometimes stop movement and key bindings from working.

## v0.3.3 (2026-11-27)
- Your chat is kept between sessions again: after a logout or /reload the newest lines of your chat windows come back.
- No more error messages while you type in a box of one of the game's own windows with flat tabs on.

## v0.3.2 (2026-11-27)
- Small fixes to tooltips and the settings window: whichever window you click now comes to the front, and the settings list follows your search.

## v0.3.1 (2026-11-22)
- Clicking a character or the world while you're typing keeps the chat box and its keyboard, so you go on typing. With nothing typed it closes, and your keys work again. No more half-open box that ignores your typing.

## v0.3.0 (2026-11-22)
- Alt names on unit tooltips use the shared EverlookDB tooltip look, including its solid background (set in any EverlookDB addon's settings).

## v0.2.1 (2026-11-21)
- Importing a profile string works for your character again after the latest WoW Forever update.
- Importing alt names from LOKWhoIsWho or GuildGreet no longer errors or pulls in alts from other realms.

## v0.2.0 (2026-11-20)
- Chat history takes much less disk space: only the newest lines of your open chat windows are saved.
- Calm uses less CPU while you chat or scroll.
- Softer colours and cleaner edges in the settings window.

## v0.1.0 (2026-11-19)
- New: Chat placement. `/echat move` lets you drag and resize the chat, with a preview of where the chat box opens. Choose where the chat box sits.
- New: Calm. Fewer lines on screen while you aren't using the chat, paced channel chat, focus mode in combat (`/chat focus`), and whispers that are never missed.
- New: Idle fade. The chat fades out after a quiet minute and comes back when someone talks to you.
- New: Flat tabs, a clean chat box, no chat background, and hidden scroll bars.
- New: Tidy lines. Repeated system lines show once.
- New: Commands first. A line starting with `/` runs as a command in every chat mode, also while whispering a Battle.net friend.
- Search: Ctrl+F searches the chat, Enter and Shift+Enter jump between matches.
- Chat history keeps 3000 lines per window, and the line between sessions is one quiet grey line.
- Commands follow one pattern across all EverlookDB addons: `/echat help` lists them.
- `/echat ai` copies a description of every setting for an AI assistant, and `/echat apply` runs what it gives back.
- Alt names on tooltips share the EverlookDB tooltip layout.

## v0.1.0 (2026-11-16)

- First version, based on Prat-3.0 (see Credits and licence in the README).
- Settings: `/edbchat`. Can be installed next to Prat-3.0; it tells you in chat when both are turned on.
- Settings from Prat-3.0 are not copied over.
- Only loads on WoW Forever.
