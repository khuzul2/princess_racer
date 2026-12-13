# Storyboard, World Blueprints & Cast — Princess Combat Racer

## 1. Tone, Visual "Juice" & Camera Direction
* **High-Craft Anime Spectacle:** Crisp cel-shaded silhouettes, AgX punchy saturation, speed-line edge vignettes during drift boosts, 3-frame anime hit-stop on Heavy Lance impacts, and dynamic ribbon/hair trails powered by velocity-injected `SpringBoneSimulator3D`.
* **3D Royal Hub Flow:** Between races, the player's custom Princess strolls seamlessly between the **Grand Courtyard**, **Dressmaker's Atelier** (live mirror turntable for body/hair/outfit edits), **Royal Stables** (mount bonding & tack), and **Suitors' Balcony** (equipping rescued Prince Boons).

---

## 2. The 4-Track Royal Cup Lineup & Target Princes
*(Aligned with `implementation-plan.md` Milestones 4–10 and `docs/reference_art/05_tracks_and_ui/` — Track 1 is the Wave 2 vertical-slice track; Tracks 2–4 form the Milestone 10 Cup expansion.)*

### Track 1: Fantasy English Countryside — *"Meadowbrook Royal Chase"* (Wave 2 Vertical Slice)
* **Visual Refs:** `05_tracks_and_ui/01..03_countryside_*`. Sun-drenched chalk cliffs, hedgerow lanes, blooming orchards, cobblestone mill villages, and floral tournament pavilions.
* **3-Act Blueprint:**
  * *Act 1 (Hedgerow Sprint):* Wide rolling meadow straightaways with sheep-flock slaloms, stone brook jumps, and windmill slipstream tunnels.
  * *Act 2 ( Cobblestone Market & Orchard Fork):* Split high/low route — upper thatched-roof ramp shortcut (favors Light/Palfrey jumpers) vs. lower sunken cider-cart brawl lane (favors Heavy/Destrier chargers).
  * *Act 3 (The Gilded Carriage Snatch):* Racers converge onto the Royal Highway alongside a runaway gilded coach to snatch **Prince Cedric of Meadowbrook** from the balcony roof and sprint 400 m through the Rose Arch finish.
* **Target Prince & Boon:** **Prince Cedric of Meadowbrook** (*The Pastoral Botanist*) — **Boon: *Tailwind Blossom*** (`+12%` slipstream draft acceleration and faster *Winded* stamina recovery on grass/earth terrain).

### Track 2: Ironcrest Citadel — *"Forgefire Viaduct"* (Milestone 10)
* **3-Act Blueprint:** Dwarven mountain viaducts, swinging crucible pendulums, molten slag jump-grates, and armored minecart convoys.
* **Target Prince & Boon:** **Prince Alaric of Ironcrest** (*The Clockwork Artificer*) — **Boon: *Tempered Poise*** (`+20%` *Tumble* posture resistance and metallic spark shockwave on shield/fan parry).

### Track 3: Nimbus Skyway — *"Celestial Regatta"* (Milestone 10)
* **3-Act Blueprint:** Floating marble aqueducts, cloud-whale bounce thermals, stained-glass wind tunnels, and breaking aurora bridges.
* **Target Prince & Boon:** **Prince Lucian of Nimbus** (*The Starlight Astrologer*) — **Boon: *Zephyr Stride*** (`+18%` air-control authority, extended jump hang-time, and bonus drift-boost charge upon landing).

### Track 4: Warlock's Descent — *"Thornspire Gauntlet"* (Milestone 10)
* **3-Act Blueprint:** Storm-lit gothic spire spiral, animated bramble gates, cursed gargoyle crossfire, and collapsing obsidian causeway around the Dark Belfry.
* **Target Prince & Boon:** **Prince Dorian of Ravenshollow** (*The Hex-Bound Poet*) — **Boon: *Velvet Thorns*** (Weapon hits leech `10%` of target's *Winded* stamina gauge and briefly slow rival mount top speed).

---

## 3. Complete 7-Rival Princess Roster (+ Player = 8 Racers on Grid)
All 7 Rival Princesses are instantiated directly from `base_princess.glb` using distinct BlendShape presets, canonical UV makeup masks, modular 3-slot hair, and 3-channel shader palettes (`docs/reference_art/03_rivals_and_princes/`):

1. **Princess Aurelia** (*The Sunlance Paragon*) — Tall (`1.75 m`), athletic build, golden ringlets; **Heavy** Jousting Plate Ballgown, **Destrier**, **Jousting Lance**. *AI Style:* Aggressive apex blocker and straight-line charge bruiser.
2. **Princess Rosalind** (*The Briar Rose Duelist*) — Medium (`1.64 m`), heart face, crimson twin-tails; **Medium** Courser Dress, **Courser**, **Steel War-Fan**. *AI Style:* Counter-parry specialist who punishes close-range overtakes.
3. **Princess Celeste** (*The Gossamer Sylph*) — Petite (`1.51 m`), oval face, silver wavy hair; **Light** Silk Riding Habit, **Unicorn**, **Royal Recurve Bow**. *AI Style:* High-road shortcut sniper who avoids melee scrums.
4. **Princess Morgana** (*The Velvet Tempest*) — Statuesque (`1.73 m`), sharp upturned eyes, raven straight hime-cut; **Medium** Gothic Riding Gown, **Courser**, **Ribbon Whip**. *AI Style:* Mid-pack disruptor specializing in disarming/pulling leaders off racing lines.
5. **Princess Brighid** (*The Highland Ironclad*) — Sturdy (`1.70 m`), round warm face, copper royal braids + freckles (`tex_face_makeup_rgba.a`); **Heavy** Tartan Plate Skirt, **Destrier**, **Scepter Mace**. *AI Style:* Crowd-clearing bulldozer who smashes through track mobs for bonus boost orbs.
6. **Princess Yasmin** (*The Mirage Acrobat*) — Lithe (`1.61 m`), bronze skin tone, voluminous afro puffs + gold tiara; **Light** Zephyr Split-Silk Tunic, **Palfrey**, **Ribbon Whip**. *AI Style:* Drift-chain virtuoso with maximum cornering speed and late-braking dives.
7. **Princess Odette** (*The Frostswan Tactician*) — Slender (`1.68 m`), pale lavender eyeshadow mask, ice-blue braided updo; **Medium** Swan-Plume Habit, **Unicorn**, **Jousting Lance**. *AI Style:* Patient slipstream stalker who saves full boost reserves for the Act 3 **Prince Snatch Climax**.

---

## 4. Act 3 "Prince Snatch Climax" Sequence Choreography
1. **Coach / Tower Convergence:** When the lead racer crosses `80%` track progress, `RaceDirector` triggers the royal trumpet stinger and brings the Target Prince's moving carriage (or low balcony platform) parallel to the final straightaway.
2. **The Snatch Window:** Entering the glowing saddle-side capture ring triggers a seamless `TwoBoneIK3D` reach + damped spring transfer seating the Prince side-saddle behind the Princess (`+8%` mount mass, celebratory/flustered Prince voice bark, golden heart-banner trail).
3. **Contested Carry & Finish:** Rivals focus attacks on the carrier; suffering a **Tumble** (`Tumble HP == 0`) launches the Prince cleanly upward into a parachute/cushion recovery ring `40 m` ahead so the trailing pack can intercept him before the Finish Arch.