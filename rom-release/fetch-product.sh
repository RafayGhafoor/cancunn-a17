#!/bin/bash
cd "$(dirname "$0")"
URL='http://213.136.82.93:8888/e163e9/product-restore.img'
okn=0; total=0
while read -r i off len want; do
  total=$((total+1))
  for try in 1 2 3 4 5; do
    curl -sS --max-time 280 -H "Range: bytes=$off-$((off+len-1))" "http://5ptszfc7:AykGCoCoUoiIkVWAvow8ZcsD@213.136.82.93:8888/e163e9/product-restore.img" -o "pchunk-$i.bin" 2>/dev/null
    got=$(shasum -a 256 "pchunk-$i.bin" 2>/dev/null | cut -c1-64)
    if [ "$got" = "$want" ]; then echo "chunk $i OK"; okn=$((okn+1)); break; else echo "chunk $i try=$try mismatch"; fi
  done
done < product-chunks.txt
echo "VERIFIED $okn/$total"
if [ "$okn" -eq "$total" ]; then
  rm -f product-restore.img
  for c in $(seq 0 $((total-1))); do cat "pchunk-$c.bin" >> product-restore.img; done
  shasum -a 256 product-restore.img
  rm -f pchunk-*.bin
fi
