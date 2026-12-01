"""Read-only admission for the Hayden custom_cancunn full-GMS graph."""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess as sp
import sys

G = 1 << 30
BASE = Path('/mnt/aosp-out')
CTRL = Path(__file__).resolve().parent
STAGE = BASE/'cancunn-source-stage.lclbRkPw'
SRC = STAGE/'source'
RELAY = BASE/'cancunn-gms-lfs-relay-01'
UNIT = 'hayden-cancunn-source-resume.service'
UUID = '23622b58-47eb-4941-8327-4793a6206e88'
VRELAY = Path('/mnt/aosp-out/cancunn-vendor-relay-01')
VRECEIPT = '97473d504f806f29bf8ef859529aba4097cef5bef4849ca0c4bb0fae551d6d33'
RECEIPT = '3c9a972cb83a8d97eb7c88ee6ecdca4fcd503ad3dae8a74656005e2785a5155b'
RECIPE = 'f105cb499e5a85bfbcfbfcf1fb04a5cb6ac5fec2c150ea8599c7ecd19b51fc63'
VENDOR_INV = '9b64c2b9d23316df8141245e1a4575ab20498e2ff9cfa52a990ebcf1f0320d9e'
VENDOR_SUM = 'bdac34446a97936cc5eecf0e4fe6670be2fe862c886b6dc38b14f317f9d9a6e4'
ENV = dict(PATH='/usr/bin:/bin:/usr/sbin:/sbin', LC_ALL='C')


def need(value, msg):
    if not value:
        raise ValueError(msg)


def run(*args):
    return sp.check_output(args, text=True, env=ENV).strip()


def rel(s):
    p = Path(s)
    need(p.parts and not p.is_absolute() and '..' not in p.parts and str(p) == s, f'unsafe path: {s}')
    return p


def file(p, sha, length=None):
    need(p.resolve() == p and p.is_file() and not p.is_symlink(), f'not regular: {p}')
    if length is not None:
        need(p.stat().st_size == length, f'length mismatch: {p}')
    with p.open('rb') as f:
        need(hashlib.file_digest(f,'sha256').hexdigest() == sha, f'hash mismatch: {p}')
    return p


def free(p):
    s=os.statvfs(p)
    return s.f_bavail*s.f_frsize, s.f_favail


def mem():
    return int(re.search(r'^MemAvailable:\s+(\d+)',Path('/proc/meminfo').read_text(),re.M)[1])*1024


def public_receipt():
    r=json.loads(file(RELAY/'VERIFIED.json',RECEIPT).read_text())
    recipe=json.loads(file(RELAY/'recipe/overlay-public.json',RECIPE).read_text())
    need(r['status']=='verified_quarantine_only' and r['mount_uuid']==UUID and r['petros_image_detached'] is True,'relay not sealed')
    need(len(r['files'])==21 and len({x['path'] for x in r['files']})==21 and r['bytes']==1401097703 and r['allocated_file_bytes']<2*G,'relay scope or size')
    need(recipe['product']==dict(TARGET_PRODUCT='custom_cancunn',CUSTOM_BUILD='cancunn',TARGET_RELEASE='cp2a',TARGET_BUILD_VARIANT='userdebug',WITH_GMS=True,primary_arch='arm64',secondary_arch='arm'),'product drift')
    gms=[x for x in recipe['pixel_projects'] if x['path']=='vendor/pixel/gms']
    need(len(gms)==1 and gms[0]['commit']==r['gms_commit']=='7feb3322ac4a0849f32d8b95e565e73cf6774a20','GMS pin drift')
    lfs=[x for x in r['files'] if x['kind']=='gms-lfs']
    need(lfs==recipe['gms_lfs'] and len(lfs)==8 and sum(x['bytes'] for x in lfs)==1399003658,'GMS member drift')
    return r,recipe


def inputs(recipe, receipt):
    # The stage lane's .repo contains only a lock, verified as a receipt and hidden in the worker.
    need(not [l for l in run('systemctl','list-units','--state=active','--no-legend','--plain','hayden-cancunn-source*').splitlines() if l.strip()],'stage service still active')
    status=STAGE/'symlink-review/status.resume.txt'
    need(status.is_file() and status.read_text().strip()=='VERIFIED_STAGING; INCOMPLETE: GMS LFS still pointers; not build-ready','stage publication receipt absent')
    need(SRC.resolve()==SRC and SRC.is_dir() and SRC.stat().st_dev==BASE.stat().st_dev and not (STAGE/'source.pending').exists(),'not a verified published tree')
    need({p.name for p in (SRC/'.repo').iterdir()}=={'manifest.xml'},'unexpected Repo metadata')
    file(SRC/'.repo/manifest.xml',recipe['full_lock']['sha256'])
    for row in receipt['files']:
        file(RELAY/rel(row['path']),row['sha256'],row['bytes'])
    for row in recipe['pixel_configuration']:
        file(SRC/rel(row['path'].removeprefix('work/source/')),row['sha256'])
    need(len(recipe['pixel_projects'])==6,'six Pixel inherits required')
    for row in recipe['pixel_projects']:
        file(SRC/rel(row['product_makefile']),row['product_makefile_sha256'])
    for row in recipe['gms_lfs']:
        p=SRC/rel(row['path'].removeprefix('payload/'))
        file(p,row['sha256'],row['bytes'])
    for row in recipe['scratch_source_patch_order']:
        file(RELAY/'recipe'/rel(row['patch']['path']),row['patch']['sha256'])
        for path,sha in row['after'].items(): file(SRC/rel(path),sha)
    for row in recipe['already_active_do_not_reapply']:
        file(RELAY/'recipe'/rel(row['patch']['path']),row['patch']['sha256'])
    for name,sha in {'bin/ninja':'645edd9a2b0294290c1d8331d4e8698c93625673b01e33ef25b79754badb6ad8','lib64/libjemalloc5.so':'5f820b4d829c5b437ce8e2a2dab72c84db340db50c88b0bcfbecf9b6fa3decbd','lib64/libc++.so':'613fd08cc473b0a3ebbe51550cf5166c1c7561af7d8562051e10910335cd35f4'}.items():
        file(SRC/'prebuilts/build-tools/linux-x86'/name,sha)
    file(SRC/rel(recipe['uapi']['destination']),recipe['uapi']['sha256'],recipe['uapi']['bytes'])
    need((SRC/'vendor/motorola').is_dir(),'grafted vendor subtree missing')


def vendor(approval):
    # The exact approved checkpoint is grafted in the published source; verify it
    # against the sealed vendor relay inventory (hash-verified at transfer and graft).
    v=approval['vendor']
    need(v['scope']=='isolated-nonflash-graph-only' and v['experimental_18_and_unsigned_ims']=='explicitly-approved-graph-only' and v['provenance_review'],'vendor scope incomplete')
    ver=json.loads(file(VRELAY/'VERIFIED.json',VRECEIPT).read_text())
    need(ver['status']=='verified_quarantine_only' and ver['mount_uuid']==UUID and ver['petros_inventory_sha256']==VENDOR_INV,'vendor relay not sealed')
    rows=ver['files']; need(len(rows)==1677,'vendor checkpoint incomplete')
    selected=SRC/'vendor/motorola'
    expected={e['path'] for e in rows}
    need(selected.is_dir() and selected.resolve()==selected,'vendor subtree missing or redirected')
    actual=set()
    for path in selected.rglob('*'):
        mode=path.lstat().st_mode
        need(stat.S_ISDIR(mode) or stat.S_ISREG(mode),f'nonregular vendor leaf: {path}')
        if stat.S_ISREG(mode): actual.add(str(path.relative_to(SRC)))
    need(actual==expected,'unlisted or missing vendor leaf')
    for e in rows:
        p=file(SRC/rel(e['path']),e['sha256'],e['bytes'])
        need(stat.S_IMODE(p.stat().st_mode)==int(e['mode'],8)|0o004,'vendor mode drift (expected inventory mode plus other-read for the build worker)')
    return selected


def admission():
    need(run('findmnt','-n','-M',str(BASE),'-o','SOURCE,UUID,FSTYPE').split()==['/dev/sda3',UUID,'ext4'],'unexpected output volume')
    need(free(BASE)[0]>=200*G and free(BASE)[1]>=1_000_000,'output volume reserve')
    need(mem()>=52*G and set(range(10))<=os.sched_getaffinity(0),'memory or CPUs unavailable')
    path=CTRL/'approval.json'
    need(path.is_file() and not path.is_symlink() and path.stat().st_uid==0 and stat.S_IMODE(path.stat().st_mode)==0o400,'no approved graph launch')
    a=json.loads(path.read_text())
    need(a['scope']=='custom_cancunn-cp2a-userdebug-gms-graph-only','wrong approval scope')
    s=Path(a['capped_scratch'])
    need(s.is_absolute() and s.resolve()==s and s.parent==BASE and s not in (STAGE,RELAY,CTRL),'scratch path unsafe')
    # No project quota is available on sda3. Only accept a separately reviewed, local bounded filesystem.
    dev,kind=run('findmnt','-n','-M',str(s),'-o','SOURCE,FSTYPE').split()
    fs=os.statvfs(s)
    sysfile=Path('/sys/block')/dev.removeprefix('/dev/')/'loop/backing_file'
    need(sysfile.is_file(),'loop backing sysfs entry missing')
    backing=Path(sysfile.read_text().strip())
    need(dev.startswith('/dev/loop') and kind=='ext4' and s.stat().st_dev!=BASE.stat().st_dev,'no independently capped filesystem')
    need(backing.is_file() and not backing.is_symlink() and backing.parent==BASE and backing.stat().st_uid==0 and not stat.S_IMODE(backing.stat().st_mode)&0o077,'loop image custody invalid')
    need(fs.f_blocks*fs.f_frsize<=20*G and free(s)[0]>=18*G and fs.f_favail>=150000,'scratch physical cap or headroom invalid')
    need({x.name for x in s.iterdir()}<={'lost+found'},'scratch must be fresh')
    return a,s


def inspect():
    r,recipe=public_receipt()
    for row in r['files']:
        p=RELAY/rel(row['path'])
        need(p.is_file() and p.resolve()==p and p.stat().st_size==row['bytes'],'relay local file missing or wrong size')
    print('RELAY_OK sealed_receipt=1 members=21 sizes=verified full_reread=deferred')
    print('MOUNT',run('findmnt','-n','-M',str(BASE),'-o','SOURCE,UUID,FSTYPE,OPTIONS'),'FREE_BYTES',free(BASE)[0])
    print('HOST', 'mem_available_bytes',mem(),'affinity',len(os.sched_getaffinity(0)))
    print('SOURCE',run('systemctl','show',UNIT,'-p','ActiveState','--value'),'published',SRC.is_dir(),'receipt',(STAGE/'symlink-review/status.resume.txt').is_file())
    print('VENDOR approved checkpoint and scope gate required; no copy performed')
    print('CAP ext4 project quota not available on current sda3; no bounded scratch admitted')
    print('INSPECT_ONLY graph_started=false')


if __name__=='__main__':
    need(sys.argv[1:]==['--inspect'],'only --inspect is available from the preflight command')
    inspect()
