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
