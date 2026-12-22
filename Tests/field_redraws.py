#!/usr/bin/env python3
"""What raising the address field and typing in it draws again.

Build first (`./build.sh debug`), then `python3 Tests/field_redraws.py`. It
uses the split suite's harness: started hidden in worlds of its own, keys
pressed through the app's own event queue, suggestions from an engine off.

Bench "bodies" reads and clears how often each counted view was built. Read
around each step, with three pages open: the wait alone, ⌘K, ⌘L and ⌘T, and
one letter and then ten typed in each. Every key is pressed and put away once
first, so what is only built the first time isn't counted. The letters go in
through Bench "field", which asks for the field's focus once each time, and
that draws the window by itself. What more letters draw is ten less one.

It prints counts to compare between two revisions, and checks only that the
steps happened: the right field was up and held the right words. The layouts
run side by side, each in a world of its own, as counts don't depend on time.
"""
import json
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

RUNS = 3
WORDS = "coffeeshop"
VIEWS = ["content", "window", "sidebar", "tabbar", "row"]
KEYS = {"⌘K": (40, "k"), "⌘L": (37, "l"), "⌘T": (17, "t")}
# Tabs down the side or across the top; the address in sight or not; ⌘T
# over the page or on an empty tab of its own, as it is unless asked for.
LAYOUTS = {
    "column": {"sidebar": True, "newtab.floating": True},
    "column, address bar": {"sidebar": True, "newtab.floating": True, "address.shown": True},
    "column, ⌘T on an empty tab": {"sidebar": True, "newtab.floating": False},
    "tabs across the top": {"sidebar": False, "newtab.floating": True},
}


def drawn():
    return sv.cmd({"do": "bodies"})["bodies"]


def counted(step):
    """What `step` drew, once it has settled."""
    drawn()
    step()
    time.sleep(1)
    return drawn()


def press(key):
    code, chars = KEYS[key]
    sv.cmd({"do": "press", "code": code, "chars": chars, "mods": ["cmd"], "letgo": True})


def away():
    sv.cmd({"do": "suggest", "action": "esc"})
    time.sleep(1)


def measure(t, name, prefs):
    """One launch: the counts of each step, by its name."""
    empty_tab = not prefs["newtab.floating"]
    sv.setup(**prefs)
    sv.launch()
    sv.cmd({"do": "suggest", "on": False})
    sv.cmd({"do": "resize", "width": 1100, "height": 820, "steps": 1})
    pages = [sv.page(p) for p in ("alpha", "bravo", "charlie")]
    sv.sp("select", id=pages[1])
    time.sleep(2)
    # An empty tab stays once it is made, so there ⌘T is last and isn't
    # pressed beforehand.
    for key in KEYS:
        if not (key == "⌘T" and empty_tab):
            press(key)
            away()
    steps = {"nothing": counted(lambda: None)}

    def typing(key, words):
        typed = {}
        steps[f"{key}, letters: {len(words)}"] = counted(
            lambda: typed.update(sv.cmd({"do": "field", "text": words, "type": True})))
        t.ok(f"{name}: {key} took {len(words)}", typed["typed"].endswith(words) and len(typed["ms"]) == len(words), typed)

    for key in KEYS:
        steps[key] = counted(lambda: press(key))
        up = sv.cmd({"do": "suggest"})
        # On an empty tab the field is there without being raised.
        shown = up["editing"] or (key == "⌘T" and empty_tab)
        t.ok(f"{name}: {key} has its field up", shown, up)
        inline = key == "⌘L" and prefs.get("address.shown", False)
        t.ok(f"{name}: {key} is {'in' if inline else 'not in'} the address bar", up["inline"] == inline, up)
        typing(key, WORDS[0])
        typing(key, WORDS)
        away()
    return steps


def run_layout(number):
    """One layout's launches, one after another, and each one's counts."""
    t = sv.T()
    name, prefs = list(LAYOUTS.items())[number]
    sv.use(f"field-redraws-{number}")
    try:
        runs = [measure(t, name, prefs) for _ in range(RUNS)]
    finally:
        sv.finish()
    for step in runs[0]:
        others = sorted({view for run in runs for view in run[step]} - set(VIEWS))
        counts = {view: [run[step].get(view, 0) for run in runs] for view in VIEWS + others}
        print(json.dumps({"layout": name, "step": step, "drawn": counts}, ensure_ascii=False), flush=True)
    t.done()
    return 1 if t.failed else 0


if __name__ == "__main__":
    if len(sys.argv) > 1:
        sys.exit(run_layout(int(sys.argv[1])))
    started = [subprocess.Popen([sys.executable, "-u", __file__, str(n)], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True) for n in range(len(LAYOUTS))]
    for run in started:
        print(run.communicate()[0], end="", flush=True)
    sys.exit(1 if any(run.returncode for run in started) else 0)
