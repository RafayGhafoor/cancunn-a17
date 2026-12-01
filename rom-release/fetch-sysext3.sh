#!/bin/bash
cd "$(dirname "$0")"
while read -r i off len want; do
  if [ -f "chunk-$i.ok" ]; then continue; fi
  for try in 1 2 3 4; do
    curl -sS --max-time 240 -u '5ptszfc7:AykGCoCoUoiIkVWAvow8ZcsD' \
      -H "Range: bytes=$off-$(( off + len - 1 ))" \
      "http://213.136.82.93:8888/e163e9/systemext-motocc3.img" \
      -o "chunk-$i.bin"
    got=$(shasum -a 256 "chunk-$i.bin" | cut -c1-64)
    if [ "$got" = "$want" ]; then
      echo "chunk $i OK try=$try"
      touch "chunk-$i.ok"
      break
    else
      echo "chunk $i try=$try mismatch"
    fi
  done
done < sysext-chunk-hashes.txt
okn=$(ls chunk-*.ok 2>/dev/null | wc -l | tr -d ' ')
total=$(wc -l < sysext-chunk-hashes.txt | tr -d ' ')
echo "VERIFIED $okn/$total"
if [ "$okn" -eq "$total" ]; then
  rm -f systemext-motocc3.img
  cat chunk-0.bin chunk-1.bin chunk-2.bin chunk-3.bin chunk-4.bin \
      chunk-5.bin chunk-6.bin chunk-7.bin chunk-8.bin chunk-9.bin \
      chunk-10.bin > systemext-motocc3.img
  shasum -a 256 systemext-motocc3.img
  rm -f chunk-*.bin chunk-*.ok
fi
