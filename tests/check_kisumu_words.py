#!/usr/bin/env python3
"""Validate all Kisumu chapter JSON files against KISUMU_FORMAT.md and ChapterData rules."""

from collections import deque
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data" / "story" / "kisumu"
KINDS = {"go", "talk", "carry", "ride_with", "follow", "catch", "wait", "branch", "end"}
BY = {"foot", "bike", "boat", "any"}
HOURS = {"day", "dusk", "night"}
EVERY_STEP = {"kind", "goal", "limit_s", "lose", "lines", "save"}
NEEDED = {
    "go": {"at", "within", "by", "next"},
    "talk": {"who"},
    "carry": {"what", "from", "at", "within", "next"},
    "ride_with": {"who", "at", "least", "next"},
    "follow": {"who", "near", "far", "route", "lost_s", "next"},
    "catch": {"who", "within", "next"},
    "wait": {"next"},
    "branch": {"ways", "next"},
    "end": {"result"},
}
MAY = {"go": {"gentle"}, "talk": {"answers", "next"}, "ride_with": {"within"}, "wait": {"hour", "seconds"}}


def is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def check_text(errs, where, val, max_len):
    if not isinstance(val, str) or not val:
        errs.append(f"{where}: missing text")
    elif len(val) > max_len:
        errs.append(f"{where}: {len(val)} > {max_len}: {val}")
    if isinstance(val, str) and "Atieno" in val:
        errs.append(f"{where}: contains deprecated name Atieno")


def check_needs(errs, where, needs):
    if isinstance(needs, str):
        if not needs:
            errs.append(f"{where}: empty needs string")
        return
    if not isinstance(needs, dict) or not needs:
        errs.append(f"{where}: needs must be non-empty dict or string")
        return
    for k, v in needs.items():
        if not isinstance(k, str) or not (isinstance(v, bool) or (isinstance(v, str) and len(v) <= 24)):
            errs.append(f"{where}: bad needs entry {k}={v!r}")


def targets(step):
    out = []
    for key in ("next", "lose"):
        if isinstance(step.get(key), str):
            out.append(step[key])
    gentle = step.get("gentle")
    if isinstance(gentle, dict) and isinstance(gentle.get("else"), str):
        out.append(gentle["else"])
    for arr_key in ("answers", "ways"):
        for item in step.get(arr_key, []):
            if isinstance(item, dict) and isinstance(item.get("next"), str):
                out.append(item["next"])
    return out


def main():
    errs = []
    chapter = json.loads((DATA / "chapter.json").read_text(encoding="utf-8"))
    places = json.loads((DATA / "places.json").read_text(encoding="utf-8"))
    people = json.loads((DATA / "people.json").read_text(encoding="utf-8"))

    for pid, p in places.items():
        if not (isinstance(p.get("at"), list) and len(p["at"]) == 2 and all(is_num(x) for x in p["at"])):
            errs.append(f"places.json:{pid}: invalid at")
        if "face" in p and not (isinstance(p["face"], list) and len(p["face"]) == 2 and all(is_num(x) for x in p["face"])):
            errs.append(f"places.json:{pid}: invalid face")

    for cid, c in people.items():
        if "Atieno" in json.dumps(c):
            errs.append(f"people.json:{cid}: contains deprecated name Atieno")
        if "kind" in c:
            for k in ("name", "kind", "home"):
                if not isinstance(c.get(k), str) or not c[k]:
                    errs.append(f"people.json:{cid}: missing {k}")
        else:
            for k in ("name", "role", "model", "home"):
                if not isinstance(c.get(k), str) or not c[k]:
                    errs.append(f"people.json:{cid}: missing {k}")
            if not is_num(c.get("age")) or c["age"] < 18:
                errs.append(f"people.json:{cid}: age must be >= 18")
        if c.get("home") not in places:
            errs.append(f"people.json:{cid}: unknown home {c.get('home')}")

    mission_ids = chapter.get("missions", [])
    for mid in mission_ids:
        path = DATA / f"{mid}.json"
        if not path.exists():
            errs.append(f"{mid}.json: missing")
            continue
        m = json.loads(path.read_text(encoding="utf-8"))
        if m.get("id") != mid:
            errs.append(f"{mid}.json: id mismatch")
        if not isinstance(m.get("title"), str) or not m["title"]:
            errs.append(f"{mid}.json: missing title")
        if not is_num(m.get("pay")):
            errs.append(f"{mid}.json: pay must be numeric")
        steps = m.get("steps", {})
        start = m.get("start")
        if start not in steps:
            errs.append(f"{mid}.json: unknown start {start}")
            continue

        for sname, s in steps.items():
            where = f"{mid}.{sname}"
            kind = s.get("kind")
            if kind not in KINDS:
                errs.append(f"{where}: unknown kind {kind}")
                continue
            allowed = EVERY_STEP | NEEDED[kind] | MAY.get(kind, set())
            for k in s:
                if k not in allowed:
                    errs.append(f"{where}: unexpected key {k}")
            for k in NEEDED[kind]:
                if k not in s:
                    errs.append(f"{where}: missing key {k}")
            for k in ("at", "from"):
                if k in s and s[k] not in places:
                    errs.append(f"{where}: unknown place {s[k]}")
            if "who" in s and s["who"] not in people:
                errs.append(f"{where}: unknown person {s['who']}")
            if "goal" in s:
                check_text(errs, f"{where}:goal", s["goal"], 60)
            for k in ("next", "lose"):
                if k in s and s[k] not in steps:
                    errs.append(f"{where}: {k} unknown step {s[k]}")
            for line in s.get("lines", []):
                if not isinstance(line, list) or len(line) not in (2, 3):
                    errs.append(f"{where}: bad line {line!r}")
                    continue
                if line[0] not in people:
                    errs.append(f"{where}: unknown speaker {line[0]}")
                check_text(errs, f"{where}:line", line[1], 90)
                if len(line) == 3:
                    check_needs(errs, f"{where}:line_needs", line[2])
            if kind == "go":
                if s.get("by") not in BY:
                    errs.append(f"{where}: invalid by")
                if "gentle" in s:
                    g = s["gentle"]
                    if not isinstance(g, dict) or set(g.keys()) != {"least", "else"}:
                        errs.append(f"{where}: invalid gentle")
                    elif not (is_num(g["least"]) and 0.0 <= g["least"] <= 1.0 and g["else"] in steps):
                        errs.append(f"{where}: invalid gentle bounds/else")
            elif kind == "branch":
                ways = s.get("ways")
                if not isinstance(ways, list) or not ways:
                    errs.append(f"{where}: empty ways")
                else:
                    for w in ways:
                        if not isinstance(w, dict) or set(w.keys()) != {"needs", "next"}:
                            errs.append(f"{where}: bad way {w!r}")
                            continue
                        check_needs(errs, f"{where}:way_needs", w["needs"])
                        if w["next"] not in steps:
                            errs.append(f"{where}: unknown way next {w['next']}")
            elif kind == "follow":
                if not (is_num(s.get("near")) and is_num(s.get("far")) and 0 <= s["near"] < s["far"]):
                    errs.append(f"{where}: invalid near/far")
                for pl in s.get("route", []):
                    if pl not in places:
                        errs.append(f"{where}: unknown route place {pl}")
            elif kind == "wait":
                if ("hour" in s) == ("seconds" in s):
                    errs.append(f"{where}: wait needs either hour or seconds")
                if "hour" in s and s["hour"] not in HOURS:
                    errs.append(f"{where}: invalid hour {s['hour']}")
            elif kind == "end":
                if s.get("result") not in ("won", "lost"):
                    errs.append(f"{where}: invalid result")
            elif kind == "talk":
                ans = s.get("answers")
                if ans is None:
                    if "next" not in s:
                        errs.append(f"{where}: talk needs answers or next")
                else:
                    always = free = False
                    for a in ans:
                        check_text(errs, f"{where}:answer", a.get("say"), 45)
                        if a.get("next") not in steps:
                            errs.append(f"{where}: answer unknown next {a.get('next')}")
                        if "needs" in a:
                            check_needs(errs, f"{where}:answer_needs", a["needs"])
                        else:
                            always = True
                            if not (is_num(a.get("money")) and a["money"] < 0):
                                free = True
                    if not always and "next" not in s:
                        errs.append(f"{where}: all answers gated without next")
                    if always and not free:
                        errs.append(f"{where}: no free unconditional answer")

        # BFS reachability and can-reach-end check
        seen = {start}
        q = deque([start])
        while q:
            cur = q.popleft()
            for nxt in targets(steps[cur]):
                if nxt not in seen:
                    seen.add(nxt)
                    q.append(nxt)
        for sname in steps:
            if sname not in seen:
                errs.append(f"{mid}.{sname}: unreachable")
        can_end = {n for n, s in steps.items() if s.get("kind") == "end"}
        changed = True
        while changed:
            changed = False
            for sname, s in steps.items():
                if sname not in can_end and any(t in can_end for t in targets(s)):
                    can_end.add(sname)
                    changed = True
        for sname in seen:
            if sname not in can_end:
                errs.append(f"{mid}.{sname}: cannot reach end")

    if errs:
        print("ERRORS:")
        for e in errs:
            print(" -", e)
        sys.exit(1)
    print(f"OK: {len(mission_ids)} missions, {len(places)} places, {len(people)} people valid")


if __name__ == "__main__":
    main()
