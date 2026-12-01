# cancunn boot packaging review — not flash approval

Target: Moto G Power 5G (2024), XT2415V / cancunn, stock build `V1UDS35H.26-14-6-10`; carrier channel unconfirmed. Device pin `d48e42bf7564e15a737e9c2dfdcfd5c01d25ecb0`, common pin `acccab12cdf0a4a4f0f37317787b00b730e9a465`.

## Independently checked reference

- Google GKI `android12-5.10-2024-08_r11`, CI build `12885890`, `kernel_aarch64`, commit `5659b677bcebcb4d4c5616f07ce817fadf62afa5`. The compressed kernel field from the local Slot B boot backup matches the certified Google ZIP's kernel field; the raw Image hash also matches Google's CI record (`5e2a1edf015174d54a0b045137e081b249323e4bb4a8b2fc4b76bc3a9560e34d`). No Magisk ramdisk is a build input.
- `vmlinux.symvers` SHA-256 `34e50abecf5f7033d5ae01fbb55f51b928776c7c4f2e3b358371dbb53af4e418`; `module_layout` CRC `0x7c24b32d`. Normal-boot static module dependency and CRC checks passed. Recovery may load four DLKM consumers whose two providers are absent from the early recovery closure; this remains unverified.
- The public UAPI archive (SHA-256 `84f67fa3bd15e566bb0cab15cad35176bcfc8b2f275f9d21b5ec0f32aca7ccf6`) is staged on Petros. The actual extraction action reproduced all 912 expected headers; the selected ARM64 `libtinycompress` compile and link passed. This does not prove a device userspace ABI or authenticate Motorola images.

## Write-set review

The pinned full OTA lists `boot`, `system`, `dtbo`, `system_ext`, `product`, `vendor`, `vendor_dlkm`, `vendor_boot`, `vbmeta`, and `vbmeta_system`. An image-only diagnostic could omit writes to `vendor_boot` and `dtbo`; this is not equivalent to the full OTA, which updates both and includes recovery in `vendor_boot`. Shipping stock bytes in a payload is still a write. No preservation package has been built or approved.

For a preservation candidate, the listed partitions minus `vendor_boot` and `dtbo` are an upper bound for review, not a flash allowlist. Derive the actual write-set from the completed payload, image and group metadata, and every installer action. Reject unexpected partitions and any bootloader, modem firmware, identity, or calibration writes. Verify the intended slot, dynamic partition and snapshot behavior, AVB keys/descriptors/counters and partition sizes, including overhead (64 MiB boot/vendor_boot; 8 MiB dtbo). Do not assume the inactive slot guarantees recovery.

## Open gates

The local `vendor_boot` and `dtbo` backups have valid structure and capture hashes, but neither slot's captured top-level vbmeta authenticates them. The unsigned local footers are not OEM proof. Obtain trusted Motorola evidence for the exact SKU/channel/build, or an independently verified equivalent, before accepting retained boot-chain inputs. Check full covered ranges (including the DTBO trailer), overlay selection/application, vendor ramdisk fragments and normal/recovery/DLKM module order and identity. Pin a coherent kernel/module/DT set; the public GKI reference is not a replacement for the whole stock stack. Preserve separate ramdisk and DLKM phase copies rather than flattening by basename. No phone input transfer, build, signing, or flashing is approved by this note.
