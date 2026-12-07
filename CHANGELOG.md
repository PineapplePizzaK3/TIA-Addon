# Terceira Idade Ativa - Guild Hub

## Unreleased (layer tab)

- New **Layer** tab: your layer ID read from creature GUIDs (target, mouseover, nameplates; 5th GUID field, shown raw, never "Layer 1/2/3"), with zone, age and source of the reading. "Layer desconhecido" until a creature is seen; cleared on zone change, loading screen, instance and group join/leave (8 s settle). A new ID needs two different creatures.
- Members with the addon share their layer over the GUILD channel on a separate prefix `TIALYR` (layer ID, zone, reading time, level, class, opt-in flag), rate limited both ways and checked against the local roster. The list shows members in your zone (or all zones) with the other layer highlighted, grouped by ID.
- **Pedir invite** opens the chat box with `/w Name <message>` (configurable); nothing is sent automatically. Optional "Aceito pedidos de layer" opt-in. Settings in `settings.layer` (no schema change).
- Offline suite `tests/test_layer.lua`; luacheck clean. Not tested in game: whether Forever's creature GUIDs change per layer is unverified, see README section 17.

## Unreleased (guild sync fix: Forever restricted flag + name matching)

- **Root cause of "nothing syncs" on main:** `Sync.IsRestricted()` treated `C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()` as a hard block. On Forever that flag stays **true in the open world** while `SendAddonMessage` still returns Success (KingsGambit self-check). The send queue never transmitted. Fix: gate only on `InChatMessagingLockdown`; trust the send result for real lockdowns.
- **Forever name matching:** `Util.NormalizeName` no longer strips the last `-Segment` as a realm (that deleted surnames like `Coreander-Shoeberry`). Hyphens/spaces/underscores become tokens; a trailing numeric/realm label is dropped when present.
- **Diagnostics:** `/tia sync status` and `/tia sync debug [on|off]` log prefix registration, last send/recv, peers, rejections and traffic.
- Prefix registered on `ADDON_LOADED` as well as login; `InvalidPrefix` re-registers and retries. Channel compare accepts any letter-case of `GUILD`.
- New suite `tests/test_sync_transport.lua`.

## Unreleased (guild data sync: gossip + honest origin)

- **Member-owned gossip:** professions, member extras and live event registrations already stored on a peer are retransmitted when the owner is offline (rate-limited INV/REQ/DATA). Officer-only data still needs an officer online. Tombstones are not gossiped by random members.
- **Honest origin labels:** each client stamps received copies with local-only `syncedFrom` / `syncedAt` (stripped before send). Professions UI shows Detectado automaticamente, Manual, or Sincronizado de outro membro. Addon messages remain unauthenticated.
- **HELLO triggers:** login, `PLAYER_ENTERING_WORLD` (1/min gap), newly seen addon peer (same gap), periodic 15 min, and `/tia sync` / Sync now.
- **No schema bump** (still schema 2). Upgrade and reload keep SavedVariables; migration 1→2 still preserves professions and member extras.
- New offline suite `tests/test_gossip.lua`. `lua5.1 tests/run.lua` and `luacheck` clean. In-game checklist: README section 12.7 E.

## Unreleased (LFG tab)

- **New LFG tab** for guild members: LFM/LFG posts with activity (local Classic Era dungeon and raid list in `Data/Activities.lua`, plus Quest and Other), roles, level range, spots, a short note and a duration (default 30 minutes, configurable). Posts expire by themselves; the owner can close them.
- List of active guild posts with Show (activity or category), Role and **Fits my level** filters, built with the shared dropdowns and flat black style; long text is cut with "..." and shown in full in tooltips.
- **I'm interested** syncs an interest record to the owner, who sees name, class, level (from the roster; self-reported values marked) and role, and gets one local chat notice (`/tia lfg notify off`). The owner invites with a click (`C_PartyInfo.InviteUnit` through `pcall`) or opens a prepared whisper in the chat box (`ChatFrameUtil.SendTellWithMessage`); nothing is ever sent automatically.
- Uses the existing guild sync: roster check, owner-only edits, record version `v`, a 3 open posts cap and cooldowns, expired records pruned and never relayed. New saved tables `lfg` and `settings.lfg`; no schema bump.
- `/tia lfg`, `/tia lfg notify on|off`; `/tia diag` prints the invite and whisper API state.
- 20 new offline tests (202 in total); luacheck clean. Not tested in game: see README section 18.

## Unreleased (black flat style, Settings gear, professions detection)

- **Squared flat black style.** Square corners, 1 pixel borders (`style.borderSize`), a plain flat backdrop and a black palette with one muted gold accent for every frame; no Blizzard decorative textures. Clear idle, hover, selected and disabled states. All of it comes from the tokens in `UI/Layout.lua`, validated in `UI/LayoutEngine.lua`.
- **Minimap button** is a square with a black icon (`minimap.iconColor`, `iconDesaturate`) on a light background and grey border; the round mask is gone.
- **Nothing exceeds the window.** `Layout.Plan` clamps blocks to the page, controls are limited to the narrowest panel, tab widths are fitted to the window, titles and names are single line and cut with "..." (full text in a tooltip), dropdown lists stay inside the window (`Dropdown.Fit`), the alert is clamped to the screen and shrinks its font. Fixed the Overview events panel crossing the right edge and the Professions form overflowing its panel.
- **Overview:** the Quick links panel and its tokens are removed; a Notices panel replaces it.
- **Settings is no longer a tab.** A gear button left of the X in the header opens the Settings page; a second click or any tab goes back. The gear uses a texture file (`header.settingsIcon`), then an atlas, then a drawn gear. `/tia settings`, the minimap right-click and the compartment open the same page. Seven tabs remain (eight with the LFG tab).
- **Professions are detected automatically** from `GetProfessions`/`GetProfessionInfo` (then `C_SkillInfo`), all through `pcall`, on login, entering the world, `SKILL_LINES_CHANGED` and `TRADE_SKILL_LIST_UPDATE`. Records gain optional `maxSkill` and `source` fields (no schema bump; old records read as manual). The tab labels "Detectado automaticamente" or "Manual"; manual entry stays as a fallback and for speciality and services. Nothing is deleted automatically. A **Detect now** button re-reads the client.
- `/tia diag` prints the Settings icon source and the profession API state.
- 34 new offline tests (182 in total); luacheck clean. Not tested in game: see README section 16.

## Unreleased (minimap quick access)

- The addon now has an icon and a tooltip in the minimap addon list (Addon Compartment): TOC `IconTexture`, `AddonCompartmentFuncOnEnter` and `AddonCompartmentFuncOnLeave` next to the existing click function. Left-click toggles the window; right-click opens the Settings tab (right-click on the list entry is untested).
- New native round minimap button, built without libraries: left-click toggles the window, right-click opens the Settings tab, drag it around the minimap (position saved), tooltip with name, version and hints. Every game call is guarded.
- New **Minimap button** panel in the Settings tab (show/hide, reset position) and `/tia minimap [on|off|reset]`. Settings live in `settings.minimap` (no schema change).
- `UI/Layout.lua` has a new `minimap` section (size, icon, border, default angle and distance, strata, colours) validated by `UI/LayoutEngine.lua`; the Settings page gained a `minimap` block.
- `/tia diag` prints the minimap button and compartment status. New `MainWindow.OpenTab(key)`. 21 new offline tests; not yet tested in game, see README section 15.

## Unreleased (dropdown buttons)

- Every control that cycled through options on each click is now a dropdown button with a list: Members (Class, Rank, Sort), Professions (Show, Profession), Events (Role), Announcements (Priority), Recruitment (Channel, Every, Max, Order, Lang), Administration (Officers) and Settings (Sound, Volume, cooldown, duration, quiet areas). Saved values and filter/sort logic are unchanged.
- New `UI/Dropdown.lua`: themed list under the button with selected mark, hover highlight, scrolling for long lists, one list open at a time, closes on a click elsewhere, Escape (only the list), a choice, a tab change or window close. Built from plain frames (no Blizzard dropdown or menu API). `Forms.CreateCycle` is removed.
- `UI/Layout.lua` has a new `dropdown` section (row height, max rows, minimum width, padding, strata) and a `colors.dropdownList` colour, validated by `UI/LayoutEngine.lua`.
- A few button widths and labels changed to fit the arrow (Members Class, Announcements Priority, Recruitment Every/Order, Professions "Profession" label, Settings cooldown label).
- Not yet tested in game; see README sections 13.5 to 13.7 for what is unverified (Escape handling, mouse wheel, text fit).

## Unreleased (enemy target alert)

- New alert when a hostile player starts targeting you: a large fading message with the player's name and level (`ALERTA: Name (Nv 58) está te targetando!`, `Nv ??` when unknown) plus a warning sound. Per-player cooldown, one sound per second, quiet during loading screens, while dead and in sanctuaries. Secret values and API errors are guarded; nothing is sent to chat. Not yet tested in game; see README section 14 for what is unverified.
- New **Settings** tab (on/off, sound, sound and volume channel, cooldown, duration, quiet areas, test button) and `/tia alert [test|on|off]`. Settings live in `settings.alert` (no schema change).
- `UI/Layout.lua` has a new `alert` section (position, size, colours, fades, text) and a `settings` page, validated by `UI/LayoutEngine.lua`. Tab buttons got a smaller minimum width and the Overview quick links are narrower so eight tabs fit.
- `/tia diag` prints the alert status and the area-type APIs.

## Unreleased (configurable UI layout)

- New `UI/Layout.lua` settings file: theme colours, text colours, fonts and sizes, spacing, window size, tab order/labels/visibility and the blocks of each tab. `UI/LayoutEngine.lua` validates it over built-in defaults and arranges the blocks. The shipped file keeps the layout unchanged.

## Unreleased (Phases 3 to 7)

Guild data, sync, events, announcements, recruitment helper and administration. Not yet tested in game.

- Schema 2 with validation, tombstones and a migration from schema 1. Guild data lives in collections with last-writer-wins merging.
- Members tab: game roster with search, filters and sorting, plus member-entered extras. Professions tab: member-entered entries with officer verification.
- Sync over `C_ChatInfo.SendAddonMessage` on GUILD (prefix `TIAGH`): digests, requests, chunking, pacing, de-duplication and shared answers. Receivers decide who is an officer from their own roster, never from the message. `/tia sync` and a live header status. Offline members catch up at their next login.
- Announcements (priority, expiry) and events with role-based sign-ups, capacity, cancel and officer removal; Overview shows both.
- Recruitment helper: EN/PT templates with rotation, channel discovery, interval and hourly caps, single sending officer, reminder prompt. Posting needs a click; there is no automatic sending.
- Administration: sync controls, officer rank limit (guild master), stored data counts, rejected records, diagnostics.
- Offline test suite in `tests/` (`lua5.1 tests/run.lua`), excluded from the package.

## Phase 2 (unreleased)

Main interface. Not yet tested in game.

- Full header: logo placeholder, guild name, character in class colour with rank, sync status placeholder, officer/member badge.
- Seven navigable tabs with a dark and gold theme and reusable UI components.
- Placeholder pages with honest empty states for every module; Overview shows guild name, member count, online count and rank from the game.
- Officer-only controls on Recruitment and Administration; members see a locked message.
- No data storage, roster directory, sync or recruitment sending yet (later phases).

## v0.1.0

First release, published by tagging `v0.1.0` on GitHub (CurseForge automatic packaging). Phase 1 (foundation). Not yet tested in game.

- `/tia` (also `/terceira`) opens the themed main window with tab placeholders.
- Saved data with schema version, defaults and migrations.
- `/tia diag` prints client and API diagnostics; `/tia ping` tests guild addon messages.
- `/tia version` shows the addon version, data schema and client interface.
