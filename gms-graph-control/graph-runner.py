"""Prepared graph-only runner. No fixture or graph is launched by --inspect."""
import collections
import fcntl
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess as sp
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import importlib
p = importlib.import_module('graph-preflight')
G, BASE, CTRL, STAGE, SRC, RELAY = p.G, p.BASE, p.CTRL, p.STAGE, p.SRC, p.RELAY
VENDOR_RELAY = p.VRELAY
UNIT = 'hayden-cancunn-full-gms-graph.service'
UID = 66333
K = 'device/motorola/cancunn-kernels/5.10/kernel-uapi-headers.tar.gz'
NINJA = 'prebuilts/build-tools/linux-x86/bin/ninja'
GRAPH = 'out/soong/build.custom_cancunn.ninja'
WRAPPER = '11614ea7a4262da06da475ebdf0f8d873137eed1fd173757e7e9d108add7f62a'
ENV = dict(p.ENV, GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL='/dev/null', GIT_ALLOW_PROTOCOL='', GIT_NO_LAZY_FETCH='1', GIT_OPTIONAL_LOCKS='0')
need = p.need


def call(*args, **kw):
    return sp.run(args, check=True, env=ENV, **kw)


def counts(cg, f):
    return {k:int(v) for k,v in (line.split() for line in (cg/f).read_text().splitlines())}


def worker(cg):
    for pid in (cg/'cgroup.procs').read_text().split():
        d=Path('/proc')/pid
        try:
            if d.stat().st_uid!=UID or Path(os.readlink(d/'exe')).name!='soong_build': continue
            if GRAPH.encode() not in (d/'cmdline').read_bytes().split(b'\0'): continue
            names={b'GOGC':b'150',b'GOMEMLIMIT':b'34GiB',b'GODEBUG':b'gctrace=1'}
            got=dict(x.split(b'=',1) for x in (d/'environ').read_bytes().split(b'\0') if x.split(b'=',1)[0] in names)
            affinity=re.search(r'^Cpus_allowed_list:\s*(\S+)',(d/'status').read_text(),re.M)[1]
            need(got==names and affinity=='0-9','real worker tuning mismatch')
            return dict(pid=int(pid),affinity=affinity,env={k.decode():v.decode() for k,v in got.items()})
        except (FileNotFoundError,ProcessLookupError): continue


def prepare(s, recipe):
    lower=s/'lower'; view=s/'view'; out=s/'out'; empty=s/'empty-repo'
    for d in (lower,view,empty): d.mkdir(mode=0o755)
    def placeholder(name):
        f=lower/name; f.parent.mkdir(parents=True,exist_ok=True); f.touch(exist_ok=False)
    for name in ('.repo','out'): (lower/name).mkdir(parents=True,exist_ok=True)
    for name in ('build_status.txt',): placeholder(name)
    # The four reviewed Run-06 source fixes are already applied in the published
    # source and hash-verified by preflight (after-images); no overlay staging needed.
    placeholder(NINJA); shutil.copyfile(p.file(CTRL/'ninja-gc-wrapper.py',WRAPPER),lower/NINJA); (lower/NINJA).chmod(0o555)
    for d in (out,s/'home',s/'tmp',out/'dist',s/'home/cache',s/'home/go-cache'):
        d.mkdir(mode=0o700); os.chown(d,UID,UID)
    for name in ('bin/ninja','lib64/libjemalloc5.so','lib64/libc++.so'):
        dest=out/'.graph-gc-ninja'/name; dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(SRC/'prebuilts/build-tools/linux-x86'/name,dest); dest.chmod(0o555 if name=='bin/ninja' else 0o444)
    for d in [lower, *[p for p in lower.rglob('*') if p.is_dir()], out/'.graph-gc-ninja', out/'.graph-gc-ninja/bin', out/'.graph-gc-ninja/lib64']:
        d.chmod(0o755)
    for f in lower.rglob('*'):
        if f.is_file() and f != lower/NINJA: f.chmod(0o444)
    status=s/'build_status.txt'; status.touch(exist_ok=False); status.chmod(0o600); os.chown(status,UID,UID)


def inside(s):
    """Root-only mount setup in short-lived private mnt/net/PID namespaces."""
    need(os.geteuid()==0 and os.getpid()==1,'inside requires private PID namespace')
    need(s.parent==BASE and s.stat().st_dev!=BASE.stat().st_dev,'inside scratch not independently capped')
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
    # GMS payloads, UAPI archive and the grafted Motorola vendor trees are already
    # in the published source and verified by preflight; no runtime binds needed.
    bind(s/'out',view/'out',False)
    bind(s/'build_status.txt',view/'build_status.txt',False)
    # Hide host stage/relay/control roots from the worker with empty read-only tmpfs.
    for d in (STAGE, RELAY, CTRL, VENDOR_RELAY):
        call('mount','-t','tmpfs','-o','ro,nosuid,nodev,noexec,size=4k,mode=000','none',str(d))
    smoke='''
set -euo pipefail
chk() { if eval "$2"; then return 0; fi; echo "SMOKE_FAIL_$1" >&2; exit 1; }
chk 01 '[[ $(awk '"'"'/^CapEff:/ {print $2}'"'"' /proc/self/status) == 0000000000000000 ]]'
chk 02 '[[ $(awk '"'"'/^Cpus_allowed_list:/ {print $2}'"'"' /proc/self/status) == 0-9 ]]'
chk 03 '[[ ! -w . && ! -w vendor/custom/config/pixel.mk && ! -w vendor/motorola && ! -w "$K" ]]'
chk 04 '[[ ! -e .repo/manifest.xml && ! -w .repo ]]'
chk 05 '[[ ! -r "$SRC" && ! -r "$RELAY" && ! -r "$VRELAY" && ! -r "$CTRL" ]]'
chk 06 'for p in / /root /tmp /var/tmp /run /dev/shm /mnt /mnt/aosp /mnt/aosp-out; do [[ ! -w $p ]] || exit 1; done'
chk 07 '[[ -r vendor/motorola/cancunn/BoardConfigVendor.mk && -r vendor/motorola/mt6855-common/Android.bp && -r "$K" ]]'
chk 08 '[[ -x "$NINJA" && -x out/.graph-gc-ninja/bin/ninja && -w build_status.txt && -w out ]]'
printf 'only scratch\n' > build_status.txt
exec /bin/bash build/soong/soong_ui.bash --make-mode -j10 --skip-ninja --skip-metrics-upload nothing
'''
    env=dict(ENV,HOME=str(s/'home'),TMPDIR=str(s/'tmp'),XDG_CACHE_HOME=str(s/'home/cache'),GOCACHE=str(s/'home/go-cache'),
        OUT_DIR='out',DIST_DIR='out/dist',SRC=str(SRC),RELAY=str(RELAY),VRELAY=str(VENDOR_RELAY),CTRL=str(CTRL),K=K,NINJA=NINJA,
        TARGET_PRODUCT='custom_cancunn',CUSTOM_BUILD='cancunn',TARGET_RELEASE='cp2a',TARGET_BUILD_VARIANT='userdebug',
        TARGET_PREBUILT_KERNEL_HEADERS=K,USE_RBE='false',USE_GOMA='false',SOONG_NINJA='ninja',GOMAXPROCS='10',PYTHONDONTWRITEBYTECODE='1')
    os.chdir(view)
    os.execve('/usr/bin/setpriv',['setpriv','--reuid=66333','--regid=66333','--clear-groups','--no-new-privs','--inh-caps=-all','--ambient-caps=-all','--bounding-set=-all','/bin/bash','-c',smoke],env)


def launch():
    os.umask(0o077)
    cg=Path('/sys/fs/cgroup')/Path('/proc/self/cgroup').read_text().strip().split('::',1)[1].lstrip('/')
    need(cg.name==UNIT and os.geteuid()==0,'not a dedicated approved service cgroup')
    for field,wanted in {'ProtectSystem':'strict','PrivateDevices':'yes','KillMode':'control-group'}.items():
        need(p.run('systemctl','show',UNIT,'-p',field,'--value')==wanted,field+' mismatch')
    need(os.sched_getaffinity(0)==set(range(10)), 'CPU affinity mismatch')
    q,t=map(int,(cg/'cpu.max').read_text().split()); need(q==10*t,'CPU quota mismatch')
    for name,value in {'memory.high':42*G,'memory.max':44*G,'memory.swap.max':0}.items():
        need(int((cg/name).read_text())==value,name+' mismatch')
    a,s=p.admission()
    with (STAGE/'writer.lock').open('rb') as stage_lock:
        fcntl.flock(stage_lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        receipt,recipe=p.public_receipt(); p.inputs(recipe,receipt)
        p.vendor(a)
        need('ro' in p.run('findmnt','-n','-T',str(BASE),'-o','VFS-OPTIONS').split(','),'protected host output root not read-only')
        need('rw' in p.run('findmnt','-n','-M',str(s),'-o','VFS-OPTIONS').split(','),'scratch not writable')
        with (s/'workspace.lock').open('xb') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            os.chmod(s,0o755)  # only the admitted scratch mount root; worker needs search
            prepare(s,recipe)
            with (s/'graph.log').open('xb') as log, (s/'resources.jsonl').open('x',buffering=1) as meter:
                child=sp.Popen(['unshare','--mount','--net','--pid','--fork','--kill-child=SIGKILL','--mount-proc','--propagation','private',sys.executable,'-B',str(Path(__file__).resolve()),'--inside',str(s)],env=ENV,stdin=sp.DEVNULL,stdout=log,stderr=sp.STDOUT,start_new_session=True,close_fds=True)
                start=time.monotonic(); tuning=None; window=collections.deque()
                try:
                    while True:
                        now=time.monotonic(); host=p.free(BASE); usage=os.statvfs(s); mem=p.mem(); ev=counts(cg,'memory.events'); cpu=counts(cg,'cpu.stat'); psi=int(re.search(r'^full .* total=(\d+)',(cg/'memory.pressure').read_text(),re.M)[1])
                        used=(usage.f_blocks-usage.f_bfree)*usage.f_frsize; inodes=usage.f_files-usage.f_ffree
                        need(now-start<3600 and host[0]>200*G and host[1]>1_000_000 and used<18*G and inodes<150000 and mem>=8*G and not any(ev[x] for x in ('max','oom','oom_kill')),'resource or deadline stop')
                        window.append((now,ev['high'],cpu['user_usec'],psi))
                        while len(window)>1 and now-window[1][0]>=90: window.popleft()
                        t,h,u,stall=window[0]; span=now-t
                        need(not (span>=90 and ev['high']-h>=100*span and cpu['user_usec']-u<250_000*span and psi-stall>=200_000*span),'sustained memory pressure')
                        meter.write(json.dumps(dict(t=now,host=host,used=used,inodes=inodes,mem=mem,events=ev,cpu=cpu,psi=psi))+'\n')
                        if tuning is None:
                            tuning=worker(cg)
                            if tuning:
                                with (s/'worker-tuning.json').open('x') as f: json.dump(tuning,f)
                        try: rc=child.wait(timeout=.5)
                        except sp.TimeoutExpired: continue
                        need(rc==0 and tuning and (s/GRAPH).stat().st_size>0,'graph or real worker gate failed')
                        call(sys.executable,'-B',str(CTRL/'verify-graph.py'),str(s),str(s))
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
    else: raise SystemExit('usage: graph-runner.py --inspect (live graph requires separate approval)')
