# UI/UX Style Guide — Princess Combat Racer (*Style 1: Refined Royal Glass & Royal Heraldry*)

## 1. Visual Identity & Core Design Philosophy
**Princess Combat Racer** uses a unified **`Style 1 — Refined Royal Glass`** UI/UX language (*modern anime RPG glass craft paired with Royal Tournament Heraldry*): **translucent frosted obsidian-plum glass surfaces, `1 px` champagne-gold hairlines, `3 px` gold-underline sub-tabs, flat circular color swatches with `2 px` offset gold active selection rings, emerald glass primary CTAs, sculpted heraldic crests/icons, and real `4× MSAA` cel-shaded 3D anime stages**.

All shared tokens and procedural widget builders live in a single canonical source of truth: **`res://scripts/ui/royal_atelier_theme_builder.gd` (`RoyalAtelierThemeBuilder.GLASS_*`)**.

### 1.1 Five Non-Negotiable UI Pillars
1. **Stage-First Asymmetric Framing (`66.5%` Live 3D World / `33.5%` Floating Glass Chrome):** Front-end menus and configurators never bury the anime characters, outfits, or mounts behind opaque full-screen spreadsheets:
   * **Main Menu (`res://scenes/ui/main_menu.tscn`):** Left `33.5%` winged royal crest + frosted obsidian-plum glass navigation card; right `66.5%` live 3D courtyard with flanking Companion Mount Bay glass badges, quiet 1-row top-right Stage Bar, and bottom-center glass nameplate capsule.
   * **Unified Configurator Shell (`Royal Persona` & `Royal Stables`):** Top-left **`[ ←  Back ]`** button (`Esc` / Gamepad `B` → `main_menu.tscn`, guarded by an unsaved-changes glass modal when dirty) beside the **`[ Royal Persona | Royal Stables ]`** domain switcher; left `33.5%` frosted dark-plum glass panel (`GLASS_PANEL_BG`, `1 px` `GLASS_BORDER`) with **3 symmetric `3 px` gold-underline sub-tabs** (`Persona | Wardrobe | Armory [Soon]` and `Mount | Accessories | Armory [Soon]`) and sticky **`[ ↶ Undo ] [ Randomize ▾ ] [ Reset ▾ ] [ Save ]`** footer (`20`-step undo stack); right `66.5%` live `Forward+` AgX 3D turntable stage with dynamic optical `Camera3D.h_offset` re-centering, single-row top-right Stage Bar, unified 3-tab right-side **`Studio ▾`** drawer (`Lighting | Wind & Cloth | Graphics`), and bottom-center glass nameplate capsule.
2. **Refined Royal Glass Craft Over Heavy Baroque Clutter or Programmer Art (Hard Guardrail):** All front-end menus, configurators, drawers, popovers, and modals use `RoyalAtelierThemeBuilder.GLASS_*` frosted obsidian-plum panels paired with clean heraldic icons (`res://scenes/ui/art/icon_*.png`), the game's winged coat-of-arms crest (`logo_winged_royal_crest.png`), and real `4× MSAA` 3D portrait cards (`res://scenes/ui/art/cards/`). Heavy stretched parchment scrolls, multi-row ornament clutter, and bare default/gray programmer-art `StyleBoxFlat` boxes are forbidden.
3. **Instant Visual Readability at 60 FPS (Kids-to-Adults & 2P Split-Screen):** Every interactive option pairs a crisp visual icon, flat color dot, or `4× MSAA` 3D portrait card with concise, high-contrast ivory/champagne typography (`Cinzel-Bold` display titles + sentence-case `Nunito-SemiBold` UI labels) readable from couch distance and in 2-player split-screen.
4. **Complete 4-State Tactile Feedback (`Normal / Hover / Pressed / Focus`):** Every button, navigation blade, sub-tab, card, color dot, and toggle must explicitly style all four states (`normal`, `hover`, `pressed`, `focus`) and wire keyboard/gamepad `focus_neighbor_*` chains so controller navigation feels as crisp as mouse input.
5. **1:1 Unified Stage Rendering & Lighting Parity (Hard Invariant):** The rendering techniques, shader lighting styles, Royal World / Atmosphere presets, top-right 1-click mood/world pills, fine-tuning lighting controls (Sun Yaw/Pitch, Rim, Shade Depth, Bloom, Komorebi Dapple, Sun/Shadow Tints), directional shadow quality, continuous 3D Wind Vector + 6 `ClothMaterialPhysicsConfig` presets, and graphics presets across **Main Menu**, **Royal Persona**, and **Royal Stables** MUST ALWAYS derive from a single shared source of truth (`RoyalStageBackdrop` / `RoyalStageBackdrop` + `GraphicsManager` + `anime_toon_uber.gdshader`).

---

## 2. Canonical Color Palette & Semantic Tokens (`RoyalAtelierThemeBuilder`)
All GDScript UI builders must bind directly to `RoyalAtelierThemeBuilder.GLASS_*` rather than hardcoding per-screen gray or opaque plum colors:

### 2.1 `Style 1 — Refined Royal Glass` Surface, Border & Text Tokens
| Token (`RoyalAtelierThemeBuilder.*`) | Godot `Color(...)` | Usage |
| :--- | :--- | :--- |
| `GLASS_PANEL_BG` | `Color(0.10, 0.07, 0.13, 0.86)` | Primary floating left `33.5%` glass panel, Main Menu navigation card, top-right Stage Bar, and nameplate capsule |
| `GLASS_DRAWER_BG` | `Color(0.09, 0.06, 0.12, 0.92)` | Right-side `Studio ▾` drawer (`Lighting · Wind & Cloth · Graphics`) and auto-fading toast pill |
| `GLASS_MODAL_BG` | `Color(0.08, 0.05, 0.11, 0.96)` | Dropdown popovers (`World`, `Graphics`, `Randomize`, `Reset`, `Gait`) and modal confirmation cards |
| `GLASS_BORDER` | `Color(0.84, 0.72, 0.48, 0.44)` | `1 px` translucent champagne-gold outer hairline border on glass panels, bars, and capsules |
| `GLASS_CARD_BG` | `Color(0.16, 0.11, 0.20, 0.80)` | Idle portrait cards, Paperdoll slot tiles, and idle Main Menu navigation blades |
| `GLASS_CARD_HOVER_BG` | `Color(0.25, 0.15, 0.28, 0.90)` | Hovered portrait card & Paperdoll tile fill |
| `GLASS_CARD_SEL_BG` | `Color(0.46, 0.14, 0.26, 0.90)` | Active/selected card, Paperdoll slot, and focused/hovered Main Menu blade crimson-glass fill |
| `GLASS_CARD_BORDER` | `Color(0.82, 0.70, 0.48, 0.25)` | Subtle `1 px` hairline border on idle cards, pills, and slider tracks |
| `GLASS_CARD_SEL_BORDER` | `Color(0.96, 0.83, 0.50, 0.96)` | Active selection ring (`1–2 px` champagne-gold border + `4 px` left blade accent bar) |
| `GLASS_PILL_IDLE_BG` / `GLASS_PILL_ACT_BG` | `Color(0.17, 0.12, 0.21, 0.76)` / `Color(0.54, 0.15, 0.28, 0.94)` | Segmented section pills, channel pills, and popover items (idle vs. active) |
| `GLASS_TAB_WASH` / `GLASS_GOLD_LINE` | `Color(0.52, 0.14, 0.26, 0.30)` / `Color(0.95, 0.82, 0.50, 1.00)` | Active `3 px` gold-underline sub-tab wash, active swatch selection ring, and slider fill bar |
| `GLASS_DIVIDER` | `Color(0.84, 0.72, 0.48, 0.20)` | `1 px` horizontal and vertical hairline section dividers |
| `GLASS_CTA_BG` / `GLASS_CTA_BORDER` | `Color(0.13, 0.48, 0.34, 0.96)` / `Color(0.78, 0.93, 0.74, 0.88)` | Primary positive emerald glass CTA (`Save Persona`, `Equip & Save`, `Save & Leave`, `Race`) |
| `GLASS_TEXT_GOLD` | `Color(0.99, 0.91, 0.70, 1.00)` | `Cinzel-Bold` titles, active sub-tabs/pills, focused Main Menu blade titles, and nameplate headings |
| `GLASS_TEXT_MAIN` | `Color(0.97, 0.95, 0.93, 1.00)` | Primary `Nunito-SemiBold` labels, idle button captions, and slider titles |
| `GLASS_TEXT_MUTED` / `GLASS_TEXT_LOCKED` | `Color(0.76, 0.70, 0.75, 1.00)` / `Color(0.56, 0.51, 0.58, 0.86)` | Secondary hints, subtitles, `[Soon]` tags, and build metadata |

### 2.2 Gameplay, Division & Combat HUD Semantic Tokens
| Semantic Element | Primary Color (`sRGB`) | Trim / Glow | Usage |
| :--- | :--- | :--- | :--- |
| **Princess HP (*Vitality / Poise*)** | `#F2547D` (Rose-Crimson) | `#FFD6E2` | Top-left Heart HP gauge & *Pink Heart* sustain pickups |
| **Mount HP (*Stamina / Armor*)** | `#F5B83D` (Honey-Amber) | `#FFF0B8` | Top-left Horseshoe (Ground) / Wing (Sky) gauge & *Golden Apple* pickups |
| **Drift / Sky-Drift Charge Tiers** | `#42B8FF` → `#FF5CA8` → `#FFD447` | White-Gold bloom | Tier 1 (Azure) → Tier 2 (Rose-Magenta) → Tier 3 (Sovereign Gold) boost rings & wakes |
| **Ground Royal Cup Badge** | `#C98A32` (Burnished Bronze-Gold) | `#F7E3AD` | Ground Division (`RaceDomain.GROUND`) cup banners, Pony/Warhorse/Unicorn/Kirin/Lion tags |
| **Sky-Wing Regatta Badge** | `#3B8EEA` (Celestial Azure-Gold) | `#D6F0FF` | Sky Division (`RaceDomain.SKY`) banners, Royal Wing License crest, Pegasus/Griffin/Wyvern/Alicorn/Dragon tags |

---

## 3. Typography System (`res://scenes/ui/fonts/`)
Never rely on Godot's fallback system font in player-facing screens. Always bind the two bundled fonts and avoid noisy `─── ✦ ALL CAPS ✦ ───` divider banners inside panels:

1. **Royal Display & Heraldic Serif — `res://scenes/ui/fonts/Cinzel-Bold.ttf`:**
   * **Reserved Strictly For:** Top-level domain switchers (`Royal Persona`, `Royal Stables`), Main Menu navigation blade titles, modal headings (`Unsaved Changes`), Princess/Mount/Rival nameplates, and Race Position Numerals (`1st / 8`, `FINAL LAP`, `PRINCE SNATCH!`).
   * **Shadow Treatment:** Apply `font_shadow_color = Color(0.06, 0.02, 0.05, 0.82)` with `shadow_offset_y = 2` (plus `outline_size = 3..5` in dark plum `#1A0A14` when floating directly over an active race camera).
2. **Clean Sentence-Case UI Sans — `res://scenes/ui/fonts/Nunito-SemiBold.ttf`:**
   * **Used For Everything Interactive & Dense:** `3 px` gold-underline sub-tabs (`Persona`, `Wardrobe`, `Armory  [Soon]`), sentence-case section headers (`RoyalAtelierThemeBuilder.make_section_header`), pill buttons, primary emerald CTA labels, Main Menu blade subtitles, Paperdoll & portrait card captions, slider names & numeric readouts, and toast notifications.

### 3.1 Reference Type Scale (`1920×1080` Base Viewport, `canvas_items` Stretch)
* **Main Menu Primary Blade Title:** `Cinzel-Bold`, `16 px` (`14 px` on system blades), `GLASS_TEXT_GOLD` (active) / `GLASS_TEXT_MAIN` (idle).
* **Domain Switcher (`Royal Persona | Royal Stables`) & Nameplate Title:** `Cinzel-Bold`, `14–16 px`, `GLASS_TEXT_GOLD`.
* **Gold-Underline Sub-Tab & Emerald Primary CTA:** `Nunito-SemiBold`, `13 px`, sentence case.
* **Section Header (`make_section_header`):** `Nunito-SemiBold`, `12 px`, `GLASS_SEC_LABEL` (`Color(0.89, 0.77, 0.54, 0.94)`), paired with `1 px` `make_hairline_divider()`.
* **Stage Bar Pill / Card Caption / Slider Row:** `Nunito-SemiBold`, `11–12 px` (`>= 14 px` mandatory minimum in 2-Player Split-Screen HUD).

---

## 4. Canonical `RoyalAtelierThemeBuilder` Factories & Art Assets
Build all UI controls through `RoyalAtelierThemeBuilder` (`res://scripts/ui/royal_atelier_theme_builder.gd`) rather than ad-hoc per-scene styleboxes:

| Factory / Asset | Component Role | Standard Contract |
| :--- | :--- | :--- |
| `make_glass_panel_style(pad_h, pad_v, is_drawer)` | Main Menu card, left `33.5%` configurator card, right `Studio` drawer | `14 px` corner radius, `1 px` `GLASS_BORDER`, `GLASS_PANEL_BG` (or `GLASS_DRAWER_BG`), `10 px` soft shadow. |
| `build_unified_top_nav(...)` | Configurator top-left header bar | `[ ←  Back ]` glass pill (`102×38 px`, `Esc`) + `[ Royal Persona | Royal Stables ]` segmented glass switcher. |
| `apply_underline_subtab(...)` | Symmetric 3-tab sub-navigation | `3 px` `GLASS_GOLD_LINE` bottom border + `GLASS_TAB_WASH` when active; `1 px` `GLASS_DIVIDER` when idle; muted `[Soon]` styling when locked. |
| `apply_glass_pill_button(...)` | Section pills, Stage Bar buttons, popover items, secondary footer buttons | `7 px` radius, full 4-state (`normal`, `hover`, `pressed`, `focus` with `2 px` gold focus ring), optional `transparent_idle = true` inside Stage Bars. |
| `apply_emerald_cta_button(...)` | Primary positive CTA (`Save Persona`, `Equip & Save`, `Save & Leave`) | `8 px` radius, `GLASS_CTA_BG` emerald fill, `1 px` mint-gold border (`2 px` `GLASS_GOLD_LINE` on focus). |
| `style_glass_slider(sl)` | All continuous `HSlider` controls | `4 px` rounded dark-plum glass track, champagne-gold filled `grabber_area`, and clean `16×16` anti-aliased circular gold-core knob. |
| `make_flat_color_dot(...)` & `make_custom_color_dot(...)` | Single-color, dual-split gradient, and live custom `ColorPickerButton` swatches | `28–30 px` anti-aliased flat circular dots with `1 px` subtle inner contrast rim and `2 px` offset `GLASS_GOLD_LINE` outer ring when selected (`hue_ring` rainbow rim on custom picker dots). |
| `build_unsaved_confirm_modal(...)` | Unsaved-changes navigation guard | Full-rect `Color(0.03, 0.02, 0.05, 0.62)` dimmer + `GLASS_MODAL_BG` card (`Cancel`, `Discard`, `Save & Leave`). |
| `res://scenes/ui/art/logo_winged_royal_crest.png` & `icon_menu_*.png` | Coat-of-arms title crest & vector-crisp menu icons | Framed cleanly above/inside `Refined Royal Glass` cards (`STRETCH_KEEP_ASPECT_CENTERED`, zero non-uniform stretching). |
| `res://scenes/ui/art/cards/*.png` | Real `4× MSAA` 3D item & mount portraits | Framed edge-to-edge (`STRETCH_KEEP_ASPECT_COVERED` on mounts, `STRETCH_KEEP_ASPECT_CENTERED` on wardrobe/features) inside `GLASS_CARD_BG` tiles with `2 px` `GLASS_CARD_SEL_BORDER` when active. |

---

## 5. Screen-by-Screen UI Coherence Blueprint

### 5.1 Main Menu / Title Screen (`res://scenes/ui/main_menu.tscn` — `Style 1: Refined Royal Glass`)
* **Left `33.5%` Winged Crest + Frosted Glass Navigation Column (`offset_left = 26`, `anchor_right = 0.335`):**
  * Soft left-edge plum gradient vignette (`alpha 0.72 → 0.0` by `42%` width) ensuring crisp coat-of-arms contrast over sunlit worlds while leaving the right `66.5%` 3D courtyard unobstructed.
  * Sculpted **Winged Shield, Golden Crown & Crimson-Ribbon Coat-of-Arms (`logo_winged_royal_crest.png`)** above a frosted obsidian-plum glass menu card (`make_glass_panel_style(16, 16)`).
  * **5 Tactile 4-State `Refined Royal Glass` Navigation Blades** (preserving indices `0..4` for `focus_button_index(idx)`):
    0. **`Royal Persona`** — *"Princess, Hair & 107-Piece Wardrobe"* (`icon_menu_crown.png` → `character_creator.tscn`)
    1. **`Royal Stables`** — *"Terrestrial & Flying Mounts"* (`icon_menu_steed.png` → `mounts_configurator.tscn`)
    2. **`Royal Proving Grounds`** — *"Free Ride, Sky Flight & Track Feel Lab"* + `Play` glass badge (`icon_menu_wing.png` → `res://scenes/tracks/royal_proving_grounds.tscn`)
    3. **`Settings`** — *"<Quality> • <Anime Style> • Display & Controls"* (`icon_menu_sparkle.png` → opens the Stage-First Option A `RoyalSettingsPanel`: `Graphics | Gameplay & Controls | Audio [Soon]`)
    4. **`Quit Game`** — *"Exit to Desktop"* (`icon_menu_close.png`)
  * Active/focused/hovered blades display a rich crimson-glass wash (`Color(0.44, 0.13, 0.25, 0.90)`), `4 px` champagne-gold left accent bar, illuminated icon medallion, champagne-gold `Cinzel-Bold` title, and smooth `8 px` anchor-bounded rightward micro-slide.
* **Right `66.5%` Courtyard 3D Stage, Companion Mount Bays & Quiet Stage Bar:**
  * **Single-Row Top-Right Glass Stage Bar:** **`[ World: <Preset> ▾ | Graphics: <Short> ▾ | Hide ]`** opening direct 1-click `Refined Royal Glass` popovers for all canonical `RoyalStageBackdrop.WORLD_PRESETS` worlds and all 4 `GraphicsManager` presets, plus `[ Show UI ]` / `Esc` restore.
  * **Flanking Companion Mount Bay Glass Badges:** **`Ground Bay • <Equipped Ground Mount>`** and **`Sky Bay • <Equipped Sky Mount>`** anchored via `Camera3D.unproject_position` above `PreferredGroundMountAnchor` and `PreferredSkyMountAnchor`, dynamically reading the player's saved `MountsProfile` from `SaveManager` + `WardrobeDB` and opening `Royal Stables` on click.
  * **Bottom-Center Glass Nameplate Capsule & Auto-Fading Toast:** Matches `Royal Persona` and `Royal Stables` 1:1 (`<Princess Name>` in `Cinzel-Bold` + `"Active Royal Champion • <World>"` in `Nunito-SemiBold`, with a `3.4 s` auto-fading frosted-glass toast pill above it).
* **CLI & Automated Capture Contract:** Preserves `--start-creator` (`[pck_smoke] WardrobeDB ...`), `--start-mounts`, `--quit`, `apply_atmosphere_preset()`, `focus_button_index()`, and `apply_preview_profile()`.

### 5.2 V2 Unified Configurator Shell (`Style 1 — Refined Royal Glass`): `Royal Persona` (`res://scenes/ui/character_creator.tscn`)
* **Top-Left Navigation Bar (`RoyalAtelierThemeBuilder.build_unified_top_nav`):**
  * **`[ ←  Back ]`** (`Esc` / Gamepad `B` → returns to `main_menu.tscn`, opening the `Unsaved Changes` glass modal if edits are unsaved) + **`[ Royal Persona | Royal Stables ]`** (`Cinzel-Bold` domain switcher transitioning seamlessly between `character_creator.tscn` and `mounts_configurator.tscn`).
* **Left `33.5%` Frosted Dark-Plum Glass Panel (`GLASS_PANEL_BG`, `14 px` radius, `1 px` `GLASS_BORDER`):**
  * **3 Gold-Underline Sub-Tabs (`Q/E` or `LB/RB`):** **`Persona`** | **`Wardrobe`** | **`Armory  [Soon]`**.
  * **`1. Persona` Mode:** 4 horizontal section pills (**`Body & Skin`**, **`Face`**, **`Eyes`**, **`Hair & Makeup`**) with contextual sub-chips (`Jawline / Nose / Mouth`, `Eye & Lash / Jewel Iris / Eyebrows`, `Crown / Bangs / Back / Makeup & Marks`). Eliminates duplicate Skin/Freckle/Lip tabs and uses flat circular color dots (`make_flat_color_dot`) with `2 px` offset gold active selection rings and live rainbow custom-picker dots (`make_custom_color_dot`).
  * **`2. Wardrobe` Mode (14-Tile Visual Paperdoll Loadout):**
    * Top header with Quick Sets (`Cavalier`, `Valkyrie`, `Court Rose`) above a **`7×2` 14-Tile Visual Equipped Paperdoll Matrix** (`Coat, Corset, Top, Skirt, Legs, Boots, Gloves` / `Crown, Hat, Base, Glasses, Ears, Wrists, Rings`) displaying live miniature equipped thumbnails and `5×5 px` champagne-gold equipped dots.
    * Auto-expanding (`SIZE_EXPAND_FILL`) 3-column `4× MSAA` garment browser + `[ Unequip Slot ]` action + contextual socket placement row (`Crown` tilt/height, `Glasses` on-eyes/perched, bilateral `Pair / Left / Right`).
    * Compact always-visible **`Piece Colors`** footer (`Primary`, `Secondary`, `Trim` live-dot channel pills with bound `wpal_0..2` `ColorPickerButton`s, 10 flat circular dye dots with active selection ring, custom picker dot, 4 dual-split harmony dots, `Sync All`, and `Default`).
  * **`3. Armory  [Soon]` Mode:** Clean preview card (`RoyalAtelierThemeBuilder.build_armory_soon_panel`) showcasing upcoming Combat Milestone slots (`Primary Tournament Weapon`, `Off-Hand & Parry Crest`, `Pauldrons & Vambraces`, `Cuirass & Combat Tassets`).
  * **Sticky Footer:** **`[ ↶ Undo ]`** (`20`-step `PrincessProfile` snapshot stack, `Ctrl+Z`), **`[ Randomize ▾ ]`** popover (`Active View`, `Outfit Colors`, `Entire Persona`), **`[ Reset ▾ ]`** popover (`Active View`, `Unequip All Wardrobe`, `Entire Persona`), and emerald **`[ Save Persona ]`** (`Save Persona •` when dirty).
* **Right `66.5%` Open `Forward+` AgX 3D Stage & Shared `Studio ▾` Drawer:**
  * **Single-Row Quiet Top-Right Stage Bar:** `Full · Upper · Face` | `Pose: Idle` | contextual `Sculpt: ON` + `Unpin` (visible on Body/Face/Eyes) | `<Mood> ▾` (6-mood quick dropdown) | `Studio ▾` | `Hide`.
  * **Dynamic Optical Centering (`_update_h_offset`):** Shifts `Camera3D.h_offset` and the bottom-center editable `Cinzel-Bold` nameplate capsule from `66.7%` (drawer closed) to `55.5%` (right `Studio` drawer open) so the Princess never clips behind UI panels.
  * **Unified 3-Tab Right-Side `Studio` Drawer (`Lighting` · `Wind & Cloth` · `Graphics`):**
    1. **`Lighting`:** 9 Royal Worlds `2×5` grid, 6 Cinematography glass sliders (`Sun Angle`, `Sun Elevation`, `Rim Backlight`, `Shade Contrast`, `Dreamy Bloom`, `Dappled Komorebi`), and flat active-ring `Sun` & `Shade` tint dots.
    2. **`Wind & Cloth`:** Continuous 3D Wind Vector (`0..28 m/s`, `Horiz -180°..+180°`, `Vert -45°..+45°`, `Calm/Breeze/Gale/Storm`, `Jump Billow`), all 6 `ClothMaterialPhysicsConfig` presets (`Royal Couture`, `Anime Sakuga`, `Crisp Duelist`, `Gossamer Float`, `Ceremonial Drape`, `Storm Valkyrie`), 6 Fabric Classes, 16 Planar-DAT sliders, and 5-class Hair Physics tuning.
    3. **`Graphics`:** Shared `RoyalSettingsPanel` (`Low | Medium | High | Ultra | Custom` presets, AA, 3D Scale / FSR 2.2, Directional Sun Shadows, Cloth LOD, AgX Bloom, FPS Badge, plus live 3-Layer Composable Anime Shader Style, Shadow Halftone + Strength, and Outlines & Creases + Strength).

### 5.3 Royal Stables — Symmetric 3-Tab Mounts Configurator (`res://scenes/ui/mounts_configurator.tscn`)
* Shares 100% 1:1 visual tokens, top-left **`[ ←  Back ] + [ Royal Persona | Royal Stables ]`** navigation, unsaved-changes guard modal, 20-step `[ ↶ Undo ]`, quiet 1-row Stage Bar, dynamic `_update_h_offset` optical re-centering, and the 3-tab **`Studio ▾`** drawer (`Lighting | Wind & Cloth | Graphics`) with `Royal Persona`:
  1. **`1. Mount`:** 3 inner section pills:
     * **`Roster & Stats`:** `[ Terrestrial (5) | Flying (5) ]` toggle, edge-to-edge `STRETCH_KEEP_ASPECT_COVERED` `4× MSAA` portrait cards (`Core Mounts` 3-col + `Elite Sovereign Mounts` 2-col with subtle `ELITE` champagne badge), and 4 sleek champagne-gold attribute bars (`Speed`, `Drift / Sky-Drift`, `Vitality / HP`, `Armor Capacity`).
     * **`Coat & Wings`:** Auto-frames `"wingspan"` (Flying) or `"full"` (Terrestrial); 4 anti-aliased Coat Pattern cards + `Pattern Intensity` slider; consolidated 3-channel live-dot Coat selector (`Primary`, `Belly & Markings`, `Pattern`) + flat active-ring swatches; and 3-channel Wing swatches (`Coverts`, `Pinions`, `Tips`) on winged mounts.
     * **`Mane & Eyes`:** Auto-frames `"head"`; dual-split flat circular Mane/Crest dots, 6 Anime Jewel Iris style pills + dual-split Iris dots, and Hooves/Claws & Horn/Beak accent dots.
  2. **`2. Accessories`:** Auto-frames the dedicated **`"saddle"`** `3/4` Saddle & Rider camera preset (`focus_y` centered on saddle/rider torso); displays 4 accessory slot pills (`Royal Saddle`, `Shabrack Pad`, `Bridle & Reins`, `Caparison Trim`), **`[ Match Princess Outfit Colors ]`** (syncing tack palette directly to the saved Princess's active outfit and seating her in the saddle), `[ Hide / Show Tack ]`, 3-channel Saddle & Tack dye dots (`Leather`, `Saddle Pad`, `Metal Trim`), and 8 `Court Tack Presets`.
  3. **`3. Armory  [Soon]`:** Symmetric Mount Combat Barding preview card (`Chanfron`, `Crinet`, `Peytral`, `Flanchards & Wing Guards`).
* **Top-Right Stage Bar:** `Full · Saddle · Head · Wings` | `Gait: <Idle/Trot/Gallop/Rear | Idle/Hover/Soar/Dive> ▾` | `Rider: ON/OFF` | `<Mood> ▾` | `Studio ▾` | `Hide`. Continuous 3D Wind in `Studio -> Wind & Cloth` drives both the Mount's dynamic spring chains and the seated Rider's hair & Planar-DAT cloth presets simultaneously.

### 5.4 3D Royal Hub Overlays & Two-Division Championship Cup Board (`Milestones 8, 10`)
* **Persistent Top-Right Currency & Stage Ribbon:** `Refined Royal Glass` capsule (`GLASS_PANEL_BG`, `1 px` `GLASS_BORDER`) displaying **Royal Ribbons**, **Star Oats**, and **Rescued Princes** with crisp heraldic icons.
* **Championship Cup Selection:** Uses the `Refined Royal Glass` card & gold-underline tab system to separate **Ground Royal Cup** (`Bronze-Gold` crest) and **Sky-Wing Regatta Cup** (`Celestial Azure-Gold` crest). Prior to earning the **Royal Wing License**, the Sky-Wing tab displays a gilded lock seal (*"Requires an Unlocked Flying Mount — Win Ironcrest Citadel or Visit the High Eyrie"*). Each Track Card shows its 3-Act mini-map ribbon and Target Prince Boon medallion.

### 5.5 In-Race Combat & Flight HUD (`Milestones 4–10`, 1P & 2P Split-Screen)
Bridges `docs/reference_art/05_tracks_and_ui/04_in_race_hud_mockup.jpg` with `Refined Royal Glass` HUD capsules and heraldic medallions while keeping `> 85%` of the center racing sightline unobstructed:
* **Top-Left Rider & Dual-HP Cluster:** Circular gilded portrait frame (`swatch_jewel_gold_bezel.png` around live/baked Princess portrait) anchoring two frosted-glass gauge capsules: **Princess HP** (Heart crest, `#F2547D`) and **Mount HP** (Horseshoe crest in Ground Races / Feathered Wing crest in Sky Races, `#F5B83D`), plus the **Drift / Star-Power** charge bar underneath.
* **Top-Right Placement & 3-Act Course Ribbon:** Large `Cinzel-Bold` gilded ordinal (`1st / 8`) above a compact horizontal **3-Act Progress Glass Ribbon** (`ACT 1 ── ACT 2 ── ACT 3 👑`) showing live Princess & Target Prince coach/sky-barge pins.
* **Bottom-Right Action Medallions & Speed/Altitude Readout:** Twin `swatch_jewel_gold_bezel.png` circular medallions for **Princess Weapon `[X]`** and **Mount Attack / Signature `[B]`** with radial cooldown sweeps (plus subtle airspeed / Skim-Rush indicator in Sky Races).
* **Bottom-Left Assist Pill & Act 3 Climax Banner:** Compact emerald-glass status pill for active kid-friendly assists (`AUTO-GALLOP`, `WIND-ROAD`), and a top-center gilded stinger (`PRINCE SNATCH WINDOW!`) at `80%` course progress.
* **2-Player Split-Screen Adaptation:** Scales HUD clusters by `0.82×`, pins outer corners to safe margins, and enforces `>= 14 px` `Nunito-SemiBold` / `Cinzel-Bold` text.

### 5.6 Modals, Settings & Victory Podium (`All Milestones`)
* Confirmation modals (`Unsaved Changes`), Pause, Graphics/Audio/Accessibility Settings, and Post-Race Reward Breakdowns use a centered `GLASS_MODAL_BG` (`Color(0.08, 0.05, 0.11, 0.96)`) card with `1 px` `GLASS_GOLD_LINE` border (`14 px` corner radius, `16 px` shadow) over a darkened (`Color(0.03, 0.02, 0.05, 0.62)`) 3D backdrop—never breaking out to plain OS/Godot default dialogs.
* **Stage Wind & Cloth Physics (`Studio ▾` → `Wind & Cloth`):** Both `Royal Persona` and `Royal Stables` place the 3-slider 3D Wind Vector (`Wind: 0.0–28.0 m/s`, `Horiz: -180°..+180°`, `Vert: -45°..+45°`), 1-click wind presets (`Calm`, `Breeze`, `Gale`, `Storm`), and the 6 `ClothMaterialPhysicsConfig` presets inside Tab 1 of the right-side `Studio` drawer (`offset_top = 62.0`), keeping the top-right Stage Bar to a single unobtrusive `38 px` row.
