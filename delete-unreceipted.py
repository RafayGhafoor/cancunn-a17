from pathlib import Path
import json, os, stat, sys, time

WORK = Path('/mnt/aosp-out/cancunn-source-stage.lclbRkPw')
DEST = WORK / 'source.pending'
RECEIPT = WORK / 'symlink-review/attempt-2/staged-files.resume.jsonl'
OUT = WORK / 'symlink-review/attempt-3'

receipted = set()
with RECEIPT.open() as f:
    for line in f:
        receipted.add(json.loads(line)[0])
assert len(receipted) == 925448, f'unexpected receipt size: {len(receipted)}'

OUT.mkdir(mode=0o700, exist_ok=True)
manifest = (OUT / 'unreceipted-deleted.jsonl').open('w')
deleted = 0
bytes_deleted = 0
kept = 0
for root, dirs, files in os.walk(DEST, followlinks=False):
    rel_root = Path(root).relative_to(DEST)
    for name in files:
        rel = (rel_root / name).as_posix() if str(rel_root) != '.' else name
        p = Path(root) / name
        st = p.lstat()
        if rel in receipted:
            kept += 1
            continue
        if stat.S_ISDIR(st.st_mode):
            continue  # symlink-to-dir entry; os.walk lists it in dirs when target exists
        manifest.write(json.dumps({'path': rel, 'size': st.st_size,
                                    'mtime': int(st.st_mtime)}, separators=(',', ':')) + '\n')
        p.unlink()
        deleted += 1
        bytes_deleted += st.st_size
    for name in list(dirs):
        # os.walk with followlinks=False may still list symlinks-to-dirs; handle via lstat
        p = Path(root) / name
        st = p.lstat()
        if stat.S_ISLNK(st.st_mode):
            rel = (rel_root / name).as_posix() if str(rel_root) != '.' else name
            if rel not in receipted:
                manifest.write(json.dumps({'path': rel, 'size': st.st_size,
                                            'mtime': int(st.st_mtime)}, separators=(',', ':')) + '\n')
                p.unlink()
                deleted += 1
            else:
                kept += 1
            dirs.remove(name)
manifest.close()

# Prune empty directories bottom-up; keep DEST and any dir still holding entries.
pruned = 0
for root, dirs, files, in os.walk(DEST, topdown=False, followlinks=False):
    p = Path(root)
    if p == DEST:
        continue
    try:
        next(p.iterdir())
    except StopIteration:
        p.rmdir()
        pruned += 1

summary = {'deleted_files': deleted, 'deleted_bytes': bytes_deleted,
           'kept_receipted': kept, 'pruned_empty_dirs': pruned,
           'receipted_expected': 925448, 'time': time.strftime('%FT%TZ', time.gmtime())}
(OUT / 'unreceipted-deletion-summary.json').write_text(json.dumps(summary, indent=2) + '\n')
assert kept == 925448, f'kept count mismatch: {kept}'
print('DELETION_DONE', json.dumps(summary))
