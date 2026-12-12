"""试玩包校验器的拒绝路径，构造独立最小 PCK v4 测试样本。"""
import hashlib
import json
from pathlib import Path
import struct
import unittest

from build_playtest import safe_name, template_folder, validate_host_targets, verify_pck


REQUIRED = [
    "project.binary",
    "scenes/core/prototype.tscn.remap",
    "scenes/laboratory/motion_laboratory.tscn.remap",
    "scripts/core/prototype.gdc",
    "scripts/ui/loadout_menu.gdc",
]


def fixture(names, payloads=None):
    data = bytearray(112)
    entries = []
    for index, name in enumerate(names):
        payload = (payloads or {}).get(name, f"sample-{index}".encode())
        offset = len(data) - 112
        data.extend(payload)
        key = name.encode() + b"\0"
        key += b"\0" * (-len(key) % 4)
        entries.append(struct.pack("<I", len(key)) + key + struct.pack(
            "<QQ16sI", offset, len(payload),
            hashlib.md5(payload, usedforsecurity=False).digest(), 0))
    directory = len(data)
    data.extend(struct.pack("<I", len(entries)) + b"".join(entries))
    struct.pack_into("<4s5I2Q", data, 0, b"GDPC", 4, 4, 7, 2, 2, 112, directory)
    return bytes(data)


class PackTests(unittest.TestCase):
    def test_template_folder_uses_macos_data_directory(self):
        self.assertEqual(
            template_folder("Darwin", "/tmp/vector-home"),
            Path("/tmp/vector-home/Library/Application Support/Godot/export_templates/4.7.2.stable"),
        )

    def test_template_folder_prefers_xdg_directory(self):
        self.assertEqual(
            template_folder("Darwin", "/tmp/vector-home", "/tmp/vector-xdg"),
            Path("/tmp/vector-xdg/godot/export_templates/4.7.2.stable"),
        )

    def test_macos_host_only_builds_macos_target(self):
        validate_host_targets("Darwin", ["macos"])
        with self.assertRaisesRegex(ValueError, "only --platform macos"):
            validate_host_targets("Darwin", ["linux"])

    def test_valid_pack(self):
        self.assertEqual(verify_pck(fixture(REQUIRED)), 5)

    def test_localized_pack(self):
        self.assertEqual(verify_pck(fixture(REQUIRED + ["icudt_godot.dat"])), 6)
        with self.assertRaisesRegex(ValueError, "Unexpected PCK path"):
            verify_pck(fixture(REQUIRED + ["extra.dat"]))

    def test_build_identity(self):
        name = "resources/playtest_build.json"
        identity = {"schema": 1, "source_commit": "a" * 40, "source_tree": "b" * 40}
        data = fixture(REQUIRED + [name], {name: json.dumps(identity).encode()})
        self.assertEqual(verify_pck(data, identity), 6)
        with self.assertRaisesRegex(ValueError, "build identity"):
            verify_pck(data, {**identity, "source_commit": "c" * 40})
        with self.assertRaisesRegex(ValueError, "build identity"):
            verify_pck(fixture(REQUIRED), identity)

    def test_internal_paths(self):
        for name in ("tests/fixture.gdc", "docs/design.txt", "tools/build.py", ".github/private.yml"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "Internal file"):
                verify_pck(fixture(REQUIRED + [name]))

    def test_missing_runtime(self):
        with self.assertRaisesRegex(ValueError, "Missing runtime entry"):
            verify_pck(fixture(REQUIRED[1:]))

    def test_duplicate_paths(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            verify_pck(fixture(REQUIRED + [REQUIRED[0]]))

    def test_corrupt_payload(self):
        data = bytearray(fixture(REQUIRED))
        data[112] ^= 0xFF
        with self.assertRaisesRegex(ValueError, "digest mismatch"):
            verify_pck(bytes(data))

    def test_wrong_engine(self):
        data = bytearray(fixture(REQUIRED))
        struct.pack_into("<I", data, 16, 1)
        with self.assertRaisesRegex(ValueError, "Unexpected PCK"):
            verify_pck(bytes(data))

    def test_unsafe_path(self):
        for name in ("/tmp/file", "../file", "scripts/../../file", "scripts\\test", ""):
            self.assertFalse(safe_name(name))

    def test_truncated_directory(self):
        with self.assertRaises(ValueError):
            verify_pck(fixture(REQUIRED)[:-1])


if __name__ == "__main__":
    unittest.main()
