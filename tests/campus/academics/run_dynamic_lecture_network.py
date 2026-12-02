#!/usr/bin/env python3
"""Real Main-scene ENet peers, with an explicitly local OpenAI HTTP fixture.

The fixture supplies authored JSON, mocked semantic judgments and a one-second
tone for TTS transport. It cannot establish real model quality or voice quality.
Both game processes, HTTP server and optional Xorg share one loopback namespace.
"""
from __future__ import annotations

import argparse
import collections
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
from openai_fixture_server import Handler
from run_menu_routes import inspect, stop


def sample_process(pid: int) -> dict:
    """Full game process, including renderer and the C# runtime; Linux only."""
    try:
        stat = Path(f"/proc/{pid}/stat").read_text().split(") ", 1)[1].split()
        status = Path(f"/proc/{pid}/status").read_text()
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
                ("Create the COMPLETE ordered teaching plan", "segment_plan"),
                ("Check these proposed teaching minisegments", "segment_review"),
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
    output.mkdir(parents=True, exist_ok=True)
    Handler.requests.clear()
    Handler.request_sequence = 0
    Handler.request_limit = 4096
    Handler.lecture_failures = {"segment_plan": 2 if args.retry_failures else 0,
                                "assessment": 3 if args.retry_failures else 0}
    records = []
    result = {"route": route, "native_rendering": args.native,
              "provider": "local HTTP fixture; semantic review mocked; one-second TTS tone",
              "guest_question_fixture_delay_ms": 1000,
              "failure_injection": args.retry_failures, "course": args.course, "requested_teacher": args.teacher,
              "visual_questions": args.visual_questions}
    started = time.monotonic()
    try:
        for role in ("host", "guest"):
            check_stop_request(args.output)
            profile = output / (role + "-user-data")
            profile.mkdir(exist_ok=True)
            peer_env = {**env, "XDG_DATA_HOME": str(profile), "APPDATA": str(profile),
                        "LOCALAPPDATA": str(profile), "LABVOLT_LECTURE_CAPTURE": str(output / role)}
            command = [str(args.godot), "--path", str(ROOT), "--audio-driver", "Dummy", "--max-fps", "60"]
            command += ["--rendering-method", "gl_compatibility", "--resolution", "1280x720"] if args.native else ["--headless"]
            command += ["--script", "res://tests/campus/academics/test_dynamic_lecture_network.gd", "--", role, route]
            log_path = output / f"{role}.log"
            with log_path.open("w") as log:
                process = subprocess.Popen(command, cwd=ROOT, env=peer_env, stdout=log, stderr=subprocess.STDOUT)
            record = {"role": role, "process": process, "log": log_path,
                      "peak_rss_bytes": 0, "cpu_seconds": 0.0}
            records.append(record)
            if role == "host":
                ready_by = time.monotonic() + 120
                while time.monotonic() < ready_by and process.poll() is None:
                    check_stop_request(args.output)
                    content = log_path.read_text(errors="replace")
                    if "SCRIPT ERROR:" in content:
                        raise RuntimeError("Host startup script error; see host.log")
                    if "DYNAMIC_LECTURE_HOST_READY" in content:
                        break
                    time.sleep(.1)
                if "DYNAMIC_LECTURE_HOST_READY" not in log_path.read_text(errors="replace"):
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
                content = record["log"].read_text(errors="replace")
                if "SCRIPT ERROR:" in content or "DYNAMIC_LECTURE FAIL" in content:
                    raise RuntimeError(f"{record['role']} reported a classroom error; see its log")
                if record["process"].poll() not in (None, 0):
                    raise RuntimeError(f"{record['role']} exited unsuccessfully")
            if time.monotonic() - last_progress >= 20:
                lines = [line for line in records[0]["log"].read_text(errors="replace").splitlines()
                         if line.startswith("DYNAMIC_LECTURE")]
                print(f"{route}: {lines[-1] if lines else 'loading'}", flush=True)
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
            content = record["log"].read_text(errors="replace")
            checked = inspect(content, expected)
            checked["pass_found"] = any(line == expected or line.startswith(expected + " ")
                                        for line in content.splitlines())
            before = record["exit_code_before_cleanup"]
            checked.update(role=record["role"], exit_code=record["process"].returncode,
                           exit_code_before_cleanup=before, cleanup_required=before is None,
                           peak_rss_bytes=record["peak_rss_bytes"], cpu_seconds=record["cpu_seconds"])
            if before is not None and before < 0:
                try:
                    checked["termination_signal"] = signal.Signals(-before).name
                except ValueError:
                    checked["termination_signal"] = str(-before)
            result["peers"].append(checked)
        result["passed"] = ("failure" not in result and len(result["peers"]) == 2
                            and all(peer["exit_code_before_cleanup"] == 0 and peer["pass_found"]
                                    and not peer["unexpected_errors"] for peer in result["peers"]))
        result["wall_seconds"] = time.monotonic() - started
        with Handler.request_lock:
            result["fixture_request_counts"] = request_counts(Handler.requests)
            result["fixture_requests_total"] = Handler.request_sequence
        (output / "result.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2), flush=True)
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--dotnet-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--route", choices=("formal", "room", "both"), default="both")
    parser.add_argument("--timeout", type=float, default=1000)
    parser.add_argument("--native", action="store_true")
    parser.add_argument("--xorg-display", type=int, default=120)
    parser.add_argument("--retry-failures", action="store_true")
    parser.add_argument("--visual-questions", action="store_true", help="Request actual series/parallel board drawings and a follow-up during instruction")
    parser.add_argument("--course", choices=("ETY155", "ELM253"), default="ETY155")
    parser.add_argument("--teacher", default="mr_stone", help="Teacher selected through the ordinary classroom desk route")
    parser.add_argument("--network-port", type=int, default=26370)
    parser.add_argument("--fixture-port", type=int, default=28773)
    args = parser.parse_args()
    if any(not 1024 <= port <= 65535 for port in (args.network_port, args.fixture_port)):
        parser.error("Test ports must be between 1024 and 65535")
    args.output = args.output.resolve()
    args.output.mkdir(parents=True, exist_ok=True)
    env = {**os.environ, "DOTNET_ROOT": str(args.dotnet_root),
           "PATH": str(args.dotnet_root) + os.pathsep + os.environ.get("PATH", ""),
           "LABVOLT_LECTURE_TIMEOUT_SECONDS": str(args.timeout),
           "LABVOLT_LECTURE_NETWORK_PORT": str(args.network_port),
           "LABVOLT_LECTURE_COURSE": args.course, "LABVOLT_LECTURE_TEACHER": args.teacher,
           "LABVOLT_LECTURE_VISUAL_QUESTIONS": "1" if args.visual_questions else "0",
           "LABVOLT_LECTURE_FIXTURE_PORT": str(args.fixture_port),
           "LABVOLT_FIXTURE_EXPLANATIONS": "1", "LABVOLT_FIXTURE_FAILURE_RETRIES": "1" if args.retry_failures else "0"}
    os.environ["LABVOLT_FIXTURE_EXPLANATIONS"] = "1"
    os.environ["LABVOLT_FIXTURE_LECTURE_RENDEZVOUS"] = "1"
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
