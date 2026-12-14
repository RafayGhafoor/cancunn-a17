#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
for i in $(seq 1 70); do sleep 5; bc=$($S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$bc" = "1" ] && break; done
echo "boot done t=$(( i * 5 ))s"
sleep 45
$S root >/dev/null 2>&1; sleep 3
echo "=== ATCID SERVICE ==="
$S shell 'getprop init.svc.atcid-daemon-u; getprop vendor.mtk.atci.boot_completed; ls -la /dev/socket/adb_atci_socket 2>/dev/null'
echo "=== ATCI CLIENT FD ==="
$S logcat -d -b radio 2>/dev/null | grep -acE "RilAtciClient: commandFd < 0"
echo "=== AT ERRORS ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "something wrong|AT\+ECAPABILITY|AT\+EFCELL" | head -5 | cut -c1-160
echo "=== AT TRAFFIC ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CEVDP|EVDP|EVDCNW|AT\+CIREP" | head -8 | cut -c1-165
echo "=== CIREPI ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS" | tail -5 | cut -c1-165
echo "=== EREG ==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -3 | cut -c1-165
echo "=== EIMSREG ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -8 | cut -c1-165
echo "=== MMTEL ==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "=== VOPS ==="
$S shell 'dumpsys telephony.registry | grep -m1 -oE "mVopsSupport = [0-9] mEmcBearerSupport = [0-9]"'
