#!/usr/bin/env python3
"""Render identical authoritative fallback inputs in two imported Mono worktrees.

Use --check-only to parse the shared fixture on both revisions without opening a
native display. Native capture runs use one Xorg instance and sequential games.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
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
    parser.add_argument("--dotnet-root", required=True, type=Path)
    parser.add_argument("--baseline", required=True, type=Path)
    parser.add_argument("--updated", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--display", type=int, default=97)
    parser.add_argument("--check-only", action="store_true")
    args = parser.parse_args()
    output = args.output.resolve(); output.mkdir(parents=True, exist_ok=True)
    fixture = Path(__file__).with_name("render_presentation_comparison.gd")
    relative = Path("tests/campus/academics") / fixture.name
    env = os.environ.copy(); env.pop("OPENAI_API_KEY", None)
    env.update(DOTNET_ROOT=str(args.dotnet_root.resolve()),
               DISPLAY=f"127.0.0.1:{args.display}", LIBGL_ALWAYS_SOFTWARE="1", LP_NUM_THREADS="4")
    env["PATH"] = str(args.dotnet_root.resolve()) + os.pathsep + env.get("PATH", "")
    server = None
    log_handle = None
    result = {"fixture_sha256": hashlib.sha256(fixture.read_bytes()).hexdigest(),
              "check_only": args.check_only, "revisions": {}, "source_sha256": {}}
    try:
        if not args.check_only:
            log_handle = (output / "xorg-launch.log").open("w")
            server = subprocess.Popen(
                ["/usr/bin/Xorg", f":{args.display}", "-config", "/etc/X11/xorg.conf",
                 "-noreset", "-ac", "-listen", "tcp", "-nolisten", "unix",
                 "-nolisten", "local", "-logfile", str(output / "xorg.log")],
                stdout=log_handle, stderr=subprocess.STDOUT)
            deadline = time.monotonic() + 12
            while True:
                if server.poll() is not None:
                    raise RuntimeError("Xorg exited; inspect xorg-launch.log")
                try:
                    with socket.create_connection(("127.0.0.1", 6000 + args.display), .2):
                        break
                except OSError:
                    if time.monotonic() > deadline:
                        raise RuntimeError("Xorg did not become ready") from None
                    time.sleep(.1)
        reports = {}
        for label, project in [("baseline", args.baseline), ("updated", args.updated)]:
            project = project.resolve()
            target = project / relative
            if target.resolve() != fixture.resolve():
                shutil.copy2(fixture, target)
            folder = output / label; folder.mkdir(exist_ok=True)
            revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=project, text=True).strip()
            result["revisions"][label] = revision
            sources = sorted(project.glob("scripts/campus/academics/educational_*.gd"))
            sources += [project / source for source in [
                "scripts/campus/academics/teaching_board.gd", "scripts/campus/academics/lesson_board_state.gd",
                "scripts/procedural_animation/canvas.gd", str(relative)]]
            graph_geometry = project / "scripts/procedural_animation/graph_geometry.gd"
            if graph_geometry.is_file():
                sources.append(graph_geometry)
            before = {str(path.relative_to(project)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources}
            result["source_sha256"][label] = before
            env.update(XDG_DATA_HOME=str(folder / "userdata"),
                       APPDATA=str(folder / "userdata"), LOCALAPPDATA=str(folder / "userdata"),
                       LABVOLT_PRESENTATION_COMPARISON_OUTPUT=str(folder),
                       LABVOLT_PRESENTATION_COMPARISON_REVISION=revision)
            command = [str(args.godot.resolve()), "--path", str(project),
                       "--audio-driver", "Dummy", "--rendering-method", "gl_compatibility",
                       "--script", f"res://{relative}"]
            if args.check_only:
                command += ["--headless", "--check-only"]
            with (folder / "engine.log").open("w") as log:
                run = subprocess.run(command, env=env, stdout=log,
                                     stderr=subprocess.STDOUT, timeout=90)
            text = (folder / "engine.log").read_text()
            changed = [str(path.relative_to(project)) for path in sources
                       if hashlib.sha256(path.read_bytes()).hexdigest() != before[str(path.relative_to(project))]]
            if changed:
                raise RuntimeError(f"{label} source changed during capture: {changed}")
            errors = [line for line in text.splitlines()
                      if line.startswith("ERROR:") and line not in KNOWN_ERRORS]
            if (run.returncode or errors or any(marker in text for marker in
                    ["SCRIPT ERROR", "Parse Error", "Assertion failed", "PRESENTATION_COMPARISON FAIL"]) or
                    (not args.check_only and "PRESENTATION_COMPARISON PASS" not in text)):
                raise RuntimeError(f"{label} failed; inspect {folder / 'engine.log'}")
            if not args.check_only:
                reports[label] = json.loads((folder / "comparison.json").read_text())
            print(f"PASS {label} {'parse' if args.check_only else 'native capture'} {revision}", flush=True)
        if not args.check_only:
            for field in ["source_fact", "source_text_sha256", "input_stage", "input_item",
                          "engine", "renderer", "adapter", "window", "camera_distance_m"]:
                if reports["baseline"][field] != reports["updated"][field]:
                    raise RuntimeError(f"Comparison input/environment mismatch: {field}")
            result["same_source_and_inputs_verified"] = True
            result["scope"] = reports["updated"]["scope"]
        (output / "comparison-summary.json").write_text(json.dumps(result, indent=2) + "\n")
    finally:
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill(); server.wait()
        if log_handle is not None:
            log_handle.close()


if __name__ == "__main__":
    main()
