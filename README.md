# Terceira Idade Ativa — Guild Hub

In-game guild hub for **Terceira Idade Ativa** on **World of Warcraft: Forever** (US). Folder and addon name: `TerceiraIdadeAtiva`. Slash command: `/tia`.

**Phase 1** (foundation: TOC, core, SavedVariables, `/tia`, diagnostics, basic window) was tested in the game and works.

**Phase 2** (main interface) is done and covered by its own checklist (section 11). **Phases 3 to 7 are now implemented** in one go (section 12): stored guild data with validation, a member directory, professions, events with sign-ups, announcements, guild-wide sync over addon messages, a recruitment helper and the finished Administration tab.

**Nothing from Phases 2 to 7 has been tested in the game.** The code passed offline checks only (syntax, luacheck and a Lua 5.1 test suite with a fake client, see section 12.8). Please run the [Phase 3-7 checklist](#127-in-game-test-checklist-phases-3-7) and report back. Items the game must still confirm are listed in [section 12.6](#126-unverified-apis-and-assumptions-phases-3-7).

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
| Minimap entry | TOC `## AddonCompartmentFunc`, `AddonCompartmentFuncOnEnter`, `AddonCompartmentFuncOnLeave`, `IconTexture` | W (directive confirmed for Forever), U (`Blizzard_Minimap/Camelot/AddonCompartment.lua`) | Click the addon in the minimap addon list to toggle the window; hover shows a tooltip. Also a native minimap button (section 15) | Low |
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
TIA-Addon/                       repository root
  README.md  CHANGELOG.md  LICENSE
  .pkgmeta  .luacheckrc  .gitignore
  .github/workflows/release.yml
  tests/                         offline test suite (not packaged)
  TerceiraIdadeAtiva/            the addon folder: everything the game loads
    TerceiraIdadeAtiva.toc
    Config.lua  Util.lua  Core.lua  Commands.lua  Diagnostics.lua
    GuildInfo.lua  Roster.lua  Permissions.lua
    Data/
      Activities.lua             local Classic Era dungeon and raid list for the LFG tab
    Database/
      Defaults.lua  Storage.lua  Migrations.lua  Validation.lua  Collections.lua
    Communication/
      Protocol.lua  Sync.lua
    Services/                    data logic without any UI
      Announcements.lua  Events.lua  Professions.lua  Members.lua  GuildSettings.lua  Recruitment.lua
      TargetAlert.lua  MinimapIcon.lua  LFG.lua
    UI/
      Theme.lua  Components.lua  Forms.lua  Dropdown.lua  Navigation.lua  Header.lua  MainWindow.lua  RecruitPrompt.lua
      TargetAlertFrame.lua  MinimapButton.lua
    Modules/                     one tab each
      Dashboard.lua  Members.lua  Professions.lua  Events.lua  LFG.lua
      Announcements.lua  Recruitment.lua  Administration.lua  Settings.lua
```

All addon files now sit in the single `TerceiraIdadeAtiva/` folder. The TOC file lists paths relative to that folder, and the release workflow reads the TOC from there.

These differ from the suggested structure in two ways:

- `Commands.lua` and `Diagnostics.lua` are separate files, so `Core.lua` stays small.
- `Validation.lua` and `Collections.lua` hold the schemas and the write rules; `Services/` holds the logic behind each tab so the UI files only draw.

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
| `/tia sync` | Ask online members to compare guild data with you now (30 s cooldown) |
| `/tia resetpos` | Move the window back to the centre |
| `/tia alert [test\|on\|off]` | Enemy target alert: show a sample, switch on or off (saved), or print its status (section 14) |
| `/tia minimap [on\|off\|reset]` | Minimap button: show, hide (saved), put back at its default place, or print its status (section 15) |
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
11. [ ] Open the addon list in the minimap addon-compartment button: clicking "Terceira Idade Ativa - Guild Hub" toggles the window. (Section 15.7 repeats this with the icon, tooltip and the native minimap button.)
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
- The harness also flags the globals `TerceiraIdadeAtiva_OnCompartmentClick`, `TerceiraIdadeAtiva_OnCompartmentEnter` and `TerceiraIdadeAtiva_OnCompartmentLeave`. Those globals are intentional: the TOC's `AddonCompartmentFunc*` directives need them, and the harness simply does not know about those directives.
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

---

## 12. Phases 3 to 7: data, sync, events, announcements, recruitment, administration

### 12.1 What changed

**Storage and data (Phase 3)**

- SavedVariables schema is now **version 2** (a migration from version 1 runs once and keeps your settings and window position). Guild data lives in "collections": `announcements`, `events`, `registrations`, `professions`, `memberMeta`, `templates`, `recruitmentConfig`, `recruitmentSession` and `guildSettings`.
- Every record is checked by `Database/Validation.lua` before it is stored, whether it was typed locally or received from someone else: field types and lengths, allowed values (roles, professions, priorities, languages), dates, and escape codes are stripped from text. Bad records are refused with a reason. Nothing fails silently: refusals are counted in Administration and shown in debug mode.
- Records carry `updatedAt` and `updatedBy`. Deleting writes a small "tombstone" so the deletion also reaches other members; tombstones are forgotten after 30 days.
- **Members tab:** the guild roster from the game (name, class colour, level, rank, online, zone), search, class/rank/online filters, sorting, and member-entered extras (alts, roles, notes). The columns show **where the data comes from**: the game roster is shown as such, extras are marked as member-entered.
- **Professions tab:** members enter their own professions (name, skill, speciality, services). The game offers no verified way to read other characters' recipes, so entries are **member-entered**; officers can mark an entry **verified**, which is cleared again whenever the member edits it.

**Sync (Phase 4)**

- `Communication/Protocol.lua`: a small restricted serializer (no loading of code, strict size and depth limits), splitting into 200-byte chunks (at most 24 per message) with reassembly.
- `Communication/Sync.lua`: members who are online compare short digests (HELLO), list what they have (INV), request what they lack (REQ) and answer with records (DATA). Newest edit wins. Answers are spread out: members wait a random time and listen first, so ten members online do not send ten copies. A send queue with pacing, throttle and "restricted" (combat/instance) handling, a token-bucket limit on what is accepted, de-duplication and loop protection keep traffic low.
- HELLO also runs when you enter the world again (zoning) and when a new peer with the addon is seen, both rate-limited so login does not double-send.
- Sync status is shown in the header and in Administration. **Members who are offline cannot receive updates**; they catch up the next time they are online together with someone who has the data. The UI says so.
- **Gossip for member-owned data:** professions, member extras and event registrations that a peer already holds are retransmitted when the original owner is offline (still rate-limited). Officer-only data (announcements, events, templates, settings) still needs an officer online. Received copies are stamped locally (`syncedFrom` / `syncedAt`, never put back on the wire) and labelled **Sincronizado de outro membro**.

**Events and announcements (Phase 5)**

- **Announcements:** officers create, edit and delete; priority (Normal, Important, Urgent), optional expiry date; shown on Overview (urgent first). Members read.
- **Events:** officers create, edit, cancel, reactivate and delete events (title, activity, location, start date and time, maximum participants, wanted roles, notes). Members sign up with a role (Tank, Healer, DPS, Flex), change role or cancel. The sign-up limit is enforced locally. Officers can remove any registration. Past events are hidden unless you ask for them.
- Overview shows the latest announcements and the next events from the stored data.

**Recruitment (Phase 6)**

- **Posting to a public channel needs a real click** (section 6.1), so the addon never posts by itself. A "session" is a **reminder scheduler**: at the configured interval it prepares the next template and shows a small prompt window; the officer clicks **Send** (or copies the text from the box in the tab). `autoSendAllowed` is stored but always forced off.
- Templates in English and Portuguese (two are seeded), enabled/disabled per template, sequential or random rotation, channel picker (channels you have joined, read from the game), interval (10 to 240 minutes), per-hour cap (at most 6), start / pause / resume / stop, status, preview, "Skip".
- Anti-spam rules apply to every send whatever the synced settings say: minimum 10 minutes between messages, at most 6 per hour, the same text is never sent twice within 2 hours, only enabled templates, only to a channel you have joined, only officers.
- **One sending officer at a time:** the session is a synced record with an owner and a heartbeat. Other officers see who is running it and cannot start another. A session whose owner stopped sending heartbeats for 5 minutes counts as stale and can be taken over. A session left active when you log out is **paused** at the next login (unless "start automatically after login" is ticked, which only starts the reminders, never a send).
- The game gives no confirmation that a channel message went out, so the count is "clicks that the game accepted".

**Administration and polish (Phase 7)**

- Administration (officers): sync status and "Sync now", toggle sync on this computer, who counts as an officer for incoming data, the **officer rank limit** (guild master), counts of stored records per collection, rejected records, local data tools, diagnostics, ping.
- Header sync status is live. Window height is now 660. Tab pages use shared form helpers (`UI/Forms.lua`).
- New command `/tia sync`.
- Offline test suite under `tests/` (section 12.8).

### 12.2 Who may change what (enforced for local edits and for received records)

| Data | Local write | Remote accept | Notes |
|---|---|---|---|
| Announcements, events, templates, recruitment settings and session, guild settings | Officers (guild settings: guild master only) | Sender must be an officer on the **local** roster | No member gossip |
| Event registration | Own character; officers for anyone | Any guild peer may deliver a **live** copy (gossip); deletes stay owner/officer | Labelled synced when not from you |
| Professions, member extras | Own character; officers for anyone | Any guild peer may deliver a **live** copy (gossip); deletes and **verified** stay owner/officer | Origin: detected / manual / synced |

"Officer" for **received** data is decided from the **local guild roster** by the sender's rank, never from anything inside the message. The order is: the guild master; then the **officer rank limit** the guild master set in Administration; then the game's rank permissions if the game answers; otherwise **assumed: ranks 0 and 1** (the two top ranks). **Please set the officer rank limit in Administration** so the guild does not depend on that assumption. Administration and the Overview notice show which mode is active.

### 12.3 Sync design in one page

- Transport: `C_ChatInfo.SendAddonMessage` with prefix `TIAGH` on `GUILD`. Message text starts with `S1|<id>|<n>|<total>|` followed by a chunk. Messages from other prefixes or other addons are ignored. No public chat is used for sync.
- HELLO about 8 to 14 seconds after login (so the roster is ready), on `PLAYER_ENTERING_WORLD` (rate-limited to once per minute), when a new addon peer is seen (same gap), and every 15 minutes; `/tia sync` or **Sync now** at any time (30 s cooldown). Sends are held only during `InChatMessagingLockdown` (or when the send result is `AddOnMessageLockdown`). **`AreOutgoingAddonChatMessagesRestricted` is ignored for sending** — on Forever it stays true in the open world while guild addon messages still succeed. `/tia sync status` and `/tia sync debug` diagnose the wire.
- Names: Forever chat uses `First-Surname`; the addon normalises hyphens and spaces so roster trust matches addon-message senders.
- **Gossip / relay:** each client keeps a full local copy in SavedVariables. For professions, member extras and registrations, any online peer that already holds a live record may retransmit it when the owner is offline. Officer-only collections still require an officer online. Deletes (tombstones) are not gossiped by random members.
- **Honest origin labels** on this computer: **Detectado automaticamente** (game API for your character), **Manual** (typed here), **Sincronizado de outro membro** (received over addon messages; not proof). A local edit clears the sync stamp.
- **Not authentication, not encryption.** Anyone with an addon can send fake addon messages; the checks above limit what a message can change, they do not prove who sent it. Do not put secrets in guild data. Officer notes from the roster are never stored or shared.
- Limits: 200-byte chunks, at most 24 chunks per record, 60-message accept bucket refilling at 10/s, tombstones kept 30 days, collection size caps (for example 3000 registrations).
- Conflicts: last writer wins by (`updatedAt`, `updatedBy`, `id`). Two people editing the same record while offline: the later edit wins everywhere. Sign-up limits can be exceeded when two members sign up at the same moment while apart; officers can remove registrations.
- **SavedVariables survive upgrades.** Schema is still 2; `syncedFrom` / `syncedAt` are optional local annotations (no schema bump). Migrating from schema 1 keeps professions and member extras.

### 12.4 Files (Phases 3 to 7)

Paths are relative to the `TerceiraIdadeAtiva/` addon folder, except where the row says otherwise.

| File | Status | Purpose |
|---|---|---|
| `TerceiraIdadeAtiva.toc` | changed | New file list in dependency order |
| `Config.lua` | changed | Schema version 2, window size, limits, tab descriptions |
| `Util.lua` | new | Name normalising and comparing, text cleaning, dates, ids, copy |
| `Database/Defaults.lua`, `Migrations.lua`, `Storage.lua` | changed | Schema 2 defaults, 1 to 2 migration, seeded templates |
| `Database/Validation.lua` | new | Schemas and limits for every record type |
| `Database/Collections.lua` | new | Collection registry: Put/Delete/ApplyRemote, authorization, digests, tombstones |
| `Roster.lua` | new | Cached guild roster with a first-name fallback |
| `Permissions.lua` | changed | Officer state for the UI, plus trust of remote senders by rank |
| `Communication/Protocol.lua` | new | Serializer, chunking, reassembly |
| `Communication/Sync.lua` | new | Gossip sync, queue, limits, status |
| `Services/Announcements.lua`, `Events.lua`, `Professions.lua`, `Members.lua`, `GuildSettings.lua`, `Recruitment.lua` | new | Logic behind each tab |
| `UI/Forms.lua` | new | Edit boxes, scrolling lists, toggles, confirm dialogs (the pickers were cycle buttons here; they are dropdown buttons in `UI/Dropdown.lua` since section 13.5) |
| `UI/Header.lua`, `UI/MainWindow.lua`, `UI/Navigation.lua` | changed | Live sync status, refresh on data changes, ticker |
| `UI/RecruitPrompt.lua` | new | Small "message ready" window with Send |
| `Modules/*.lua` (all seven) | changed | Real tab content |
| `Commands.lua`, `Diagnostics.lua` | changed | `/tia sync`; diagnostics ignore sync messages |
| `tests/` (repository root) | new | Offline test suite and fake client (excluded from the package) |
| `.luacheckrc`, `.pkgmeta`, `README.md`, `CHANGELOG.md` (repository root) | changed | |
| `.github/workflows/release.yml` (repository root) | changed | Reads the TOC from `TerceiraIdadeAtiva/` |

### 12.5 Known limits

- Offline members cannot receive updates. They catch up when they log in while someone with the data is online.
- No authentication or encryption (section 12.3). Trust comes from the sender's rank in your own roster.
- Until the guild master sets the officer rank limit, the top two ranks are assumed to be officers.
- Tombstones (deletions) are forgotten after 30 days; a member who was away longer may bring a deleted record back, and an officer can delete it again.
- An event can end up over capacity when sign-ups race.
- Recruitment cannot post by itself and cannot confirm that a post appeared.
- The game roster is the source for names, classes, levels and ranks; everything else is member-entered or officer-entered and is labelled that way.
- The window is a fixed size; long lists scroll.

### 12.6 Unverified APIs and assumptions (Phases 3 to 7)

Everything from section 3 keeps its status. New or newly load-bearing items, none confirmed on Forever yet:

| Item | Where used | If it fails |
|---|---|---|
| `C_ChatInfo.SendChatMessage(text, "CHANNEL", nil, id)` from a button click | Recruitment Send | The game refuses; the addon shows the reason and offers a text box to copy |
| Format of `sender` in `CHAT_MSG_ADDON` (with or without surname) | Sync trust | A first-name fallback tries to match the roster; if the roster has two members with the same first name it refuses to guess |
| `C_GuildInfo.GuildControlGetRankFlags(rankOrder)` for ranks other than your own, and flag index 12 meaning "edit officer note" | Officer detection of senders | Falls back to the officer rank limit, then to the two top ranks |
| `EditBox` created without a template: `SetFontObject`, `SetAutoFocus`, `SetTextInsets`, `SetMultiLine`, `SetMaxLetters`, scripts `OnCursorChanged`, `OnEditFocusGained`, `HighlightText` | All forms | Forms are built in one file (`UI/Forms.lua`); a failure shows an error state in the tab only |
| `Frame:SetClipsChildren`, `EnableMouseWheel`, script `OnMouseWheel` | Scrolling lists | Lists would not scroll; long lists would be cut |
| `date()` and `time({...})` with a table | Date formats | Date entry shows an error |
| `GameTooltip:AddLine`, `Frame:SetAlpha`, `Texture` methods used in Phase 2 | Tooltips, dimming | See section 11.4 |
| Throttle size of `SendAddonMessage` on `GUILD` | Sync pacing (about 3 messages per second, retried on throttle) | Slower sync; no data loss, queue retries |
| `GetChannelList()` triples (id, name, disabled) and that public channels have stable names | Recruitment channel picker | Channel picker lists what the game returns |
| `GetGuildRosterInfo` return order (retail order assumed) | Roster | Wrong columns would show; please check the Members tab against the game's guild window |

### 12.7 In-game test checklist (Phases 3 to 7)

Type `/console scriptErrors 1` first. Note any error text exactly. You need **two characters in the guild, ideally an officer and a normal member, online at the same time** (two accounts or a friend) for the sync items. Mark anything you cannot test.

**A. Basics**

1. [ ] Login: no Lua error and no TIA chat spam. `/tia version` shows schema 2. Your old window position is kept.
2. [ ] `/tia` opens a taller window; all seven tabs open without errors. `/tia diag`, `/tia ping`, `/tia help` still work; `/tia help` lists `/tia sync`.
3. [ ] Header shows "Sync: ready" (or "starting" in the first seconds). Hover it.

**B. Members and professions**

4. [ ] **Members:** every guild member is listed with class colour, level, rank, online state. Check a few against the game's own guild window (this tests the roster return order). Search, filter by class/rank/online, sort: no errors. Click a member: details panel.
5. [ ] Edit your own extras (alts, roles, notes), save, `/reload`: they are still there. A normal member cannot edit someone else's extras.
6. [ ] **Professions:** add one of your professions with skill, speciality and services; edit it; delete it. Search and filter by profession work. An officer sees **Verify**; a member does not. After a member edits a verified entry, the verified mark disappears.

**C. Announcements**

7. [ ] Officer: **New** announcement with priority and an expiry date; edit; delete. Urgent ones show first. A blank title or a bad date shows a message, not an error.
8. [ ] Member: sees no create/edit/delete buttons. Within about half a minute of the officer posting (both online) the member sees the announcement. It also shows on Overview.
9. [ ] An announcement past its expiry date disappears from Overview.

**D. Events**

10. [ ] Officer: create an event 1 hour ahead with 2 participants and roles. Edit it, cancel it (it stays visible as cancelled), reactivate it.
11. [ ] Member: sees the event; **Sign up** with a role; change role; **Cancel sign-up**. When the event is full, the next member gets "This event is full".
12. [ ] Officer: remove a registration. Counts per role and "spots left" are correct. Delete the event: it disappears for the member as well.
13. [ ] Overview shows the next events.

**E. Sync**

14. [ ] With both characters online (both on this build, not only CurseForge alpha of old main): everything an officer creates reaches the member; a member's professions reach the officer. Header must **not** stay on "Sync: paused" in the open world. `/tia sync status` shows sends increasing and `AreOutgoing…Restricted flag (ignored for sending): true` is OK.
15. [ ] `/tia sync debug on` on both characters, save a profession, watch `[sync] sent` / `recv` / `applied` lines. `/tia sync debug off` afterwards.
16. [ ] Log the member out, change data as officer, log the member in: after up to a minute the member has the changes. `/tia sync` or **Sync now** speeds it up; pressing it twice within 30 s says to wait.
17. [ ] **Gossip:** member A saves a profession, member B receives it, A logs out, member C logs in while B is still online: C gets A's profession from B within about a minute (labelled synced). An officer announcement must **not** reach C if no officer is online.
18. [ ] Fight a boss, enter a dungeon or battleground and make an edit: the header shows "Sync: paused" only under real `InChatMessagingLockdown` / send lockdown, then recovers. Report what happens.
19. [ ] Member tries to change officer data through the normal UI: no buttons. (Forging messages needs another addon; not expected to be tested.)
20. [ ] Administration shows rejected records (should normally be 0). If an officer's data is **rejected**, report the Administration "officer rule" line and the sender's rank.
21. [ ] `/reload` after syncing: professions and member extras are still there (SavedVariables kept). `/tia version` still shows schema 2.

**F. Recruitment (officer)**

22. [ ] **Recruitment** tab: pick a channel you have joined (for example General or a custom one), check the two seeded templates, preview the next message, set the interval to 10 minutes.
23. [ ] **Start**: after a few seconds the **ready prompt** appears. Click **Send to channel** (in the tab or in the prompt window): the message appears in the chosen channel. **Please report whether the game allowed it** (this is the key unverified item) and the exact error text if not. Check that the copy box (click it, Ctrl+C) works as the fallback.
24. [ ] Right after sending, **Send to channel** is refused with a "wait" reason (minimum interval). **Skip**, **Pause**, **Resume**, **Stop** work.
25. [ ] A second officer sees who is running the session and cannot start another. Stopping the first frees it.
26. [ ] Log out with a session running and log in again: it is paused, not silently resumed, and nothing is posted without a click.
27. [ ] A normal member sees the Recruitment tab as locked.

**G. Administration (officer)**

28. [ ] "Your access" and the officer-rule lines make sense. As the **guild master**, set the officer rank limit; a normal member's client then accepts officer data from that rank and above only (report if the rank list matches your guild).
29. [ ] Toggle sync off and on; counts per collection look plausible; local data tools ask for confirmation before deleting anything.

**H. Polish**

30. [ ] Nothing overlaps or is cut off in any tab; long lists scroll with the mouse wheel; no chat flooding during normal use; `/tia debug on` shows extra lines and `/tia debug off` stops them.
31. [ ] `/reload`: all data and the window position survive. Check that `WTF\Account\<ACCOUNT>\SavedVariables\TerceiraIdadeAtiva.lua` exists.

### 12.8 Offline checks run

- `luac5.1 -p` on every Lua file: syntax OK under Lua 5.1.
- `luacheck .` with `.luacheckrc` (Lua 5.1 plus the list of game globals): 0 warnings, 0 errors.
- `lua5.1 tests/run.lua` (from the repository root): 192 tests, all passing (includes `tests/test_sync_transport.lua`: Forever sticky `AreOutgoing…Restricted` must not block sends; hyphenated addon senders; lockdown still holds; `/tia sync status|debug`; and `tests/test_gossip.lua`). `TIA_TEST_SEED=<n>` sets the random seed.
- **Not verified:** everything that needs the real client: actual layout and text fit, real API return values and formats, the real throttle, taint, and hardware-event sending.

---

## 13. Configurable UI layout (`UI/Layout.lua`)

The look and arrangement of the window come from one settings file, `TerceiraIdadeAtiva/UI/Layout.lua`. The shipped file reproduces the layout exactly as it was before (a test checks every block position against the old hand-placed numbers). Edit it by hand, or use the **TIA Guild Hub UI Editor** canvas in Cursor, which previews the window and exports a complete `Layout.lua` to paste over the file. Then `/reload`.

### 13.1 What can be changed

| Section | Settings |
|---|---|
| `window` | `width` (700 to 1600), `height` (500 to 1100), `showFooter` |
| `colors` | All 16 theme colours (background, panels, borders, gold, text levels, tab states, row stripe and hover, warning, dropdown list background), as `{ r, g, b, a }` from 0 to 1 |
| `status` | The 7 status indicator colours (ok, warning, error, inactive, loading, locked, empty) |
| `textColors` | The 4 colours used inside text colour codes (`gold`, `muted`, `text`, `warning`), as `"rrggbb"` |
| `fonts` | Font object per role (`large`, `normal`, `body`, `small`): one of `GameFontNormalLarge`, `GameFontNormal`, `GameFontHighlight`, `GameFontHighlightSmall` |
| `fontSizes` | Optional point size per role (6 to 32); 0 keeps the font's own size |
| `spacing` | Window padding, header height, logo size, gaps, tab height/gap/minimum width/padding, content margins, tab page inset, heading height, footer offsets |
| `header` | `logoText` (up to 6 characters) and `settingsIcon` (texture path of the header gear, section 16.2) |
| `style` | `borderSize`, the border thickness in pixels (1 to 4, whole numbers), used for every frame (section 16.1) |
| `tabs` | Order, `label` (up to 24 characters) and `visible` for each of the 7 tabs (Settings is no longer a tab, section 16.2) |
| `dropdown` | The dropdown list (section 13.5): `rowHeight` (16 to 40), `maxRows` (3 to 20), `minWidth` (60 to 400), `padding` (0 to 10), `strata` (`DIALOG`, `FULLSCREEN`, `FULLSCREEN_DIALOG` or `TOOLTIP`, always above the window) |
| `alert` | The enemy target alert message (section 14.5): screen anchor and offset, size, strata, font, text/background/border colours, fades, message format |
| `minimap` | The minimap button (section 15.5): `size`, `iconSize`, `borderWidth`, `defaultAngle`, `radiusOffset`, `fallbackRadius`, `strata`, `frameLevel`, `icon`, `iconTrim`, `iconColor`, `iconDesaturate` and the border, background and highlight colours |
| `pages.<tab>` | `leftWidth`, `columnGap`, and a `blocks` list: order, `visible`, `column` (`"full"`, `"left"`, `"right"`), `gap` above, `height` (number, `"fill"` or `"auto"`), `width` (number or 0 for automatic) |

Blocks per tab: Overview `stats`, `announcements`, `events`, `notice`; Members and Professions `filters`, `list`, `details`; Events and Announcements `list`, `details`; Recruitment `session`, `message`, `settings`, `templates`; Administration `sync`, `officerRank`, `peers`, `tools`; the Settings page (opened with the header gear) `alert`, `minimap`. The module heading at the top of each tab, the officer/member gate, and the contents inside each block are not configurable.

Placement rule: `"full"` blocks span the width. Consecutive left/right blocks form a band; each column stacks downwards from the top of the band, and a column that is alone in its band takes the whole width. `"fill"` reaches the bottom only for the last block of a column in the last band; anywhere else it falls back to 120 pixels.

### 13.2 Safety

- `UI/LayoutEngine.lua` holds the built-in defaults and checks every value (type, range, allowed names). A missing value keeps its default; an invalid one keeps its default and is listed in one chat warning at login. Unknown tab or block keys are ignored, missing ones are added back at the end, and at least one tab always stays visible.
- Hiding a tab removes it from the tab bar only (the Overview no longer has quick links). Officer-only tabs stay officer-only (that flag lives in `Config.lua` and is not a layout setting), and hiding the Administration tab also hides the sync controls on this computer.
- Text settings refuse `|` so they cannot carry colour or link escape codes.
- Textures are not configurable: every border and background is the same flat square, tinted by the colour tokens (section 16.1).

### 13.3 Unverified

- `FontString:GetFont()` / `FontString:SetFont(file, size, flags)` are called only when a `fontSizes` value is not 0. They are standard widget methods but not confirmed on Forever; if they fail, the addon warns once and keeps the default size.
- Text fit with other window sizes, gaps or fonts has not been checked in the game. Block contents keep their fixed internal sizes, so very narrow blocks can clip text.

### 13.4 Offline checks

`luac5.1 -p` and `luacheck .` are clean. `lua5.1 tests/run.lua` runs 182 tests (80 when this section was written), including `tests/test_layout.lua`: the shipped file equals the defaults, default block positions equal the old layout, invalid values fall back and are reported, tab order/labels/hiding, and every tab builds with hidden and moved blocks and a custom font size.

### 13.5 Dropdown buttons (`UI/Dropdown.lua`)

Every control that used to move to the next option on each click is now a **dropdown button**: it shows the current choice with an arrow, a click opens a list under it, and a click on a row chooses it. The saved values, option keys, sorting and filter logic are unchanged (no migration); only the control changed. The old `Forms.CreateCycle` is gone; `Forms.CreateDropdown(parent, { width, prefix, values, onChange, ... })` has the same `SetValues(values, keep)`, `SetValue(value)` and `GetValue()` and adds `Open()`, `Close()` and `IsOpen()`.

Behaviour:

- One list frame is shared by all dropdowns, so only one list is open at a time. It is drawn above the window (strata from `dropdown.strata`) and opens upwards when there is no room below the button.
- The row of the current choice has a gold mark and a highlighted background; the row under the mouse is highlighted. Lists longer than `dropdown.maxRows` (default 10) show a scroll thumb and scroll with the mouse wheel; the list opens scrolled to the current choice.
- The list closes on: a click anywhere else (an invisible full-screen button under the list, so that click does not reach the window below), **Escape** (only the list closes, the window stays; other keys are passed through to the game), choosing a row, opening another dropdown, and when the dropdown stops being visible (tab switch, window closed; checked every frame while a list is open).
- The list follows data changes: when the roster changes (a new rank appears) or a tab refreshes, an open list is rebuilt and the current choice is kept.
- Choosing the option that is already selected does nothing (no callback), so the Settings sound does not replay.
- No Blizzard `UIDropDownMenu` or `Menu` API is used; it is built from frames, textures and font strings. The arrow is drawn with five 1-pixel colour textures, so no texture file is needed.

Controls converted (all went through the former cycle button):

| Tab | Controls |
|---|---|
| Members | **Class**, **Rank**, **Sort**. (*Online only* is a two-state checkbox, not a multi-option control, and stays one.) |
| Professions | **Show** (filter), **Profession** (my entry; the "Profession: " text before the name was dropped so long names fit) |
| Events | **Role** (sign-up) |
| Announcements | **Priority** (editor) |
| Recruitment | **Channel**, **Every** (interval), **Max** (per hour), **Order**, **Lang** (template) |
| Administration | **Officers** (rank limit) |
| Settings | **Sound**, **Volume** (sound channel), **Same player again in** (cooldown; was "after"), **Message stays**, **Stay quiet in** |
| Overview, Diagnostics, header | none (no multi-option controls there) |

Small layout changes so the text still fits next to the arrow: Members *Class* 150 to 170 px, Announcements *Priority* 140 to 160 px, Recruitment *Every* 126 to 120 px and *Order* 126 to 138 px (same total), Settings cooldown label shortened.

### 13.6 Dropdown: verified and unverified

| Item | Status |
|---|---|
| Selection, callbacks, keeping the value when options change, open/close rules, scrolling, one list at a time, rank list following the roster, token validation | **Verified offline** (`tests/test_dropdown.lua`, `tests/test_layout.lua`, fake client) |
| `Frame:SetFrameStrata/SetFrameLevel/SetAllPoints/EnableMouse`, `Texture:SetColorTexture`, `Button` scripts `OnClick/OnEnter/OnLeave` | Same standard calls the rest of the UI already uses; in-game confirmation comes with the checklist |
| `Button:RegisterForClicks("AnyUp")` on the click-catcher, `Frame:EnableMouseWheel` + script `OnMouseWheel` (list scrolling) | **Unverified on Forever** (the mouse wheel was already unverified for lists, section 12.6) |
| `Frame:EnableKeyboard`, `Frame:SetPropagateKeyboardInput`, script `OnKeyDown` (Escape closes only the list; other keys pass through) | **Unverified on Forever.** Only used when both methods exist; if they fail, Escape closes the window as before, and clicking outside still closes the list |
| `Region:GetBottom()` (open upwards near the screen bottom) | **Unverified**; a non-number answer keeps the list below the button |
| Text fit of the labels next to the arrow (long class, rank or channel names) | **Unverified**; a too long label is cut with "..." and the full text is in the list |

### 13.7 In-game test checklist (dropdown buttons)

Type `/console scriptErrors 1` first. Note any error text exactly.

1. [ ] `/reload`, `/tia`: no Lua error. Every tab opens.
2. [ ] **Members:** clique em **Class**: abre uma lista logo abaixo do botão, na frente da janela, com a classe atual marcada em dourado. Escolha uma classe: a lista fecha, o botão mostra "Class: <classe>" e a tabela filtra.
3. [ ] **Members:** repita com **Rank** (as patentes da guilda aparecem) e **Sort** (Name, Level, Rank, Class, Online first). A ordem da tabela muda como antes. Escolha **All** em Class e Rank: o filtro some.
4. [ ] Passe o mouse sobre as linhas da lista: a linha sob o mouse fica destacada. Clique de novo no botão com a lista aberta: ela fecha.
5. [ ] Com uma lista aberta, clique em qualquer outro lugar (na tabela, num botão, fora da janela): a lista fecha e esse clique não aciona o que estava embaixo. Abra outra lista com a primeira aberta: só uma fica aberta.
6. [ ] Com uma lista aberta, aperte **Esc**: só a lista fecha e a janela fica. Aperte **Esc** de novo: a janela fecha. Com a lista aberta, mova o personagem (W/A/S/D): ele anda normalmente. **Relate** se o Esc fechou a janela junto com a lista.
7. [ ] Com uma lista aberta, troque de aba (ou feche a janela com o X): a lista fecha sozinha.
8. [ ] **Rolagem:** se alguma lista tiver mais de 10 itens (muitas patentes ou canais), o mouse wheel rola e aparece uma barrinha à direita. Se nenhuma tiver, marque como não testável.
9. [ ] **Professions:** **Show** filtra pela profissão; **Profession** (meu registro) troca o formulário para a profissão escolhida. Os nomes longos (Leatherworking, Blacksmithing) cabem no botão.
10. [ ] **Events** (selecione um evento): **Role** escolhe Tank/Healer/DPS/Flex e **Sign up** usa o papel escolhido. **Announcements** (oficial): **Priority** salva Normal/Important/Urgent no anúncio.
11. [ ] **Recruitment** (oficial): **Channel** lista os canais em que você está; **Every**, **Max**, **Order** e **Lang** abrem listas, e **Save settings** guarda os valores (confira depois de `/reload`).
12. [ ] **Administration** (mestre da guilda): **Officers** lista as patentes; **Apply** aplica a escolhida.
13. [ ] **Settings:** **Sound** (toca o som ao escolher outro, não toca ao escolher o mesmo), **Volume**, **Same player again in**, **Message stays**, **Stay quiet in**. Depois de `/reload` as escolhas continuam (mesmos valores de antes, sem migração). **Test alert** usa o som e o canal escolhidos.
14. [ ] Os textos dos botões cabem ao lado da seta (nenhum texto cortado com "..." nem por cima da seta). **Relate** quais ficaram apertados.
15. [ ] Perto da borda inferior da tela (arraste a janela para baixo), a lista abre para cima em vez de sair da tela.
16. [ ] Nenhum botão muda de opção só por clicar; tudo que tinha várias opções agora abre uma lista.

### 13.8 Offline checks (dropdown)

`luac5.1 -p` and `luacheck .` are clean. `lua5.1 tests/run.lua`: 127 tests pass. `tests/test_dropdown.lua` (16 tests): no cycle button left, open and close (second click, click outside, Escape and pass-through of other keys, one list at a time, closing when the dropdown stops being visible or the window hides, disabled dropdown), selection and callbacks (same value ignored, `SetValue` silent, failing callback reported), selected-row mark and hover colours, long lists (max rows, wheel scrolling, bounds, opening on the selection), short lists, option changes while open, `false` values (the *All* entries), opening upwards, the Members filters, and the Rank list following the roster. `tests/test_layout.lua` has two new tests for the dropdown tokens. The fake client is a test double (`tests/fakewow.lua`): it proves the addon logic, not the game's behaviour.

---

## 14. Enemy target alert

When a **hostile player** starts targeting you, the addon shows a large message in the middle of the screen and plays a warning sound, for example `ALERTA: Gnarlak (Nv 58) está te targetando!`. It is local to your computer: nothing is sent to chat, to guild members or to any service.

Files: `Services/TargetAlert.lua` (detection, settings, sound), `UI/TargetAlertFrame.lua` (the message), `Modules/Settings.lua` (the new **Settings** tab), the `alert` section of `UI/Layout.lua` (look and position) and `/tia alert` in `Commands.lua`.

### 14.1 How it decides

1. **Which units are looked at.** Events `UNIT_TARGET`, `NAME_PLATE_UNIT_ADDED` and `NAME_PLATE_UNIT_REMOVED` name the unit. Only the tokens `target`, `focus`, `mouseover` and `nameplate1..N` are accepted; anything else (party, raid, arena, boss tokens) is ignored. A light check every 0.5 s also covers the known nameplates, `target` and `focus`, in case the game does not send `UNIT_TARGET` for them (unverified, see 14.4).
2. **Is it targeting you.** `UnitIsUnit(unit .. "target", "player")`.
3. **Is it a player.** `UnitIsPlayer(unit)`. NPCs, pets and guards never alert.
4. **Is it an enemy.** `UnitIsEnemy(unit, "player")`, or `UnitCanAttack("player", unit)` when that is not `UnitIsFriend`.
5. **Name and level.** Name from `NameUtil.GetUnmodifiedUnitFullName(unit)` (the surname format of Forever), else `UnitName(unit)`; level from `UnitLevel(unit)`. A level that is not a plain number above 0 (skull `-1`, `nil`, a secret value) is shown as `??`; a name that cannot be read is shown as `Jogador desconhecido`. Names are cleaned of `|` escape codes and limited to 40 characters.
6. **Every game answer is guarded.** Each call is wrapped in `pcall` and checked with `issecretvalue`. If the game hides an answer (Midnight restrictions) or raises an error, the unit is skipped silently. It can never throw an error to the player, and a "maybe" never alerts.

### 14.2 When it stays quiet

- **Transition only.** The alert fires when a player *starts* targeting you. A player who keeps targeting you does not repeat it every poll.
- **Per-player cooldown** (default 5 s, 1 to 60): the same player (by `UnitGUID`, else by name) who stops and starts targeting you again inside the cooldown does not alert again. A **different** player alerts at once.
- **One sound per second.** If several enemies target you together, each message replaces the previous one, but the sound plays at most once per second.
- **Loading screens** (`LOADING_SCREEN_ENABLED` / `DISABLED`, and `PLAYER_ENTERING_WORLD`): nothing is shown, the message is hidden, and what the unit tokens pointed to is forgotten.
- **While you are dead or a ghost** (`UnitIsDeadOrGhost("player")`).
- **Sanctuary / friendly areas.** `C_PvP.GetZonePVPInfo()` returns the area type (the same call Blizzard's own zone text uses); `UnitIsPVPSanctuary("player")` is the fallback. Setting "Stay quiet in": *Sanctuary zones* (default), *Sanctuary and friendly territory*, or *Nowhere*.
- Switched off in the Settings tab or with `/tia alert off`.

### 14.3 Settings (saved per computer, `ns.db.settings.alert`)

| Setting | Values | Default |
|---|---|---|
| `enabled` | on / off | on |
| `sound` | on / off | on |
| `soundKey` | `RAID_WARNING`, `READY_CHECK`, `ALARM_CLOCK_WARNING_3` (names in Blizzard's `SOUNDKIT`) | `RAID_WARNING` |
| `channel` | `SFX`, `Master`, `Dialog`, `Ambience` (second argument of `PlaySound`, i.e. which volume slider applies) | `SFX` |
| `cooldownSeconds` | 1 to 60 | 5 |
| `durationSeconds` | 1 to 15 (fades included) | 4 |
| `zoneFilter` | `off`, `sanctuary`, `friendly` | `sanctuary` |

Values read from the saved file are checked on every use, so a hand-edited file cannot break the alert. Older saved data without `settings.alert` is filled with the defaults when the addon starts; this is an additive change, so **the schema version stays 2** and no migration is needed (a test covers it).

The Settings tab has toggles for on/off and sound, pickers for sound, volume channel, cooldown, duration and quiet areas, a **Test alert** button, and a status line. Commands: `/tia alert test`, `/tia alert on`, `/tia alert off`, `/tia alert` (status).

### 14.4 Verified and unverified

| Item | Status | Evidence |
|---|---|---|
| `UnitIsUnit`, `UnitIsEnemy`, `UnitCanAttack`, `UnitIsFriend`, `UnitIsPlayer`, `UnitName`, `UnitLevel`, `UnitGUID`, `UnitExists`, `UnitIsDeadOrGhost`, `UnitIsPVPSanctuary`, `PlaySound`, `C_PvP` exist as functions/tables on Forever 1.60.1 | **Verified** | Atraeau's live in-game API export (`meta.interface = 16001`) and the Forever API documentation |
| `UNIT_TARGET`, `NAME_PLATE_UNIT_ADDED`, `NAME_PLATE_UNIT_REMOVED`, `LOADING_SCREEN_ENABLED/DISABLED`, `PLAYER_ENTERING_WORLD` events and their signatures | **Verified (documentation)** | Forever API documentation (`UnitDocumentation`, `NamePlateDocumentation`, `Blizzard_APIDocumentation`) |
| `C_PvP.GetZonePVPInfo()` used for the area type | **Partly verified**: the function is called by Blizzard's own `ZoneText.lua` and `Minimap.lua` in the Forever UI source, but the live export lists only the old global `GetZonePVPInfo` as missing, and `C_PvP` as present (its members were not listed) | Blizzard UI source; export |
| Sound keys `RAID_WARNING`, `READY_CHECK`, `ALARM_CLOCK_WARNING_3` | **Verified in the Forever UI source** (`SoundKitConstants.lua`, used with `PlaySound(SOUNDKIT.X)`) | Blizzard UI source |
| `PlaySound(id, "SFX")` | **Verified form** (`PlaySound(soundKitID, channel, ...)`), as Blizzard's UI calls it | Blizzard UI source |
| Channel names `Master`, `Dialog`, `Ambience` | **Unverified**. If the game refuses a channel the addon retries with `SFX`, then with no channel | Standard retail channel names |
| `UnitIsUnit(unit.."target", "player")` for **enemy players while you are in combat or in an instance** | **Unverified.** Midnight can mark unit identity and target information as *secret* on restricted maps; the code then skips the unit and counts it in `GetCounters().unknown`. In the worst case the alert is silent exactly where it matters most | Midnight restriction notes; needs an in-game test (checklist 14.7) |
| That `UNIT_TARGET` fires for `nameplateN` tokens of other players | **Unverified.** The half-second poll is the fallback, so the alert can be up to 0.5 s late | Documentation lists the event but not which tokens it covers |
| That enemy player nameplates exist in the places you want the alert (nameplates may be switched off or limited by your settings) | **Unverified.** The alert also watches `target`, `focus` and `mouseover` events, but an enemy you cannot see as a nameplate and have not targeted is not detectable by any addon | Game settings |
| `UnitLevel` for an enemy player of a much higher level returns `-1` | Handled: shown as `??` | |
| `FontString:GetFont/SetFont` for the alert text size (`alert.fontSize`, set to 0 to skip) | **Unverified**, same as section 13.3; a failure keeps the default size | |

### 14.5 Changing the look (`alert` in `UI/Layout.lua`)

`anchor` (screen point), `x`, `y`, `width`, `height`, `strata`, `font`, `fontSize` (0 keeps the font's size), `textColor`, `showBackground`, `background`, `border`, `fadeIn`, `fadeOut` (seconds) and `format` (use `{name}` and `{level}`). `UI/LayoutEngine.lua` checks all of it; invalid values keep their defaults and are listed in the login warning. The message ignores the mouse, so it never blocks clicks. The UI Editor canvas does not know the `alert` section yet: a `Layout.lua` it exports will drop the section, so copy it back (or keep the shipped values) after pasting.

### 14.6 Limits

- The alert cannot see players who are not on a nameplate, not your target and not your focus.
- Cooldown and tracking are in memory only; they reset at a loading screen and `/reload`.
- A player who keeps targeting you after a cooldown ended is not announced again until they drop and re-target you.
- Tab buttons have a smaller minimum width (76); a row wider than the window is shrunk by `Layout.FitTabWidths` and long labels end in "..." (section 16.3).

### 14.7 In-game test checklist (enemy target alert)

Type `/console scriptErrors 1` first. You need an enemy player: a second account on the other faction, or a friend, ideally in a duel-free open-world PvP area. Note any error text exactly.

1. [ ] `/reload`: no Lua error, no chat spam. The **gear** button in the header (left of the X) opens Settings; the seven tabs fit in the window. `/tia help` lists `/tia alert`.
2. [ ] `/tia alert test`: a large red message "ALERTA: Jogador Teste (Nv 60) está te targetando!" appears in the middle of the screen, fades in and out in about 4 seconds, and a warning sound plays. Accents are shown correctly (á).
3. [ ] Settings tab: switch the sound off, **Test alert** (message only); switch it on; change the sound and the volume channel, click **Test alert** each time. Report which channels you actually hear on.
4. [ ] Settings tab: change cooldown to 10 s and duration to 6 s; `/reload`; the values are kept.
5. [ ] **Real enemy:** an enemy player of the other faction targets you in the open world (nameplates on). The message shows their **real name and level** and the sound plays once. Report the delay between the target and the message.
6. [ ] The enemy keeps targeting you for 30 seconds: **no** repeated message.
7. [ ] The enemy clears the target and targets you again within 5 seconds: no second message. After more than 5 seconds: a new message.
8. [ ] A second enemy player targets you while the first one still does: a new message with the second name at once.
9. [ ] A **friendly** player, a guild member, an NPC, a pet or a guard targets you: no message.
10. [ ] An enemy player with a skull level (much higher than you): the message shows `Nv ??`.
11. [ ] **Combat and instances:** repeat 5 while you are in combat, then inside a battleground, dungeon or arena. Report whether the message still appears; if it does not, run `/tia diag` and send the "Target alert" line. This is the main unverified item.
12. [ ] **Sanctuary:** stand in a sanctuary city and have an enemy target you: no message with the default setting. Set "Stay quiet in" to *Nowhere*: the message appears. Send the `/tia diag` lines for `C_PvP.GetZonePVPInfo` and `UnitIsPVPSanctuary`.
13. [ ] Die and have an enemy target your corpse: no message. Walk through a loading screen: no message appears during it.
14. [ ] `/tia alert off`: no message for a real enemy. `/tia alert on` brings it back. `/tia alert test` works even when off.
15. [ ] Nothing is posted to any chat channel at any time.

### 14.8 UI editor note

The Settings tab and the `alert` section are new, so the layout editor canvas (outside this repository) does not show them yet. Block `alert` of the `settings` page and the `alert` section follow the same rules as the rest of `UI/Layout.lua`.

### 14.9 Offline checks run

`luac5.1 -p` on every file and `luacheck .` are clean. `lua5.1 tests/run.lua`: 109 tests pass, including `tests/test_targetalert.lua` (27 tests): enemy player with name and level, event sources, ignored units (NPC, friend, not targeting, missing unit, neutral), `UnitCanAttack` fallback, `??` for skull/nil/secret levels, no repeat while targeting, cooldown and different-player rules, sound limit, poll fallback, nameplate reuse, loading and dead, zone filters with and without `C_PvP`, secret and failing game answers, fallback name, on/off/test commands, sound off and channel fallback, settings validation and persistence, older saved data (no schema bump), hand-edited saved data, fade timing, Settings tab controls, missing game functions, and that nothing is sent to chat. The fake client is a test double (see `tests/fakewow.lua`): it proves the addon logic, not the game's behaviour.

---

## 15. Minimap quick access

Two entries open the same window from the minimap area:

1. **The addon list next to the minimap** (the Addon Compartment). The entry comes from the TOC lines `## IconTexture`, `## AddonCompartmentFunc`, `## AddonCompartmentFuncOnEnter` and `## AddonCompartmentFuncOnLeave`, and three global functions at the end of `UI/MinimapButton.lua`. Left-click toggles the window. The tooltip shows the name, the version and the hints.
2. **A native square button on the minimap** (no libraries; black icon on a light background with a grey border, see section 16.1). Left-click toggles the window, right-click opens the **Settings** page, dragging moves it around the minimap edge, and the tooltip shows the name, version and hints. Its position and on/off state are saved on this computer only (`ns.db.settings.minimap = { hide, angle }`, no schema change; older saved data simply gets the defaults).

Files: `Services/MinimapIcon.lua` (saved settings, angle and distance maths, status line), `UI/MinimapButton.lua` (the button and the compartment functions), the `minimap` section of `UI/Layout.lua` (look and defaults), the **Minimap button** panel in `Modules/Settings.lua` and `/tia minimap` in `Commands.lua`. `MainWindow.OpenTab(key)` opens the window on a given tab.

### 15.1 Settings

| Setting | Where | Default |
|---|---|---|
| Show the minimap button | Settings tab toggle, or `/tia minimap on` and `/tia minimap off` | on |
| Position (angle around the minimap) | Drag the button; the Settings tab **Reset position** button or `/tia minimap reset` puts it back and shows it | 225 degrees (bottom left) |

`/tia minimap` without an argument prints the status line (also part of `/tia diag`). Hiding the button does not remove the entry in the minimap addon list: that one is controlled by the client and the TOC.

### 15.2 Verified and unverified

| Item | Status | Evidence |
|---|---|---|
| The Addon Compartment exists on Forever 16001 and is built from the TOC fields `IconTexture` / `IconAtlas`, `AddonCompartmentFunc`, `AddonCompartmentFuncOnEnter` and `AddonCompartmentFuncOnLeave`, registered when the player enters the world | **Verified in the Forever UI source** | `Blizzard_Minimap/Camelot/AddonCompartment.lua` (the Mainline `AddonCompartmentMixin`) |
| The click function is called as `(addonName, buttonName)`; the enter and leave functions as `(addonName, menuButtonFrame)` | **Verified in the Forever UI source** | Same file |
| `AddonCompartmentFrame:RegisterAddon(data)` exists | **Verified in the source**, but **not used**: the TOC entry already registers the addon, and calling it too would list the addon twice. `/tia diag` only reports whether it is present | Same file |
| The icon `Interface\Icons\ACHIEVEMENT_GUILDPERK_MOBILEBANKING` exists on the client | **Verified only by Blizzard's own use** (`Camelot/BankFrame.xml` in the Forever UI source), not by loading it in the game. If it is missing the entry shows the green "missing texture" square, which only changes the look | Blizzard UI source |
| The button no longer uses a round mask | **Changed**: the squared flat style (section 16.1) draws plain squares, so no mask call is made any more | Blizzard UI source |
| The global `Minimap` frame, `Minimap:GetWidth()`, `GetCenter()`, `GetEffectiveScale()` and `GetCursorPosition()` | **Verified** as the standard frame and cursor API used by Blizzard's UI; the button and drag are guarded and do nothing if any is missing | Blizzard UI source |
| Placement (distance from the minimap edge), the look next to other addons' buttons, and the drag feel | **Unverified**: needs the game. `radiusOffset` and `fallbackRadius` are tokens (15.5) | |
| Right-click on the **addon list entry** | **Unverified.** The function handles `"RightButton"` (opens Settings), but whether the list calls it for right-clicks is not confirmed | `AddonCompartment.lua` only shows the signature |
| That a click right after a drag is swallowed by the game | **Unverified.** The button ignores clicks for 0.1 s after a drag in any case | |

### 15.3 Safety

- Every game call is guarded (`pcall` or presence checks). Without a `Minimap` frame the button is not created and `/tia diag` says "Minimap frame missing"; nothing here depends on a mask any more.
- Hand-edited saved values (wrong types, NaN, angles outside 0 to 360) are repaired or wrapped; secret values are rejected.
- The compartment functions do nothing before the main window code is loaded.

### 15.4 `/tia diag`

Two lines: `Minimap button` (setting, angle, whether the button exists and is shown, and the `AddonCompartmentFrame` / `RegisterAddon` state) and `Minimap frame` (whether `Minimap` and `GetCursorPosition` exist).

### 15.5 Changing the look (`minimap` in `UI/Layout.lua`)

`size`, `iconSize` (must fit inside `size` minus both borders; a larger value is reported and reduced), `borderWidth`, `defaultAngle` (degrees; 0 = right, 90 = above, 225 = bottom left), `radiusOffset` (pixels from the minimap edge to the button centre), `fallbackRadius` (distance used if the game does not report the minimap size), `strata`, `frameLevel`, `icon`, `iconTrim`, `iconColor` (tint of the icon, black by default), `iconDesaturate` (remove the icon's own colours before tinting, on by default), and `borderColor`, `backgroundColor`, `highlightColor`. `UI/LayoutEngine.lua` checks all of it; invalid values keep their defaults and are listed in the login warning. **Keep `icon` equal to `## IconTexture` in the `.toc`**: the TOC cannot read `Layout.lua`, and a test compares the two. The UI Editor canvas does not know the `minimap` section: a `Layout.lua` it exports will drop it.

### 15.6 Limits

- The addon list entry has no setting of its own; it is always there when the client builds the compartment.
- The button is not collected into a "minimap button bag" by other addons unless they pick up frames parented to the minimap.
- The saved angle is per account (SavedVariables), not per character.

### 15.7 In-game test checklist (botao do minimapa)

Digite `/console scriptErrors 1` antes. Anote qualquer texto de erro exatamente como aparece.

1. [ ] `/reload`: nenhum erro de Lua e nenhuma mensagem nova no chat. O botao redondo aparece no minimapa, no canto inferior esquerdo, com o icone de banco/cofre.
2. [ ] Clique esquerdo no botao: a janela abre. Clique esquerdo de novo: a janela fecha.
3. [ ] Clique direito no botao: a janela abre direto na pagina **Settings** (a engrenagem fica marcada) (mesmo se estava fechada ou em outra aba).
4. [ ] Passe o mouse no botao: o tooltip mostra o nome do addon, a versao e as dicas (clique esquerdo, clique direito, arrastar). Tire o mouse: o tooltip some.
5. [ ] Arraste o botao em volta do minimapa: ele segue o mouse e fica na borda. Solte: a janela nao abre nem fecha por causa do arrasto. Faca `/reload`: ele continua no mesmo lugar.
6. [ ] Abra a lista de addons ao lado do minimapa (botao do Addon Compartment): "Terceira Idade Ativa - Guild Hub" aparece **com o icone**. Clique esquerdo abre/fecha a janela. Passe o mouse: o tooltip aparece. **Teste tambem o clique direito** e diga o que acontece (abre a aba Settings ou nao).
7. [ ] Aba Settings, painel **Minimap button**: desmarque "Show the minimap button": o botao some na hora. Marque de novo: ele volta. Faca `/reload` com ele desmarcado: continua escondido.
8. [ ] `/tia minimap off`, `/tia minimap on`, `/tia minimap reset` (depois de arrastar o botao): ele esconde, mostra e volta ao canto padrao. `/tia minimap` mostra a linha de status. `/tia minimap xyz` mostra a mensagem de opcao desconhecida.
9. [ ] Botao **Reset position** na aba Settings: o botao volta ao canto padrao.
10. [ ] `/tia diag`: copie as linhas **Minimap button** e **Minimap frame** na resposta.
11. [ ] Compare a distancia e o tamanho com os outros botoes do minimapa (por exemplo o de calendario ou rastreamento). Diga se fica sobreposto ou longe demais; se precisar, ajuste `radiusOffset` e `size` no `UI/Layout.lua`.
12. [ ] Em combate: o clique esquerdo abre e fecha a janela sem erro e sem mensagem de "acao bloqueada".

### 15.8 Offline checks run

`luac5.1 -p` and `luacheck TerceiraIdadeAtiva tests` are clean. `lua5.1 tests/run.lua`: 130 tests pass, 21 of them in `tests/test_minimap.lua`: default placement and mask, left and right click, tooltip, drag with the cursor scale, save and reload, the click guard after a drag, `/tia minimap on|off|reset`, a button hidden at login, the Settings tab toggle and reset button, older and hand-edited saved data, geometry helpers, a missing `Minimap` frame, a refused mask, a missing cursor function, the three compartment functions, the TOC lines (and the icon equal to the layout token), the diagnostic lines, and layout token validation. The fake client is a test double (see `tests/fakewow.lua`): it proves the addon logic, not the game's behaviour.

## 16. Black flat style, containment, Settings gear and profession detection

Sections 11 to 15 describe each phase as it was built; where they mention round buttons, eight tabs, a Settings tab, Overview quick links or typed-in-only professions, this section is the current behaviour.

### 16.1 Squared flat black style (tokens in `UI/Layout.lua`)

- Every frame (window, panels, buttons, edit boxes, dropdown lists, tabs, the alert and the recruit prompt) uses the same flat backdrop: square corners, a 1 pixel border (`style.borderSize`, 1 to 4) and `Interface\ChatFrame\ChatFrameBackground` as the plain white square tinted by the colour tokens. No Blizzard dialog, tooltip or button textures are used (a test scans the UI files for them).
- Palette: near-black backgrounds and panels (`background`, `panel`, `panelInset`, `tabIdle`, `tabHover`, `tabSelected`, `dropdownList`), dark grey borders (`panelBorder`), light grey text (`text`, `textMuted`, `textDisabled`) and one accent, a muted gold (`accent`, `accentDim`, `rowHover`). Hover brightens the fill and turns the border and label to the accent; selected uses `tabSelected` with an accent border; disabled dims the label and shows the reason in the tooltip. A test checks that the palette is dark, the states differ and the contrast is kept.
- **Minimap button:** square, light grey background (`backgroundColor`), grey border, and the icon is desaturated and tinted black (`iconDesaturate = true`, `iconColor = { 0, 0, 0, 1 }`) so it stays visible on the light tile. The addon-list (compartment) icon comes from the TOC and the game cannot tint it, so it keeps its own colours.
- Only `SetBackdrop` with `BackdropTemplate` is used (the frames already used it); `SetBackdrop` is guarded by the existing code path.
- Unverified in game: how `ChatFrameBackground` renders as a 1 pixel edge at every UI scale, the contrast on your monitor, and how a desaturated icon looks after tinting (a very dark icon can turn into a solid black tile).

### 16.2 Settings is a header button, not a tab

- The Settings page is opened by a **gear** button in the window header, left of the X, same size as the X (`spacing.headerButtonSize`, gap `headerButtonGap`, inset `windowButtonInset`). Click it to open Settings, click it again (or any tab) to go back to the tab you came from. The gear shows the selected state while Settings is open.
- Icon chain, each step guarded: the texture file in `header.settingsIcon` (default `Interface\WorldMap\GEAR_64GREY`), then the atlas `OptionsIcon-Brown` (checked with `C_Texture.GetAtlasInfo` and `SetAtlas`), then a gear drawn from small squares so there is always an icon. The tooltip title is "Configurações". `/tia diag` prints which source was used ("Settings button icon").
- `Layout.HeaderButtons()` computes the positions; the title text and the sync/access status are narrowed so they never run under the gear or the X (tests check that nothing overlaps and everything is inside the window).
- `/tia settings`, the minimap right-click and the compartment right-click open the same page (`Navigation.Show("settings")`). A `settings` entry in `tabs` of an older hand-edited `Layout.lua` is ignored. The `settings` page keeps its `alert` and `minimap` blocks.
- Unverified in game: that the texture file and the atlas exist on Forever (the drawn gear is the safety net) and how the gear looks next to the X.

### 16.3 Nothing exceeds the window

- Layout: `Layout.Plan` clamps every block to `Layout.PageBounds()` (left column gives way, widths and heights are cut), `Layout.MaxControlWidth()` limits every button, edit box and dropdown to the narrowest panel, and `Layout.FitTabWidths()` shrinks the tab row to the window. This fixed the Overview events panel, which used to start at x 425 with width 417 and cross the right edge.
- Text: titles, names and meta lines are single line (`Theme.SingleLine`: `SetWordWrap(false)`, `SetMaxLines(1)`); wrapped text with a fixed height is limited (`Theme.LimitLines`). Button and dropdown labels that do not fit are cut with `...` (`Theme.FitText`/`Theme.Truncate`, UTF-8 safe) and the full text goes into the tooltip. List rows on the Overview and dropdown rows show the full text in a tooltip when it is cut.
- Dropdown lists: `Dropdown.Fit` keeps the open list inside the main window (width limit, right-aligned when there is no room to the right, above or below the button, fewer rows when there is little room).
- Alert message: the frame is at most the screen size minus 20 px, clamped to the screen, and the font shrinks (not below 12) for a very long name. The recruit prompt cuts its title and limits its text to 3 lines.
- Unverified in game: `FontString:SetWordWrap`, `SetMaxLines`, `IsTruncated` and `SetFont` on Forever (each call is guarded, and the "..." cut also works from `GetStringWidth`), whether texts really stop at the panel edge, and dropdown placement near the window edge.

### 16.4 Overview: Quick links removed

The Quick links panel, its buttons, its `links` layout block and its tokens are gone. Its place is a **Notices** panel (block `notice`) that says "Nothing to report." or shows the one line the Overview already computed (warnings such as an unavailable sync). An old `links` block in a hand-edited `Layout.lua` is ignored.

### 16.5 Professions: automatic detection

The logged-in character's professions are read from the client and saved into that character's own record (`ns.db.professions`, id from character and profession; the SavedVariables file is account-wide, so the entry is identified by the character name), so the existing guild sync shares them with no change in the protocol.

| Item | Status | Evidence |
|---|---|---|
| `GetProfessions()` returns profession indexes and `GetProfessionInfo(index)` returns `name, icon, rank, maxRank, numSpells, spellOffset, skillLine` | **Verified in the Forever UI source** | `Camelot` ProfessionsBook, which calls both with this order |
| `C_SkillInfo.GetNumSkillLines()` and `C_SkillInfo.GetSkillLineInfo(index)` returning a table with `skillID`, `name`, `isHeader`, `rank`, `maxRank` | **Documented fields**, used only when `GetProfessions` is missing or fails | `SkillInfoDocumentation` |
| Events `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD`, `SKILL_LINES_CHANGED`, `TRADE_SKILL_LIST_UPDATE` | Each is registered separately through `pcall`, so an event the client does not know is skipped without an error. Which of them really fire on a skill gain in Forever is **unverified** | |
| The classic skill-line ids (171 Alchemy, 164 Blacksmithing, 333 Enchanting, 202 Engineering, 182 Herbalism, 165 Leatherworking, 186 Mining, 393 Skinning, 197 Tailoring) | **Unverified**; the English profession name is the fallback, and a name in another language with an unknown id is skipped (never guessed) | |

How it behaves:

- Order: `GetProfessions` first, then `C_SkillInfo`, each in `pcall` and after a nil check. Only the nine guild professions are saved (cooking, fishing and first aid are ignored).
- The record gets two optional fields: `maxSkill` and `source` (`"detected"` or `"manual"`). There is no schema bump: records without them are read as manual, validation defaults a missing or unknown `source` to manual, and older clients that run the same sync code drop the two fields they do not know. `source` is reported by the owner's own client, so an officer should treat it as a label, not as proof; the Verified flag still needs an officer.
- Writes happen only when the level, maximum or source changed; a change clears the Verified flag. Speciality and services are kept. A profession that is missing from a scan is **not** deleted (the list can be half loaded after login, and a wrong delete would spread to the guild); use **Remove mine** for that.
- The tab shows "Detectado automaticamente" for detected professions and "Manual" for anything typed in (with "(detecção indisponível)" or "(não detectada)" when that is why). The detected level and maximum cannot be typed over; speciality and services stay editable, and a profession the game does not report can still be entered by hand. **Detect now** re-reads the client. The list shows `skill/max` and Detectado, Manual or Verified.
- `/tia diag` prints "Profession APIs" and "Profession detection" (which API answered or why it is unavailable).
- The game gives no way to read another character's professions, so other characters' data is still whatever they send.

### 16.6 In-game checklist (new in this section)

Run `/console scriptErrors 1` first and copy any error text exactly.

1. [ ] `/reload`: no Lua error. The header shows the gear left of the X, same size, not touching the title text or the sync status. Hover shows "Configurações".
2. [ ] Click the gear: the Settings page opens and the gear is highlighted. Click it again: you are back on the previous tab. Open Settings, then click a tab: the tab opens. `/tia settings` and the minimap right-click also open Settings. Run `/tia diag` and copy "Settings button icon" (file, atlas or drawn).
3. [ ] Look at the whole UI on your normal UI scale: square corners, thin borders, black panels, one gold accent. Hover and select a tab, a button and a dropdown row; disable something (a member opening an officer action) and check the states are clear.
4. [ ] The minimap button is a square with a black icon on a light background and a grey border; drag it, click both buttons.
5. [ ] Open every tab at the default window size and, if you can, a smaller `window.width` (700): no button, field, list or text goes past a panel or the window edge; very long names (guild, character, announcement titles) end in "..." and the tooltip shows the full text. Open a dropdown at the right and bottom edge of the window: the list stays inside the window.
6. [ ] `/tia alert test` with a very long target name (or change `alert.format` to a long text): the message stays on screen.
7. [ ] Overview: no Quick links panel; the Notices panel says "Nothing to report." or shows a warning.
8. [ ] Professions: after login the tab shows your real professions and levels labelled "Detectado automaticamente". Train or skill up once and check the level changes without `/reload`; report which event updated it (`/tia debug on` helps). Open the tab for a profession you do not have: "Manual" and the fields are editable. Copy "Profession APIs" and "Profession detection" from `/tia diag`.
9. [ ] With a second guild member online: the officer sees your detected professions after the next sync, with the new maximum, labelled **Sincronizado** on their client (not as if they detected your skills).

### 16.7 Offline checks run

`lua5.1 tests/run.lua` and `luacheck TerceiraIdadeAtiva tests` are clean. Suites include `tests/test_bounds.lua`, `tests/test_professions.lua`, `tests/test_gossip.lua`, `tests/test_sync_transport.lua` `tests/test_layer.lua` and `tests/test_lfg.lua`. The fake client mocks the profession APIs and layer GUIDs; it proves the addon logic, not what Forever returns. There is no UI simulator in this repository; the **TIA Guild Hub UI Editor** canvas lives outside it and does not know the `style`, `header.settingsIcon`, `notice` and minimap icon tokens, so a `Layout.lua` it exports will drop them.

## 17. Layer tab (layer swap helper)

A **Layer** tab (between Announcements and Recruitment) shows which layer you are on, which layer other online members with the addon reported, and prepares a whisper to ask one of them for an invite. The tab is in Portuguese. Nothing in it sends chat by itself.

### 17.1 How the layer is detected

There is **no layer API** in the game. The addon uses the method layer addons use: the GUID of a creature (NPC or monster) contains the ID of the zone instance it was spawned in.

```
Creature-0-<serverID>-<instanceID>-<zoneUID>-<npcID>-<spawnUID>
```

- `UnitGUID` is read (in `pcall`, secret values skipped) for the **target** (`PLAYER_TARGET_CHANGED`), the **mouseover** unit (`UPDATE_MOUSEOVER_UNIT`) and every **nameplate** that appears (`NAME_PLATE_UNIT_ADDED`). Only `Creature` and `Vehicle` GUIDs count; players, pets and objects are ignored.
- The 5th field (`zoneUID`) is the layer ID. It is shown **raw** ("Layer ID 4021"). The addon does not turn it into "Layer 1/2/3": there is no reliable way to know how many layers a zone has or in which order, and IDs of **different zones cannot be compared** (each zone has its own IDs).
- A reading belongs to the zone it was taken in (key: `C_Map.GetBestMapForUnit("player")`, else the zone name from `GetRealZoneText`/`GetZoneText`). It is **cleared** on a zone change (`ZONE_CHANGED_NEW_AREA`, and also whenever the zone key no longer matches), a loading screen (`LOADING_SCREEN_ENABLED`, `PLAYER_ENTERING_WORLD`), inside an instance (`IsInInstance`, nothing is read there) and when you **join or leave a group** (`GROUP_JOINED`, `GROUP_LEFT`): the server may move you to the leader's layer. For 8 seconds after a group change readings are ignored ("Aguardando a troca de grupo") because the move happens a moment later.
- Until a creature is seen the tab says **"Layer desconhecido"**. With a reading it shows the ID, the zone, how old the reading is, where it came from (alvo, mouse, placa de nome) and how many different creatures confirmed it.
- A **different** ID replaces the current one only after it is seen on **two different creatures** (different `spawnUID`). One nameplate of a creature from the neighbouring zone, near a border, would otherwise flip the result. The pending ID is shown in the "Outro ID" row.

| Item | Status | Evidence |
|---|---|---|
| GUID field order `Type-0-serverID-instanceID-zoneUID-npcID-spawnUID` | **Field order verified in the Forever UI source**: Blizzard reads field 6 of a unit GUID as the npc id | `Blizzard_PTRFeedback_Tooltips.lua`, `select(6, strsplit("-", guid))`, `Gethe/wow-ui-source` branch `forever`, build 1.60.1.71309 |
| `zoneUID` differs per layer and stays the same within one layer of a zone | **Unverified on Forever.** It is how Classic Era layer addons work; Forever runs on the modern engine, where the same field identifies the zone shard | Community knowledge, not documented by Blizzard |
| `UnitGUID(unit)` | Documented; flagged `SecretWhenUnitIdentityRestricted`, so the addon skips secret values | `UnitDocumentation.lua` (forever) |
| `C_Map.GetBestMapForUnit("player")` | Documented ("only works for the player and party members") | `MapDocumentation.lua` |
| `GetRealZoneText()`, `GetZoneText()` | Documented | `ZoneScriptDocumentation.lua` |
| `IsInInstance()` returns `isInInstance, instanceType` | Documented | `InstanceDocumentation.lua` |
| Events `PLAYER_TARGET_CHANGED`, `UPDATE_MOUSEOVER_UNIT`, `NAME_PLATE_UNIT_ADDED`, `ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD`, `LOADING_SCREEN_ENABLED`, `GROUP_JOINED`, `GROUP_LEFT`, `CHAT_MSG_ADDON` | Documented. Each is registered through `pcall`, so an unknown event is skipped without an error | `UnitDocumentation`, `NamePlateManagerDocumentation`, `MapDocumentation`, `SystemDocumentation`, `LoadingScreenDocumentation`, `PartyInfoDocumentation`, `ChatInfoDocumentation` |
| `ChatFrameUtil.SendTellWithMessage(name, text)` opens the chat box with `/w name text` without sending | **Verified in the Forever UI source** (`Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua`). Fallbacks: `ChatFrameUtil.OpenChat("/w name text")`, then the deprecated `ChatFrame_OpenChat` alias | forever branch |
| Whisper to a name with a surname ("First Surname") through `/w` | **Unverified**; the Camelot friends list calls `ChatFrameUtil.SendTell(name)` with full names the same way | `Blizzard_FriendsFrame/Camelot/FriendsFrame.lua` |
| How long after joining a group the server moves you, and whether a loading screen appears | **Unverified**; the 8 second wait is a guess | |

### 17.2 Sharing with the guild

- Own addon-message prefix **`TIALYR`** on the **GUILD** channel (separate from guild data sync, so it does not touch `Communication/Sync.lua`). One message, never chunked:
  - `L1|S|<layer>|<instanceID>|<mapID>|<zone>|<readAt>|<level>|<class>|<flags>`: my state. `<layer>` is the raw ID, `?` (unknown) or `I` (in an instance); `<readAt>` is the server time of the reading; `<flags>` is `a` when "Aceito pedidos de layer" is on.
  - `L1|Q`: "send me yours".
- **Sending:** when the layer changes or is cleared, at most one state message every 15 seconds (changes in between are merged), a refresh every 10 minutes only while the layer is known, a query 10 to 15 seconds after login, and the **Atualizar** button (at most once a minute). Queries from several members are answered with one message. Nothing is sent while "Compartilhar meu layer" is off (switching it off sends one last "unknown" so the others stop showing the old ID), outside a guild, or while the game blocks addon messages.
- **Receiving:** only on `GUILD` with the `TIALYR` prefix; one message per sender every 3 seconds (the rest are dropped and counted); the sender must be in **your** guild roster; every field is checked (layer digits, numbers, level 0 to 100, known class file, zone length, flags); the class must match the roster; a reading time more than 5 minutes in the future is refused and one more than 2 hours old is shown as unknown. Level and class shown come from the **roster** when it has them. Members not heard from for 30 minutes are dropped; readings older than 10 minutes are marked "(antiga)".
- **Trust:** addon messages are not authentication. A member can send a wrong layer ID on purpose or by mistake; the tooltip of every row says "Enviado pelo addon do membro; não verificado pelo jogo". Only online members who run the addon appear.

### 17.3 The tab

- **Meu layer:** status ("Layer ID ...", "Layer desconhecido", "Em instância", "Aguardando a troca de grupo"), zone, age and source of the reading, pending or previous ID. The tooltip explains that the ID is raw.
- **Opções** (saved per computer in `settings.layer`, no schema change): "Compartilhar meu layer com a guilda" (on by default), "Aceito pedidos de layer" (off by default; you then show a green `*` next to your name), and the whisper text (up to 120 characters, colour codes and `|` removed).
- **Membros com o addon:** dropdown "Mostrar: Minha zona / Todas as zonas", **Atualizar**, a list (Nome, Nv, Layer, Zona, Leitura). In your zone, an ID **different from yours is amber** and the same ID is green; other zones are grey and never compared. Rows are sorted: different layer first, then same, then unknown. Below the list, "Por ID nesta zona" groups members by ID. Every row has a tooltip with the details.
- **Pedir invite:** for the selected member, opens the chat box with `/w Name <your message>`. You read it and press Enter; the addon never calls `SendChatMessage`. Disabled with no selection, for a member on your own layer or in an instance; the tooltip warns when the member did not tick "Aceito pedidos de layer".
- Layout tokens: page `layer` in `UI/Layout.lua` with blocks `status`, `options` and `members`.

### 17.4 Limits

- No reading without a creature nearby: in a city with only players around the layer stays unknown until you target or mouse over an NPC.
- The ID can be wrong for a moment near zone borders (that is why a change needs two creatures), and right after a group change.
- The game can move you to another layer without any event; the age of the reading is the only hint. Target or mouse over a creature again to refresh it.
- IDs are not layer numbers and mean nothing across zones.
- Members without the addon, offline members and members with sharing off are not shown.

### 17.5 In-game test checklist (layer)

Run `/console scriptErrors 1` first and copy any error text exactly. Two guild members with the addon are needed for steps 5 to 9.

1. [ ] `/reload`, open `/tia`: the **Layer** tab is there, all tab labels fit, no Lua error. The tab says "Layer desconhecido".
2. [ ] Target an NPC or monster: "Layer ID <número>" appears with zone, "agora (alvo, 1 criatura)". Mouse over other creatures: the creature count grows. Copy the ID. Target a player: nothing changes.
3. [ ] Wait two minutes with the tab open: the age goes up ("há 2 min").
4. [ ] Run `/run local g=UnitGUID("target") print(g)` on a creature and check that the 5th field is the ID shown. Repeat in the same zone after a known layer change (for example after joining a friend on another layer): **the ID must change**. Report if it does not.
5. [ ] Ride into another zone: the reading is cleared ("nenhuma desde troca de zona"), then a creature gives a new ID. Enter a dungeon: "Em instância"; leave: unknown until a creature is seen.
6. [ ] Second member in the same zone on another layer: within about 20 seconds both lists show each other, the other ID in **amber**, and "Por ID nesta zona" shows two groups. Same layer: green, one group.
7. [ ] Select the member on the other layer and click **Pedir invite**: the chat box opens with `/w Name Surname <mensagem>` and is **not sent**. Press Enter yourself and check the whisper arrives (this checks names with a surname). Change the message in Opções, Salvar, and try again.
8. [ ] Have the other member invite you: right after joining the tab says "Aguardando a troca de grupo", then unknown; target a creature: the ID should now be the inviter's. Note how many seconds the move took.
9. [ ] Tick "Aceito pedidos de layer" on one client: the other sees a green `*` and the tooltip says "Aceita pedidos de layer". Untick "Compartilhar meu layer": the other client shows your layer as "desconhecido".
10. [ ] "Mostrar: Todas as zonas" with members in different zones: they appear in grey, with their own IDs, never amber.
11. [ ] **Atualizar** twice in a row: the second click says to wait.

### 17.6 Offline checks run

`lua5.1 tests/run.lua` (193 tests) and `luacheck TerceiraIdadeAtiva tests` are clean. New suite `tests/test_layer.lua` (11 tests): GUID parsing (creature, vehicle, player, pet, object, zone 0, malformed, secret), unknown state, readings from target, mouseover and nameplates, age, the two-creature rule, clearing on zone change (with and without the event), loading screens, group join and leave with the settle time, instances, missing zone APIs, two clients exchanging layers with roster level and class, grouping, other zones, rate limits for sending and receiving, the query cooldown and single answer, roster and format validation, sharing off, the invite whisper with its two fallbacks and no chat API, the whisper text limits, and the tab (unknown text, amber highlight, invite button states, age tick, dropdown and opt-in). GUIDs, zones and the chat functions are mocks shaped like the Forever documentation; the tests prove the addon logic, not that Forever's creature GUIDs change per layer.


## 18. LFG tab (guild group finder)

A tab where guild members post "looking for more" (LFM: I have a group, I need these roles) or "looking for group" (LFG: I can play these roles), and other members answer with **I'm interested**. It runs on the existing guild sync (`Communication/Sync.lua`, prefix `TIAGH`, `GUILD` channel only); it does not depend on the gossip sync PR.

### 18.1 What it does

- **Post:** mode (LFM/LFG), activity (category Dungeon, Raid, Quest or Other, then a dungeon or raid from `Data/Activities.lua`), roles (Tank, Healer, DPS), level range, spots (1 to 39), a short note (80 characters) and a duration (15 minutes to 4 hours, default 30; the last choice is remembered in `settings.lfg.durationMinutes`). Picking a dungeon or raid fills in its suggested level range and spots.
- **Expiry:** a post disappears by itself at its expiry time on every client, with no message needed. Expired posts and interests are deleted from saved data every minute and on login, are never relayed, and a late copy of an expired post is dropped. The owner can also **Close post** (a status change that syncs).
- **List:** active guild posts, with filters for activity or category (Show), role (Role) and **Fits my level** (your `UnitLevel` inside the post's range). Your own open posts are always listed. Owners not online are marked "(offline)", owners missing from the roster "(not in roster)". Long text ends in "..." and the row tooltip shows everything.
- **I'm interested:** pick the role you would play (LFM posts only offer the roles the post wants) and click. This saves an interest record that syncs to the guild; the owner sees it in the **Interested** list and gets one local chat line ("X is interested in your post ..."; `/tia lfg notify off` turns it off). **Withdraw** takes it back. Interests expire with the post.
- **Owner actions, on click only:** select an interested member, then **Invite** (calls `C_PartyInfo.InviteUnit`, or an `InviteUnit` global if that is all the client has, after `C_PartyInfo.CanInvite`, all through `pcall`) or **Whisper** (opens the chat box with `/w Name` and a prepared Portuguese text; **you press Enter**). Members get a **Whisper owner** button the same way. The addon never calls `SendChatMessage`.
- `/tia lfg` opens the tab; `/tia lfg notify on|off`. `/tia diag` prints which invite and whisper functions the client has.

### 18.2 Trust and where data comes from

Addon messages are not authentication. What the addon enforces, for local edits and received records alike (`Database/Collections.lua`):

- the sender must be in your guild roster (existing sync rule);
- a post must be owned by its sender, and only its owner can change or close it; an interest must be in its sender's own name;
- at most 3 open posts per owner, a 20 second cooldown between posts and 3 seconds between interest clicks; the sync's per-sender rate limit applies on top;
- records carry a format version `v` (currently 1); a record from a newer addon version is refused with "update the addon";
- values are whitelisted and bounded (`Database/Validation.lua`: `LFGPost`, `LFGInterest`).

On screen, **class, level and online state come from your guild roster** (game data). If the roster has no entry, the level and class the member's addon reported are shown with a `*` ("self-reported"). Activity, roles, levels, spots and note are typed by the poster and labelled as such. The dungeon and raid list and their level ranges are local suggestions (Classic Era values), not read from the game.

### 18.3 Storage

New tables `lfg.posts`, `lfg.interests` and `settings.lfg` are added by the normal default merge. **No schema bump** (still 2); an older addon version ignores the new tables. Tested with a schema 2 file that has no LFG keys.

### 18.4 API evidence and what is not verified

Checked against the Forever 1.60.1 interface sources (Gethe/wow-ui-source and Ketho/BlizzardInterfaceResources, `forever` branches):

| API | Evidence | Use |
| --- | --- | --- |
| `C_PartyInfo.InviteUnit(name)`, `C_PartyInfo.CanInvite()` | listed in the Forever API docs | Invite button |
| global `InviteUnit` | not in the Forever global API list | fallback only, if present |
| `ChatFrameUtil.SendTellWithMessage(name, text)` | Forever FrameXML; opens the chat box with the text, does not send | Whisper buttons |
| `ChatFrame_OpenChat` | Forever deprecated chat shims | fallback |
| `C_ChatInfo.SendAddonMessage` | already used by the sync | posts and interests |

Not verified in game:

- Whether `C_PartyInfo.InviteUnit` accepts Forever's "First Surname" names (with a space), and whether it needs a hardware click (it is only called from a click, so it should be fine).
- Whether `/w First Surname text` targets the right character, and how `SendTellWithMessage` behaves with such names.
- Whether `C_PartyInfo.CanInvite` answers correctly when you are in a group but not the leader.
- Whether the dungeon and raid list and level ranges match Forever's content and level cap (60 assumed).
- Real addon-message throttling with many posts; the per-sender limits are guesses.
- Rendering: truncation and fit of the list, detail panel and editor at your UI scale.
- `UnitLevel("player")` and `UnitClass` values used in the interest record.

### 18.5 Limits

- Only the owner relays their posts and interests are relayed only by the interested member, so a post is seen only by members online at the same time as its owner (or who log in while the owner is still online).
- A closed or expired post cannot be reopened; post again.
- Interest is a signal, not a reservation: the owner still invites.

### 18.6 In-game test checklist (LFG)

Run `/console scriptErrors 1` first and copy any error text exactly. Two guild members online with this version are needed for steps 3 to 8.

1. [ ] `/reload`: no Lua error. The **LFG** tab is between Events and Announcements. `/tia lfg` opens it. `/tia diag`: copy the "LFG invite and whisper APIs" line.
2. [ ] **New post**: choose Dungeon, The Deadmines (levels 17 to 26 and 4 spots appear), Tank and Healer, a note, 15 min, **Post**. The detail shows the post with "expires in" counting down.
3. [ ] The second character sees the post within about a minute, with correct activity, levels, roles, spots, note and owner.
4. [ ] Filters on the second character: Show (Dungeons, The Deadmines, Raids), Role (DPS hides it), **Fits my level** (try a character outside 17 to 26).
5. [ ] Second character: select the post, choose a role, **I'm interested**. The owner gets one chat line and sees the name, class, level and role in **Interested**. Check class and level are right.
6. [ ] Owner: select the member, **Invite**. Report whether the invite arrives and what the feedback says. Repeat while in a group but not leader.
7. [ ] Owner: **Whisper**: the chat box opens with `/w Name` and the text; nothing is sent until you press Enter. Check the whisper reaches the right character (name with surname). Second character: **Whisper owner** the same way.
8. [ ] Second character **Withdraw**: gone from the owner's list. Owner **Close post**: gone for both.
9. [ ] Post again, wait out the 15 minutes: the post disappears on both clients without a click.
10. [ ] Post 3 times (20 seconds apart); the 4th is refused. A long note and a long name end in "..." with the full text in the tooltip; nothing crosses the panel edges.
11. [ ] `/reload` while a post is open: it is still there, and the duration you chose is the default.

### 18.7 Offline checks run

`lua5.1 tests/run.lua` (202 tests) and `luacheck .` are clean. New suite `tests/test_lfg.lua`: sync of posts and interests, the owner's notice, withdraw, interest rules, owner-only close and a forged close, expiry and pruning with a late expired copy, catch-up after login, forged owner, a sender outside the roster, a forged interest, newer record version, cooldowns and the open-post cap (local and received), validation bounds, filters, invite (C_PartyInfo, global fallback, CanInvite false, a raising call, no API), whisper (ChatFrameUtil, ChatFrame_OpenChat fallback with escape codes removed, no API, nothing sent), a schema 2 file without LFG tables, reload of posts and the duration setting, `/tia lfg`, and the tab driven by clicks and dropdowns. The fake client mocks the party and chat functions with the signatures above; it proves the addon's logic, not what Forever does.
