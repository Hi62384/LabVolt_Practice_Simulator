"""Guarded full-Main host/client official assessment replay check."""
import ctypes
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[3]
GODOT = ROOT / "runtime" / "Godot_v4.5.1-stable_win64_console.exe"
if not GODOT.exists():
    GODOT = ROOT / "runtime" / "Godot_v4.5.1-stable_mono_win64" / "Godot_v4.5.1-stable_mono_win64_console.exe"
SCRIPT = "res://tests/campus/academics/test_room_class_replay_network.gd"
MIN_AVAILABLE_MB = 3000


class MemoryStatus(ctypes.Structure):
    _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong),
               ("total_physical", ctypes.c_ulonglong), ("available_physical", ctypes.c_ulonglong),
               ("total_page_file", ctypes.c_ulonglong), ("available_page_file", ctypes.c_ulonglong),
               ("total_virtual", ctypes.c_ulonglong), ("available_virtual", ctypes.c_ulonglong),
               ("available_extended", ctypes.c_ulonglong)]


def available_mb():
    status = MemoryStatus()
    status.length = ctypes.sizeof(status)
    if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status)):
        raise OSError("Could not read available memory")
    return status.available_physical // (1024 * 1024)


def main():
    assessment_only = "--formal-assessment" in sys.argv[1:]
    room_provider = "--room-provider" in sys.argv[1:]
    explanations = "--explanations" in sys.argv[1:]
    classmates = "--classmates" in sys.argv[1:]
    authored = "--authored" in sys.argv[1:]
    fixture_enabled = room_provider or "--formal-provider" in sys.argv[1:]
    formal = assessment_only or fixture_enabled or "--formal" in sys.argv[1:]
    script = "res://tests/campus/academics/test_formal_lecture_network.gd" if formal else SCRIPT
    marker = "FORMAL_LECTURE" if formal else "ROOM_REPLAY"
    if os.name != "nt" or not GODOT.exists():
        print("Bundled Windows Godot runtime required", file=sys.stderr)
        return 2
    free = available_mb()
    if free < MIN_AVAILABLE_MB:
        print(f"DEFERRED: {free} MiB free; full-scene peers require {MIN_AVAILABLE_MB} MiB")
        return 3
    with tempfile.TemporaryDirectory(prefix="full-room-replay-", dir=ROOT / ".godot", ignore_cleanup_errors=True) as work:
        processes = []
        outputs = []
        fixture = None
        try:
            if fixture_enabled:
                env = os.environ.copy()
                env["LABVOLT_OPENAI_FIXTURE_PORT"] = "28773"
                if explanations:
                    env["LABVOLT_FIXTURE_EXPLANATIONS"] = "1"
                if authored:
                    env["LABVOLT_FIXTURE_AUTHORED"] = "1"
                fixture = subprocess.Popen(
                    [sys.executable, str(ROOT / "tests/campus/ai/openai_fixture_server.py")],
                    cwd=ROOT, env=env,
                )
            for role in ("host", "client"):
                appdata = Path(work) / role
                appdata.mkdir()
                log = open(Path(work) / f"{role}.log", "w+", encoding="utf-8")
                outputs.append((role, log))
                env = os.environ.copy()
                env["APPDATA"] = str(appdata)
                test_args = [role, "assessment"] if assessment_only else [role]
                if fixture_enabled:
                    test_args.append("provider")
                if room_provider:
                    test_args.append("room")
                if explanations:
                    test_args.append("explanations")
                if classmates:
                    test_args.append("classmates")
                if authored:
                    test_args.append("authored")
                proc = subprocess.Popen([str(GODOT), "--headless", "--path", str(ROOT), "--script", script, "--", *test_args],
                                        cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT)
                processes.append((role, proc))
                if role == "host":
                    ready_by = time.monotonic() + 55
                    while time.monotonic() < ready_by:
                        log.flush()
                        if f"{marker}_HOST_READY" in Path(log.name).read_text(encoding="utf-8"):
                            break
                        if proc.poll() is not None:
                            break
                        time.sleep(.1)
                    if f"{marker}_HOST_READY" not in Path(log.name).read_text(encoding="utf-8"):
                        print("Host failed to become ready")
                        print(Path(log.name).read_text(encoding="utf-8")[-4500:])
                        return 1
            deadline = time.monotonic() + (720 if formal and not assessment_only else 240 if assessment_only else 150)
            while time.monotonic() < deadline and any(p.poll() is None for _, p in processes):
                if any(p.poll() not in (None, 0) for _, p in processes):
                    break
                time.sleep(.2)
            ok = True
            for role, proc in processes:
                if proc.poll() is None:
                    proc.terminate()
                    ok = False
                proc.wait(timeout=5)
                print(f"{role}: exit {proc.returncode}")
                ok = ok and proc.returncode == 0
            for role, log in outputs:
                log.flush(); log.seek(0)
                content = log.read()
                ok = ok and f"{marker}_{role.upper()} PASS" in content and "SCRIPT ERROR" not in content
                if len(content) > 12000:
                    content = content[:4000] + "\n... log truncated ...\n" + content[-8000:]
                print(f"{role} log:\n{content}")
            if ok and not formal:
                for role in ("host", "client"):
                    env = os.environ.copy()
                    env["APPDATA"] = str(Path(work) / role)
                    result = subprocess.run(
                        [str(GODOT), "--headless", "--path", str(ROOT), "--script",
                         "res://tests/campus/academics/test_room_class_replay_restart.gd", "--", role],
                        cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                        text=True, timeout=60,
                    )
                    print(f"{role} restart: exit {result.returncode}\n{result.stdout}")
                    ok = ok and result.returncode == 0 and f"ROOM_REPLAY_RESTART_{role.upper()} PASS" in result.stdout and "SCRIPT ERROR" not in result.stdout
            return 0 if ok else 1
        finally:
            for _, proc in processes:
                if proc.poll() is None:
                    proc.kill(); proc.wait()
            for _, log in outputs:
                log.close()
            if fixture is not None and fixture.poll() is None:
                fixture.terminate()
                fixture.wait(timeout=5)


if __name__ == "__main__":
    raise SystemExit(main())
