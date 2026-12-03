from __future__ import annotations
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import time

project = Path('/workspace/scratch/4583e44c3386/LabVolt')
output = project.parent / 'qa-evidence/runtime-benchmark'
output.mkdir(parents=True, exist_ok=True)
runner_path = project / 'tests/campus/academics/run_classroom_runtime_benchmark.py'
spec = importlib.util.spec_from_file_location('runtime_runner', runner_path)
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)
fixture = project / 'tests/campus/academics/test_classroom_runtime_benchmark.gd'
godot = project.parent / 'tools/Godot_v4.5.1-stable_mono_linux_x86_64/Godot_v4.5.1-stable_mono_linux.x86_64'
dotnet = project.parent / 'tools/dotnet'
env = os.environ.copy()
env.pop('OPENAI_API_KEY', None)
env.update(DOTNET_ROOT=str(dotnet), PATH=str(dotnet) + os.pathsep + env.get('PATH', ''),
           LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='4', DISPLAY='127.0.0.1:125',
           XDG_DATA_HOME=str(output / 'userdata'), APPDATA=str(output / 'userdata'),
           LOCALAPPDATA=str(output / 'userdata'),
           LABVOLT_RUNTIME_BENCHMARK_OUTPUT=str(output / 'result.json'),
           LABVOLT_RUNTIME_BENCHMARK_REVISION=runner.revision(project))
command = [str(godot), '--path', str(project), '--audio-driver', 'Dummy',
           '--script', 'res://tests/campus/academics/test_classroom_runtime_benchmark.gd',
           '--rendering-method', 'gl_compatibility', '--', 'seconds=6', 'cycles=8']
server = None
with (output / 'xorg-launch.log').open('w') as xlog:
    try:
        server = subprocess.Popen(['/usr/bin/Xorg', ':125', '-config', '/etc/X11/xorg.conf',
            '-noreset', '-ac', '-listen', 'tcp', '-nolisten', 'unix', '-nolisten', 'local',
            '-logfile', str(output / 'xorg.log')], stdout=xlog, stderr=subprocess.STDOUT)
        deadline = time.monotonic() + 12
        while True:
            if server.poll() is not None:
                raise RuntimeError('Xorg exited; inspect xorg-launch.log')
            try:
                with socket.create_connection(('127.0.0.1', 6125), .2):
                    break
            except OSError:
                if time.monotonic() >= deadline:
                    raise RuntimeError('Xorg did not become ready')
                time.sleep(.1)
        before = runner.source_receipt(project)
        head = runner.revision(project)
        print('RUN final sources ' + head + ' native Xorg125, 6 seconds/window, 8 cleanup cycles', flush=True)
        started = time.monotonic()
        with (output / 'engine.log').open('w') as log:
            completed = subprocess.run(command, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=360)
        elapsed = time.monotonic() - started
        after = runner.source_receipt(project)
        text = (output / 'engine.log').read_text()
        known = {
            'ERROR: No GDExtension library found for current OS and architecture (linux.x86_64) in configuration file: res://cef_artifacts/gdcef.gdextension',
            "ERROR: GDExtension dynamic library not found: 'res://cef_artifacts/gdcef.gdextension'.",
            "ERROR: Error loading extension: 'res://cef_artifacts/gdcef.gdextension'.",
        }
        unexpected = [line for line in text.splitlines() if line.startswith('ERROR:') and line not in known]
        changed = sorted(key for key in before.keys() | after.keys() if before.get(key) != after.get(key))
        receipt = {'head': head, 'head_after': runner.revision(project), 'sha256': before,
                   'changed_during_run': changed, 'LP_NUM_THREADS': env['LP_NUM_THREADS'],
                   'scope': 'Game scripts, C# sources, scenes and project settings; exact before/after hashes.'}
        (output / 'source-receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
        evidence = {'passed': completed.returncode == 0 and not unexpected and not changed
                    and 'SCRIPT ERROR' not in text and 'Assertion failed' not in text
                    and 'CLASSROOM_RUNTIME_BENCHMARK PASS' in text,
                    'returncode': completed.returncode, 'elapsed_seconds': elapsed,
                    'unexpected_errors': unexpected, 'changed_during_run': changed,
                    'known_environment_exclusions': [line for line in text.splitlines() if line in known],
                    'command': command, 'fixture_sha256': hashlib.sha256(fixture.read_bytes()).hexdigest(),
                    'runner_sha256': hashlib.sha256(runner_path.read_bytes()).hexdigest(),
                    'live_ai': False, 'native': True, 'LP_NUM_THREADS': 4,
                    'scope': 'One final-source measurement using the existing unmodified production benchmark. No baseline comparison, live provider, target-PC GPU or speech-generation claim.'}
        (output / 'verification.json').write_text(json.dumps(evidence, indent=2) + '\n')
        if (output / 'result.json').exists():
            report = json.loads((output / 'result.json').read_text())
            summary = runner.summarize(report)
            summary['method'] = evidence
            (output / 'summary.json').write_text(json.dumps(summary, indent=2) + '\n')
        print(json.dumps(evidence), flush=True)
        if not evidence['passed']:
            raise RuntimeError('Final-source benchmark failed; inspect engine.log and verification.json')
    finally:
        if server is not None:
            server.terminate()
            try:
                server.wait(timeout=5)
            except subprocess.TimeoutExpired:
                server.kill()
                server.wait()
