#!/usr/bin/python3 -I
"""Tune only the primary builder invoked by the private graph-only Ninja pass."""
import os
from pathlib import Path
import sys

RULE = b'rule g.bootstrap.build.ninja\n'
MARKER = b'env -i ${env} "$$BUILDER"'
GO_ENV = b'GOGC=150 GOMEMLIMIT=34GiB GODEBUG=gctrace=1'

def rewrite(data):
    if data.count(RULE) != 1 or data.count(MARKER) != 1:
        raise ValueError('expected exactly one pinned rule and env marker')
    block = data.split(RULE, 1)[1].split(b'\n\n', 1)[0]
    if not any(line.startswith(b'    command = ') and MARKER in line for line in block.splitlines()):
        raise ValueError('marker outside pinned rule command')
    return data.replace(MARKER, MARKER.replace(b'env -i ', b'env -i '+GO_ENV+b' ', 1), 1)

def select(args):
    if args.count('-f') != 1:
        raise ValueError('expected one -f argument')
    i=args.index('-f')+1
    if i>=len(args): raise ValueError('missing manifest argument')
    src=Path(args[i]); target=src.with_name('build.custom_cancunn.ninja')
    if src!=Path('out/soong/bootstrap.ninja') or args[-1]!=str(target):
        raise ValueError('not the approved relative-OUT graph invocation')
    allowed = {('-d','keepdepfile'),('-d','stats'),('-o','usesphonyoutputs=yes'),
               ('-o','preremoveoutputs=yes'),('-w','dupbuild=err'),('-w','outputdir=err'),
               ('-w','missingoutfile=err'),('-j','10'),('--frontend_file','out/.ninja_fifo'),
               ('-f',str(src))}
    options = list(zip(args[:-1:2],args[1:-1:2]))
    if len(args)%2!=1 or len(set(options))!=len(options) or not set(options)<=allowed:
        raise ValueError('unexpected Ninja option or additional target')
    return i,src

def pressure_window(seconds, high_events, user_usec, full_psi_usec=None):
    """Flag sustained reclaim plus low user-mode work, not single high events."""
    return seconds>=90 and high_events>=100*seconds and user_usec<250_000*seconds and (full_psi_usec is None or full_psi_usec>=200_000*seconds)

def main(args):
    i,src=select(args)
    dest=src.with_name('bootstrap.gc150.ninja')
    with dest.open('xb') as f: f.write(rewrite(src.read_bytes()))
    ninja=Path('out/.graph-gc-ninja/bin/ninja').resolve(strict=True)
    args[i]=str(dest)
    print(f'GRAPH_GC_INJECT manifest={dest} {GO_ENV.decode()}',flush=True)
    os.execv(ninja,[str(ninja),*args])

if __name__=='__main__': main(sys.argv[1:])
