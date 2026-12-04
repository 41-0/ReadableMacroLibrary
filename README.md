# Readable Macro Library

Readable Macro Library is a WoW 1.12.1 addon for writing readable, indented Lua macros. It stores up to **600 macros** across the Common tab and nine class tabs, with 60 slots per tab. Accounts using the same WoW client folder can share the library through Imports.

> [!WARNING]
> **Nampower is required.** Install and enable Nampower in your WoW client before using Readable Macro Library.

## Installation

1. Extract the archive and place the `ReadableMacroLibrary` folder in `Interface/AddOns/`.
2. Start WoW and type `/rml` or left-click the book icon on the minimap. The icon starts just below the minimap. Drag it anywhere on screen to save a new position for this account. When MinimapButtonBag is enabled, it can collect the icon. Ctrl-right-click the collected icon to release it before dragging.

Cross-account sharing uses the `ImportFile` and `ExportFile` APIs provided by Nampower.

## Creating and editing macros

1. Select **Common** or a class tab at the bottom of the window.
2. Click **New Macro** or an empty slot, choose a name and an icon, then click **OK**.
3. Edit the Lua body directly. Valid changes are available immediately. While the body has a syntax error, the editor marks it as a draft and the last valid version remains active. Drafts are saved for the current account, and runtime errors appear in the library's status area.

The editor accepts plain Lua or a macro that starts with a slash command. Put each command on a separate line. Multiline `/script` and `/run` bodies retain their Lua indentation and execute as separate chunks. Registered addon slash commands (such as `/decursive` and `/db something`) call their registered handlers directly. Other commands (such as `/cast`, `/target`, or `/say`) use WoW's chat command handler with the legacy edit-box context. Use `/say` or another explicit chat command to send a message.

General slash commands can be followed by `/script` or `/run` on the next line, including Windows line endings and indented commands. Each step executes in order; legacy `this` and `arg1`–`arg9` values are restored after chat-command dispatch.

**Tab** inserts two spaces by default. Enable **4-space indent** to use four instead. **Enter** carries over the previous line's indentation, adds one level after `then`, and removes one level after `end`. Lua comments and whitespace inside strings follow the usual Lua rules. If the macro is longer than the editor's visible area, use the scrollbar on the right or the mouse wheel.

Use **Name / Icon** to edit a macro's name or icon. Search by texture name (for example, `inv sword`) or use English class and spell names from the starter index (for example, `druid`, `healing touch`, or `druid swipe`). The index covers selected Vanilla abilities from all nine classes. Hover over an icon to see its texture name. To change its category, click **Move**, then select the destination tab. Macro names are case-sensitive and must be unique across all tabs. If an older version stored more than 60 macros in a category, the extra entries are retained and the first 60 are shown alphabetically.

## Using macros on action bars

Drag a library icon onto an empty action bar slot. The addon works with the default bars and includes compatibility paths for **Bongos_ActionBar**, **pfUI**, **Bartender2**, **ElvUI 1.12.1** (including ElvUITurtle and ElvUIModernized), and **DiscordActionBars**. **ShaguTweaks** and **Turtle Dragonflight UI** reuse default action buttons. Run it with a left-click or the slot's existing key binding. Library macros use no standard macro slots. Supported bars draw the macro icon using their own button graphics. Hidden empty slots on visible Bongos and Bartender2 bars are revealed while you drag.

To remove an icon, drag it off the bar. If the bar is locked, hold **Shift** for the standard action bar or your configured **Quick Move** key for Bongos. Action bar placements are saved per character and follow renames made on that character.

For other action bar addons, the library can discover visible buttons that expose their effective action slot through an action attribute, an action-slot method, or a typed action. Buttons with no identifiable action slot need an adapter. An addon can register one with `ReadableMacroLibrary.RegisterActionButton(button, resolveSlot, canMove)`. The resolver receives the button and returns its current WoW action slot. The optional `canMove` function receives the button and returns whether its binding may be dragged.

The library and action bars both display macro names. Names on the action bar use the full width of the icon. Select a macro and adjust **Bar text size** to set its action bar label size from 6 to 16. Hover over an icon to see the full name if the label is shortened.

## Saving and sharing

Accounts using the same client folder share `Imports/ReadableMacroLibrary.txt`. Open the library outside combat or run `/reload` to pick up changes saved by another account or client instance. Opening the library during combat skips the refresh. Pending local edits and drafts are retained. Macros imported from version 0.1.0 use the default icon.

The addon writes the shared file after you pause typing or leave the editor field. The **Apply body edits in combat** checkbox is enabled by default. Turn it off to keep running the last valid macro body during combat and apply queued edits when combat ends. This setting is saved per account. Imports writes wait until combat ends in either mode. Changes deferred by combat or a write failure are saved for the current account and retried the next time the addon loads. Simultaneous writes from separate client instances are possible because the shared file has no cross-process lock.


## Execution diagnostics

Run a macro normally, then type `/rml trace` to print the loaded version and the last execution steps. START without DONE identifies an interrupted step; ERROR records a Lua failure, and GAME records a synchronous game error. Diagnostics remain in memory and print only on request. FINISHED confirms execution returned, not that a spell succeeded.


Version 0.4.38 fixes mixed-command execution on Lua 5.0 by consistently appending every execution step with `table.insert`; direct writes could leave the cached sequence length unchanged and skip later Lua steps.
