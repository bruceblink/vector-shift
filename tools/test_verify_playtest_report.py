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


if __name__ == "__main__":
    unittest.main()
