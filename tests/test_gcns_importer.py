import unittest

from tools.gcns_importer import import_stars


class GcnsImporterTests(unittest.TestCase):
    def test_sample_import_exports_godot_ready_stars(self) -> None:
        result = import_stars(radius_pc=25.0, source="sample", csv_path=None, limit=None)

        self.assertEqual(result.metadata["row_count"], 5)
        self.assertEqual(len(result.stars), 5)
        self.assertEqual(result.stars, sorted(result.stars, key=lambda star: star["distance_pc"]))

        first = result.stars[0]
        self.assertEqual(first["id"], "gaia-edr3-5853498713190525696")
        self.assertLessEqual(first["distance_pc"], 25.0)
        self.assertEqual(set(first["position_pc"]), {"x", "y", "z"})
        self.assertRegex(first["color_hex"], r"^#[0-9a-f]{6}$")
        self.assertGreater(first["render_radius"], 0.0)

    def test_radius_filter_removes_more_distant_sample_rows(self) -> None:
        result = import_stars(radius_pc=2.0, source="sample", csv_path=None, limit=None)

        self.assertEqual(len(result.stars), 2)
        self.assertTrue(all(star["distance_pc"] <= 2.0 for star in result.stars))


if __name__ == "__main__":
    unittest.main()
