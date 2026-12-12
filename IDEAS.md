# Ideas and open questions

Things we noticed or put off, so they don't get lost. Nothing here is decided. Delete an item once it's done or ruled out.

## Reverse gun

- **Show the beam's route before firing.** Players currently have to guess it. A preview would make the gun easier to learn, but less of a puzzle.
- **Shorten the delay after clicking.** Working out the route takes about 0.1–0.2 s.
- **Use the torus in a gun level.** The beam already goes through the room's edges when that's shorter, but "Reverse shot" is a sealed room.

## FTL

- **The slingshot: mechanic or bug?** If FTL ends while you ride a platform up, it can throw you into the air. We're keeping it for now. To remove it, lower `mover_solid_below` in `glued_space.gd` to about 0.07.
- **Crates ignore the slowdown.** They fall and slide at normal speed during FTL. No FTL level has crates yet.
- **"Event horizon" can be skipped.** Turning through the gate at near top speed can clear the pit without the pendulum. It's hard: a scripted player managed it once in 24 tries.

## Monsters and critters

- **Nothing explains the two-sides rule.** Players have to work it out from seeing themselves and the monster repeated around the room. Watch someone new try it.
- **Same for fast monsters.** Nothing says that looking only works once they've been slowed down.
- **Tune the rule.** It needs views 75° apart, held for 1.2 s (`min_view_angle` and `turn_time` in `monsters.gd`).
- **Narrow windows make it harder.** Both copies have to fit on screen, so it can fail in a square window. Widescreen is fine.
- **A front-and-back level.** In a plain torus you can see a monster's left and right at once, but never its front and back. Mirrored and half-turn rooms allow that.

## Whole game

- **Level order.** The FTL, monster and gun levels all sit at the end, just before the sandbox. The order could introduce one idea at a time.
- **Sound.** There is none yet. First candidates: FTL charge-up, black hole hum, critter squeak, gun.

## Known bugs

- **Spawn nudge.** When a level loads, the previous level's walls stay solid for a moment and can push the player up to about half a metre from the spawn point. The cause is in `load_level()` in `glued_space.gd`.
