# Workstream W3 — Real-World Anatomical & Locomotion Biomechanics Reference Dossier (`Hard Gate A`)

This technical dossier compiles the real-world mammalian, unguligrade, cervine, felid, and avian anatomical and kinematic ground truth governing the modular **`Alt FM2` (Layered Royal Atelier Locks & Shingled Tufts + Silk Sheen & Colored Outlines)** fur, mane, fetlock, and tail rigs across all 5 Ground Division mounts (**`mount_pony`**, **`mount_horse`**, **`mount_unicorn`**, **`mount_kirin`**, **`mount_lion`**) plus **`mount_alicorn`**.

---

## 1. Equine Forelock, Neck Crest, Chest Ruff, Feathered Fetlocks & Tail (`mount_pony`)

### 1.1 External Hair & Feathering Anatomy (Native Cob / Draft Pony Phenotype)
* **Forelock (Poll Tuft):** Roots strictly along the frontal-parietal **poll crest** between the auricular (ear) bases (`X = 0` midline) and parts bilaterally around the nasal bridge so locks frame—never occlude—the supraorbital ridge and eyes, routing underneath/over the bridle browband without intersecting leather cheekpieces.
* **Cervical Mane Crest:** Roots along a narrow dorsal ligamentous strip (`ligamentum nuchae`) from poll to anterior withers (`C1–T2`), terminating **`>= 20 mm` anterior to the saddle pommel & wither gullet (`G24`)** so layered scalloped locks drape down the left/right lateral neck plane without entering the saddle tree.
* **Pectoral / Brisket Winter Ruff (`Mount_FurCollar`):** In thick-coated northern cob/ highland pony phenotypes, denser winter guard hairs form a **high upper-pectoral ruff above the manubrium**, terminating **strictly above the horizontal heart-girth breastplate strap (`>= +15 mm` vertical gap)** and medial/superior to the glenohumeral (shoulder-humerus) joint (`0` overlap with the 60-frame foreleg protraction/retraction envelope, `G24`).
* **Pastern / Fetlock Feathering (Cob Feathering):** Long guard hair grows strictly along the **caudal (posterior) aspect of the distal cannon and fetlock (metacarpophalangeal / metatarsophalangeal) joint**, sweeping **backward and downward** in layered teardrop tufts behind the pastern and coronet—never forming a rigid 360° solid bell-cone around the anterior cannon or penetrating `Y = 0` ground plane.
* **Tail Dock & Plume:** Only the proximal `~30%` contains caudal vertebrae (`coccygeal dock`); the distal `70%` hangs as an S-curved multi-lock aerodynamic rudder plume.

### 1.2 Real-World Quadruped Gait & Elastic Fetlock Biomechanics (Muybridge, 1887; Hildebrand, 1965; Biewener, 1998)
* **Forward-Gait Ground-Lock Invariant (`G19`):** Relative to the mount's root hip/pelvis, every grounded hoof sweeps **backward during stance (`d(foot_forward)/dt < 0`)** and lifts/reaches **forward during aerial swing (`d(foot_forward)/dt > 0`)**.
* **Idle (`Y = 0` Passive Stay Apparatus):** Horses lock the stifle/hock via the passive stay apparatus (`<= 1.5 mm` foot drift, `0.000 mm` whole-body `Pelvis` elevator bobbing `G25`); ribcage breathing gently expands only the chest/barrel (`MountAliveModifier3D`).
* **Trot (Symmetrical 2-Beat Diagonal Gait):** Synchronous diagonal support pairs (`LF + RH` stance $\rightarrow$ **airborne suspension** $\rightarrow$ `RF + LH` stance $\rightarrow$ **airborne suspension**). During mid-stance peak vertical load, the **fetlock joint hyperextends/drops downward**, stretching the suspensory ligament and superficial/deep digital flexor tendons; at breakover/liftoff, elastic recoil snaps the pastern upward while caudal fetlock feathering trails backward by `~12–18°` phase lag.
* ** Transverse Gallop (Asymmetrical 4-Beat High-Speed Gait, `15–20 m/s`):** `RH -> LH -> RF -> LF (lead)` followed by **gathered airborne suspension**. Headwind (`←` opposing `→` forward travel) drives traveling **root-to-tip phase-lagged Karman S-waves** (`phi(s) = k*s - omega*t`) along `ForelockDyn`, `ManeDyn_01..05`, and `TailDyn_01..04`, keeping neck locks streaming parallel to the cervical crest strictly outside the saddle pommel (`G24`).

---

## 2. Winged Equine Scapular Wing-Boss, Avian Wingbeat & Mane Routing (`mount_alicorn`)

### 2.1 High-Dorsal Scapular Wing-Boss & Horn Forelock Anatomy (`G23` & `G24`)
* **High Scapular Wing-Boss Root (`WingShoulder_L/R`):** To prevent wing downstrokes from striking the forelegs or occluding the rider's leg, saddle flap, heart-girth strap, and stirrup leather, the welded exterior scapular wing-boss anchors **high on the dorsolateral thoracic withers (`T3–T6`, above the saddle skirt and posterior to the cervical mane termination)**. When folded at rest (`Idle`), the feathered wing arches **above and behind the saddle flap/girth/stirrup**, leaving tack and rider legs 100% unobstructed.
* **Spiral Horn Turbulator & Twin-Ribbon Forelock:** The frontal alicorn spar parts the forelock into bilateral left/right silk ribbons around the horn base, channeling headwind slipstream laterally away from the supraorbital eyes.
* **Wing-Safe Cervical Mane Channel (`G23`):** All 7–9 layered aurora neck locks root along `C1–C7` and taper/terminate **anterior to the scapular wing-boss and saddle pommel**, streaming through the central dorsal cervical channel during flight so `0` triangles ever intersect the swept wing humerus/forearm/carpus arc (`G23`).

### 2.2 Avian Wingbeat Kinematics & Primary Feather Aeroelasticity (Tobalske, 2007; Dial, 1992; Pennycuick, 2008)
* **Power Downstroke (`Hover` / `Soar F1–F3`):** Wings sweep **downward and slightly forward**; aerodynamic load bends distal **primary feather rachises upward and twists tips (`2-D (u_span, v_chord)` passive torsional flex)** to generate both lift and propulsive thrust.
* **Flexed-Wrist Feathered Recovery Upstroke (`Soar F4–F6` — Zero Rigid Plank Wings!):** Real birds never lift stiff extended plank wings upward (which would generate massive negative lift). During recovery upstroke, the **elbow and wrist (`WingElbow`, `WingWrist`) flex inward toward the body** to reduce wingspan moment arm while **primary feathers supinate and slot apart** like venetian blinds, slicing upward with near-zero parasitic drag before extending at the top of stroke.
* **High-Speed Dive:** Wings fold into a **sleek swept-back dorsal delta tuck** hugging the upper barrel clear of the saddle/rider while neck locks compress smoothly against the cervical crest.

---

## 3. Male Barbary / African Lion 3-Tier Mane, TMJ Jaw Pocket & Felid Rotary Gallop (`mount_lion`)

### 3.1 Three-Zone Barbary Lion Mane Distribution & `G24` / `G26` Clearances (West & Packer, 2002; Mazák, 1970)
* **Tier 1 — Frontal / Parietal Sunburst Crown:** Short-to-medium shingled locks radiating from the sagittal/frontal crown **parting cleanly around the rounded pinnae (ears) and supraorbital brow** so facial expressions and ear swivels remain 100% readable.
* **Tier 2 — 360° Parietal-Cheek-to-Shoulder Mantle & Submandibular `G26` Jaw Pocket:** Radiates behind the zygomatic/masseter ridge and wraps 360° around the cervical neck onto the anterior deltoid/withers, terminating **`>= +20 mm` anterior to the royal saddle pommel & shabrack (`G24`)**. Crucially, real male lions possess short fur in the **recessed submandibular / interramal throat pocket** directly behind the chin and temporomandibular joint (`TMJ`), allowing the lower mandible (`Jaw` bone, `G26`) to drop open to a **full `65–70°` roar/gape** without cheek or throat locks ever clipping into the oral cavity or canine fangs.
* **Tier 3 — Sternal Brisket Apron (`G24` Foreleg-Safe):** Cascades along the narrow **ventral sternal carina (manubrium midline)** between—never across—the glenohumeral shoulder joints. Because felids lack a rigid clavicle (floating muscular synsarcosis scapula), forelimbs protract/retract across a wide lateral arc; Tier 3 tapers into a central V-shield **strictly medial and anterior to the 60-frame swept foreleg volume and anterior to the heart-girth strap (`G24`)**.
* **Caudal Tail Tuft:** Muscular S-curved felid balance tail terminating in a **3-lock sculpted dark mahogany/amber flame tuft** (`TailDyn` tip chain).

### 3.2 Felid Locomotion Kinematics (Hildebrand, 1959; Hudson et al., 2012)
* **Idle & Roar (`Y = 0`):** All 4 digitigrade paws planted (`<= 1.5 mm` drift, `0` pelvis elevator bounce `G25`); `65°` TMJ mandible roar opens cleanly into the submandibular throat clearance pocket (`0%` fur-in-mouth clipping `G26`).
* **Trot / Prowl (2-Beat Diagonal Felid Gait):** Diagonal paw pairs (`LF + RH` $\rightarrow$ suspension/transfer $\rightarrow$ `RF + LH`) with alternating dorsal scapular glide visible beneath the Tier 2 shoulder cape.
* **Rotary Gallop (High-Speed Felid Sprint):** Unlike the equine transverse gallop, felids use a **rotary gallop** (`LH -> RH -> RF -> LF` circular footfall order) with **two suspension phases**—a **gathered suspension** (flexible lumbar spine strongly arched, hind paws overreaching beneath the belly) and an **extended suspension** (vertebral column fully stretched forward). Headwind (`←`) sweeps Tier 2 dorsal locks back to the pommel clearance line and compresses Tier 3 brisket locks flat against the sternum clear of the reaching forelegs (`G24`).

---

## 4. Thoroughbred Warhorse Forelock, Flowing Cavalier Crest Mane & High-Carriage Tail (`mount_horse`)

### 4.1 Sleek Tournament Courser Hair Distribution (Zero Chest Collar)
* **Phenotype Contrast vs. `mount_pony`:** Unlike cold-blood cob/highland ponies (`mount_pony`), warm-blood tournament warhorses (`mount_horse` — `Royal Courser`) possess a **clean, smooth, un-feathered lower cannon/pastern** (`0` ankle fetlock tufts, allowing crisp white stockings and coronets to read clearly) and a **sleek, un-ruffed muscular pectoral chest** (`0` `Mount_FurCollar`, showcasing the golden tournament breastplate over the chestnut-bay chest).
* **Swept Poll Forelock:** Roots between the auricular pinnae along the sagittal poll ridge (`X = 0`) and drapes forward/laterally above the golden V-diadem (`G15: >= 50 mm` supraorbital eye clearance; `0` leather browband/cheekpiece intersection).
* **2-Tier Flowing Cavalier Neck Crest Mane:** Roots along the high-arched thoroughbred `ligamentum nuchae` (`C1–T2`), draping symmetrically down both left and right lateral neck planes in long S-curved obsidian-to-espresso locks (`#1F120D -> #422417`) so the silhouette reads rich from every 360° race camera angle while terminating **`>= +25 mm` forward of the golden saddle pommel (`G24`)** and staying strictly above the golden shoulder breastplate strap.
* **High-Carriage Plume Tail:** Thoroughbreds elevate the proximal coccygeal dock (`Tail_01..02`) during collected trot and gallop (`-38 mm` croup dock embed `G13`, `+95 mm` buttock clearance), allowing 6–7 layered silk locks to cascade cleanly above `Y = 0` (`Z >= 0.28 m`).

---

## 5. Horn-Parted Arcane Courser Silk Mane, Fetlocks & Celestial Tail (`mount_unicorn`)

### 5.1 Frontal Horn-Socket Parting & Swan-Neck Arcadia Silk Routing (`G26` & `G15`)
* **Frontal Spiral Horn Socket (`G26`):** Because the spiraled golden alicorn/unicorn spar emerges directly from the midline frontal bone (`X = 0`) above the V-diadem, forelock locks **must never pierce the horn base**. Instead, the poll tuft parts symmetrically (`±X`) behind the horn boss (`>= +18 mm` radial horn-ring clearance), sweeping around both sides of the horn to frame the temples above the amethyst eyes (`G15: >= 50 mm` eye clearance).
* **2-Tier Arcadia Silk Neck Mane:** Long, fine, low-friction orchid-to-sakura-rose locks (`#C28AEF -> #FAD1F0`) drape along both flanks of the slender arched ivory neck (`0` chest collar so the pearlescent neck and golden breastplate remain unobstructed), terminating **`>= +25 mm` anterior to the sapphire-navy saddle pommel (`G24`)**.
* **Dainty Caudal Fetlock Feathering & Cascade Tail:** Light, backward-swept pastern silk tufts (`4×`, `Y > 0`) echo medieval tapestry unicorn iconography without obscuring the lavender gradient stockings or silver hooves, paired with an extra-full S-curved celestial tail plume (`+100 mm` buttock clearance).

---

## 6. Mythic Cervine-Equine Dragon-Stag (`Qilin / Kirin`) Cloud-Flame Fur Architecture (`mount_kirin`)

### 6.1 Antler-Pedicle Parting, Upturned Cloud-Flame Locks & Upper-Pectoral Golden Ruff
* **Twin Branched Antler Pedicle Clearance:** Unlike single-horn unicorns, `mount_kirin` carries bilateral branched cervine golden antlers rooted on frontal pedicles medial to the ears. The seafoam-to-mint cloud-scroll forelock (`#389E94 -> #C2FAE6`) channels strictly through the **central inter-pedicle sagittal corridor (`|X| < pedicle_inner_x - 18 mm`)** while swept post-mandibular cheek tufts flare below the bridle cheekpieces (`G15` safe).
* **Upturned East-Asian Cloud-Scroll Neck Crest Mane:** Classical Qilin/Kirin iconography combines ungulate neck musculature with buoyant, upward-curling flame/cloud locks (`tip_curl` upturned rather than purely gravity-drooped), terminating **`>= +25 mm` anterior to the crimson-gold saddle pommel (`G24`)**.
* **2-Tier Shingled Golden-Ivory Upper-Pectoral Ruff (`Mount_FurCollar`):** Replaces legacy low-poly collar geometry placed below the breastplate. Seated strictly **above** the golden breastplate strap in the upper manubrium/throat V-pocket (`G24 / G28c: 0` breastplate overlap, `0` 60-frame foreleg protraction intersection), transitioning smoothly from warm ivory-cream roots (`#F0F5E0`) to celestial gold-mint tips.
* **Cloven-Hoof Fetlock Flame Tufts & Brush Tail:** `4×` compact backward-and-upward curled golden-mint flame tufts behind the pastern joints (`Y > 0`) plus a multi-lock S-curved cloud-flame brush tail (`-54 mm` deep croup seat `G13`, `+95 mm` buttock clearance).

---

## 7. Primary Scientific & Visual Locomotion Citations
1. **Muybridge, E. (1887).** *Animal Locomotion: Electro-Photographic Investigations of Consecutive Phases of Animal Movements* — Plates 577–640 (Equine Walk, 2-Beat Diagonal Trot, Canter, Transverse Gallop), Plates 681–696 (Cervid / Deer Bounding & Gallop), & Plates 721–730 (Male Lion Walk, Trot, Rotary Gallop).
2. **Hildebrand, M. (1959, 1965, 1977).** *"Motions of the Running Cheetah and Horse"* (*Journal of Mammalogy*, 40(4), 481–495), *"Symmetrical Gaits of Horses"* (*Science*, 150(3697), 701–708), & *"Analysis of Asymmetrical Gaits"* (*Journal of Mammalogy*, 58(2), 131–156) — Equine, cervid, and felid stance backward sweep vs aerial-swing forward recovery footfall phase diagrams.
3. **Biewener, A. A. (1998).** *"Muscle-tendon stresses and elastic energy storage during locomotion in the horse"* (*Comparative Biochemistry and Physiology Part B*, 120(1), 73–87) — Metacarpophalangeal fetlock drop and suspensory/flexor elastic recoil.
4. **Tobalske, B. W. (2007) & Dial, K. P. (1992).** *"Biomechanics of Bird Flight"* (*Journal of Experimental Biology*, 210, 3135–3146) — Power downstroke primary rachis upward flex vs flexed-wrist supinated recovery upstroke feather slotting.
5. **West, P. M. & Packer, C. (2002); Hudson, P. E. et al. (2012).** *"Sexual Selection, Temperature, and the Lion's Mane"* (*Science*, 297, 1339–1343) & *"Functional anatomy of the cheetah/felid forelimb and rotary gallop"* (*Journal of Anatomy*, 221) — Crown, cheek/shoulder, and sternal brisket mane regionalization + clavicular absence & floating scapular stride envelope.
