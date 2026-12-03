# Terceira Idade Ativa — Guild Hub (Phase 2)

In-game guild hub for **Terceira Idade Ativa** on **World of Warcraft: Forever** (US). Folder and addon name: `TerceiraIdadeAtiva`. Slash command: `/tia`.

**Phase 1** (foundation: TOC, core, SavedVariables, `/tia`, diagnostics, basic window) was tested in the game and works.

**Phase 2 status:** full main interface — header, seven navigable tabs, a dark and gold theme, reusable components, and a placeholder page for every module with honest empty states. Officer-only areas are shown to officers and locked for members. There is still **no guild data storage, roster directory, sync or recruitment sending**; see [section 11](#11-phase-2-main-interface).

**Phase 2 is not tested in the game** (the code passed offline checks only). Please run the [Phase 2 checklist](#113-phase-2-in-game-test-checklist) and report back before Phase 3 starts.

**Source and releases:** <https://github.com/PineapplePizzaK3/TIA-Addon>. CurseForge packages the addon automatically from this repository: commits to `main` become alpha files, and a version tag (the first release is `v0.1.0`) becomes a release file for WoW Forever (game version 1.60.1). Guild members install and update it through the CurseForge app. Release notes are in `CHANGELOG.md` in the repository.

---

## 1. Compatibility report (short version)

- **WoW Forever is Blizzard's own client, not an emulated private server.** It runs on the **modern (retail/Midnight) engine** with Classic-style content: patch **1.60.1**, `## Interface: 16001`, **Lua 5.1**, game type `camelot`/`forever`. Addons have to be written as modern retail addons. Classic Era and 1.12/3.3.5 private-server addon code will not work.
- **All the guild, permission, addon-messaging, SavedVariables and UI APIs this addon needs exist on Forever.** Each one is listed with its evidence in section 3.
- **Automatic (timer-driven) recruitment messages to public channels are blocked by the client.** `SendChatMessage` to `CHANNEL` needs a hardware event (a real click or key press), indoors and outdoors. Recruitment will therefore be **manual-send**: the officer clicks to post the prepared next message. See section 6.
- **Addon-to-addon communication over GUILD is available**, with these limits: messages are blocked during boss encounters and PvP matches, trial accounts cannot send, messages are throttled, and nothing is authenticated. `/tia ping` checks it in your game.
- The suggested reference addon **ericosg/TheGuild could not be inspected**: GitHub returns 404, so it is private or deleted. I used ericosg/wow-forever-addons and Atraeau/WoW-Addons instead (section 2).

## 2. Verified client and interface assumptions

| Item | Value | Evidence |
|---|---|---|
| Product | World of Warcraft: Forever (launcher `wowf`, folder `_forever_`) | ericosg/wow-forever-addons `CLAUDE.md` (verified 2026-11-25); Atraeau `wow-dev.config.json` |
| Build | 1.60.1.71091 (Nov 2026) | `GetBuildInfo()` observed in game by ericosg: `"1.60.1","71091","Nov 20 2026",16001` |
| TOC interface | **`## Interface: 16001`** | In-game `GetBuildInfo()` (above); every TOC in both reference repos; Atraeau's in-game API export `meta.interface = 16001`; CurseForge Forever addons list game version 1.60.1 |
| Engine / API base | Retail 12.1.5 API ("Mainline" family) plus Forever additions | Blizzard statement mirrored on warcraft.wiki.gg, "Patch 1.60.1/API changes/notes" |
| Lua | 5.1 (no `goto`, use `bit`, not `bit32`) | ericosg KB `01-forever-essentials.md`; addon smoke-tested under Lua 5.1 |
| TOC format | A single `TerceiraIdadeAtiva.toc` is enough (no `_Forever` suffix needed). Paths are case-sensitive. UTF-8 without BOM | warcraft.wiki.gg "TOC format"; ericosg blueprint |
| Detect Forever in Lua | `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` (18) | Observed in game (ericosg) |
| Names | Characters have **surnames instead of realms**; `GetRealmName()` returns `""`. Player data must be keyed by GUID, never `Name-Realm` | Observed in game (ericosg); BigWigs/ElvUI fixes |
| Secret values | Midnight "secret values" are active; health, auras and cooldowns are unreadable to addon logic in combat. Not relevant to guild data so far | Blizzard statement; observed in game |
| Removed legacy globals | `SendAddonMessage`, `GetAddOnMetadata`, `IsAddOnLoaded`, `EasyMenu`, `InterfaceOptions_AddCategory`, … are gone. `SendChatMessage` only survives as a deprecation shim | Ketho `GlobalAPI.lua` (forever branch), Blizzard_Deprecated source |

Evidence key for section 3:

- **D**: Blizzard's generated API documentation, `Gethe/wow-ui-source` branch `forever`, build 71091.
- **G**: global API dump, `Ketho/BlizzardInterfaceResources` branch `forever` (`GlobalAPI.lua` / `FrameXML.lua`).
- **R**: runtime `_G` export from the live Forever client (Atraeau `docs/api.json`, build 70790).
- **U**: called by Blizzard's own Forever UI code.
- **W**: warcraft.wiki.gg.
- **O**: observed in game by ericosg's ForeverDevKit.
- **A**: used by a third-party Forever addon. This is a lead, not proof.

## 3. APIs available for core functionality

| Purpose | API (exact name) | Evidence | How it is or will be used | Uncertainty |
|---|---|---|---|---|
| Init / events | `CreateFrame("Frame")`, `frame:RegisterEvent`, `ADDON_LOADED`, `PLAYER_LOGIN`, `PLAYER_LOGOUT` | G, U, O | One event frame with table dispatch (`Core.lua`) | None |
| Metadata | `C_AddOns.GetAddOnMetadata(addon, "Version")` | G, D | Version string | None |
| Client info | `GetBuildInfo()` | G, O | Interface check at login, `/tia diag` | None |
| SavedVariables | TOC `## SavedVariables: TerceiraIdadeAtivaDB` | W, O (other addons save fine) | Account-wide DB with schema version, defaults, migrations | None. The file is only written on `/reload`, logout or exit |
| Slash command | `SLASH_X1` + `SlashCmdList.X` | U, O | `/tia`, `/terceira` | None |
| Timers | `C_Timer.After`, `C_Timer.NewTicker`, `GetTime`, `time`, `GetServerTime` | D, G | Cooldowns, ping timeout; later sync and recruitment scheduling | None |
| Guild membership | `IsInGuild()`, `GetGuildInfo("player")` → guildName, rankName, rankIndex | G, R; A (KingsGambit) | Header, guards | Exact extra return values on Forever not checked |
| Roster | `C_GuildInfo.GuildRoster()` (request), `GUILD_ROSTER_UPDATE`, `PLAYER_GUILD_UPDATE`, `GetNumGuildMembers()` → total, online, onlineAndMobile | D, G, R, U | Header member counts now; Members tab in Phase 3 | Name format in roster (with surname) to confirm in game |
| Roster rows | `GetGuildRosterInfo(i)` → name, rankName, rankIndex, level, classDisplayName, zone, publicNote, officerNote, isOnline, status, classFile, …, guid | G, R; A (KingsGambit reads indexes 1, 3, 9, 11) | Phase 3 member directory | Return order taken from retail; confirm in game |
| Rank info | `GuildControlGetNumRanks()`, `GuildControlGetRankName(i)`, `C_GuildInfo.GetGuildRankOrder(guid)` | G, R, D, U | Display only; **rank names are never hard-coded** | — |
| Permissions | `C_GuildInfo.IsGuildOfficer()`, `IsGuildLeader()`, `C_GuildInfo.CanEditOfficerNote()`, `C_GuildInfo.CanViewOfficerNote()`, `CanEditMOTD()`, `CanGuildInvite()`, `CanGuildPromote()`, `CanGuildRemove()`, `C_GuildInfo.CanSpeakInGuildChat()` | D, G, R | Planned officer check: leader OR `IsGuildOfficer()` OR `CanEditOfficerNote()`. These control **UI access only**; incoming sync data gets its own checks | What `IsGuildOfficer()` means exactly on Forever (`/tia diag` prints it) |
| Rank flags | `C_GuildInfo.GuildControlGetRankFlags(rankOrder)` → table of booleans; index meanings come from `GUILDCONTROL_OPTION1..21` (7 Invite, 9 Set MOTD, 11 View Officer Note, 12 Edit Officer Note, 21 Recruitment) | D, G, U | Optional finer permissions | Whether non-officers can read other ranks' flags |
| Addon messages | `C_ChatInfo.RegisterAddonMessagePrefix(prefix)` → `Enum.RegisterAddonMessagePrefixResult`; `C_ChatInfo.SendAddonMessage(prefix, msg, "GUILD")` → `Enum.SendAddonMessageResult` (0 = Success, 3 = Throttle, 10 = NotInGuild, 11 = AddOnMessageLockdown, …); event `CHAT_MSG_ADDON(prefix, text, channel, sender, …)` | D, G, R; A (KingsGambit; CurseForge "Forever Guild UI" and "Guild Manager" describe guild sync) | Prefix `TIAGH` is registered at login. `/tia ping` tests a round trip. Full sync comes in Phase 4 | Throttle limits and `sender` format (surname) need checking in game |
| Comms state | `C_ChatInfo.InChatMessagingLockdown()`, `C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()`, `C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Chat)` | D, G, O (lockdown stayed false in open world) | Shown in `/tia diag`; sync will pause when restricted | Behaviour in dungeons and raids not observed |
| Chat send | `C_ChatInfo.SendChatMessage(msg, chatType, languageID, target)` | D (`HasRestrictions`), W | Phase 6, manual send only (section 6) | See the recruitment blocker |
| Channel discovery | `GetChannelList()` → id, name, disabled triples; `GetChannelName(idOrName)`; `C_ChatInfo.GetChannelInfoFromIdentifier`; `EnumerateServerChannels()`; events `CHANNEL_UI_UPDATE`, `CHAT_MSG_CHANNEL_NOTICE` | G, R, D | `/tia diag` lists joined channels; Phase 6 channel picker | Forever channel names (General/Trade/LocalDefense/LFG?) to confirm |
| Channel joining | `JoinChannelByName`, `JoinPermanentChannel`, `JoinTemporaryChannel`, `LeaveChannelByName` | G, R; W forum repro uses `JoinTemporaryChannel` on Forever | Not used yet | Whether they need a hardware event on Forever is unknown |
| Main window | `CreateFrame(..., "BackdropTemplate")`, `SetBackdrop`, `SetMovable`, `RegisterForDrag`, `StartMoving`, `SetClampedToScreen`, `SetToplevel`, `UIPanelCloseButton` template, fonts `GameFontNormal/Highlight/NormalLarge/HighlightSmall` | U (Blizzard_SharedXML, FontStyles.xml), G (WidgetAPI, Templates) | `UI/MainWindow.lua`, `UI/Theme.lua` | None |
| Escape to close | `UISpecialFrames` (table of frame names), used by `CloseSpecialWindows()` | U (`Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`); A (KingsGambit) | Window name added at creation | Low |
| Class colours | `RAID_CLASS_COLORS[classFile].colorStr`, `UnitClass("player")` | U (`Blizzard_SharedXML/ClassColors.lua`), G | Header and later roster | None |
| Player name | `UnitNameUnmodified("player")` → name, surname; `NameUtil.GetUnmodifiedUnitFullName("player")`; `UnitGUID("player")` | G, U, O | Header; GUID keys later | None |
| Minimap entry | TOC `## AddonCompartmentFunc` | W (directive confirmed for Forever), U (`Blizzard_Minimap/Camelot/AddonCompartment.lua`) | Click the addon in the minimap addon list to toggle the window | Low |
| Serialisation (later) | `C_EncodingUtil` (CBOR, JSON, Base64, Deflate) | G, D | Phase 4 payloads instead of bundling libraries | Not yet tried |

## 4. Uncertain or unverified APIs and behaviour

These must not be load-bearing until confirmed in game:

1. **Hardware-event sends from an addon button** (`C_ChatInfo.SendChatMessage(..., "CHANNEL", nil, id)` inside an `OnClick`). This is how retail addons do manual posting, but it has not been confirmed on Forever. Phase 6 needs to test it.
2. **Addon-message throttle numbers** on Forever. The client returns `AddonMessageThrottle`/`ChannelThrottle`, but the bucket sizes are not documented.
3. **`sender` string format** in `CHAT_MSG_ADDON` and `CHAT_MSG_*` since the Nov 21–22 realm-name removal: `"Firstname Surname"` or something else? `/tia ping` prints it.
4. **`GetGuildRosterInfo` return order and name format** on Forever.
5. **`C_GuildInfo.IsGuildOfficer()` semantics**: which rank permission it reflects.
6. **Custom/temporary channels for addon messages.** A Blizzard forum bug report (Nov 6, 2026) said they were blocked, and an edit says it is fixed. GUILD is the planned transport, so this matters only as a fallback.
7. **Channel join APIs** and whether they are protected.
8. **Rank-flag visibility** for non-officers.
9. **Interface-version tolerance**: when Blizzard bumps the interface, the addon will show as "out of date" until the TOC is updated (enable "Load out of date AddOns" in the meantime).

## 5. Proposed final folder structure

```
TerceiraIdadeAtiva/
  TerceiraIdadeAtiva.toc
  Config.lua                 constants, tab list, limits
  Core.lua                   namespace, chat output, debug, error reporting, event dispatch
  GuildInfo.lua              read-only guild snapshot from the game API (Phase 2)
  Permissions.lua            officer / member / unknown state for UI access (Phase 2)
  Commands.lua               /tia
  Diagnostics.lua            /tia diag, /tia ping (kept as a support tool)
  Database/
    Defaults.lua  Storage.lua  Migrations.lua  Validation.lua (Phase 3)
  Communication/             (Phase 4)
    Protocol.lua  Messages.lua  Sync.lua  Permissions.lua
  Modules/                   (Phases 2–7)
    Dashboard.lua  Members.lua  Professions.lua  Events.lua
    Announcements.lua  Recruitment.lua  Administration.lua
  UI/
    Theme.lua  Components.lua  Navigation.lua  Header.lua  MainWindow.lua   (all Phase 2)
  README.md
```

These differ from the suggested structure in two ways:

- `Commands.lua` and `Diagnostics.lua` are separate files, so `Core.lua` stays small.
- `Validation.lua` is added for Phase 3 schema checks.

No external libraries: the client already ships timers, menus, serialisation and settings.

## 6. Technical blockers

### 6.1 Automatic recruitment chat: blocked by the client (confirmed from documentation)

- In Blizzard's Forever API docs, `C_ChatInfo.SendChatMessage` is flagged `HasRestrictions = true` and `RestrictedForMacroChatMessages = true`. warcraft.wiki.gg (game types include forever 1.60.1) says the **`CHANNEL` chat type needs a hardware event, both outdoors and indoors**. `SAY`/`YELL`, and on Forever also `EMOTE`, need one outdoors.
- A timer callback (`C_Timer`) is not a hardware event, so **timer-driven posts to Trade/General cannot work**. Trying would trigger Blizzard's "action blocked" error. The addon will **not** try to bypass this.
- **Plan (Phase 6):** keep the rotation, interval, anti-spam and "only one officer sends" logic. When a message is due, show "Next message ready" and the officer clicks **Send** (a real click), or copies the text. The UI will say that automatic sending is unavailable on this client. `recruitment.config.autoSendAllowed` is `false` and stays that way unless a future client verifiably allows it.
- **Server rules:** Forever has **no Recruitment channel**. Posting guild ads in LFG is reportedly treated as abuse, while Trade/General are accepted (Blizzard forum thread "Guild Recruitment Messages", Oct–Nov 2026). Blizzard's general anti-spam rules apply, which is another reason to keep conservative intervals.

### 6.2 Addon communication: available, with limits

- **Transport:** `C_ChatInfo.SendAddonMessage(prefix, msg, "GUILD")`. It exists in all dumps, and third-party Forever guild addons advertise guild sync. **Not yet confirmed by us in game; `/tia ping` checks it.**
- **Limits:**
  - Messages are at most 255 bytes, so larger data must be split into chunks.
  - There is per-prefix throttling, with undocumented numbers.
  - Sending is blocked during instance encounters and PvP matches (`AddOnMessageLockdown`, `InChatMessagingLockdown()`).
  - **Trial accounts cannot send.**
  - Arguments must not be secret values (not an issue for guild data).
- **Trust:** messages are neither authenticated nor encrypted, and anyone running a modified addon can claim to be an officer. Phase 4 will validate every message and check the sender's rank on the receiving side against the local roster. It must never trust a claim inside the payload.
- **Offline members** receive nothing. Each install keeps its own copy and catches up only when someone online syncs with it. The window footer already says so.

### 6.3 Other

- Nothing has run in the real client (no game access here). Every API above is verified from source dumps, documentation, and runtime exports or observations made by other developers. In-game confirmation is the purpose of the checklist below.

## 7. Installation (Windows)

**Easiest:** install **Terceira Idade Ativa - Guild Hub** with the CurseForge app (game World of Warcraft, Forever install) and let the app keep it updated.

**Manual install** (a zip downloaded from the CurseForge project's Files page):

1. Close World of Warcraft completely. A new addon folder is only picked up after a **full client restart**.
2. Extract the zip (for example the `v0.1.0` file). It contains one folder named `TerceiraIdadeAtiva`.
3. Copy that folder into the Forever AddOns folder (the default install path is shown):
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
   If `Interface\AddOns` does not exist yet, create both folders.
4. Check the path. It must be exactly
   `...\_forever_\Interface\AddOns\TerceiraIdadeAtiva\TerceiraIdadeAtiva.toc`.
   The folder name must match the `.toc` file name. A common mistake is a doubled folder (`...\AddOns\TerceiraIdadeAtiva\TerceiraIdadeAtiva\...`) or a renamed folder such as `TerceiraIdadeAtiva-phase1`.
5. Start the game. On character select, click **AddOns** and make sure **Terceira Idade Ativa - Guild Hub** is ticked. If it shows as out of date, tick "Load out of date AddOns" and tell us.

Saved data is written to `C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\TerceiraIdadeAtiva.lua` when you `/reload`, log out or exit.

## 8. Commands

| Command | Effect |
|---|---|
| `/tia` | Open or close the window |
| `/tia show`, `/tia hide` | Open or close |
| `/tia debug [on\|off]` | Toggle debug messages (saved) |
| `/tia diag` | Print client and API diagnostics (also saved for the next `/reload`) |
| `/tia ping` | Send one test addon message to GUILD and wait for the echo (10 s cooldown) |
| `/tia resetpos` | Move the window back to the centre |
| `/tia version` | Addon version, data schema, client interface |
| `/tia help` | List commands |

## 9. Phase 1 test checklist (done, passed)

Before you start, type `/console scriptErrors 1` so that Lua errors are shown on screen. Note any error text exactly.

1. [ ] The addon appears in the character-select AddOns list as **Terceira Idade Ativa - Guild Hub**, not marked "out of date".
2. [ ] Logging in shows **no** Lua error popup and no chat spam from TIA.
3. [ ] `/tia` opens the window: dark panel with a gold border, a "TIA" logo square, the title, your guild name and rank with member/online counts, your character name in class colour, and level and class.
4. [ ] The seven tab buttons highlight on hover, show a tooltip, and switch the placeholder text when clicked.
5. [ ] Drag the window to a new place, then `/reload`, then `/tia`: it reopens in the same place.
6. [ ] **Escape** closes the window. The **X** button closes it. `/tia` opens and closes it.
7. [ ] `/tia resetpos` centres the window.
8. [ ] `/tia debug` prints "Debug messages on". After `/reload`, debug lines appear in chat. `/tia debug off` stops them.
9. [ ] `/tia diag` prints about 20 lines. **Please copy all of them into your reply.** The `IsGuildOfficer`, `CanEditOfficerNote`, `Channels` and restriction lines are especially important.
10. [ ] `/tia ping` (while in the guild) prints "Ping sent… (result: Success)" and then "Echo received via GUILD (sender shown as "…")". Please send the exact text, or "No echo…" if that is what you see.
11. [ ] Open the addon list in the minimap addon-compartment button: clicking "Terceira Idade Ativa - Guild Hub" toggles the window.
12. [ ] Optional: open the window during combat and close it again. There should be no error and no "action blocked" message.
13. [ ] Optional: on a character without a guild, `/tia` shows "Not in a guild…" without errors.
14. [ ] After `/reload` or logout, the file `WTF\Account\<ACCOUNT>\SavedVariables\TerceiraIdadeAtiva.lua` exists. Please attach it if anything looked wrong.

## 10. What was verified offline

- `luac5.1 -p` on every Lua file: syntax OK under Lua 5.1.
- `luacheck` (Lua 5.1 standard) against the **list of every global that exists on the Forever client**, generated from the `forever` branches of Blizzard's UI source and Ketho's API dumps (ericosg's `gen-globals.py`): 0 warnings, 0 errors. Any API that does not exist on Forever would have been flagged.
- ericosg's offline smoke harness (Lua 5.1, fake client exposing only Forever globals): every file loads, the event flow (ADDON_LOADED → PLAYER_LOGIN → logout) runs, and 25 scenario checks pass. The checks cover:
  - every `/tia` command and the window being created and registered for Escape;
  - diagnostics output and saving;
  - ping send, cooldown and echo, plus malformed or foreign messages being ignored;
  - SavedVariables recovery: a non-table DB is reset, wrong-typed values are repaired, deleted templates are not re-seeded, and a newer schema is left untouched.
- The harness also flags the global `TerceiraIdadeAtiva_OnCompartmentClick`. That global is intentional: the TOC's `AddonCompartmentFunc` directive needs it, and the harness simply does not know about that directive.
- **Not verified:** visual layout, real API return values, taint, and anything else that needs the real client.

---

## 11. Phase 2: main interface

### 11.1 What changed

- **Header:** guild logo placeholder ("TIA" square), title, `<Guild name>` with member and online counts, current character in class colour with your guild rank, level and class. On the right: a **sync status placeholder** ("Sync: not available yet") and an **access badge** (Officer view / Member view / Permissions unverified / Not in a guild).
- **Seven tabs** in one consistent bar: Overview, Members, Professions, Events, Announcements, Recruitment, Administration. Tabs are built the first time you open them. Recruitment and Administration are officer-only; members still see the tab (dimmed, with a tooltip) and a "Officers only" message inside.
- **Theme and components:** dark panels, restrained gold accents, class colours. `UI/Components.lua` provides buttons (with a disabled state that explains why in its tooltip), tab buttons, panels, module headings, stat cards, status indicators, table/list rows, empty/loading/error/locked states, a shared tooltip helper, and an officer gate (officer view vs. locked view).
- **Error isolation:** if a tab fails to build or refresh, that tab shows an error state and one chat line; the other tabs and the window keep working.
- **Placeholders (all honest, no fake data):**
  - **Overview:** guild name, member count, online count and your rank, all read from the game (`GetGuildInfo`, `GetNumGuildMembers`, as in Phase 1). "Latest announcements" and "Upcoming events" show empty states. Quick-link buttons switch tabs.
  - **Members:** empty roster table with the planned columns, disabled filter buttons, data-source note.
  - **Professions:** the nine professions listed with "No records yet".
  - **Events / Announcements:** empty states. Officers see a disabled Create / New button; members see a read-only note.
  - **Recruitment:** officers see the disabled session and configuration layout and an explanation that automatic sending is expected to be blocked (from documentation, section 6.1). Members see a locked message. **Nothing is sent.**
  - **Administration:** officers see their access source, a sync placeholder with a disabled "Sync now", a list of planned modules, and two working tools (**Run diagnostics** = `/tia diag`, **Test guild messages** = `/tia ping`). Members see a locked message.
- **Slash commands unchanged:** `/tia`, `show`, `hide`, `debug`, `diag`, `ping`, `resetpos`, `version`, `help`.
- **Not changed:** SavedVariables layout and schema (still version 1). The window position is the only UI state saved; the selected tab is not.

### 11.2 Files

| File | Status | Purpose |
|---|---|---|
| `TerceiraIdadeAtiva.toc` | changed | New file list |
| `Config.lua` | changed | Tab descriptions and `officerOnly` flags, profession list |
| `GuildInfo.lua` | new | Read-only guild snapshot (name, rank, member and online counts) |
| `Permissions.lua` | new | Officer / member / unknown / no-guild state from the game's permission APIs |
| `UI/Theme.lua` | changed | Colours, status colours, backdrops, class-colour helpers |
| `UI/Components.lua` | new | Reusable widgets |
| `UI/Navigation.lua` | new | Tab bar, lazy pages, per-tab error isolation, module registry |
| `UI/Header.lua` | new | Window header |
| `UI/MainWindow.lua` | changed | Window frame, position, refresh on guild events |
| `Modules/Dashboard.lua` | new | Overview tab |
| `Modules/Members.lua`, `Professions.lua`, `Events.lua`, `Announcements.lua`, `Recruitment.lua`, `Administration.lua` | new | Placeholder tabs |
| `.luacheckrc`, `.pkgmeta`, `CHANGELOG.md`, `README.md` | new / changed | Lint config (excluded from the package), docs |

### 11.3 Phase 2 in-game test checklist

Before you start, type `/console scriptErrors 1`. Note any error text exactly. If you can, test once as an officer or guild master and once as a normal member (or ask a member to test).

1. [ ] Login: no Lua error, no TIA chat spam. `/tia version` still works.
2. [ ] `/tia` opens the window. Header shows the logo square, title, `<Terceira Idade Ativa>` with member and online counts, your name in **class colour** followed by your **rank**, and level and class.
3. [ ] Header top right shows "Sync: not available yet" (grey) and an access badge: **Officer view** (green) if you are an officer, otherwise **Member view**. Hover both for tooltips.
4. [ ] The seven tabs are visible in a row and none is cut off. Hover shows a tooltip; the selected tab is highlighted in gold. Click through all seven: no errors, each shows its own page.
5. [ ] **Overview:** four cards show the guild name, members, online now and your rank. They show "Loading..." briefly, then numbers. Announcements and events panels show empty states. Each quick-link button opens the right tab.
6. [ ] **Members:** empty table with Name / Class / Level / Rank / Status headings, an empty-state message, and four greyed-out filter buttons. Hover one: the tooltip says it arrives in Phase 3.
7. [ ] **Professions:** nine professions listed with "No records yet". Hover a row for a tooltip.
8. [ ] **Events** and **Announcements:** empty states. Officer: a greyed "Create event" / "New announcement" button (tooltip explains Phase 5). Member: no button, a read-only note instead.
9. [ ] **Recruitment** and **Administration** as an **officer**: full placeholder layout, buttons greyed out (except in Administration: **Run diagnostics** prints the `/tia diag` lines, **Test guild messages** sends one ping and prints the echo). No chat message is ever sent to a public channel.
10. [ ] **Recruitment** and **Administration** as a **member**: the tab text is dimmed, the page says "Officers only" and shows no controls.
11. [ ] Administration (officer): "Your access" shows which check passed (for example `C_GuildInfo.IsGuildOfficer`). **Please report this line and whether it matches your real guild permissions.**
12. [ ] Text fits: nothing overlaps, runs off a panel, or is clipped in any tab. Please screenshot anything that looks wrong.
13. [ ] Drag the window, `/reload`, `/tia`: position is kept. Escape and the X close it. `/tia resetpos` centres it.
14. [ ] `/tia diag` and `/tia ping` still print the same lines as in Phase 1.
15. [ ] Optional: leave the window open while guild members log in or out: counts update without errors or flicker.
16. [ ] Optional: a character without a guild: the header says "Not in a guild", Overview shows dashes, Recruitment and Administration show "Not in a guild".
17. [ ] Optional: open and close the window in combat: no error and no "action blocked".

### 11.4 Phase 2 compatibility notes

Everything in Phase 2 uses APIs from the section 3 table (`CreateFrame` with `BackdropTemplate`, fonts, `GameTooltip:SetOwner/SetText/Show`, `IsInGuild`, `GetGuildInfo`, `GetNumGuildMembers`, `C_GuildInfo.GuildRoster`, `C_GuildInfo.IsGuildOfficer`, `IsGuildLeader`, `C_GuildInfo.CanEditOfficerNote`, `C_Timer.After`, `UnitClass`, `RAID_CLASS_COLORS`), which Phase 1 already exercised in game, with these additions:

| New in Phase 2 | Status |
|---|---|
| `GameTooltip:AddLine(text, r, g, b, wrap)` | Standard tooltip method of the modern engine; **unverified on Forever** (tooltips with only a title use the Phase 1 call). If it errors, the tooltip code is isolated in `Components.ShowTooltip`. |
| Regions anchored to a `Texture` (`SetPoint(..., texture, ...)`), `FontString:SetWidth`, `Texture:SetSize`, `Frame:Show/Hide` | Standard widget methods; **unverified on Forever**, same as other frame calls. |
| Permission result handling | The officer test (`IsGuildLeader` or `IsGuildOfficer` or `CanEditOfficerNote`) is the Phase 1 plan. Which rank permission `IsGuildOfficer()` reflects on Forever is **still unverified** (checklist item 11 collects it). If no check returns a boolean, the UI falls back to the member view and says so. |
| Layout | Sizes are fixed for a 900x600 window. Text fit under the real fonts is **unverified** until you test (item 12). The window is not resizable and tables have no scrolling yet. |

Permissions here control **what this client shows**. They are not authorization: incoming messages (Phase 4) will be validated on their own and a sender's officer claim will never be trusted.

### 11.5 Offline checks run for Phase 2

- `luac5.1 -p` on every Lua file: syntax OK under Lua 5.1.
- `luacheck` with `.luacheckrc` (Lua 5.1 standard plus a read-only list of the game globals listed above): 0 warnings, 0 errors. Any other global would be reported.
- A throw-away smoke harness (Lua 5.1, fake client whose widgets only accept the methods Phase 2 uses and error on any other): loads the TOC file list in order, runs login, opens the window, visits all seven tabs, fires guild roster events, and runs every `/tia` command, in four scenarios (officer, member, unknown permissions, no guild). No errors. Officer-only pages showed the officer view only for officers and the locked view otherwise.
- **Not verified:** everything that needs the real client: actual layout and text fit, real API return values, tooltips, and class colours.
