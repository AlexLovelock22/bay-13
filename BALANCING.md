# Balancing: Robocraft's 2015 numbers in Bay 13

Everything here follows Robocraft as it was on 30 April 2015, from the part list in its own files: what each part's stats said in the game. Tiers 1 and 2 of its
plasma launcher aren't in that list, so those are from its wiki as it was that summer.

It had ten tiers. **Ours are its 2nd, 4th, 6th, 8th and 10th**, so rail guns, healers and tesla blades start where ours did already.

## Straight from 2015

- **CPU and health** of every part it had. `BOOK` in `build/tiers.gd`.
- **Damage** of every shot, shell and bite, and what healers heal. `HARDER` and `HARMS`, and `RCTuning` for each gun's first tier.
- **Weight**, but for wheels.
- **How hard thrusters push**, next to each other. `PUSHES`.
- **How much each leg carries**: `LEG_CARRY` in `build/rc_grid.gd`.
- **Robo ranking**: a part's CPU times what one block of its tier is. `RANKS`.
- **1511 CPU** at the most.
- **Light chassis**: white blocks that cost nothing, never run out and hardly stop a shot. Tier 1 blocks are armour of their own, 2.7 times as tough, and grey.

## Not in it, so worked out

- **What each tier takes**: 3000, 22,000, 160,000 and 1,200,000. A robot of one tier's parts gets into the next once it's using about 1100 CPU.
- **Tier 3 legs.** Theirs started at the 7th tier, so ours carry on down the way the others go.
- **Rods.** It had none. They go by what blocks have.
- **The pilot seat** takes about 3 SMG shots.
- **Towers and reactors** always take as many SMG shots, whatever the tier.
- **A plasma shell's blast**, past the part it strikes. Theirs was up to 23 m across the ground, and ours is 4.5.

## Still ours

- **How fast SMGs fire.** Theirs all fired 9.3 a second from six. Ours go from 10 down to 7.8, so the first tier's quick and light and the last slow and heavy. `RATE`.
- **How long plasma, rail guns, healers and blades take to fire or load.**
- **How robots drive**, and what wheels weigh.
- **Prices and tech points**, and **levels**, which start at 600 CPU. Theirs started at 422.

## Before it's released

- `VERSION` in `net/link.gd` has to go up, as games and servers with different numbers would disagree about who's been destroyed.
- `tools/website_robots.gd` and `tools/make_website.py` have to be run, as the website shows these numbers and doesn't know light chassis.
