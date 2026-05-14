from __future__ import annotations

import argparse
import csv
import io
import json
import math
import sys
import urllib.parse
import urllib.request
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Iterable


GCNS_TAP_URL = "https://dc.g-vo.org/tap/sync"
DEFAULT_OUTPUT = Path("data/stars_25pc.json")
DEFAULT_METADATA_OUTPUT = Path("data/catalog_metadata.json")

GCNS_COLUMNS = [
    "source_id",
    "ra",
    "dec",
    "parallax",
    "phot_g_mean_mag",
    "phot_bp_mean_mag",
    "phot_rp_mean_mag",
    "dist_50",
    "xcoord_50",
    "ycoord_50",
    "zcoord_50",
    "name_2mass",
]

SAMPLE_ROWS = [
    {
        "source_id": "5853498713190525696",
        "ra": "217.39232147200883",
        "dec": "-62.67607511676666",
        "parallax": "768.0665",
        "phot_g_mean_mag": "8.984749",
        "phot_bp_mean_mag": "11.373116",
        "phot_rp_mean_mag": "7.5685353",
        "dist_50": "0.0013019451",
        "xcoord_50": "0.9026826",
        "ycoord_50": "-0.93719095",
        "zcoord_50": "-0.043569434",
        "name_2mass": "",
    },
    {
        "source_id": "4472832130942575872",
        "ra": "269.44850252543836",
        "dec": "4.739420051112412",
        "parallax": "546.97595",
        "phot_g_mean_mag": "8.1939745",
        "phot_bp_mean_mag": "9.791788",
        "phot_rp_mean_mag": "6.9580913",
        "dist_50": "0.0018380001",
        "xcoord_50": "1.527305",
        "ycoord_50": "0.91949123",
        "zcoord_50": "0.4473476",
        "name_2mass": "",
    },
    {
        "source_id": "3864972938605115520",
        "ra": "164.10319030755974",
        "dec": "7.002726940984864",
        "parallax": "415.1794",
        "phot_g_mean_mag": "11.038391",
        "phot_bp_mean_mag": "13.770287",
        "phot_rp_mean_mag": "9.58545",
        "dist_50": "0.0024083944",
        "xcoord_50": "-0.5877903",
        "ycoord_50": "-1.2078844",
        "zcoord_50": "1.9989699",
        "name_2mass": "10562886+0700527",
    },
    {
        "source_id": "762815470562110464",
        "ra": "165.83095967577933",
        "dec": "35.948653032660104",
        "parallax": "392.75296",
        "phot_g_mean_mag": "6.551172",
        "phot_bp_mean_mag": "7.6911216",
        "phot_rp_mean_mag": "5.475513",
        "dist_50": "0.0025460627",
        "xcoord_50": "-1.0541981",
        "ycoord_50": "-0.09537393",
        "zcoord_50": "2.3156004",
        "name_2mass": "11032027+3558203",
    },
    {
        "source_id": "2947050466531873024",
        "ra": "101.28662552099249",
        "dec": "-16.720932526023173",
        "parallax": "374.4896",
        "phot_g_mean_mag": "8.524133",
        "phot_bp_mean_mag": "8.120362",
        "phot_rp_mean_mag": "8.398789",
        "dist_50": "0.0026704345",
        "xcoord_50": "-1.7914286",
        "ycoord_50": "-1.9369018",
        "zcoord_50": "-0.412814",
        "name_2mass": "",
    },
]


@dataclass(frozen=True)
class ImportResult:
    stars: list[dict]
    metadata: dict


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(
        description="Build Godot-ready nearby-star data from Gaia GCNS."
    )
    subparsers = parser.add_subparsers(dest="command")

    import_parser = subparsers.add_parser(
        "import-stars", help="Fetch or read GCNS rows and export Godot JSON."
    )
    import_parser.add_argument("--radius-pc", type=float, default=25.0)
    import_parser.add_argument("--source", choices=["tap", "csv", "sample"], default="tap")
    import_parser.add_argument("--csv", type=Path, help="CSV input when --source=csv.")
    import_parser.add_argument("--limit", type=int, help="Limit rows for debugging.")
    import_parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    import_parser.add_argument(
        "--metadata-output", type=Path, default=DEFAULT_METADATA_OUTPUT
    )

    args = parser.parse_args(argv)
    if args.command == "import-stars":
        result = import_stars(
            radius_pc=args.radius_pc,
            source=args.source,
            csv_path=args.csv,
            limit=args.limit,
        )
        write_json(args.output, {"metadata": result.metadata, "stars": result.stars})
        write_json(args.metadata_output, result.metadata)
        print_report(result, args.output, args.metadata_output)
        return

    parser.print_help()


def import_stars(
    *, radius_pc: float, source: str, csv_path: Path | None, limit: int | None
) -> ImportResult:
    if source == "tap":
        rows = fetch_gcns_rows(radius_pc=radius_pc, limit=limit)
        source_note = "Gaia Catalogue of Nearby Stars via GAVO TAP"
    elif source == "csv":
        if csv_path is None:
            raise SystemExit("--csv is required when --source=csv")
        rows = list(read_csv_rows(csv_path))
        source_note = f"Local CSV: {csv_path}"
    else:
        rows = SAMPLE_ROWS[: limit or None]
        source_note = "Bundled GCNS smoke-test sample"

    stars = normalize_rows(rows=rows, radius_pc=radius_pc)
    stars.sort(key=lambda star: star["distance_pc"])
    metadata = {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "source": source_note,
        "source_url": "https://dc.g-vo.org/gcns/q/cone/form",
        "tap_url": GCNS_TAP_URL,
        "catalog": "Gaia Catalogue of Nearby Stars, Gaia EDR3 GCNS",
        "license_note": "Credit the Gaia mission and GCNS/GAVO data service in builds.",
        "radius_pc": radius_pc,
        "row_count": len(stars),
        "coordinate_frame": (
            "GCNS Galactic Cartesian xcoord_50/ycoord_50/zcoord_50 in parsecs; "
            "Godot maps this as X, vertical Z, and -Y for a horizontal galactic plane."
        ),
        "fields": [
            "id",
            "name",
            "source_id",
            "ra_deg",
            "dec_deg",
            "parallax_mas",
            "distance_pc",
            "position_pc",
            "g_mag",
            "bp_mag",
            "rp_mag",
            "bp_rp",
            "color_hex",
            "render_radius",
        ],
    }
    return ImportResult(stars=stars, metadata=metadata)


def fetch_gcns_rows(*, radius_pc: float, limit: int | None) -> list[dict[str, str]]:
    radius_kpc = radius_pc / 1000.0
    select_prefix = f"SELECT TOP {limit}" if limit else "SELECT"
    query = (
        f"{select_prefix} {', '.join(GCNS_COLUMNS)} "
        "FROM gcns.main "
        f"WHERE dist_50 <= {radius_kpc:.8f} "
        "ORDER BY dist_50 ASC"
    )
    params = urllib.parse.urlencode(
        {
            "REQUEST": "doQuery",
            "LANG": "ADQL",
            "FORMAT": "csv",
            "MAXREC": str(limit or 100000),
            "QUERY": query,
        }
    )
    url = f"{GCNS_TAP_URL}?{params}"
    with urllib.request.urlopen(url, timeout=120) as response:
        csv_text = response.read().decode("utf-8")
    return list(csv.DictReader(io.StringIO(csv_text)))


def read_csv_rows(path: Path) -> Iterable[dict[str, str]]:
    with path.open(newline="", encoding="utf-8") as handle:
        yield from csv.DictReader(handle)


def normalize_rows(*, rows: Iterable[dict[str, str]], radius_pc: float) -> list[dict]:
    stars: list[dict] = []
    for row in rows:
        distance_pc = optional_float(row.get("dist_50"))
        if distance_pc is None:
            continue
        distance_pc *= 1000.0
        if distance_pc > radius_pc:
            continue

        x_pc = optional_float(row.get("xcoord_50"))
        y_pc = optional_float(row.get("ycoord_50"))
        z_pc = optional_float(row.get("zcoord_50"))
        if x_pc is None or y_pc is None or z_pc is None:
            continue

        g_mag = optional_float(row.get("phot_g_mean_mag"))
        bp_mag = optional_float(row.get("phot_bp_mean_mag"))
        rp_mag = optional_float(row.get("phot_rp_mean_mag"))
        bp_rp = None
        if bp_mag is not None and rp_mag is not None:
            bp_rp = bp_mag - rp_mag

        source_id = str(row.get("source_id", "")).strip()
        name_2mass = str(row.get("name_2mass", "")).strip()
        name = f"2MASS J{name_2mass}" if name_2mass else f"Gaia EDR3 {source_id}"

        stars.append(
            {
                "id": f"gaia-edr3-{source_id}",
                "name": name,
                "source_id": source_id,
                "ra_deg": optional_float(row.get("ra")),
                "dec_deg": optional_float(row.get("dec")),
                "parallax_mas": optional_float(row.get("parallax")),
                "distance_pc": round(distance_pc, 5),
                "position_pc": {
                    "x": round(x_pc, 6),
                    "y": round(y_pc, 6),
                    "z": round(z_pc, 6),
                },
                "g_mag": g_mag,
                "bp_mag": bp_mag,
                "rp_mag": rp_mag,
                "bp_rp": round(bp_rp, 5) if bp_rp is not None else None,
                "color_hex": color_from_bp_rp(bp_rp),
                "render_radius": render_radius_from_mag(g_mag),
            }
        )
    return stars


def optional_float(value: str | None) -> float | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    try:
        number = float(text)
    except ValueError:
        return None
    if math.isnan(number) or math.isinf(number):
        return None
    return number


def color_from_bp_rp(bp_rp: float | None) -> str:
    if bp_rp is None:
        return "#fff4dd"

    anchors = [
        (-0.4, (155, 176, 255)),
        (0.0, (202, 216, 255)),
        (0.45, (255, 255, 245)),
        (0.9, (255, 232, 170)),
        (1.5, (255, 188, 118)),
        (2.4, (255, 132, 86)),
        (3.4, (255, 92, 68)),
    ]
    value = max(anchors[0][0], min(anchors[-1][0], bp_rp))
    for index in range(len(anchors) - 1):
        left_value, left_color = anchors[index]
        right_value, right_color = anchors[index + 1]
        if left_value <= value <= right_value:
            span = right_value - left_value
            t = 0.0 if span == 0.0 else (value - left_value) / span
            mixed = tuple(
                round(left_color[channel] * (1.0 - t) + right_color[channel] * t)
                for channel in range(3)
            )
            return "#{:02x}{:02x}{:02x}".format(*mixed)
    return "#fff4dd"


def render_radius_from_mag(g_mag: float | None) -> float:
    if g_mag is None:
        return 0.07
    bright = max(0.0, min(1.0, (13.0 - g_mag) / 12.0))
    return round(0.045 + bright * 0.11, 4)


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, sort_keys=False) + "\n", encoding="utf-8")


def print_report(result: ImportResult, output: Path, metadata_output: Path) -> None:
    distances = [star["distance_pc"] for star in result.stars]
    min_distance = min(distances) if distances else 0.0
    max_distance = max(distances) if distances else 0.0
    print(f"Wrote {len(result.stars)} stars to {output}")
    print(f"Wrote metadata to {metadata_output}")
    print(f"Distance range: {min_distance:.3f} pc - {max_distance:.3f} pc")
    print(f"Source: {result.metadata['source']}")


if __name__ == "__main__":
    main(sys.argv[1:])
