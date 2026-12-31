# Notes for Claude

Bay 13 is a game after 2014's Robocraft: build a robot, fight 6 against 6. Godot 4.7.2, GDScript. `README.md` has the controls, how
matches, servers and releases work, and where things are. `art/STYLE_GUIDE.md` is the look: read it before making any model.

## Working here

- The player decides what's fun; you do the building. Explain things in plain words, and say what to look at in the game.
- **Commit or push only when asked.** Straight to `main` is fine. A tag starts a release: only when asked.
- Match the code that's there: tabs, `RC` class names, short comments that say why. Files have mixed line endings, so keep each one's own.
- Several chats can be editing this folder at once. Look at `git status` first, make small edits, and commit only your own lines.
- This repository is public: no passwords, addresses or anything personal in it.
- New scripts with a `class_name` need `godot --headless --path . --import` before a run from the command line knows about them. Commit the
  `.uid` files too.

## Testing

- **Test as little as you can.** The player checks how things look themselves, as it's quicker and cheaper: say what to look at instead of taking pictures.
- **Never test on the player's own robots and cores.** They're in `%APPDATA%\Godot\app_userdata\RC26 Hangar`. Copy the project somewhere else
  (without `.git`, `art`, `builds`) and change `config/name` in the copy's `project.godot`, which gives it a folder of its own.
- Does it run, and can it be played on:
  `godot --headless --path . res://net/server.tscn -- --port=9000 --fill=3 --until-empty`, then
  `godot --headless --path . --script tools/check_server.gd -- 127.0.0.1:9000`, which should say CHECK PASSED.
- `--headless` for anything that doesn't need a picture, and one game window at a time.
- Accounts (`accounts/`): `tools/dev.ps1 -Check` checks them, and needs nobody's game. After changing what anything costs, run `tools/export_rules.gd`.
- `VERSION` in `net/link.gd` goes up when messages between game and server change, or the map does, if that version's been released.

## How it stands (24 December 2026)

Just finished, and the newest things to break:

- **Tiers** (`build/tiers.gd`). A part and its tier are one number, its kind: the part, and 100 more for each tier after the first. `STARTS`,
  `ENDS` and `NEXT` say which tiers a part has. `OWN` gives one tier of a part its own model or numbers.
- **Robo ranking**, in the same file. A part's is its CPU times what one block of its tier is (`RANKS`, in tenths). `MARKS` says what each tier takes: 950, 2500, 6800 and
  18,000. Keep it so that a robot of only one tier's parts can get into the next tier, but never past it. The pilot seat's health goes by the robot's tier.
- **Light chassis** (`LIKE` in `build/tiers.gd`): white blocks, free and endless, that are parts of their own (20 to 23) in the shape of the four blocks. A block's `type` is that shape, so ask
  `RCTiers.is_light(kind)` to tell them apart, and use `RCTiers.body(kind)`, not `part_of`, where the shape matters. Tier 1 blocks are grey and printed. The starter robot's all light.
- **Tech points come in tiers** (`build/stash.gd`, `net/pay.gd`): a match pays the tier of the robot you played as, and a blueprint is paid for with
  its own tier's and the one below's, which go first (`RCStash.split`). Each tier pays twice as many (`TECH_GROWS`), and `TECH_STEPS` is what they cost. The tree's layout is `BRANCHES` in `build/blueprints.gd`.
- **The tier line** along the bottom while building (`build/rank_bar.gd`), **damage numbers** (`build/damage_numbers.gd`) and the **loading curtain**
  (`build/curtain.gd`).
- **Levels** (`build/levels.gd`): 100 of them, and each lets a player's robots have more CPU: 422 at level 1, and `RCGrid.MAX_CPU`, 1511, at 100. All that's kept is how many steps they've climbed (`climbed` in `build/stash.gd`,
  `accounts/Store.cs` and `012_levels.sql`): one for each match seen through, and two for a win up to level 20. The match server goes by it too (`cpu` in `net/teller.gd`). Bots, and designs being read, only go by `MAX_CPU`.
  Yours, and the CPU the robot that's out has used, are on the garage's rail and in its top right corner (`build/side_rail.gd`), and `build/level_up.gd` is the LEVEL UP that lands as a match ends, or back in the bay if there wasn't time. "+ 20 of everything" in the Forge gives level 100 for testing, and "Level up" gives one.
- **Matches by tier**: `net/server.gd` has the queues and says who goes where, and each `net/match.gd` is one match, in a world of its own. Bots are
  most of the server's work, so it times them and has fewer when there are several matches (`_share`). While you aren't playing the game keeps a line
  open (`net/watch.gd`) for the board on the BATTLE screen (`net/queue_board.gd`). `--wait=3` is quicker for testing.
- **The garage** (`build/garage_menu.gd`) was laid out again: a rail down the left (`build/side_rail.gd`), which has the pages, your level and the settings, with the money and CPU in the other corner; what's known about the
  robot beside it (`_draw_info`); BATTLE a lit plate in the rail (`build/battle_plate.gd`); and your robots on a wheel in the bottom right corner, about three at a time
  (`build/bay_wheel.gd`), whose middle opens a page of all of them (`build/all_bays.gd`). Today's challenges slide out of the rail. The inventory (`build/inventory.gd`) has the rail too, and no BATTLE: three bays along the top say what sort of part
  (`build/section_bays.gd`), under them are lockers (`build/lockers.gd` and `locker.gd`, over `part_shelf.gd` and `part_tile.gd`), and the part itself is on the right (`build/part_sheet.gd`). Clicking a part they can't use goes to
  its blueprint, or to the Forge (`_get_from`). The Forge (`build/forge.gd`) is laid out the same, with what each part costs on its locker and the printer or the press on the right. So are the blueprints, but for the drawing, which is as it was: tech points are
  along the top. And friends (`build/friends_page.gd`): your platoon in four seats along the top, whoever you've picked on the right. The BATTLE screen (`net/lobby.gd`) has no rail, and PLAY is a bay door that opens on a fight when pointed at, in the bottom right corner (`build/play_button.gd`, on `battle_door.gd`). The bar that was along the top of them all is gone. Everything's placed in `_settle`, as if the screen were 1080 high. The small drawings are all in `build/icons.svg` (`RCIcons`), and new pictures here have to be PNGs: building the server on GitHub deletes any WebP.
  The player finds labels over numbers and text in boxes generic, and tried and turned down 3D panels and a metal monitor. How it was arrived at is in `art/concepts/garage/`, the last being `garage_concepts_5.png`. All lettering is in Exo 2 (`build/exo2.ttf`).
  The bay's stronger colours are `adjustment_*` in `bay13.tscn`, off in the yard (`_set_sky` in `build/drive.gd`).
- **Colours**: blocks and rods are always their tier's (`PAINT` in `build/tiers.gd`), and everything else is the robot's one accent colour
  (`RCDesign.accent`, saved in each part's colour), picked with C (`build/accent_strip.gd`). Add accents to the end of `PALETTE` only.
- **What fits where** (`build/shapes.gd`): parts fit if their models don't go through each other, and F4 while building shows the shapes it goes
  by. They're measured from the models, so after changing one run `tools/bake_shapes.gd` (its top says how); `-- --check` says if it's needed.
  Legs and wheels count as they stand, not as they swing or steer. Making a shape bigger drops parts from saved robots.
  Round a gun, nothing may touch the ball it swings in, and `WEAPON_REACH` in `build/rc_grid.gd` (or `reach` in `RCTiers.OWN`) is how big that is.
  Legs on one side need `LEG_GAP` blocks between them.
- **What shots hit**: `RCGrid.targets` for parts that stay put (rods are a whole block thick), and boxes that move with the models for guns and legs
  (`build/moving_hits.gd`). After changing a gun's or a leg's model, run `tools/bake_hits.gd`. F4 while driving shows them all. The server takes a player's word
  for which gun or leg they hit, if the shot went through the room it moves in: it doesn't know where players' legs and guns are.
- **SMGs**: tier 1 is quickest and weakest a shot, with the least shake, and each tier's slower and harder. How fast each fires is `RATE` in `build/tiers.gd`.
  Every tier has its own model: SG-01, SG-02, SG-03, SG-12 and SG-20. So do plasma cannons, on the same stands: PC-01, PC-02, PC-03, PC-08 and PC-12.
  And rail guns, which start at tier 2: RG-02, RG-03, RG-16 and RG-20. And nano healers, which start at tier 3: NH-03, NH-04 and NH-05.
- **Thrusters**: every tier has its own model, VT-01 to VT-05, and size (`cells` in `RCTiers.OWN`): 2x1x1 blocks, 3x2x2, 4x2x2, 4x2x2 and 5x3x3. The ones 2 across are in
  line with the block they're on, so they only half fill the cells each side. Tiers 1 to 4 push equally hard but for their tier. Their three fins open with speed
  (`RCModels.fin`). Run `tools/bake_shapes.gd` after changing one's model.
- **Wheels** are a different size in every tier (`build/wheel_size.gd`, and `wheel` in `RCTiers.OWN`): tiers 1 and 2 are 2 blocks across and 3 out, tier 3 is
  3 across and 3 out, and 4 and 5 are 3 across and 4 out. They all drive the same; small ones only sit the robot 26 cm lower. `tools/wheel_tiers.py` has the same sizes.
- **Hoverblades**: every tier has its own model, HB-01 to HB-05. Tiers 1 to 3 are 2x2 blocks (`pad` in `RCTiers.OWN`) and the other two 3x3. All five are in
  line with the block they're on, so a 2x2 one only half fills the cells each side of it.
- **Walker legs** start at tier 3, and every tier has its own model, WL-03 to WL-05, and size (`build/leg_size.gd`, and `leg` in `RCTiers.OWN`; `tools/leg_rig.py` has the
  same numbers): 5, 6 and 7 cells out. They walk, jump and carry the same, but bigger ones stand taller and take longer strides. With different ones on a robot it stands in between.
- **Electroplates** (`RCGrid.Part.PLATE`) have their own model and shape in every tier, EP-01 to EP-05, the first two smaller. Their shapes are in `build/electroplate.gd` and
  `tools/make_plates.py`, which have to agree. They come left and right: `rot` 24 to 47 is the left one, with a model of its own, so keys made from a `rot` need room for 48.
  Most of their health is a shield (`shields` in `build/robot.gd`, `SHIELDS` and `CHARGE` in `build/electroplate.gd`). It takes damage first, and charges from nothing in 20
  seconds, starting 3 after it was last hit. A shield with anything left soaks up a whole shot, so every plate takes at least
  two of anything, and nothing spreads to the parts round it. Healing only mends the plate, so go by `soundness()`, not `wholeness()`, for whether a robot needs it. Their models are in `parts/plates.glb` (`tools/export_plates.py`), not `parts.glb`, and their panes are `build/plate_pane.gdshader`.
- **Tesla blades** start at tier 4, and both have their own model: TB-16, with two arcs on shorter arms, and TB-20, with three. What differs is `blade` in `RCTiers.OWN` (arcs,
  how much shorter the arms are, and cells), and the arcs' ends have to meet the model's emitters. Tier 4's model is in `parts/tesla4.glb` (`tools/export_tesla4.py`), not `parts.glb`.
- **Moving things about the yard**: containers, drums, scrap, boulders and rock ledges are in `maps/yard_layout.json`, not in code (`RCYard.things`), and the player moves them in
  the test area with E (`build/mover.gd`), and gets more from the prop case, Q (`build/prop_case.gd`). L has sliders for the ground, grass, stones and bushes (`build/yard_look.gd`),
  kept in `maps/yard_look.json`: that's the player's own work too. Moving a base takes more: `base` in `RCRiver.SITES`,
  `RCArena.REACTOR`, and `ROADS`, `WORN` and `PATHS` in `build/yard.gd`, then `Update yard.bat`. The towers, and how big each
  is, are in `RCArena.TOWERS`, and how big the reactors are is `TIMES` in `build/reactor.gd`: those want `Update yard.bat` too. Don't overwrite that file: it's the player's work. `Update yard.bat` afterwards makes the grass, stones and shadows go by it.
- **How big the yard is**: it was stretched in December 2026, so there's more ground between things and none of them are bigger. To do it again, move the numbers, not `bigger` in
  `RCRiver.SITES`, which makes everything on it bigger too. They're in `tools/shape_yard.py`, `build/yard.gd`, `RCArena`, `HALF` and `DEEP` in `build/sun.gd`, `OVER` in `build/grass.gd`,
  `MAP` in `net/radar.gd`, `tools/build_canyon.gd`, and the 700 in both `tools/make_yard_roads.py` and `maps/canyon.gdshader`. After `Update yard.bat`, run `tools/dump_mountains.gd` with
  `tools/make_mountains.py`, then bake the shadows, then `tools/map_picture.gd` for the minimap.
- **Bots** (`net/wanderer.gd`): `STYLES` says how far off each gun likes to fight and whether it hides to reload. They find their way by a map of
  everywhere robots can drive (`net/ways.gd`), worked out from what's solid when it's first needed, so moving things about needs nothing more. Its `ROOM`
  can't be more than 6, or there's no way through the ship. After any change, `tools/watch_bots.gd` has them fight 6 a side without a picture, and says how often
  they're stuck, touching, or seen while reloading, and what their thinking costs: about 20 µs a step each. More than that means fewer bots on the server.
  Tier 1's are ones the player built, copied from their garage into `robots/` (`BUILT` in `net/bot_robots.gd`). The other tiers' all have one chassis with seven weapons on it, and only differ in what those are and what moves them (`plasma_wheels`): it, and which of them
  each tier's teams have, are in `net/bot_robots.gd`. After changing one, or what fits where, run `tools/check_bots.gd`.
  They go round anyone on their team who's stopped to fight, by a second map that goes nearer to walls (`TIGHT`), and try not to stop where nobody could get by.
  One that's holding others up moves up (`pressed`). None shoots till a gun's turned to them with nothing in front of its barrel (`_look_along`). Snipers stop to shoot,
  and pick a part they can see: `SEAT` is how often that's the pilot seat, which is what makes them deadly. `watch_bots.gd` says how much harm each kind does.
  They steer for as far along their way as they could go straight to (`RCWays.is_open`), get to a place before they pick another (`_is_there`), and go back to their team
  if they're outnumbered (`_falls_back`). They keep to their way over till whoever they've seen is near enough to fight (`_is_far_off`), and then rather go on the way they're
  going than back on themselves (`_drift`). Waiting for each other, and falling back sooner, were tried: they're outnumbered as often. How tidy that looks is what `watch_bots.gd` calls clean. To weigh one gun against another, use its `--against` and `--set`.
  Healers stand behind whoever they're with and out of the way of wherever anyone's heading (`_tend`); on a bridge, with no room, they go on ahead of them.
  `watch_bots.gd` has no network in it: whatever players are told about bots (`_pass_on` in `net/match.gd`) has to be checked by joining a server.
- **Balance** is that of Robocraft's first five tiers in April 2015, on the `balancing` branch: `BALANCING.md` says what's from it and what's ours. `BOOK` in `build/tiers.gd` has every part's
  CPU, health and weight by tier, `HARDER` and `RATE` what guns do, and `RCTuning` what the first tier of each does. `tools/balance.gd` works out how every gun does,
  and puts it in `balance.html`: run it after changing any of this. The bots' seats are open, so don't go by how long they last.

- **Drawing has its own thread** (`thread_model` in `project.godot`), which took a 10 v 10 from about 200 to 340 FPS. Godot calls it experimental, so there's a switch for it in the settings, kept in
  `user://drawing.cfg`, and it needs a long test before a release. Asking the RenderingServer for anything waits for that thread, so never do it every frame. Only that thread can free what's
  made with a RenderingDevice (`call_on_render_thread`). Pictures of parts wait two frames (`RCInventory.take`). Fonts need `generate_mipmaps`, or letters can go missing. Tools that take pictures start with `--render-thread safe`.
  Other players' robots work out their wheels and legs less often far off or out of view (`follow` in `build/robot.gd`).
- **Opening and closing**: the curtain is up before the rest of the game's been read, so it can't name `RCUi`, or anything that does: that loads every script and model first, with a black screen
  (`build/lettering.gd` has the font for that reason). What the bay needs is loaded behind it, one file at a time (`BAY` in `build/map_files.gd`): several at once crashed the graphics driver one time in five. Never give an `HTTPRequest`
  in the game `use_threads`: closing the game waits for its answer, and friends and chat are held for 25 seconds. Jobs on `WorkerThreadPool` can't read meshes, or anything else from the RenderingServer: it waits for that pool too, and it all stops for good.
- **Blocks are printed too** (`TREE` in `build/stash.gd`): 15 cores each in tier 1, whatever their shape, and 60, 100, 160 and 240 in the others (`BLOCK_STEPS`, which rods go by too), and only the pilot seat and light chassis never run out. New players own just what `robots/starter.json` is made of, so if that changes, so
  must the last number of each in `TREE`. Whoever had robots from when blocks were free was given what those need: `load_it` there, and `accounts/sql/005_blocks.sql`.
- **Cores** are what parts are printed with. They used to be bolts, and the code, saves and accounts database still call them that: only what players read says cores.
  Their picture is `build/core.png`, made by `tools/make_core.py`. Tech points' are `build/tech_*.png`, one a tier, made by `tools/make_tech_points.py`.
- **When a match ends** everyone goes back to their hangar: there's no next round. The result (`net/match_hud.gd`) has a button for it and counts down (`RCServer.RESULT`), and what they were paid is on a
  banner that sweeps across once they're home (`net/match_banner.gd`). A server started from Advanced pays into this computer's accounts if `tools/dev.ps1` is running, by the key it leaves in `builds/dev`.
- **Accounts** (`accounts/`, in C#): signing in with Steam, and what players have, in PostgreSQL. The game (`build/account.gd`) signs in and keeps robots there as well as on the player's computer, and always goes by the copy on the computer. Unlocking, printing and salvaging happen at once in `build/stash.gd`, which queues them (`pending`) for the server: it has the last word, and what it refuses is undone. The match server asks it who's joining and what they own, and has it pay them (`net/teller.gd`): on a server that knows where it is, nobody plays without signing in. Without one, anyone can, unchecked, and the game banks the pay itself (`_bank` in `net/client.gd`). `tools/check_server.gd` signs in with `--accounts=http://localhost:8480 --stock`. Signed out, there's nobody (`RCPlayer.is_nobody`): nothing's read or saved, the pad's empty, and `build/gate.gd` is all there is. New accounts start afresh: what was on a computer before accounts stays there, unused. Where it is comes from `accounts` in `server.cfg`, or `ACCOUNTS` in `build/player.gd` for the live one, so released games need signing in to from v15.1. A copy of the project for testing with a `server.cfg` in it needs signing in to as well: leave that out.
  Every match is kept there too (`fought` in `net/match.gd`, `accounts/Battles.cs`), bots included, and `/battles` on the service shows them all. Only servers that know where the accounts are tell it.
  `Development server.bat` runs everything on this computer. The live server is Sconch's, and only gets what's released.
- **Losing the line** (`lose`, `come_back` and `give_up` in `net/match.gd`): somebody signed in has their place kept for `HELD` seconds, with a bot driving. Nothing it does counts for them. `_people()` is who
  can be told things, and `_persons()` everyone whose place it is, there or not. The game remembers where it was in `net/way_back.gd`, and the lobby asks (`_ask_back`). Leaving on purpose (`your_seat`) keeps nothing.
- **Daily challenges** (`build/challenges.gd` has what there are and what they pay): three a day for each player, one of each set, new at midnight UTC, and one can be swapped. The accounts service picks them, counts them
  as each match is kept and pays (`accounts/Challenges.cs`, `014_challenges.sql`), going by `rules.json`: run `tools/export_rules.gd` after changing any. Only matches seen through count. The match server says which gun each kill was
  with (`with`) and how much was healing (`mended`), in `_row` in `net/match.gd`. They're behind the trophy on the garage's rail (`build/challenge_card.gd`), and come out by themselves after a match to run up. Signed out, or without the service, there are none.
- **Friends** (`accounts/Friends.cs`, `build/friends.gd`, and the FRIENDS page, `build/friends_page.gd`): each game keeps a question waiting at `/me/friends`, answered as soon as there's news. People are added by the code
  on that page, or by number if they've played together lately. Nobody's told they've been blocked.
  Which of your Steam friends play is at `/me/friends/steam`, asked for when the page is opened. The service asks Steam (`Friends` in `accounts/Steam.cs`), with the key in `BAY13_STEAM_KEY`: without one, or for a private list, there
  are only codes. Steam IDs never go to the game. On the development server test players 1 to 9 are each other's Steam friends, and 3's list is private. `Pretend friend.bat` is somebody to try it with. Settings is the gear at the foot of the garage's rail.
- **Platoons** (never "parties"; `accounts/Platoons.cs`): up to 4 friends who fight on the same side, kept only in the accounts service's memory. Everyone says they're ready, the leader starts, and each game joins the match server by
  itself (`set_off` in `build/friends.gd`, `play_together` in `net/lobby.gd`). `/match/enter` tells the server who came together, and it waits `GATHER` seconds for them, queues them for their best robot's tier, and only calls
  them to a match with room for them all on one side (`Platoon`, `_groups` and `_fits` in `net/server.gd`, `side_for` in `net/match.gd`). The game and server say nothing new to each other for it.
- **Chat** outside matches (`accounts/Chat.cs`, `build/chat.gd`, and `build/chat_box.gd`, the lines at the bottom left, on Enter): the lobby, your platoon, and messages to friends, which are on the FRIENDS page too.
  Only those messages are saved, for 30 days. While somebody's typing `RCChatBox.typing` is true, and anything that goes by keys in `_input` has to leave them alone. What players type is only shown with `add_text` or as a
  `Label`, never as BBCode. Muting lasts till the game's closed. A report goes with what the service itself heard them say (`Quote`), and staff can ban from chat alone (`silences`).
- **Chat in matches** goes through the match server (`_on_words` in `net/server.gd`, `say` in `net/match.gd`): Team only ever goes to that team. It cleans and slows it as the accounts service does (`RCChat.clean`), and is told
  who's banned from chat, and who's blocked whom (`hushed` and `blocked`), when people come in. It remembers the last 100 lines for reports (`quote`). While `RCChatBox.typing`, `RCKeys.held` and `axis` say nothing's down.
  Muting somebody there is in the settings, by "Report or mute". This took `VERSION` to 17.
- **The tutorial** (`build/tutorial.gd`) ends with a first fight (`build/first_fight.gd`), on the player's own computer with no server, with a drive, a wall to shoot, one bot, then 3 against 3 to 5 kills.
  Its bots have the starter robot and `RCWanderer.easy`, and turn up near wherever the player is. `RCDrive.go(null, ..., true)` starts it. Winning pays `FIRST_BOLTS` and `FIRST_TECH` (`build/stash.gd`), once an account (`taught`, and `/me/taught`). What people meet later on, a robot of the next tier and their first pay, is
  explained once each on a card that goes by itself (`build/tips.gd`).
- **Staff** (`accounts/Staff.cs`): `/staff` on the accounts service has reports, who's on, kicks, bans and restart warnings. Its owner is `OURS` in `accounts/Settings.cs`, a Steam ID (or `BAY13_OWNER`), and says who else is staff; on the development
  server it's test player 1. Players report from the settings during a match (`net/complaint.gd`). The match server asks what to do every 8 seconds (`look_out` in `net/teller.gd`).
- **Restarts** (`net/server.gd`): players are warned 15, 5 and 1 minutes before one that's set on the staff page, or daily by `BAY13_RESTART`, and matches end then, paid for. That doesn't restart anything itself. When
  Docker stops the server, `run.sh` in `docker/Dockerfile` leaves a file it looks for (`BAY13_STOP`), and it ends and pays for every match first.
- **The website** (`website/`) is plain HTML, CSS and JavaScript, with nothing to build and no libraries. `Website.bat` shows it on this computer. Its 3D is `js/stage.js`, and its parts, robots and numbers come from
  the game: after changing any, run `tools/website_robots.gd`, then `tools/make_website.py` with the file it wrote. The leaderboard, battle log and pilots are the live accounts service's,
  at `SERVICE` in `js/data.js`. With that empty they're made up, and say so. They read its `/public` pages (`accounts/Public.cs`), which anyone can: names, matches played to the end, what those paid
  (`013_wages.sql`), which blueprints people have, and the robots used in them (`_ride` in `net/match.gd`, 7 bytes a part), and never Steam IDs. With `Development server.bat` running, `Website.bat` shows that one's matches instead. Where a built robot's models go is in `assets/places.json`, which those tools make too. It isn't on the internet yet.

## What's next

Agreed, but not started. Ask before starting one:

`ROADMAP.html` has all of it (`Road map.bat` opens it so its boxes save themselves). In order:

1. Every tier worth playing: how many matches each takes to reach, what they pay, and what blocks cost. With it, levels: each raises how much CPU a player's robots can have
   (`MAX_CPU` in `build/rc_grid.gd` is the same for everyone now). There are to be 100: one or two
   a match up to 20, then 2 matches each, 3 from level 30, 4 from 40 and so on. What CPU each gives isn't decided. Then balance in tiers 2 to 5: nobody's played much with T4 and T5 thrusters, teslas and
   rails since tiers came in, and they're a good deal stronger. Gun fights (`tools/gun_fights.py`) from before 29 December 2026 had shots going through robots, so run them again, and `tools/balance.gd`.
2. Done, in v16: getting back into a match, restart warnings, and kick, ban and report.
3. Done, for v17: the tutorial going on into a first fight, and explaining tiers, robo ranking, cores and tech points.
4. Music. 5. Done, in v17: platoons and chat. 6. Done, in v17.1: daily challenges. 7. Release, with team deathmatch. 8. After it, Battle Arena as the first big update: polish, bots that take ground, its scores and pay, and the towers' models. 9. Maybe more to build with.

The live accounts service is on Sconch's server (`docker/NEW_DOCKERS.md`). Make sure it's backed up before there are real players.

More speed, if it's wanted: fights are held back by the processor, by aiming guns (`act` in `build/arena.gd`, about 0.4 ms a frame in a 10 v 10), then robots' small parts, the tags
over them and far mountains (1.3 million triangles, about 0.2 ms). Measure again first. Texture sizes: talk about it before doing any.

## On another computer

- The `.bat` files say where Godot and Blender are on the main computer, near the top. Change them there, but don't commit that.
- Saved robots, cores, unlocked parts and settings aren't in Git, so a new computer starts afresh. `builds/` isn't either, and nothing needs it.
- Pull before starting and push when done, so the two computers don't drift apart.
