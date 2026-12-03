#!/usr/bin/env python3
"""Run the identical real-Main benchmark in two already imported Godot worktrees.

Example (from the repository root):
  python3 tests/campus/academics/run_classroom_runtime_benchmark.py \
    --godot /path/to/Godot_mono --dotnet-root /path/to/dotnet \
    --baseline /tmp/labvolt-runtime-baseline --updated /tmp/labvolt-runtime-updated \
    --output /tmp/labvolt-main-comparison

The native run uses the installed Xorg dummy display and Mesa software rendering.
It never contacts an AI provider or opens a hardware microphone. Prepare each
worktree's imports and build its C# project before running this script. The same
GDScript fixture is copied into both worktrees. Run without other heavy jobs.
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


def revision(path: Path) -> str:
    return subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=path, text=True
    ).strip()


def source_receipt(project: Path) -> dict:
    names = subprocess.check_output(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "--",
         "*.gd", "*.cs", "*.tscn", "project.godot"], cwd=project, text=True
    ).splitlines()
    return {name: hashlib.sha256((project / name).read_bytes()).hexdigest()
            for name in sorted(set(names)) if (project / name).is_file()}


def summarize(report: dict) -> dict:
    result = {"context": report["context"], "windows": {}}
    for row in report["windows"]:
        timing = row["frame_timing"]
        monitors = row["engine_monitors"]
        result["windows"][row["name"]] = {
            **timing,
            **{key: value["mean"] for key, value in monitors.items()},
            "workload": row["workload"],
        }
    result["operations"] = report["operations"]
    result["cleanup_cycles"] = report["cleanup_cycles"]
    result["after_main_free"] = report["after_main_free"]
    result["failures"] = report["failures"]
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--dotnet-root", required=True, type=Path)
    parser.add_argument("--baseline", required=True, type=Path)
    parser.add_argument("--updated", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--reuse-baseline", type=Path,
                        help="Reuse a completed comparison's baseline after verifying identical fixture and workload.")
    parser.add_argument("--seconds", type=float, default=6)
    parser.add_argument("--cycles", type=int, default=8)
    parser.add_argument("--display", type=int, default=94)
    parser.add_argument("--xorg", default="/usr/bin/Xorg")
    parser.add_argument("--xorg-config", default="/etc/X11/xorg.conf")
    parser.add_argument("--headless", action="store_true")
    parser.add_argument("--existing-display", action="store_true", help="Use an already running X server, for example xvfb-run in CI.")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    fixture = Path(__file__).with_name("test_classroom_runtime_benchmark.gd")
    fixture_rel = Path("tests/campus/academics") / fixture.name
    env = os.environ.copy()
    env.pop("OPENAI_API_KEY", None)
    env["DOTNET_ROOT"] = str(args.dotnet_root.resolve())
    env["PATH"] = str(args.dotnet_root.resolve()) + os.pathsep + env.get("PATH", "")
    env["LIBGL_ALWAYS_SOFTWARE"] = "1"
    if args.existing_display:
        if args.headless or not env.get("DISPLAY"):
            parser.error("--existing-display requires a native DISPLAY and cannot be combined with --headless")
    else:
        env["DISPLAY"] = f"127.0.0.1:{args.display}"
    server = None
    xlog = None
    try:
        if not args.headless and not args.existing_display:
            xlog = (output / "xorg-launch.log").open("w")
            server = subprocess.Popen(
                [args.xorg, f":{args.display}", "-config", args.xorg_config,
                 "-noreset", "-ac", "-listen", "tcp", "-nolisten", "unix",
                 "-nolisten", "local", "-logfile", str(output / "xorg.log")],
                stdout=xlog, stderr=subprocess.STDOUT,
            )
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
        results = {}
        projects = [("baseline", args.baseline), ("updated", args.updated)]
        if args.reuse_baseline:
            prior = args.reuse_baseline.resolve()
            saved = json.loads((prior / "comparison.json").read_text())
            method = saved["method"]
            expected = {
                "fixture_sha256": hashlib.sha256(fixture.read_bytes()).hexdigest(),
                "native": not args.headless,
                "seconds_per_window": args.seconds,
                "cleanup_cycles": args.cycles,
            }
            if any(method.get(key) != value for key, value in expected.items()):
                raise RuntimeError("Saved baseline uses a different fixture or workload")
            baseline = saved["baseline"]
            if baseline.get("failures") or baseline["context"]["source_revision"] != revision(args.baseline):
                raise RuntimeError("Saved baseline failed or has a different source revision")
            original = prior / "baseline"
            if "CLASSROOM_RUNTIME_BENCHMARK PASS" not in (original / "engine.log").read_text():
                raise RuntimeError("Saved baseline has no successful engine log")
            if summarize(json.loads((original / "result.json").read_text())) != {
                key: value for key, value in baseline.items() if key != "elapsed_seconds"
            }:
                raise RuntimeError("Saved baseline summary does not match its raw report")
            shutil.copytree(original, output / "baseline", dirs_exist_ok=True)
            results["baseline"] = baseline
            projects = [("updated", args.updated)]
            print(f"REUSE baseline {baseline['context']['source_revision']} {prior}", flush=True)
        for label, project in projects:
            project = project.resolve()
            target = project / fixture_rel
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.resolve() != fixture.resolve():
                shutil.copy2(fixture, target)
            folder = output / label
            folder.mkdir(exist_ok=True)
            env["XDG_DATA_HOME"] = str(folder / "userdata")
            env["LABVOLT_RUNTIME_BENCHMARK_OUTPUT"] = str(folder / "result.json")
            env["LABVOLT_RUNTIME_BENCHMARK_REVISION"] = revision(project)
            command = [str(args.godot.resolve()), "--path", str(project),
                       "--audio-driver", "Dummy", "--script", f"res://{fixture_rel}",
                       "--rendering-method", "gl_compatibility"]
            if args.headless:
                command.append("--headless")
            command += ["--", f"seconds={args.seconds}", f"cycles={args.cycles}"]
            print(f"RUN {label} {revision(project)}", flush=True)
            before = source_receipt(project)
            start = time.monotonic()
            with (folder / "engine.log").open("w") as log:
                completed = subprocess.run(
                    command, env=env, stdout=log, stderr=subprocess.STDOUT,
                    timeout=360,
                )
            text = (folder / "engine.log").read_text()
            known_environment_errors = {
                "ERROR: No GDExtension library found for current OS and architecture (linux.x86_64) in configuration file: res://cef_artifacts/gdcef.gdextension",
                "ERROR: GDExtension dynamic library not found: 'res://cef_artifacts/gdcef.gdextension'.",
                "ERROR: Error loading extension: 'res://cef_artifacts/gdcef.gdextension'.",
            }
            errors = [line for line in text.splitlines()
                      if line.startswith("ERROR:") and line not in known_environment_errors]
            if completed.returncode or errors or "SCRIPT ERROR" in text or "Assertion failed" in text or "CLASSROOM_RUNTIME_BENCHMARK PASS" not in text:
                raise RuntimeError(f"{label} failed ({completed.returncode}); inspect {folder / 'engine.log'}")
            report = json.loads((folder / "result.json").read_text())
            after = source_receipt(project)
            if before != after:
                raise RuntimeError(f"{label} game source changed during benchmark")
            receipt = {"head": revision(project), "sha256": before,
                       "LP_NUM_THREADS": env.get("LP_NUM_THREADS"),
                       "scope": "Game scripts, C# sources, scenes and project settings; before and after hashes match"}
            (folder / "source-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
            results[label] = summarize(report)
            results[label]["elapsed_seconds"] = time.monotonic() - start
            print(f"PASS {label} {results[label]['elapsed_seconds']:.1f}s", flush=True)
        for key in ("engine", "adapter", "processor", "renderer", "display", "window",
                    "fixture_seed", "npc_count", "course", "week", "teacher",
                    "seconds_per_window", "cleanup_cycles", "max_fps"):
            if results["baseline"]["context"].get(key) != results["updated"]["context"].get(key):
                raise RuntimeError(f"Baseline/updated environment or workload differs: {key}")
        results["method"] = {
            "fixture_sha256": hashlib.sha256(fixture.read_bytes()).hexdigest(),
            "native": not args.headless,
            "seconds_per_window": args.seconds,
            "cleanup_cycles": args.cycles,
            "note": "Sequential same-machine observations, not a target-PC GPU performance claim. Raw samples and engine logs are retained beside this summary.",
        }
        if args.reuse_baseline:
            results["method"]["baseline_reused_from"] = str(args.reuse_baseline.resolve())
            results["method"]["note"] = "Updated-only follow-up against an earlier same-machine baseline with identical fixture/workload; not an immediately adjacent pair or target-PC GPU performance claim."
        (output / "comparison.json").write_text(json.dumps(results, indent=2) + "\n")
        print(f"COMPARISON {output / 'comparison.json'}", flush=True)
    finally:
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()
        if xlog is not None:
            xlog.close()


if __name__ == "__main__":
    main()
