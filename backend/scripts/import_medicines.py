"""Load the Indian medicine dataset from Kaggle into the medicine_catalog table.

Datasets (free Kaggle account needed to download):
  1. "A-Z Medicine Dataset of India" -> A_Z_medicines_dataset_of_India.csv
     columns: name, manufacturer_name, type, pack_size_label, short_composition1, short_composition2,
     Is_discontinued, ...
  2. (optional) "250k Medicines Usage, Side Effects and Substitutes" -> medicine_dataset.csv
     columns: name, use0..use4, sideEffect0..sideEffect41, ...

Usage, from the backend folder with backend/.env filled in:
  .venv\\Scripts\\python -m scripts.import_medicines path\\to\\A_Z_medicines_dataset_of_India.csv
  .venv\\Scripts\\python -m scripts.import_medicines az.csv --usage medicine_dataset.csv
  add --replace to empty the table first, --limit 1000 for a quick trial.
"""
from __future__ import annotations

import argparse
import csv
import os
import sys
from collections.abc import Iterable, Iterator

BATCH = 1000


def _get(row: dict, *names: str) -> str:
    """First non-empty value among column names, matched case-insensitively."""
    lowered = {k.strip().lower(): v for k, v in row.items() if k}
    for n in names:
        v = lowered.get(n.lower())
        if v and v.strip():
            return v.strip()
    return ""


def _joined(row: dict, prefix: str, count: int) -> str:
    parts = [_get(row, f"{prefix}{i}") for i in range(count)]
    seen, out = set(), []
    for p in parts:
        if p and p.lower() not in seen:
            seen.add(p.lower())
            out.append(p)
    return ", ".join(out)


def usage_index(rows: Iterable[dict]) -> dict[str, tuple[str, str]]:
    """name (lower case) -> (uses, side effects) from the usage dataset."""
    index = {}
    for row in rows:
        name = _get(row, "name").lower()
        if name:
            index[name] = (_joined(row, "use", 5), _joined(row, "sideEffect", 42))
    return index


def catalog_rows(rows: Iterable[dict], usage: dict[str, tuple[str, str]] | None = None) -> Iterator[dict]:
    """Map dataset rows to medicine_catalog rows; skips discontinued and nameless products."""
    usage = usage or {}
    seen = set()
    for row in rows:
        name = _get(row, "name")
        if not name or _get(row, "Is_discontinued").upper() == "TRUE":
            continue
        key = name.lower()
        if key in seen:
            continue
        seen.add(key)
        composition = " + ".join(filter(None, (_get(row, "short_composition1"), _get(row, "short_composition2"))))
        uses, side_effects = usage.get(key, ("", ""))
        yield {
            "name": name[:200],
            "composition": composition or _get(row, "composition", "salt_composition") or None,
            "manufacturer": _get(row, "manufacturer_name", "manufacturer") or None,
            "pack_size": _get(row, "pack_size_label", "pack_size") or None,
            "type": _get(row, "type") or None,
            "uses": uses or _get(row, "uses") or None,
            "side_effects": side_effects or _get(row, "side_effects") or None,
        }


def _batches(items: Iterable[dict], size: int) -> Iterator[list[dict]]:
    batch = []
    for item in items:
        batch.append(item)
        if len(batch) == size:
            yield batch
            batch = []
    if batch:
        yield batch


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("csv_path")
    parser.add_argument("--usage", help="optional usage/side-effects CSV")
    parser.add_argument("--replace", action="store_true", help="delete existing catalogue rows first")
    parser.add_argument("--limit", type=int, default=0)
    args = parser.parse_args(argv)

    from dotenv import load_dotenv
    from supabase import create_client

    load_dotenv()
    url, key = os.getenv("SUPABASE_URL"), os.getenv("SUPABASE_SECRET_KEY")
    if not url or not key:
        print("Fill SUPABASE_URL and SUPABASE_SECRET_KEY in backend/.env first.", file=sys.stderr)
        return 1
    db = create_client(url, key)

    usage = None
    if args.usage:
        with open(args.usage, encoding="utf-8", errors="replace", newline="") as f:
            usage = usage_index(csv.DictReader(f))
        print(f"usage data for {len(usage):,} products")

    if args.replace:
        db.table("medicine_catalog").delete().gte("id", 0).execute()
        print("emptied medicine_catalog")

    total = 0
    with open(args.csv_path, encoding="utf-8", errors="replace", newline="") as f:
        rows = catalog_rows(csv.DictReader(f), usage)
        for batch in _batches(rows, BATCH):
            if args.limit:
                batch = batch[: args.limit - total]
            if not batch:
                break
            db.table("medicine_catalog").insert(batch).execute()
            total += len(batch)
            print(f"\r{total:,} imported", end="", flush=True)
            if args.limit and total >= args.limit:
                break
    print(f"\ndone: {total:,} products")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
