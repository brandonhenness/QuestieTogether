"""Compile all runtime Lua files and run each test in a fresh Lua 5.1 VM."""

import argparse
import os
import sys
from pathlib import Path

from package import COMPANION, ROOT, load_companion, load_source

if (ROOT / ".lua-deps").is_dir():
    sys.path.insert(0, str(ROOT / ".lua-deps"))
from lupa.lua51 import LuaRuntime


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--questie", type=Path, help="Also test tracker, map, nameplate and announcement integration with a trusted Questie addon directory")
    parser.add_argument("--daylight", type=Path, action="append", default=[],
                        help="Test with a trusted DaylightUI source checkout. Repeat to check multiple versions.")
    options = parser.parse_args()
    host = options.questie.resolve() / "Modules" if options.questie else None
    checkouts = [path.resolve() for path in options.daylight]
    for daylight in checkouts:
        if not (daylight / "tests" / "stub.lua").is_file():
            parser.error(f"--daylight requires a DaylightUI checkout containing tests/stub.lua, missing in {daylight}")
    os.chdir(ROOT)
    version, files = load_source()
    files.update({f"{COMPANION}/{name}": data for name, data in load_companion(version).items()})
    lua = LuaRuntime()
    modules = [name for name in files if name.endswith(".lua")]
    for name in modules:
        lua.compile(files[name].decode("utf-8-sig"), name="@" + name)
    print(f"Compiled {len(modules)} modules under {lua.eval('_VERSION')}", flush=True)

    tests = sorted((ROOT / "tests").glob("*.lua"))
    if not tests:
        raise RuntimeError("No tests found in tests/")
    for path in tests:
        name = path.relative_to(ROOT).as_posix()
        print(f"Running {name}", flush=True)
        LuaRuntime().eval("dofile")(name)
    print(f"Passed {len(tests)} Lua test suites")
    if host:
        print("Checking local Questie modules with simulated WoW frames", flush=True)
        settings = LuaRuntime()
        settings.globals().QuestieModules = host.as_posix()
        settings.eval("dofile")("tools/options_fixture.lua")
        tracker = LuaRuntime()
        tracker.globals().QuestieModules = host.as_posix()
        tracker.eval("dofile")("tools/questie_fixture.lua")
        tracker.eval("dofile")("tests/tracker.lua")
        tooltip = LuaRuntime()
        tooltip.globals().QuestieModules = host.as_posix()
        tooltip.eval("dofile")("tools/tracker_tooltip_fixture.lua")
        groups = LuaRuntime()
        groups.globals().QuestieModules = host.as_posix()
        groups.eval("dofile")("tools/group_fixture.lua")
        maps = LuaRuntime()
        maps.globals().QuestieMapSource = (host / "Tooltips").as_posix()
        maps.eval("dofile")("tests/mapprogress.lua")
        pins = LuaRuntime()
        pins.globals().QuestieModules = host.as_posix()
        pins.eval("dofile")("tools/party_pins_fixture.lua")
        plates = LuaRuntime()
        plates.globals().QuestieNameplateSource = (host / "QuestieNameplate.lua").as_posix()
        plates.eval("dofile")("tools/nameplate_fixture.lua")
        announce = LuaRuntime()
        announce.globals().QuestieAnnounceSource = (host / "QuestieAnnounce.lua").as_posix()
        announce.eval("dofile")("tools/announce_fixture.lua")
        logo = LuaRuntime()
        logo.globals().QuestieModules = host.as_posix()
        logo.eval("dofile")("tools/chatlogo_fixture.lua")
        print("Passed local Questie settings, tracker, tooltip, grouping, map, nameplate and announcement checks")
    for daylight in checkouts:
        print(f"Checking DaylightUI with simulated WoW frames in {daylight}", flush=True)
        tracker = LuaRuntime()
        tracker.globals().DuiLayout = (daylight / "DaylightUI_Quests" / "Layout.lua").as_posix()
        tracker.eval("dofile")("tests/daylight.lua")
        # DaylightUI's own test host resolves its source files from its checkout.
        try:
            os.chdir(daylight)
            for fixture in ("daylight_toast_fixture.lua", "daylight_journal_fixture.lua", "daylight_tooltip_fixture.lua"):
                runtime = LuaRuntime()
                runtime.globals().QuestieTogetherRoot = ROOT.as_posix()
                runtime.eval("dofile")((ROOT / "tools" / fixture).as_posix())
        finally:
            os.chdir(ROOT)
        print("Passed DaylightUI tracker, notification, settings, journal and tooltip checks")


if __name__ == "__main__":
    main()
