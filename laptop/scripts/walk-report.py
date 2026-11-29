"""Standing (250-420 s) vs walking (425-700 s) frame stats of a walking-test log."""
import sys, re, datetime


def ts(l):
    m = re.match(r'(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d+)Z', l)
    return datetime.datetime.fromisoformat(m.group(1)) if m else None


def med(v):
    v = sorted(v)
    return v[len(v) // 2] if v else 0


for f in sys.argv[1:]:
    lines = open(f, encoding='utf8', errors='replace').read().splitlines()
    t0 = next(ts(l) for l in lines if ts(l))
    walk, stand, longs, mem = [], [], [], []
    for l in lines:
        t = ts(l)
        if not t:
            continue
        s = (t - t0).total_seconds()
        m = re.search(r'([0-9.]+) fps, ([0-9.]+) ms/frame \(([0-9.]+) preparing: copies ([0-9.]+) ms ([0-9.]+) MB, textures ([0-9.]+) ms .*?; ([0-9.]+) on the GPU; ([0-9.]+) copying back.*?(\d+) draws', l)
        if m:
            row = tuple(float(x) for x in m.groups())
            (walk if 425 <= s <= 700 else stand if 250 <= s < 420 else []).append(row)
        m = re.search(r'long frame \d+ at ([0-9.]+) s: (\d+) ms', l)
        if m and 425 <= float(m.group(1)) <= 700:
            longs.append(int(m.group(2)))
        m = re.search(r"card's own in use at most (\d+) MB", l)
        if m and 425 <= s <= 700:
            mem.append(int(m.group(1)))
    print(f)
    for name, rows in (('  standing', stand), ('  walking ', walk)):
        if not rows:
            print(name, 'no samples')
            continue
        c = list(zip(*rows))
        print(f"{name}: n={len(rows)} ms/frame med {med(c[1]):.0f} | prep {med(c[2]):.0f} copies {med(c[3]):.0f} ms {med(c[4]):.0f} MB tex {med(c[5]):.1f} | gpu {med(c[6]):.0f} | back {med(c[7]):.0f} | draws {med(c[8]):.0f}")
    print(f"  walking: >250 ms {sum(1 for x in longs if x > 250)}, >900 ms {sum(1 for x in longs if x > 900)}, worst {max(longs) if longs else 0} ms, card MB med {med(mem)}")
