# Immune Defense — Agent Handoff

> **Last updated:** 2026-12-28 (keep this file current in the same commit as the work it describes)  
> **Repo:** `git@github.com:tim-elemon/immune-defense.git` (`master`; `git log` has the history)  
> **Roblox Place:** `Immune Defense` (`placeId: 87687306472457`, `universeId: 10795514867`, owner `userId: 3808287705`)

---

## 1. What This Game Is

**Immune Defense** is a 1–4 player co-op Roblox **FPS organ-defense** game themed around the human immune system. Players pick an immune-cell class in a Hospital/Sci-Fi Lab Hub, deploy into an anatomically shaped organ arena (Heart, Lungs, or Liver), fight 10 escalating 3D-swimming pathogen waves, choose roguelike **adaptations** every 2 waves (followed by a 10s terrain-shifting intermission), and defend the organ from collapsing.

User preferences:
- Use **Sculta** (MCP `sculta`) for watertight `.glb` 3D models.
- Use **Roblox Studio MCP** (`Roblox_Studio`) for live asset upload/import, script sync, playtesting, and visual verification.
- Keep code lean (**Ponytail `full`** mode): smallest complete change, tests on non-trivial logic, concise replies ending with a 1–2 line skipped/risk note.
- Format with **StyLua**, test with **Lune**, build with **Rojo**, and **commit & push frequently** to `origin/master`.
- **If unsure about anything, make it adjustable and present the option to the user.** Open look-and-feel choices live in `src/shared/Tuning.luau`.
- **Keep this file updated** with lessons learned, the process used and thematic decisions (sections 8–10).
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
| `src/shared/Adaptations.luau` | **38** active behavioral adaptations (`Macrophage`: 11, `Neutrophil`: 9, `BCell`: 9, `NKT`: 9) — zero flat stat filler, zero death-contingent cards |
| `src/shared/CombatMath.luau` | Pure math helpers (no `Vector3` global so Lune runs cleanly): hit resolution, weakpoint mult, reload/fire-rate scaling, B-Cell kill scaling & chain params, NKT hook range & 1s refund check, fire-rate check (`acceptShot`), 3D swim pose & obstacle steering |
| `src/shared/Stages.luau` | 3 stages (`heart`, `lungs`, `liver`), 4 pathogen species per stage, organ max HP & spawn radii |
| `src/shared/WaveState.luau` | 10-wave progression, `ADAPTATION_EVERY_WAVES = 2`, `ADAPTATION_DURATION = 25`, `SHIFT_WAIT_DURATION = 10`, passive organ regen (`1 HP/s`), pathogen-specific medical fatality reports |
| `src/shared/Tuning.luau` | Every open look-and-feel choice in one table (touch, movement speeds, gun and camera feel, arena motion, visuals) |
| `src/shared/MoveMath.luau`, `src/client/Movement.luau` | Movement: pure maths (tested in Lune) and the controller that owns the player's velocity |
| `src/client/GunFeel.luau` | Recoil, gun kick and sway, camera lean, speed field of view, instant local tracers, dash dots |
| `src/shared/OrganMotion.luau`, `src/shared/Flesh.luau`, `src/client/ArenaMotion.client.luau` | Living arena: how each organ moves (pure maths), tagging and posing of moving parts, the per-frame client driver |
| `src/shared/Remotes.luau` | `ImmuneDefenseRemotes` folder (`FireShot`, `SwitchAmmo`, `Reload`, `UseAbility`, `PickAdaptation`, `OfferAdaptations`, `ShotFeedback`, `SelectClass`, `SelectStage`, `LabSetClass`, `LabToggleAdaptation`, `LabSpawnDummy`, `ReturnToHub`, `OpenHubMenu`, `GrapplePull`, `OrganHit`) |
| `src/server/ArenaBuilder.luau` | Hospital Hub (`Dr. Ryan`, `Dr. Bernstein`, `Patient #07` deploy, 6 specimen tubes, Lab test-tube portal), Testing Lab chamber, organ-shaped enclosed arenas (`Heart`, `Lungs`, `Liver`), solid roof/floor slabs, one continuous floor of overlapping flesh, bulging walls and ceiling, spawn tunnels, bloodstream bubbles, smooth shadowless lighting |
| `src/server/GameServer.server.luau` | Authoritative combat, multi-pellet shotgun path, sleek barrel-origin tracers, impact/death VFX in `Workspace.ImmuneActiveFx`, 3D swimming enemy AI, anti-stuck failsafe, `NETosisTrap`, `Rallying Ligands`, `Clonal Strike`, `Grappling Hook`, 10s post-adaptation shift wait, `OrganHit` broadcasts |
| `src/client/InputAndHud.client.luau` | FPS viewmodels + ADS/scope + peristaltic reload, input actions, hand-drawn HUD (`Cell Integrity:`, `156×156` ability sphincter, edge-docked 11-bullet belt, inked hotbar, `[V]` owned-adaptations inspector), Hub NPC menus (`Dr. Ryan` 4-card class picker, `Dr. Bernstein` stage/diagnostic picker), Lab menu (`[G / B]`), Audio API SFX |
| `src/client/TouchControls.client.luau` | Phone/tablet buttons. Drives the same `InputAction`s as the keyboard through scriptable `InputBinding`s, moves HUD pieces out from under the thumbs, optional auto-fire |
| `src/client/EnemyAnimator.client.luau` | 60 FPS swim/wag/attack animations + glow that follows the organ's rhythm |
| `src/client/UiStyle.luau` | Inked wine-crimson & cream palette, `FredokaOne`/`Nunito` organic fonts, uploaded UI sprite IDs, `cellImageForRatio` |
| `tests/` | `smoke.luau`, `test_adaptations.luau`, `test_combat_math.luau`, `test_wave_state.luau`, `test_game_server.luau` (runs the real server script against stand-in Roblox services) |
| `assets/sculta/` | `.sculta` source scripts, `.glb` exports, `.png` quad previews (incl. `bcell_sniper.*`, `nkt_shotgun.*`) |
| `src/shared/SceneGrade.luau`, `src/server/BioDetail.luau` | Colour grade per place; generator for villi, capillaries, tendons and beads |
| `assets/textures/` | Tissue colour maps, baked PBR maps, light shaft, and `bake_pbr.py` that makes them (needs numpy and pillow) |
| `assets/ui/` | Hand-drawn HUD PNGs (`abilityready.png`, `abilitydown.png`, `ammocounter.png`, `ammocounter_empty.png`, `ammocounter_bullets.png`, 6 `cell*.png`, `hud_slot*.png`) |
| `docs/adaptation-review.html` | Self-contained adaptation feedback tool (`localStorage` + Copy Markdown); covers original Macrophage/Neutrophil pool (update if reviewing B-Cell/NKT) |

---

## 4. Current Game State

### Playable Classes (all 4 unlocked)
| Class | Weapon | Active Ability (`[F]`) | Key Mechanics |
|---|---|---|---|
| **Macrophage** | 3-mode bio-rifle (`[1]` Phagocyte, `[2]` Cytokine CC, `[3]` Repair heal) | **Rallying Ligands** (`14s` CD) — team fire/move/reload buff | Versatile rifle; mouse wheel / `1-3` swaps modes |
| **Neutrophil** | Oxidative SMG (`Burst`) | **NETosis Trap** (`18 HP` cost, `0s` CD, max 2) — 3D chromatin snare sphere | `-4 HP/s` drain, `+22` kill-heal, pulls enemy aggro |
| **B-Cell** | **Antibody Sniper** (`72` dmg, `0.95s` CD, `2.2s` reload, `6` mag, `adsFov = 30` + scope overlay) | **Clonal Strike** (`16s` CD) — targets species under aim ray, hits **every enemy of that species on the map** | `1` on-kill chain bolt; passive `+5%` max-HP ability dmg per `10` kills (`10%` base, capped at `100%`, shown live inside ability sphincter) |
| **Natural Killer T (`NKT`)** | **Perforin Shotgun** (`7` pellets × `16` dmg, `82` range, `0.62s` CD, `6` shells) | **Grappling Hook** (`6.5s` CD) — zips player to terrain (`GrapplePull`), or yanks enemy in front of player | Killing a hooked enemy within **`1.0s`** refunds hook cooldown immediately |

### Stages & Pathogens
- **Heart (`heart`):** `Staphylococcus`, `Streptococcus`, `Salmonella`, `EColi` (`360` organ HP)
- **Lungs (`lungs`):** `Streptococcus`, `Staphylococcus`, `Klebsiella`, `Tuberculosis` (`380` organ HP)
- **Liver (`liver`):** `Salmonella`, `Staphylococcus`, `Streptococcus`, `Klebsiella` (`400` organ HP)
- Passive organ regen: `1 HP/s` during active play. Medical defeat screen reports the killing-blow pathogen.

### Core UX, HUD & Controls
- **Hub:** `Dr. Ryan` (4-card class menu with 3D weapon previews + line-separated Weapon/Passive/Ability blocks), `Dr. Bernstein` (stage & pathogen preview), `Patient #07` (`ProximityPrompt` to deploy), walk-in glass Test Tube (Testing Lab), 6 specimen tubes, zero top/bottom HUD clutter, zero hovering Hub labels.
- **Testing Lab:** Switch between all 4 classes (`MACRO`, `NEUTRO`, `B-CELL`, `NKT`) and toggle adaptations via **`G` / `B`**.
- **Combat HUD:**
  - Top-center minimal pill (organ HP bar, pathogen count; shows `SHIFTING ARENA · [V] ADAPTATIONS` + countdown during the `10s` post-adaptation shift wait).
  - Bottom-left borderless **`Cell Integrity:`** sprite (`118×118`, `cellhealthy` shown **only at max HP**, `cellslightlydamaged` for `< 100%`) + **`156×156`** hand-drawn sphincter ability icon (`abilityready` / `abilitydown`).
  - Bottom-center inked-organic weapon hotbar.
  - Bottom-right edge-docked **11-bullet cartridge belt** (no numbers, no `"ammo"` text; textured amber-rose parchment backing exposed as % drops; bullets return bottom-to-top during reload).
  - Left **`ADAPTATIONS [V]`** sidebar + **`[V]`** scrollable modal showing full descriptions of chosen adaptations.
  - Roblox default top-right CoreGui health bar is **disabled**.
- **Movement** (numbers in `Tuning.Movement`): run `38`, no sprint. Slide (`C` / `Ctrl` / gamepad `B`, held, steerable, can be held before landing and turns fall speed into slide speed), jump out of a slide with a boost, up to 4 wall jumps before touching ground, 2 dashes (`Shift` / `L3`, two dots under the crosshair), slow fall along walls, holding jump keeps hopping. There is no standing crouch. The hub uses a calm walk at `24` without slide or dash.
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
- Weapons: `MacrophageGunModel` `94507841776106`, `NeutrophilSmgModel` `92020822747648`, `BCellSniperModel` `93677036827620`, `NktShotgunModel` `83869691873773`
- Organ / Ammo: `OrganModel` `99873351559511`, `AmmoGlobModel` `103681237041206`
- Enemies: `EColiModel` `119922663586838`, `StaphModel` `83985515630688`, `StrepModel` `83623304476479`, `TuberculosisModel` `83636259767956`, `SalmonellaModel` `78623024004009`, `KlebsiellaModel` `76377526611917`

### PBR `MaterialVariant`s (`MaterialService`, `StudsPerTile = 22`)
All maps are baked from the colour maps by `assets/textures/bake_pbr.py`. Maps can only be set in Edit mode, and they live only in the place.

| Variant | Colour | Normal | Roughness | Glow mask |
|---|---|---|---|---|
| `CardiacTissue` | `113301048830782` | `119413149495298` | `112540730467415` | `114686981408846` |
| `AlveolarMembrane` | `80536833070242` | `93409670415511` | `116954707455361` | `71189809665297` |
| `HepaticTissue` | `133838195691352` | `105972552149816` | `74869599251642` | `92271834249809` |
| `CardiacRib` | `89021098957663` | `81137290111385` | `112844370550618` | none |
| `BioLabMembrane` | `99156248725966` | `119430295951764` | `104260428062914` | none |

- Every textured model has a `SurfaceAppearance`: its own texture as colour, plus the alveolar normal and roughness maps. Pathogens and the organ also use the alveolar glow mask at strength `0.9`; weapons do not, because it washes them out in first person.
- Light shaft beam texture: `111117466731984` (`119431423873329` is an unused first try with the streaks across the beam). Villus mesh: `VillusModel` `135996751445444`.

### Audio (`InputAndHud.client.luau`)
- Shoot `9113663566`, Hit `9114635920`, Weakpoint `89379271486236`, Kill `9114540316`, KillBody `132948338000932`, Reload `9114622480`, ReloadSquish `9113660936`
- Organ damage SFX reuse pitch-shifted players (`OrganHit` remote): Heart `9114540316` @ `0.50x`, Lungs `9113660936` @ `0.68x`, Liver `132948338000932` @ `0.58x`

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
2. **All transient FX belong in `Workspace.ImmuneActiveFx`** — `clearEntities()` wipes it on return-to-hub, victory, and defeat so `NETosisTrap` never lingers.
3. **Hitbox lookups use `findEnemyAncestor(inst)`** (not `FindFirstAncestorOfClass("Model")`), because Sculta models nest inside a `Visual` child model.
4. **Collidable terrain hills use native `Enum.PartType.Ball`** (not `SpecialMesh(Sphere)` on blocks, which create invisible 90° ledges).
5. **Arenas are sealed by solid `780×28×780` `DomeCapCenter` + `780×18×780` `ArenaFloorCap`** with tall upright `OrgWall_*` cylinders (zero sky gaps, zero wall-tilt snagging).
6. **Lab `AllyDummy` sits on `LabFloor` (`Y = 0`)** with `LabRimBase` lowered to `Y = -1.85` (top `-0.10`) so it never clips into the base.
7. **Always reset `CameraType = Custom` & `CameraSubject = ownHum`** when alive / returning to Hub (prevents stuck organ-spectate camera).
8. **Pre-existing asset warning:** Studio console occasionally logs `102286707305265` (`No asset content representation found`); this predates Milestones 12–14.

---

## 7. Open Items & Suggested Next Checks

- **Decided:** the cut Macrophage `Overclocked Golgi` slot stays empty for now.
- **Decided:** B-Cell kill scaling is additive (`+5%` per `10` kills, capped at `100%`), resets every run, and ignores Testing Lab kills.
- **Decided:** phones are a target platform. Touch controls were checked in Studio's iPhone 17 Pro simulator, not yet on a real phone.
- **Open options for the user** (all in `Tuning.luau`): auto-fire on by default, aim or slide as hold instead of tap, button size, everything in `Tuning.Movement`, `Tuning.Feel` (set parts to 0 for motion sickness) and `Tuning.Arena`, and the strength of each visual layer (`Tuning.Visuals`: grade, bloom, vein glow and pulse, light shafts, amount of detail).
- **Not checked:** frame rate of the new visuals on a real phone. The arena gained about 1,000 small parts; lower `Tuning.Visuals.Detail` first if phones struggle.
- **Balance to watch:** players are much faster than before, so enemies hit them less often. Enemy numbers have not been changed for this.
- **Not checked for the movement and arena work:** a real phone, a gamepad, two or more players, and how fair hits feel against moving walls with high ping.
- **Performance warning:** the server moves every enemy visual every frame, which may be heavy at wave 10 with 4 players.
- **Missing source:** `assets/sculta/nkt_shotgun.sculta` is not in the repo; only the exported `.glb` and `.png` are.
- **Live checks still worth doing during next playtest:**
  - NKT enemy hook → kill within `1.0s` cooldown refund + terrain grapple zip feel + `double_lash` / `killer_slam`.
  - B-Cell scoped `BCellScope` ADS overlay + on-kill chain bolt + multi-enemy `Clonal Strike` in a real wave.
  - Full `10s` post-adaptation `SHIFTING ARENA` countdown + opening `[V]` owned-adaptations modal.
  - Preloading `UiStyle.CELL_SLIGHTLY_DAMAGED_IMAGE` (`ContentProvider:PreloadAsync`) so it never flashes blank on first hit.
  - Replacing pitch-shifted organ damage SFX with bespoke organ audio assets if user provides/requests them.
  - `AllyDummy`'s `ALLY` `SurfaceGui` square currently protrudes flat off the curved green ball side.
  - `BCellSniperModel` receiver appears bright pearl-ivory under the bright Lab lights (GLB vertex/material color).
  - Sync `docs/adaptation-review.html` to include B-Cell & NKT adaptations if user wants to review them via the HTML sheet.

---

## 8. Process

1. Read the code a change touches, then reproduce the problem (headless test or live playtest) before fixing it.
2. Make the smallest complete change in `src/`; Rojo syncs it.
3. Run the checks in section 2, then playtest through the Studio MCP: `start_stop_play`, read state with `execute_luau`, act with `user_mouse_input` / `user_keyboard_input`, look with `screen_capture`, and read `get_console_output`.
   - **Bots:** fire scriptable `InputBinding`s on the actions in `ReplicatedStorage.ImmuneDefenseControls` (`Jump`, `Slide`, `Dash`, `Fire`, `Ability`) and `PlayerModule.InputContexts.CharacterContext.MoveAction`. This runs the real controls.
   - **Movement changes need a stuck survey:** drop the bot at random spots, count those it cannot leave, then let it play randomly and measure the longest standstill. Do it in all three organs. Keep the bot alive, and count only while `Phase` is `Wave` (Defeat locks movement). `ReturnToHub` is ignored during a wave, so restart Play to change organ and confirm `Workspace.StageId`.
4. For phones, set a device with `StudioDeviceSimulatorService:SetDeviceAsync("iphone_17_pro")` in Edit mode before pressing Play.
5. Update this file, commit, push, and give the user the options that are still open.

---

## 9. Lessons Learned

- **`InputAndHud` is near Luau's 200-local limit.** Put new client features in their own script and find HUD pieces by name.
- **One `UIScale` directly under a `ScreenGui` scales every offset** while centred and edge-anchored panels stay in place. No per-menu work needed.
- **Check held input with `InputAction:GetState()`, not `IsKeyDown`.** The slide used `IsKeyDown`, so it ended instantly on gamepad and touch.
- **`Humanoid.MoveDirection` is always full length**, however far the stick is pushed, so it cannot tell a walk from a run.
- **`StarterGui.ScreenOrientation` is copied over `PlayerGui`'s at start-up**, so set it on the place (it is in `default.project.json`).
- **Release touch buttons from `UserInputService.InputEnded`**, not the button, or a thumb sliding off drops the hold.
- **Simulator clicks are shifted by the phone's safe area:** on the iPhone 17 Pro, add `(62, 20)` to a button's `AbsolutePosition`.
- **The server resets a faked `Phase` attribute straight away.** Fake it on the client when you only need to see a screen.
- **An `Atmosphere` always mixes in sky colour and switches off `Fog`.** Inside an organ that turned everything distant grey-blue. `SceneGrade` takes it out of `Lighting` there and uses fog.
- **A `Beam` samples its transparency only at segment ends.** With `Segments = 1` and transparent ends the old light shafts were never visible. A beam's texture runs along image Y.
- **Hub sun shadows linger in the light grid** after switching to an organ, as hard dark blocks. The organs use no sun (`Brightness = 0`), only ambient and point lights.
- **`applyBioMaterial` with a real variant replaces a `Neon` fallback.** Pass `"__none__"` when a part must glow.
- **A `MaterialVariant` does nothing on a mesh that has a `TextureID`.** Use a `SurfaceAppearance`. A variant only shows when the part's `Material` equals the variant's `BaseMaterial`.
- **Place detail by raycasting the real walls**, which are about 40 studs thick; the old veins were buried inside them.
- **Judge lighting from the player's position.** A capture from a far camera shows light-grid artefacts that players do not see, and the reverse.
- **The server must never write a living player's `CFrame`.** The old shifting hills did, from an out-of-date copy, and that was the main cause of getting stuck.
- **Being unable to fall counts as standing.** Without that rule a player wedged between a hill and a wall is "in the air" for ever and cannot jump.
- **Collisions must never add speed.** Physics pushing a player out of a wall turned 56 into 77. Only `Movement` and `Movement.launch` may raise speed.
- **The floor may not drop faster than gravity**, or players float off it at every beat. A test checks this.
- **Moving scenery needs no network traffic** when it is a pure function of `GetServerTimeNow()`. The server poses its own copy in a `WorldModel` for hit tests.
- **Parts welded to an anchored part follow `BulkMoveTo`**, so detail rides on the flesh for free. An anchored part's `AssemblyLinearVelocity` tells `Movement` how fast the surface moves.
- **Switching off the Humanoid's jump also removes Roblox's touch jump button.** Jump is therefore our own `InputAction` with its own button.
- **Luau reads a local used above its declaration as a global `nil`.** Lune does not load client scripts, so only the Studio console shows it. Read the console after every client change.
- **The Character Controller Library is still a Studio beta** (December 2026) that the owner must switch on, so the game does not depend on it. Look again when it leaves beta.

---

## 10. Thematic Decisions

- **Hand-inked and organic:** wine-crimson flesh, bone-cream text, cream-yellow lipid accents. Rounded lettering, never robotic or sci-fi panels in the arenas.
- **Show, don't count:** health is a cell drawing, ammo is a cartridge belt, the ability is a sphincter that opens. Avoid bars and numbers where a drawing can carry it.
- **Hub against body:** the hospital is cold, clean and white-cyan; the organs are warm, wet and enclosed with no visible sky.
- **Medical voice:** patients, procedures, diagnostics; defeat screens read like a cause of death.
- **Touch buttons follow the same style:** dark plum discs with a fleshy rim, words instead of generic icons, and the hand-drawn ability sprite as its own button.
- **Each organ has its own temperature:** heart arterial crimson, lungs rose and lilac, liver rust and amber. Light comes from inside the tissue, never from a sky.
- **Glow means life:** capillaries, lipid beads, lamps and pathogen membranes glow in their own colour and flush with the heartbeat. Dead matter (mounds, ribs, tendons) stays dark.
- **Relief stays soft and wet.** Normal maps average about 12 degrees of tilt; stronger ones read as pitted skin.
- **The arena is a living body, not a room with moving props.** Floor, walls and ceiling are one continuous surface, and everything growing on it moves with it.
- **Each organ moves by its own rhythm:** the heart thumps, the lungs breathe, the liver crawls. Glow and motion share the same beat.
- **Movement is momentum:** the player keeps speed by chaining slide, jump and wall. No slam, no stamina bar.
