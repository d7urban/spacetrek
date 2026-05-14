# Star Trek: 25 Parsecs

A Godot 4 prototype for a turn-based 3D reinterpretation of the classic 1970s
Star Trek console game. The game uses real nearby-star data from the Gaia
Catalogue of Nearby Stars, transformed by Python into a compact Godot JSON file.

## Current Prototype

- Godot 4 GDScript project with a 3D local-star map.
- Python importer for Gaia GCNS data within a 25 parsec radius.
- Turn-based command loop: scan, chart, warp, phasers, torpedoes, evade, repair,
  resupply, and status.
- Real star positions are rendered in 3D; enemies, starbases, and mission state
  are gameplay abstractions layered on top.

## Data Pipeline

Generate the Godot-ready catalog:

```bash
python main.py import-stars
```

This queries the GAVO TAP service for `gcns.main`, filters stars to 25 parsecs,
and writes:

- `data/stars_25pc.json`
- `data/catalog_metadata.json`

For an offline smoke-test dataset:

```bash
python main.py import-stars --source sample
```

For a local CSV export containing the GCNS columns:

```bash
python main.py import-stars --source csv --csv path/to/gcns.csv
```

Primary data source: Gaia Catalogue of Nearby Stars via GAVO.

- https://dc.g-vo.org/gcns/q/cone/form
- https://www.cosmos.esa.int/web/gaia/edr3-gcns

## Running

Open this directory in Godot 4 and run the main scene.

Controls:

- Left-click a star to select it.
- Right-drag to orbit the camera.
- Middle-drag to pan.
- Mouse wheel to zoom.
- Use the bottom command bar to take turn-based actions.

## Tests

```bash
python -m unittest discover -s tests
```

With the Godot binary in the project folder:

```bash
./Godot_v4.6.2-stable_linux.x86_64 --headless --path . --script res://tests/godot_smoke.gd
```

## Coordinate Notes

The Python importer keeps GCNS Galactic Cartesian coordinates in parsecs. Godot
maps them as `X, vertical Z, -Y` so the galactic plane is easier to inspect in a
standard 3D scene.
