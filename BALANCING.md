# Balancing: Robocraft's 2015 numbers in Bay 13

Everything here follows Robocraft as it was on 30 April 2015, from the part list in its own files: what each part's stats said in the game. Tiers 1 and 2 of its
plasma launcher aren't in that list, so those are from its wiki as it was that summer.

It had ten tiers. **Ours are its first five**, one for one, so each tier is about 1.8 times as strong as the last.

## Straight from 2015

- **CPU and health** of every part it had in those tiers. `BOOK` in `build/tiers.gd`.
- **Damage** of every shot, shell and bite, and what healers heal. `HARDER` and `HARMS`, and `RCTuning` for each gun's first tier.
- **Weight**, but for wheels.
- **How hard thrusters push**, next to each other. `PUSHES`.
- **Robo ranking**: a part's CPU times what one block of its tier is. `RANKS`.
- **CPU limits**: 422 to start with, and 1511 at the most.
- **Light chassis**: white blocks that cost nothing, never run out and hardly stop a shot. Tier 1 blocks are armour of their own, 1.75 times as tough, and grey.

## Not in it, so worked out

- **What each tier takes**: 950, 2500, 6800 and 18,000. A robot of one tier's parts gets into the next once it's using about 950 CPU.
- **Parts that started later on in it.** Each kept in step with another part at every tier it did have, so ours do as well:
  - **Walker legs** (its tier 7): always 3.07 times a wheel's health and 2.15 times a hoverblade's. What they carry and their CPU go on down as they went up.
  - **Rail guns** (its tier 4): 5.65 times an SMG's shot, with a plasma launcher's CPU and an SMG's health.
  - **Nano healers** (its tier 6): an SMG's CPU and health, 1 times its shot in harm a second and 0.68 times it in healing.
  - **Tesla blades** (its tier 8): a wheel's health, 4 CPU less than an SMG, and 8.59 times its shot.
  - **Tier 1 hoverblades** (its tier 2): 1.42 times a wheel's health. **Tier 1 electroplates** (its tier 2) carry on down the way the others go.
- **Rods.** It had none. They go by what blocks have.
- **The pilot seat** takes about 3 SMG shots.
- **Towers and reactors** always take as many SMG shots, whatever the tier.
- **A plasma shell's blast**, past the part it strikes. Theirs was up to 23 m across the ground, and ours is 4.5.

## Still ours

- **How fast SMGs fire.** Theirs all fired 9.3 a second from six. Ours go from 10 down to 7.8, so the first tier's quick and light and the last slow and heavy. `RATE`.
- **How long plasma, rail guns, healers and blades take to fire or load.**
- **How robots drive**, and what wheels weigh.
- **Prices and tech points**.

## After changing any of it

- `VERSION` in `net/link.gd` has to go up before it's released, as games and servers with different numbers would disagree about who's been destroyed.
- Run `tools/export_rules.gd` if prices or parts changed, `tools/balance.gd`, and `tools/website_robots.gd` with `tools/make_website.py`, as the website shows these numbers.
