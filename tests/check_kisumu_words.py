#!/usr/bin/env python3
"""Engine-free validator for data/story/kisumu/ missions 2 to 6 (KISUMU_FORMAT.md)."""

import json
import sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIR = ROOT / "data" / "story" / "kisumu"
FILES = [
    "polite_knock.json",
    "not_too_fast.json",
    "the_bag.json",
    "six_oclock_note.json",
    "brass_water.json",
]
ALLOWED_KINDS = {"go", "talk", "carry", "ride_with", "follow", "catch", "wait", "end", "branch"}
MAX_GOAL = 60
MAX_LINE = 90
MAX_ANSWER = 45


def validate_mission(path: Path) -> tuple[list[str], set[str], set[str], set[str]]:
    errors: list[str] = []
    places: set[str] = set()
    people: set[str] = set()
    remembered: set[str] = set()

    raw = path.read_text(encoding="utf-8")
    if "Atieno" in raw:
        errors.append(f"{path.name}: seller must be Mama Akinyi everywhere, found 'Atieno'")
    data = json.loads(raw)
    for key in ("id", "title", "needs", "pay", "start", "steps"):
        if key not in data:
            errors.append(f"{path.name}: missing top-level key '{key}'")
            return errors, places, people, remembered

    steps: dict = data["steps"]
    start: str = data["start"]
    if start not in steps:
        errors.append(f"{path.name}: start step '{start}' missing")
        return errors, places, people, remembered

    won = 0
    lost = 0
    for sid, step in steps.items():
        kind = step.get("kind")
        if kind not in ALLOWED_KINDS:
            errors.append(f"{path.name}:{sid}: invalid kind '{kind}'")
        if "goal" in step and len(step["goal"]) > MAX_GOAL:
            errors.append(f"{path.name}:{sid}: goal {len(step['goal'])} > {MAX_GOAL}: {step['goal']}")
        for idx, line in enumerate(step.get("lines", [])):
            if not isinstance(line, list) or len(line) not in (2, 3):
                errors.append(f"{path.name}:{sid}: line[{idx}] must be [who, text] or [who, text, needs]")
                continue
            if len(line) == 3 and not isinstance(line[2], dict):
                errors.append(f"{path.name}:{sid}: line[{idx}] needs must be an object")
            people.add(str(line[0]))
            if len(line[1]) > MAX_LINE:
                errors.append(f"{path.name}:{sid}: line[{idx}] {len(line[1])} > {MAX_LINE}: {line[1]}")
        if "who" in step:
            people.add(str(step["who"]))
        if "at" in step:
            places.add(str(step["at"]))
        if "from" in step:
            places.add(str(step["from"]))
        for p in step.get("route", []):
            places.add(str(p))

        for target_key in ("next", "lose"):
            if target_key in step and step[target_key] not in steps:
                errors.append(f"{path.name}:{sid}: {target_key} '{step[target_key]}' does not exist")
        if "gentle" in step:
            g = step["gentle"]
            if not isinstance(g, dict) or "least" not in g or g.get("else") not in steps:
                errors.append(f"{path.name}:{sid}: invalid gentle block")
        if kind == "branch":
            for widx, way in enumerate(step.get("ways", [])):
                if not isinstance(way, dict) or not isinstance(way.get("needs"), dict) or way.get("next") not in steps:
                    errors.append(f"{path.name}:{sid}: invalid branch way[{widx}]")
        for aidx, ans in enumerate(step.get("answers", [])):
            say = ans.get("say", "")
            if len(say) > MAX_ANSWER:
                errors.append(f"{path.name}:{sid}: answer[{aidx}] {len(say)} > {MAX_ANSWER}: {say}")
            if ans.get("next") not in steps:
                errors.append(f"{path.name}:{sid}: answer[{aidx}] next '{ans.get('next')}' missing")
            if isinstance(ans.get("remember"), dict):
                remembered.update(ans["remember"].keys())
        if kind == "end":
            if step.get("result") == "won":
                won += 1
            elif step.get("result") == "lost":
                lost += 1
            else:
                errors.append(f"{path.name}:{sid}: end result must be 'won' or 'lost'")

    if won == 0:
        errors.append(f"{path.name}: no 'won' end step")
    if lost == 0:
        errors.append(f"{path.name}: no 'lost' end step")

    # Reachability BFS from start.
    seen: set[str] = set()
    q: deque[str] = deque([start])
    while q:
        cur = q.popleft()
        if cur in seen or cur not in steps:
            continue
        seen.add(cur)
        st = steps[cur]
        for target_key in ("next", "lose"):
            if target_key in st:
                q.append(st[target_key])
        if isinstance(st.get("gentle"), dict) and "else" in st["gentle"]:
            q.append(st["gentle"]["else"])
        for way in st.get("ways", []):
            if "next" in way:
                q.append(way["next"])
        for ans in st.get("answers", []):
            if "next" in ans:
                q.append(ans["next"])
    unreachable = sorted(set(steps.keys()) - seen)
    if unreachable:
        errors.append(f"{path.name}: unreachable steps: {unreachable}")

    return errors, places, people, remembered


def main() -> int:
    all_errors: list[str] = []
    all_places: set[str] = set()
    all_people: set[str] = set()
    all_rem: set[str] = set()

    for fname in FILES:
        errs, places, people, rem = validate_mission(DIR / fname)
        all_errors.extend(errs)
        all_places.update(places)
        all_people.update(people)
        all_rem.update(rem)

    if all_errors:
        for e in all_errors:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1

    print(f"OK: {len(FILES)} missions valid")
    print(f"PLACES: {', '.join(sorted(all_places))}")
    print(f"PEOPLE: {', '.join(sorted(all_people))}")
    print(f"REMEMBERED: {', '.join(sorted(all_rem))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
