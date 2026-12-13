# Outdoor and crew gameplay

Everything here is tuned in `src/shared/MissionConfig.luau`. Each feature has
an `ENABLED` switch there.

## EVA repair jobs (`Systems/EvaMissionSystem.luau`)

Every minute or two, equipment breaks at one of the outdoor sites (Solar
Field, Comms Mast, Drill Site). Up to two jobs run at once.

- The job shows on the HUD tracker (right side), on the **EVA JOBS** board in
  the airlock and as orange **REPAIR** markers you can see through walls.
- Hold **E** on each sparking box to fix it. You have 5 minutes.
- While a site has a job, its oxygen station is offline (red light), so the
  walk out runs on your tank. Take a rover (its cabin has air) for far sites.
- Each fix gives XP and credits; finishing the job in time gives everyone who
  helped a bonus.

## Weather (`Systems/WeatherSystem.luau`, client `WeatherController`)

Every 6 to 10 minutes, after a 25 second warning:

- **Dust storm**: violet dust outside, suits use air 1.8× faster. When it ends,
  a work site is damaged and becomes an EVA job.
- **Meteor shower**: rocks fall near anyone outside. A red ring shows where
  each one lands about 3 seconds before it hits. Domes and rover cabins are
  safe. Some impacts leave a glowing **meteorite fragment** to collect.

## Rovers (`Systems/RoverSystem.luau`, client `RoverController`)

Two rovers park at the rover bay (one inside, one in front).

- Walk to a door and hold **E**: *Drive* on the left, *Ride along* on the right.
- **W/S** drive, **A/D** steer, **Space** gets out (you are put next to the rover).
- The cabin has air. A rover on its side is turned upright after 3 seconds;
  one left empty far away is towed home after 4 minutes. The **Recall rovers**
  panel on the bay's back wall brings every empty rover home.
- If W drives backwards in your game, set `Rover.DRIVE_DIRECTION = -1`.

## Caves and minerals (`Systems/ExplorationSystem.luau`)

- Three caves are dug into the mountain ring (directions in
  `Exploration.CAVE_ANGLES`), each with a blinking **CAVE** beacon at the
  entrance, lamps along the tunnel and a big chamber at the end.
- Minerals: **Violetite** (plain), **Lumen crystal** (tunnels), **Starcore**
  (chambers, rare), **Meteorite fragment** (meteor showers). See
  `src/shared/Minerals.luau` for their values.
- Hold **E** to mine. You carry up to 6 samples; hand them in at the
  **SAMPLES** analyser in the rover bay for XP and credits. Deposits grow back
  after 4 minutes.
- Any part tagged `MineralDeposit` with a `Mineral` attribute is a deposit,
  so you can place your own in Studio.

## Base emergencies (`Systems/EmergencySystem.luau`)

Every 5 to 9 minutes (first one about 2.5 minutes in), with an alarm and a
red pulse around the screen:

- **Fire** in a dome: flames spread every 25 seconds and burn anyone standing
  in them. Hold **E** to put each one out.
- **Air leak** in a corridor: the corridor loses its air (helmets go on) until
  the cracks are patched.
- **Power cut**: the base goes dark with red emergency lights until the
  breaker panels are reset.

Fixing a spot gives XP and credits; solving the emergency in time gives
everyone who helped a bonus.

## Rewards

All rewards go through `Server/Missions/Net.luau` → `Net.reward`, which calls
`Server/Data/Progression.award` when the player-data system is in the place
(it saves them and shows its own toast). Without it, a toast is shown and
nothing is saved.

## Testing in Studio

Press Play, then in the server command bar (or the Workspace's Properties
window) set the `MissionTest` attribute to start an event straight away:

```lua
workspace:SetAttribute("MissionTest", "fire") -- leak, power, storm, shower, eva
```

This only works in Studio.
