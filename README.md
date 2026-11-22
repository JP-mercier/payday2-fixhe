# fixHE

PAYDAY 2 SuperBLT mod that changes how much your own HE shotgun rounds and snowballs hurt you.

It is meant for breaking your own armor on purpose (for example to trigger armor-break effects): one self-hit should take the same amount of health whatever armor bonuses the crew gives you.

All changes are local. Other players don't need the mod, and it doesn't change the damage enemies or other players take from you.

## What it changes

| File | Change |
|---|---|
| `blam.lua` | `tweak_data.upgrades.explosive_bullet.player_dmg_mul` = `0.1` (self-damage multiplier for HE rounds, also used by snowballs) |
| `damagenerf.lua` | Damage stat of the HE ammo part (`wpn_fps_upg_a_explosive`) = `3` |
| `armorbonus.lua` | Your own HE and snowball hits ignore bonus armor and teammate damage reduction (below) |

### Ignored on your own HE / snowball hits

- Iron Man basic (`player.armor_multiplier`, +30% armor)
- Crew Chief card 7 from anyone in the crew (`team.armor.multiplier`, +5% armor)
- Bot armor ability (`team.crew_add_armor`)
- Crew Chief damage reduction (`team.damage_dampener`: card 1 and the per-hostage card 9)

Your own perk deck armor multiplier still applies. Every other source of damage is unchanged.

## Install

Copy the `fixHE` folder into `PAYDAY 2/mods/`. Requires [SuperBLT](https://superblt.znix.xyz/).

## Config

At the top of `armorbonus.lua`:

```lua
FixHE.ignore_armor_bonuses = true -- set to false to turn this off
```

`false` keeps only the `blam.lua` and `damagenerf.lua` tweaks.

## How it works

- `InstantExplosiveBulletBase.on_collision_server` is wrapped. When the explosion comes from the local peer (`owner_peer_id`), a flag is set while it deals its damage, which happens synchronously. Snowballs use `InstantSnowballBase`, a subclass that inherits the same function, so they are covered too.
- `PlayerDamage:damage_explosion`: on a flagged hit, `PlayerManager:damage_reduction_skill_multiplier` runs with every `team.damage_dampener` upgrade reading as not owned.
- `PlayerDamage:_calc_armor_damage`: on a flagged hit, the max armor is computed again with the bonus upgrades reading as not owned. Any armor above that value is bonus armor, and it is added to the hit's damage, so the hit removes it for free and the health loss matches a loadout without the bonuses.
- Upgrades are hidden by temporarily replacing `upgrade_value` / `team_upgrade_value` on `managers.player`, then restoring them. Hooks other mods add to those functions (for example BerserkerQOL) still run.

## Limitations

- Ignoring `damage_dampener` also removes your own Crew Chief damage reduction on these hits, not only your teammates'.
- Only explosions you caused are affected. A teammate's HE round or snowball hitting you is unchanged.
