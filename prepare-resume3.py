from pathlib import Path
import hashlib, json, os, py_compile, stat

WORK = Path('/mnt/aosp-out/cancunn-source-stage.lclbRkPw')
SR = WORK / 'symlink-review'
RESUME = SR / 'resume.py'
OLD_SHA = 'b7c79894193f3abf0eb472db3acf6de3f4492706eb4a443435ee3b8c03484ee9'
ORPHAN = WORK / 'source.pending/external/rust/android-crates-io/crates/android_bp/src/test_db.tar.xz'
ORPHAN_SHA = 'c15ed7810e0ca86946f20849b8d426b7cf2f8f838b70dde07f430a7cd729f667'

s = RESUME.read_text()
cur = hashlib.sha256(s.encode()).hexdigest()
assert cur == OLD_SHA, f'unexpected resume.py hash: {cur}'

def edit(a, b):
    global s
    assert s.count(a) == 1, f'anchor not unique: {a[:90]!r}'
    s = s.replace(a, b)

# A. Reviewed non-production LFS pointer ledger (exactly one, verified on petros
#    at the same pin: whole-tree scan found no other non-GMS pointer).
edit("TRIES = WORK / 'symlink-review'",
     "REVIEWED_LFS_POINTERS = {'external/rust/android-crates-io/crates/android_bp/src/test_db.tar.xz': ('faa09385f32d8b3e4518c14384b52ef94f6430da5a838307a2e0af2940b89608', 1803816)}\nTRIES = WORK / 'symlink-review'")

# B. Merge run-2 receipts into the prior set so the pending prefix is contiguous.
edit("""prior = {}
with (WORK/'staged-files.jsonl').open() as previous:
    for line in previous:
        path, mode, size, oid, sha = json.loads(line)
        need(path not in prior and safe_rel(path) and re.fullmatch('[0-9a-f]{64}',sha), 'ambiguous prior receipt')
        prior[path]=(mode,size,oid,sha)""",
     """prior = {}
for receipt_path in (WORK/'staged-files.jsonl', TRIES/'attempt-2'/'staged-files.resume.jsonl'):
    with receipt_path.open() as previous:
        for line in previous:
            path, mode, size, oid, sha = json.loads(line)
            need(path not in prior and safe_rel(path) and re.fullmatch('[0-9a-f]{64}',sha), 'ambiguous prior receipt')
            prior[path]=(mode,size,oid,sha)""")

# C. Allow only the reviewed pointer outside GMS; every other stays a hard stop.
edit("""    if sample.startswith(LFS_PREFIX):
        match = LFS_POINTER.fullmatch(sample)
        need(mode == '100644' and path.is_relative_to(DEST / GMS) and match, f'unexpected LFS pointer: {path}')
        lfs.append({'path': path.relative_to(DEST).as_posix(), 'sha256': match[1].decode(), 'bytes': int(match[2])})""",
     """    if sample.startswith(LFS_PREFIX):
        match = LFS_POINTER.fullmatch(sample)
        rel_lfs = path.relative_to(DEST).as_posix()
        reviewed = REVIEWED_LFS_POINTERS.get(rel_lfs)
        if reviewed is None:
            need(mode == '100644' and path.is_relative_to(DEST / GMS) and match, f'unexpected LFS pointer: {path}')
            lfs.append({'path': rel_lfs, 'sha256': match[1].decode(), 'bytes': int(match[2])})
        else:
            need(mode == '100644' and match and match[1].decode() == reviewed[0] and int(match[2]) == reviewed[1], f'reviewed LFS pointer mismatch: {path}')
            lfs.append({'path': rel_lfs, 'sha256': match[1].decode(), 'bytes': int(match[2]), 'reviewed_nonproduction_fixture': True})""")

# D. Final LFS inventory: 8 GMS pointers plus exactly the one reviewed fixture.
edit("""need(len(lfs) == 8 and len({v['path'] for v in lfs}) == 8 and sum(v['bytes'] for v in lfs)==1399003658, f'unexpected GMS LFS inventory: {lfs}')""",
     """reviewed_lfs = [v for v in lfs if v.get('reviewed_nonproduction_fixture')]
gms_lfs = [v for v in lfs if not v.get('reviewed_nonproduction_fixture')]
need(len(reviewed_lfs) == 1 and reviewed_lfs[0]['path'] in REVIEWED_LFS_POINTERS and (reviewed_lfs[0]['sha256'], reviewed_lfs[0]['bytes']) == REVIEWED_LFS_POINTERS[reviewed_lfs[0]['path']], f'unexpected reviewed LFS inventory: {lfs}')
need(len(gms_lfs) == 8 and len({v['path'] for v in gms_lfs}) == 8 and sum(v['bytes'] for v in gms_lfs)==1399003658, f'unexpected GMS LFS inventory: {lfs}')""")

RESUME.write_text(s)
py_compile.compile(str(RESUME), doraise=True)

# Rotate run-2 failure receipts preserving evidence; relaunch opens all with 'x'.
att = SR / 'attempt-2'
att.mkdir(mode=0o700)
for name in ('resume.log', 'resume.exit', 'staged-files.resume.jsonl',
             'excluded-yocto-links.jsonl', 'unexpanded-gitlinks.reverified.jsonl',
             'snapshot-plan.reverified.jsonl', 'status.resume.txt'):
    p = SR / name
    assert p.exists(), f'missing run-2 receipt: {name}'
    assert not (att / name).exists()
    os.rename(p, att / name)

# Remove the single unreceipted orphan left by run-2's failed emit, after
# verifying its exact pointer bytes; the walk re-emits it under the ledger.
st = ORPHAN.lstat()
assert stat.S_ISREG(st.st_mode) and st.st_size == 132 and stat.S_IMODE(st.st_mode) == 0o644
h = hashlib.sha256(ORPHAN.read_bytes()).hexdigest()
assert h == ORPHAN_SHA, f'orphan content differs: {h}'
ORPHAN.unlink()
(att / 'orphan-removal.json').write_text(json.dumps({
    'path': 'external/rust/android-crates-io/crates/android_bp/src/test_db.tar.xz',
    'sha256': ORPHAN_SHA, 'bytes': 132,
    'reason': 'unreceipted partial write from failed run-2 emit; content verified then removed; walk re-emits under REVIEWED_LFS_POINTERS'}, indent=2) + '\n')

# Refresh the control checksum for the patched reader.
new_sha = hashlib.sha256(RESUME.read_bytes()).hexdigest()
ctl = SR / 'resume-controls.sha256'
out = []
for line in ctl.read_text().splitlines():
    parts = line.split(None, 1)
    if len(parts) == 2 and parts[1].strip() == 'resume.py':
        out.append(new_sha + '  resume.py')
    else:
        out.append(line)
assert any(l.startswith(new_sha) and l.endswith('resume.py') for l in out)
ctl.write_text('\n'.join(out) + '\n')
print('PATCHED_RESUME', new_sha)
print('ROTATED attempt-2 receipts and verified orphan removal')
