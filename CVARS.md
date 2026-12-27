# CS2 Smoke v1.23b — 47 settings

`amx_smoke_set <name> [numeric value]`, server console/RCON, or admin `amx_cvar` (flag `l`). The config file contains the same defaults. The main controls are first. Values are game-only visual settings, not real-world weapon or explosive parameters.

## Everyday controls

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_enable` | `1` | 0/1 | Enable custom smoke rendering; 0 leaves ordinary game smoke for new throws. |
| `amx_smoke_duration` | `21` | 3–60 sec | Smoke lifetime, in seconds, for newly formed clouds. |
| `amx_smoke_bullets` | `1` | 0/1 | Enable or disable the visual response to in-game gunfire. |
| `amx_smoke_he_disperse` | `1` | 0/1 | Enable or disable HE interaction with smoke. |
| `amx_smoke_buy_limit` | `1` | 0/1 | One smoke acquisition/use per player per round; 0 disables this restriction. |
| `amx_smoke_overlap` | `1` | 0/1; keep 1 for performance | Share overlapping visual cells; coincident smokes reuse one render and extend duration. |
| `amx_smoke_he_permanent` | `1` | 0/1 | Keep HE-cleared opacity removed until that smoke expires. 0 restores temporary clear + refill. |
| `amx_smoke_he_center_clear` | `1` | 0/1 | Allow a very central HE to clear the entire existing smoke. Only active with permanent clearing and nearly full HE strength. |

## Bullet visual timing

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_hole_radius` | `9` | 4–120 accepted; keep near 9 | Base localized cutout size in GoldSrc game units; individual sprite and view-size caps still apply. |
| `amx_smoke_hole_strength` | `1` | 0–1 | Amount of visual clearing for each in-game shot. |
| `amx_smoke_hole_hold` | `0.45` | 0–10 sec; recommended 0.45 | Time an opening stays open after its last nearby shot. |
| `amx_smoke_hole_refill` | `0.95` | 0.05–5 sec; recommended 0.95 | Gradual refill time after the hold. |
| `amx_smoke_inside_mask` | `1` | 0/1; keep 1 | Use the smaller interior/edge mask selection. |
| `amx_smoke_close_fine` | `1` | 0/1 | Use fine-position close mask when the normal mask misses and the width cap permits it. |
| `amx_smoke_visual_pulse` | `1` | 0/1 | Cosmetic exterior ripple around the opening. |
| `amx_smoke_mask` | `1` | 0/1; keep 1 | Use localized sprite-frame cutouts. 0 selects legacy whole-cell clearing, not gunfire disable. |

## HE visual dispersion

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_he_radius` | `125` | 10–400 accepted; recommended 125 | Baseline local HE smoke-visual clearing radius in game units; center-weighted behavior can clear more. |
| `amx_smoke_he_strength` | `1` | 0–1 | Amount of visual clearing on affected cells. 0 is no clearing. |

## Cloud size and environment

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_radius` | `176` | 60–200 | Target cloud radius in game units. |
| `amx_smoke_height` | `144` | 96–192 | Target maximum cloud height in game units. |
| `amx_smoke_expand_time` | `1.45` | 0.2–5 sec | Cloud buildup animation time. |
| `amx_smoke_cell` | `46` | 24–64; keep 46 | Spacing between smoke cells in game units. Lower means denser placement. |
| `amx_smoke_size` | `103` | 50–400 accepted; keep 103 | Base sprite size percent. |
| `amx_smoke_wallclip` | `1` | 0/1; keep 1 | Stop smoke placement at solid world geometry. |
| `amx_smoke_wall_margin` | `2` | 1–12 | Safety margin from wall geometry, in game units. |
| `amx_smoke_settle` | `1` | 0/1 | Wait for supported resting position before deployment. |
| `amx_smoke_settle_timeout` | `5` | 2–6 sec | Maximum supported-landing wait before fallback. |
| `amx_smoke_first_ground` | `1` | 0/1 | Use supported first-ground settling behavior for smoke grenades. |
| `amx_smoke_drift` | `0` | 0–20; keep 0 | Cosmetic drift amount, only active when wall clipping is disabled. |

## Performance and budgets

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_puffs_per_cloud` | `64` | 16–64; default 64 | Requested visual cells per isolated cloud, before quality and budget pressure. |
| `amx_smoke_global_budget` | `144` | 48–192 accepted; keep 144 or lower | Global physical smoke-puff budget. |
| `amx_smoke_max_clouds` | `32` | 1–32; hard limit 32 | Maximum logical simultaneous smoke sources. |
| `amx_smoke_view_cap` | `72` | 32–80 accepted; keep 72 or lower | Per-viewer puff packet cap, further reduced above 16 connected players. |
| `amx_smoke_quality` | `1.0` | 1.0 default; reduce to 0.75 for lower detail | Puff-count multiplier, subject to per-cloud and global budgets. |

## Advanced artwork and placement (leave at defaults)

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_core_puffs` | `1` | 0/1 | Fill available interior coverage cells. |
| `amx_smoke_wall_strip` | `1` | 0/1 | Reuse cells for wall-adjacent seam coverage. |
| `amx_smoke_floor_tier` | `1` | 0/1 | Use the near-floor puff tier. |
| `amx_smoke_outer_sprite` | `1` | 0/1 | Enable outer-layer sprite selection (shared unified artwork in this release). |
| `amx_smoke_mature_blend` | `1` | 0/1 | Blend outer puff appearance after buildup. |
| `amx_smoke_upper_outer` | `1` | 0/1 | Apply outer-layer artwork selection to top/perimeter puffs. |
| `amx_smoke_wall_join` | `1` | 0/1 | Enable wall-adjacent coverage adjustments. |
| `amx_smoke_organic_exterior` | `1` | 0/1 | Compatibility toggle for exterior art selection; uses unified core model in this release. |
| `amx_smoke_exterior_slices` | `0` | 0/1; keep 0 | Experimental broad exterior band representation; disabled in the approved baseline. |
| `amx_smoke_dynamic_puffs` | `1` | 0/1 | Animate individual contour variations. |
| `amx_smoke_uniform_tint` | `1` | 0/1 | Keep all puffs a consistent gray tint so individual shapes blend. |

## Diagnostics

| CVar | Default | Values / guidance | Purpose |
|---|---:|---|---|
| `amx_smoke_debug` | `0` | 0/1; normal server 0 | Write verbose formation, shot, HE and sharing diagnostics to AMXX logs. |
| `amx_smoke_profile` | `0` | 0/1; normal server 0 | Enable optional performance counters. |

## Common examples

Disable HE dispersion only: `amx_smoke_set amx_smoke_he_disperse 0`.

Allow multiple smoke purchases per player: `amx_smoke_set amx_smoke_buy_limit 0`.

Reduce duration: `amx_smoke_set amx_smoke_duration 18`.

Disable shot cutouts: `amx_smoke_set amx_smoke_bullets 0`.

Reduce network/render pressure: keep overlap 1, lower `amx_smoke_global_budget` and `amx_smoke_view_cap` (e.g. 120 and 64), then test visually.

## Migration from V23b and earlier prototypes

| Previous name | Release name |
|---|---|
| `amx_smoke_lifetime` | `amx_smoke_duration` |
| `amx_smoke_round_once` | `amx_smoke_buy_limit` |
| `amx_smoke_he_enable` | `amx_smoke_he_disperse` |
| `amx_smoke_he_persistent` | `amx_smoke_he_permanent` |
| `amx_smoke_share_overlap` | `amx_smoke_overlap` |
| `amx_smoke_hole_lifetime` | `amx_smoke_hole_hold` |
| `amx_smoke_hole_recovery` | `amx_smoke_hole_refill` |
| `amx_smoke_max` | `amx_smoke_max_clouds` |
| `amx_smoke_puffs` | `amx_smoke_puffs_per_cloud` |
| `amx_smoke_budget` | `amx_smoke_global_budget` |

The release uses the new names only; replace older configuration entries rather than loading both plugin versions. The setting `amx_smoke_bullets` is a true on/off switch. The older `amx_smoke_mask 0` selected legacy rendering rather than turning the response off.
