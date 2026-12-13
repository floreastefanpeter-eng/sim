# AstronautSim: first game-design plan

A starting point, not a spec. Everything here is meant to change once we can
play it.

## Pitch

You start as a cadet at a launch base. You train, earn your wings, fly
missions to an orbital station and beyond, and survive out there by managing
oxygen, power and your suit. Each mission pays credits and XP that unlock
better ships, suits and harder destinations.

## Core loop

1. **Train** at the base (short skill challenges) to earn XP and rank up.
2. **Pick a mission** from the mission board (repair a satellite, deliver
   cargo, collect samples).
3. **Launch and fly** to the destination.
4. **Do the job**, often as a spacewalk, while watching oxygen and suit power.
5. **Return** and get paid in credits and XP.
6. **Upgrade** your suit and ship so you can take longer, harder missions.

The tension in every mission comes from life support: you have a limited
amount of oxygen, so you have to plan and act efficiently.

## Systems

| System | What it does | Server or client |
| --- | --- | --- |
| Life support | Oxygen drains while in space or on a spacewalk, refills in pressurised areas; low oxygen warns, zero oxygen fails the mission | Server owns the numbers, client shows the HUD |
| Player data | Saves rank, credits, XP, unlocks (DataStore with retries and session locking) | Server |
| Training | Mini-challenges at the base (docking simulator, centrifuge, EVA pool) that give XP | Both |
| Missions | Mission board, objectives, rewards, fail states | Server owns state, client shows objectives |
| Spacewalks (EVA) | Leave the airlock, move with a tether and thrusters, use tools on objects | Both |
| Ship and suit upgrades | Spend credits for bigger oxygen tanks, faster ships, better tools | Server validates every purchase |
| Ranks | Cadet, Astronaut, Commander; gates which missions you can take | Server |
| Station life (later) | Eat, sleep, exercise, do experiments for passive rewards | Both |

## Build order

1. **Life support (oxygen)**: first version built (OxygenSystem,
   OxygenController, Studio test area). See below.
   **Crew tablet and daily tasks**: built (TaskSystem, TabletSystem,
   TabletController). Short base-maintenance jobs at consoles, reset daily.
   **Planet base**: built (WorldSystem, src/server/World). A base of
   pressurised modules on a purple rock planet, with outdoor work sites.
2. **Player data**: save credits, XP and rank so progress persists.
3. **One training challenge** (for example the EVA pool) to give XP.
4. **One mission** end to end: board, launch, spacewalk repair, return, reward.
5. **Upgrades shop**: bigger oxygen tank as the first upgrade.
6. More missions, destinations and station life.

## Recommended first system: life support

Oxygen is the mechanic every other feature hangs on: missions fail when it
runs out, spacewalks are a race against it, and the first upgrade is a bigger
tank. It is also small enough to finish quickly and see working in Studio.

First version:

- Every player has `Oxygen` (0 to 100) and `MaxOxygen`, owned by the server
  and replicated as player attributes.
- Parts tagged `Pressurised` (with CollectionService) mark safe zones. Inside
  one, oxygen refills; outside, it drains at a rate from `Config`.
- At 25% the client shows a warning; at 0 the character takes damage.
- A simple HUD bar on the client.
- The client never sends oxygen values; it only displays what the server says.

Done when: you can walk out of a pressurised room on a baseplate, watch the
bar drain, get the warning, and walk back in to refill.

## Setting

The base sits on an isolated dark purple, rocky planet light years from
Earth: no vegetation outside, a black sky full of stars, a bright white sun
and lower gravity. The base is a complex of domes: the main Research Dome
is the hub, joined by tiled corridors and sliding doors to the Recreation,
Bio (plants) and Equipment (laser training range) domes. The airlock and
rover bay lead outside to the solar field, comms mast and drill site, where
daily tasks cost oxygen.

## Open questions for later

- Single player missions, co-op crews, or both?
- How realistic should flight be: simple point-and-go or real orbits?
- Art style: realistic, or low-poly and colourful?
- Monetisation (game passes, cosmetics) if any.
