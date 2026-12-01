import hashlib,json,os,pathlib,re,sys
work,r=map(pathlib.Path,sys.argv[1:]); out=work/'out'; soong=out/'soong'
ns='hardware/google/pixel/power-libperfmgr'; hal=b'android.hardware.power-service.pixel-libperfmgr'
uapi='device/motorola/cancunn-kernels/5.10/kernel-uapi-headers.tar.gz'
v=json.loads((soong/'soong.custom_cancunn.variables').read_text())
assert v['NamespacesToExport'].count(ns)==1
lv=v['VendorVars']['lineageVarsPlugin']; assert lv['TARGET_PREBUILT_KERNEL_HEADERS']==uapi and lv['KERNEL_ARCH']=='arm64' and lv['KERNEL_BUILD_OUT_PREFIX']==str(work/'view')+'/'
for f in ('soong.environment.available','soong.environment.used.custom_cancunn.build'):
    entries=json.loads((soong/f).read_text()); assert any(x['Key']=='TARGET_PREBUILT_KERNEL_HEADERS' and x['Value']==uapi for x in entries)
export=[]; block=[]
with (soong/'Android-custom_cancunn.mk').open('rb') as f:
    for line in f:
        if line.startswith(b'include $(CLEAR_VARS)'): block=[line]
        elif block:
            block.append(line)
            if line.startswith(b'include ') and not line.startswith(b'include $(CLEAR_VARS)'):
                if b'LOCAL_MODULE := '+hal+b'\n' in block: export.append(b''.join(block))
                block=[]
assert len(export)==1, f'exact HAL export count {len(export)}'
entry=export[0]; assert b'LOCAL_MODULE_CLASS := EXECUTABLES' in entry and b'LOCAL_VENDOR_MODULE := true' in entry,repr(entry[:2400])
assert b'/android_vendor_arm64' in entry or re.search(rb'LOCAL_MODULE_TARGET_ARCH := arm64\b',entry),repr(entry[:2400])
assert not v.get('Allow_missing_dependencies',False)
legacy=b'out/target/product/cancunn/vendor/lib64/libmnl.so:'
target=b'out/target/product/cancunn/vendor/lib64/mt6855/libmnl.so:'
platform=(b'out/target/product/cancunn/system/lib/libmnl.so:',b'out/target/product/cancunn/system/lib64/libmnl.so:')
with (soong/'installs-custom_cancunn.mk').open('rb') as f:
    legacy_rules=[]; targets=[]; platforms=set()
    for line in f:
        if line.startswith(legacy): legacy_rules.append(line+next(f)+next(f))
        if line.startswith(target): targets.append(line)
        for name in platform:
            if line.startswith(name): platforms.add(name)
assert len(legacy_rules)==len(targets)==1 and len(platforms)==2
assert b'ln -sfn /vendor/lib64/mt6855/libmnl.so $@' in legacy_rules[0]
assert b'/libmnl_mtk/' in targets[0]
graphs=[soong/'build.custom_cancunn.ninja',out/'build-custom_cancunn.ninja',out/'combined-custom_cancunn.ninja']; files={}
for p in graphs:
    assert p.is_file() and p.stat().st_size>0,p
    with p.open('rb') as f: files[str(p.relative_to(work))]={'bytes':p.stat().st_size,'sha256':hashlib.file_digest(f,'sha256').hexdigest()}
assert not (out/'target/product/cancunn/boot.img').exists()
with (r/'graph-verified.json').open('x') as f:
    json.dump(dict(namespace=ns,power_hal=hal.decode(),power_hal_make_export_count=1,power_hal_variant='vendor arm64',graphs=files,uapi=uapi,libmnl_legacy_rule=legacy_rules[0].decode(),libmnl_target_rule=targets[0].decode(),libmnl_platform_variants=2,kati_success=True,target_ninja=False),f,sort_keys=True);f.write('\n');f.flush();os.fsync(f.fileno())
