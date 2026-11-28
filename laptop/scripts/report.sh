#!/usr/bin/env bash
# A detailed report of one or more test runs (vt-<name> folders), side by side:
#   bash report.sh R1 LW RS3
# Frame time and its parts (last 40 frame lines), texture queue, card memory, waits that settle
# submissions, layer warnings by kind, crash/device removal, and the frames captured.
cd "$(dirname "$0")"
for name in "$@"; do
  d="vt-$name"; [ -f "$d/log.txt" ] || { echo "== $name: no log"; continue; }
  echo "================ $name  ($(cat "$d/env.txt" 2>/dev/null | tr -d '\r' | tr ' ' '\n' | grep -E 'RENDER_SCALE|BUDGET|RESIDENT|LATE_WAIT_LISTS|UNWATCHED|AMBIENT|RT_MISS' | tr '\n' ' '))"
  grep ' fps, ' "$d/log.txt" | awk '$0 ~ / [0-9]\.[0-9] fps/' | tail -40 | sed -E 's/.* ([0-9.]+) fps, ([0-9.]+) ms\/frame \(([0-9.]+) preparing: copies ([0-9.]+) ms ([0-9.]+) MB, textures ([0-9.]+) ms ([0-9.]+) MB; ([0-9.]+) on the GPU; ([0-9.]+) copying back ([0-9.]+) MB\), ([0-9]+) draws.*/\1 \2 \3 \4 \5 \6 \7 \8 \9 \10 \11/' \
    | awk '{for(i=1;i<=9;i++){s[i]+=$i}; if($2>mx)mx=$2; if(mn==""||$2<mn)mn=$2; n++} END{if(n) printf "fps %.2f | frame %.0f ms (best %.0f, worst %.0f) | CPU preparing %.0f (copies %.0f ms %.0f MB, textures %.0f ms %.0f MB) | GPU %.0f | copy-back %.0f ms  [%d lines]\n", s[1]/n,s[2]/n,mn,mx,s[3]/n,s[4]/n,s[5]/n,s[6]/n,s[7]/n,s[8]/n,s[9]/n,n}'
  echo "draws:    $(grep ' fps, ' "$d/log.txt" | tail -40 | grep -o '[0-9]* draws/frame' | awk '{s+=$1;n++} END{if(n) printf "%.0f a frame", s/n}')"
  # cutscenes/loading: the frame log's usual frames over 200 ms in the first 6 minutes (before the world)
  echo "cutscene: $(t0=$(head -1 "$d/log.txt" | cut -c12-19); grep 'usual frame (the mean' "$d/log.txt" | awk -v t0="$t0" '{split(substr($1,12,8),a,":"); split(t0,b,":"); s=(a[1]*3600+a[2]*60+a[3])-(b[1]*3600+b[2]*60+b[3]); if(s<0)s+=86400; if (s<360) print}' | sed -E 's/^.*not long\): ([0-9]+) ms .*copies ([0-9.]+) ms ([0-9.]+) MB; copy-back ([0-9.]+) ms.*/\1 \2 \3 \4/' | awk '$1>200 {f+=$1; c+=$2; m+=$3; b+=$4; n++} END{if(n) printf "%.0f ms a frame (%.1f fps) over %d readings; copies %.0f ms %.0f MB, copy-back %.0f ms", f/n, 1000/(f/n), n, c/n, m/n, b/n; else print "none"}')"
  echo "textures: $(grep -o 'the queue: [0-9]* slots, [0-9]* of them due (the oldest written [0-9]* frames ago), [0-9]* waiting for their memory, [0-9]* uploaded in part' "$d/log.txt" | tail -1)"
  echo "card:     $(grep 'memory of textures' "$d/log.txt" | tail -1 | grep -o 'the card: [0-9]* MB in use of a budget of [0-9]* MB')   PC: $(grep -o '[0-9]* MB private ([0-9]* MB of it in memory' "$d/log.txt" | tail -1)"
  echo "RAM:      $(grep -o 'the PC has [0-9]* MB free and [0-9]* MB left to commit' "$d/log.txt" | awk '{f=$4; c=$8; if (n==0 || f<mf) mf=f; if (n==0 || c<mc) mc=c; lf=f; lc=c; n++} END{if(n) printf "at the end %d MB free, %d MB left to commit; lowest %d MB free, %d MB to commit", lf, lc, mf, mc}')   windows in PC memory: $(grep -o 'of them [0-9]* windows outside buffers [0-9]* MB' "$d/log.txt" | tail -1)"
  echo "settles:  $(grep 'of the waiting for the card in settles' "$d/log.txt" | tail -1 | sed -E 's/.*by what settled: //' | cut -c1-260)"
  echo "tables:   $(grep -o '[0-9]* tables asked, [0-9]* refused' "$d/log.txt" | tail -1)   dropped: $(grep -o 'dropped [0-9]* without a host pipeline ([0-9]* being made) and [0-9]* indirect' "$d/log.txt" | tail -1)"
  echo "resident: $(grep -c 'VICTORY_RESIDENT_LOD' "$d/log.txt") lines; last: $(grep 'VICTORY_RESIDENT_LOD' "$d/log.txt" | tail -1 | sed -E 's/^.*INFO [a-z_:]+: //' | cut -c1-140)"
  echo "warnings by kind:"; grep -E ' WARN | ERROR ' "$d/log.txt" | sed -E 's/^[0-9T:.Z-]+ +//; s/(0x)?[0-9a-f]{6,}/X/g; s/[0-9]+/N/g' | cut -c1-110 | sort | uniq -c | sort -rn | head -8
  echo "removed: $(grep -c 'removed' "$d/log.txt")   end: $(tail -1 "$d/memory.csv")"
  echo "frames:   $(ls "$d/frames" 2>/dev/null | grep png | while read f; do s=$(stat -c %s "$d/frames/$f"); [ "$s" -gt 5000 ] && printf '%s ' "$f"; done)"
done
