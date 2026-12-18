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
    "audit_resources", "validate_normal_demo_entry",
    "validate_banquet_and_popular", "validate_boss_patience_rewards",
    "validate_proc_orders_and_tables", "validate_automatic_water", "validate_playtest_bugfixes",
    "validate_assembly_bays", "validate_boss_assembly_revision", "validate_assembly_plate_storage",
    "validate_fourth_batch_kitchen", "validate_tutorial_all_lessons_input", "validate_tutorial_continuity",
    "validate_audio", "validate_facility_purchase_service", "validate_bottom_row_facility_placement",
    "validate_service_iteration", "validate_fifth_batch_bindings", "validate_service_difficulty_revision",
    "validate_conveyor_auto_feed", "validate_facility_item_inputs", "validate_dish_presentation",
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
    parser.add_argument("--out", default="_artifact_work/regressions")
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
