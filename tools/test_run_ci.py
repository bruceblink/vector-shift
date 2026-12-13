"""验证 CI 运行器的选用策略与失败门禁，无须安装 Godot。"""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]

class TestCIRunner(unittest.TestCase):
    def run_profile(self, profile, failure=""):
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            fake = temp / "godot"
            trace = temp / "trace"
            fake.write_text("""#!/usr/bin/env bash
if [[ "$1" == --version ]]; then
  echo '4.7.2.stable.official.ed1daf0bf'; exit 0
fi
printf '%s\n' "$*" >> "$CI_TEST_TRACE"
if [[ "$CI_TEST_FAILURE" == font || "$CI_TEST_FAILURE" == mixed ]]; then
  echo 'ERROR: Unable to load fontconfig, system font support is disabled.'
fi
if [[ "$CI_TEST_FAILURE" == mixed && "$*" == *project_smoke.gd ]]; then
  echo 'ERROR: unexpected injected failure'; exit 0
fi
if [[ "$CI_TEST_FAILURE" == log && "$*" == *project_smoke.gd ]]; then
  echo 'SCRIPT ERROR: injected failure'; exit 0
fi
if [[ "$CI_TEST_FAILURE" == exit && "$*" == *project_smoke.gd ]]; then exit 7; fi
exit 0
""")
            fake.chmod(0o755)
            env = dict(os.environ, GODOT_BIN=str(fake), CI_TEST_TRACE=str(trace), CI_TEST_FAILURE=failure)
            run = subprocess.run(["bash", str(ROOT / "tools/run_ci.sh"), profile], env=env,
                                 capture_output=True, text=True, timeout=30)
            calls = trace.read_text().splitlines() if trace.exists() else []
            return run, [line for line in calls if "--script" in line]

    def test_profiles_preserve_full_coverage(self):
        quick, q = self.run_profile("quick")
        full, f = self.run_profile("full")
        self.assertEqual(quick.returncode, 0, quick.stdout + quick.stderr)
        self.assertEqual(full.returncode, 0, full.stdout + full.stderr)
        self.assertTrue(q)
        self.assertEqual(len(f), len(q) + 1)
        self.assertTrue(all("--fixed-fps 60" in line for line in q))
        self.assertEqual(sum("playtest_session_smoke.gd" in line for line in q), 1)
        self.assertEqual(sum("playtest_session_smoke.gd" in line for line in f), 2)
        self.assertTrue(any("--language zh_CN" in line and "playtest_session_smoke.gd" in line for line in q))
        self.assertTrue(any("--language en" in line and "--fixed-fps" not in line and "playtest_session_smoke.gd" in line for line in f))
        self.assertEqual({line.split("res://tests/")[1] for line in q},
                         {line.split("res://tests/")[1] for line in f})

    def test_nonzero_and_error_log_fail_closed(self):
        for failure in ("log", "exit", "mixed"):
            with self.subTest(failure=failure):
                run, calls = self.run_profile("quick", failure)
                self.assertNotEqual(run.returncode, 0)
                self.assertEqual(len(calls), 1)
                self.assertNotIn("CI SUITE profile=", run.stdout)

    def test_exact_headless_font_diagnostic_allowed(self):
        run, calls = self.run_profile("quick", "font")
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertTrue(calls)
        self.assertIn("HEADLESS DIAGNOSTIC", run.stdout)
        self.assertIn("CI SUITE profile=quick", run.stdout)

    def test_unknown_profile_rejected(self):
        run, calls = self.run_profile("unknown")
        self.assertEqual(run.returncode, 2)
        self.assertFalse(calls)

if __name__ == "__main__":
    unittest.main()
