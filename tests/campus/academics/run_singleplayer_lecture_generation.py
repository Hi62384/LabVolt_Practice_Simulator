"""Exercise the complete offline lecture through the real provider HTTP client.

Uses explicit source-specific fixture compositions, mocked semantic review and
synthetic TTS. This does not test real OpenAI output or multiplayer.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
from http.server import ThreadingHTTPServer

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests/campus/ai"))
from openai_fixture_server import Handler


def run_logged(command, env, path, timeout):
    with path.open("w", encoding="utf-8") as log:
        try:
            process = subprocess.run(command, cwd=ROOT, env=env, stdout=log,
                                     stderr=subprocess.STDOUT, timeout=timeout)
            code = process.returncode
        except subprocess.TimeoutExpired:
            log.write("\nTEST TIMEOUT\n")
            code = 124
    output = path.read_text(encoding="utf-8", errors="replace")
    print("\n".join(output.splitlines()[-80:]), flush=True)
    if code or any(mark in output for mark in ("SCRIPT ERROR", "Parse Error", "Compile Error", "Assertion failed", "resources still in use")):
        raise RuntimeError(f"Lecture regression failed ({code}): {path}")
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--course", required=True)
    parser.add_argument("--week", type=int, required=True)
    parser.add_argument("--teacher", required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    profile = output / "profile"
    profile.mkdir()
    env = dict(os.environ, APPDATA=str(profile), XDG_DATA_HOME=str(profile),
               LOCALAPPDATA=str(profile), LABVOLT_FIXTURE_EXPLANATIONS="1")
    for key in ("OPENAI_API_KEY", "LABVOLT_SPEECH_PROVIDER", "LABVOLT_FIXTURE_LECTURE_RENDEZVOUS",
                "LABVOLT_FIXTURE_FAILURE_RETRIES"):
        env.pop(key, None)
        os.environ.pop(key, None)
    os.environ["LABVOLT_FIXTURE_EXPLANATIONS"] = "1"
    godot = [args.godot, "--headless", "--path", str(ROOT)]
    export = output / "source-fixture.json"
    result = run_logged(godot + ["--script", "res://tests/campus/academics/export_dynamic_lecture_fixtures.gd",
                        "--", str(export), f"--course={args.course}", f"--week={args.week}",
                        f"--teacher={args.teacher}"], env, output / "export.log", 120)
    if "DYNAMIC_LECTURE_FIXTURES PASS" not in result:
        raise RuntimeError("Source-specific fixture export did not pass")
    data = json.loads(export.read_text(encoding="utf-8"))
    ids = data["source_ids"]
    if data["errors"] or not ids or len(set(ids)) != len(ids) or set(ids) != set(data["items"]):
        raise RuntimeError("Fixture did not preserve all source requirements")
    if len(data["validation"]) != len(ids) or any(not row["source_unchanged"] or not row["compiled"] for row in data["validation"]):
        raise RuntimeError("Source or strict composition validation failed")
    Handler.fresh_items = data["items"]
    Handler.fresh_activities = data.get("activities", {})
    Handler.fresh_requirements = {fact["id"]: fact for fact in data["source_requirements"]}
    Handler.fresh_source_version = data["source_version"]
    Handler.lecture_failures = {"segment_plan": 0, "assessment": 0}
    Handler.fresh_generation_evidence.clear()
    class Quiet(Handler):
        def log_message(self, *_args):
            pass
    server = ThreadingHTTPServer(("127.0.0.1", 0), Quiet)
    server.daemon_threads = True
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        log = run_logged(godot + ["--audio-driver", "Dummy", "--max-fps", "60",
                         "--script", "res://tests/campus/academics/test_singleplayer_lecture_generation.gd",
                         "--", args.course, str(args.week), args.teacher, str(server.server_port)],
                         env, output / "lecture.log", 1530)
        if "SINGLEPLAYER_LECTURE PASS" not in log or "SINGLEPLAYER_LECTURE_COMPLETE " not in log:
            raise RuntimeError("Complete lecture pass markers were absent")
        evidence = Handler.fresh_generation_evidence
        covered = {fact for row in evidence for fact in row["requirement_ids"]}
        if covered != set(ids) or len({row["session_id"] for row in evidence}) != 1:
            raise RuntimeError("Production generation requests did not cover the exact fresh source")
        report = {"passed": True, "course": args.course, "week": args.week, "teacher": args.teacher,
                  "live_ai": False, "multiplayer": False, "source_facts": len(ids),
                  "generation_requests": len(evidence), "segments": data["segments"]}
        (output / "result.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
        print(json.dumps(report), flush=True)
    finally:
        server.shutdown()
        server.server_close()
        (output / "generation-evidence.json").write_text(json.dumps(Handler.fresh_generation_evidence, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
