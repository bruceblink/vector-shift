"""试玩报告结构与构建身份的正反例测试，不写入真实玩家报告。"""
import unittest
from verify_playtest_report import ROOM_NAMES, verify_report


def sample():
    identity = {"schema": 1, "source_commit": "a" * 40, "source_tree": "b" * 40,
                "engine": "4.7.2.stable.official.ed1daf0bf", "version": "0.1.0"}
    manifest = {**identity, "private_playtest": True, "artifacts": [{"target": "linux"}]}
    stats = {"max_energy": 100, "reserve_energy": 0, "impulse_strength": 420,
             "max_distance": 420, "max_mass": 3, "redirect_cost_scale": 0.12,
             "reaction_refund_ratio": 0, "reserve_rate": 0}
    rows = [{"room": i + 1, "name": name, "seconds": 3, "retries": int(i == 1),
             "hull": 100, "energy": 80, "capacity": 100, "reserve": 0, "chain": 1}
            for i, name in enumerate(ROOM_NAMES)]
    report = {"schema": 1, "game": "Vector Shift", "platform": "Linux", "version": "0.1.0",
              "engine": "4.7.2-stable (official)", "build": identity,
              "selection": [0, 0, 0, 0], "module_ids": [], "driver": stats, "rooms": rows,
              "simulation_seconds": 12, "wall_seconds": 15, "paused_wall_seconds": 3, "retries": 1}
    return report, manifest


def station_sample(upgrades=("capacity", "efficiency")):
    report, manifest = sample()
    report.update(kind="station", seed=0, dispatch_route="relay", freight_encounter=None,
                  upgrades=list(upgrades), contract="fulfilled", progress_saved=True,
                  simulation_seconds=9, retries=0)
    report["final_driver"] = {**report["driver"], "max_energy": 140, "redirect_cost_scale": 0.096}
    report["rooms"] = report["rooms"][:3]
    report["rooms"][1]["retries"] = 0
    for row, name, capacity in zip(report["rooms"], ("RECEIVING / POWER FEED", "RELAY SERVICE BAY", "GANTRY CONTROL"),
                                   (100, 140 if upgrades[0] == "capacity" else 100, 140)):
        row.update(name=name, capacity=capacity)
    return report, manifest


class ReportTests(unittest.TestCase):
    def test_valid(self):
        report, manifest = sample()
        self.assertEqual(verify_report(report, manifest, "linux")["rooms"], 4)

    def test_mismatched_build(self):
        report, manifest = sample()
        report["build"] = {**report["build"], "source_tree": "c" * 40}
        with self.assertRaisesRegex(ValueError, "Build identity mismatch"):
            verify_report(report, manifest, "linux")

    def test_partial_report(self):
        report, manifest = sample()
        report["rooms"].pop()
        with self.assertRaisesRegex(ValueError, "four-room"):
            verify_report(report, manifest, "linux")

    def test_incorrect_room_order(self):
        report, manifest = sample()
        report["rooms"][1]["room"] = 3
        with self.assertRaisesRegex(ValueError, "room sequence"):
            verify_report(report, manifest, "linux")

    def test_invalid_resource_values(self):
        for key, value in (("energy", 101), ("hull", 0), ("reserve", 1), ("capacity", 99),
                           ("energy", float("nan")), ("energy", True)):
            with self.subTest(key=key, value=value):
                report, manifest = sample()
                report["rooms"][0][key] = value
                with self.assertRaises(ValueError):
                    verify_report(report, manifest, "linux")

    def test_original_equipment(self):
        report, manifest = sample()
        report["selection"] = [1, 0, 0, 0]
        with self.assertRaisesRegex(ValueError, "Module IDs"):
            verify_report(report, manifest, "linux")
        report["module_ids"] = ["drive_amplifier"]
        verify_report(report, manifest, "linux")

    def test_wrong_time_and_retries(self):
        for key, value in (("simulation_seconds", 14), ("paused_wall_seconds", 16), ("retries", 0)):
            report, manifest = sample()
            report[key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                verify_report(report, manifest, "linux")

    def test_platform_and_engine(self):
        report, manifest = sample()
        report["platform"] = "Windows"
        with self.assertRaisesRegex(ValueError, "platform mismatch"):
            verify_report(report, manifest, "linux")
        report["platform"] = "Linux"
        report["engine"] = "4.7.3"
        with self.assertRaisesRegex(ValueError, "engine version"):
            verify_report(report, manifest, "linux")

    def test_station_accepts_capacity_in_either_slot(self):
        for upgrades in (("capacity", "efficiency"), ("efficiency", "capacity")):
            with self.subTest(upgrades=upgrades):
                report, manifest = station_sample(upgrades)
                result = verify_report(report, manifest, "linux")
                self.assertEqual((result["kind"], result["rooms"], result["upgrades"]),
                                 ("station", 3, list(upgrades)))
                self.assertTrue(result["progress_saved"])

    def test_station_accepts_each_dispatch_and_reports_unsaved_progress(self):
        cases = (
            (0, "freight", "standard", "DISPATCH / FREIGHT LINE"),
            (1, "freight", "brake_field", "DISPATCH / BRAKE FIELD"),
            (2, "freight", "mixed_patrol", "DISPATCH / MIXED PATROL"),
            (3, "freight", "mixed_brake", "DISPATCH / MIXED PATROL + BRAKE"),
            (11, "relay", None, "RELAY SERVICE BAY"),
            (10, "rebound", None, "ELASTIC RETURN BAY"),
            (9, "calibration", None, "BRAKE CALIBRATION BAY"),
            (9, "crossfeed", None, "CROSSFEED BAY"),
        )
        for seed, route, encounter, name in cases:
            with self.subTest(route=route, encounter=encounter):
                report, manifest = station_sample()
                report.update(seed=seed, dispatch_route=route, freight_encounter=encounter, progress_saved=False)
                report["rooms"][1]["name"] = name
                result = verify_report(report, manifest, "linux")
                self.assertFalse(result["progress_saved"])

    def test_station_rejects_malformed_context(self):
        for key, value in (("seed", True), ("seed", 2147483648), ("dispatch_route", "unknown"),
                           ("freight_encounter", "standard"), ("contract", "unknown"), ("progress_saved", 1),
                           ("kind", "unknown"), ("upgrades", ["efficiency", "efficiency"]),
                           ("upgrades", ["capacity", "extra"])):
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                report, manifest = station_sample()
                report[key] = value
                verify_report(report, manifest, "linux")

    def test_station_rejects_wrong_room_capacity_name_and_contract_result(self):
        for key, value in (("name", "BRAKE CALIBRATION BAY"), ("capacity", 100), ("energy", 141), ("hull", 82)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                report, manifest = station_sample()
                report["rooms"][1][key] = value
                verify_report(report, manifest, "linux")
        report, manifest = station_sample()
        report["final_driver"]["max_energy"] = 100
        with self.assertRaisesRegex(ValueError, "Final station capacity"):
            verify_report(report, manifest, "linux")


if __name__ == "__main__":
    unittest.main()
