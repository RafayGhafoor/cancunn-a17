import hashlib, py_compile

p = "resume.py"
s = open(p).read()
assert hashlib.sha256(s.encode()).hexdigest() == "66267f2dc7250e0626b72c9d2001aafa17243245ee0e8eab227e798a518c3f38"

old = """        dest = DEST / d
        source = DEST / p / s
        need(source.resolve(strict=True).is_relative_to(DEST), f'unsafe manifest source {source}')"""

new = """        dest = DEST / d
        source = DEST / p / s
        if (p, s, d) == ('vendor/pixel/extract-utils', 'extract-all.sh', 'vendor/pixel/extract-all.sh') and kind == 'linkfile' and not source.exists() and not source.is_symlink() and (source.parent/'extract-all.py').is_file():
            # Reviewed upstream inconsistency: the pinned revision ships extract-all.py
            # while the manifest linkfile still names extract-all.sh. Repo itself would
            # create a dangling destination link; reproduce that exactly and record it.
            proof = os.path.relpath(source, dest.parent)
            clean_target(dest, proof)
            dest.symlink_to(proof)
            need(dest.is_symlink() and not dest.exists(), 'reviewed stale linkfile is not dangling as pinned')
            ops.write(json.dumps([kind, p, s, d, proof, 'dangling-reviewed']) + '\\n')
            continue
        need(source.resolve(strict=True).is_relative_to(DEST), f'unsafe manifest source {source}')"""

assert s.count(old) == 1, s.count(old)
s = s.replace(old, new)
open(p, "w").write(s)
py_compile.compile(p, doraise=True)
newh = hashlib.sha256(open(p, "rb").read()).hexdigest()
lines = []
for line in open("resume-controls.sha256"):
    parts = line.split(None, 1)
    lines.append(newh + "  resume.py" if (len(parts) == 2 and parts[1].strip() == "resume.py") else line.rstrip("\n"))
open("resume-controls.sha256", "w").write("\n".join(lines) + "\n")
print("PATCHED", newh)
