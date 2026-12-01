#!/bin/bash
cd "$(dirname "$0")"
URL='https://altushost-swe.dl.sourceforge.net/project/pixelos-releases/seventeen/cancunf/PixelOS_cancunf-17.0-20261114-0655.zip?viasf=1&fid=b42efd11b3d5b56b&e=1796103060&st=MKCrn5W3oFw13xA4dDdk6w'
SIZE=2511447595
CHUNK=$(( 64 * 1024 * 1024 ))
# sha256 file to write as we verify each chunk
: > cancunf-rom-chunks.txt
i=0
while [ $(( i * CHUNK )) -lt $SIZE ]; do
  off=$(( i * CHUNK )); len=$CHUNK
  [ $(( off + len )) -gt $SIZE ] && len=$(( SIZE - off ))
  for try in 1 2 3 4 5; do
    curl -sS --max-time 280 -H "Range: bytes=$off-$(( off + len - 1 ))" "$URL" -o "rom-chunk-$i.bin"
    h=$(shasum -a 256 "rom-chunk-$i.bin" | cut -c1-64)
    sz=$(stat -f %z "rom-chunk-$i.bin" 2>/dev/null || echo 0)
    if [ "$sz" -eq "$len" ]; then
      echo "$i $off $len $h"
      echo "$i $off $len $h" >> cancunf-rom-chunks.txt
      break
    else
      echo "chunk $i try=$try size=$sz want=$len"
    fi
  done
  i=$(( i + 1 ))
done
total=$(echo "$(( (SIZE + CHUNK - 1) / CHUNK ))")
okn=$(wc -l < cancunf-rom-chunks.txt | tr -d ' ')
echo "VERIFIED $okn/$total chunks (sizes only, no source hashes available - SF publishes none)"
if [ "$okn" -eq "$total" ]; then
  rm -f PixelOS_cancunf-17.zip
  for c in $(seq 0 $(( total - 1 ))); do cat "rom-chunk-$c.bin" >> PixelOS_cancunf-17.zip; done
  shasum -a 256 PixelOS_cancunf-17.zip
  rm -f rom-chunk-*.bin
fi
