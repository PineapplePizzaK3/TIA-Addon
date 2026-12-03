# Terceira Idade Ativa - Guild Hub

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
