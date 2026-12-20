"""Generate the current code inventory and literal-reference migration evidence."""
from pathlib import Path
import argparse
import csv
import json
import re

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = {
    "TestItemDefs": ("Scripts/Kitchen/TestItemDefs.gd", "ItemDefinitions", "high"),
    "TestCooker": ("Scripts/Kitchen/TestCooker.gd", "CookingStation", "high"),
    "TestTable": ("Scripts/Kitchen/TestTable.gd", "PrepTable", "high"),
    "TestServingCounter": ("Scripts/Orders/TestServingCounter.gd", "ServingCounter", "high"),
    "FixedBarrelBlocker": ("Scripts/Restaurant/FixedBarrelBlocker.gd", "DrinkBarrel", "medium"),
    "PrototypeMap": ("Scripts/Core/PrototypeMap.gd", "WorldMap", "high"),
    "ItemPushDebug": ("Scripts/Player/ItemPushDebug.gd", "ItemPushDebug", "keep"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", default="Docs/当前代码清单")
    args = parser.parse_args()
    output = ROOT / args.out
    output.mkdir(parents=True, exist_ok=True)
    manifest = json.loads((ROOT / "tools/regression_suites.json").read_text(encoding="utf-8"))
    maintained = {row["suite"]: row["category"] for row in manifest}
    files = []
    for directory, suffix in (("Scripts", ".gd"), ("Scenes", ".tscn"), ("tools", ".gd")):
        files.extend(sorted((ROOT / directory).rglob(f"*{suffix}")))
    sources = {path.relative_to(ROOT).as_posix(): path.read_text(encoding="utf-8-sig") for path in files}
    inventory = []
    for path, source in sources.items():
        kind = "runtime" if path.startswith("Scripts/") else "scene" if path.startswith("Scenes/") else "tool"
        base = re.search(r"^extends\s+([^\r\n]+)", source, re.MULTILINE)
        class_name = re.search(r"^class_name\s+(\w+)", source, re.MULTILINE)
        stem = Path(path).stem
        inventory.append({
            "path": path, "kind": kind,
            "module": path.split("/")[1] if kind == "runtime" else kind,
            "extends": base.group(1) if base else "",
            "class_name": class_name.group(1) if class_name else "",
            "regression": "maintained" if kind == "tool" and stem in maintained else
                          "specialist" if kind == "tool" and stem.startswith("validate_") else "",
            "category": maintained.get(stem, "") if kind == "tool" else "",
        })
    with (output / "code_inventory.tsv").open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(inventory[0]), delimiter="\t", lineterminator="\n")
        writer.writeheader()
        writer.writerows({key: value or "-" for key, value in row.items()} for row in inventory)
    migrations = []
    for symbol, (path, target, risk) in MIGRATIONS.items():
        target_path = str(Path(path).with_name(target + ".gd")).replace("\\", "/")
        current_path = target_path if (ROOT / target_path).is_file() else path
        current_symbol = target if current_path == target_path else symbol
        references = []
        for source_path, source in sources.items():
            lines = [number for number, line in enumerate(source.splitlines(), 1) if current_symbol in line]
            if lines:
                references.append({"path": source_path, "lines": lines, "definition": source_path == current_path})
        counts = {key: sum(row["path"].startswith(directory + "/") for row in references)
                  for key, directory in (("runtime", "Scripts"), ("scenes", "Scenes"), ("tools", "tools"))}
        migrations.append({"symbol": symbol, "path": path, "target": target, "risk": risk,
                           "status": "retained" if risk == "keep" else "renamed" if current_path != path else "pending",
                           "current_symbol": current_symbol, "current_path": current_path,
                           "counts": counts, "references": references})
    summary = {
        "scope": "Literal, case-sensitive symbol matches in Scripts/**/*.gd, Scenes/**/*.tscn and tools/**/*.gd; includes defining files; excludes docs and caches.",
        "runtime_scripts": sum(row["kind"] == "runtime" for row in inventory),
        "scenes": sum(row["kind"] == "scene" for row in inventory),
        "validation_scripts": sum(Path(row["path"]).stem.startswith("validate_") and row["kind"] == "tool" for row in inventory),
        "maintained_suites": manifest,
        "migrations": migrations,
    }
    (output / "naming_references.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"INVENTORY: {summary['runtime_scripts']} runtime scripts, {summary['scenes']} scenes, "
          f"{summary['validation_scripts']} validation scripts; {len(manifest)} maintained suites")
    for row in migrations:
        print(f"{row['symbol']} -> {row['current_symbol']} [{row['status']}]: {row['counts']}")


if __name__ == "__main__":
    main()
