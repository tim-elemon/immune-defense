# Immune Defense — Agent Handoff

> **Last updated:** 2026-12-29 (keep this file current in the same commit as the work it describes)  
> **Repo:** `git@github.com:tim-elemon/immune-defense.git` (`master`; `git log` has the history)  
> **Roblox Place:** `Immune Defense` (`placeId: 87687306472457`, `universeId: 10795514867`, owner `userId: 3808287705`)

---

## 1. What This Game Is

**Immune Defense** is a 1–4 player co-op Roblox **FPS organ-defense** game themed around the human immune system. Players pick an immune-cell class in a shared medical-lab lobby, step up to a patient's bed, travel with their squad to a private server inside an anatomically shaped organ arena (Heart, Lungs, or Liver), fight 15 escalating 3D-swimming pathogen waves, win **objectives** in waves 3, 6, 9 and 12 to choose roguelike **adaptations** (followed by a 10s terrain-shifting intermission), and defend the organ from collapsing.

User preferences:
- Use **Sculta** (MCP `sculta`) for watertight `.glb` 3D models.
- Use **Roblox Studio MCP** (`Roblox_Studio`) for live asset upload/import, script sync, playtesting, and visual verification.
- Keep code lean (**Ponytail `full`** mode): smallest complete change, tests on non-trivial logic, concise replies ending with a 1–2 line skipped/risk note.
- Format with **StyLua**, test with **Lune**, build with **Rojo**, and **commit & push frequently** to `origin/master`.
- **If unsure about anything, make it adjustable and present the option to the user.** Open look-and-feel choices live in `src/shared/Tuning.luau`.
- **Keep this file updated** with lessons learned, the process used and thematic decisions (sections 8–10).
- **Never add squeaky, squelchy or high-pitched sounds.** The user finds them very unpleasant. See section 10.
- Prefer minimal, organic, hand-drawn UI (avoid flat bars/numbers/borders and hovering Hub labels).

---

## 2. Toolchain & Validation

Run all local checks before committing:

```bash
stylua --check src tests
lune run tests/smoke.luau
lune run tests/test_adaptations.luau
lune run tests/test_combat_math.luau
lune run tests/test_wave_state.luau
lune run tests/test_game_server.luau
lune run tests/test_scene_grade.luau
lune run tests/test_move_math.luau
lune run tests/test_organ_motion.luau
lune run tests/test_boarding.luau
lune run tests/test_patients.luau
lune run tests/test_difficulty.luau
lune run tests/test_progression.luau
rojo build -o /tmp/immune-defense.rbxl && rm -f /tmp/immune-defense.rbxl
```

Studio & Git notes:
- **Rojo live sync:** the user runs `rojo serve` in WSL and connects the Studio plugin. Saving a file in `src/` updates Studio at once; do not patch scripts through `execute_luau`. Rojo does not carry `ReplicatedStorage.Assets` or `MaterialService`, which live only in the place, so the user still has to **Save / Publish** in Studio. Changes to `default.project.json` need `rojo serve` restarted.
- **Asset staging path:** Roblox Studio runs on Windows and reads uploads from `C:\Users\kotaf\sculta\` (WSL/Linux mount: `/mnt/c/Users/kotaf/sculta/`). Always upload images with `assetType: "Image"` (not `"Decal"`).
- **Git sandbox:** `.git/index.lock` and network push may require running outside the sandbox; split `git add`/`git commit` and `git push`.

---

## 3. Repository Map

| Path | Role |
|---|---|
| `src/shared/Classes.luau` | 4 unlocked classes (`Macrophage`, `Neutrophil`, `BCell`, `NKT`), weapon modes, ADS FOV, shotgun pellets/spread, active abilities |
| `src/shared/Adaptations.luau` | **46** active behavioral adaptations (`Macrophage`: 13, the others 11), each **common**, **uncommon**, **rare** or, from level 7, a **mutation** (`Adaptations.WEIGHT` sets how often each is drawn; `team` cards never show up solo). No flat stat filler, no cards that trigger on your death |
| `src/shared/CombatMath.luau` | Pure math helpers (no `Vector3` global so Lune runs cleanly): hit resolution, weakpoint mult, reload/fire-rate scaling, B-Cell kill scaling & chain params, NKT hook range & 1s refund check, fire-rate check (`acceptShot`), 3D swim pose & obstacle steering |
| `src/shared/Stages.luau` | 3 stages (`heart`, `lungs`, `liver`), organ max HP, `tough` multipliers, and `mix`: which pathogens come from which wave on, and how many of each |
| `src/shared/Difficulty.luau` | Easy, Medium and Hard, multiplied by each organ's `tough` numbers in `Stages`: health, harm, speed, how much the organ regains between waves, DNA |
| `src/client/Comfort.client.luau` | The comfort switches shown at a bed. `src/shared/Comfort.luau` lists them with their allowed values; a new one needs an entry there and a row here, and is then checked, stored and carried along by itself |
| `src/client/Border.client.luau` | The flesh around the screen: the user's drawing, shown whole (`Tuning.Border`). `assets/ui/cut_border.py` cuts out its iris, tongue and tentacles, which move. HUD pieces keep `UiStyle.EDGE` away from the edge because of it, and the lower left group stands past the face (`UiStyle.PAST_FACE`) |
| `src/client/DamageNumbers.client.luau` | The numbers over enemies. The server collects them in `tally` and sends them with the `Damage` remote (`Tuning.Numbers`) |
| `src/shared/Progression.luau` | DNA costs, the ten levels, and every class's perks, gun and ultimates as data (`TRACKS`). `BUILT` says which levels work in the game yet; the others read "In development" |
| `src/server/Progress.luau` | Saves DNA, choices and comfort switches (data store `Progress`, or `Progress_Studio` in Studio) |
| `src/client/Loadout.client.luau` | Loadout screen, the small DNA helix in a match, the level-up note |
| `src/server/<Class>Kit.luau` | What a class's perks and mutations do. `GameServer` finds the file by class id and calls its functions by name with `call(player, data, "hit", …)`: `step`, `fire`, `shot`, `hit`, `landed`, `kill`, `ability`, `moved`, `switched`, `bolt`, `guard`, `drain`, `dry`, `rally`, `spend`, `pellets`, `ultimate`. All are optional. `G` is the toolbox (damage, healing, effects, zones), `data.kit` the class's own memory |
| `src/client/Perks.client.luau` | The client's half: glows through walls, the counter under the crosshair, Trap Jump, Airborne, Chemotaxis speed. Swing is in `Movement.luau` |
| `src/client/Patient.client.luau` | The patient's monitor in the top pill (organ health as a live heart trace), the alarm, and the doctors with their defibrillator. Numbers in `Tuning.Patient` |
| `src/client/Hurt.client.luau` | Red flash for each hit, and the beating flesh edge at low health. Numbers in `Tuning.Hurt` |
| `src/client/Ultimate.client.luau` | The ultimate's key (`Q` / gamepad `R3`) and its disc beside the ability; on phones the disc sits on a thumb button |
| `src/shared/WaveState.luau` | Every enemy's numbers, model, hitbox and special trait (`ENEMIES`), 15-wave progression (`wavesFor`), which waves have an objective (`hasObjective`) and when a wave is over (`endIfOver`), `ADAPTATION_DURATION = 25`, `SHIFT_WAIT_DURATION = 10`, passive organ regen (`1 HP/s`), pathogen-specific medical fatality reports |
| `src/shared/Objectives.luau`, `src/server/ObjectiveRules.luau`, `src/client/Objective.client.luau` | The objectives: names and choice; one entry with `start` and `step` per objective, props, prompts and reinforcements; panel, pointers and the use button. Numbers in `Tuning.Objectives` |
| `src/shared/Tuning.luau` | Every open look-and-feel choice in one table (touch, movement speeds, gun and camera feel, arena motion, visuals) |
| `src/shared/MoveMath.luau`, `src/client/Movement.luau` | Movement: pure maths (tested in Lune) and the controller that owns the player's velocity |
| `src/client/GunFeel.luau` | Recoil, gun kick and sway, camera lean, speed field of view, instant local tracers, dash dots |
| `src/client/FxKit.luau`, `src/client/Effects.client.luau` | All combat effects, drawn on each client. `FxKit` holds the pieces (splat, ring, strand, membrane, flesh chunks); `Effects` listens to the `Fx` remote (`shot`, `impact`, `blast`, `death`, `chain`, `strike`, `rally`, `hook`) and dresses the server's plain trap and projectile parts |
| `src/client/Sfx.luau` | Every sound in the game, behind one low-pass filter. Also removes Roblox's own character sounds |
| `src/shared/OrganMotion.luau`, `src/shared/Flesh.luau`, `src/client/ArenaMotion.client.luau` | Living arena: how each organ moves (pure maths), tagging and posing of moving parts, the per-frame client driver |
| `src/server/Travel.luau`, `src/client/Travel.client.luau` | Trips between servers: teleports with retries, what an arriving player carries, the black screen |
| `src/server/LobbyBuilder.luau`, `src/client/Lobby.client.luau` | The lobby: the server places the room and props, each client makes it live (heart traces and beeps, breathing patients, turning cells, ventilators, room hum, chime) |
| `src/shared/Boarding.luau`, `src/shared/Patients.luau` | Who boards a bed and when; random patients with illnesses that match the enemies of their organ (both tested in Lune) |
| `src/shared/Remotes.luau` | `ImmuneDefenseRemotes` folder (`FireShot`, `SwitchAmmo`, `Reload`, `UseAbility`, `UseUltimate`, `PickAdaptation`, `OfferAdaptations`, `ShotFeedback`, `SelectClass`, `Lab` (every lab request: an action name, then its values), `ReturnToHub`, `OpenHubMenu`, `Travel`, `Fx`, `OrganHit`, `Moved`: the client reports its dashes, slides and wall jumps, which some cards react to) |
| `src/server/ArenaBuilder.luau` | `buildWorld(kind, stageId, …)` builds only what this server is for: lobby (through `LobbyBuilder`), the Testing Lab (through `LabBuilder`), or one organ arena (roof and floor slabs, continuous overlapping flesh, bulging walls, spawn tunnels, bubbles) |
| `src/server/GameServer.server.luau` | Authoritative combat, multi-pellet shotgun path, `fx(kind, …)` events for the clients to draw, trap and projectile parts in `Workspace.ImmuneActiveFx`, 3D swimming enemy AI, anti-stuck failsafe, `NETosisTrap`, `Rallying Ligands`, `Clonal Strike`, `Grappling Hook`, 10s post-adaptation shift wait, `OrganHit` broadcasts |
| `src/client/InputAndHud.client.luau` | FPS viewmodels + ADS/scope + peristaltic reload, input actions, hand-drawn HUD (`Cell Integrity:`, `156×156` ability sphincter, edge-docked 11-bullet belt, inked hotbar, `[V]` owned-adaptations inspector), Hub NPC menus (`Dr. Ryan` 4-card class picker, `Dr. Bernstein` stage/diagnostic picker) |
| `src/server/LabBuilder.luau` | The petri dish, its invisible fence and lid, the room round it, the colours of the sculpted scene (`LOOKS`) and the wounded ally |
| `src/server/Lab.luau` | What the lab menu may ask for: class, cards, spawning, sample waves, clearing and the three switches. Checks everything the client sends |
| `src/client/LabMenu.client.luau` | The menu at the side of the screen (`G` / `B`), open while the local attribute `LabOpen` is set |
| `src/client/LabScene.client.luau` | The scientist: head and eyes follow you, breathing, blinking. Runs on each client only |
| `src/client/ClonalStrike.client.luau` | The B-Cell's tap and hold, the blue marks on enemies and the mark slots. Rules in `BCellKit.ability`, numbers in `Tuning.Perks` (`Marks`, `MarkView`, `HoldTime`). A bud shares its parent's mark (`kin` in `WaveState`) |
| `src/shared/Chips.luau`, `src/server/Status.luau`, `src/client/Chips.client.luau` | The status chips above the ability. **A new card or perk needs three things**: a picture and word in `Chips.LOOK`, an entry in `Status.SHOW` if it has progress or a duration, and `G.flash(player, id)` where it triggers. Cards missing from `LOOK` read ALWAYS ON in the `[V]` list. Size and number in `Tuning.Chips` |
| `src/client/TouchControls.client.luau` | Phone/tablet buttons. Drives the same `InputAction`s as the keyboard through scriptable `InputBinding`s, moves HUD pieces out from under the thumbs, optional auto-fire |
| `src/client/EnemyAnimator.client.luau` | 60 FPS swim/wag/attack animations + glow that follows the organ's rhythm |
| `src/client/UiStyle.luau` | Inked wine-crimson & cream palette, `FredokaOne`/`Nunito` organic fonts, uploaded UI sprite IDs, `cellImageForRatio` |
| `tests/` | `smoke.luau`, `test_adaptations.luau`, `test_combat_math.luau`, `test_wave_state.luau`, `test_game_server.luau` (runs the real server script against stand-in Roblox services) |
| `assets/sculta/` | `.sculta` source scripts, `.glb` exports, `.png` previews. `fx_props` holds the loose pieces used by effects (nucleoid, chunk, shred, claw) |
| `src/shared/SceneGrade.luau`, `src/server/BioDetail.luau` | Colour grade per place; generator for villi, capillaries, tendons and beads |
| `assets/textures/` | Tissue colour maps, baked PBR maps, light shaft, and `bake_pbr.py` that makes them (needs numpy and pillow). `bake_models.py` paints the Sculta models (after `assets/sculta/facet.py` made them low poly), `make_fx.py` draws the effect sprites (both also need scipy) |
| `docs/design-notes/` | The review page for the user (see section 8): `export.luau` collects every ability, perk, gun, ultimate and card from the game into `items.json`, `index.html` shows them and keeps the notes |
| `assets/audio/make_sfx.py` | Synthesises all sounds and refuses to write one with a high pitch in it, a combat sound that starts slowly or a muffled one (needs numpy and scipy) |
| `assets/ui/` | Hand-drawn HUD PNGs (`abilityready.png`, `abilitydown.png`, `ammocounter.png`, `ammocounter_empty.png`, `ammocounter_bullets.png`, 6 `cell*.png`, `hud_slot*.png`) |

---

## 4. Current Game State

### Playable Classes (all 4 unlocked)
| Class | Weapon | Active Ability (`[F]`) | Key Mechanics |
|---|---|---|---|
| **Macrophage** | 3-mode bio-rifle (`[1]` Phagocyte, `[2]` Cytokine CC, `[3]` Repair heal) | **Rallying Ligands** (`14s` CD) — team fire/move/reload buff | Versatile rifle; mouse wheel / `1-3` swaps modes |
| **Neutrophil** | Oxidative SMG (`Burst`) | **NETosis Trap** (`18 HP` cost, `0s` CD, max 2) — 3D chromatin snare sphere | `-4 HP/s` drain, `+22` kill-heal, pulls enemy aggro |
| **B-Cell** | **Antibody Sniper** (`72` dmg, `0.95s` CD, `2.2s` reload, `6` mag, `adsFov = 30` + scope overlay) | **Clonal Strike** (`16s` CD) — **tap** to mark the species under the crosshair (up to 3, free, tap again to unmark), **hold** 0.4 s to hit **every enemy of the marked species**, one after the other within 0.7 s (`landStrikes`, `Tuning.Perks.Strike*`) | `1` on-kill chain bolt; passive `+5%` max-HP ability dmg per `10` kills (`25%` base, capped at `100%`, shown live inside ability sphincter) |
| **Natural Killer T (`NKT`)** | **Perforin Shotgun** (`7` pellets × `16` dmg, `82` range, `0.62s` CD, `6` shells) | **Grappling Hook** (`6.5s` CD) — pulls you all the way to the terrain it hits, or pulls the enemy all the way to your face | Killing a hooked enemy within **`1.0s`** refunds hook cooldown immediately |

### Stages & Pathogens
- **Order, easiest first:** lungs, liver, heart (`Stages.LIST`; the lobby shows the wards in that order). The lobby widens by one ward per entry.
- **Difficulty is the bed:** each ward has an Easy, a Medium and a Hard bed. Harder means more enemies first (×1, 1.3, 1.7; liver ×1.1, heart ×1.2 on top) and slightly tougher, faster ones second. Between waves the organ regains 50%, 25% or 0% of what it lost.
- **Squad size** (`Tuning.Waves`): one player faces 0.6 of the wave list, and each teammate adds 0.5. A whole match pays about 1.5 times the DNA it did with 10 waves; the level costs were left alone. Bigger waves come in faster, not for longer. At most 20 are alive at once solo on Easy, never more than 60; the others wait.
- **Spawns:** every hole is at least 135 studs from the organ, twice the longest enemy shot, and holes within 70 studs of a player stay shut. Far from their target enemies swim 1.6 times as fast, so waves do not drag. No wall is closer than about 190 studs.
- **Who comes when** is each stage's `mix`: first wave and weight. Melee and ranged weights are separate. `Tuning.Waves.Ranged` (0.08) is the share of a wave that shoots, half of what it was, and nobody shoots in wave 1.
- **Heart** (360 HP): Staph, Strep, Salmonella (3), Trypanosoma (5), Candida (7); shooter E. coli (2)
- **Lungs** (380 HP): Strep, Staph, Influenza (3), Aspergillus (6); shooters Klebsiella (2), Tuberculosis (8)
- **Liver** (400 HP): Salmonella, Staph, Strep, Candida (5), Entamoeba (7); shooter Klebsiella (2)
- **Special enemies** (numbers in `Tuning.Enemies`):
  - **Influenza**, a pack of 4 tiny fast ones out of one hole. Each is worth a quarter of a kill.
  - **Aspergillus** hunts players, swells for 0.7 s next to one and bursts. Shoot it first and the burst hurts the enemies around it instead, never players.
  - **Entamoeba**, a slow giant with 300 HP that takes 60 HP off the organ. Worth two kills.
  - **Candida** leaves two buds when killed. All three together are worth one kill. It does not split when it reaches the organ.
  - **Trypanosoma** hunts players, stands still and stares for 0.55 s, then charges in a straight line. Dash sideways.
- **Objectives** come in every third wave but not the last, never twice the same in a match (`Tuning.Objectives`; `Only` forces one to try it out). Each is announced in a 6 s pause. Won: everybody picks a card once the wave is clear. Lost: no card, one free reroll. The wave stays open until it is won or lost, and reinforcements worth no DNA keep coming.
  - **Second Front:** a lymph node with its own health. Every second enemy goes for it (`enemy.front`). Lasting 70 s wins.
  - **Hemorrhage:** wounds in floor, walls and ceiling bleed the organ. Hold `E`, or shoot them: Repair needs 3 shots, any other gun `WoundShut` damage. The ceiling only bleeds if somebody's gun reaches 150 studs.
  - **Oxygen Run:** carry red cells from three arteries to the organ. No ability while carrying, a hard hit or death drops the cell.
  - **Tumor:** `TumorCell`s sit still and divide every 14 s. Kill all before there are `TumorMost`. When the last one dies it comes back elsewhere, `Spreads` times and larger each time, because one Clonal Strike or three sniper shots ended it within 3 s. Each cell that arrives divides after about `DivideFirst` s, so even the fastest player sees it happen. Only the cells it seeds pay.
  - **Gene Splice:** the strand asks for the partner of a base (A–T, C–G); the four bases stand around it, `E` places one. A wrong one costs `GapSlip` seconds. Half of the time (`RnaChance`) it is copied into RNA, where `U` stands in for `T`.
  - **Nerve Relay:** carry a signal from nerve to nerve before it fades (time by distance, `RelayPace`). It jumps by itself to a teammate who is nearer to the next nerve, so a squad forms a chain. If it fades it waits at the last nerve reached.
  - **Plaque:** deposits with health that grows back `PlaqueWait` s after the last hit. That wait is longer than every reload.
  - **Pacemaker:** somebody has to stand near it for `PaceHold` s in all. Its beats run over the ground (`draw.beat`) and come faster; whoever has something under their feet when one passes is hurt and costs progress (`G.harm`).
  - **A new objective** needs an entry in `Objectives.LIST`, one in `rules` (with `shot` if firing at it matters), and its props in `Assets.ObjectiveProps`. Things on the ground use `ground`/`floorAt`, on walls and ceiling `surface`; both keep them on the moving flesh.
- **A new enemy** needs: an entry in `WaveState.ENEMIES` and a fatality report, a line in a stage's `mix`, an illness in `Patients.ILLNESSES`, a tube in `LobbyBuilder.SPECIMENS`, and its model. The lab buttons and the stage menu follow by themselves.
- Passive organ regen: `1 HP/s` during a wave. Medical defeat screen reports the killing-blow pathogen.

### Core UX, HUD & Controls
- **Servers:** one Roblox place, three kinds of server. The public **lobby**, a private **match** per squad, and a private **lab**. The first player to arrive decides the kind from their teleport data (`Travel.read`), which is only trusted on a reserved server or in Studio. `Workspace.Phase` starts as `Hub`, `Waiting` or `Testing` accordingly.
- **Lobby:** three wards at the far wall, each with one bed per difficulty. The harder the bed, the sicker its patient. Every bed has a random patient (name, age, pulse, one or two illnesses); when a squad leaves with a patient the next one is admitted. Stepping on a bed's pad starts a countdown (15 s, 5 s when four are on), then that group travels together. Left wall: four tubes with the playable cells, `E` at a tube takes that class. Right wall: a tube for each kind of enemy. Back wall: the Testing Lab door with its own pad, and two sealed doors (Wing B, Wing C) kept free for later features. `Dr. Ryan` opens the class comparison, `Dr. Bernstein` shows what lives in each organ. The match waits up to 20 s for the squad, and everyone returns to a lobby 12 s after the final report.
- **Comfort switches:** `ComfortStill` and `ComfortSmooth` are player attributes that travel with the player. If anyone in the squad wants stillness, `Workspace.ArenaStill` is set and `Flesh` leaves everything at rest. The smooth look swaps `HepaticTissue` for a rust-tinted `AlveolarMembrane` and hides villi, beads and bubbles.
- **DNA and levels:** each class has its own DNA. A kill gives its killer 1 × the difficulty's DNA number (1.65 on Easy lungs, 2.44 on Hard heart; harder beds also have more to kill, so a whole solo match is about 280 against 850) and everyone else in the squad a third. It is kept after a defeat; the lab gives none. Burn kills count for whoever lit the fire. Ten levels cost 8,100 DNA in total.
- **All ten levels work:** 2 and 4 are boosts, 3 and 5 perks, 6 and 8 one reroll each per match, 7 adds mutations to the cards, 9 is a second gun, 10 an ultimate. Everybody counts as level 10 in the lab.
- **Level 9 guns** (`GUNS` in `Classes.luau`): each keeps its class's ammo types and changes the numbers, so every card and perk still works. Glob Mortar lobs shots that burst (its Repair globs heal the player too), Acid Spray hits everything in a cone, Repeater is a fast rifle without a scope, Double Barrel fires two huge shots and throws the player back. The player attribute `Gun` names the one in use ("" is the usual gun); always ask `Classes.getMode(class, mode, gun)`.
- **Ultimates** (level 10, numbers in `Tuning.Perks`): the server handler `UseUltimate` checks the wait, then the kit's `ultimate` does the work and returns how long until the next one and how long this one lasts, or nothing if it cannot start (nobody in reach, too little health: then it costs nothing). `G.ulting(data, id, now)` asks whether one is running. Attributes: `Ultimate`, `UltReadyAt`, `UltUntil`. The wait survives death, the effect does not. Neutrophil ultimates cost half of full health and are ready again after 15 s or when they end. In the lab the wait is 5 s.
- **The patient:** `Patients.vitals(share)` turns organ health into a pulse (72 to 180) and a state: stable, unstable (65%), critical (40%, alarm and banner), arrest (22%). In arrest the doctors go through call, charge, "Clear!", shock and answer every 14 s. It is only drama: a shock heals nothing. The voices are Roblox's `AudioTextToSpeech`, translated automatically; the lines are also written on screen.
- **Hurt:** `hurtPlayer` sends `Fx "hurt"` to that player only. Drains, prices paid in health and blocked hits do not flash.
- **Loadout:** `Q` / gamepad `Y` / tap at a cell tube, or the button on Dr. Ryan's cards. Choices are free to change, in the lobby or the lab only; the server checks the level.
- **Saving:** on leaving, before every trip, every 2 minutes and at shutdown. Clients read the player attributes `Dna_<class>`, `Picks_<class>`, `Level`, `Rerolls` and `ProgressState`.
- **Illnesses are flavour only.** Every match in an organ uses all of that organ's enemies.
- **Living HUD:** `UiStyle.squirm` leans and squeezes the hand-drawn pieces by 1 to 2 degrees and about 2 percent, more when the cell is hurt. `Tuning.Feel.Squirm` scales it, and Roblox's Reduce Motion setting turns it off. The ammo belt only sways, because rotated parts are not clipped.
- **Next drawings:** `docs/ui-art-list.md` lists every UI piece the user will draw, with file names and canvas sizes. Wire them in as they arrive.
- **Boost:** the player attribute `Boost` (1 = none) speeds up walking, firing and reloading and raises damage. Trap Jump and Second Wind write it (`windStep` in `NeutrophilKit`), the server and every client only read it.
- **Second press of an ultimate:** `UseUltimate` asks the kit's `recast` before it checks the wait. Swallow uses it to spit; the button turns gold and says SPIT.
- **Macrophage level 3 has only two perks.** Bedside Manner was removed on the user's wish. `Progress.pick` ignores saved picks that no longer exist, so perks can be taken out safely.
- **Perks in the lab:** `G` / `B`, then CELL. Every level is open there and nothing is saved.
- **Testing Lab:** a petri dish 300 studs wide on a scientist's bench. `G` / `B` opens a menu with four tabs. ENEMIES: pick kinds and an amount (1, 5, 10, 20) or a sample wave of any organ, bed and wave number; at most 40 at once. CELL: class, perks, gun, ultimate. CARDS: every adaptation, strongest first. TASKS: start any objective as in a match, without a reward (the lab has no organ, so a lymph node stands in for it, and no reinforcements come). Switches: STANDING STILL (default) or ALIVE, CAN'T DIE, NO COOLDOWNS. They count for everyone in that lab. The only way out is holding the leave button for a second. The menu says so too: picked enemies have twice their usual health (`Tuning.Lab.Health`); a sample wave has the real numbers. Everything adjustable is in `Tuning.Lab`.
- **Combat HUD:**
  - Top-center minimal pill (organ HP bar, pathogen count; shows `SHIFTING ARENA · [V] ADAPTATIONS` + countdown during the `10s` post-adaptation shift wait).
  - **The border holds two HUD pieces** (children of `ScreenBorder.Flesh`, placed in the drawing's own 1920 x 1080 pixels, so they breathe with it): the cell sprite in the round window at the top right (`cellhealthy` shown **only at max HP**, `cellslightlydamaged` for `< 100%`), and the ultimate between the teeth at the lower left. The two hands at the bottom stay free: the ammo tiles end above them.
  - Lower left, past the face: level, chips and the **`156×156`** hand-drawn sphincter ability icon (`abilityready` / `abilitydown`).
  - Bottom-center inked-organic weapon hotbar.
  - Bottom-right edge-docked **11-bullet cartridge belt** (no numbers, no `"ammo"` text; textured amber-rose parchment backing exposed as % drops; bullets return bottom-to-top during reload).
  - Left **`ADAPTATIONS [V]`** sidebar + **`[V]`** scrollable modal showing full descriptions of chosen adaptations.
  - Roblox default top-right CoreGui health bar is **disabled**.
- **Movement** (numbers in `Tuning.Movement`) keeps its velocity: speed above a run fades by a share per second (`GroundDrag`, `AirDrag`, `SlideDrag`), never in a jump. A dash is a push to `120` that whatever comes next starts from; the part above `MaxSpeed` (`95`) fades faster (`OverDrag`). Letting go of the keys coasts to a stop (`GroundStop`). Run `38`, no sprint. Slide (`C` / `Ctrl` / gamepad `B`, held, steerable, can be held before landing and turns fall speed into slide speed), jump out of a slide with a boost, up to 4 wall jumps before touching ground, 2 dashes (`Shift` / `L3`, two dots under the crosshair), slow fall along walls, holding jump keeps hopping. There is no standing crouch. The hub uses a calm walk at `24` without slide or dash.
- **Grappling hook:** the server decides what was hit. Enemy: aim assist of `NKT_HOOK_ASSIST` studs, flies in at `NKT_HOOK_PULL_SPEED`, stays stunned `NKT_HOOK_FACE_GAP` studs from your face for `NKT_HOOK_HOLD` seconds and follows you meanwhile. Terrain: `Movement.reel` flies you straight to it; jumping lets go early and keeps the speed. A miss costs no cooldown. `Killer Slam` lands when the pull arrives. Numbers: `CombatMath.NKT_*` and `Tuning.Movement.Hook*`.
- **Living arena** (`Tuning.Arena`): floor, walls and ceiling follow one motion field per organ. Heart: double thump that spreads outward, walls squeeze and twist. Lungs: the whole room fills and empties. Liver: slow crawling waves. Between waves the floor takes a new shape over 7 seconds.

- **Touch (phones/tablets):** `FIRE` (drag off it to keep aiming), `AIM`, `RELOAD`, `JUMP`, `DASH`, `SLIDE` (tap; it holds until you jump or tap again), `AUTO` (auto-fire, off by default) and the ability sprite. `JUMP` is ours and sits where Roblox's button would be. Hotbar slots are tappable, tapping the top pill opens the lab menu or the adaptations list, and tapping outside a menu closes it. The whole HUD shrinks to fit (`UiStyle.fitToScreen`). Landscape only.

---

## 5. Uploaded Roblox Asset IDs (Verified)

### UI Sprites (`UiStyle.luau`)
- Ability frames: `AbilityReady` `127280742030273`, `AbilityDown` `118137008252101`
- Ammo belt: `AmmoCounterEmptyV2` `130105636848314`, `AmmoCounterBullets` `83055074920882` (legacy flat empty: `92322022130084`)
- Hotbar slots: `ImmuneHudSlotV2` `125327624128567`, `ImmuneHudSlotSelectedV2` `109430215027860`
- Cell Integrity: `Healthy` `92443945294202`, `SlightlyDamaged` `97907492444780`, `Damaged` `118947428105654`, `Hurt` `121129361061022`, `Critical` `103654906534015`, `Dead` `102329620900248`

### 3D Sculta Models (`ReplicatedStorage.Assets`)
- **Everything is low poly since the facet pass.** Three uploads hold all the models: `LowEnemies` `131079763906391` (11 enemies and the effect pieces), `LowGuns` `131393230343798` (8 guns), `LowLobby` `75072394100656` with newer textures from `LowLobby2` `83307706980399`. A part is called `model__part` in there and plain `part` in the place.
- **Objectives:** `LowObjectives` `102725225004081` (tumor and props) with the masks in `LowGlow3` `79689773011616`; `LowObjectives2` `103449769577412` (strand, base, nerve, plaque, pacemaker), all with a plain `TextureContent`, `base`, `nerve_core` and `pacer_can` without any; in the place `TumorModel` and `ObjectiveProps`.
- **Glow masks** come as the colour of a helper upload with one triangle per mask: `LowGlow` `88113355603239`, lobby cells `LowGlow2` `99695578688243`. Read the ids off its `SurfaceAppearance`s. Parts that glow all over use plain white `84113290846909`.
- In the place: `MacrophageGunModel`, `NeutrophilSmgModel`, `BCellSniperModel`, `NktShotgunModel`, `MacrophageMortarModel`, `NeutrophilSprayModel`, `BCellRepeaterModel`, `NktDoubleModel`; `EColiModel`, `StaphModel`, `StrepModel`, `TuberculosisModel`, `SalmonellaModel`, `KlebsiellaModel`, `InfluenzaModel`, `AspergillusModel`, `EntamoebaModel`, `CandidaModel`, `TrypanosomaModel`; `FxProps`; and `Lobby` with one model per prop (pivot at the origin on the floor, front towards +Z, solid parts use box collision).
- All three organs are plain blobs on a pedestal (`placeOrganObjective`), on the user's wish; the sculpted heart is gone. `AmmoGlobModel` `103681237041206`.
- **The hub props are the smooth ones** (`Assets.Lobby`, copied from `ServerStorage.SmoothModels.Lobby`). The low poly versions (`LowLobby`, `LowLobby2`) had no colour in the game and the user wants the old look.
- The bodies of E. coli, Strep, Aspergillus (and its spores), Candida and Trypanosoma use a plain `MeshPart.TextureContent` instead of a `SurfaceAppearance`, so they have no glow mask. So do the tumor, the artery, the red cell, and the muscle and casing of `MacrophageGunModel`: their texture packs never arrived and they were grey. The nucleoid knot has the skin of its smooth forerunner.
- Monitor traces: heartbeat `95404096532107`, breath `132813666037566`
- The smooth models from before are in `ServerStorage.SmoothModels`, even older ones in `ServerStorage.OldModels`; both can go once the user is happy.
- **Colour, normal and roughness come inside the GLB. Glow does not:** set `SurfaceAppearance.EmissiveMaskContent` by hand in Edit mode.
- Gun parts named `chamber` have no colour map, so code can recolour them per ammo type.
- Effect sprites: ring `72592224779438`, splat `88165432230275`, strand `96830915674614`. Hurt edge `80945638270378`

### PBR `MaterialVariant`s (`MaterialService`, `StudsPerTile = 22`)
All maps are baked from the colour maps by `assets/textures/bake_pbr.py`. Maps can only be set in Edit mode, and they live only in the place.

| Variant | Colour | Normal | Roughness | Glow mask |
|---|---|---|---|---|
| `CardiacTissue` | `113301048830782` | `119413149495298` | `112540730467415` | `114686981408846` |
| `AlveolarMembrane` | `80536833070242` | `93409670415511` | `116954707455361` | `71189809665297` |
| `HepaticTissue` | `133838195691352` | `105972552149816` | `74869599251642` | `92271834249809` |
| `CardiacRib` | `89021098957663` | `81137290111385` | `112844370550618` | none |
| `BioLabMembrane` | `99156248725966` | `119430295951764` | `104260428062914` | none |

- Light shaft beam texture: `111117466731984` (`119431423873329` is an unused first try with the streaks across the beam). Villus mesh: `VillusModel` `135996751445444`.

### Audio (`Sfx.luau`, made by `make_sfx.py`)
- Lobby: Beep `79663410255395`, Chime `77261442177365`, Ventilator `106014462352099`, Room hum `124400784521951`. From above the arena: Alarm `90291887976077`, Charge `122859532632060`, Shock `127992178018396`. Own heartbeat `82457526383421`. Defeat: Flatline `84664650169570`
- Guns: Macrophage `87615039417429`, Neutrophil `124619454588365`, B-Cell `88380476225135`, NKT `110712166520716`, Mortar `101666682668426`, Spray `108465010929478`, Repeater `82676430165757`, Double Barrel `108240217792208`
- Hit `85104445466635`, Weakpoint `127804572967614`, Kill `89848463272041`, Whoosh `78432040715013`, Land `106423285688749`, Reload `70969558609542`, Hook `124077584601916`, Footstep `127180965396646`
- **Pickups and buffs:** all 56 cues are one upload, `73790124240099`. New ones go to the end of `CUES`: they share one random generator, so anything earlier would change every sound after it. `src/shared/CueTimes.luau` (written by `make_sfx.py`) says where each lies in it, `Sfx.cue` plays one, `Chips.SOUND` says when. To change one: edit `CUES`, run the script, upload `cues.wav`, put the new id in `Sfx.IDS.cues`.
- Organ damage: Heart `89344777619476`, Lungs `127469869554392`, Liver `128100524990138`

---

### Scene look (where each layer lives)
- **Grade, fog, bloom, ambient:** `src/shared/SceneGrade.luau`, one entry per organ plus `hub` and `lab`, applied by each client from `syncCameraLock`. The server sets no lighting.
- **Small detail:** `src/server/BioDetail.luau`, the generator of the `ProceduralModel` named `ProceduralBioVfx`. It raycasts onto arena parts that never move between waves and shares meshes and materials so the engine batches them.
- **Light shafts:** `addVolumetricShaft` in `ArenaBuilder` (one textured beam each, no shadow-casting light).
- **Capillary pulse:** `EnemyAnimator` drives `EmissiveStrength` on the tissue materials with the heartbeat.
- **Strength of each layer:** `Tuning.Visuals`.

---

## 6. Key Gotchas (Do Not Regress)

0. **Server timestamps use `Workspace:GetServerTimeNow()`, never `time()`**, because clients compare them to their own clock and `time()` differs per machine.
1. **No `Vector3` inside `CombatMath.luau`** — keep functions on pure numbers so Lune unit tests run outside Roblox.
2. **All transient FX belong in `Workspace.ImmuneActiveFx`** — `clearEntities()` wipes it on victory and defeat so `NETosisTrap` never lingers.
3. **Hitbox lookups use `findEnemyAncestor(inst)`** (not `FindFirstAncestorOfClass("Model")`), because Sculta models nest inside a `Visual` child model.
4. **Collidable terrain hills use native `Enum.PartType.Ball`** (not `SpecialMesh(Sphere)` on blocks, which create invisible 90° ledges).
5. **Arenas are sealed by solid `880×28×880` `DomeCapCenter` + `880×18×880` `ArenaFloorCap`** with tall upright `OrgWall_*` cylinders (zero sky gaps, zero wall-tilt snagging).
6. **The lab's glass is as high as the wall that stops you** (`Tuning.Lab.Glass`), with a lid at the same height. It was a low rim with an invisible wall above it, and jumping over the visible edge felt like clipping through.
7. **Always reset `CameraType = Custom` & `CameraSubject = ownHum`** when alive (prevents stuck organ-spectate camera).
8. **Pre-existing asset warning:** Studio console occasionally logs `102286707305265` (`No asset content representation found`); this predates Milestones 12–14.

---

## 7. Open Items & Suggested Next Checks

- **Decided:** the cut Macrophage `Overclocked Golgi` slot stays empty for now.
- **Decided:** B-Cell kill scaling is additive (`+5%` per `10` kills, capped at `100%`), resets every run, and ignores Testing Lab kills.
- **Decided:** phones are a target platform. Touch controls were checked in Studio's iPhone 17 Pro simulator, not yet on a real phone.
- **Open for the user:** how heavy the velocity movement should feel (`GroundAccel`, `GroundStop`), and how long a dash's speed lasts (`GroundDrag`, `AirDrag`, `OverDrag`).
- **Not checked:** the reworked adaptation cards, the 23 perks, the 8 mutations, the 4 level 9 guns and the 12 ultimates in a real wave or with a second player. Tests play each one against lab dummies.
- **First guesses to test:** every perk and mutation number (`Tuning.Perks`), the card numbers in `CombatMath`, `Adaptations.WEIGHT`, everything in `Tuning.Climb` (wall pairs, gap, heights, shelves), `Tuning.Waves`, `Tuning.Sound.Guns`, level costs, `TEAM_SHARE`, `SMALL` and `LARGE` (`Progression.luau`), the three difficulties (`Difficulty.luau`) and each organ's `tough` (`Stages.luau`).
- **Open options for the user** (all in `Tuning.luau`): auto-fire on by default, aim or slide as hold instead of tap, button size, everything in `Tuning.Movement`, `Tuning.Feel` (set parts to 0 for motion sickness) and `Tuning.Arena`, and the strength of each visual layer (`Tuning.Visuals`: grade, bloom, vein glow and pulse, light shafts, amount of detail).
- **Not checked:** the five new enemies in a full match or with a second player; their numbers are first guesses (`WaveState.ENEMIES`, `Tuning.Enemies`, each stage's `mix`).
- **Not checked:** frame rate of the new visuals on a real phone. The arena gained about 1,000 small parts; lower `Tuning.Visuals.Detail` first if phones struggle.
- **Balance to watch:** players are much faster than before, so enemies hit them less often. Enemy numbers have not been changed for this.
- **Not checked for the movement and arena work:** a real phone, a gamepad, two or more players, and how fair hits feel against moving walls with high ping.
- **Performance warning:** the server moves every enemy visual every frame, which may be heavy at wave 10 with 4 players.
- **Open options from the model, effects and hook pass:** `Tuning.Sound` (`Volume`, `CutAbove`), `Tuning.Visuals.Gore`, `Tuning.Movement.Hook*`, `CombatMath.NKT_HOOK_*`.
- **Not judged by ear:** the agent cannot hear. Sounds were checked only by measuring them, so the user must say how they feel.
- **Live checks still worth doing during next playtest:**
  - NKT kill within `1.0s` cooldown refund and `double_lash` in a real wave.
  - B-Cell scoped `BCellScope` ADS overlay + on-kill chain bolt + multi-enemy `Clonal Strike` in a real wave.
  - Full `10s` post-adaptation `SHIFTING ARENA` countdown + opening `[V]` owned-adaptations modal.
  - Preloading `UiStyle.CELL_SLIGHTLY_DAMAGED_IMAGE` (`ContentProvider:PreloadAsync`) so it never flashes blank on first hit.
  - `AllyDummy`'s `ALLY` `SurfaceGui` square currently protrudes flat off the curved green ball side.

---

- **First guesses to test:** everything in `Tuning.Objectives`, the 15 waves (`TOTALS`, `INTERVALS`) and how the first two waves without a card feel.
- **Not checked for the objectives:** two or more players, a real phone, a gamepad (use is `DPadUp`).

## 8. Process

1. Read the code a change touches, then reproduce the problem (headless test or live playtest) before fixing it.
2. Make the smallest complete change in `src/`; Rojo syncs it.
3. Run the checks in section 2, then playtest through the Studio MCP: `start_stop_play`, read state with `execute_luau`, act with `user_mouse_input` / `user_keyboard_input`, look with `screen_capture`, and read `get_console_output`.
   - **Bots:** fire scriptable `InputBinding`s on the actions in `ReplicatedStorage.ImmuneDefenseControls` (`Jump`, `Slide`, `Dash`, `Fire`, `Ability`) and `PlayerModule.InputContexts.CharacterContext.MoveAction`. This runs the real controls.
   - **Movement changes need a stuck survey:** drop the bot at random spots, count those it cannot leave, then let it play randomly and measure the longest standstill. Do it in all three organs. Keep the bot alive, and count only while `Phase` is `Wave` (Defeat locks movement). `ReturnToHub` is ignored during a wave, so restart Play to change organ and confirm `Workspace.StageId`.
   - **Look at effects** by firing the `Fx` remote from the server in a loop while capturing the screen.
   - **Model pass:** sculpt in `assets/sculta`, run `facet.py` (triangles per part), then `bake_models.py`, upload through Open Cloud, set the glow masks, match the old model's size and pivot, then judge it in first person in an arena, not only in the bright lab.
   - **Design notes from the user:** they review abilities, perks, guns, ultimates and cards on a private page (artifact `94d4669b-2074-4391-8716-fa53c8aa4ee0`, source in `docs/design-notes/`). Read the notes with `db_list`, collection `notes`: one document per id with `verdict` and `text`. After a change, answer in the same document (`reply`, one sentence, and `done: true`; use `update`, so their note stays). When a name, text or card changes in the game, run `lune run docs/design-notes/export.luau` and publish `items.json` again.
   - **New HUD or menu?** Add it to `docs/ui-art-list.md` in the same commit: the user draws from that list.
4. For phones, set a device with `StudioDeviceSimulatorService:SetDeviceAsync("iphone_17_pro")` in Edit mode before pressing Play.
5. **Several players:** from Edit, `StudioTestService:ExecuteMultiplayerTestAsync(n)` opens a server and `n` clients as extra Studio instances (`list_roblox_studios` shows their ids). End it with `EndTest` on that server. These clients cannot teleport.
6. **Trips:** a normal Play session does teleport, but the destination runs the version last **saved to Roblox**, not the open edit. To test a match or the lab without saving, let `Travel.read` return that kind for a moment, and put it back.
7. Update this file, commit, push, and give the user the options that are still open.

---

## 9. Lessons Learned

- **A strange bug in a playtest can be Studio, not the game.** Studio's shortcuts stay active while playing. `Ctrl` (slide) + `A` selects everything in the client's `Workspace` (blue outlines), `Ctrl` + `D` duplicates it: a second body of the player, a floating gun, enemies the server does not know. While something is selected, `F` is Studio's "focus on the selection", so the ability can seem dead. Check first with `#game:GetService("Selection"):Get()` on the client and compare the children of `Workspace` on client and server. A game script cannot clear the selection (`PluginSecurity`). Slide with `C` in Studio, or remove those shortcuts there; the real Roblox app has none of them.
- **"In the air" is measured from what is under the feet,** not from the floor of the arena, or the top of a pillar becomes a safe place.
- **`InputAndHud` is near Luau's 200-local limit.** Put new client features in their own script and find HUD pieces by name.
- **Squeaky is a pitch, muffled is missing noise.** We first avoided squeaks by cutting everything above 1.8 kHz, which also removed the crack that makes a gun feel close. Noise has no pitch, so it may go up to 15 kHz; only high *tones* are banned.
- **Saturate the crack, not the whole mix.** Driving everything together let the bass win: 2% of the energy was crack, against 25 to 50% now.
- **One player per sound cuts its own tail.** Fast guns need several voices taking turns, and a limiter behind them.
- **Measure from the objective when placing spawns.** Placing them as a share of the wall's distance put some 28 to 80 studs from the organ, inside the enemies' firing range.
- **Save what was earned, not the total.** `Progress` adds new DNA to whatever is stored. A trip has two servers saving the same player around the same moment, and a total from the older one would undo the newer one.
- **A failed load must not look like an empty save.** The player keeps earning, choices are refused, and the next save still only adds.
- **Studio screenshots leave out every `BillboardGui`**, including proximity prompts. Check those by pressing the key or by eye.
- **One `UIScale` directly under a `ScreenGui` scales every offset** while centred and edge-anchored panels stay in place. No per-menu work needed.
- **Check held input with `InputAction:GetState()`, not `IsKeyDown`.** The slide used `IsKeyDown`, so it ended instantly on gamepad and touch.
- **`Humanoid.MoveDirection` is always full length**, however far the stick is pushed, so it cannot tell a walk from a run.
- **`StarterGui.ScreenOrientation` is copied over `PlayerGui`'s at start-up**, so set it on the place (it is in `default.project.json`).
- **Release touch buttons from `UserInputService.InputEnded`**, not the button, or a thumb sliding off drops the hold.
- **Simulator clicks are shifted by the phone's safe area:** on the iPhone 17 Pro, add `(62, 20)` to a button's `AbsolutePosition`.
- **The server resets a faked `Phase` attribute straight away.** Fake it on the client when you only need to see a screen.
- **An `Atmosphere` always mixes in sky colour and switches off `Fog`.** Inside an organ that turned everything distant grey-blue. `SceneGrade` takes it out of `Lighting` there and uses fog.
- **A `Beam` samples its transparency only at segment ends.** With `Segments = 1` and transparent ends the old light shafts were never visible. A beam's texture runs along image Y.
- **Sun shadows linger in the light grid** after switching scenes, as hard dark blocks. The organs and the lobby use no sun (`Brightness = 0`), only ambient and point lights.
- **`applyBioMaterial` with a real variant replaces a `Neon` fallback.** Pass `"__none__"` when a part must glow.
- **A `MaterialVariant` does nothing on a mesh that has a `TextureID`.** Use a `SurfaceAppearance`. A variant only shows when the part's `Material` equals the variant's `BaseMaterial`.
- **Place detail by raycasting the real walls**, which are about 40 studs thick; the old veins were buried inside them.
- **Judge lighting from the player's position.** A capture from a far camera shows light-grid artefacts that players do not see, and the reverse.
- **The server must never write a living player's `CFrame`.** The old shifting hills did, from an out-of-date copy, and that was the main cause of getting stuck.
- **Being unable to fall counts as standing.** Without that rule a player wedged between a hill and a wall is "in the air" for ever and cannot jump.
- **A grey or white model may be Roblox's fault, not a slow download.** A `SurfaceAppearance` needs a compressed texture pack that Roblox makes itself, and for some images it never does (`No asset content representation found`); the same image works as a plain `MeshPart.TextureContent`. `PreloadAsync` says `Failure` for good and bad ones alike. Line up all models and look at them a while after every upload, before telling the user it is done.
- **"It does not work" can mean "it never comes up".** Engulf worked in every test and failed in every match: at 20% health a Phagocyte shot kills before the window opens. Play a card in an ordinary wave (`playWave` in `tests/test_game_server.luau`), not only on dummies.
- **Studio screenshots leave out every `BillboardGui` with `AlwaysOnTop`** (the B-Cell's marks, the weak point rings). To check how one looks, turn that off for the picture. A `BillboardGui` inside a model also needs its `Adornee` set to a part, or it does not show at all.
- **Standing still on purpose is not being stuck.** Enemies hovering at `Tuning.Enemies.BiteFrom` were thrown about by the rescue for stuck ones, until holding still reset its timer.
- **Collisions must never add speed.** Physics pushing a player out of a wall turned 56 into 77. Only `Movement` and `Movement.launch` may raise speed.
- **The floor may not drop faster than gravity**, or players float off it at every beat. A test checks this.
- **Moving scenery needs no network traffic** when it is a pure function of `GetServerTimeNow()`. The server poses its own copy in a `WorldModel` for hit tests.
- **Parts welded to an anchored part follow `BulkMoveTo`**, so detail rides on the flesh for free. An anchored part's `AssemblyLinearVelocity` tells `Movement` how fast the surface moves.
- **Switching off the Humanoid's jump also removes Roblox's touch jump button.** Jump is therefore our own `InputAction` with its own button.
- **Luau reads a local used above its declaration as a global `nil`.** Lune does not load client scripts, so only the Studio console shows it. Read the console after every client change.
- **One world per server.** The lobby used to live inside the match world, so one player entering the lab or starting a match moved everyone. Now a server builds one thing and has one `spawnPos`.
- **Studio's private server ids are always empty in Play**, so code must not decide by them alone there.
- **Roblox's own footsteps speed up with `WalkSpeed`.** At our run speed they became a squeak that no search of our code would find. When hunting a sound, list every `Sound` in the running game.
- **Speeding a sound up raises its pitch.** `Sfx.play` only allows a speed of 1 or less.
- **Reel the player to where the body fits, not to the hit point.** Aiming at the surface itself snagged on the way for grazing shots.
- **Cap the reel speed to the distance left**, or a fast pull overshoots and swings around its goal.
- **Pull enemies on the server and smooth them on the client.** Server steps alone look like teleporting.
- **`Vector3.Unit` of a zero vector is NaN**, and one NaN pivot loses the enemy for good.
- **A filter cannot bring back what a sound never had.** The first dull sounds were cut at 900 Hz when they were made, so opening the in-game filter changed nothing. Clarity comes from a quiet layer of noise up to 1.7 kHz; the tones stay low.
- **Tracers start at the barrel tip of each gun** (`MUZZLES` in `InputAndHud`). Measure it again after a resculpt or rescale: the pivots sit in different places.
- **Fresh uploads stay white for a minute.** A new model's textures and glow masks fail to load at first (`No asset content representation found`). Wait and look again before searching for a bug. An upload that ends in `Unknown Error` usually works the second time.
- **Rojo needs a second before Play.** Starting Play right after a save can run the old code.
- **Do not test on the edge of a time window.** A kill 1.0 s after the hook passed or failed by rounding, depending on how much test time had gone by before.
- **Preload model textures.** A gun shown for the first time was plain white for about a second.
- **Pale bone burns out close to the camera.** The view model tints its `SurfaceAppearance` slightly darker.
- **Inked beams turn grey at a distance**, so strands need a `Brightness` above 1.
- **The Character Controller Library is still a Studio beta** (December 2026) that the owner must switch on, so the game does not depend on it. Look again when it leaves beta.

- **An optional argument can hide a reset.** `startNextWave(…, stageId)` called `setStage`, which refilled the organ at every wave, while the test passed because it left the argument out. The argument is gone.
- **The Humanoid brakes in the air.** With no key held it eats the horizontal speed `Movement` has just set, about 2 studs/s every frame. `Movement` therefore keeps its own velocity (`lastFlat`) and reads the body's back only when it moved less than half as far as it should have: then something was in the way.
- **Speech requests are rationed** (1 + 6 per player each minute). The doctors' lines are fetched one every 10 s from the start of a match, and kept.
- **`task.wait()` returns a number, which is true.** `task.wait(1) or failing()` never asks the second question.
- **Run the tests with the real `Travel.luau`.** A Studio shortcut left in it fails the server test.
- **Lay big nets on the floor.** Great Net was first a wide `weave`; its curved strands crossed the whole screen. Now each knot is cast down onto the moving floor every frame (`layNet`).
- **Leave room to see what you grab.** Several enemies on hooks at the normal distance hid everything, so Death Grip holds them 11 studs further away in rows.
- **Animate a HUD piece by its anchor or size, not its position,** when `TouchControls` moves it. The swaying ammo belt had put itself back over the AIM and JUMP buttons on phones.
- **Never weave a net where a player stands.** Up close the strands fill the screen. Places to stand in get a thin skin and motes (`patch` in `Effects`), and a beacon hangs above the head.
- **Every kill goes through `applyKillRewards`.** Use `hurtEnemy` for damage that is not a shot, and `heal` for health given or taken as a price (it never kills). Blasts and burns once had their own copies, and burns forgot the credit.
- **Shotgun pellets are cast first and do damage after.** Otherwise the pellet that kills makes the rest fly through, and "every pellet hits" can never happen on a kill.
- **The last round starts the reload before its hit counts.** Anything that puts rounds back uses `putBack`, which also calls that reload off.
- **An obstacle circle must not protect a player inside it.** Enemies steer around cover, but ignore a circle their target stands in, or the space between two walls would be perfectly safe.
- **Test a wall jump with the camera square to the wall and W and S in turn**, about 0.25 s apart. Pressing jump alone never reaches a wall.
- **Do not leave a test player on a pad.** Studio really teleports after 15 s, into the version last saved to Roblox, and then you are looking at old code.
- **A scrolling picture is the cheapest live trace.** Each heart monitor is one tiled image that slides sideways, one property per frame. The beep fires when the drawn spike reaches the edge of the screen.
- **Streaming delivers a model before its children.** Anything a client changes inside a tagged model must run again on `DescendantAdded`.
- **The importer turns a GLB half a circle**, so a part's own axes point backwards. Work out offsets from one part whose old and new places are both known, not from the sculpt's numbers alone.
- **Pack many models into one GLB.** Three uploads instead of thirty, and masks can travel as colours of a dummy mesh. Fresh textures stay white in Studio for some minutes and fill the console with "No asset content representation"; that is not an error in the game.
- **A tissue pattern on furniture reads as stone.** Only living things get tissue; man-made props are plain facets.
- **Give every facet its own tone, from its direction.** Light alone is too even in the arenas to show facets, and a tone per triangle would split flat sides in two.
- **Removing several enemies in one step breaks loops over the list.** The enemy loop checks for nil, because a burst can take its neighbours along.
- **Enemies notice players from only 24 studs.** One that hunts needs `sees` in its definition, or it never gets to use its trick.
- **`smooth_add` makes dense meshes.** Its `voxel_size` decides the triangle count: 0.09 gave a blanket 33,000 triangles, 0.19 gave 7,500 and looks the same. Check the counts that `bake_models.py` prints.
- **White props burn out under a light of their own.** The lobby gets its brightness from ambient and nine ceiling lamps; the surgical lamps only add a hint.

---
- **The importer turns a sculpture half a circle:** Sculta (x, y, z) arrives as Roblox (-x, z, y). It also gives identical meshes the name of the first one, so rename them after import (`giant_neck`, `eye_left`, `eye_right`).
- **A big scene is one sculpture.** The dish, tools, microscope and scientist are one file, so their sizes and gaps are right by construction. `lab_scene.sculta` has 1 unit = 10 studs.
- **Far scenery and streaming:** walls beyond the streaming distance never arrive. A model that has to be visible from everywhere needs `ModelStreamingMode = Persistent`.
- **Judge a giant from the floor.** The scientist looked fine from the side, but from the dish the head was above the screen. It had to come down and forward.
- **Look at Studio after a trip.** Leaving the lab in Play loads the saved version, and the next Play can still run it. If a feature seems to be gone, check that before you search for a bug.
- **Turn the `Travel.read` trick off before tests, commits and saves.** It breaks the server tests, and saving with it on would send every player to the lab.
- **An invisible wall reads as a bug.** Whatever stops the player has to be visible at that height.
- **Many short sounds fit in one upload.** `AudioPlayer.PlaybackRegion` plays a piece of a file and stops at its end. It loads at once and needs one moderation check instead of forty.
- **A border drawn once fits every screen** by stretching. The user's drawing has detail up to its edge, so it is shown whole and only THIN enlarges it past the screen. It breathes by growing only, or gaps open at the edges.
- **Bring a flat drawing to life by cutting it, not redrawing it:** the moving bits become a small sheet of frames bent row by row (tips move, roots stay), and what lay behind them is filled in from around. Pieces that touch are cut along their shared ink line, which both keep.
- **A commit must depend on the tests.** `3b6b149` was pushed with a failing test: a helper for trying out matches had put an old copy of `Travel.luau` back, and the commit did not wait for the result. Chain them (`checks && git commit`), and snapshot a file right before changing it temporarily. Place version 31 has the same fault.
- **A temporary change must be undone from git, not from a copy or by pattern.** StyLua reformatted the `Travel.read` trick, and the switch that should remove it no longer knew it. It now restores the committed file, and refuses to start on a file with uncommitted changes.
- **Flesh moves piece by piece, each by the motion at its own middle.** Something on a wall needs that middle (`Home` attribute), not its own place. On the floor even that is wrong, because the mounds overlap and take turns in being on top: ask `G.floor` again each step.
- **A `ProximityPrompt` only shows while it is on screen.** Face it before you call a test failed.
- **A new texture can stay grey for some minutes.** Roblox builds a "TexturePack" from the maps of each `SurfaceAppearance` and warns "No asset content representation" until then. If it never comes, use a plain `TextureContent`. Give each part a `Color` that fits, for the time in between.
- **An untended objective must be lost.** The first Second Front was won by a player who only watched. Let the bot do nothing once before you call the numbers good.
- **Per-frame damage must not become per-frame messages.** Burns and traps hurt every frame. `tally` adds them up and sends ten times a second, and at once only for a direct hit.
- **Freeze an effect to judge it.** A beam lives 0.4 s and a screenshot takes longer. In Play, clone its parts into a folder on `DescendantAdded` and look at the copy. That showed at once that the first beam covered the crosshair.
- **Big effects at the gun start a few studs ahead of the player's own camera** (`draw.beam`). Others see them whole.
- **Tests of a changed rule can die of old age.** Two new tests failed only because the test player had been killed or the target stood outside the dish. Refill `hum.Health` and keep `Tuning.Lab.Ahead` inside the radius.
- **Nothing see-through shows behind the `Glass` material.** The dish uses transparent `SmoothPlastic`, or the flasks behind it would vanish.

## 10. Thematic Decisions

- **Hand-inked and organic:** wine-crimson flesh, bone-cream text, cream-yellow lipid accents. Rounded lettering, never robotic or sci-fi panels in the arenas.
- **Show, don't count:** health is a cell drawing, ammo is a cartridge belt, the ability is a sphincter that opens. Avoid bars and numbers where a drawing can carry it.
- **DNA is a helix, never a plain bar.** Its rungs light up in the class colour, tall in the loadout and small above the cell in a match.
- **Two alphabets:** `Michroma` headings and `RobotoMono` readouts on dark glass in the lobby, round `FredokaOne` inside the body.
- **The infection leaks into the lobby:** flesh grows out of the wall behind every patient. It is the only warm, organic thing in the room.
- **The outside world is above.** Monitor, alarm, doctors and shocks come from one point high over the organ, dull and echoing, as if heard through the patient's own body (`Sfx.outside`). Everything inside the body stays crisp.
- **The organ's health is the patient's pulse.** The trace reaches only as far as there is life left and lies flat beyond.
- **One medical pitch:** monitors beep on a soft low G (392 Hz), and the flatline at a defeat is two last beats and then that same note held.
- **Hub against body:** the hospital is cold, clean and white-cyan; the organs are warm, wet and enclosed with no visible sky.
- **Medical voice:** patients, procedures, diagnostics; defeat screens read like a cause of death.
- **Touch buttons follow the same style:** dark plum discs with a fleshy rim, words instead of generic icons, and the hand-drawn ability sprite as its own button.
- **Each organ has its own temperature:** heart arterial crimson, lungs rose and lilac, liver rust and amber. Light comes from inside the tissue, never from a sky.
- **Glow means life:** capillaries, lipid beads, lamps and pathogen membranes glow in their own colour and flush with the heartbeat. Dead matter (mounds, ribs, tendons) stays dark.
- **Relief stays soft and wet.** Normal maps average about 12 degrees of tilt; stronger ones read as pitted skin.
- **The arena is a living body, not a room with moving props.** Floor, walls and ceiling are one continuous surface, and everything growing on it moves with it.
- **Each organ moves by its own rhythm:** the heart thumps, the lungs breathe, the liver crawls. Glow and motion share the same beat.
- **Comfort is part of the ward:** the switches sit at the bed, in the lobby's medical style, and never cost DNA or difficulty.
- **A card shows that it works.** Dim: waiting, filling ring: progress, lit: working, flash: just triggered. Never more than six at once, in a fixed order, and no text in the middle of the screen except two words after a press.
- **Aiming at any part of an enemy counts.** Clonal Strike used to measure the angle to the *middle* of an enemy, but the core sits 3 to 5 studs in front of it, so close enemies could not be marked from the side. Ray first (`G.enemyAt`), nearest one second.
- **What the screen shows must be what the server knows.** Dying cleared the marks on the server but not on the screen, and the next strike did nothing. When a death resets `data.kit`, check which attributes it leaves behind.
- **A press always answers.** An ability that finds nothing says so in two words under the crosshair (`G.cue`), otherwise it feels broken. Clonal Strike did nothing silently when nobody was near the crosshair, and the user took it for not working.
- **Big moments come in three beats: gather, throw, land.** Clonal Strike spins one antibody per marked species in front of the gun while the key is held, throws them in wide arcs, and stabs its targets nearest first with one deep hit each. A row of hits is heard and felt; ten at once is only noise. The damage waits for the antibody, so what you see is what happens.
- **Reward the next kill, never the wait.** The player should always want to finish this enemy and get to the next. No perk, card or ultimate may pay for keeping an enemy alive, held or merely wounded (the user's rule after the first NKT perks did). Payoffs trigger on the kill, and bigger the faster it comes.
- **The screen is an opening in flesh** (the user's wish, after Cruelty Squad). The border is always there, in every place: warm and in the class colour in the body, pale and cold in the hospital. It is the user's own drawing: teeth, hands, an eye that looks around, machinery grown into meat. New HUD art should look at home in it. It is part of the body too, so it breathes, sickens with the organ and flushes when you are hit.
- **Being hit is loud, and says from where:** whole screen, edge, view and thud together. But never more than three full flashes a second.
- **Damage numbers add up.** One number per enemy that grows, not a cloud. The user wants numbers here although the rest of the HUD avoids them.
- **No perk may take the challenge away.** The user removed Bedside Manner for that. Strength is welcome when it has to be earned: by kills, aim, movement or a price in health.
- **Power without a cap needs a price and a clock.** Second Wind stacks for ever, but it drains life faster and falls apart as soon as the kills or the health run out. It never kills.
- **Abilities should work together:** acid on a trap, a bounce that leaves two spikes, a grapple that opens the next fight. Prefer this over a bigger number.
- **The one beam of light is Cytokine Echo.** The user asked for it; everything else stays matter.
- **A good card should feel like luck.** Commons are plainly weaker or have a price, rares change the fight. The badge names the strength (rose, cyan, gold), not a category.
- **Height is grown, not built:** shelves wind up the pillars like bracket fungus, and walls stand in pairs like folds of tissue.
- **Movement is momentum:** the player keeps speed by chaining dash, slide, jump and wall. Only something solid may take it at once. No slam, no stamina bar.
- **Guns crack, flesh bursts, the ward stays soft.** Combat sounds are close to real guns: instant, bright noise over a low thump, one voice per class. Lobby sounds stay below 1.8 kHz. Nothing squeaky, squelchy or with a high pitch, ever; the generator enforces it.
- **Guns are grown, not built:** muscle, bone ribs and tendon around a glowing chamber. No metal, no straight edges.
- **Everything is faceted** (the user's wish): arenas, enemies, guns, props in the hub, and the pieces and sprites of every hit, blast and death. No round, airbrushed shapes. An enemy has 330 to 870 triangles, a gun 1,000 to 2,000.
- **Each pathogen has one colour, one silhouette and one trick.** You should know from afar what to do about it: thin out, keep away, sidestep, finish both halves. The glowing knot of DNA inside is the weak point.
- **Effects are matter, not light:** flat shards, angular rings, chunks and DNA strands. A kill bursts the cell and throws its nucleoid out. No neon lines or plain spheres.
- **The Testing Lab is an experiment, and you are in the dish.** The arena is agar with colonies for cover, the light is the lens of a microscope, and somebody far bigger is watching. Organs are warm and wet; the lab is pale, dry and clean, so that enemies and effects stand out.
- **Pickups and buffs can be told apart by ear.** Each has its own cue: notes climb when you gain something, stay on one pitch when something gets ready, and growl or beat when you grow dangerous. Stacking buffs change pitch with each step (Affinity Maturation climbs, Giant Cell gets deeper). All of them stay below 450 Hz, so even the coin-like antigen pickup is never squeaky.
- **Objectives are illnesses you treat by hand:** close a wound, carry oxygen, guard a lymph node, cut out a tumor. Never a generic "capture point". Gold marks what matters now, pale rose what lies out of sight.
- **Cards are earned, not handed out.** Losing an objective costs the card but never ends the match, and the free reroll makes the next one a little better.
