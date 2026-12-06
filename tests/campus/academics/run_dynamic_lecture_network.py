#!/usr/bin/env python3
"""Real Main-scene ENet peers, with an explicitly local OpenAI HTTP fixture.

The fixture supplies authored JSON, mocked semantic judgments and a one-second
tone for TTS transport. It cannot establish real model quality or voice quality.
Both game processes, HTTP server and optional Xorg share one loopback namespace.
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import threading
import time
from http.server import ThreadingHTTPServer

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests/campus/ai"))
sys.path.insert(0, str(ROOT / "tests/menu_startup"))
from openai_fixture_server import Handler, FRESH_PLAN_PREFIXES, SEGMENT_REVIEW_PREFIXES
from run_menu_routes import inspect, stop


def source_receipt() -> dict:
    files = (
        "scripts/campus/academics/faculty.gd",
        "scripts/campus/academics/lecture_runtime.gd",
        "scripts/campus/academics/teacher_speech_player.gd",
        "scripts/campus/academics/presentation_audio_receiver.gd",
        "scripts/campus/academics/classroom_visuals.gd",
        "scripts/campus/academics/teaching_board.gd",
        "scripts/campus/academics/lesson_board_state.gd",
        "scripts/campus/academics/board_commands.gd",
        "scripts/campus/academics/board_equation_strokes.gd",
        "scripts/campus/academics/board_primitives.gd",
        "scripts/campus/academics/educational_slide.gd",
        "scripts/campus/academics/educational_slide_renderer.gd",
        "scripts/campus/academics/educational_presentation_plan.gd",
        "scripts/campus/academics/educational_presentation_content.gd",
        "scripts/campus/academics/educational_concept_visuals.gd",
        "scripts/campus/academics/educational_worked_examples.gd",
        "scripts/campus/academics/educational_electrical_examples.gd",
        "scripts/campus/academics/educational_digital_examples.gd",
        "scripts/campus/academics/educational_digital_visuals.gd",
        "scripts/campus/academics/educational_switching_visuals.gd",
        "scripts/campus/academics/educational_generated_math_examples.gd",
        "scripts/campus/academics/educational_math_concept_examples.gd",
        "scripts/campus/academics/educational_math_support.gd",
        "scripts/campus/academics/educational_semantic_review.gd",
        "scripts/campus/academics/classroom_event_journal.gd",
        "scripts/procedural_animation/canvas.gd",
        "scripts/procedural_animation/playback.gd",
        "scripts/procedural_animation/graph_geometry.gd",
        "scripts/campus/academics/class_start/room_classes.gd",
        "scripts/campus_course_provider.gd",
        "scripts/campus/academics/curriculum_sources.gd",
        "scripts/campus/academics/curriculum_objective_source.gd",
        "scripts/campus/academics/curriculum_validator.gd",
        "scripts/campus/academics/segment_minisegment_plan.gd",
        "tests/campus/academics/test_dynamic_lecture_network.gd",
        "tests/campus/academics/dynamic_lecture_fixtures.gd",
        "tests/campus/academics/full_dynamic_lecture_fixtures.gd",
        "tests/campus/academics/export_dynamic_lecture_fixtures.gd",
        "tests/campus/academics/delayed_guest_speech_player.gd",
        "tests/campus/academics/run_dynamic_lecture_network.py",
        "tests/campus/ai/openai_fixture_server.py",
    )
    return {
        "head": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True, encoding="utf-8").strip(),
        "modified_tracked_paths": subprocess.check_output(["git", "diff", "HEAD", "--name-only"], cwd=ROOT, text=True, encoding="utf-8").splitlines(),
        "sha256": {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest() for name in files},
    }


def sample_process(pid: int) -> dict:
    """Full game process, including renderer and the C# runtime; Linux only."""
    try:
        stat = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8").split(") ", 1)[1].split()
        status = Path(f"/proc/{pid}/status").read_text(encoding="utf-8")
        rss = re.search(r"^VmRSS:\s+(\d+) kB", status, re.M)
        return {"cpu_seconds": (int(stat[11]) + int(stat[12])) / os.sysconf("SC_CLK_TCK"),
                "rss_bytes": int(rss[1]) * 1024 if rss else 0}
    except (OSError, ValueError, IndexError):
        return {}


def request_counts(requests: list[dict]) -> dict:
    counts = collections.Counter()
    for request in requests:
        path = request["path"]
        body = request.get("body", {})
        value = body.get("input", "")
        if isinstance(value, list) and value:
            value = value[-1].get("content", "")
        purpose = path.rsplit("/", 1)[-1]
        if isinstance(value, str):
            for prefix, label in (
                (FRESH_PLAN_PREFIXES, "fresh_segment_plan"),
                ("Create the COMPLETE ordered teaching plan", "segment_plan"),
                (SEGMENT_REVIEW_PREFIXES, "segment_review"),
                ("Author an ordered curriculum", "curriculum"),
                ("Organize this shared course/week curriculum", "curriculum"),
                ("Correct the previous outline.", "curriculum"),
                ("Author an actual, complete 20-minute lecture assessment", "assessment"),
                ("Review this assessment against only", "assessment_review"),
                ("Prepare reusable grounded classroom content", "explanation_prefetch"),
                ("Review proposed classroom narration before it is spoken", "narration_review"),
                ("Author 8 short classroom practice questions", "event_questions"),
                ("Review each classroom question solely", "event_review"),
                ("Grade the student's explanations", "explanation_grading"),
            ):
                if value.startswith(prefix):
                    purpose = label
                    break
        counts[purpose] += 1
    return dict(counts)


def check_stop_request(output: Path) -> None:
    # A controller can stop a long verification run without interrupting the
    # Python finally block that records peer outcomes and closes the children.
    if (output / "STOP_REQUESTED").exists():
        raise RuntimeError("Verification controller requested a stop")


def run_pair(args: argparse.Namespace, route: str, env: dict) -> dict:
    output = args.output / route
    # Existing profiles, captures and rendezvous markers belong to a previous
    # run. Never let them satisfy this run's classroom or peer assertions.
    if output.exists() and any(output.iterdir()):
        raise RuntimeError(f"Classroom output already contains a run: {output}; choose a new --output directory")
    output.mkdir(parents=True, exist_ok=True)
    Handler.requests.clear()
    Handler.request_sequence = 0
    Handler.request_limit = 4096
    Handler.fresh_generation_evidence.clear()
    Handler.lecture_failures = {"segment_plan": 2 if args.retry_failures and args.source_subset else 0,
                                "assessment": 3 if args.retry_failures and not args.source_subset else 0}
    records = []
    result = {"route": route, "native_rendering": args.native,
              "provider": "local HTTP fixture; semantic review mocked; one-second TTS tone",
              "guest_question_fixture_delay_ms": 1000,
              "guest_pcm_availability_delay_ms": args.guest_audio_delay_ms,
              "failure_injection": args.retry_failures, "course": args.course, "requested_teacher": args.teacher,
              "week": args.week, "visual_questions": args.visual_questions,
              "native_guest": args.native and not args.headless_guest,
              "native_settings": {"resolution": "1280x720", "graphics_preset": "Low", "mesa_threads": 4,
                                  "renderer": "OpenGL compatibility / software Mesa"} if args.native else {},
              "verification_scope": "representative instruction and interruption" if args.representative else "complete lecture and assessment"}
    result.update(source_subset=args.source_subset, source_scope=args.fixture_export["scope"],
                  fixture_source_validation=args.fixture_export["validation"])
    started = time.monotonic()
    try:
        for role in ("host", "guest"):
            check_stop_request(args.output)
            profile = output / (role + "-user-data")
            profile.mkdir(exist_ok=True)
            peer_env = {**env, "XDG_DATA_HOME": str(profile), "APPDATA": str(profile),
                        "LOCALAPPDATA": str(profile), "LABVOLT_LECTURE_CAPTURE": str(output / role)}
            peer_env["LABVOLT_LECTURE_RENDEZVOUS"] = str(output)
            command = [str(args.godot), "--path", str(ROOT), "--audio-driver", "Dummy", "--max-fps", "60"]
            render_native = args.native and not (args.headless_guest and role == "guest")
            command += ["--rendering-method", "gl_compatibility", "--resolution", "1280x720"] if render_native else ["--headless"]
            if args.representative and args.course == "ETY155" and route == "formal":
                command += ["--verbose"]
            command += ["--script", "res://tests/campus/academics/test_dynamic_lecture_network.gd", "--", role, route]
            log_path = output / f"{role}.log"
            with log_path.open("w", encoding="utf-8") as log:
                process = subprocess.Popen(command, cwd=ROOT, env=peer_env, stdout=log, stderr=subprocess.STDOUT)
            record = {"role": role, "process": process, "log": log_path,
                      "source_at_launch": source_receipt(), "native_rendering": render_native,
                      "peak_rss_bytes": 0, "cpu_seconds": 0.0}
            records.append(record)
            if role == "host":
                ready_by = time.monotonic() + 120
                while time.monotonic() < ready_by and process.poll() is None:
                    check_stop_request(args.output)
                    content = log_path.read_text(encoding="utf-8", errors="replace")
                    if "SCRIPT ERROR:" in content:
                        raise RuntimeError("Host startup script error; see host.log")
                    if "DYNAMIC_LECTURE_HOST_READY" in content:
                        break
                    time.sleep(.1)
                if "DYNAMIC_LECTURE_HOST_READY" not in log_path.read_text(encoding="utf-8", errors="replace"):
                    raise RuntimeError("Host did not become ready")
        last_progress = time.monotonic()
        while any(record["process"].poll() is None for record in records):
            check_stop_request(args.output)
            if time.monotonic() - started > args.timeout:
                raise RuntimeError("Full classroom test timed out")
            for record in records:
                metrics = sample_process(record["process"].pid)
                record["peak_rss_bytes"] = max(record["peak_rss_bytes"], metrics.get("rss_bytes", 0))
                record["cpu_seconds"] = max(record["cpu_seconds"], metrics.get("cpu_seconds", 0))
                content = record["log"].read_text(encoding="utf-8", errors="replace")
                failure_lines = [line for line in content.splitlines() if line.startswith("DYNAMIC_LECTURE_FAILURE ")]
                if failure_lines:
                    failure = json.loads(failure_lines[-1].split(" ", 1)[1])
                    raise RuntimeError(f"{record['role']}: {failure.get('failure', 'classroom failure')}")
                if "SCRIPT ERROR:" in content or "DYNAMIC_LECTURE FAIL" in content:
                    raise RuntimeError(f"{record['role']} reported a classroom error; see its log")
                if record["process"].poll() not in (None, 0):
                    raise RuntimeError(f"{record['role']} exited unsuccessfully")
            if time.monotonic() - last_progress >= 20:
                lines = [line for line in records[0]["log"].read_text(encoding="utf-8", errors="replace").splitlines()
                         if line.startswith("DYNAMIC_LECTURE")]
                # Keep UTF-8 in the log; redirected Windows consoles may use
                # a legacy code page that cannot print mathematical symbols.
                progress = f"{route}: {lines[-1] if lines else 'loading'}"
                print(progress.encode("ascii", errors="backslashreplace").decode("ascii"), flush=True)
                last_progress = time.monotonic()
            time.sleep(.2)
    except (RuntimeError, OSError) as error:
        result.update(passed=False, failure=str(error))
    except KeyboardInterrupt:
        result.update(passed=False, failure="Runner interrupted")
        raise
    finally:
        for record in records:
            # Capture the process outcome before cleanup sends any signal.
            # A killed host must not be conflated with a guest we stop afterward.
            record["exit_code_before_cleanup"] = record["process"].poll()
            metrics = sample_process(record["process"].pid)
            record["peak_rss_bytes"] = max(record["peak_rss_bytes"], metrics.get("rss_bytes", 0))
            record["cpu_seconds"] = max(record["cpu_seconds"], metrics.get("cpu_seconds", 0))
        for record in records:
            stop(record["process"])
        result["peers"] = []
        for record in records:
            expected = "DYNAMIC_LECTURE_" + record["role"].upper() + " PASS"
            content = record["log"].read_text(encoding="utf-8", errors="replace")
            checked = inspect(content, expected)
            checked["pass_found"] = any(line == expected or line.startswith(expected + " ")
                                        for line in content.splitlines())
            before = record["exit_code_before_cleanup"]
            checked.update(role=record["role"], exit_code=record["process"].returncode,
                           source_at_launch=record["source_at_launch"], native_rendering=record["native_rendering"],
                           exit_code_before_cleanup=before, cleanup_required=before is None,
                           peak_rss_bytes=record["peak_rss_bytes"], cpu_seconds=record["cpu_seconds"])
            if before is not None and before < 0:
                try:
                    checked["termination_signal"] = signal.Signals(-before).name
                except ValueError:
                    checked["termination_signal"] = str(-before)
            result["peers"].append(checked)
            if checked["unexpected_errors"]:
                # Preserve actual native leak identities in the CI console;
                # inspect() still decides pass/fail from the unfiltered log.
                for line in content.splitlines():
                    if any(marker in line for marker in ("Leaked instance:", "Resource still in use:", "Orphan StringName:", "DYNAMIC_LECTURE_SHUTDOWN ")):
                        if "Orphan StringName:" not in line:
                            print(f"{record['role']}: {line}", flush=True)
        result["passed"] = ("failure" not in result and len(result["peers"]) == 2
                            and all(peer["exit_code_before_cleanup"] == 0 and peer["pass_found"]
                                    and not peer["unexpected_errors"] for peer in result["peers"]))
        result["wall_seconds"] = time.monotonic() - started
        with Handler.request_lock:
            result["fixture_request_counts"] = request_counts(Handler.requests)
            result["fixture_requests_total"] = Handler.request_sequence
            result["fresh_generation_evidence"] = copy_evidence = json.loads(json.dumps(Handler.fresh_generation_evidence))
            if args.source_subset and args.retry_failures and copy_evidence:
                quantity_requests = [entry for entry in copy_evidence if any(":quantities:" in item for item in entry["requirement_ids"])]
                retained_id = "objective:ELM253:1:quantities:concept:charge"
                result["focused_retry_verified"] = (len(quantity_requests) >= 3
                    and quantity_requests[0]["injected_invalid_slides"]
                    and quantity_requests[1]["injected_invalid_slides"]
                    and all(retained_id not in entry["requirement_ids"] for entry in quantity_requests[1:])
                    and len({entry["session_id"] for entry in copy_evidence}) == 1
                    and len([entry for entry in copy_evidence if any(":nodes:" in item for item in entry["requirement_ids"])]) == 1)
                if not result["focused_retry_verified"]:
                    result.update(passed=False, failure="Fresh retry regenerated retained work or failed to preserve the session/other segment")
        (output / "result.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"route": route, "passed": result["passed"], "failure": result.get("failure"),
                      "wall_seconds": result["wall_seconds"], "fixture_request_counts": result["fixture_request_counts"],
                      "focused_retry_verified": result.get("focused_retry_verified"),
                      "peers": [{key: peer.get(key) for key in
                                 ("role", "pass_found", "exit_code", "exit_code_before_cleanup",
                                  "cleanup_required", "unexpected_errors")}
                                for peer in result["peers"]],
                      "report": str(output / "result.json")}, indent=2), flush=True)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--dotnet-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--route", choices=("formal", "room", "both"), default="both")
    parser.add_argument("--timeout", type=float, default=1000)
    parser.add_argument("--native", action="store_true")
    parser.add_argument("--headless-guest", action="store_true", help="Render the host natively while the real ENet guest uses the headless renderer")
    parser.add_argument("--guest-audio-delay-ms", type=int, default=0, help="Test-only delay before verified incoming PCM becomes usable on the guest; exercises local audible-clock gating")
    parser.add_argument("--xorg-display", type=int, default=120)
    parser.add_argument("--retry-failures", action="store_true")
    parser.add_argument("--visual-questions", action="store_true", help="Request actual series/parallel board drawings and a follow-up during instruction")
    parser.add_argument("--course", choices=("ETY155", "ELM253", "MTH147", "MTH255"), default="ETY155")
    parser.add_argument("--source-subset", choices=("elm253-w1-quantities-nodes",), help="Explicit test-only seven-requirement source subset across two actual ELM253 W1 segments; requires --representative")
    parser.add_argument("--week", type=int, default=1)
    parser.add_argument("--representative", action="store_true", help="Stop after source-bearing instruction, a completed graphical/animated presentation, and concurrent question resumption; does not claim full curriculum or assessment coverage")
    parser.add_argument("--teacher", default="mr_stone", help="Teacher selected through the ordinary classroom desk route")
    parser.add_argument("--network-port", type=int, default=26370)
    parser.add_argument("--fixture-port", type=int, default=28773)
    args = parser.parse_args()
    if any(not 1024 <= port <= 65535 for port in (args.network_port, args.fixture_port)):
        parser.error("Test ports must be between 1024 and 65535")
    if not 0 <= args.guest_audio_delay_ms <= 2000:
        parser.error("Guest PCM delay must be between 0 and 2000 milliseconds")
    if args.source_subset and (args.course != "ELM253" or args.week != 1 or not args.representative):
        parser.error("The explicit source subset requires --course ELM253 --week 1 --representative")
    args.output = args.output.resolve()
    args.output.mkdir(parents=True, exist_ok=True)
    env = {**os.environ, "DOTNET_ROOT": str(args.dotnet_root),
           "PATH": str(args.dotnet_root) + os.pathsep + os.environ.get("PATH", ""),
           "LABVOLT_LECTURE_TIMEOUT_SECONDS": str(args.timeout),
           "LABVOLT_LECTURE_NETWORK_PORT": str(args.network_port),
           "LABVOLT_LECTURE_COURSE": args.course, "LABVOLT_LECTURE_TEACHER": args.teacher,
           "LABVOLT_LECTURE_WEEK": str(args.week), "LABVOLT_LECTURE_REPRESENTATIVE": "1" if args.representative else "0",
           "LABVOLT_LECTURE_SOURCE_SUBSET": args.source_subset or "",
           "LABVOLT_TEST_GUEST_AUDIO_DELAY_MS": str(args.guest_audio_delay_ms),
           "LABVOLT_LECTURE_VISUAL_QUESTIONS": "1" if args.visual_questions else "0",
           "LABVOLT_LECTURE_FIXTURE_PORT": str(args.fixture_port),
           "LABVOLT_FIXTURE_EXPLANATIONS": "1", "LABVOLT_FIXTURE_FAILURE_RETRIES": "1" if args.retry_failures else "0"}
    os.environ["LABVOLT_FIXTURE_EXPLANATIONS"] = "1"
    os.environ["LABVOLT_FIXTURE_LECTURE_RENDEZVOUS"] = "1"
    Handler.fresh_items = {}
    Handler.fresh_activities = {}
    Handler.fresh_requirements = {}
    Handler.fresh_source_version = ""
    # Every HTTP/ENet scenario uses fresh generation. Export and compile the
    # exact selected source before either Main peer starts, including full
    # weeks and representative runs that do not request a source subset.
    export_path = args.output / "fresh-fixture-export.json"
    export_command = [str(args.godot), "--headless", "--path", str(ROOT), "--script",
                      "res://tests/campus/academics/export_dynamic_lecture_fixtures.gd", "--", str(export_path)]
    if not args.source_subset:
        export_command += [f"--course={args.course}", f"--week={args.week}", f"--teacher={args.teacher}"]
    exported = subprocess.run(export_command, cwd=ROOT, env=env, text=True, encoding="utf-8",
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
    (args.output / "fixture-export.log").write_text(exported.stdout, encoding="utf-8")
    if exported.returncode or "DYNAMIC_LECTURE_FIXTURES PASS" not in exported.stdout or "SCRIPT ERROR:" in exported.stdout:
        raise RuntimeError("Fresh fixture production compilation failed; see fixture-export.log\n" + exported.stdout[-12000:])
    # Godot writes UTF-8; Windows' locale encoding corrupts mathematical
    # symbols or rejects valid exports before the exact source guards run.
    args.fixture_export = json.loads(export_path.read_text(encoding="utf-8"))
    if args.fixture_export.get("errors") or not args.fixture_export.get("items"):
        raise RuntimeError("Fresh fixture export retained validation errors or contained no instruction")
    source_ids = args.fixture_export["source_ids"]
    if not source_ids or len(set(source_ids)) != len(source_ids) or set(source_ids) != set(args.fixture_export["items"]):
        raise RuntimeError("Fresh fixture did not cover every unchanged selected requirement")
    for field in ("validation", "source_requirements"):
        id_key = "fact_id" if field == "validation" else "id"
        row_ids = [row.get(id_key) for row in args.fixture_export.get(field, [])]
        if len(row_ids) != len(source_ids) or set(row_ids) != set(source_ids):
            raise RuntimeError(f"Fresh fixture {field} did not verify every selected requirement exactly once")
    if any(row.get("compiled") is not True or row.get("source_unchanged") is not True for row in args.fixture_export["validation"]):
        raise RuntimeError("Fresh fixture export did not verify its source and presentation")
    Handler.fresh_items = args.fixture_export["items"]
    Handler.fresh_activities = args.fixture_export.get("activities", {})
    Handler.fresh_requirements = {fact["id"]: fact for fact in args.fixture_export["source_requirements"]}
    Handler.fresh_source_version = args.fixture_export.get("source_version", "")
    display = None
    class QuietHandler(Handler):
        def log_message(self, *_args):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", args.fixture_port), QuietHandler)
    server.daemon_threads = True
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        if args.native:
            display = subprocess.Popen(["Xorg", f":{args.xorg_display}", "-config", "/etc/X11/xorg.conf",
                "-noreset", "-ac", "-listen", "tcp", "-nolisten", "unix", "-nolisten", "local",
                "-logfile", str(args.output / "xorg.log")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            env.update(DISPLAY=f"127.0.0.1:{args.xorg_display}", LIBGL_ALWAYS_SOFTWARE="1", LP_NUM_THREADS="4")
            time.sleep(1)
            if display.poll() is not None:
                raise RuntimeError("Native display did not start")
        results = [run_pair(args, route, env) for route in (("formal", "room") if args.route == "both" else (args.route,))]
        return 0 if all(result["passed"] for result in results) else 1
    finally:
        server.shutdown()
        server.server_close()
        stop(display)


if __name__ == "__main__":
    raise SystemExit(main())
