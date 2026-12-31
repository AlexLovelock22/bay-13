# Balancing: what Robocraft's numbers say

From the [Robocraft Master Data Sheet](https://docs.google.com/spreadsheets/d/19NcNYMFHartyMoAjplOCPB2cu-iztbHFpX4i19eHyhQ) by Deegobooster,
read on 31 December 2026. It was last updated in January 2025 and follows the community's own balance patch (11.0), so it's late Robocraft as
its players tuned it, not the 2014 game we're after. Go by how its numbers grow, not by the numbers.

## How a tier gets better

| | Robocraft, each tier | Bay 13, each tier |
|---|---|---|
| Health of a part | about 1.2 to 1.6 times | 1.69 times |
| Health for each CPU | about 1.03 to 1.3 times, mostly at the low end | 1.69 times, as CPU doesn't change |
| SMG damage a second | about 1.1 times, 1.23 into T4 | 1.59 times |
| SMG damage a shot | about 1.4 times, 1.64 into T4 | 1.69 times |
| SMG shots a second | 0.75 to 0.8 times | 0.94 times |
| CPU of a part | goes up: an SMG's 14, 18, 22, 26 from T1 to T4 | the same in every tier |

- A better part there is mostly a bigger one that uses more of the robot's CPU. Here it's better for nothing.
- From T1 to T4 an SMG does 1.5 times the damage a second there, and 4 times here. A wheel has 3 times the health there, and 4.8 times here.
- Counting damage and health together, a robot all of the next tier is about 2.7 times as strong here.
- T5 is mostly "mega" parts: 4 to 10 times the CPU of T4's, and hardly better for it. We've nothing like those.

## Ranking

- Theirs is a part's CPU times 1, 10, 100, 1,000 or 10,000 by tier. Ours goes up 3 times a tier.
- Their marks are about 1,000, 6,400, 80,000 and 1,300,000. With at most 2,000 CPU, tier 2 starts at half of what tier 1 parts can come to.
- Ours was 350 of about 800 (44%). It's 450 now (56%).

## Prices

- Blueprints took 1, 2, 3 and 5 tech points for T2 to T5, and T1 was free. Ours, counted in matches of their own tier, go up as 1.5, 2, 3 and 5:
  nearly the same.
- What a gun costs seems to go up with how many you have already, and about 3 times from T1 to T5. Our parts go up 6 times.

## Changed so far

- Tier 2 starts at 450 ranking, not 350 (`MARKS` in `build/tiers.gd`).

## Worth trying, not done

1. A smaller step between tiers: `STRONGER` at 1.3 rather than 1.5 makes a robot of the next tier about 2 times as strong, not 2.7.
2. Better parts taking a little more CPU, so that levels matter more in high tiers. Saved robots could go over what they're allowed.
