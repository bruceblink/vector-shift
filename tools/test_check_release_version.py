"""验证发布门禁的正常及拒绝路径；不修改实际项目文件。"""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class ReleaseVersionTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for name in ("project.godot", "export_presets.cfg", "README.md", "CHANGELOG.md",
                     "tools/build_playtest.py", "tools/check_release_version.sh"):
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, target)
        self.version = next(line.split('"')[1] for line in
                            (self.root / "project.godot").read_text().splitlines()
                            if line.startswith("config/version="))

    def check(self, *args):
        return subprocess.run(["bash", str(self.root / "tools/check_release_version.sh"), *args],
                              capture_output=True, text=True)

    def replace(self, name, old, new):
        path = self.root / name
        content = path.read_text()
        self.assertIn(old, content)
        path.write_text(content.replace(old, new, 1))

    def test_development_versions_match(self):
        self.assertEqual(self.check().returncode, 0)

    def test_each_version_mismatch_rejected(self):
        for name, value in (
            ("project.godot", f'config/version="{self.version}"'),
            ("export_presets.cfg", f'application/file_version="{self.version}.0"'),
            ("export_presets.cfg", f'application/product_version="{self.version}.0"'),
            ("export_presets.cfg", f'application/short_version="{self.version}"'),
            ("tools/build_playtest.py", f'VERSION = "{self.version}"'),
            ("tools/build_playtest.py", f'PLAYTEST = """Vector Shift - Motion Laboratory {self.version}'),
            ("README.md", f'当前工程版本：`{self.version}`'),
        ):
            with self.subTest(value=value):
                self.replace(name, value, "invalid")
                self.assertNotEqual(self.check().returncode, 0)
                shutil.copyfile(ROOT / name, self.root / name)

    def test_release_requires_frozen_matching_changelog(self):
        changelog = self.root / "CHANGELOG.md"
        changelog.write_text("# Changelog\n\n## [Unreleased]\n\n- Change\n")
        self.assertNotEqual(self.check("--release").returncode, 0)
        changelog.write_text("# Changelog\n\n## [99.99.99] - 2026-12-13\n\n- Change\n")
        self.assertNotEqual(self.check("--release").returncode, 0)
        changelog.write_text(f"# Changelog\n\n## [{self.version}] - 2026-12-13\n\n- Change\n")
        self.assertEqual(self.check("--release").returncode, 0)

    def test_invalid_arguments_rejected(self):
        self.assertNotEqual(self.check("--unknown").returncode, 0)


if __name__ == "__main__":
    unittest.main()
