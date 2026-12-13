# Game Design Document: Royal Dash (Working Title)

## 1. High-Concept Pitch
A vibrant, high-energy **cute anime arcade combat-racer** (*Mario Kart* × *Whiplash* × *Road Rash*) where customizable Princesses ride evolving fantasy mounts—from nimble Ponies to armored Warhorses, Unicorns, Pegasi, and Alicorns—through dramatic, obstacle-filled fantasy gauntlets to out-race, out-fight, and out-smart Rival Princesses and snatch a captive Prince at the finish line.

## 2. Core Design Pillars
1. **Immediate Kinetic Joy:** Every second on the track offers tactile feedback—drifting, jumping, swinging weapons, bashing rivals, and smashing through monsters—amplified by flowing anime hair/dresses and crisp combat hit-stop.
2. **Closed-Loop Systemic Harmony:** Every subsystem pulls on at least two others. Combat fuels health/speed sustain; Prince collection unlocks build perks; mount classes dictate route viability.
3. **Absolute Aesthetic Freedom (Glamour Override):** Stats and visuals are 100% decoupled via one-click Transmog on all Princess outfits, weapons, and mount tack. A player can run a heavy-plate Warhorse brawler while visually wearing a pastel fairy ballgown.
4. **Accessible for Kids, Deep for Adults:** Simple 4-button controls and per-player assists (Auto-Gallop, Magic Guardrails, Auto-Flank Targeting) allow a 6-year-old and a parent to race competitively in 2-player split-screen at a smooth, locked 60 FPS.
5. **No Punishing Dead Ends:** No permanent DNF eliminations and no wasted races. Every race awards progression currencies regardless of placement.

---

## 3. Core Gameplay Loop & Economy

### The Loop
1. **Prep (Royal Stables & Dressing Room):** Customize Princess appearance (hair, skin, eyes, makeup, body proportions), equip Weapon/Armor loadout, train/accessorize a Mount, and assign 1 collected Prince as an active passive perk.
2. **Race (3-Act Point-to-Point Gauntlet):** Race against 7 Rival Princesses through a Prince-themed track filled with hazards, destructible shortcuts, and hostile mobs.
3. **Snatch & Reward:**
   * **1st Place:** Physically scoop up the Prince at the finish line, adding him to the **Royal Courtyard** collection, unlocking his passive boon, and opening new Cups/tracks.
   * **Any Finish (1st–8th):** Earn **Royal Ribbons** and **Star Oats** so even a tough loss visibly strengthens the player for a rematch.

### Currencies
* **Royal Ribbons:** Earned from race finishes, rival knockdowns, and stunts. Spent on Princess outfits, hairstyles, weapons, armors, and cosmetic mount flair.
* **Star Oats:** Earned from racing and slaying track mobs. Spent in the Stables to level up Mounts (Rank 1 → 5), increasing their Max HP, Attack Damage, and unlocking visual evolutions.
* **Collected Princes (Meta-Progression):** Unlock higher Championship Cups, master mounts (Alicorn), and equippable passive perks.

---

## 4. Dual Health System & Combat (*Road Rash* Core)

### Dual HP Bars & Anti-DNF Recovery
* **Princess HP (Rider Vitality & Poise):** Damaged by rival weapons, spells, and overhead traps.
  * *At 0 HP (**The Tumble**):* Slapstick somersault off the saddle. The mount loops back to scoop her up (2.5s time penalty), resetting Princess HP to 60% and halving current Power Charge.
* **Mount HP (Stamina & Armor):** Damaged by ground hazards, mount kicks/slams, and wall/heavy-mob collisions.
  * *At 0 HP (**Winded**):* Mount drops to a dizzy trot for 3 seconds (no boost/jump/mount attacks) before recovering to 60% HP.
* **Push-Forward Sustain:** Slaying track mobs drops magnetized pickups directly into the player's lane:
  * **Pink Hearts** → Restore Princess HP.
  * **Golden Apples** → Restore Mount HP.

### Princess Weapons
Uses **Auto-Flank Targeting** (automatically swings toward the nearest enemy on the left, right, or front; directional stick overrides).
* **Tap Attack:** Fast light strike (interrupts windups, clears fodder mobs).
* **Hold Attack:** Charged heavy strike (shatters shields, massive lateral knockback).
* **Weapon Clash:** Simultaneous rival swings lock blades with sparks and push both mounts apart.

| Weapon Class | Range & Arc | Mechanical Identity | Best Mount Pairing |
| :--- | :--- | :--- | :--- |
| **Sword / Saber** | Close, wide side arc | Fast combos; widest Parry window to deflect strikes/spells | Pony, Unicorn |
| **Jousting Lance** | Long, narrow forward cone | **Velocity Scaling:** Massive bonus damage while boosting/charging; high Poise damage | Warhorse, Pegasus (dive) |
| **Magic Wand / Staff** | Medium-long ranged lock-on | Elemental bolts (Ice/Fire/Lightning) using a fast-recharging Mana Pip bar | Unicorn, Pegasus |
| **Flail / Morning Star** | Medium sweeping side arc | Slow windup, **Armor-Piercing**, huge knockback into walls/hazards | Warhorse |
| **Battle Parasol / Fan** | Short cone + active block | Holding attack raises a Directional Shield that reflects projectiles | Pony, Alicorn |

### Armor Classes & Carry Weight
Every Mount has a **Weight Capacity**. Equipping armor heavier than the mount's comfort tier trades agility for survivability:
* **Light (Silk / Enchanted):** Low HP, high Magic/Curse resist, low Poise. Zero weight penalty; +10% Pegasus glide & trick speed.
* **Medium (Brigandine / Riding):** Balanced HP, defense, and Poise. Neutral on Horses/Unicorns; minor jump penalty on Pegasus.
* **Heavy (Royal Plate):** High HP, high physical reduction, high Poise. Slows Ponies and weakens Pegasus glide; **Warhorses ignore the penalty**.

### Track Item Crates (Tactical Consumables Only)
With proper weapons equipped, item crates only grant tactical tools: **Rose Briar Traps**, **Healing Potions**, **Temporary Weapon Enchants** (e.g., Flaming Blade for 10s), and **Comeback Boosts**.

---

## 5. Mount Classes, Combat & Tack

Mounts are active combat partners with their own **HP Pool**, **Primary Attack** (short cooldown), and **Signature Class Attack** (charged meter).

| Mount Class | Mount HP | Handling Profile | Primary Attack | Signature Attack | Track Synergy |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Pony** *(Starter)* | Low | Tiny hitbox, tightest drift, instant acceleration | **Double Back-Kick:** Blasts tailgaters backward | **Nimble Vault:** Double-jump with landing shockwave | Tight corridors, trap-heavy dungeons |
| **Warhorse** | Very High | Heavy weight, high top speed, wide drift | **Iron Shoulder-Slam:** Heavy lateral shove | **Trample Charge:** Unstoppable bulldozer through barriers & mobs | Siege hills, destructible shortcuts |
| **Unicorn** | Medium | Balanced speed/handling, fast meter charge | **Horn Gore:** Shield-piercing forward thrust | **Prismatic Blink:** 30m teleport damaging phased enemies | Magic arenas, wizard beams |
| **Pegasus** | Low-Med | Light weight, high jump arc, low ram resist | **Wing Buffet:** Sideways gale shoving flanks & deflecting shots | **Sky-Dive Strike:** Swooping dive-bomb from a glide | Cloud kingdoms, vertical gaps |
| **Alicorn** *(Master)* | Med-High | Hybrid Unicorn/Pegasus; fragile if cornered | **Starlight Kick:** Arcane rear-kick leaving a damage trail | **Nova Glide:** Glide firing auto-tracking mini-bolts | Master Cups & remix tracks |

### Mount Tack Slots (All Transmog-Enabled)
1. **Horseshoes:** Terrain grip + Kick/Trample damage modifiers.
2. **Saddle:** Drift responsiveness + Rider Stability (reduces Poise damage).
3. **Barding / Chamfron:** Boosts Mount Max HP + frontal ramming spikes or magic reflection.
4. **Mane, Tail & Flair:** Pure cosmetic customization (braids, dyes, wing patterns, horn crystals, gallop trails).

---

## 6. Controls & Accessibility

Designed to fit cleanly on a single Switch Joy-Con or standard gamepad (4 core actions):
* **Left Stick:** Steer (and optional weapon aim override).
* **Button A (Jump / Drift):** Tap to Jump/Stunt Trick; hold in turns to Drift-Gallop (Blue → Pink → Gold boost tiers).
* **Button X (Princess Weapon):** Tap for light attack; hold for heavy charged strike / Parasol block.
* **Button B (Mount Attack):** Primary mount kick/slam/buffet (triggers Signature Attack when meter is full, or mapped to `R` for advanced players).

### Independent Per-Player Assists (Split-Screen Friendly)
* **Auto-Gallop:** Automatic forward acceleration.
* **Magic Guardrails:** Gentle steering nudge away from bottomless pits.
* **Smart Drift:** Auto-initiates drift on sharp corners.
* **Combat Assist:** Widens parry windows, enables soft-lock on Wands, and speeds up post-Tumble recovery.