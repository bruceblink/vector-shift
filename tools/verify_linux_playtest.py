#!/usr/bin/env python3
"""Linux X11 导出包黑盒验收：只通过屏幕、系统键鼠及显式保存的 JSON 检查结果。"""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time

from PIL import Image, ImageChops, ImageFilter, ImageGrab
from verify_playtest_report import read_json, require, verify_report

COLOR_GOLD = (214, 173, 119)
COLOR_SHOT = (217, 116, 112)
COLOR_ACTIVE = (101, 218, 206)
COLOR_INACTIVE = (87, 103, 115)
WIDTH, HEIGHT = 1280, 720
# 排除悬空守卫本体及其预警、生命条；只观察飞向玩家的区域。
SHOT_REGION = (730, 466, 991, 565)


def has_bright_text(image):
    """按暗色界面上的文字亮度判断，允许边缘抗锯齿。"""
    r, g, b = image.split()
    bright = ImageChops.darker(ImageChops.darker(r, g), b)
    return sum(bright.histogram()[91:]) > 110


def loadout_ready(image):
    """确认同一帧的装备标题和实验室入口均有浅色文字。"""
    return has_bright_text(image.crop((42, 90, 520, 132))) and has_bright_text(
        image.crop((1020, 640, 1238, 680))
    )


def predict_shot(previous, current, now, lead):
    """从连续截图推算点击位置；不接受静止、反向或异常速度的候选。"""
    x0, y0, t0 = previous
    x1, y1, t1 = current
    dt = t1 - t0
    if not 0.010 <= dt <= 0.100 or not 0 <= now - t1 <= 0.050:
        return None
    dx, dy = x1 - x0, y1 - y0
    vx, vy = dx / dt, dy / dt
    if not (-540 <= vx <= -140 and 0 <= vy <= 270
            and 180 <= math.hypot(vx, vy) <= 570):
        return None
    horizon = now - t1 + lead
    if not 0 <= horizon <= 0.080:
        return None
    point = (x1 + vx * horizon, y1 + vy * horizon)
    if not (720 <= point[0] <= 990 and 450 <= point[1] <= 575):
        return None
    return tuple(map(round, point))


class TrialWindow:
    """固定原型布局的有界输入路线；定位失败时保留证据，不模拟清场。"""

    def __init__(self, runtime, evidence):
        self.runtime = runtime
        self.evidence = evidence
        self.process = None
        self.log = None
        self.wid = None
        self.box = None

    def xd(self, *args, timeout=8):
        return subprocess.check_output(
            ["xdotool", *map(str, args)], text=True, timeout=timeout
        ).strip()

    def __enter__(self):
        env = {**os.environ, "XDG_DATA_HOME": str(self.runtime / "user-data"),
               "LIBGL_ALWAYS_SOFTWARE": "1"}
        self.log = (self.evidence / "runtime.log").open("w", encoding="utf-8")
        try:
            self.process = subprocess.Popen(
                [str(self.runtime / "VectorShift.x86_64"), "--display-driver", "x11",
                 "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
                 "--resolution", "1280x720", "--max-fps", "60"],
                cwd=self.runtime, env=env, stdout=self.log, stderr=subprocess.STDOUT,
            )
            self.wid = self.xd("search", "--sync", "--onlyvisible", "--pid",
                               self.process.pid, timeout=15).splitlines()[0]
            info = subprocess.check_output(["xwininfo", "-id", self.wid], text=True, timeout=5)
            def read(label):
                match = re.search(re.escape(label) + r"\s*(-?\d+)", info)
                require(match is not None, f"Missing window coordinate: {label}")
                return int(match.group(1))
            x, y, w, h = (read(label) for label in
                           ("Absolute upper-left X:", "Absolute upper-left Y:", "Width:", "Height:"))
            require((w, h) == (WIDTH, HEIGHT), "Expected 1280x720 game window")
            self.box = (x, y, x + w, y + h)
            self.xd("windowfocus", self.wid)
            deadline = time.monotonic() + 8
            while time.monotonic() < deadline:
                if loadout_ready(self.grab()):
                    break
                time.sleep(0.05)
            else:
                self.record("loadout-timeout")
                require(False, "Loadout menu did not finish rendering")
            time.sleep(0.15)
            return self
        except BaseException:
            self.close()
            raise

    def close(self):
        if self.process is not None and self.process.poll() is None:
            # 释放测试工具自己的按键状态；进程只属于本次隔离验收。
            try:
                self.xd("keyup", "d", "a", "space", "shift", timeout=2)
                self.xd("mouseup", 3, timeout=2)
            except (OSError, subprocess.SubprocessError):
                pass
            self.process.terminate()
            try:
                self.process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=3)
        if self.log is not None:
            self.log.close()

    def __exit__(self, exc_type, exc, traceback):
        if exc_type is not None and self.box:
            try:
                self.record("failure")
            except Exception:
                pass
        self.close()
        return False

    def grab(self, region=None):
        if region is None:
            box = self.box
        else:
            x, y, _, _ = self.box
            box = (x + region[0], y + region[1], x + region[2], y + region[3])
        return ImageGrab.grab(bbox=box).convert("RGB")

    def record(self, name):
        self.grab().save(self.evidence / (name + ".png"))

    def click(self, point, repeat=1):
        x, y = map(round, point)
        self.xd("mousemove", "--window", self.wid, x, y,
                "click", "--repeat", repeat, "--delay", "0", 1)

    def move_right(self, seconds):
        self.xd("keydown", "d")
        time.sleep(seconds)
        self.xd("keyup", "d")

    def point_mask(self, region, color, radius, threshold):
        """只利用渲染颜色识别物体；不读取引擎状态、内存或调试接口。"""
        im = self.grab(region)
        diff = ImageChops.difference(im, Image.new("RGB", im.size, color))
        a, b, c = diff.split()
        delta = ImageChops.lighter(ImageChops.lighter(a, b), c)
        mask = delta.point(lambda value: 255 if value < 5 else 0)
        smooth = mask.filter(ImageFilter.BoxBlur(radius))
        high = smooth.getextrema()[1]
        if high < threshold:
            return None
        bounds = smooth.point(lambda value: 255 if value >= high - 1 else 0).getbbox()
        if bounds is None:
            return None
        x = (bounds[0] + bounds[2] - 1) / 2 + region[0]
        y = (bounds[1] + bounds[3] - 1) / 2 + region[1]
        return x, y, high

    def header(self):
        im = self.grab()
        return [im.getpixel((1140 + index * 22, 24)) for index in range(4)]

    def assert_room(self, index):
        expected = [COLOR_ACTIVE] * index + [COLOR_INACTIVE] * (4 - index)
        deadline = time.monotonic() + 2
        while time.monotonic() < deadline:
            if self.header() == expected:
                return
            time.sleep(0.03)
        require(False, f"Expected room progress indicator {index}/4")

    def room_complete(self):
        # 清场按钮仅在实际 room_cleared 后出现；最终报告仍需验证全部四房间。
        return has_bright_text(self.grab((976, 646, 1202, 680)))

    def wait_complete(self, limit=3):
        deadline = time.monotonic() + limit
        while time.monotonic() < deadline:
            if self.room_complete():
                return True
            time.sleep(0.06)
        return False

    def advance(self, index):
        require(self.wait_complete(), f"Room {index} did not clear")
        self.record(f"room-{index}-complete")
        self.click((1088, 663))
        time.sleep(0.25)
        if index < 4:
            self.assert_room(index + 1)
        else:
            require(self.header() != [COLOR_ACTIVE] * 4, "Final menu did not open")
        print(f"ROOM {index}/4 PASSED", flush=True)

    def training(self):
        self.move_right(0.5)
        time.sleep(0.3)
        self.xd("key", "space")
        time.sleep(1.1)
        # 同一输入批次冲击并锁定尚未移开的教学刚体。
        self.xd("mousemove", "--window", self.wid, 520, 520,
                "click", "--delay", 0, 1, "mousedown", 3)
        time.sleep(0.05)
        self.xd("mousemove", "--window", self.wid, 650, 370, "mouseup", 3)
        time.sleep(0.12)
        self.advance(1)

    def dynamic(self):
        # 窗口驱动采用墙钟时序，受宿主调度影响；保留失败证据，允许正常整房重试。
        for attempt in range(1, 4):
            if self.dynamic_attempt(attempt):
                self.advance(2)
                return
            self.record(f"room-2-attempt-{attempt}-failed")
            if attempt < 3:
                print(f"ROOM 2 ATTEMPT {attempt} failed; use normal Retry Room", flush=True)
                self.click((640, 663))
                time.sleep(0.08)
                self.click((640, 663))
                time.sleep(0.25)
                self.assert_room(2)
        require(False, "Room 2 did not clear within three normal attempts")

    def dynamic_attempt(self, attempt):
        self.move_right(0.5)
        time.sleep(0.3)
        self.click((690, 584), repeat=2)
        time.sleep(0.5)
        self.record(f"room-2-attempt-{attempt}-first-hit")
        self.move_right(0.59)
        time.sleep(0.15)
        if not self.room_complete():
            point = self.point_mask((50, 270, 1278, 601), COLOR_GOLD, 11, 16)
            require(point is not None, "Moving standard mass not found")
            print(f"MASS TARGET {round(point[0])}, {round(point[1])}", flush=True)
            self.click(point[:2], repeat=2)
            time.sleep(1.5)
        return self.wait_complete(1.5)

    def relay(self):
        self.click((350, 575), repeat=2)
        time.sleep(1.1)
        self.advance(3)

    def combined(self):
        self.move_right(0.5)
        time.sleep(0.3)
        self.click((510, 584), repeat=2)
        time.sleep(0.59)
        self.move_right(1.08)
        time.sleep(0.1)
        deadline = time.monotonic() + 12
        # 连续屏幕样本区分守卫装饰和真实飞行弹体，补偿截图及物理步延迟。
        previous = None
        attempt = 0
        while time.monotonic() < deadline:
            if self.room_complete():
                self.advance(4)
                return
            start = time.monotonic()
            point = self.point_mask(SHOT_REGION, COLOR_SHOT, 4, 131)
            current = (*point[:2], start) if point else None
            if previous and current:
                lead = (0.024, 0.036, 0.016)[attempt % 3]
                aim = predict_shot(previous, current, time.monotonic(), lead)
                if aim:
                    attempt += 1
                    print(f"SHOT TRACK {attempt}: {previous[:2]} -> {current[:2]} "
                          f"click={aim} lead={lead:.3f}", flush=True)
                    self.xd("mousemove", "--window", self.wid, *aim, "mousedown", 3)
                    time.sleep(0.05)
                    self.record(f"room-4-shot-{attempt:02d}-hold")
                    self.xd("mousemove", "--window", self.wid, 1060, 450, "mouseup", 3)
                    time.sleep(0.18)
                    self.record(f"room-4-shot-{attempt:02d}-release")
                    previous = None
                    continue
            if current and (previous is None or current[:2] != previous[:2]):
                previous = current
            elif not current or (previous and start - previous[2] > 0.100):
                previous = None
            time.sleep(0.012)
        require(False, "Combined room not cleared by actual shot reflection")

    def save_report(self, manifest):
        self.record("completed-menu")
        report_dir = self.runtime / "user-data"
        require(not list(report_dir.rglob("playtest_reports/*.json")), "Unexpected automatic report")
        self.click((760, 660))
        time.sleep(0.3)
        self.record("report-before-save")
        self.click((750, 572))
        deadline = time.monotonic() + 3
        files = []
        while time.monotonic() < deadline:
            files = list(report_dir.rglob("playtest_reports/*.json"))
            if files:
                break
            time.sleep(0.05)
        require(len(files) == 1, f"Expected exactly one explicitly saved report, got {len(files)}")
        report = read_json(files[0])
        summary = verify_report(report, manifest, "linux")
        require(report["selection"] == [0, 0, 0, 0] and 0 <= report["retries"] <= 2
                and report["rooms"][1]["retries"] == report["retries"], "Unexpected trial loadout/retries")
        require(report["rooms"][0]["energy"] < 100 and report["rooms"][3]["energy"] < 100,
                "Teaching and final room must contain actual paid redirects")
        require(report["rooms"][2]["chain"] >= 2 and report["rooms"][3]["chain"] >= 1,
                "Missing physical contact evidence")
        require(self.process.poll() is None, "Game exited before report validation")
        self.record("report-saved")
        shutil.copy2(files[0], self.evidence / "trial-report.json")
        return summary

    def run_trial(self, manifest):
        self.record("loadout-menu")
        self.click((1115, 656))
        time.sleep(0.2)
        self.assert_room(1)
        self.training()
        self.dynamic()
        self.relay()
        self.combined()
        return self.save_report(manifest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-dir", required=True, type=Path)
    parser.add_argument("--evidence", required=True, type=Path)
    args = parser.parse_args()
    require(sys.platform.startswith("linux") and os.environ.get("DISPLAY"), "Linux X11 display required")
    require(shutil.which("xdotool") and shutil.which("xwininfo"), "xdotool and xwininfo required")
    build = args.build_dir.resolve()
    manifest = read_json(build / "manifest.json")
    artifact = next((row for row in manifest["artifacts"] if row["target"] == "linux"), None)
    require(artifact is not None, "Linux artifact missing")
    filename = artifact["file"]
    require(Path(filename).name == filename, "Invalid artifact filename")
    package = build / filename
    with package.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    require(digest == artifact["sha256"] and package.stat().st_size == artifact["bytes"],
            "Linux archive SHA-256/size mismatch")
    evidence = args.evidence.resolve()
    evidence.mkdir(parents=True, exist_ok=False)
    try:
        with tempfile.TemporaryDirectory(prefix="vector-playtest-") as temporary:
            runtime = Path(temporary)
            with tarfile.open(package) as archive:
                expected = {"VectorShift.x86_64", "VectorShift.pck", "LICENSE.txt",
                            "GODOT-NOTICES.txt", "PLAYTEST.txt"}
                members = archive.getmembers()
                require({item.name for item in members} == expected and len(members) == len(expected)
                        and all(item.isfile() for item in members), "Unexpected Linux archive entries")
                archive.extractall(runtime, filter="data")
            with TrialWindow(runtime, evidence) as trial:
                summary = trial.run_trial(manifest)
        log = (evidence / "runtime.log").read_text(encoding="utf-8", errors="replace")
        require(not re.search(r"(?m)^(SCRIPT ERROR|ERROR:|Parse Error)", log), "Runtime log contains errors")
        summary.update({"result": "pass", "input": "X11 keyboard/mouse + screen observations",
                        "artifact_sha256": digest, "qualification": "automated_exported_linux_trial_not_human"})
        (evidence / "verification.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
        print(json.dumps(summary, indent=2), flush=True)
    except Exception as error:
        (evidence / "failure.txt").write_text(str(error) + "\n", encoding="utf-8")
        raise


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError, subprocess.SubprocessError) as error:
        print(f"EXPORTED TRIAL FAILED: {error}", file=sys.stderr)
        sys.exit(1)
