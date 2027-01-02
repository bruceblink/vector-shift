#!/usr/bin/env python3
"""从本地 Git 提交导出私有试玩包；不联网、不签名、不发布。"""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import platform
import plistlib
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import zipfile

ENGINE = "4.7.2.stable.official.ed1daf0bf"
VERSION = "0.1.0"
TEMPLATES = {
    "linux": ("linux_release.x86_64", "d9f79ab89b5ae369aeed11c6052d402e8218cd503bf85b4a235f9c30c46a7c63"),
    "windows": ("windows_release_x86_64.exe", "d34d36f3be1a6c49c56525ae86469b92e4f417ddf0b43cf00dd80c385c4b0562"),
    "macos": ("macos.zip", "88df5e2e6fee99088699be66e6d42e4da4fb0c5619d054297d755a49558a4792"),
}
TARGETS = {
    "linux": ("Linux Playtest", "VectorShift.x86_64", "linux-x86_64.tar.gz"),
    "windows": ("Windows Playtest", "VectorShift.exe", "windows-x86_64.zip"),
    "macos": ("macOS Playtest", "VectorShift.zip", "macos-universal.zip"),
}
ERROR_LINE = re.compile(r"(?m)^(?:SCRIPT ERROR|ERROR:|Parse Error)")
NOTICE_SCRIPT = '''extends SceneTree
func _init() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if f == null:
		quit(1)
		return
	f.store_string(JSON.stringify({"license": Engine.get_license_text(), "copyright": Engine.get_copyright_info(), "licenses": Engine.get_license_info()}, "\\t"))
	f.close()
	quit(0)
'''
PLAYTEST = """Vector Shift - Motion Laboratory 0.1.0
PRIVATE PLAYTEST / NOT FOR REDISTRIBUTION

Linux: extract the archive, then run ./VectorShift.x86_64.
Windows: extract the archive, then run VectorShift.exe.
Keep the executable and VectorShift.pck in the same directory.
macOS: extract the ZIP and open Vector Shift.app. This build is unsigned
and not notarized. Only test on a trusted, authorized machine. No
system-wide security policy changes are required or recommended.

A/D Move | Space Jump | Shift Evade
LMB Impulse | Hold RMB, aim, release Redirect
P Pause/resume | Esc Cancel lock, otherwise pause/resume
Enter Abandoned Assembly Station to restore power, choose a route and an upgrade,
clear the selected bay,
choose a different offered upgrade,
and defeat the Gantry Warden. Four upgrades form a seeded random pool;
the first offer has three choices and the second normally has two choices
excluding the upgrade already taken. Optional Overload contract starts the
second bay at half control energy. Confirm its clear without damage or retry
to open a third choice; otherwise keep the normal two. The boss starts at
full energy. Note the seed shown on reward screens.
The freight encounter uses the seed modulo four: standard, brake field,
mixed patrol, or mixed patrol with a brake field. Re-accelerate slowed cargo
and redirect air guard shots when present. Clear every guard to advance.
Seeds 0 through 3 preserve the original layouts; other seeds generate
bounded freight positions. Room retries reproduce the same layout.
In Elastic return bay, launch the puck right against the solid rail.
A verified physical rebound, leftward switch entry and guard defeat are
required to clear the bay; a direct hit alone does not open the switch.
In Brake calibration bay, slow the specified cargo in the brake field,
apply another rightward impulse, pass the momentum switch and defeat the guard.
In Crossfeed bay, redirect cargo A up to its switch. Send cargo B through
its ground switch toward the guard. Power both switches in either order.
Use Crossfeed time trial in the loadout menu to run the same bay with a
standard driver. The timer stops on clear. Confirm to save a personal best.
Three-bay sprint links Elastic return, Brake calibration and Dual brake.
In the last bay, redirect A high and boost B after braking. Either order works.
Each split compares cumulative time with the same bay in your best run.
Restart returns to bay one. Confirm the last clear to save the entire run.
Review the time gained or lost in each bay, then choose Race again or Back to loadout.
In Aerial relay, strike A into B and send B through the switch.
Return a shot to defeat the air guard. Either objective can be completed first.
At either reward screen, use Save run and return to save a local checkpoint.
Continue station run restores that reward screen, seed and offered upgrades.
In Gantry Control, redirect or impulse the orbs back into the Warden.
At half hull, it aims a follow-up shot independently and alternates with
a floor pulse. Jump over the floor pulse or redirect it into the core.
Confirmed station clears save local progress and unlock more modules.
The laboratory always permits every module.
For the laboratory trial, complete its four rooms, then open View trial report.
After a station clear, open View station report in the loadout menu.
Save JSON locally to preserve the build ID and trial results.
No automatic data collection or transmission.
Record the loadout, retries, duration, and any blocking issues.
Automated simulation time is not a human playtest result.
"""

def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def run(command, cwd, timeout=120, log=None, godot=False):
    """保留真实执行日志；Godot 可能退出码为零但仍报告脚本错误。"""
    result = subprocess.run(
        [str(item) for item in command], cwd=cwd, capture_output=True,
        text=True, encoding="utf-8", errors="replace", timeout=timeout,
    )
    output = result.stdout + result.stderr
    if log:
        log.write_text(output, encoding="utf-8")
    if result.returncode or (godot and ERROR_LINE.search(output)):
        raise RuntimeError(f"Command failed ({result.returncode}): {command}\n{output[-5000:]}")
    return result.stdout.strip()


def check_engine(executable, root):
    actual = run([executable, "--version"], root)
    require(actual == ENGINE, f"Expected Godot {ENGINE}, got {actual}")


def template_folder(host, home=None, xdg_home=None):
    """按宿主系统解析 Godot 官方导出模板目录。"""
    if xdg_home:
        return Path(xdg_home) / "godot/export_templates/4.7.2.stable"
    if host == "Darwin":
        return Path(home or Path.home()) / "Library/Application Support/Godot/export_templates/4.7.2.stable"
    return Path(home or Path.home()) / ".local/share/godot/export_templates/4.7.2.stable"


def validate_host_targets(host, targets):
    """限制每个平台的构建宿主，避免把未经验证的交叉导出写入构建记录。"""
    if host == "Linux":
        return
    require(host == "Darwin" and targets == ["macos"],
            "macOS host supports only --platform macos; use Linux for cross-platform builds")


def check_templates(targets, folder):
    require((folder / "version.txt").read_text().strip() == "4.7.2.stable",
            "Export template version mismatch")
    for target in targets:
        name, expected = TEMPLATES[target]
        path = folder / name
        require(path.is_file(), f"Missing official export template: {path}")
        require(sha256(path) == expected, f"Export template SHA-256 mismatch: {name}")


def safe_name(name):
    path = PurePosixPath(name)
    return bool(path.parts) and "\\" not in name and "\0" not in name and ":" not in name and not path.is_absolute() and ".." not in path.parts


def verify_pck(data, expected_identity=None):
    """只接受当前固定 Godot 版本生成的无加密独立 PCK v4，逐条校验目录和数据。"""
    require(len(data) >= 112, "Truncated PCK header")
    magic, fmt, major, minor, patch, flags, base, directory = struct.unpack_from("<4s5I2Q", data)
    require((magic, fmt, major, minor, patch, flags) == (b"GDPC", 4, 4, 7, 2, 2),
            "Unexpected PCK format/version/encryption flags")
    require(112 <= base <= directory <= len(data) - 4, "Invalid PCK offsets")
    count = struct.unpack_from("<I", data, directory)[0]
    require(0 < count <= 100000, "Invalid PCK entry count")
    cursor = directory + 4
    entries = {}
    identity = None
    for _ in range(count):
        require(cursor + 4 <= len(data), "Truncated PCK path length")
        length = struct.unpack_from("<I", data, cursor)[0]
        cursor += 4
        require(0 < length <= 4096 and cursor + length + 36 <= len(data), "Invalid PCK entry")
        name = data[cursor:cursor + length].rstrip(b"\0").decode("utf-8")
        cursor += length
        offset, size, digest, entry_flags = struct.unpack_from("<QQ16sI", data, cursor)
        cursor += 36
        require(safe_name(name) and name not in entries, f"Invalid/duplicate PCK path: {name}")
        require(entry_flags == 0 and base + offset + size <= directory, f"Invalid PCK data: {name}")
        # Godot 的 PCK 目录采用 MD5；整个发布包另外生成 SHA-256。
        require(hashlib.md5(data[base + offset:base + offset + size], usedforsecurity=False).digest() == digest,
                f"PCK entry digest mismatch: {name}")
        parts = PurePosixPath(name).parts
        require(not any(part in {"tests", "docs", "tools", ".github", ".git"} for part in parts),
                f"Internal file leaked into playtest: {name}")
        # Godot 为含中文译文的工程导出 ICU 文本数据，固定放在资源包根目录。
        require(name in {"project.binary", "icudt_godot.dat"} or parts[0] in {"scenes", "scripts", "resources", "assets", ".godot"},
                f"Unexpected PCK path: {name}")
        entries[name] = size
        if name == "resources/playtest_build.json":
            identity = json.loads(data[base + offset:base + offset + size])
    require(cursor == len(data), "Unexpected trailing PCK directory data")
    for required in ("project.binary", "scenes/core/prototype.tscn.remap",
                     "scenes/laboratory/motion_laboratory.tscn.remap",
                     "scripts/core/prototype.gdc", "scripts/ui/loadout_menu.gdc"):
        require(required in entries, f"Missing runtime entry: {required}")
    if expected_identity is not None:
        require(identity == expected_identity, "Missing or mismatched playtest build identity")
    return len(entries)


def verify_native(path, target):
    with path.open("rb") as stream:
        header = stream.read(64)
        if target == "linux":
            require(header[:6] == b"\x7fELF\x02\x01" and struct.unpack_from("<H", header, 18)[0] == 62,
                    "Expected x86-64 ELF")
            require(os.access(path, os.X_OK), "Linux binary is not executable")
        else:
            require(header[:2] == b"MZ", "Expected Windows executable")
            stream.seek(struct.unpack_from("<I", header, 60)[0])
            pe = stream.read(26)
            require(pe[:4] == b"PE\0\0" and struct.unpack_from("<H", pe, 4)[0] == 0x8664
                    and struct.unpack_from("<H", pe, 24)[0] == 0x20B, "Expected x86-64 PE32+")


def verify_macos(path, identity=None):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        require(len(names) == len(set(names)) and all(safe_name(name) for name in names),
                "Invalid macOS ZIP paths")
        require(archive.testzip() is None, "Corrupt macOS ZIP")
        plists = [name for name in names if name.endswith(".app/Contents/Info.plist")]
        require(len(plists) == 1, "Expected a single macOS app")
        app = plists[0].removesuffix("/Contents/Info.plist")
        info = plistlib.loads(archive.read(plists[0]))
        require(info["CFBundleIdentifier"] == "com.bruceblink.vectorshift"
                and info["CFBundleShortVersionString"] == VERSION, "Unexpected macOS bundle metadata")
        binary = f"{app}/Contents/MacOS/{info['CFBundleExecutable']}"
        with archive.open(binary) as stream:
            header = stream.read(48)
        require(header[:4] == b"\xca\xfe\xba\xbe" and struct.unpack_from(">I", header, 4)[0] == 2,
                "Expected a Universal Mach-O binary")
        cpus = {struct.unpack_from(">I", header, 8 + index * 20)[0] for index in range(2)}
        require(cpus == {0x01000007, 0x0100000C}, "Missing Intel/Apple Silicon slice")
        require((archive.getinfo(binary).external_attr >> 16) & 0o111, "macOS binary lost execute permission")
        packs = [name for name in names if name.startswith(app + "/Contents/Resources/") and name.endswith(".pck")]
        require(len(packs) == 1, "Expected one macOS resource pack")
        return verify_pck(archive.read(packs[0]), identity), info.get("LSMinimumSystemVersionByArchitecture", {})


def notices(godot, source, work):
    script = work / "notices.gd"
    result = work / "notices.json"
    script.write_text(NOTICE_SCRIPT, encoding="utf-8")
    run([godot, "--headless", "--path", source, "--script", script, "--", result], source, godot=True)
    info = json.loads(result.read_text())
    require(info["license"] and info["copyright"] and info["licenses"], "Missing Godot license data")
    lines = ["Godot Engine and bundled third-party notices", info["license"], "Copyright notices:"]
    for component in info["copyright"]:
        lines.append(component["name"])
        for part in component["parts"]:
            lines.extend(["  Files: " + ", ".join(part["files"]),
                          "  Copyright: " + "; ".join(part["copyright"]),
                          "  License: " + part["license"]])
    for name, license_text in sorted(info["licenses"].items()):
        lines.extend(["", f"--- {name} ---", license_text])
    return {"LICENSE.txt": (source / "LICENSE").read_text(encoding="utf-8"),
            "GODOT-NOTICES.txt": "\n".join(lines) + "\n", "PLAYTEST.txt": PLAYTEST}


def package_target(target, godot, source, work, destination, legal, identity):
    preset, filename, extension = TARGETS[target]
    stage = work / target
    stage.mkdir()
    binary = stage / filename
    run([godot, "--headless", "--path", source, "--export-release", preset, binary],
        source, log=destination / f"{target}-export.log", godot=True)
    require(binary.is_file() and binary.stat().st_size > 0, f"Missing export: {target}")
    artifact = destination / f"VectorShift-{VERSION}-{extension}"
    result = {"target": target, "preset": preset, "native_execution": "not_verified"}
    if target == "macos":
        # 使用引擎原生 ZIP，保留 .app 内的可执行权限。
        result["pack_entries"], result["minimum_macos"] = verify_macos(binary, identity)
        shutil.move(binary, artifact)
        with zipfile.ZipFile(artifact, "a", compression=zipfile.ZIP_DEFLATED) as archive:
            for name, content in legal.items():
                archive.writestr(name, content)
        verify_macos(artifact, identity)
    else:
        verify_native(binary, target)
        pack = stage / "VectorShift.pck"
        result["pack_entries"] = verify_pck(pack.read_bytes(), identity)
        expected = {binary.name, pack.name}
        require({item.name for item in stage.iterdir()} == expected, f"Unexpected export outputs: {target}")
        for name, content in legal.items():
            (stage / name).write_text(content, encoding="utf-8")
        if target == "linux":
            with tarfile.open(artifact, "w:gz", compresslevel=6) as archive:
                for item in sorted(stage.iterdir()):
                    archive.add(item, arcname=item.name)
            with tarfile.open(artifact) as archive:
                require(set(archive.getnames()) == expected | set(legal), "Linux archive contents mismatch")
                require(archive.getmember(binary.name).mode & 0o111, "Linux archive lost execute permission")
            if platform.system() == "Linux" and platform.machine() in {"x86_64", "AMD64"}:
                # 从最终归档提取至独立目录，启动的不是编辑器或源码目录。
                runtime = work / "linux-smoke"
                runtime.mkdir()
                with tarfile.open(artifact) as archive:
                    archive.extractall(runtime, filter="data")
                run([runtime / binary.name, "--headless", "--quit-after", "3"], runtime,
                    timeout=20, log=destination / "linux-runtime.log", godot=True)
                result["native_execution"] = "headless_startup_passed"
        else:
            with zipfile.ZipFile(artifact, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
                for item in sorted(stage.iterdir()):
                    archive.write(item, item.name)
            with zipfile.ZipFile(artifact) as archive:
                require(set(archive.namelist()) == expected | set(legal) and archive.testzip() is None,
                        "Windows archive contents/checksum mismatch")
    result.update(file=artifact.name, bytes=artifact.stat().st_size, sha256=sha256(artifact))
    print(f"PASS {target}: {artifact.name}, {result['bytes']} bytes, {result['pack_entries']} pack entries", flush=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--platform", choices=["all", *TARGETS], default="all")
    parser.add_argument("--ref", default="HEAD", help="已存在的本地 Git 提交")
    parser.add_argument("--output", type=Path, help="新建输出目录，禁止覆盖")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    godot_path = shutil.which(args.godot)
    require(godot_path is not None, "Godot executable not found; pass --godot")
    godot = Path(godot_path).resolve()
    check_engine(godot, root)
    targets = list(TARGETS) if args.platform == "all" else [args.platform]
    host = platform.system()
    validate_host_targets(host, targets)
    template_path = template_folder(host, xdg_home=os.environ.get("XDG_DATA_HOME"))
    check_templates(targets, template_path)
    commit = run(["git", "rev-parse", "--verify", "--end-of-options", args.ref + "^{commit}"], root)
    tree = run(["git", "rev-parse", commit + "^{tree}"], root)
    output = (args.output or root / ".export" / "playtest" / commit).resolve()
    require(not output.exists(), f"Output already exists: {output}")
    output.parent.mkdir(parents=True, exist_ok=True)
    # git archive 仅使用指定本地提交，不读取脏工作区；失败时不发布部分构建结果。
    with tempfile.TemporaryDirectory(prefix=".playtest-", dir=output.parent) as temporary:
        work = Path(temporary)
        source = work / "source"
        source.mkdir()
        archive = subprocess.check_output(["git", "archive", "--format=tar", commit], cwd=root)
        with tarfile.open(fileobj=io.BytesIO(archive)) as reader:
            reader.extractall(source, filter="data")
        # 唯一生成的构建身份资源只写到 Git archive 临时副本，不污染本地工作区。
        identity = {"schema": 1, "source_commit": commit, "source_tree": tree, "version": VERSION, "engine": ENGINE}
        identity_path = source / "resources" / "playtest_build.json"
        require(not identity_path.exists(), "Build identity is generated, not a tracked source file")
        identity_path.write_text(json.dumps(identity, sort_keys=True) + "\n", encoding="utf-8")
        destination = work / "output"
        destination.mkdir()
        run([godot, "--headless", "--path", source, "--editor", "--quit"], source,
            log=destination / "import.log", godot=True)
        legal = notices(godot, source, work)
        results = [package_target(target, godot, source, work, destination, legal, identity) for target in targets]
        manifest = {"schema": 1, "version": VERSION, "source_commit": commit, "source_tree": tree,
                    "engine": ENGINE, "host": platform.platform(), "private_playtest": True,
                    "signing": "unsigned", "templates": {t: TEMPLATES[t][1] for t in targets},
                    "artifacts": results}
        (destination / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        sums = "".join(f"{row['sha256']}  {row['file']}\n" for row in results)
        (destination / "SHA256SUMS.txt").write_text(sums, encoding="utf-8")
        # 同一文件系统重命名；避免把失败的包标为完成。
        require(not output.exists(), f"Output appeared during export: {output}")
        destination.rename(output)
    print(f"LOCAL PLAYTEST BUILDS: {output}\nSOURCE: {commit}", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, KeyError, struct.error) as error:
        print(f"BUILD FAILED: {error}", file=sys.stderr)
        sys.exit(1)
