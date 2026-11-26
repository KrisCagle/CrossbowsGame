# Siege Prototype

A medieval-fantasy siege roguelite for mobile, built in **Godot 4.4.1**. See [`docs/BUILD_PLAN.md`](docs/BUILD_PLAN.md) for the full plan.

## Current state: M1 prototype
- One catapult per side. Drag back anywhere and release to fire. The white dots preview the start of the arc.
- Forts of wood and stone blocks topple with physics.
- A troop is knocked out by a direct hit, by falling debris, or by tipping over.
- Knock out the enemy **commander** (gold crown) to win.
- Modes: **1 Player vs CPU** and **2 Players (pass & play)**.

## Install a test build on Android
1. On your phone, open this repo's **Releases** page (newest "Test build N" at the top).
2. Tap `siege-prototype.apk` to download it.
3. Open the download. If Android asks, allow your browser to *install unknown apps*.
4. Updates install over the previous build because every build uses the same debug key.

Every push to `main` or a `ccr-*` branch builds a new APK (`.github/workflows/android.yml`).

## Develop locally
```
godot/            Godot project (open godot/project.godot)
  scripts/        main.gd (game flow), ai.gd, block.gd, troop.gd, projectile.gd, catapult.gd
  tests/          headless smoke test
android/          debug-only signing key (see android/README.md)
```
Run the headless test:
```
godot --headless --fixed-fps 60 --path godot -s res://tests/smoke_test.gd
```
