# Storyboard, World Blueprints & Cast — Princess Combat Racer

## 1. Tone, Visual "Juice" & Camera Direction
* **High-Craft Anime Spectacle:** Crisp cel-shaded silhouettes, AgX punchy saturation, speed-line edge vignettes during drift boosts, 3-frame anime hit-stop on Heavy Lance impacts, backlit wing membranes/pinions with dual helical wingtip vortex wakes in Sky Races, and dynamic ribbon/hair trails powered by velocity- and downdraft-injected `SpringBoneSimulator3D`.
* **3D Royal Hub Flow:** Between races, the player's custom Princess strolls seamlessly between the **Grand Courtyard**, **Dressmaker's Atelier** (live mirror turntable for body/hair/outfit edits), **Royal Stables** (Ground Mount bonding & tack), **High Eyrie Sky-Dock** (perched above the Stables—unlocks upon earning the **Royal Wing License** to claim a starter **Pegasus, Griffin, or Wyvern** and eventually the higher-tier **Sovereign Dragon**), and **Suitors' Balcony** (equipping rescued Prince Boons).
* **Unified *Royal Tournament Heraldry* UI/UX (`docs/UI_STYLE_GUIDE.md`):** From the Title Screen and Royal Atelier through the Stables, High Eyrie, Cup Board, and 1P/2P Race HUD, every interface shares the same deep velvet-plum cards, painted crimson-and-gold filigree 9-slice frames, jewel-bezel medallions, `Cinzel-Bold` / `Nunito-SemiBold` typography, and live `Forward+` 3D stage framing.

---

## 2. Two-Division Championship Lineup & Target Princes
*(Aligned with `implementation-plan.md` Milestones 4–10. **Ground Races** and **Sky Races** are strictly separate divisions; Sky Races unlock only after the player claims their first Flying Mount at the High Eyrie.)*

### 2.1 Ground Royal Cup (`RaceDomain.GROUND` — Terrestrial Mounts Only)

#### Track G1: Fantasy English Countryside — *"Meadowbrook Royal Chase"* (Wave 2 Vertical Slice)
* **Visual Refs:** `05_tracks_and_ui/01..03_countryside_*`. Sun-drenched chalk cliffs, hedgerow lanes, blooming orchards, cobblestone mill villages, and floral tournament pavilions.
* **3-Act Blueprint:**
  * *Act 1 (Hedgerow Sprint):* Wide rolling meadow straightaways with sheep-flock slaloms, stone brook jumps, and windmill slipstream tunnels.
  * *Act 2 (Cobblestone Market & Orchard Fork):* Split high/low route — upper thatched-roof ramp shortcut (favors Light/Pony jumpers) vs. lower sunken cider-cart brawl lane (favors Heavy/Warhorse chargers).
  * *Act 3 (The Gilded Carriage Snatch):* Racers converge onto the Royal Highway alongside a runaway gilded coach to snatch **Prince Cedric of Meadowbrook** from the balcony roof and sprint 400 m through the Rose Arch finish.
* **Target Prince & Boon:** **Prince Cedric of Meadowbrook** (*The Pastoral Botanist*) — **Boon: *Tailwind Blossom*** (`+12%` slipstream draft acceleration and faster *Winded* stamina recovery).

#### Track G2: Ironcrest Citadel — *"Forgefire Viaduct"* (Milestone 10 — *Grants Royal Wing License*)
* **3-Act Blueprint:** Dwarven mountain viaducts, swinging crucible pendulums, molten slag jump-grates, and armored minecart convoys. *(Winning Track G2—or reaching the High Eyrie Star Oats threshold—grants the **Royal Wing License** and opens the Sky-Wing Regatta Cup.)*
* **Target Prince & Boon:** **Prince Alaric of Ironcrest** (*The Clockwork Artificer*) — **Boon: *Tempered Poise*** (`+20%` *Tumble* posture resistance and metallic spark shockwave on shield/fan parry).

#### Track G3: Warlock's Descent — *"Thornspire Gauntlet"* (Milestone 10 — *Ground Cup Finale*)
* **3-Act Blueprint:** Storm-lit gothic spire spiral, animated bramble gates, cursed gargoyle crossfire, and collapsing obsidian causeway around the Dark Belfry. *(Completing the Ground Royal Cup + Star Oats unlocks the Master Ground **Alicorn**.)*
* **Target Prince & Boon:** **Prince Dorian of Ravenshollow** (*The Hex-Bound Poet*) — **Boon: *Velvet Thorns*** (Weapon hits leech `10%` of target's *Winded* stamina gauge and briefly slow rival mount top speed).

---

### 2.2 Sky-Wing Regatta Cup (`RaceDomain.SKY` — Flight-Gated, Flying Mounts Only)

#### Track S1: Reedcrown Valley — *"Maple Mist & Sea of Clouds"* (Milestone 10 — *ATFK*-Inspired Sky Opener)
* **Tone & Visuals:** Directly inspired by *Above the Forgotten Kingdom*. Golden silvergrass cliffs, vermilion maple woods, river waterfall gorges, luminous golden Wind-Bell mote rings, and sunlit cloud seas crowned by floating pagodas.
* **3-Act Blueprint:**
  * *Act 1 (Ceremonial Cliff Leap & Sunweave Meadow):* 8 flyers perched abreast between vermilion lantern poles leap off the high cliff ledge into a speed-gathering valley dive across waving silvergrass and red gate arches.
  * *Act 2 (Vermilion Maple Gorge & Basalt Waterfall Arches):* High-speed banked slaloms beneath autumn maple crowns (exercising inside-wing wall tucking and dithered canopy cutaway) and low-altitude river-spray Skim Rush beneath stone arches.
  * *Act 3 (Sea of Clouds & Imperial Sky-Barge Snatch):* Racers chain ascending musical Wind-Bell rings (`Do → Re → Mi → Fa → Sol → La`) punching up through the cloud deck into brilliant sunlight to snatch **Prince Kaelen of Reedcrown** from a silk-sailed **Imperial Sky-Barge**.
* **Target Prince & Boon:** **Prince Kaelen of Reedcrown** (*The Cloud-Chime Composer*) — **Boon: *Windbell Resonance*** (`+15%` Wind-Bell stamina restore and wider golden Wind-Road slipstream trim radius).

#### Track S2: Nimbus Skyway — *"Celestial Regatta"* (Milestone 10)
* **3-Act Blueprint:** Floating marble aqueducts, cloud-whale updraft bounce thermals, stained-glass wind tunnels, breaking aurora bridges, and Act 3 runaway **Royal Sky-Galleon** Snatch.
* **Target Prince & Boon:** **Prince Lucian of Nimbus** (*The Starlight Astrologer*) — **Boon: *Zephyr Stride*** (`+18%` Sky-Drift vortex boost charge speed and bonus climb lift out of dives).

#### Track S3: Stormspire Eyrie — *"Sovereign's Roost"* (Milestone 10 — *Sky Cup Finale & Sovereign Dragon Gate*)
* **3-Act Blueprint:** Shattered astral spires rising above thunderhead anvils, lightning-conductor ring gates, ancient colossal ribcage tunnels, and Act 3 **Floating Observatory Belfry** Snatch. *(Conquering the Sky-Wing Regatta Cup + Star Oats unlocks the **Higher-Tier Sovereign Dragon**.)*
* **Target Prince & Boon:** **Prince Cassian of Stormspire** (*The Tempest Cartographer*) — **Boon: *Gale Sovereign*** (`+12%` dive terminal velocity and `+20%` Wing-Buffet / Tail-Lash / Cinder-Breath shockwave radius).

#### Bonus Aerial Courses: High-Sky Kingdom Regattas (Milestone 10)
* **Meadowbrook High-Sky Regatta** & **Ironcrest Cloud-Forge Regatta**: High-altitude aerial ring courses suspended above the chalk cliffs/windmills of Track G1 and the mountain peaks/airship docks of Track G2, giving Flying Mounts 5 playable aerial courses while maximizing environment asset reuse.

---

## 3. Complete 7-Rival Princess Roster (+ Player = 8 Racers on Grid)
All 7 Rival Princesses are instantiated directly from `base_princess.glb` using distinct BlendShape presets, canonical UV makeup masks, modular 3-slot hair, and 3-channel shader palettes (`docs/reference_art/03_rivals_and_princes/`). Each Rival maintains a signature **Ground Mount** and **Sky Mount** (upgrading to Sovereign **Dragon** in Master Sky Cup heats where noted):

1. **Princess Aurelia** (*The Sunlance Paragon*) — Tall (`1.75 m`), athletic build, golden ringlets; **Heavy** Jousting Plate Ballgown, **Jousting Lance**. *Mounts:* **Warhorse** (Ground) / **Wyvern → Sovereign Dragon** (Sky). *AI Style:* Aggressive apex blocker and high-velocity dive/charge bruiser.
2. **Princess Rosalind** (*The Briar Rose Duelist*) — Medium (`1.64 m`), heart face, crimson twin-tails; **Medium** Courser Dress, **Steel War-Fan**. *Mounts:* **Unicorn** (Ground) / **Griffin** (Sky). *AI Style:* Counter-parry dogfighter who punishes close-range overtakes.
3. **Princess Celeste** (*The Gossamer Sylph*) — Petite (`1.51 m`), oval face, silver wavy hair; **Light** Silk Riding Habit, **Royal Recurve Bow**. *Mounts:* **Unicorn** (Ground) / **Pegasus** (Sky). *AI Style:* High-road thermal shortcut sniper who avoids melee scrums.
4. **Princess Morgana** (*The Velvet Tempest*) — Statuesque (`1.73 m`), sharp upturned eyes, raven straight hime-cut; **Medium** Gothic Riding Gown, **Ribbon Whip**. *Mounts:* **Warhorse** (Ground) / **Griffin** (Sky). *AI Style:* Mid-pack disruptor specializing in pulling leaders off racing lines and Wind Roads.
5. **Princess Brighid** (*The Highland Ironclad*) — Sturdy (`1.70 m`), round warm face, copper royal braids + freckles (`tex_face_makeup_rgba.a`); **Heavy** Tartan Plate Skirt, **Scepter Mace**. *Mounts:* **Warhorse** (Ground) / **Wyvern** (Sky). *AI Style:* Crowd-clearing bulldozer who smashes through barriers and sky-mobs for bonus boost orbs.
6. **Princess Yasmin** (*The Mirage Acrobat*) — Lithe (`1.61 m`), bronze skin tone, voluminous afro puffs + gold tiara; **Light** Zephyr Split-Silk Tunic, **Ribbon Whip**. *Mounts:* **Pony** (Ground) / **Griffin** (Sky). *AI Style:* Drift- and Sky-Drift-chain virtuoso with maximum cornering snap and low-altitude Skim Rush mastery.
7. **Princess Odette** (*The Frostswan Tactician*) — Slender (`1.68 m`), pale lavender eyeshadow mask, ice-blue braided updo; **Medium** Swan-Plume Habit, **Jousting Lance**. *Mounts:* **Unicorn → Alicorn** (Ground) / **Pegasus → Sovereign Dragon** (Sky). *AI Style:* Patient slipstream stalker who saves full boost reserves for the Act 3 **Prince Snatch Climax**.

---

## 4. Act 3 "Prince Snatch Climax" Sequence Choreography (Ground & Sky Variants)
1. **Coach / Sky-Galleon Convergence:** When the lead racer crosses `80%` track progress, `RaceDirector` triggers the royal trumpet stinger and brings the Target Prince's runaway **Gilded Carriage** (Ground Races) or **Royal Sky-Galleon / Imperial Sky-Barge** (Sky Races) parallel to the final corridor.
2. **The Snatch Window:** Entering the glowing saddle-side capture ring triggers a seamless `TwoBoneIK3D` reach + damped spring transfer seating the Prince side-saddle behind the Princess (`+8%` mount mass, celebratory/flustered Prince voice bark, golden heart-banner trail).
3. **Contested Carry & Finish:** Rivals focus attacks on the carrier; suffering a **Tumble / Aerial Swoop-Catch** (`Princess HP == 0`) launches the Prince cleanly upward into a royal parachute / updraft cushion ring `40 m` ahead along the road or Wind Road so the trailing pack can intercept him before the Finish Arch.