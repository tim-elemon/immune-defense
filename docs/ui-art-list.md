# UI drawings to make

Everything below is still built from plain boxes, bars and fonts. Draw what you like, in any order, and drop the files into `assets/ui/` under the names given. Tell me when some are in. I upload them, wire them to the game and make them move.

**Already yours and finished:** cell integrity (six states), ability ready and down, weapon slot and selected slot, ammo belt and bullets.

## How to draw them

- **PNG with a transparent background.** The canvas sizes are about 3 times the size on screen, so lines stay crisp.
- **No text and no numbers in the drawings.** The game writes those, so they can change. Leave the marked area calm and dark.
- **Layers and states of one thing share one canvas size** and line up exactly, like your two ammo belt files.
- **Leave about 12 px empty at every edge.** The drawings wriggle and would be cut off otherwise.
- **Grey-white where the colour changes in the game.** I tint those. Everything else in its real colours.
- **Style:** thick uneven ink lines and wet flesh inside the body. The lobby screens (part 4) are cold, clean and medical, with the same ink line.

## 1. Always on screen in a fight (start here)

| # | What | Files | Canvas | What I do with it |
|---|---|---|---|---|
| 1 | **Patient monitor** | `organbar_frame.png` flesh frame with an open channel, and a calm spot at the right end for the pulse number | 1560 x 200 | Sits top centre and squirms, harder as the organ weakens. I draw the live heart trace in the channel |
| | | `organbar_fill.png` blood or tissue filling the whole channel | 1560 x 200 | Cut off from the right as health drops; tinted pale, then dark red |
| | | `organbar_damage.png` cracks and wounds over the whole bar | 1560 x 200 | Fades in as health is lost |
| 2 | **Organ icons** | `organ_heart.png`, `organ_lungs.png`, `organ_liver.png` | 256 x 256 | At the left end of the bar; beats, breathes or churns with the arena |
| 3 | **Enemies left** | `enemycount.png` a small germ or blob, calm in the middle | 320 x 200 | The number goes on it; it jumps when an enemy dies |
| 4 | **Crosshair** | `crosshair_rifle.png`, `crosshair_smg.png`, `crosshair_sniper.png`, `crosshair_shotgun.png` in grey-white | 192 x 192 | Opens with recoil, tinted by ammo type |
| 5 | **Hit marker** | `hit.png`, `hit_weak.png`, `hit_kill.png` | 192 x 192 | Pops and turns on every hit |
| 6 | **Dash charges** | `dash_full.png`, `dash_empty.png` one droplet | 64 x 64 | One per dash; refills by growing |
| 7 | **Enemy health bar** | `enemybar_frame.png`, `enemybar_fill.png` (grey-white) | 512 x 96 | Floats over each enemy; the fill shrinks and is tinted |

## 2. Now and then in a fight

| # | What | Files | Canvas | What I do with it |
|---|---|---|---|---|
| 8 | **Adaptation card** | `card.png`, `card_selected.png` with a calm middle | 642 x 720 | Three side by side; the chosen one swells |
| 9 | **Card icons** | `trait_survival.png`, `trait_ability.png`, `trait_control.png`, `trait_offense.png`, `trait_reload.png`, `trait_synergy.png` | 192 x 192 | One per card, by kind |
| 10 | **Adaptation list** | `list_panel.png` | 642 x 900 | Left edge; grows with the number of adaptations |
| 11 | **Sniper scope** | `scope.png` a ring, clear in the middle, dark outside | 1080 x 1080 | Fills the screen height; the ring tightens as you aim |
| 12 | **Rally buff** | `rally.png` | 660 x 100 | Under the organ bar; empties as the buff runs out |
| 13 | **Hurt edge** | `hurt_vignette.png` flesh or blood creeping in, clear in the middle | 1920 x 1080 | New. Fades in with damage, beats when you are nearly dead |
| 13b | **Patient alert** | `patient_alert.png` | 1160 x 130 | Under the monitor: PATIENT CRITICAL, CARDIAC ARREST; beats with the pulse |
| 14 | **Key caps** | `keycap.png` | 96 x 80 | Behind F, 1, 2 and 3 |
| 14b | **Status chips** | `chip_<card>.png`, for example `chip_engulf.png`; as many or few as you like | 128 x 128 | Round, in the row above the ability. Emoji stand in for them now; the names are in `src/shared/Chips.luau` |

## 3. Full screens

| # | What | Files | Canvas | What I do with it |
|---|---|---|---|---|
| 15 | **Victory** | `end_victory.png` | 1470 x 900 | Title and patient line go in the calm area |
| 16 | **Defeat** | `end_defeat.png` the same shape, dead | 1470 x 900 | Shown with the flatline sound; I draw the flat trace live across it |
| 17 | **You died** | `death_panel.png` | 1260 x 440 | Respawn timer in the middle |
| 18 | **Travel screen** | `travel_bg.png` a vein or needle to fly through | 1920 x 1080 | Behind "Entering patient…"; slowly zooms in |
| 19 | **Button** | `button.png`, `button_pressed.png` in grey-white | 600 x 160 | Used for every button; tinted |

## 4. Lobby and lab screens (medical style)

| # | What | Files | Canvas | What I do with it |
|---|---|---|---|---|
| 20 | **Patient board** | `chart_board.png` | 1240 x 740 | Above each bed: name, illnesses and countdown |
| 21 | **Waiting pad** | `pad.png` a round floor marking in grey-white | 1024 x 1024 | On the floor at each bed; turns, and fills with the countdown |
| 22 | **Ward signs** | `ward_heart.png`, `ward_lungs.png`, `ward_liver.png` | 900 x 160 | Hang over each ward |
| 23 | **Tube plate** | `tube_plate.png` | 840 x 420 | In front of each cell and enemy tube |
| 24 | **Class menu** | `menu_panel.png` | 1960 x 1024 | Dr. Ryan's comparison, and Dr. Bernstein's organ scan |
| 25 | **Class portraits** | `portrait_macrophage.png`, `portrait_neutrophil.png`, `portrait_bcell.png`, `portrait_nkt.png` | 512 x 512 | In the class menu |
| 26 | **Testing Lab panel** | `lab_panel.png` | 1770 x 1410 | Class buttons and the adaptation switches |
| 27 | **Wall posters** | `poster_1.png` and on, anything you like | 1300 x 540 | On the walls; these may contain text |

## 5. Phone buttons

One canvas of 256 x 256 each, round, in grey-white: `touch_fire.png`, `touch_aim.png`, `touch_jump.png`, `touch_slide.png`, `touch_dash.png`, `touch_reload.png`, `touch_auto.png`. They shrink a little when pressed and light up while active.
