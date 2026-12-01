import hashlib, json, os, shutil, stat
from pathlib import Path

RELAY = Path('/mnt/aosp-out/cancunn-gms-lfs-relay-01')
SRC = Path('/mnt/aosp-out/cancunn-source-stage.lclbRkPw/source')
VER = json.loads((RELAY / 'VERIFIED.json').read_text())

records = []
for f in VER['files']:
    kind = f.get('kind')
    rel = f['path']
    assert rel.startswith('payload/')
    dest = SRC / rel[len('payload/'):]
    srcf = RELAY / rel
    st = srcf.stat()
    assert stat.S_ISREG(st.st_mode) and st.st_size == f['bytes'] and not srcf.is_symlink()
    h = hashlib.sha256(srcf.read_bytes()).hexdigest()
    assert h == f['sha256'], (rel, h)
    dest.parent.mkdir(parents=True, exist_ok=True)
    if dest.is_symlink():
        raise SystemExit(f'unexpected symlink destination: {dest}')
    if kind == 'gms-lfs':
        # Standard LFS smudge: worktree file becomes the payload; pointer stays in git metadata.
        old = dest.read_bytes()
        assert old.startswith(b'version https://git-lfs.github.com/spec/v1'), (rel, old[:45])
        os.unlink(dest)
        shutil.copyfile(srcf, dest)
        os.chmod(dest, 0o644)
        h2 = hashlib.sha256(dest.read_bytes()).hexdigest()
        assert h2 == f['sha256']
        # payload must match the pointer's declared oid/size
        import re
        m = re.search(rb'oid sha256:([0-9a-f]{64})\nsize ([0-9]+)', old)
        assert m and m.group(1).decode() == h2 and int(m.group(2)) == f['bytes'], rel
        records.append({'path': str(dest.relative_to(SRC)), 'sha256': h2, 'bytes': f['bytes'],
                        'pointer_sha256': hashlib.sha256(old).hexdigest(), 'kind': 'gms-lfs'})
        print('hydrated', dest.relative_to(SRC), f['bytes'])
    else:
        # UAPI archive to its configured device path
        if dest.exists():
            os.unlink(dest)
        shutil.copyfile(srcf, dest)
        os.chmod(dest, 0o600)
        h2 = hashlib.sha256(dest.read_bytes()).hexdigest()
        assert h2 == f['sha256']
        records.append({'path': str(dest.relative_to(SRC)), 'sha256': h2, 'bytes': f['bytes'], 'kind': 'uapi'})
        print('placed', dest.relative_to(SRC), f['bytes'])

assert len(records) == 9
out = Path('/mnt/aosp-out/cancunn-source-stage.lclbRkPw/gms-lfs-hydrated.json')
out.write_text(json.dumps({'records': records, 'time': __import__('time').strftime('%FT%TZ', __import__('time').gmtime())}, indent=2) + '\n')
os.chmod(out, 0o600)
print('HYDRATION_VERIFIED', len(records))
