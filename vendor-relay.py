import base64
import hashlib
import json
import os
from pathlib import Path
import shlex
import signal
import subprocess as sp
import sys
import time

SSH = ['ssh','-T','-x','-a','-o','ForwardAgent=no','-o','ClearAllForwardings=yes',
       '-o','ControlMaster=no','-o','ControlPath=none','-o','BatchMode=yes',
       '-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=10',
       '-o','ServerAliveInterval=15','-o','ServerAliveCountMax=3']
PETROS_BASE = '/srv/cancunn-pixelos17'
BUNDLE = PETROS_BASE + '/artifacts/motorola-nonflash-probe'
WORK = '/mnt/aosp-out/cancunn-vendor-relay-01'
INV_SHA = '9b64c2b9d23316df8141245e1a4575ab20498e2ff9cfa52a990ebcf1f0320d9e'
CHUNK = 256 * 1024


def digest(b):
    return hashlib.sha256(b).hexdigest()


SENDER = '''import fcntl, hashlib, json, os, stat, sys
from pathlib import Path
base=Path(sys.argv[1]); rows=json.loads(sys.argv[2]); chunk=256*1024
assert os.geteuid()==0
inv=json.loads((base/'inventory.json').read_bytes())
assert hashlib.sha256((base/'inventory.json').read_bytes()).hexdigest()==sys.argv[3]
files=inv['files']
assert len(files)==len(rows)
for f,r in zip(files,rows):
    assert f['path']==r['path'] and f['sha256']==r['sha256'] and f['size']==r['bytes'] and str(f['mode'])==str(r['mode']), r['path']
for row in rows:
    rel=Path(row['path']); assert not rel.is_absolute() and '..' not in rel.parts and rel.parts[:2]==('vendor','motorola')
    path=base/rel
    st=path.lstat()
    assert stat.S_ISREG(st.st_mode) and st.st_size==row['bytes'] and stat.S_IMODE(st.st_mode)==int(row['mode'],8), path
    h=hashlib.sha256(); n=0
    with path.open('rb') as f:
        while data:=f.read(chunk):
            n+=len(data); assert n<=row['bytes'], path
            h.update(data); sys.stdout.buffer.write(data)
    assert n==row['bytes'] and h.hexdigest()==row['sha256'], path
    sys.stdout.buffer.flush()
sys.stdout.buffer.write(b'PETROS_SEALED')
sys.stdout.buffer.flush()
'''

SOURCE = '''set -Eeuo pipefail
umask 077
exec 9<"/srv/cancunn-pixelos17/work/public-baseline.lock"
flock -xn 9
python3 -B -c "$1" /srv/cancunn-pixelos17/artifacts/motorola-nonflash-probe "$2" "$3"
'''


def remote_python(code, args):
    return ['python3', '-B', '-c', code, *args]


RECEIVER = '''import fcntl, hashlib, json, os, stat, sys
from pathlib import Path
base=Path('/mnt/aosp-out'); work=base/'cancunn-vendor-relay-01'; rows=json.loads(sys.argv[1]); chunk=256*1024
reserve=200*(1<<30); per_file_limit=64*(1<<20)
assert os.geteuid()==0
os.umask(0o077)
def mount_check():
    line=subprocess.check_output(['findmnt','-n','-M',str(base),'-o','SOURCE,UUID,FSTYPE,OPTIONS'],text=True).split()
    assert len(line)==4 and line[:3]==['/dev/sda3','23622b58-47eb-4941-8327-4793a6206e88','ext4'] and 'rw' in line[3].split(','),line
def capacity(extra=0):
    s=os.statvfs(base); assert s.f_bavail*s.f_frsize>=reserve+extra and s.f_favail>10000
import subprocess
paths=[]
for row in rows:
    p=Path('payload')/row['path']
    assert not p.is_absolute() and '..' not in p.parts and p.parts[1:3]==('vendor','motorola')
    assert 0<row['bytes']<per_file_limit and len(row['sha256'])==64 and len(row['mode'])==3
    paths.append(p)
total=sum(r['bytes'] for r in rows)
assert len(rows)==1677 and len(set(paths))==len(paths) and total < 2*(1<<30)
mount_check(); capacity(total); assert base.resolve()==base
work.mkdir(mode=0o700)
lock=os.open(work/'workspace.lock',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert work.stat().st_dev==base.stat().st_dev
print('HAYDEN_QUARANTINE_OPEN',flush=True)
written=0
for row,rel in zip(rows,paths):
    fpath=work/rel; fpath.parent.mkdir(parents=True,exist_ok=True)
    assert fpath.parent.resolve()==fpath.parent
    h=hashlib.sha256(); remaining=row['bytes']
    with fpath.open('xb') as f:
        while remaining:
            capacity(); data=sys.stdin.buffer.read(min(chunk,remaining)); assert data, rel
            remaining-=len(data); written+=len(data); assert written<=total
            f.write(data); h.update(data)
        assert h.hexdigest()==row['sha256'],rel
        f.flush(); os.fsync(f.fileno()); os.fchmod(f.fileno(),0o400)
        assert os.fstat(f.fileno()).st_size==row['bytes']
    print('HAYDEN_FILE_VERIFIED', str(rel), row['bytes'],flush=True)
assert written==total
assert sys.stdin.buffer.read(13)==b'PETROS_SEALED' and sys.stdin.buffer.read(1)==b''
mount_check(); capacity()
seen=set()
for p in work.rglob('*'):
    s=p.lstat(); assert s.st_dev==base.stat().st_dev and s.st_uid==0 and not p.is_symlink(),p
    if p.is_file(): seen.add(p.relative_to(work))
assert seen==set(paths)|{Path('workspace.lock')}
for row,rel in zip(rows,paths):
    p=work/rel
    with p.open('rb') as f: assert hashlib.file_digest(f,'sha256').hexdigest()==row['sha256'],rel
    assert p.stat().st_size==row['bytes']
with (work/'VERIFIED.json').open('x') as f:
    json.dump({'status':'verified_quarantine_only','mount_uuid':'23622b58-47eb-4941-8327-4793a6206e88','petros_inventory_sha256':'%s','bytes':total,'files':rows},f,indent=2,sort_keys=True)
    f.write('\\n'); f.flush(); os.fsync(f.fileno()); os.fchmod(f.fileno(),0o400)
for d in sorted([p for p in work.rglob('*') if p.is_dir()],key=lambda p:len(p.parts),reverse=True): d.chmod(0o500)
d=os.open(work,os.O_RDONLY|os.O_DIRECTORY); os.fsync(d); os.close(d)
work.chmod(0o500)
print('HAYDEN_VERIFIED bytes='+str(total)+' files='+str(len(paths)),flush=True)
''' % INV_SHA


def main():
    os.umask(0o077)
    folder = Path(__file__).resolve().parent
    log = open(folder/'state.jsonl', 'x', buffering=1)
    def event(name, **details):
        print(json.dumps(dict(event=name, utc=time.strftime('%FT%TZ', time.gmtime()), **details)), file=log)
    def timeout(*_):
        raise TimeoutError('relay deadline or interrupt')
    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGALRM):
        signal.signal(s, timeout)
    signal.alarm(5400)

    # Fetch and verify the manifest from petros.
    cmd = ['cat', BUNDLE+'/inventory.json']
    inv_bytes = sp.check_output([*SSH, 'petros1', shlex.join(cmd)], timeout=120)
    assert digest(inv_bytes) == INV_SHA, digest(inv_bytes)
    inv = json.loads(inv_bytes)
    rows = [{'path': f['path'], 'sha256': f['sha256'], 'bytes': f['size'], 'mode': str(f['mode'])}
            for f in inv['files']]
    total = sum(r['bytes'] for r in rows)
    assert len(rows) == 1677 and inv.get('withheld') == {} or inv.get('withheld') is not None
    withheld = inv.get('withheld')
    assert withheld in ({}, None), withheld
    event('manifest_validated', files=len(rows), bytes=total)

    rows_json = json.dumps(rows)
    receiver = RECEIVER.replace('"REPLACED_BY_PYTHON"', rows_json)
    recv_code = remote_python(RECEIVER, [rows_json])
    send_code = remote_python(SENDER, [rows_json, INV_SHA])

    source_cmd = ' '.join(shlex.quote(x) for x in ['python3', '-B', '-c', shlex.quote(send_code[2]) if False else send_code[2]])
    src_sh = SOURCE.replace('$1', repr(base64.b64encode(send_code[2].encode()).decode())).replace('$2', repr(rows_json)).replace('$3', repr(INV_SHA))
    src_actual = SOURCE.replace('"$1"', 'B64').replace('"$2"', rows_json.replace("'", "'\\''")).replace('"$3"', INV_SHA)

    # Build the petros shell command with base64-encoded sender code.
    petros_sh = "set -Eeuo pipefail\numask 077\nexec 9<\"/srv/cancunn-pixelos17/work/public-baseline.lock\"\nflock -xn 9\npython3 -B -c \"$(printf '%s' " + shlex.quote(base64.b64encode(send_code[2].encode()).decode()) + " | base64 -d)\" " + shlex.quote(rows_json) + " " + shlex.quote(INV_SHA) + "\n"

    hayden_sh = "python3 -B -c \"$(printf '%s' " + shlex.quote(base64.b64encode(RECEIVER.encode()).decode()) + " | base64 -d)\" " + shlex.quote(rows_json) + "\n"

    src = sp.Popen([*SSH, 'petros1', 'bash -s'], stdin=sp.PIPE, stdout=sp.PIPE, stderr=open(folder/'petros.stderr', 'wb'))
    dst = sp.Popen([*SSH, 'hayden', 'bash -s'], stdin=sp.PIPE, stdout=sp.PIPE, stderr=open(folder/'hayden.stderr', 'wb'))
    src.stdin.write(petros_sh.encode()); src.stdin.close()
    dst.stdin.write(hayden_sh.encode()); dst.stdin.close()

    n = 0
    sealed = False
    while True:
        data = src.stdout.read(CHUNK)
        if not data:
            break
        if sealed:
            raise SystemExit('trailing bytes after seal')
        n += len(data)
        if data[-13:] == b'PETROS_SEALED':
            sealed = True
            data = data[:-13]
        if data:
            dst.stdin.write(data)
    assert sealed, 'missing seal'
    dst.stdin.close()
    src_rc = src.wait(timeout=60)
    out = dst.stdout.read().decode()
    dst_rc = dst.wait(timeout=300)
    print(out[-3000:])
    event('verified', files=len(rows), bytes=total, src_rc=src_rc, dst_rc=dst_rc)
    assert src_rc == 0 and dst_rc == 0, (src_rc, dst_rc)
    print('RELAY_VERIFIED', len(rows), total)


main()
