# CS2 Smoke AMXX CS 1.6 v1.23b — author skuny

Server-side AMX Mod X plugin for Counter-Strike 1.6 / GoldSrc. This release preserves the locally approved V23b visual prototype (public release v1.23b), adds a clean configuration interface and release access controls. It recreates the feel of responsive smoke through downloadable sprites; it is not a Source 2 volumetric renderer.

## Requirements

- Counter-Strike 1.6 GoldSrc server (HLDS/listen server or compatible server installation); normal CS 1.6 client.
- Metamod installed and loading AMX Mod X. Install the AMX Mod X base **and Counter-Strike addon** for your server OS. See https://www.amxmodx.org/doc/source/installation/manual.htm.
- AMX Mod X **1.8.2, 1.9 or 1.10**; use the matching bytecode supplied. No ReAPI, YaPB, custom client, custom launcher, or modified weapon logic is required. Module list: `engine`, `fakemeta`, `cstrike`, `hamsandwich` in `addons/amxmodx/configs/modules.ini` (merge/enable, do not replace your file).
- The seven provided `.spr` assets must be available at their exact `cstrike/sprites/` paths. Allow player downloads; if you use FastDL, copy the same sprites into the web server's `cstrike/sprites/` directory and preserve case/paths. AMXX precaches them. The old slice asset is still precached even when its experimental setting is disabled.
- Administrators who change settings need AMXX `l` (ADMIN_RCON). Server console/RCON works too. No change to real-world weapons or physical behavior is made.

## Install (clean server or upgrade)

1. Back up your existing smoke plugin, config and sprites. Disable **any older responsive smoke plugin**, and other plugins that replace smoke. Do not load two copies.
2. Copy the contents of `cstrike/` into your server's `cstrike/` directory, preserving the folders. Do not replace your other plugins/configs.
3. The included `cstrike/addons/amxmodx/plugins/responsive_smoke.amxx` is the AMXX **1.10** build. For AMXX 1.9 or 1.8.2, copy the corresponding `compiled/<version>/responsive_smoke.amxx` over that file. Only one binary is enabled. Source is `addons/amxmodx/scripting/responsive_smoke.sma`.
4. `configs/plugins-responsive_smoke.ini` is the single plugin-list entry. If your install does not load supplemental `plugins-*.ini` files, add `responsive_smoke.amxx` once to your existing `plugins.ini`, and remove the supplemental list to avoid duplication. Module names are in `MODULES_REQUIRED.txt`.
5. Add `exec addons/amxmodx/configs/responsive_smoke.cfg` to your existing `addons/amxmodx/configs/amxx.cfg`. The compiled defaults match this supplied config. For listen servers with custom profiles, use the corresponding profile's startup config. Do not reuse retired prototype CVar names; see migration below.
6. Start a new map/server process. Players testing upgrades should fully close/reopen CS 1.6 to clear accumulated old sprite textures. In server console, run `amxx plugins` and `amxx modules`, confirm the plugin is running and required modules loaded. `amx_smoke_stats` displays counters and budgets.
7. Test privately before using on a public server: first purchase/rebuy, HE center/edge, single shot/burst from inside/edge/outside, two overlapping smokes, texture-heavy map rotation, and high-player load.

## Simple settings (flag l)

```
amx_smoke_set amx_smoke_duration 21
amx_smoke_set amx_smoke_he_disperse 0
amx_smoke_set amx_smoke_buy_limit 1
amx_smoke_set amx_smoke_bullets 1
amx_smoke_set amx_smoke_overlap 1
```

Use `amx_smoke_set <setting>` to read a value. You can use the AMXX `amx_cvar` command if you have RCON access, or direct server console/RCON. All 47 smoke CVars are registered with `FCVAR_PROTECTED` so the standard AMXX admin command checks the RCON flag. All plugin admin commands are registered `ADMIN_RCON`. If an upgraded server's `cmdaccess.ini` overrides them, use the lines in `CMDACCESS_EXAMPLE.txt` (merge, do not replace the file). The custom setter also checks flag `l` internally, accepts numeric input and only whitelisted smoke CVars. Persist settings by editing the supplied `.cfg`; changes to geometry/duration apply to newly spawned clouds; map reload clears active clouds.

For completely ordinary smoke, set both `amx_smoke_enable 0` and `amx_smoke_buy_limit 0`, then change map. Gun-generated cutouts and HE dispersion are independently switchable. The one-smoke limit is per round, not per map; other equipment is not restricted. The standard AMXX menu hooks and direct equipment-menu fallback are included, but 1.8.2 does not expose every newer purchase forward; verify all purchase paths on your server.

## Stacking and performance

- Default: 32 logical smoke sources, max 64 requested puffs per isolated cloud, 144 physical smoke puffs across the server, up to 72 per viewer. At over 16 connected players the default per-viewer cap is reduced to 64 at 32 players. These are renderer/network budgets, not promises of a constant FPS.
- Exact-coincident clouds (within 12 game units, valid wall-clear connection) reuse existing puff rendering and extend it. Offset overlapping sources share nearby cells instead of multiplying density, and add coverage where necessary. With many disjoint clouds the allocation is reduced under pressure. Disabling overlap sharing retains the limits but can increase duplicate rendering.
- A stock client uses layered sprites, not true density volumes. Some angles/rapid distinct openings still cannot be represented perfectly; multiple arbitrary holes on one sprite are not guaranteed. Keep wall clipping enabled. Seven atlases, 1,455 total smoke texture frames including the small disabled band asset; repeated upgrades in the same client process can hit MAX_GLTEXTURES on texture-heavy maps. Fully restart for fresh tests. Do not raise caps until load testing shows headroom.

## Builds and verification

The source compiled successfully with the official AMXX 1.8.2 Windows bundle (compiler banner 1.8.1-300), 1.9.0.5303, and local 1.10.0.5487. The bytecode is platform-independent for matching AMXX runtimes. See `QA/BUILD_REPORT.md` and `QA/compile_*.log`. This is compiler compatibility, not a guarantee of all historical AMX/AMXX releases or live behavior on each runtime. V23b was tested by the owner locally (smoke visuals, buy restriction, HE interaction); the release packaging and new settings defaults were reviewed and compiled. The final release binary has not been independently run on all three engines. Prior one-client stress testing of an older build is not full 32-client verification. Do not deploy publicly without the final private performance/map-rotation check.

## Files

- `cstrike/`: install-ready tree; default 1.10 binary, editable Pawn `.sma`, config and all required sprite files.
- `compiled/`: alternative matching-version `.amxx` binaries.
- `CVARS.md`: all 47 settings; main controls first.
- `MODULES_REQUIRED.txt`, `CMDACCESS_EXAMPLE.txt`: merge-only examples.
- `QA/`: compile logs, build notes and SHA256 manifest.

Prototype visual/gameplay behavior only; the game firearm and grenade damage systems are unchanged. Final visual acceptance is yours.

## License

Plugin source is licensed under GNU GPL version 3 (GPL-3.0-only); see `LICENSE`. Author: skuny. Custom sprite assets are bundled for use with the plugin.
