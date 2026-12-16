"""Merge tested host slices; ARM64 is remote-only, x86_64 retains Darwin native support."""
import pathlib
import shutil
import subprocess
import sys

repo = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(repo))
from target_gdb_version import gdb_version

arm = repo / 'stage/macosx-arm64/GDB'
x86 = repo / 'stage/macosx/GDB'
destination = repo / 'stage/macosx-universal/GDB'
if destination.exists():
    shutil.rmtree(destination)
shutil.copytree(arm, destination)
for relative in [pathlib.Path('bin/gdb'), *[p.relative_to(arm) for p in (arm / 'lib').glob('*.dylib')]]:
    subprocess.run(['/usr/bin/lipo', '-create', str(arm / relative), str(x86 / relative),
                    '-output', str(destination / relative)], check=True)
    architectures = subprocess.check_output(['/usr/bin/lipo', '-archs', str(destination / relative)], text=True).split()
    if set(architectures) != {'arm64', 'x86_64'}:
        raise RuntimeError(f'Unexpected slices in {relative}: {architectures}')
for architecture in ('arm64', 'x86_64'):
    result = subprocess.run(['/usr/bin/arch', f'-{architecture}', str(destination / 'bin/gdb'),
                             '-q', '-nx', '--interpreter=mi2'],
                            input='-gdb-version\n-gdb-exit\n', text=True,
                            capture_output=True, timeout=30, check=True)
    if '^done' not in result.stdout or gdb_version not in result.stdout:
        raise RuntimeError(f'{architecture} MI smoke test failed')
subprocess.run(['python3', str(repo / 'scripts/package.py'), '--platform', 'macosx',
                '--version', gdb_version,
                '--root', str(destination), '--output',
                str(repo / f"artifacts/gdb_macosx_{gdb_version}.zip")], check=True)
