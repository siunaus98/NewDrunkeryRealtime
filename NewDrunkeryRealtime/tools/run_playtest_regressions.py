"""Run scene integration regressions with timeouts and log-level failure checks."""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import argparse
import json
import re
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
SUITES = [
    "validate_item_boundaries_and_wall_slide",
    "validate_conveyor_routes", "validate_conveyor_loops", "validate_conveyor_auto_feed", "validate_conveyor_serving", "validate_facility_item_inputs",
    "validate_facility_reveal_and_preview",
    "validate_adversarial_playthrough", "validate_real_run_playthrough", "validate_tutorial_input_playthrough",
    "validate_tutorial", "validate_downed_forage_and_day_length",
    "validate_customer_orders", "validate_customer_queue", "validate_service_iteration", "validate_service_closing", "validate_ui_readability",
    "validate_facility_carry_lifecycle", "validate_facility_placement_safety",
    "validate_facility_walk_inset", "validate_facility_above_interaction",
    "validate_plate_station_focus", "validate_plate_workflow", "validate_pickup_commit",
    "validate_assembly_maturity", "validate_assembly_bays", "validate_assembly_plate_storage", "validate_facilities",
    "validate_menu_release_and_settlement", "validate_shop_scroll", "validate_npc_spawn_safety",
    "validate_order_flow", "validate_order_target_sync", "validate_serving_counter_layout",
    "validate_scarab_targets", "validate_scarab_target_lifecycle", "validate_scarab_escape_unblocking",
    "validate_hare_contact_and_order_hud", "validate_contact_push", "validate_boss_combat_movement",
    "validate_fifth_batch_facilities_and_shop",
    "validate_boss_geometry", "validate_readiness_cards", "validate_all_boss_encounters",
    "validate_mechanism_bosses", "validate_boss_mechanism_shutdown",
    "validate_boss_kitchen_pressure", "validate_boss_balance_and_quicksand",
    "validate_small_skill_variants", "validate_ultimate_energy", "validate_skill_upgrades",
    "validate_normal_demo_entry", "validate_night_events", "validate_night_modifiers",
    "validate_monitor_boss", "validate_monitor_dual_heads", "validate_monitor_feeding",
    "validate_monitor_saliva", "validate_scorpion_skills", "validate_boss_storm_revision",
    "validate_quicksand_mechanism", "validate_wind_sand_mechanism",
    "validate_scarab_loot_recovery", "validate_heavy_attack_windup",
]


def run_suite(godot, name, output, timeout):
    started = time.monotonic()
    log = output / f"{name}.log"
    command = [godot, "--headless", "--path", str(ROOT), "--log-file", str(log),
               "--script", f"tools/{name}.gd"]
    try:
        result = subprocess.run(command, cwd=ROOT, capture_output=True, timeout=timeout)
        text = result.stdout.decode("utf-8", errors="replace") + result.stderr.decode("utf-8", errors="replace")
        code = result.returncode
    except subprocess.TimeoutExpired as exc:
        text = (exc.stdout or b"").decode("utf-8", errors="replace") + (exc.stderr or b"").decode("utf-8", errors="replace")
        code = "timeout"
    log.write_text(text, encoding="utf-8")
    errors = [line for line in text.splitlines() if re.search(r"(?:SCRIPT ERROR:|ERROR:|FAIL:)", line)]
    cleanup = [line for line in errors if "resources still in use at exit" in line]
    functional = [line for line in errors if line not in cleanup]
    row = {"suite": name, "passed": code == 0 and not functional, "exit_code": code,
           "seconds": round(time.monotonic() - started, 2), "errors": functional,
           "cleanup_warnings": cleanup, "log": str(log)}
    print(json.dumps(row, ensure_ascii=False), flush=True)
    return row


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=r"D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe")
    parser.add_argument("--suites", nargs="*", default=SUITES)
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--timeout", type=int, default=180)
    parser.add_argument("--out", default="_artifact_work/playtest_2026-11-26/baseline")
    args = parser.parse_args()
    output = ROOT / args.out
    output.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        tasks = [pool.submit(run_suite, args.godot, name, output, args.timeout) for name in args.suites]
        rows = [future.result() for future in as_completed(tasks)]
    rows.sort(key=lambda row: row["suite"])
    report = {"suites": rows, "passed": sum(row["passed"] for row in rows), "total": len(rows)}
    (output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"PLAYTEST REGRESSIONS: {report['passed']}/{report['total']} passed", flush=True)
    return int(report["passed"] != report["total"])


if __name__ == "__main__":
    raise SystemExit(main())
