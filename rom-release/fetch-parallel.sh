#!/bin/bash
# Parallel verified chunk fetch from Hayden miniserve
cd "$(dirname "$0")"
NAME="$1"
[ -z "$NAME" ] && { echo "usage: $0 <image-base-name>"; exit 2; }
MAN="chunks-$NAME.txt"
OUT="restore-$NAME.img"
[ -f "$MAN" ] || { echo "no manifest $MAN"; exit 2; }
BASE="http://5ptszfc7:AykGCoCoUoiIkVWAvow8ZcsD@213.136.82.93:8888/e163e9/restore-$NAME.img"
total=$(wc -l < "$MAN" | tr -d ' ')
echo "fetching $NAME: $total chunks"

fetch_one() {
  local i="$1" off="$2" len="$3" want="$4"
  local url="http://5ptszfc7:AykGCoCoUoiIkVWAvow8ZcsD@213.136.82.93:8888/e163e9/restore-$NAME.img"
  for try in 1 2 3 4 5 6; do
    curl -sS --max-time 300 -H "Range: bytes=$off-$((off+len-1))" "$url" -o "pc-$NAME-$i.bin" 2>/dev/null
    got=$(shasum -a 256 "pc-$NAME-$i.bin" 2>/dev/null | cut -c1-64)
    if [ "$got" = "$want" ]; then echo "OK $i"; return 0; fi
  done
  echo "FAIL $i"; return 1
}
export -f fetch_one
export NAME

# 4-way parallel
awk '{print $1, $2, $3, $4}' "$MAN" | xargs -P 4 -n 4 bash -c 'fetch_one "$0" "$1" "$2" "$3"' > "log-$NAME.txt" 2>&1
okn=$(grep -c '^OK ' "log-$NAME.txt" || true)
echo "VERIFIED $okn/$total"
if [ "$okn" -eq "$total" ]; then
  rm -f "$OUT"
  for c in $(seq 0 $((total-1))); do cat "pc-$NAME-$c.bin" >> "$OUT"; done
  echo "FINAL: $(shasum -a 256 "$OUT" | cut -c1-64)"
  rm -f pc-$NAME-*.bin
else
  echo "INCOMPLETE — retry"; grep '^FAIL' "log-$NAME.txt" | head -5
fi
