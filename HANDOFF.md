# Immune Defense — Agent Handoff

> **Last updated:** 2026-12-27  
> **Repo:** `git@github.com:tim-elemon/immune-defense.git` (`master`)  
> **HEAD before this handoff:** `00a4371` (`feat: seal arena sky, slightly damaged cell, 10s shift wait, organ SFX, class UI & NKT class`)  
> **Roblox Place:** `Immune Defense` (`placeId: 87687306472457`, `universeId: 10795514867`, owner `userId: 3808287705`)

---

## 1. What This Game Is

**Immune Defense** is a 1–4 player co-op Roblox **FPS organ-defense** game themed around the human immune system. Players pick an immune-cell class in a Hospital/Sci-Fi Lab Hub, deploy into an anatomically shaped organ arena (Heart, Lungs, or Liver), fight 10 escalating 3D-swimming pathogen waves, choose roguelike **adaptations** every 2 waves (followed by a 10s terrain-shifting intermission), and defend the organ from collapsing.

User preferences:
- Use **Sculta** (MCP `sculta`) for watertight `.glb` 3D models.
- Use **Roblox Studio MCP** (`Roblox_Studio`) for live asset upload/import, script sync, playtesting, and visual verification.
- Keep code lean (**Ponytail `full`** mode): smallest complete change, tests on non-trivial logic, concise replies ending with a 1–2 line skipped/risk note.
- Format with **StyLua**, test with **Lune**, build with **Rojo**, and **commit & push frequently** to `origin/master`.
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
rojo build -o /tmp/immune-defense.rbxl && rm -f /tmp/immune-defense.rbxl
```

Studio & Git notes:
- **Sync caveat:** `rojo build` does **not** include Studio's imported `ReplicatedStorage.Assets` models or `MaterialService` PBR `MaterialVariant`s. Script edits have been patched into Studio Edit mode via `execute_luau` (`StarterPlayer.StarterPlayerScripts.Client.*`, `ServerScriptService.Server.*`, `ReplicatedStorage.Shared.*`). Remind the user to **Save / Publish** in Studio after syncing.
- **Asset staging path:** Roblox Studio runs on Windows and reads uploads from `C:\Users\kotaf\sculta\` (WSL/Linux mount: `/mnt/c/Users/kotaf/sculta/`). Always upload images with `assetType: "Image"` (not `"Decal"`).
- **Git sandbox:** `.git/index.lock` and network push may require running outside the sandbox; split `git add`/`git commit` and `git push`.

---

## 3. Repository Map

| Path | Role |
|---|---|
| `src/shared/Classes.luau` | 4 unlocked classes (`Macrophage`, `Neutrophil`, `BCell`, `NKT`), weapon modes, ADS FOV, shotgun pellets/spread, active abilities |
| `src/shared/Adaptations.luau` | **38** active behavioral adaptations (`Macrophage`: 11, `Neutrophil`: 9, `BCell`: 9, `NKT`: 9) — zero flat stat filler, zero death-contingent cards |
| `src/shared/CombatMath.luau` | Pure math helpers (no `Vector3` global so Lune runs cleanly): hit resolution, weakpoint mult, reload/fire-rate scaling, B-Cell kill scaling & chain params, NKT hook range & 1s refund check, movement constants (`SLIDE_SPEED`, `JUMP_POWER`, `WALL_JUMP_*`), 3D swim pose & obstacle steering |
| `src/shared/Stages.luau` | 3 stages (`heart`, `lungs`, `liver`), 4 pathogen species per stage, organ max HP & spawn radii |
| `src/shared/WaveState.luau` | 10-wave progression, `ADAPTATION_EVERY_WAVES = 2`, `ADAPTATION_DURATION = 25`, `SHIFT_WAIT_DURATION = 10`, passive organ regen (`1 HP/s`), pathogen-specific medical fatality reports |
| `src/shared/Remotes.luau` | `ImmuneDefenseRemotes` folder (`FireShot`, `SwitchAmmo`, `Reload`, `UseAbility`, `PickAdaptation`, `OfferAdaptations`, `ShotFeedback`, `SelectClass`, `SelectStage`, `LabSetClass`, `LabToggleAdaptation`, `LabSpawnDummy`, `ReturnToHub`, `OpenHubMenu`, `GrapplePull`, `OrganHit`) |
| `src/server/ArenaBuilder.luau` | Hospital Hub (`Dr. Ryan`, `Dr. Bernstein`, `Patient #07` deploy, 6 specimen tubes, Lab test-tube portal), Testing Lab chamber, organ-shaped enclosed arenas (`Heart`, `Lungs`, `Liver`), solid roof/floor slabs, shifting terrain hills/ceilings, spawn tunnels, bloodstream bubbles, smooth shadowless lighting |
| `src/server/GameServer.server.luau` | Authoritative combat, multi-pellet shotgun path, sleek barrel-origin tracers, impact/death VFX in `Workspace.ImmuneActiveFx`, 3D swimming enemy AI, anti-stuck failsafe, `NETosisTrap`, `Rallying Ligands`, `Clonal Strike`, `Grappling Hook`, 10s post-adaptation shift wait, `OrganHit` broadcasts |
| `src/client/InputAndHud.client.luau` | FPS viewmodels + ADS/scope + peristaltic reload, movement (fast walk/sprint, infinite slide + slide-hop, high jump, 8-dir wall jump), hand-drawn HUD (`Cell Integrity:`, `156×156` ability sphincter, edge-docked 11-bullet belt, inked hotbar, `[V]` owned-adaptations inspector), Hub NPC menus (`Dr. Ryan` 4-card class picker, `Dr. Bernstein` stage/diagnostic picker), Lab menu (`[G / B]`), Audio API SFX |
| `src/client/EnemyAnimator.client.luau` | 60 FPS swim/wag/attack animations + organic arena breathing (`BioPulse`) |
| `src/client/UiStyle.luau` | Inked wine-crimson & cream palette, `FredokaOne`/`Nunito` organic fonts, uploaded UI sprite IDs, `cellImageForRatio` |
| `tests/` | `smoke.luau`, `test_adaptations.luau`, `test_combat_math.luau`, `test_wave_state.luau`, `test_game_server.luau` (runs the real server script against stand-in Roblox services) |
| `assets/sculta/` | `.sculta` source scripts, `.glb` exports, `.png` quad previews (incl. `bcell_sniper.*`, `nkt_shotgun.*`) |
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
- **Movement:** `WalkSpeed = 24` (`28` sprint, `14` ADS), infinite momentum slide (`C` / `LeftControl`) + slide-hop, high jump (`JumpPower = 66`), 8-direction raycast wall jump (`Space` airborne near a wall).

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

### PBR `MaterialVariant`s (`MaterialService`, `StudsPerTile = 22`, normal/roughness cleared)
- `CardiacTissue` `113301048830782`, `AlveolarMembrane` `80536833070242`, `HepaticTissue` `133838195691352`, `CardiacRib` `89021098957663`, `BioLabMembrane` `99156248725966`

### Audio (`InputAndHud.client.luau`)
- Shoot `9113663566`, Hit `9114635920`, Weakpoint `89379271486236`, Kill `9114540316`, KillBody `132948338000932`, Reload `9114622480`, ReloadSquish `9113660936`
- Organ damage SFX reuse pitch-shifted players (`OrganHit` remote): Heart `9114540316` @ `0.50x`, Lungs `9113660936` @ `0.68x`, Liver `132948338000932` @ `0.58x`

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
- **Decided:** phones are a target platform. There are no touch controls yet and several menus use fixed pixel widths (class menu: `980`).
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
