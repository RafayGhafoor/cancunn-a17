import hashlib, json, re, time
from pathlib import Path

RELAY = Path('/mnt/aosp-out/cancunn-gms-lfs-relay-01')
SRC = Path('/mnt/aosp-out/cancunn-source-stage.lclbRkPw/source')
VER = json.loads((RELAY / 'VERIFIED.json').read_text())

FROZEN_POINTERS = {
 'vendor/pixel/gms/common/proprietary/product/app/Maps/Maps.apk': 'ef8cce7ff925df3465b170048b43b3551d1365988c415837eca5a27368b93eda',
 'vendor/pixel/gms/common/proprietary/product/app/Photos/Photos.apk': '3087918e43487e6f2c13f387240f11ae829f00331dae9ffac133726115372ce7',
 'vendor/pixel/gms/common/proprietary/product/app/PrebuiltGmail/PrebuiltGmail.apk': '693dc6119061f39799a569c6bbd3b99302b1aec8a7df09f7b33869cf5fab3b94',
 'vendor/pixel/gms/common/proprietary/product/app/WebViewGoogle/WebViewGoogle.apk.gz': 'abcb7889444ee003b0384660b861ee952a211de3a5525891fc48efc30d35a155',
 'vendor/pixel/gms/common/proprietary/product/priv-app/DevicePersonalizationAiAiPrebuiltPixel2025/DevicePersonalizationAiAiPrebuiltPixel2025.apk': '89a4452e90d39d258c9f0640338ee58ffab36cda73dbacdde85217497354c2bc',
 'vendor/pixel/gms/common/proprietary/product/priv-app/PrebuiltBugle/PrebuiltBugle.apk': '406a840ec0d6844fa8408322c9213a036b9c3fb4db0bd09704c22743f72b71fc',
 'vendor/pixel/gms/common/proprietary/product/priv-app/Velvet/Velvet.apk': '13b0189137e33b6cd76c6794ce336c3d213550bd44f6b727e101045ea9c523ab',
 'vendor/pixel/gms/common/proprietary/system/apex/com.google.android.gmssystem.prodvic.apex': '3cc59663da69f76ca486d9f2086f148961a7e0f95898baf184c5aceac3732214',
 'external/rust/android-crates-io/crates/android_bp/src/test_db.tar.xz': 'c15ed7810e0ca86946f20849b8d426b7cf2f8f838b70dde07f430a7cd729f667',
}

records = []
for f in VER['files']:
    rel = f['path']
    if not rel.startswith('payload/'):
        continue
    dest = SRC / rel[len('payload/'):]
    h = hashlib.sha256(dest.read_bytes()).hexdigest()
    assert h == f['sha256'] and dest.stat().st_size == f['bytes'], rel
    if f.get('kind') == 'gms-lfs':
        assert FROZEN_POINTERS[str(dest.relative_to(SRC))] is not None
        records.append({'path': str(dest.relative_to(SRC)), 'sha256': h, 'bytes': f['bytes'],
                        'replaced_pointer_sha256': FROZEN_POINTERS[str(dest.relative_to(SRC))],
                        'kind': 'gms-lfs'})
    else:
        records.append({'path': str(dest.relative_to(SRC)), 'sha256': h, 'bytes': f['bytes'], 'kind': 'uapi'})

# The reviewed non-production fixture pointer remains a pointer, unchanged.
fx = SRC / 'external/rust/android-crates-io/crates/android_bp/src/test_db.tar.xz'
assert hashlib.sha256(fx.read_bytes()).hexdigest() == FROZEN_POINTERS[str(fx.relative_to(SRC))]
assert len(records) == 9

out = Path('/mnt/aosp-out/cancunn-source-stage.lclbRkPw/gms-lfs-hydrated.json')
out.write_text(json.dumps({'records': records, 'time': time.strftime('%FT%TZ', time.gmtime())}, indent=2) + '\n')
os.chmod(out, 0o600)
print('HYDRATION_VERIFIED', len(records))
