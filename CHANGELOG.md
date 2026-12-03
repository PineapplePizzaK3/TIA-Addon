# Terceira Idade Ativa - Guild Hub

## Unreleased (Phase 2)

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
