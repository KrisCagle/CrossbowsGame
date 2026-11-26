# Build Plan: Siege Roguelite (working title)

A turn-based **artillery-and-fortress** roguelite for mobile. You build a fort, set up troops, then take turns firing siege engines to knock down the other side's walls and soldiers. You can play solo against the AI or against other people.

> **IP note:** The game uses the *genre and mechanics* of tabletop siege games (build a wall, launch projectiles, topple the troops). Its name, factions, characters, art, audio, and rules text are all original. Nothing (name, logo, figures, box art, or rulebook wording) is copied from an existing commercial board game. "Siege Roguelite" is a placeholder name.

---

## 1. Key technical decision: use Godot 4 from the start

The goal is "mobile now, full Godot version later." The best way there is to **build the mobile version in Godot 4 now**:

- Godot 4.x exports to iOS and Android natively, and later to PC/Steam, consoles (through partners), and web.
- If we build mobile in something else (React Native, Unity, a web build) and port later, we rewrite the physics, AI, and UI. That's the most expensive part of the project.
- The "full version" then means adding content, features, and platforms to the same codebase instead of starting over.

**Language:** GDScript for game code. Move hot paths (AI shot search) to C# or GDExtension only if profiling shows a need.

**Architecture rule:** keep the **game rules and simulation** apart from the **presentation**. Rules, run state, the economy, and the AI live in plain scripts/resources and take no input from scenes. That lets us run headless simulations for AI, balance testing, and replay verification.

---

## 2. Game design (v1 scope)

### 2.1 Core battle loop
1. **Fortify phase.** Each side places wall blocks (wood, stone, iron) and troops on its half of the field, within a budget.
2. **Siege phase.** Players take turns. Each turn the player picks one engine (catapult, crossbow/ballista, trebuchet, and so on), aims by dragging back like a slingshot, and fires.
3. Projectiles use 2D rigid-body physics. Blocks topple and troops fall. A troop that falls or is knocked over is out.
4. **Win condition:** remove all enemy troops, or knock out the enemy **commander**, which ends the battle faster.
5. Optional: between shots, spend a small "action" (repair one block, move one troop, play a tactic card).

**Camera/view:** 2D side-view is recommended for mobile. It's readable, cheap to render, and gives reliable physics. A 3D tabletop look can be a "full version" upgrade.

### 2.2 Roguelite run structure
- **Run map:** a branching node map over 3 acts (Slay-the-Spire style graph), about 12–15 nodes per act.
- **Node types:** Battle, Elite Battle, Event (narrative choice), Armory (shop), Forge (upgrade or remove a card), Rest (repair the fort or heal troops), Boss Castle.
- **Your "deck" is your army:**
  - *Engines* (catapult, crossbow, trebuchet, bombard, …) with upgrade tiers
  - *Ammo cards* (stone, fire pot, chain shot, split shot, ice, …), drawn each turn
  - *Fort pieces* (block types and special structures: mantlet, tower, moat)
  - *Troops* (commander, archer, engineer, shieldbearer) with passive abilities
  - *Relics:* run-long passive modifiers ("first shot each battle splits in 3")
- **Persistence within a run:** the fort carries damage between battles unless you repair it. That makes the Rest/Forge choices matter.
- **Meta progression:** between runs you unlock new factions, engines, and relics, and they join the reward pool. Avoid big flat stat boosts so skill and runs stay central.
- **Factions (original):** 3 at launch, each with a starting kit and identity. For example, *stoneworkers* (sturdy walls), *tinkerers* (exotic ammo), and *raiders* (mobile troops, weak walls).

### 2.3 Modes
| Mode | v1 (mobile launch) | Later |
|---|---|---|
| Solo roguelite run vs AI | ✅ | more acts, ascension levels |
| Local pass-and-play (1 device) | ✅ | |
| Async "Ghost Siege" PvP: your saved fort and loadout get attacked by other players, and you attack theirs | ✅ (stretch) | leaderboards, seasons |
| Live 1v1 duel with drafted loadouts | ❌ | ✅ |
| Co-op run (2 players vs AI) | ❌ | ✅ full version |

Turn-based play fits **async** multiplayer well, and async is far cheaper and more robust on mobile than real-time netcode.

---

## 3. Technical design

### 3.1 Physics and determinism (the hard problem)
Godot's physics is **not deterministic across devices**. A shot simulated on two phones can end differently. Strategy:

- **Single-player:** no issue.
- **Pass-and-play:** no issue (one device).
- **Async and live multiplayer: shooter-authoritative results.** The shooting client simulates the shot, records the trajectory and the **final settled state** (each body's transform and alive/dead), and sends that. Opponents play back the recorded result instead of re-simulating it.
- **Anti-cheat (later):** run a headless Godot server that re-simulates submitted shots and rejects results outside a tolerance. Not needed for friends-only play at launch.
- Settling rule: a shot ends when all bodies are asleep, or after a hard cap (for example 6 s), so turns stay bounded.

### 3.2 AI opponent
- **Shot selection:** sample candidate (engine, ammo, angle, power) tuples. Score them with a fast **ballistic estimate** (analytic arc against target bounding boxes), then refine the top N by simulating in an off-screen physics space.
- **Difficulty:** add aim noise, limit the number of candidates, and use target-priority heuristics (commander > exposed troops > load-bearing blocks).
- **Fort building:** fort layouts are templates per act/boss, plus procedural variation within a budget. The AI doesn't need to "design" forts in v1.
- Seeded RNG per run so runs are reproducible for debugging and daily-seed challenges.

### 3.3 Backend (multiplayer phase only)
- **Recommended: [Nakama](https://heroiclabs.com/nakama/)** (open source, has an official Godot client). It gives accounts, matchmaking, async/turn-based match storage, leaderboards, and server-side Lua/Go/TS logic. Self-host it, or use Heroic Cloud.
- Alternative: Firebase (Auth + Firestore + Cloud Functions), which has no first-party Godot SDK.
- Single-player and pass-and-play need **no backend**. Save files are local, with optional cloud save later.

### 3.4 Project layout
```
/godot/                    Godot 4 project root
  project.godot
  /core/                   pure logic, no nodes required
    rules/                 turn order, win conditions, budgets
    run/                   run map generation, node resolution, rewards
    data/                  Resource definitions (EngineDef, AmmoDef, TroopDef, RelicDef, BlockDef)
    ai/                    shot search, difficulty profiles
    rng.gd                 seeded RNG wrapper
  /content/                .tres data files: engines, ammo, troops, relics, factions, fort templates
  /scenes/
    battle/                battlefield, fort pieces, projectiles, aiming UI
    run_map/
    menus/
  /net/                    Nakama client wrapper, shot-result serialization
  /tests/                  GUT unit tests + headless sim tests
/docs/                     design docs, this plan
/tools/                    balance-sim scripts, export helpers
```

Content is **data-driven** (Godot `Resource` files), so adding an engine, relic, or troop needs no code change in most cases.

### 3.5 Tooling
- Godot 4.x (pin the exact minor version in the README)
- Testing: **GUT** (Godot Unit Test) and headless runs via `godot --headless`
- CI: GitHub Actions running headless tests and exporting Android/iOS builds (iOS signing needs a macOS runner and an Apple Developer account)
- Distribution: TestFlight (iOS) and Google Play Internal Testing (Android)

---

## 4. Milestones

| # | Milestone | Outcome | Rough size |
|---|---|---|---|
| **M0** | Setup | Godot project, folder layout, CI with headless tests, Android debug export on a phone | ~1 week |
| **M1** | **Core shot prototype** | One catapult, drag-to-aim, blocks and troops that topple, turn handoff in pass-and-play. *Is flinging stuff fun on a phone?* | 1–2 weeks |
| **M2** | Battle vertical slice | Fortify phase, 3 engines, 5 ammo types, 4 troop types, win conditions, basic AI (easy/normal), placeholder art | 2–3 weeks |
| **M3** | Roguelite loop | Run map (1 act), rewards/draft, shop, rest/forge, relics (~15), fort damage carry-over, save/resume mid-run | 3–4 weeks |
| **M4** | Content and balance | 3 acts and bosses, 3 factions, ~40 relics, ~20 ammo, meta unlocks, headless balance sims | 4–6 weeks |
| **M5** | Mobile polish | Final art and audio pass, haptics, tutorial, accessibility (colorblind, one-handed aim), performance on low-end Android | 3–4 weeks |
| **M6** | Async multiplayer | Nakama integration, accounts, Ghost Siege (attack saved forts), shot-result playback, leaderboards | 4–6 weeks |
| **M7** | Soft launch | TestFlight / Play internal → limited regions, analytics, crash reporting | 2–3 weeks |
| **M8+** | Full version | PC/Steam export, live duels, co-op runs, optional 3D tabletop presentation, controller and mouse input, more content | ongoing |

Gate after **M1**: if aiming and toppling don't feel good on a phone, stop and fix that before building anything else.

---

## 5. Risks

| Risk | Mitigation |
|---|---|
| Physics feels floaty or unpredictable on small screens | Early M1 playtests. Tune mass, damping, and sleep thresholds. Show a trajectory preview for the first arc segment. |
| Physics nondeterminism breaks multiplayer | Shooter-authoritative results plus playback (§3.1) |
| Battles run too long on mobile | Cap troops and fort size, add a commander-kill shortcut, time out settling |
| AI too strong or too dumb | Aim-noise difficulty knobs, headless sim tuning |
| Performance with many rigid bodies on low-end Android | Block budget, sleep aggressively, merge static pieces, profile from M2 |
| IP confusion with existing board games | Original name, factions, art, and rules text throughout (see top note) |

---

## 6. Decisions (2026-11-26)
1. **Theme:** medieval fantasy. Final title still to come.
2. **Art direction:** a mix of styles. Explore in M2–M5, starting with placeholder shapes, then pick a look per layer (for example, painted backgrounds with crisp 2D pieces).
3. **Monetization:** free at launch. Paid features come later, so keep a store and entitlement layer in mind but don't build it in v1.
4. **Multiplayer:** live 1v1 head-to-head is the goal. Start with single-player and pass-and-play. Async Ghost Siege becomes optional, and the live-duel milestone moves into M6.
5. **Platform:** Android first. iOS later.
6. **Team:** owner plus Claude. Favor simple art pipelines, data-driven content, and automated builds.

### Testing from a phone
The owner often works from a phone, so every push to the dev branch should produce an **installable Android debug APK** through GitHub Actions. It's attached to a GitHub Release so the owner can download and sideload it straight from the phone. The free **Godot Editor app for Android** (Google Play) can also open the project for light edits.

---

## 7. Tabletop model (v0.2): replaces the 2D side view in §2.1

The owner wants the game to feel like the physical tabletop siege games: pieces on a table that you move and that really fall over. It should add **dice** and roguelite layers on top.

### 7.1 Research notes (genre reference, mechanics only)
Tabletop dexterity siege games of this genre (the 1983 original and its later re-editions) share these mechanics:
- Each side builds a **brick wall** in front of its fort and sets up **warriors plus a leader**, often with a **tower**.
- **Crossbow-style** launchers send ammo **low and fast** across the table to smash walls. **Catapult-style** launchers **lob** ammo over walls.
- Figures that are **knocked over are out**. In the original you could also lose if your **tower fell**.
- A modern re-edition gives each turn **two actions, Move or Fire**. You fire from beside one of your figures, **no further forward** than it, and you win by knocking down every enemy warrior and the leader.
- None of the editions we found use dice. **Action dice are our own addition.**

Our game borrows only these generic mechanics. Names, factions, figures, art, card text, and rules wording are all original.

### 7.2 How v0.2 plays
- **3D tabletop** (Godot 4.4, Jolt physics): a wooden table with a felt mat for each side. Toy-like figures, bricks, a tower, and stone discs, all physics bodies.
- **Turn:** roll your **action dice** (3 by default). Spend **2** of them, with **1 reroll** of unused dice. Die faces: `CATAPULT ×2, CROSSBOW ×2, MARCH, MEND`.
  - **Catapult / Crossbow:** tap one of your standing figures. The launcher is placed beside it and slightly behind (never further forward). Drag back and release to fire. The catapult lobs at a fixed 50°. The crossbow fires low and fast, so your own wall blocks it unless you've marched forward first.
  - **March:** move one figure up to 3.5 units, within your half, to a clear spot.
  - **Mend:** rebuild up to 2 displaced bricks of your wall.
- **Down:** a figure is out once it tips past 60° or leaves the table. If your **general is down**, you roll one fewer die (minimum 2).
- **Lose** when your **tower topples** or **all your figures are down**.
- **Run:** 3 battles (Bandit Stockade → Goblin Redoubt → boss *The Iron Bastion*). Enemies get more warriors, more wall layers, more dice, and better aim each battle. After each win, pick **1 of 3 spoils**: War Drum (+1 die), Lucky Charm (+1 reroll), Heavy Stones, Steel Bolts, Forced March, Master Masons (+1 wall layer), Reinforcements (+1 warrior), Loaded Die / Drill Sergeant (change die faces), and Field Marshal (rare: spend 3 dice). Losing ends the run.
- **Skirmish:** a single 2-player pass-and-play battle.

### 7.3 Next ideas
- Physical 3D dice rolled onto the table.
- Fort building before battle: place your own bricks and figures, like setting up the board.
- Capturing enemy ammo by hitting it, from the original. Flags and banners.
- Meta-unlocks between runs, more factions, event nodes on a run map, and relics with dice synergies.

## 8. v0.3: fort building and chain reactions

The owner asked for more castle pieces, a placement phase, and board-game-style chain reactions.

**Research (genre reference, mechanics only):**
- Editions of the original game include shields that slot into the wall and a gate arch with a destructible drawbridge.
- An older expansion had a battle shield that pops open when struck.
- Expansions add turrets, towers, balconies, stairs and a prison gate.
- Flags, plus a treasure under the tower.
- In both the original and the re-editions, players build their castles before the fight.

**What v0.3 adds:**
- **Setup phase.** Each side starts from a default fort and must place every piece left in its tray before tapping Ready.
  - Tap a piece to pick it up, then tap a spot to put it down (on the table or on top of another piece).
  - Rotate, and send pieces back to the tray.
  - In Skirmish, the two players build one after the other. The CPU builds automatically.
- **New pieces:** Turret (figures stand on top), Plank, Gate (arch plus drawbridge), Shield, Banner, Powder keg, Treasure chest.
- **Chain reactions:**
  - An enemy stone hitting a **Shield** lowers that side's **drawbridges**, opening the gate.
  - A **Powder keg** explodes when struck or knocked over. Its blast pushes everything within about 2.6 units and sets off other kegs.
  - A toppled **Banner** gives the other side **+1 die** on its next turn.
  - An enemy stone touching your **Treasure** wins them the battle. This is a homage to an optional rule in the original game.
- **Crossbow clarity:**
  - Figures fire from the height they stand at, so a warrior on a turret or a plank-topped wall shoots over the wall.
  - The aim preview turns **red** with a warning when your own pieces block the shot.
  - March can climb onto pieces.
- **Run rewards** now include building supplies: Master Masons (+6 bricks), Siege Engineer (+1 turret and +1 plank), Alchemist (+1 keg), and Bannermen (+2 banners and +1 shield).
