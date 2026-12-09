"""Run isolated Godot Animation World tests against a real loopback provider.

Requires an imported/built project and Godot Mono. The fixture uses synthetic
PCM and authored model responses; this does not establish live AI/TTS quality.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import threading
import time
from http.server import ThreadingHTTPServer

from fixture_server import Handler

ROOT = Path(__file__).resolve().parents[2]
CEF_ERRORS = (
    "ERROR: No GDExtension library found for current OS and architecture (linux.x86_64) in configuration file: res://cef_artifacts/gdcef.gdextension",
    "ERROR: GDExtension dynamic library not found: 'res://cef_artifacts/gdcef.gdextension'.",
    "ERROR: Error loading extension: 'res://cef_artifacts/gdcef.gdextension'.",
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--dotnet-root", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--only", choices=["transport", "generation", "construction_generation", "length", "playback", "imported_speech_sync", "ui", "reliability"])
    parser.add_argument("--timeout", type=float, default=120)
    parser.add_argument("--native", action="store_true", help="Use the real renderer and capture UI screenshots")
    parser.add_argument("--xorg-display", type=int, help="Start an isolated dummy Xorg display for native rendering")
    parser.add_argument("--verbose", action="store_true", help="Include detailed Godot lifetime diagnostics in the saved logs")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    tests = [args.only] if args.only else ["transport", "generation", "construction_generation", "length", "playback", "imported_speech_sync", "ui", "reliability"]
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    summary = {"evidence": "Real HTTP with authored responses for generation/playback/UI; exact historical provider response replay plus in-process scheduling simulation for reliability. No live AI or paid TTS.", "native": args.native, "tests": []}
    display = None
    try:
        if args.native and args.xorg_display is not None:
            display = subprocess.Popen(["Xorg", f":{args.xorg_display}", "-config", "/etc/X11/xorg.conf",
                                        "-noreset", "-ac", "-listen", "tcp", "-nolisten", "unix", "-nolisten", "local",
                                        "-logfile", str(output / "xorg.log")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(1)
            if display.poll() is not None:
                raise RuntimeError("Native Xorg display failed to start.")
        for test in tests:
            profile = output / f"{test}-profile"
            profile.mkdir(exist_ok=True)
            env = os.environ.copy()
            for secret in ["OPENAI_API_KEY", "LABVOLT_SPEECH_PROVIDER", "LABVOLT_TEST_OPENAI_TLS"]:
                env.pop(secret, None)
            env.update(XDG_DATA_HOME=str(profile), APPDATA=str(profile), LOCALAPPDATA=str(profile),
                       LABVOLT_OPENAI_FIXTURE_PORT=str(server.server_port), LABVOLT_ANIMATION_TEST_OUTPUT=str(output))
            if args.dotnet_root:
                env["DOTNET_ROOT"] = str(args.dotnet_root.resolve())
                env["PATH"] = env["DOTNET_ROOT"] + os.pathsep + env.get("PATH", "")
            if args.native and args.xorg_display is not None:
                env.update(DISPLAY=f"127.0.0.1:{args.xorg_display}", LIBGL_ALWAYS_SOFTWARE="1")
            command = [args.godot, "--path", str(ROOT), "--audio-driver", "Dummy", "--max-fps", "60"]
            if args.verbose:
                command.append("--verbose")
            command += ["--rendering-method", "gl_compatibility"] if args.native else ["--headless"]
            command += ["--script", f"res://tests/animation_world/test_{test}.gd"]
            log_path = output / f"{test}.log"
            with log_path.open("w", encoding="utf-8") as destination:
                process = subprocess.Popen(command, cwd=ROOT, env=env, text=True, stdout=destination, stderr=subprocess.STDOUT)
                started = time.monotonic()
                while process.poll() is None:
                    current = log_path.read_text(encoding="utf-8", errors="replace")
                    if "SCRIPT ERROR:" in current or time.monotonic() - started > args.timeout:
                        process.terminate()
                        try:
                            process.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait(timeout=5)
                        if time.monotonic() - started > args.timeout:
                            destination.write("\nTIMEOUT\n")
                        break
                    time.sleep(.1)
                code = process.returncode
            log = log_path.read_text(encoding="utf-8", errors="replace")
            errors = re.findall(r"^.*(?:SCRIPT ERROR:|ERROR:|Parse Error:|Compile Error:|Assertion failed|ObjectDB instances leaked|Leaked instance:|ANIMATION_WORLD_\w+ FAIL).*$", log, re.MULTILINE)
            known = [line for line in errors if os.name != "nt" and line in CEF_ERRORS]
            errors = [line for line in errors if line not in known]
            expected = f"ANIMATION_WORLD_{test.upper()} PASS"
            passed = code == 0 and expected in log and not errors
            summary["tests"].append({"test": test, "passed": passed, "exit_code": code, "errors": errors, "known_environment_errors": known})
            print(f"{test}: {'PASS' if passed else 'FAIL'} (exit={code})", flush=True)
            if not passed:
                print(log[-12000:], flush=True)
    finally:
        if display is not None and display.poll() is None:
            display.terminate()
            try:
                display.wait(timeout=5)
            except subprocess.TimeoutExpired:
                display.kill()
                display.wait(timeout=5)
        server.shutdown()
        server.server_close()
        thread.join(timeout=2)
        (output / "requests.json").write_text(json.dumps(Handler.requests, indent=2), encoding="utf-8")
        (output / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return 0 if all(test["passed"] for test in summary["tests"]) else 1


if __name__ == "__main__":
    raise SystemExit(main())
