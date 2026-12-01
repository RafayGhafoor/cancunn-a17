#!/usr/bin/python3 -I
"""Post-build artifact verification for the custom_cancunn full ROM build.

Run by rom-runner.py after the worker exits 0. Asserts the build actually
produced a boot image and a target-files and/or OTA zip (existence and nonzero
size only — no device-specific size expectations for this first build), and
records sha256+bytes of every produced artifact into
<mount/aosp-out/cancunn-rom-build-01>/BUILD-VERIFIED.json.
"""
import glob
import hashlib
import json
import os
import sys
from pathlib import Path


def need(value, msg):
    if not value:
        raise SystemExit('VERIFY_BUILD_FAIL: '+msg)


def main():
    work = Path(sys.argv[1])
    prod = work/'out'/'target'/'product'/'cancunn'
    need(prod.is_dir(), f'missing {prod}')
    artifacts = {}

    def record(path):
        need(path.is_file() and not path.is_symlink() and path.stat().st_size > 0,
              f'{path.name} missing, not regular, or empty')
        with path.open('rb') as f:
            artifacts[path.name] = {'bytes': path.stat().st_size,
                                    'sha256': hashlib.file_digest(f, 'sha256').hexdigest()}

    need((prod/'boot.img').is_file() or (prod/'vendor_boot.img').is_file(),
         'neither boot.img nor vendor_boot.img was produced')
    for name in ('boot.img', 'vendor_boot.img', 'recovery.img', 'dtbo.img', 'dtb.img',
                 'vbmeta.img', 'super.img', 'vendor.img'):
        p = prod/name
        if p.is_file():
            record(p)
    target_files = sorted(Path(x) for x in glob.glob(str(prod/'*-target_files-*.zip')))
    ota = sorted(Path(x) for x in glob.glob(str(prod/'*-ota*.zip')))
    need(target_files or ota, 'no target_files zip and no OTA zip were produced')
    for z in target_files+ota:
        record(z)
    receipt = {
        'workspace': str(work),
        'make_target': 'otapackage',
        'product': 'custom_cancunn',
        'device': 'cancunn',
        'target_release': 'cp2a',
        'target_build_variant': 'userdebug',
        'custom_build': 'cancunn',
        'signed_with_private_keys': False,
        'boot_image': (prod/'boot.img').is_file(),
        'vendor_boot_image': (prod/'vendor_boot.img').is_file(),
        'target_files_zips': [x.name for x in target_files],
        'ota_zips': [x.name for x in ota],
        'artifacts': artifacts,
    }
    dest = work/'BUILD-VERIFIED.json'
    with dest.open('x') as f:
        json.dump(receipt, f, indent=1, sort_keys=True)
        f.write('\n')
        f.flush()
        os.fsync(f.fileno())
    print(f'BUILD_VERIFIED artifacts={len(artifacts)} target_files={len(target_files)} ota={len(ota)}')


if __name__ == '__main__':
    main()
