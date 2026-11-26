# Siege Prototype

A medieval-fantasy siege roguelite for mobile, built in **Godot 4.4.1**. See [`docs/BUILD_PLAN.md`](docs/BUILD_PLAN.md) for the full plan.

## Current state: v0.2 tabletop prototype
- A 3D tabletop: forts of bricks, figures, and a tower, all physics pieces that really topple.
- Roll **action dice** each turn (Catapult, Crossbow, March, Mend). Spend 2, with 1 reroll.
- Fire from beside one of your figures: drag back and release.
- Lose if your tower falls or all your figures are down.
- **Run mode** (vs CPU): 3 battles ending in a boss, with a pick-1-of-3 upgrade after each win.
- **Skirmish:** 2 players, pass and play.

See `docs/BUILD_PLAN.md` §7 for the design.

## Install a test build on Android
1. On your phone, open this repo's **Releases** page (newest "Test build N" at the top).
2. Tap `siege-prototype.apk` to download it.
3. Open the download. If Android asks, allow your browser to *install unknown apps*.
4. Updates install over the previous build because every build uses the same debug key.

Every push to `main` or a `ccr-*` branch builds a new APK (`.github/workflows/android.yml`).

## Develop locally
```
godot/            Godot project (open godot/project.godot)
  scripts/        main.gd (menus + run), battle.gd (table, turns, AI), core/ (dice, run state), pieces/
  tests/          headless smoke test
android/          debug-only signing key (see android/README.md)
```
Run the headless test:
```
godot --headless --fixed-fps 60 --path godot -s res://tests/smoke_test.gd
```
