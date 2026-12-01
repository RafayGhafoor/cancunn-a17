"""Full ROM build runner for custom_cancunn (make target: otapackage).

Adapted from the proven graph-only runner. Same isolation (ro overlay view,
mode=000 tmpfs covers, unprivileged worker 66333 in private mount/net/pid
namespaces, sealed admission chain, resource monitor). Differences:
 - builds the full ROM into /mnt/aosp-out/cancunn-rom-build-01/out bound onto
   the view (workspace lives directly on the output volume; bounded by the
   200GiB host-free floor, a 310GiB workspace-usage cap and the 15h deadline);
 - real target compilation (no --skip-ninja, no wrapper ninja);
 - Go tuning (GOGC/GOMEMLIMIT/GODEBUG) set directly in the worker environment
   and verified on the real soong_build worker;
 - post-build artifact verification via verify-build.py.
"""
import collections
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess as sp
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import importlib
p = importlib.import_module('rom-preflight')
G, BASE, CTRL, STAGE, SRC, RELAY = p.G, p.BASE, p.CTRL, p.STAGE, p.SRC, p.RELAY
VENDOR_RELAY = p.VRELAY
KSTAGE = p.KSTAGE
UNIT = 'hayden-cancunn-rom-build.service'
UID = 66333
K = 'device/motorola/cancunn-kernels/5.10/kernel-uapi-headers.tar.gz'
GRAPH = 'out/soong/build.custom_cancunn.ninja'  # soong_build detection only
TARGET = 'otapackage'
DEADLINE = 54000  # 15h, mirrors the unit's RuntimeMaxSec
ENV = dict(p.ENV, GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL='/dev/null', GIT_ALLOW_PROTOCOL='', GIT_NO_LAZY_FETCH='1', GIT_OPTIONAL_LOCKS='0')
GO = {'GOGC': '150', 'GOMEMLIMIT': '34GiB', 'GODEBUG': 'gctrace=1'}
need = p.need


def call(*args, **kw):
    return sp.run(args, check=True, env=ENV, **kw)


def timespan(v):
    v = v.strip()
    if v == 'infinity':
        return -1
    m = re.fullmatch(r'([\d.]+)(us|ms|s|min|h)?', v)
    need(m, f'unparseable timespan: {v}')
    n = float(m.group(1))
    return {'us': n/1_000_000, 'ms': n/1_000, 's': n, 'min': n*60, 'h': n*3600, None: n/1_000_000}[m.group(2)]


def counts(cg, f):
    return {k:int(v) for k,v in (line.split() for line in (cg/f).read_text().splitlines())}


def worker(cg):
    for pid in (cg/'cgroup.procs').read_text().split():
        d=Path('/proc')/pid
        try:
            if d.stat().st_uid!=UID or Path(os.readlink(d/'exe')).name!='soong_build': continue
            if GRAPH.encode() not in (d/'cmdline').read_bytes().split(b'\0'): continue
            got=dict(x.split(b'=',1) for x in (d/'environ').read_bytes().split(b'\0') if x.split(b'=',1)[0] in {k.encode() for k in GO})
            affinity=re.search(r'^Cpus_allowed_list:\s*(\S+)',(d/'status').read_text(),re.M)[1]
            need(got=={k.encode():v.encode() for k,v in GO.items()} and affinity=='0-9','real worker tuning mismatch')
            return dict(pid=int(pid),affinity=affinity,env=got)
        except (FileNotFoundError,ProcessLookupError): continue


def prepare(s):
    lower=s/'lower'; view=s/'view'; out=s/'out'; empty=s/'empty-repo'
    for d in (lower,view,empty): d.mkdir(mode=0o755)
    def placeholder(name):
        f=lower/name; f.parent.mkdir(parents=True,exist_ok=True); f.touch(exist_ok=False)
    for name in ('.repo','out'): (lower/name).mkdir(parents=True,exist_ok=True)
    for name in ('build_status.txt',): placeholder(name)
    # No ninja interception this time: full target compilation with the pinned
    # prebuilt ninja (hash-verified by preflight) is the point of this run.
    for d in (out,s/'home',s/'tmp',out/'dist',s/'home/cache',s/'home/go-cache'):
        d.mkdir(mode=0o700); os.chown(d,UID,UID)
    for d in [lower, *[x for x in lower.rglob('*') if x.is_dir()]]:
        d.chmod(0o755)
    for f in lower.rglob('*'):
        if f.is_file(): f.chmod(0o444)
    status=s/'build_status.txt'; status.touch(exist_ok=False); status.chmod(0o600); os.chown(status,UID,UID)


def inside(s):
    """Root-only mount setup in short-lived private mnt/net/PID namespaces."""
    need(os.geteuid()==0 and os.getpid()==1,'inside requires private PID namespace')
    need(s.parent==BASE and s.stat().st_dev==BASE.stat().st_dev,'inside workspace not on the output volume')
    links = [x.split(':', 2)[1].strip() for x in p.run('ip','-o','link','show').splitlines()]
    need(links==['lo'] and not p.run('ip','route','show') and not p.run('ip','-6','route','show'),'not offline')
    need((not Path('/mnt/aosp').is_mount()) or '/dev/sda2' not in p.run('findmnt','-n','-M','/mnt/aosp','-o','SOURCE,FSTYPE'),'unexpected old source mount')
    os.umask(0o022)
    view=s/'view'; lower=s/'lower'; alias=s/'source-ro'
    alias.mkdir(mode=0o755)
    def bind(src,dst,ro=True):
        call('mount','--bind',str(src),str(dst))
        flag='ro' if ro else 'rw'
        call('mount','-o',f'remount,bind,{flag},nosuid,nodev',str(dst))
        need(flag in p.run('findmnt','-n','-M',str(dst),'-o','VFS-OPTIONS').split(','),f'bad bind flags: {dst}')
    bind(SRC,alias)
    call('mount','-t','overlay','overlay','-o',f'ro,nodev,nosuid,lowerdir={lower}:{alias}',str(view))
    need('ro' in p.run('findmnt','-n','-M',str(view),'-o','VFS-OPTIONS').split(','),'view writable')
    bind(s/'empty-repo',view/'.repo')
    # GMS payloads, UAPI archive, staged prebuilt kernel inputs and the grafted
    # Motorola vendor trees are already in the published source and verified by
    # preflight; no runtime binds needed.
    bind(s/'out',view/'out',False)
    bind(s/'build_status.txt',view/'build_status.txt',False)
    # Hide host stage/relay/kernel-stage/control roots from the worker with empty read-only tmpfs.
    for d in (STAGE, RELAY, KSTAGE, CTRL, VENDOR_RELAY):
        call('mount','-t','tmpfs','-o','ro,nosuid,nodev,noexec,size=4k,mode=000','none',str(d))
    smoke='''
set -euo pipefail
chk() { if eval "$2"; then return 0; fi; echo "SMOKE_FAIL_$1" >&2; exit 1; }
chk 01 '[[ $(awk '"'"'/^CapEff:/ {print $2}'"'"' /proc/self/status) == 0000000000000000 ]]'
chk 02 '[[ $(awk '"'"'/^Cpus_allowed_list:/ {print $2}'"'"' /proc/self/status) == 0-9 ]]'
chk 03 '[[ ! -w . && ! -w vendor/custom/config/pixel.mk && ! -w vendor/motorola && ! -w "$K" ]]'
chk 04 '[[ ! -e .repo/manifest.xml && ! -w .repo ]]'
chk 05 '[[ ! -r "$SRC" && ! -r "$RELAY" && ! -r "$VRELAY" && ! -r "$KSTAGE" && ! -r "$CTRL" ]]'
chk 06 'for p in / /root /tmp /var/tmp /run /dev/shm /mnt /mnt/aosp /mnt/aosp-out; do [[ ! -w $p ]] || exit 1; done'
chk 07 '[[ -r vendor/motorola/cancunn/BoardConfigVendor.mk && -r vendor/motorola/mt6855-common/Android.bp && -r "$K" ]]'
chk 08 '[[ -r device/motorola/cancunn-kernels/5.10/Image.gz && -r device/motorola/cancunn-kernels/5.10/dtbo.img && -r device/motorola/cancunn-kernels/5.10/mt6855.dtb && -r device/motorola/cancunn-kernels/5.10/vendor_dlkm.modules.load && -w build_status.txt && -w out ]]'
printf 'full rom build started\\n' > build_status.txt
exec /bin/bash build/soong/soong_ui.bash --make-mode -j10 --skip-metrics-upload TARGET
'''
    smoke=smoke.replace('TARGET',TARGET)
    env=dict(ENV,HOME=str(s/'home'),TMPDIR=str(s/'tmp'),XDG_CACHE_HOME=str(s/'home/cache'),GOCACHE=str(s/'home/go-cache'),
        **GO,
        OUT_DIR='out',DIST_DIR='out/dist',SRC=str(SRC),RELAY=str(RELAY),VRELAY=str(VENDOR_RELAY),KSTAGE=str(KSTAGE),CTRL=str(CTRL),K=K,
        TARGET_PRODUCT='custom_cancunn',CUSTOM_BUILD='cancunn',TARGET_RELEASE='cp2a',TARGET_BUILD_VARIANT='userdebug',
        TARGET_PREBUILT_KERNEL_HEADERS=K,USE_RBE='false',USE_GOMA='false',GOMAXPROCS='10',PYTHONDONTWRITEBYTECODE='1')
    os.chdir(view)
    os.execve('/usr/bin/setpriv',['setpriv','--reuid=66333','--regid=66333','--clear-groups','--no-new-privs','--inh-caps=-all','--ambient-caps=-all','--bounding-set=-all','/bin/bash','-c',smoke],env)


def launch():
    os.umask(0o077)
    cg=Path('/sys/fs/cgroup')/Path('/proc/self/cgroup').read_text().strip().split('::',1)[1].lstrip('/')
    need(cg.name==UNIT and os.geteuid()==0,'not a dedicated approved service cgroup')
    for field,wanted in {'ProtectSystem':'strict','PrivateDevices':'yes','KillMode':'control-group'}.items():
        need(p.run('systemctl','show',UNIT,'-p',field,'--value')==wanted,field+' mismatch')
    need(round(timespan(p.run('systemctl','show',UNIT,'-p','RuntimeMaxUSec','--value')))==DEADLINE,'RuntimeMaxSec mismatch')
    need(os.sched_getaffinity(0)==set(range(10)), 'CPU affinity mismatch')
    q,t=map(int,(cg/'cpu.max').read_text().split()); need(q==10*t,'CPU quota mismatch')
    for name,value in {'memory.high':42*G,'memory.max':44*G,'memory.swap.max':0}.items():
        need(int((cg/name).read_text())==value,name+' mismatch')
    a,s=p.admission()
    with (STAGE/'writer.lock').open('rb') as stage_lock:
        fcntl.flock(stage_lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        receipt,recipe=p.public_receipt(); p.inputs(recipe,receipt); p.vendor(a)
        # Inside the dedicated service namespace ProtectSystem=strict keeps the
        # output volume read-only except the ReadWritePaths= workspace hole, so
        # the build can only ever write /mnt/aosp-out/cancunn-rom-build-01;
        # host-side bounds are the 200GiB free floor plus the monitor caps.
        need('ro' in p.run('findmnt','-n','-M',str(BASE),'-o','VFS-OPTIONS').split(','),'output volume not sandboxed read-only')
        need('rw' in p.run('findmnt','-n','-M',str(s),'-o','VFS-OPTIONS').split(','),'workspace not writable')
        with (s/'workspace.lock').open('xb') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            os.chmod(s,0o755)  # only the admitted workspace root; worker needs search
            prepare(s)
            with (s/'build.log').open('xb') as log, (s/'resources.jsonl').open('x',buffering=1) as meter:
                child=sp.Popen(['unshare','--mount','--net','--pid','--fork','--kill-child=SIGKILL','--mount-proc','--propagation','private',sys.executable,'-B',str(Path(__file__).resolve()),'--inside',str(s)],env=ENV,stdin=sp.DEVNULL,stdout=log,stderr=sp.STDOUT,start_new_session=True,close_fds=True)
                start=time.monotonic(); tuning=None; window=collections.deque()
                usage0=os.statvfs(s)
                used0=(usage0.f_blocks-usage0.f_bfree)*usage0.f_frsize  # volume baseline before the build
                try:
                    while True:
                        now=time.monotonic(); host=p.free(BASE); usage=os.statvfs(s); mem=p.mem(); ev=counts(cg,'memory.events'); cpu=counts(cg,'cpu.stat'); psi=int(re.search(r'^full .* total=(\d+)',(cg/'memory.pressure').read_text(),re.M)[1])
                        used=(usage.f_blocks-usage.f_bfree)*usage.f_frsize; growth=used-used0; inodes=usage.f_files-usage.f_ffree
                        # Deadline 15h; stop if the output volume falls below 200GiB free
                        # or the build's own growth exceeds 300GiB; keep OOM and
                        # sustained-memory-pressure stops from the graph lane.
                        need(now-start<DEADLINE and host[0]>200*G and host[1]>1_000_000 and growth<300*G and mem>=8*G and not any(ev[x] for x in ('max','oom','oom_kill')),'resource or deadline stop')
                        window.append((now,ev['high'],cpu['user_usec'],psi))
                        while len(window)>1 and now-window[1][0]>=90: window.popleft()
                        t,h,u,stall=window[0]; span=now-t
                        need(not (span>=90 and ev['high']-h>=100*span and cpu['user_usec']-u<250_000*span and psi-stall>=200_000*span),'sustained memory pressure')
                        meter.write(json.dumps(dict(t=now,host=host,used=used,growth=growth,inodes=inodes,mem=mem,events=ev,cpu=cpu,psi=psi))+'\n')
                        if tuning is None:
                            tuning=worker(cg)
                            if tuning:
                                with (s/'worker-tuning.json').open('x') as f: json.dump(tuning,f)
                        try: rc=child.wait(timeout=.5)
                        except sp.TimeoutExpired: continue
                        need(rc==0 and tuning,'full ROM build or real worker gate failed')
                        call(sys.executable,'-B',str(CTRL/'verify-build.py'),str(s))
                        break
                finally:
                    if child.poll() is None:
                        os.killpg(child.pid,signal.SIGTERM)
                        try: child.wait(timeout=5)
                        except sp.TimeoutExpired:
                            os.killpg(child.pid,signal.SIGKILL); child.wait(timeout=3)


if __name__=='__main__':
    if sys.argv[1:]==['--inspect']: p.inspect()
    elif sys.argv[1:]==['--launch']: launch()
    elif len(sys.argv)==3 and sys.argv[1]=='--inside': inside(Path(sys.argv[2]))
    else: raise SystemExit('usage: rom-runner.py --inspect | --launch | --inside <workspace>')
