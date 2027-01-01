# Game Design Document: Royal Dash (Working Title)

## 1. High-Concept Pitch
A vibrant, high-energy **cute anime arcade combat-racer** (*Mario Kart* × *Whiplash* × *Road Rash*, with *Above the Forgotten Kingdom*-inspired aerial racing) where customizable Princesses ride fantasy mounts across two distinct championship divisions—charging across **Ground Races** on nimble Ponies, armored Warhorses, Unicorns, and mythic Alicorns, then unlocking **Sky Races** to soar through cloud kingdoms and valley gorges atop Pegasi, Griffins, armored Wyverns, and higher-tier Sovereign Dragons—to out-race, out-fight, and out-smart Rival Princesses and snatch a captive Prince at the finish line.

## 2. Core Design Pillars
1. **Immediate Kinetic Joy:** Every second on the track offers tactile feedback—drifting, jumping, swinging weapons, bashing rivals, and smashing through monsters—amplified by flowing anime hair/dresses and crisp combat hit-stop.
2. **Closed-Loop Systemic Harmony:** Every subsystem pulls on at least two others. Combat fuels health/speed sustain; Prince collection unlocks build perks; mount classes dictate route viability.
3. **Absolute Aesthetic Freedom (Glamour Override):** Stats and visuals are 100% decoupled via one-click Transmog on all Princess outfits, weapons, and mount tack. A player can run a heavy-plate Warhorse brawler while visually wearing a pastel fairy ballgown.
4. **Accessible for Kids, Deep for Adults:** Simple 4-button controls and per-player assists (Auto-Gallop, Magic Guardrails, Auto-Flank Targeting) allow a 6-year-old and a parent to race competitively in 2-player split-screen at a smooth, locked 60 FPS.
5. **No Punishing Dead Ends:** No permanent DNF eliminations and no wasted races. Every race awards progression currencies regardless of placement.

---

## 3. Core Gameplay Loop & Economy

### The Loop
1. **Prep (Royal Stables, High Eyrie & Dressing Room):** Customize Princess appearance (hair, skin, eyes, makeup, body proportions), equip Weapon/Armor loadout, maintain dual equipped mounts (**1 Ground Mount + 1 Sky Mount**), and assign 1 collected Prince as an active passive perk.
2. **Race (3-Act Point-to-Point Ground or Sky Gauntlet):** Enter either a **Ground Race** (Terrestrial Division) or an unlockable **Sky Race** (Sky-Wing Division) against 7 Rival Princesses through a Prince-themed course filled with hazards, shortcuts, Wind-Bell rings, and hostile mobs.
3. **Snatch & Reward:**
   * **1st Place:** Physically scoop up the Prince during the Act 3 climax (from a runaway Gilded Carriage on Ground tracks or a Royal Sky-Galleon / Floating Belfry on Sky tracks), adding him to the **Royal Courtyard** collection, unlocking his passive boon, and opening new Cups/tracks.
   * **Any Finish (1st–8th):** Earn **Royal Ribbons** and **Star Oats** so even a tough loss visibly strengthens the player for a rematch.

### Strict Ground vs. Sky Division Separation & Unlock Progression
* **Separate Race Divisions (10-Mount Roster):** **Ground Races** and **Sky Races** are strictly separate competitive modes. Terrestrial Mounts (`Pony`, `Kirin`, `Unicorn`, `Lion`, `Horse`) compete exclusively in Ground Races; Flying Mounts (`Pegasus`, `Griffin`, `Alicorn`, `Wyvern`, `Dragon`) compete exclusively in Sky Races.
* **Unlocking Sky Races (The Royal Wing License):**
  * All Sky Races begin locked behind the **Sky-Wing Division Gate** (*"Requires an Unlocked Flying Mount"*).
  * Earning the **Royal Wing License**—either by winning Track G2 (*Ironcrest Citadel*) **or** reaching the High Eyrie **Star Oats** milestone (guaranteeing zero progression dead-ends)—invites the player to the **High Eyrie Sky-Dock** to freely **choose 1 starter Flying Mount** from the five flyers (**Pegasus**, **Griffin**, **Alicorn**, **Wyvern**, or **Dragon**).
  * Unlocking that first Flying Mount immediately unlocks the **Sky-Wing Regatta Cup**; the remaining mounts are unlocked via **Star Oats** and Prince rescues.

### Currencies
* **Royal Ribbons:** Earned from race finishes, rival knockdowns, Wind-Bell chains, and stunts. Spent on Princess outfits, hairstyles, weapons, armors, and cosmetic mount flair.
* **Star Oats:** Earned from racing and slaying track mobs. Spent in the Stables and High Eyrie to unlock mounts and level them up (Rank 1 → 5), increasing Max HP, Attack Damage, and visual evolutions.
* **Collected Princes (Meta-Progression):** Unlock higher Championship Cups, equippable passive perks, and Master-Tier Sovereign mounts (**Alicorn** & **Dragon**).

### Outfit & Accessory Tiers
Every outfit and accessory slot offers **40 options** in five tiers: **4 base, 8 bronze, 16 silver, 8 gold and 4 platinum**. This holds for every such slot, including new ones and the mount tack slots. The one exception is lingerie: all of it is base.
Each item feels like its tier: base pieces are basic but still nice, and platinum pieces are super cool, flashy and awesome.
Metal colour follows the tier: no metal on base, copper on bronze, silver on silver, and gold only from gold up.

---

## 4. Dual Health System & Combat (*Road Rash* Core)

### Dual HP Bars & Anti-DNF Recovery (Ground & Mid-Air Safe)
* **Princess HP (Rider Vitality & Poise):** Damaged by rival weapons, spells, and overhead traps.
  * *At 0 HP on Ground (**The Tumble**):* Slapstick somersault off the saddle. The mount loops back to scoop her up (2.5s time penalty), resetting Princess HP to 60% and halving current Power Charge.
  * *At 0 HP in Sky Races (**Aerial Swoop-Catch**):* Slapstick pop upward out of the saddle slowed by a magical Parasol/Ribbon flutter while her Flying Mount loops underneath to catch her smoothly back onto the saddle (2.5s speed penalty, zero fall-to-death DNF).
* **Mount HP (Stamina & Armor):** Damaged by hazards, mount kicks/slams/talons, and wall/heavy-mob collisions.
  * *At 0 HP on Ground (**Winded**):* Mount drops to a dizzy trot for 3 seconds (no boost/jump/mount attacks) before recovering to 60% HP.
  * *At 0 HP in Sky Races (**Gliding Catch-Breath**):* Mount enters an auto-leveled shallow recovery glide for 3 seconds (no wingbeat climb, boost, or mount attacks) cushioned above the track's safety floor/cloud-deck before recovering to 60% HP.
* **Push-Forward Sustain:** Slaying track mobs and chaining **Wind-Bell Rings** (in Sky Races) feeds sustain directly into the player's lane:
  * **Pink Hearts** → Restore Princess HP.
  * **Golden Apples / Wind-Bell Harmonics** → Restore Mount HP & Stamina.

### Princess Weapons
Uses **Auto-Flank Targeting** (planar left/right/front lock-on in Ground Races; 3D ellipsoidal pitch+yaw cone lock-on in Sky Races; directional stick overrides).
* **Tap Attack:** Fast light strike (interrupts windups, clears fodder mobs).
* **Hold Attack:** Charged heavy strike (shatters shields, massive lateral knockback).
* **Weapon Clash:** Simultaneous rival swings lock blades with sparks and push both mounts apart.

| Weapon Class | Range & Arc | Mechanical Identity | Best Mount Pairing (Ground / Sky) |
| :--- | :--- | :--- | :--- |
| **Sword / Saber** | Close, wide side arc | Fast combos; widest Parry window to deflect strikes/spells | Pony, Unicorn / Griffin |
| **Jousting Lance** | Long, narrow forward cone | **Velocity Scaling:** Massive bonus damage while boosting or diving; high Poise damage | Warhorse / Pegasus (dive), Wyvern, Dragon |
| **Magic Wand / Staff** | Medium-long ranged lock-on | Elemental bolts (Ice/Fire/Lightning) using a fast-recharging Mana Pip bar | Unicorn / Pegasus, Dragon |
| **Flail / Morning Star** | Medium sweeping side arc | Slow windup, **Armor-Piercing**, huge knockback into walls/hazards | Warhorse / Wyvern, Dragon |
| **Battle Parasol / Fan** | Short cone + active block | Holding attack raises a Directional Shield that reflects projectiles | Pony, Alicorn / Griffin, Pegasus |

### Armor Classes & Carry Weight
Every Mount has a **Weight Capacity**. Equipping armor heavier than the mount's comfort tier trades agility for survivability:
* **Light (Silk / Enchanted):** Low HP, high Magic/Curse resist, low Poise. Zero weight penalty; `+10%` Pegasus climb, glide & trick speed.
* **Medium (Brigandine / Riding):** Balanced HP, defense, and Poise. Neutral on Coursers/Unicorns and **Griffins**; minor climb penalty on Pegasus.
* **Heavy (Royal Plate):** High HP, high physical reduction, high Poise. Slows Ponies and weakens Pegasus/Griffin climb; **Warhorses (Ground) and Wyverns & Dragons (Sky) ignore the penalty**.

### Track Item Crates (Tactical Consumables Only)
With proper weapons equipped, item crates only grant tactical tools: **Rose Briar Traps**, **Healing Potions**, **Temporary Weapon Enchants** (e.g., Flaming Blade for 10s), and **Comeback Boosts**.

---

## 5. Mount Divisions, Combat & Tack

Mounts are active combat partners with their own **HP Pool**, **Primary Attack** (short cooldown), and **Signature Class Attack** (charged meter), organized into two strictly separate racing divisions:

### 5.1 Ground Division — Terrestrial Mounts (`5 Mounts`)
*Per-mount handling stats live in `data/mounts/mount_stats.json` (lightest & most agile to heaviest & fastest top speed):*

| Mount Class | Stats (Run / Sprint / Accel / Jump / Turn / Weight) | Mount HP | Handling Profile | Primary Attack | Signature Attack | Track Synergy |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Pony** *(Royal Palfrey)* | 18.4 / 23.8 m/s · 23.0 m/s² · 1.3 m (2×) · 3.10 rad/s · 250 kg | Low | Tiny hitbox, tightest drift, instant acceleration, double-jump | **Double Back-Kick:** Blasts tailgaters backward | **Nimble Vault:** Double-jump with landing shockwave | Tight village lanes, hedge slaloms |
| **Celestial Kirin** *(Jade Dragon-Stag)* | 19.0 / 23.4 m/s · 21.0 m/s² · 2.1 m · 2.85 rad/s · 340 kg | Med-High | Agile drift, highest single jump, cloud-step grip over grass | **Antler Tempest:** Sweeping jade lightning arc | **Cloud-Flame Stampede:** High-speed radiant barrier + tracking spirit sparks | Technical courses & mystical shortcuts |
| **Unicorn** *(Starhorn Courser)* | 19.4 / 23.3 m/s · 19.5 m/s² · 1.7 m · 2.65 rad/s · 420 kg | Medium | Balanced speed/handling, fast meter charge | **Horn Gore:** Shield-piercing forward thrust | **Prismatic Blink:** 30m phase-dash damaging enemies | Gothic spires, arcane beam hazards |
| **Sun-Mane Royal Lion** *(Sun-Mane Lion)* | 19.8 / 23.2 m/s · 18.5 m/s² · 1.7 m · 2.45 rad/s · 500 kg | Very High | Strong top speed, fierce poise; ignores Heavy Armor | **Rending Pounce:** Crushing feline claw swipe | **Solar Roar Blitz:** Shockwave roar staggering rivals + blazing sprint | Siege viaducts & combat brawls |
| **Horse** *(Royal Courser)* | 20.2 / 23.4 m/s · 16.5 m/s² · 1.2 m · 2.25 rad/s · 600 kg | High | Highest ground top speed & longest sprint; ignores Heavy Armor | **Iron Shoulder-Slam:** Heavy lateral shove | **Trample Charge:** Unstoppable bulldozer through barriers & mobs | Siege viaducts, destructible shortcuts |

### 5.2 Sky-Wing Division — Flying Mounts (`5 Mounts` — Unlocked via Royal Wing License)
*Players may choose any of the five Flying Mounts; per-mount flight stats live in `data/mounts/mount_stats.json`:*

| Flying Mount | Stats (Cruise / Sprint / Accel / Climb / Turn / Weight) | Mount HP | Flight & Energy Profile | Primary Attack | Signature Attack | Sky Track Synergy |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Pegasus** *(Celestial Skydancer)* | 20.4 / 25.9 m/s · 21.0 m/s² · 16.0 m/s² · 2.45 rad/s · 360 kg | Low-Med | Highest climb rate, rapid wingbeat cadence, tightest air-brake turn, 4.2 m wingspan | **Gale Wing-Buffet:** Wide lateral gust shoving flankers off Wind Roads & deflecting shots | **Valkyrie Sky-Dive:** Folds feathered wings into an arrow dive with velocity-scaled shockwave | Floating marble arches, vertical thermals |
| **Griffin** *(Suncrest Raptor)* | 20.8 / 25.8 m/s · 20.0 m/s² · 15.0 m/s² · 2.38 rad/s · 420 kg | Medium | Crisp roll-snap reversals, high mid-air clash poise, **Thermal Pounce** surge out of Sky-Drifts | **Talon Raking Swoop:** Diagonal claw slash draining *Winded* stamina & tilting rival bank | **Raptor Screech & Pounce:** Forward sonic slow cone + homing aerial lunge onto leader | Forest canopy gorges, tight canyon slaloms |
| **Alicorn** *(Winged Astral Steed)* | 21.4 / 25.7 m/s · 18.5 m/s² · 14.5 m/s² · 2.20 rad/s · 500 kg | Med-High | Balanced sky-hybrid; strong climb + steady cruise across 4.8 m wingspan | **Starlight Horn-Lance:** Piercing forward astral beam | **Celestial Ascension:** Radiant starlight vortex shielding rider & boosting ring chains | High-altitude speedways & ring chains |
| **Wyvern** *(Stormscale Bruiser)* | 22.0 / 25.8 m/s · 17.0 m/s² · 13.5 m/s² · 2.00 rad/s · 620 kg | High | Heavy 2-legged draconic flyer; high dive momentum, ignores **Heavy Armor** penalty, 5.0 m wingspan | **Barbed Tail-Lash:** Sweeping venomous tail-vane smash clearing flankers & tailgaters | **Stormscale Blitz:** Armored corkscrew barrel-roll smashing sky-barriers & scattering rivals | Tempest viaducts, heavy mob blockades |
| **Dragon** *(Reedcrown Dragon)* | 22.6 / 25.8 m/s · 16.0 m/s² · 12.5 m/s² · 1.85 rad/s · 720 kg | Very High | Four-legged royal dragon; highest cruise & dive speed, longest sprint, ignores **Heavy Armor**, 5.4 m wingspan | **Cinder Breath / Tail-Vane Sweep:** Forward flame-cone burst or heavy tail-fin slam | **Sovereign Ember Jet:** 3.5s draconic afterburner jet-stream leaving a scorching slipstream wake | Sea of Clouds & Storm Eyries |

### Mount Tack Slots (All Transmog-Enabled Across Both Divisions)
1. **Horseshoes (Ground) / Pinion & Wing-Claw Bands (Sky):** Terrain grip or wingbeat climb efficiency + Kick/Talon/Tail damage modifiers.
2. **Saddle:** Ground Drift / Aerial Sky-Drift responsiveness + Rider Stability (reduces Poise damage).
3. **Barding / Chamfron:** Boosts Mount Max HP + frontal ramming spikes or magic reflection.
4. **Mane, Wings, Tail & Flair:** Pure cosmetic customization (braids, dyes, feathered/membrane wing patterns, crown horns, gallop & wingtip vortex trails).

---

## 6. Controls, Aerial Flight Feel & Accessibility

Designed to fit cleanly on a single Switch Joy-Con or standard gamepad (4 core actions across both divisions):
* **Left Stick:**
  * *Ground Races:* Steer Left/Right (and optional weapon aim override).
  * *Sky Races:* Bank Left/Right + Pitch Climb/Dive (diving trades altitude for surge speed and folds wings; pulling up spends kinetic speed for lift).
* **Button A (Jump & Drift on Ground / Leap, Wingbeat & Sky-Drift in Air):**
  * *Ground Races:* Tap to Jump/Stunt Trick; hold in turns to Drift-Gallop (Blue → Pink → Gold boost tiers).
  * *Sky Races:* Press on the starting cliff ledge for a **Ceremonial Leap Boost**; tap in flight for a **Powered Wingbeat**; **hold while banking** to flare tail vanes/feathers into an **Air-Brake "Sky-Drift"** (`+40%` tighter turn radius, charging Blue → Pink → Gold vortex boosts along wingtip wakes).
  * *Low-Altitude "Skim Rush":* Flying within `4–10 m` of rooftops, rivers, or cloud-decks triggers visible ground wakes, turn-panned stereo wind rush, and `+15%` faster Sky-Drift boost charging.
* **Button X (Princess Weapon):** Tap for light attack; hold for heavy charged strike / Parasol block.
* **Button B (Mount Attack):** Primary mount kick/slam/buffet/talon/breath (triggers Signature Attack when meter is full, or mapped to `R` for advanced players).

### Independent Per-Player Assists (Split-Screen Friendly)
* **Auto-Gallop / Cruise Throttle:** Automatic forward ground acceleration and baseline aerial cruise thrust.
* **Magic Guardrails (Ground) & Predictive Terrain/Wing Envelope (Sky):** Gentle steering nudge away from pits on ground; curved-arc terrain look-ahead, gate-lintel ducking, and automatic inside-wing wall tucking in flight so players never snag or hard-crash on scenery.
* **Wind-Road Assist (Sky Races — *ATFK*-Inspired):** Near the golden Wind-Bell mote trail, easing off the stick smoothly trims heading, altitude, and speed along the 3D route; **any manual bank, climb, dive, or wingbeat immediately takes 100% authority** for shortcuts or combat.
* **Smart Drift & Steady Horizon Camera:** Optional auto-drift on sharp turns, per-player `Invert Flight Pitch`, and `Steady Horizon` camera leveling (`calm` mode) for motion-comfort in split-screen.
* **Combat Assist:** Widens parry windows, enables soft-lock on Wands/Bows, and speeds up post-Tumble recovery.