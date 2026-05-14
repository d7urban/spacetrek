# Star Trek: 25 Parsecs Project Plan

## Summary

Build a Godot 4 GDScript game with a Python offline data pipeline. Python fetches,
cleans, filters, and exports real nearby-star data; Godot consumes that prepared
data and presents a turn-based 3D strategic game inspired by the classic 1970s
Star Trek console game.

The astronomical catalog should be visible from the start. Scanning is for
detecting tactical contacts such as Klingons, not for revealing stars.

Primary data source:

- Gaia Catalogue of Nearby Stars via GAVO TAP: https://dc.g-vo.org/gcns/q/cone/form
- Gaia GCNS background: https://www.cosmos.esa.int/web/gaia/edr3-gcns

## Checkpoint 1: Python Star Data Pipeline

Deliverable: repeatable offline import from real star data into a Godot-ready
format.

Key work:

- Keep Python as offline tooling, not runtime gameplay.
- Fetch or ingest Gaia GCNS data.
- Filter to `distance_pc <= 25`.
- Convert catalog coordinates into Godot-friendly 3D positions.
- Export compact JSON files under `data/`.
- Include source attribution and pipeline documentation.

Current status:

- Implemented in `tools/gcns_importer.py`.
- Generated `data/stars_25pc.json` with 5,111 stars.
- Added Python importer tests.

## Checkpoint 2: Godot 3D Star Map Viewer

Deliverable: a navigable real 25 pc stellar neighborhood.

Key work:

- Create a Godot 4 GDScript project.
- Load the Python-generated star data.
- Render all catalog stars as 3D points/spheres around Sol.
- Use Gaia BP/RP color index to approximate star colors.
- Add orbit, pan, zoom, and star selection.
- Add HUD information for selected stars.
- Add map overlays such as Sol marker and distance rings.

Current status:

- Implemented first version in `scripts/main.gd`.
- All catalog stars are visible from the start.
- Camera controls, star selection, HUD, Sol marker, and distance rings exist.

## Checkpoint 3: Turn-Based Strategic Navigation

Deliverable: the first game layer on top of the real star map.

Key work:

- Model each turn as a discrete command phase.
- Add classic-style commands: scan, chart, warp, status, repair, resupply.
- Let the player move between catalog stars using fuel/time costs.
- Track ship state: stardate, energy, shields, torpedoes, hull, supplies.
- Keep astronomical visibility separate from tactical detection.

Current status:

- Implemented first version.
- Scan and chart detect hostile contacts rather than revealing stars.
- Warp, repair, resupply, and status commands are present.

## Checkpoint 4: Turn-Based Encounter Loop

Deliverable: a complete non-real-time combat and exploration loop.

Key work:

- Add hostile ships, starbases, anomalies, or mission targets.
- Resolve encounters through command choices, not live shooting.
- Implement tactical commands: scan, phasers, torpedoes, evade, repair, retreat.
- Each command consumes a turn or resource where appropriate.
- Enemy actions resolve after the player turn.
- Add short-scenario win/loss conditions.

Current status:

- Implemented first version with hostile patrols, starbases, and win/loss state.
- Combat is command-driven and turn-based.
- Added a Godot smoke test that loads the scene, validates the real star dataset,
  and exercises one command turn.

## Checkpoint 5: Vertical Slice Polish

Deliverable: a cohesive playable prototype.

Remaining work:

- Add proper mission setup and scenario selection.
- Add save/load for campaign state.
- Improve tactical overlays, route previews, labels, and event log presentation.
- Add visual effects for scan, warp, combat resolution, and damage state.
- Add inferred spectral class display from Gaia color data.
- Add clearer hostile/starbase markers that remain readable in a dense 3D field.
- Add more robust input help and polish for camera controls.
- Package one curated scenario using the 25 pc star map.

## Verification

Current checks:

```bash
python3 -m unittest discover -s tests
./Godot_v4.6.2-stable_linux.x86_64 --headless --path . --check-only --script res://scripts/main.gd
./Godot_v4.6.2-stable_linux.x86_64 --headless --path . --script res://tests/godot_smoke.gd
```

Current smoke-test expectation:

- The Godot scene loads the real 25 pc dataset.
- At least 1,000 stars are present.
- Catalog stars are visible without fog-of-war.
- Hostile contacts spawn.
- A scan command advances the turn.
