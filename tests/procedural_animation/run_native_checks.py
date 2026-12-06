"""Run bounded native-renderer checks in an isolated dummy Xorg display.

Artifacts contain only the production presentation viewports and test profiles.
No AI calls, user desktop capture, real microphone or speaker output is used.
"""
from __future__ import annotations
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
KNOWN_ERRORS = (
    'ERROR: No GDExtension library found for current OS and architecture (linux.x86_64) in configuration file: res://cef_artifacts/gdcef.gdextension',
    "ERROR: GDExtension dynamic library not found: 'res://cef_artifacts/gdcef.gdextension'.",
    "ERROR: Error loading extension: 'res://cef_artifacts/gdcef.gdextension'.",
)

def stop(process: subprocess.Popen) -> None:
    if process.poll() is not None:
        return
    process.terminate()
    try:
        process.wait(timeout=3)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=3)

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', required=True)
    parser.add_argument('--dotnet-root', type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--display', type=int, help='Start isolated dummy Xorg; omit to use an existing DISPLAY, including xvfb-run.')
    parser.add_argument('--cases', nargs='+', default=['test_rendering_diagnostics', 'test_spatial_v2'])
    parser.add_argument('--timeout', type=float, default=90)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    for name in args.cases:
        if not name.startswith('test_') or not name.replace('_', '').isalnum() or not (ROOT / 'tests/procedural_animation' / f'{name}.gd').is_file():
            parser.error(f'Unknown procedural animation test: {name}')
    server = None
    results = []
    try:
        if args.display is not None:
            server = subprocess.Popen(['Xorg', f':{args.display}', '-config', '/etc/X11/xorg.conf', '-noreset', '-ac', '-listen', 'tcp', '-nolisten', 'unix', '-nolisten', 'local', '-logfile', str(output / 'xorg.log')], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            deadline = time.monotonic() + 10
            while True:
                if server.poll() is not None or time.monotonic() >= deadline:
                    raise RuntimeError('Isolated native test display did not start')
                try:
                    with socket.create_connection(('127.0.0.1', 6000 + args.display), timeout=.2):
                        break
                except OSError:
                    time.sleep(.1)
        elif not os.environ.get('DISPLAY'):
            raise RuntimeError('Native capture requires DISPLAY or --display for isolated Xorg.')
        for case in args.cases:
            destination = output / case
            destination.mkdir(exist_ok=True)
            env = os.environ.copy()
            for key in ['OPENAI_API_KEY', 'LABVOLT_OPENAI_FIXTURE_PORT', 'LABVOLT_TEST_OPENAI_TLS', 'LABVOLT_SPEECH_PROVIDER']:
                env.pop(key, None)
            env.update(LIBGL_ALWAYS_SOFTWARE='1', LABVOLT_CAPTURE_VISUALS='1', LABVOLT_GEOMETRY_OUTPUT=str(destination), XDG_DATA_HOME=str(destination / 'profile'), APPDATA=str(destination / 'profile'), LOCALAPPDATA=str(destination / 'profile'))
            if args.display is not None:
                env['DISPLAY'] = f'127.0.0.1:{args.display}'
            if args.dotnet_root:
                env['DOTNET_ROOT'] = str(args.dotnet_root.resolve())
                env['PATH'] = env['DOTNET_ROOT'] + os.pathsep + env.get('PATH', '')
            log_path = destination / 'native.log'
            start = time.monotonic()
            timed_out = False
            with log_path.open('w', encoding='utf-8') as log:
                process = subprocess.Popen([args.godot, '--path', str(ROOT), '--audio-driver', 'Dummy', '--max-fps', '60', '--rendering-method', 'gl_compatibility', '--script', f'res://tests/procedural_animation/{case}.gd'], env=env, stdout=log, stderr=subprocess.STDOUT)
                while process.poll() is None:
                    text = log_path.read_text(encoding='utf-8', errors='replace')
                    if 'SCRIPT ERROR:' in text or time.monotonic() - start > args.timeout:
                        timed_out = time.monotonic() - start > args.timeout
                        stop(process)
                        break
                    time.sleep(.15)
            text = log_path.read_text(encoding='utf-8', errors='replace')
            errors = [line for line in text.splitlines() if ('SCRIPT ERROR:' in line or line.startswith('ERROR:')) and line not in KNOWN_ERRORS]
            passed = process.returncode == 0 and ' PASS' in text and not errors and not timed_out
            result = {'case': case, 'passed': passed, 'exit_code': process.returncode, 'seconds': round(time.monotonic() - start, 2), 'timed_out': timed_out, 'errors': errors, 'log': str(log_path)}
            results.append(result)
            print(json.dumps(result), flush=True)
    finally:
        if server is not None:
            stop(server)
        (output / 'results.json').write_text(json.dumps({'native_renderer': True, 'ai_calls': False, 'results': results}, indent=2) + '\n')
    return 0 if results and all(result['passed'] for result in results) else 1

if __name__ == '__main__':
    raise SystemExit(main())
