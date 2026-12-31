# Balancing: Robocraft's numbers in Bay 13

Everything here follows the [Robocraft Master Data Sheet](https://docs.google.com/spreadsheets/d/19NcNYMFHartyMoAjplOCPB2cu-iztbHFpX4i19eHyhQ) by
Deegobooster, read on 31 December 2026. It was last updated in January 2025 and follows the community's balance patch 11.0, so it's late Robocraft as
its players tuned it, not the 2014 game.

A cube has 2100 health there and 112 here, so all health and damage is theirs times 112 / 2100 (`WORTH` in `build/tiers.gd`).

## Straight from the sheet

- **CPU and health** of blocks, wheels, hoverblades, legs (their mech legs), thrusters, guns, healers, blades and electroplates (their "A" electroshields). `BOOK`.
- **Weight** of blocks, rods, guns, thrusters and electroplates.
- **Damage** of every shot, shell and bite, and what healers heal, at power level 10. `HARDER`, and `RCTuning` for each gun's first tier.
- **How fast SMGs fire**: 12.5, 10, 8, 6 and 5 shots a second from six of them. `RATE`.
- **Robo ranking**: a part's CPU, and ten times as much each tier.
- **What each tier takes**: 1000, 6400, 80,000 and 1,300,000, to the nearest round number.
- **CPU limits**: 750 to start with, and 2000 at the most.
- **How prices of parts go up**: 1, 1.25, 1.875, 2.25 and 3 times, as weapons' did. Blocks and rods keep ours.

## Not in the sheet, so worked out from it

- **Tier 5 guns, wheels, hoverblades and legs.** Theirs are "mega" parts, up to 250 CPU or more, and ours are ordinary sizes. Ours carry on the way tiers 1 to 4 were
  going, but tier 5 SMGs, plasma cannons and rail guns hit as hard as the megas do.
- **Blocks and rods by tier.** Theirs have no tiers. Ours gain about 6.5% health a tier, as wheels do for their CPU.
- **Tier 1 electroplates, tier 5 healers and tier 5 blades.** There are none in it.
- **The pilot seat.** Robots had none by then. It takes about 3 SMG shots, as before.
- **Towers and reactors** have more health to match the harder shots.

## Still ours

- **How long plasma, rail guns, healers and blades take to fire or load.** Theirs fire faster and are held back by energy, which we don't have.
- **How robots drive**, with the weight of wheels, hoverblades and legs, as how they handle is built on those. A wheel's 520 kg there and 20 kg here.
- **Blueprints' tech points.** Theirs are 1, 2, 3 and 5 for tiers 2 to 5. Counted in matches of their own tier, ours already go up as 1.5, 2, 3 and 5.

## Before it's released

- `VERSION` in `net/link.gd` has to go up, as games and servers with different numbers would disagree about who's been destroyed.
- `tools/website_robots.gd` and `tools/make_website.py` have to be run, as the website shows these numbers.
