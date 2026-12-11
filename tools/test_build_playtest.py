"""试玩包校验器的拒绝路径，构造独立最小 PCK v4 测试样本。"""
import hashlib
import struct
import unittest

from build_playtest import verify_pck, safe_name


REQUIRED = [
    "project.binary",
    "scenes/core/prototype.tscn.remap",
    "scenes/laboratory/motion_laboratory.tscn.remap",
    "scripts/core/prototype.gdc",
    "scripts/ui/loadout_menu.gdc",
]


def fixture(names):
    data = bytearray(112)
    entries = []
    for index, name in enumerate(names):
        payload = f"sample-{index}".encode()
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
    def test_valid_pack(self):
        self.assertEqual(verify_pck(fixture(REQUIRED)), 5)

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
