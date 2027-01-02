"""Build app/seed_data/c1_rooms.json from the mobile app's floor plans.

The mobile app (mobile-app/lib/booking/*_floor.dart) is the source of room
numbers, so backend and app use the same room codes, e.g. "C1.2.233L".
The bookable flag follows mobile-app/lib/booking/booking_policy.dart.

Run from the repository root after the floor plans change:
    python backend/scripts/extract_rooms.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PLANS = ROOT / "mobile-app" / "lib" / "booking"
OUT = ROOT / "backend" / "app" / "seed_data" / "c1_rooms.json"
FILES = {1: "first_floor.dart", 2: "second_floor.dart", 3: "third_floor.dart"}

SECTION = re.compile(r"_wing\('(C1\.\d)',\s*(\d)|^\s*'(C1\.\d)':\s*\[", re.M)
SINGLE = re.compile(r"_r\('([^']+)'")
COLUMN = re.compile(r"_officeColumn\(\s*\[[^\]]*\],\s*\[([^\]]*)\]")


def rooms_in(text: str, floor: int):
    marks = list(SECTION.finditer(text))
    for i, mark in enumerate(marks):
        section = mark.group(1) or mark.group(3)
        plan_floor = int(mark.group(2)) if mark.group(2) else floor
        block = text[mark.end(): marks[i + 1].start() if i + 1 < len(marks) else len(text)]
        numbers = SINGLE.findall(block)
        for column in COLUMN.findall(block):
            numbers += re.findall(r"'([^']+)'", column)
        for number in numbers:
            yield section, plan_floor, number


def students_can_book(section: str, floor: int, number: str) -> bool:
    """Same rules as canStudentsBook() in booking_policy.dart."""
    n = int(number[:3])
    if floor == 1:
        return section == "C1.2" and number in {"121K", "122K", "123K", "124K"}
    if (section, floor) == ("C1.1", 2):
        return (n < 261 or n > 273) and number != "221P" and n not in {229, 230, 246, 248, 250}
    if (section, floor) == ("C1.2", 2):
        return n not in {254, 255}
    if (section, floor) == ("C1.3", 2):
        return n < 249 or n > 263
    if (section, floor) == ("C1.1", 3):
        return (n < 320 or n > 338) and n != 342
    if (section, floor) == ("C1.3", 3):
        return n < 337 or n > 360
    return False  # C1.2 floor 3 is the staff area


def main() -> None:
    rooms: dict[str, dict] = {}
    for floor, name in FILES.items():
        for section, plan_floor, number in rooms_in((PLANS / name).read_text(encoding="utf-8"), floor):
            code = f"{section}.{number}"
            rooms.setdefault(code, {
                "code": code,
                "section": section,
                "floor": plan_floor,
                "number": number,
                "bookable": students_can_book(section, plan_floor, number),
            })
    data = sorted(rooms.values(), key=lambda r: (r["floor"], r["section"], r["number"]))
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    bookable = sum(r["bookable"] for r in data)
    print(f"{len(data)} rooms, {bookable} bookable -> {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
