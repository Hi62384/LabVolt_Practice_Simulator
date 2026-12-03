#!/usr/bin/env python3
"""Render test-authored procedural presentations with source-pinned evidence.

This uses the real Godot board renderer and a 6.5 m camera. Frames and trace
samples are deterministic test inputs, not live AI or audible-speech evidence.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import socket
import subprocess
import time

from run_character_regressions import run_one
from run_presentation_render import KNOWN_ERRORS


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--dotnet-root", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--xorg-display", type=int)
    args = parser.parse_args()
    project = Path(__file__).resolve().parents[3]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env.pop("OPENAI_API_KEY", None)
    env.update(DOTNET_ROOT=str(args.dotnet_root.resolve()),
               XDG_DATA_HOME=str(output / "userdata"), APPDATA=str(output / "userdata"),
               LOCALAPPDATA=str(output / "userdata"),
               LABVOLT_GENERATED_PRESENTATION_RENDER_OUTPUT=str(output))
    env["PATH"] = env["DOTNET_ROOT"] + os.pathsep + env.get("PATH", "")
    sources = sorted(project.glob("scripts/procedural_animation/*.gd"))
    sources += sorted(project.glob("scripts/campus/academics/educational_*.gd"))
    sources += [project / path for path in [
        "scripts/campus/academics/teaching_board.gd",
        "scripts/campus/academics/classroom_visuals.gd",
        "scripts/campus/academics/lesson_board_state.gd",
        "tests/campus/academics/generated_presentation_fixtures.gd",
        "tests/campus/academics/render_generated_presentations.gd",
    ]]
    before = {str(path.relative_to(project)): hashlib.sha256(path.read_bytes()).hexdigest()
              for path in sources}
    display = None
    display_log = None
    try:
        if args.xorg_display is not None:
            env.update(DISPLAY=f"127.0.0.1:{args.xorg_display}", LIBGL_ALWAYS_SOFTWARE="1", LP_NUM_THREADS="4")
            display_log = (output / "xorg-launch.log").open("w")
            display = subprocess.Popen([
                "Xorg", f":{args.xorg_display}", "-config", "/etc/X11/xorg.conf",
                "-noreset", "-ac", "-listen", "tcp", "-nolisten", "unix", "-nolisten", "local",
                "-logfile", str(output / "xorg.log")], stdout=display_log, stderr=subprocess.STDOUT)
            deadline = time.monotonic() + 12
            while True:
                if display.poll() is not None:
                    raise RuntimeError("Xorg exited; inspect xorg-launch.log")
                try:
                    with socket.create_connection(("127.0.0.1", 6000 + args.xorg_display), 0.2):
                        break
                except OSError:
                    if time.monotonic() > deadline:
                        raise RuntimeError("Native display did not become ready") from None
                    time.sleep(0.1)
        run = run_one([
            str(args.godot.resolve()), "--path", str(project), "--audio-driver", "Dummy",
            "--rendering-method", "gl_compatibility", "--script",
            "res://tests/campus/academics/render_generated_presentations.gd"], env, 120)
        text = run.pop("output")
        (output / "engine.log").write_text(text, encoding="utf-8")
        unexpected = [line for line in text.splitlines()
                      if line.startswith("ERROR:") and line not in KNOWN_ERRORS]
        changed = [str(path.relative_to(project)) for path in sources
                   if hashlib.sha256(path.read_bytes()).hexdigest() != before[str(path.relative_to(project))]]
        passed = (run["passed"] and "GENERATED_PRESENTATION_RENDER PASS" in text
                  and not unexpected and not changed)
        report = dict(run, passed=passed, unexpected_errors=unexpected,
                      known_environment_exclusions=[line for line in text.splitlines() if line in KNOWN_ERRORS],
                      changed_during_capture=changed, source_sha256=before,
                      source_revision=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project, text=True).strip(),
                      live_ai=False, actual_audio=False,
                      scope="Test-authored procedural documents through native production board renderer")
        (output / "result.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
        print(json.dumps({"passed": passed, "output": str(output), "seconds": run["seconds"],
                          "unexpected_errors": unexpected, "changed_during_capture": changed}), flush=True)
        return int(not passed)
    finally:
        if display is not None:
            display.terminate()
            try:
                display.wait(timeout=5)
            except subprocess.TimeoutExpired:
                display.kill(); display.wait()
        if display_log is not None:
            display_log.close()


if __name__ == "__main__":
    raise SystemExit(main())
