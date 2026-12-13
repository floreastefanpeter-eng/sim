# AstronautSim

A Roblox game about living the life of an astronaut: train, fly missions,
do spacewalks, keep yourself alive, and upgrade your ship.

The code lives in this repository as plain `.luau` files and is synced into
Roblox Studio with [Rojo](https://rojo.space). The game design plan is in
[docs/game-design.md](docs/game-design.md).

## Why Rojo?

Roblox Studio normally keeps scripts inside the place file. Rojo lets the
scripts live in normal files instead, so they can go in Git, be reviewed in
pull requests, and be edited by Claude. While Rojo is running, every file you
save here shows up in Studio within a second.

## First-time setup (about 10 minutes)

You need: Roblox Studio, Git, and a terminal.

1. **Install Rokit**, a small tool that installs the other tools at the exact
   versions this project uses. Follow the install steps at
   <https://github.com/rojo-rbx/rokit>.
2. **Clone this repo and install the tools.** In a terminal:

   ```sh
   git clone https://github.com/floreastefanpeter-eng/sim.git
   cd sim
   rokit install
   ```

   This installs `rojo`, `wally`, `selene` and `stylua` (versions are pinned
   in `rokit.toml`).
3. **Install the Rojo plugin in Studio.** Run `rojo plugin install`, then
   restart Studio. You should see a Rojo button in the Plugins tab.
4. **Open a place in Studio.** A new Baseplate is fine to start.

## Everyday workflow

1. In a terminal in this folder, run:

   ```sh
   rojo serve
   ```

2. In Studio, open the Plugins tab, click **Rojo**, then **Connect**.
3. Press **Play**. In the Output window you should see:

   ```text
   [AstronautSim] server started
   [AstronautSim:RankSystem] <you> joined as Cadet
   [AstronautSim] client started
   [AstronautSim] Welcome aboard, Cadet!
   ```

   If you see those lines, the setup works.

## Try life support (oxygen)

1. Start from a new **Baseplate** place, run `rojo serve` and connect as
   above.
2. Press **Play**. A small grey "HAB MODULE" room appears around the spawn,
   and an oxygen bar appears at the bottom of the screen.
3. Inside the room the air is fine (faint blue box). Walk out of the door:
   the bar drains (a full tank lasts 50 seconds).
4. Below 25% the bar turns red and flashes. At 0% you start losing health.
5. Walk back inside to refill, or go to the green **O2** station straight out
   of the door and hold **E** to refill on the spot.

The test room is only built in Studio, and only when the place has no
`Pressurised` parts. To make your own safe room: add an invisible,
non-colliding part that covers it, and give it the tag `Pressurised` (select
the part, then Properties > Tags, or the Tag Editor in the View tab). Give any
part the tag `OxygenStation` to turn it into a refill station. All rates are
in `src/shared/Config.luau` under `Oxygen`.

## Try the planet base

1. Same as above: Baseplate place, `rojo serve`, connect, press **Play**.
2. You spawn inside the **Research Dome**, the big glass dome in the middle
   of the base, next to a turning hologram of the planet. The grey baseplate
   is removed while you play (your saved place is not changed). The terrain
   fills in around the base during the first few seconds.
3. Every doorway has a sliding door: walk up and press **E** (or tap the
   prompt) to open it. It closes by itself a few seconds after you leave.
4. Corridors with mint tiles lead to the **Recreation Dome** (north), the
   **Bio Dome** (east) and the **Equipment Dome** (west); all of them have
   air. The **Airlock** (south) has none, and neither does the open **Rover
   Bay** outside it, so oxygen drains there.
5. In the Equipment Dome, hold **E** at the rifle rack by the firing line to
   take a training rifle. Click (or tap) to fire blue laser bolts at the
   targets; hits are counted on the scoreboard. Use the rack again to put
   the rifle back. It goes back by itself if you leave the dome.
6. Outside, under a black sky full of stars and a hard white sun, dark
   trails lead to the **Solar Field**, the **Comms Mast** and the **Drill
   Site** (with its excavator). Each has a green O2 station for a refill.
   Gravity is lower than Earth's, so jumps go higher.

The base, terrain and lighting are all built by code in `src/server/World`
each time the server starts, because Rojo syncs scripts, not terrain. Numbers
to play with are under `World` in `src/shared/Config.luau` (seed, map size,
gravity, where the outdoor sites go, how dark the sky is). Doors are under
`Doors` and the laser range under `LaserRange`; both can take a sound id. Set `BUILD_PLANET_BASE = false` to go
back to the small test room. You only see the base in Play mode, not while
editing.

## Try the crew tablet and daily tasks

1. Press **Play** as above.
2. You see the base in first person, and your astronaut holds a crew
   tablet. Press **Q** (or tap the **Tablet** button on a phone) to open the
   big tablet view in the top-left corner with today's tasks (6 picked from
   12); press **Q** again to put it away.
3. Consoles for your next steps have a yellow diamond over them, visible
   through walls so you can find them around the base. Walk up and hold
   **E** to do the job. Some jobs have two steps at two consoles. Jobs in
   orange on the tablet are somewhere without air: watch your oxygen.
4. Finished jobs get a green tick and are crossed out. Tasks reset every day
   at midnight UTC. To test a reset, set `DAY_LENGTH_SECONDS` in
   `src/shared/Config.luau` (under `Tasks`) to `120`.

If the tablet sits oddly in the hand, change `TILT_DEGREES` and
`FORWARD_OFFSET` under `Tablet` in the same file. The task list lives in
`src/shared/DailyTasks.luau`: add a task there and tag a part `TaskStation`
with a `StationId` attribute matching its station to give it a console.

## Try the title screen and character creator

1. Press **Play** as above.
2. Instead of spawning straight away, you see the game's name over a starry
   sky and the purple planet, with a **Join the crew** button under it. Your
   character does not exist yet, so nothing can happen to it.
3. Press the button. The screen fades and you spawn in the Research Dome.
4. A panel slides in on the right and the camera turns to your face. Type a
   first and last name, then pick a skin tone, hair style (use the arrows),
   hair colour and a face (classic Roblox faces like Smile and Man Face).
   Each pick shows on your character at once, already in the crew uniform.
5. Press **Start my mission**. Your new name appears over your head and you
   can walk again, still holding the tablet.

The game's name is a placeholder: change `GAME_NAME` and `GAME_TAGLINE` at
the top of `src/shared/Config.luau`. The button text is under `TitleScreen`,
and `TitleScreen.ENABLED = false` skips the title screen. The colours and hair
styles players can pick are in `src/shared/CharacterOptions.luau`. To add a
face, add its catalog number (from the item's link,
`roblox.com/catalog/<number>/...`) to `FACES` there.

## Try the uniform and the helmet

1. Play and finish the character creator. Your astronaut wears the crew suit:
   your last name on the chest tape, mission patches, chest comms unit, wrist
   computer, tool belt, gloves and boots.
2. Walk out of the base. As you leave the air, the helmet drops onto the neck
   ring, the life support backpack appears and the helmet lamps switch on. A
   note at the top says "Helmet sealed".
3. Walk back in: the helmet lifts off. Other players see yours too.

The suit's colours are at the top of `src/server/Appearance/Uniform.luau`.
Timings and an on/off switch are under `Uniform` in `src/shared/Config.luau`.
Every astronaut gets the same plain Roblox body in the game, so the suit fits
everyone; their real avatar is not changed.

Names go through Roblox's chat filter on the server, as Roblox requires for
text other players see. **The filter does not block anything in Studio**, so
test that part in a published game. The look and name last until the player
leaves; saving them between visits comes with the player-data system.

Edit the `.luau` files here (or pull Claude's changes with `git pull`), and
Studio updates while Rojo is connected. Build the world (terrain, parts,
models) in Studio as usual and save the place file; only scripts live here.

> Tip: don't edit synced scripts inside Studio. Rojo overwrites them with the
> files on disk. Make code changes in the files.

## Where the code goes

| Folder | Shows up in Studio as | What goes there |
| --- | --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` | Types, config, helpers both sides use |
| `src/server` | `ServerScriptService.Server` | Game rules the server owns (oxygen, rewards, saving) |
| `src/client` | `StarterPlayerScripts.Client` | UI, input, camera, effects |

Each gameplay feature is one module in `src/server/Systems` (and, if it has
UI, one in `src/client/Controllers`). The entry scripts load every module
there and call its `init()` then `start()` functions, so adding a feature
means adding a file.

All scripts start with `--!strict` so Luau's type checker catches mistakes
early.

## Checks

- Format: `stylua src`
- Lint: `selene src`

GitHub Actions runs both on every pull request.

## Crew shop and personal quarters

Everything in the shop is **cosmetic only**: it changes how you look, not how
the game plays.

- **Shop**: press **B**, click **Shop (B)** on the left, or use the shop kiosk
  in the research dome. Tabs for uniform colours, helmets, emotes, furniture
  and room themes. Items cost credits; some are free.
- **Quarters**: press **H**, click **Quarters (H)**, or use the crew lift in
  the research dome. Go to your own room, choose who may visit (Everyone,
  Friends, Only me) and visit crewmates on the same server.
- **Decorating**: in your own room, open the quarters panel and press
  **Decorate**. Pick a piece of furniture at the bottom, aim at the floor and
  click. **R** turns it, click a placed item to move it, **X** puts it away.

The catalogue and prices are in `src/shared/Cosmetics.luau`; the room's size
and placement rules in `src/shared/RoomLayout.luau`; kiosk positions and
limits in `Config.Shop` and `Config.Quarters`.

**Selling for Robux** (optional): in the Creator Dashboard, open your game >
Monetization > Developer Products, create one product per item you want to
sell, and paste its id into that item's `productId` in `Cosmetics.luau`
(and its price into `robux`, which is only what the shop shows). The server
grants the item in `ShopSystem` and only confirms the purchase to Roblox once
it is saved, so nobody pays twice or loses an item.

Purchases, the room layout, theme and visitor setting are saved with the
player's data. In a build without saved player data the shop still works
for testing, gives 500 test credits, and forgets everything on leaving.
