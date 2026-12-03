#!/usr/bin/env python3
"""Capture the production board renderer in an isolated native seated scene.

This checks raster/layout behavior; use the separate full Main runner for
classroom interaction, navigation, multiplayer and assessment evidence.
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

KNOWN_ERRORS = {
    "ERROR: No GDExtension library found for current OS and architecture (linux.x86_64) in configuration file: res://cef_artifacts/gdcef.gdextension",
    "ERROR: GDExtension dynamic library not found: 'res://cef_artifacts/gdcef.gdextension'.",
    "ERROR: Error loading extension: 'res://cef_artifacts/gdcef.gdextension'.",
}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--dotnet-root", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--xorg-display", type=int)
    args = parser.parse_args()
    project = Path(__file__).resolve().parents[3]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env.pop("OPENAI_API_KEY", None)
    env.update(XDG_DATA_HOME=str(output / "userdata"), APPDATA=str(output / "userdata"),
               LOCALAPPDATA=str(output / "userdata"),
               LABVOLT_PRESENTATION_RENDER_OUTPUT=str(output))
    if args.dotnet_root:
        env["DOTNET_ROOT"] = str(args.dotnet_root.resolve())
        env["PATH"] = env["DOTNET_ROOT"] + os.pathsep + env.get("PATH", "")
    server = None
    server_log = None
    try:
        if args.xorg_display is not None:
            env.update(DISPLAY=f"127.0.0.1:{args.xorg_display}", LIBGL_ALWAYS_SOFTWARE="1", LP_NUM_THREADS="4")
            server_log = (output / "xorg-launch.log").open("w")
            server = subprocess.Popen(
                ["Xorg", f":{args.xorg_display}", "-config", "/etc/X11/xorg.conf",
                 "-noreset", "-ac", "-listen", "tcp", "-nolisten", "unix", "-nolisten", "local",
                 "-logfile", str(output / "xorg.log")], stdout=server_log, stderr=subprocess.STDOUT)
            deadline = time.monotonic() + 12
            while True:
                if server.poll() is not None:
                    raise RuntimeError("Native display exited; inspect xorg-launch.log")
                try:
                    with socket.create_connection(("127.0.0.1", 6000 + args.xorg_display), .2):
                        break
                except OSError:
                    if time.monotonic() > deadline:
                        raise RuntimeError("Native display did not become ready") from None
                    time.sleep(.1)
        source_paths = sorted(project.glob("scripts/campus/academics/educational_*.gd"))
        source_paths += [project / path for path in [
            "scripts/campus/academics/teaching_board.gd", "scripts/campus/academics/lesson_board_state.gd",
            "scripts/campus/academics/classroom_visuals.gd", "scripts/procedural_animation/canvas.gd",
            "scripts/procedural_animation/graph_geometry.gd",
            "tests/campus/academics/render_interactive_presentations.gd"]]
        before = {str(path.relative_to(project)): hashlib.sha256(path.read_bytes()).hexdigest() for path in source_paths}
        with (output / "engine.log").open("w") as log:
            process = subprocess.run([str(args.godot.resolve()), "--path", str(project),
                "--audio-driver", "Dummy", "--rendering-method", "gl_compatibility", "--script",
                "res://tests/campus/academics/render_interactive_presentations.gd"],
                env=env, stdout=log, stderr=subprocess.STDOUT, timeout=120)
        text = (output / "engine.log").read_text()
        unexpected = [line for line in text.splitlines() if line.startswith("ERROR:") and line not in KNOWN_ERRORS]
        changed = [str(path.relative_to(project)) for path in source_paths
                   if hashlib.sha256(path.read_bytes()).hexdigest() != before[str(path.relative_to(project))]]
        passed = process.returncode == 0 and not unexpected and not changed and "INTERACTIVE_PRESENTATION_RENDER PASS" in text and not any(
            marker in text for marker in ["SCRIPT ERROR", "Parse Error", "Assertion failed"])
        result = {"passed": passed, "exit_code": process.returncode,
                  "source_revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project, text=True).strip(),
                  "source_sha256": before, "changed_during_capture": changed,
                  "known_environment_exclusions": [line for line in text.splitlines() if line in KNOWN_ERRORS],
                  "unexpected_errors": unexpected,
                  "scope": "Isolated production board renderer, native viewport and actual source fixtures; not full Main or live voice"}
        (output / "result.json").write_text(json.dumps(result, indent=2) + "\n")
        print(json.dumps({"passed": passed, "output": str(output), "unexpected_errors": unexpected, "changed_during_capture": changed}), flush=True)
        if not passed:
            raise SystemExit(1)
    finally:
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill(); server.wait()
        if server_log is not None:
            server_log.close()


if __name__ == "__main__":
    main()
