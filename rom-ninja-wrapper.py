#!/usr/bin/python3 -I
"""Intercept the bootstrap ninja invocation and inject Go GC tuning into the
soong_build rule's sanitized environment; pass every other invocation through
to the staged real ninja unchanged. Adapted from the proven graph-run wrapper."""
import os
import sys
import tempfile
from pathlib import Path

RULE = b'rule g.bootstrap.build.ninja\n'
MARKER = b'env -i ${env} "$$BUILDER"'
GO_ENV = b'GOGC=150 GOMEMLIMIT=34GiB GODEBUG=gctrace=1'
REAL = Path(sys.argv[-1]) if False else None
import json
REAL = Path(json.loads(os.environ.get('ROM_REAL_NINJA', '/mnt/aosp-out/cancunn-rom-build-01/out/.rom-ninja/bin/ninja')))


def passthrough(args):
    os.execv(str(REAL), [str(REAL), *args])


def main():
    args = sys.argv[1:]
    fidx = None
    for i, a in enumerate(args):
        if a == '-f' and i + 1 < len(args):
            fidx = i + 1
            break
    if fidx is None:
        passthrough(args)
    src = Path(args[fidx])
    try:
        data = src.read_bytes()
    except OSError:
        passthrough(args)
    if data.count(RULE) != 1 or data.count(MARKER) != 1:
        passthrough(args)
    block = data.split(RULE, 1)[1].split(b'\n\n', 1)[0]
    if not any(line.startswith(b'    command = ') and MARKER in line for line in block.splitlines()):
        raise SystemExit('marker outside pinned rule command')
    rewritten = data.replace(MARKER, MARKER.replace(b'env -i ', b'env -i ' + GO_ENV + b' ', 1), 1)
    tmp = None
    with tempfile.NamedTemporaryFile(dir=str(src.parent), prefix='.bootstrap-gc-', delete=False, suffix='.ninja') as t:
        t.write(rewritten)
        tmp = Path(t.name)
    os.chmod(tmp, 0o444)
    newargs = list(args)
    newargs[fidx] = str(tmp)
    os.execv(str(REAL), [str(REAL), *newargs])


main()
