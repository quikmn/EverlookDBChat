"""The settings pages (addon/options.lua) with the real addon: every file of the TOC is loaded, the modules start as they
do in the game, and every page is built from the modules' own option tables.

Usage: python -P tests/settings.py
"""
import re
import sys
from pathlib import Path

from lupa import lua51

ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests"


def files(toc=None):
    """Every Lua file the game would load, in its order."""
    out = []

    def xml(path):
        text = re.sub(r"<!--.*?-->", "", path.read_text(encoding="utf-8-sig", errors="replace"), flags=re.S)
        for m in re.finditer(r'<(?:Script|Include)\s+file="([^"]+)"', text):
            add(path.parent / m.group(1).replace("\\", "/"))

    def add(path):
        xml(path) if path.suffix.lower() == ".xml" else out.append(path)

    for line in (ROOT / "EverlookDBChat.toc").read_text(encoding="utf-8-sig").splitlines():
        line = line.strip().replace("\\", "/")
        if line and not line.startswith("#"):
            add(ROOT / line)
    return out


def main() -> int:
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((TESTS / "wowmock.lua").read_text(encoding="utf-8"))
    lua.execute((TESTS / "game.lua").read_text(encoding="utf-8"))
    load = lua.eval(
        "function(src, name, ...) local f, err = loadstring(src, name) if not f then return err end "
        "local ok, e = pcall(f, ...) if not ok then return tostring(e) end end"
    )
    ns = lua.table()
    lua.globals().NS = ns
    broken = 0
    for f in files():
        name = f.relative_to(ROOT).as_posix()
        err = load(f.read_text(encoding="utf-8-sig", errors="replace"), "@" + name, "EverlookDBChat", ns)
        if err:
            broken += 1
            print("  FAIL load", name, err[:300])
    failures = lua.execute((TESTS / "settings.lua").read_text(encoding="utf-8"))
    return 1 if broken or failures else 0


if __name__ == "__main__":
    sys.exit(main())
