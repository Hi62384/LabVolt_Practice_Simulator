"""Export real production evidence and replay it in a fresh Godot instance.

The fixtures are deterministic test scenes, not claims of live model quality.
Also tests ZIP traversal, size/depth/image limits and corrupt package data.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import socket
import struct
import subprocess
import time
import zipfile

ROOT = Path(__file__).resolve().parents[2]
KNOWN_ERRORS = (
    'ERROR: No GDExtension library found for current OS and architecture (linux.x86_64) in configuration file: res://cef_artifacts/gdcef.gdextension',
    "ERROR: GDExtension dynamic library not found: 'res://cef_artifacts/gdcef.gdextension'.",
    "ERROR: Error loading extension: 'res://cef_artifacts/gdcef.gdextension'.",
)


def write_zip(path: Path, files: dict[str, bytes], manifest=True) -> None:
    files = files.copy()
    if manifest:
        entries = [{"path": name, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()} for name, data in files.items()]
        files['manifest.json'] = json.dumps({"format": "labvolt.animation_debug", "schema_version": 1, "files": entries}).encode()
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as archive:
        for name, data in files.items():
            archive.writestr(name, data)


def malformed(destination: Path) -> None:
    destination.mkdir(exist_ok=True)
    base = {'animation.json': b'{"schema_version":1,"scenes":[]}', 'timeline.json': b'{}'}
    write_zip(destination / 'traversal.zip', base | {'../escape.txt': b'bad'})
    write_zip(destination / 'absolute.zip', base | {'/escape.txt': b'bad'})
    write_zip(destination / 'windows_path.zip', base | {'C:\\escape.txt': b'bad'})
    write_zip(destination / 'oversized_expansion.zip', base | {'generation/large.txt': b'x' * (16 * 1024 * 1024 + 1)})
    write_zip(destination / 'json_depth.zip', base | {'generation/deep.json': b'[' * 80 + b'0' + b']' * 80})
    png = b'\x89PNG\r\n\x1a\n' + struct.pack('>I', 13) + b'IHDR' + struct.pack('>II', 100000, 100000)
    write_zip(destination / 'image_dimensions.zip', base | {'visuals/bomb.png': png})
    write_zip(destination / 'unknown_version.zip', base | {'manifest.json': b'{"format":"labvolt.animation_debug","schema_version":999}'}, False)
    write_zip(destination / 'hash_mismatch.zip', base | {'manifest.json': b'{"format":"labvolt.animation_debug","schema_version":1,"files":[{"path":"animation.json","bytes":1,"sha256":"bad"}]}'}, False)
    write_zip(destination / 'executable.zip', base | {'run.gd': b'extends SceneTree'})
    write_zip(destination / 'bad_json.zip', base | {'generation/invalid.json': b'{oops'})
    write_zip(destination / 'missing_manifest.zip', base, False)
    (destination / 'corrupt.zip').write_bytes(b'PK-not-a-zip')


def stop(process: subprocess.Popen) -> None:
    if process.poll() is not None:
        return
    process.terminate()
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=5)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot', required=True)
    parser.add_argument('--dotnet-root', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--native', action='store_true')
    parser.add_argument('--display', type=int, help='Start an isolated dummy Xorg display; omit to use DISPLAY (for example xvfb-run).')
    parser.add_argument('--timeout', type=float, default=180)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    malformed(output / 'malformed')
    env = os.environ.copy()
    for name in ('OPENAI_API_KEY', 'LABVOLT_OPENAI_FIXTURE_PORT', 'LABVOLT_TEST_OPENAI_TLS', 'LABVOLT_SPEECH_PROVIDER'):
        env.pop(name, None)
    env.update(DOTNET_ROOT=str(args.dotnet_root.resolve()), LABVOLT_DEBUG_PACKAGE_OUTPUT=str(output), LABVOLT_DEBUG_MALFORMED=str(output / 'malformed'))
    env['PATH'] = env['DOTNET_ROOT'] + os.pathsep + env.get('PATH', '')
    display = None
    results = []
    try:
        if args.native and args.display is not None:
            display = subprocess.Popen(['Xorg', f':{args.display}', '-config', '/etc/X11/xorg.conf', '-noreset', '-ac', '-listen', 'tcp', '-nolisten', 'unix', '-nolisten', 'local', '-logfile', str(output / 'xorg.log')], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            deadline = time.monotonic() + 10
            while True:
                if display.poll() is not None or time.monotonic() > deadline:
                    raise RuntimeError('Native display did not start')
                try:
                    with socket.create_connection(('127.0.0.1', 6000 + args.display), timeout=.2):
                        break
                except OSError:
                    time.sleep(.1)
            env.update(DISPLAY=f'127.0.0.1:{args.display}', LIBGL_ALWAYS_SOFTWARE='1')
        if args.native and not env.get('DISPLAY'):
            raise RuntimeError('Native capture requires DISPLAY or --display for isolated Xorg.')
        for phase in ('export', 'fresh_replay'):
            profile = output / f'{phase}-profile'
            profile.mkdir(exist_ok=True)
            env.update(XDG_DATA_HOME=str(profile), APPDATA=str(profile), LOCALAPPDATA=str(profile))
            if phase == 'fresh_replay':
                if not results[-1]['passed']:
                    break
                env['LABVOLT_DEBUG_REPLAY_PACKAGE'] = (output / 'package_path.txt').read_text()
            command = [args.godot, '--path', str(ROOT), '--audio-driver', 'Dummy', '--max-fps', '60']
            command += ['--rendering-method', 'gl_compatibility'] if args.native else ['--headless']
            command += ['--script', 'res://tests/animation_world/test_debug_package.gd']
            log_path = output / f'{phase}.log'
            started = time.monotonic()
            with log_path.open('w') as log:
                process = subprocess.Popen(command, cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT)
                while process.poll() is None:
                    text = log_path.read_text(errors='replace')
                    if 'SCRIPT ERROR:' in text or time.monotonic() - started > args.timeout:
                        stop(process)
                        break
                    time.sleep(.15)
            text = log_path.read_text(errors='replace')
            errors = [line for line in text.splitlines() if ('SCRIPT ERROR:' in line or line.startswith('ERROR:')) and line not in KNOWN_ERRORS]
            passed = process.returncode == 0 and 'ANIMATION_DEBUG_PACKAGE PASS' in text and not errors
            result = {'phase': phase, 'passed': passed, 'exit_code': process.returncode, 'seconds': round(time.monotonic() - started, 2), 'errors': errors}
            results.append(result)
            print(json.dumps(result), flush=True)
    finally:
        if display:
            stop(display)
        (output / 'summary.json').write_text(json.dumps({'native': args.native, 'live_provider_calls': False, 'results': results}, indent=2))
    return 0 if len(results) == 2 and all(row['passed'] for row in results) else 1


if __name__ == '__main__':
    raise SystemExit(main())
