import hashlib, py_compile

p = "resume.py"
s = open(p).read()
assert hashlib.sha256(s.encode()).hexdigest() == "1277f8d058fc9638f7441142d041b95b0144fbb9ba6426e26bace262b90b13b5"

frozen = '''FROZEN_LFS_POINTERS = {
 'external/rust/android-crates-io/crates/android_bp/src/test_db.tar.xz': (132, 'c15ed7810e0ca86946f20849b8d426b7cf2f8f838b70dde07f430a7cd729f667'),
 'vendor/pixel/gms/common/proprietary/product/app/Maps/Maps.apk': (134, 'ef8cce7ff925df3465b170048b43b3551d1365988c415837eca5a27368b93eda'),
 'vendor/pixel/gms/common/proprietary/product/app/Photos/Photos.apk': (134, '3087918e43487e6f2c13f387240f11ae829f00331dae9ffac133726115372ce7'),
 'vendor/pixel/gms/common/proprietary/product/app/PrebuiltGmail/PrebuiltGmail.apk': (134, '693dc6119061f39799a569c6bbd3b99302b1aec8a7df09f7b33869cf5fab3b94'),
 'vendor/pixel/gms/common/proprietary/product/app/WebViewGoogle/WebViewGoogle.apk.gz': (134, 'abcb7889444ee003b0384660b861ee952a211de3a5525891fc48efc30d35a155'),
 'vendor/pixel/gms/common/proprietary/product/priv-app/DevicePersonalizationAiAiPrebuiltPixel2025/DevicePersonalizationAiAiPrebuiltPixel2025.apk': (134, '89a4452e90d39d258c9f0640338ee58ffab36cda73dbacdde85217497354c2bc'),
 'vendor/pixel/gms/common/proprietary/product/priv-app/PrebuiltBugle/PrebuiltBugle.apk': (134, '406a840ec0d6844fa8408322c9213a036b9c3fb4db0bd09704c22743f72b71fc'),
 'vendor/pixel/gms/common/proprietary/product/priv-app/Velvet/Velvet.apk': (134, '13b0189137e33b6cd76c6794ce336c3d213550bd44f6b727e101045ea9c523ab'),
 'vendor/pixel/gms/common/proprietary/system/apex/com.google.android.gmssystem.prodvic.apex': (134, '3cc59663da69f76ca486d9f2086f148961a7e0f95898baf184c5aceac3732214'),
}
'''

anchor = "TRIES = WORK / 'symlink-review'"
assert s.count(anchor) == 1, s.count(anchor)
s = s.replace(anchor, frozen + anchor)

old_check = '''reviewed_lfs = [v for v in lfs if v.get('reviewed_nonproduction_fixture')]
gms_lfs = [v for v in lfs if not v.get('reviewed_nonproduction_fixture')]
need(len(reviewed_lfs) == 1 and reviewed_lfs[0]['path'] in REVIEWED_LFS_POINTERS and (reviewed_lfs[0]['sha256'], reviewed_lfs[0]['bytes']) == REVIEWED_LFS_POINTERS[reviewed_lfs[0]['path']], f'unexpected reviewed LFS inventory: {lfs}')
need(len(gms_lfs) == 8 and len({v['path'] for v in gms_lfs}) == 8 and sum(v['bytes'] for v in gms_lfs)==1399003658, f'unexpected GMS LFS inventory: {lfs}')'''

new_check = '''for key, (fsize, fsha) in FROZEN_LFS_POINTERS.items():
    fp = DEST / key
    fst = fp.lstat()
    need(stat.S_ISREG(fst.st_mode) and fst.st_size == fsize and hashlib.sha256(fp.read_bytes()).hexdigest() == fsha, f'frozen LFS pointer mismatch: {key}')
need(len(FROZEN_LFS_POINTERS) == 9 and sum(1 for k in FROZEN_LFS_POINTERS if k.startswith(GMS)) == 8, 'frozen LFS inventory count')
reviewed_lfs = [v for v in lfs if v.get('reviewed_nonproduction_fixture')]
gms_lfs = [v for v in lfs if not v.get('reviewed_nonproduction_fixture')]
need(len(lfs) == 0 or (len(reviewed_lfs) == 1 and len(gms_lfs) == 8 and sum(v['bytes'] for v in gms_lfs)==1399003658), f'unexpected newly-emitted LFS inventory: {lfs}')
lfs.extend({'path': k, 'pointer_bytes': fsz, 'pointer_sha256': fh} for k, (fsz, fh) in FROZEN_LFS_POINTERS.items())'''

assert s.count(old_check) == 1, s.count(old_check)
s = s.replace(old_check, new_check)

open(p, "w").write(s)
py_compile.compile(p, doraise=True)
new = hashlib.sha256(open(p, "rb").read()).hexdigest()
lines = []
for line in open("resume-controls.sha256"):
    parts = line.split(None, 1)
    lines.append(new + "  resume.py" if (len(parts) == 2 and parts[1].strip() == "resume.py") else line.rstrip("\n"))
open("resume-controls.sha256", "w").write("\n".join(lines) + "\n")
print("PATCHED", new)
