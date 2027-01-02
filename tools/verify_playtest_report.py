#!/usr/bin/env python3
"""校验玩家明确保存的试玩报告与本地构建清单；不联网、不修改报告。"""
import argparse
import json
import math
import re
import sys
from pathlib import Path

ROOM_NAMES = ("MOTION & REDIRECT", "DYNAMIC COMBAT", "MOMENTUM RELAY", "COMBINED TRIAL")
PLATFORMS = {"linux": "Linux", "windows": "Windows", "macos": "macOS"}
FREIGHT_ENCOUNTERS = (
    ("standard", "DISPATCH / FREIGHT LINE"),
    ("brake_field", "DISPATCH / BRAKE FIELD"),
    ("mixed_patrol", "DISPATCH / MIXED PATROL"),
    ("mixed_brake", "DISPATCH / MIXED PATROL + BRAKE"),
)
STATION_BRANCHES = {
    "relay": "RELAY SERVICE BAY",
    "rebound": "ELASTIC RETURN BAY",
    "calibration": "BRAKE CALIBRATION BAY",
    "crossfeed": "CROSSFEED BAY",
}
STATION_UPGRADES = ("impulse", "range", "capacity", "efficiency")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def number(data, key, minimum=0.0, maximum=math.inf):
    value = data.get(key)
    require(type(value) in (int, float) and math.isfinite(value), f"Invalid numeric field: {key}")
    require(minimum <= value <= maximum, f"Out of range: {key}={value}")
    return float(value)


def integer(data, key, minimum=0, maximum=math.inf):
    value = number(data, key, minimum, maximum)
    require(value.is_integer(), f"Not an integer: {key}")
    return int(value)


def read_json(path):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    require(isinstance(data, dict), f"Expected JSON object: {path}")
    return data


def driver_limits(stats):
    """读取游戏实际写入的装配参数和资源上限。"""
    require(isinstance(stats, dict), "Missing driver snapshot")
    for key in ("impulse_strength", "max_distance", "max_mass", "redirect_cost_scale"):
        number(stats, key, 0.001)
    number(stats, "reaction_refund_ratio", 0.0, 0.5)
    number(stats, "reserve_rate")
    return number(stats, "max_energy", 1.0), number(stats, "reserve_energy")


def station_rooms(report, starting_capacity, reserve_limit):
    """核对装配站路线和强化，给每个工段匹配对应的资源上限。"""
    seed = integer(report, "seed", 0, 2147483647)
    route = report.get("dispatch_route")
    require(route in ("freight", *STATION_BRANCHES), "Invalid station route")
    if route == "freight":
        encounter, dispatch_name = FREIGHT_ENCOUNTERS[seed % len(FREIGHT_ENCOUNTERS)]
    else:
        encounter, dispatch_name = None, STATION_BRANCHES[route]
    require("freight_encounter" in report and report["freight_encounter"] == encounter,
            "Unexpected freight encounter for route and seed")
    upgrades = report.get("upgrades")
    require(isinstance(upgrades, list) and len(upgrades) == 2 and upgrades[0] != upgrades[1]
            and all(upgrade in STATION_UPGRADES for upgrade in upgrades), "Invalid station upgrades")
    require(report.get("contract") in ("disabled", "fulfilled", "failed"), "Invalid overload status")
    require(type(report.get("progress_saved")) is bool, "Invalid station progress save status")
    final_capacity, final_reserve = driver_limits(report.get("final_driver"))
    # 容量强化在生效的工段增加 40，所有局内强化均不增加房间储备。
    second_capacity = starting_capacity + (40 if upgrades[0] == "capacity" else 0)
    expected_final = second_capacity + (40 if upgrades[1] == "capacity" else 0)
    require(abs(expected_final - final_capacity) <= 0.001, "Final station capacity mismatch")
    require(abs(reserve_limit - final_reserve) <= 0.001, "Final station reserve mismatch")
    return ("RECEIVING / POWER FEED", dispatch_name, "GANTRY CONTROL"), (
        starting_capacity, second_capacity, expected_final
    )


def verify_report(report, manifest, target):
    """验证完成报告的结构、构建身份与资源/时间边界，不冒充真人试玩。"""
    require(target in PLATFORMS, "Unknown target platform")
    require(manifest.get("schema") == 1 and manifest.get("private_playtest") is True,
            "Expected a private playtest build manifest")
    require(any(isinstance(row, dict) and row.get("target") == target
                for row in manifest.get("artifacts", [])), "Target missing from manifest")
    for key in ("source_commit", "source_tree"):
        require(isinstance(manifest.get(key), str) and re.fullmatch(r"[0-9a-f]{40}", manifest[key]),
                f"Invalid manifest identity: {key}")
    require(report.get("schema") == 1 and report.get("game") == "Vector Shift",
            "Unknown report schema/game")
    require(report.get("platform") == PLATFORMS[target], "Report platform mismatch")
    require(report.get("version") == manifest.get("version"), "Game version mismatch")
    identity = report.get("build")
    require(isinstance(identity, dict) and identity.get("schema") == 1, "Missing build identity")
    for key in ("source_commit", "source_tree", "version", "engine"):
        require(identity.get(key) == manifest.get(key), f"Build identity mismatch: {key}")
    # 导出模板的 Engine.get_version_info().string 与编辑器 --version 格式不同。
    engine = report.get("engine", "")
    require(isinstance(engine, str) and re.match(r"^4\.7\.2(?:[-.]|$)", engine),
            "Runtime engine version mismatch")
    selection = report.get("selection")
    require(isinstance(selection, list) and len(selection) == 4 and
            all(type(value) is int and 0 <= value <= limit
                for value, limit in zip(selection, (1, 2, 1, 2))),
            "Invalid equipment selection")
    # 仅校验目录 ID，不在验收工具中复制数值计算或更改游戏装备参数。
    slots = (
        ("", "drive_amplifier"), ("", "precision_lens", "mass_coupler"),
        ("", "kinetic_reclaimer"), ("", "expanded_cell", "reserve_cell"),
    )
    expected_ids = [slots[i][value] for i, value in enumerate(selection) if value]
    require(report.get("module_ids") == expected_ids, "Module IDs do not match original selection")
    starting_capacity, reserve_limit = driver_limits(report.get("driver"))
    is_station = report.get("kind") == "station"
    require(is_station or "kind" not in report, "Unknown report kind")
    rows = report.get("rooms")
    if is_station:
        require(isinstance(rows, list) and len(rows) == 3, "Report is not a completed three-bay station run")
        room_names, capacities = station_rooms(report, starting_capacity, reserve_limit)
    else:
        require(isinstance(rows, list) and len(rows) == 4, "Report is not a completed four-room trial")
        room_names, capacities = ROOM_NAMES, (starting_capacity,) * len(ROOM_NAMES)
    seconds = number(report, "simulation_seconds", 0.001)
    wall = number(report, "wall_seconds", 0.0)
    paused = number(report, "paused_wall_seconds", 0.0, wall + 0.001)
    retries = integer(report, "retries")
    elapsed_sum = 0.0
    retry_sum = 0
    for index, (row, name, capacity) in enumerate(zip(rows, room_names, capacities)):
        require(isinstance(row, dict) and row.get("room") == index + 1 and row.get("name") == name,
                f"Invalid room sequence: {index + 1}")
        elapsed_sum += number(row, "seconds", 0.001)
        retry_sum += integer(row, "retries")
        number(row, "hull", 0.001, 100.001)
        require(abs(number(row, "capacity", 1.0) - capacity) <= 0.001, "Room capacity mismatch")
        number(row, "energy", -0.001, capacity + 0.001)
        number(row, "reserve", -0.001, reserve_limit + 0.001)
        integer(row, "chain")
    require(abs(elapsed_sum - seconds) <= 0.001 and retry_sum == retries, "Room totals mismatch")
    if is_station and report["contract"] == "fulfilled":
        require(rows[1]["retries"] == 0 and abs(rows[1]["hull"] - 100.0) <= 0.001,
                "Fulfilled overload contract requires an undamaged dispatch without retries")
    result = {
        "source_commit": identity["source_commit"], "source_tree": identity["source_tree"],
        "target": target, "selection": selection, "rooms": len(rows),
        "simulation_seconds": seconds, "wall_seconds": wall, "paused_wall_seconds": paused,
        "retries": retries, "minimum_departure_hull": min(row["hull"] for row in rows),
        "minimum_departure_energy": min(row["energy"] for row in rows),
        "qualification": "structural_and_build_identity_only",
    }
    if is_station:
        for key in ("kind", "seed", "dispatch_route", "freight_encounter", "upgrades", "contract", "progress_saved"):
            result[key] = report[key]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--target", choices=PLATFORMS, required=True)
    args = parser.parse_args()
    result = verify_report(read_json(args.report), read_json(args.manifest), args.target)
    print(json.dumps(result, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except (OSError, TypeError, ValueError, KeyError, AttributeError) as error:
        print(f"REPORT CHECK FAILED: {error}", file=sys.stderr)
        sys.exit(1)
