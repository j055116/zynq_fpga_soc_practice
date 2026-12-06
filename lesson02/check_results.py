"""Compare actual RTL output beats against an independent Python reference."""
import csv
import sys
from pathlib import Path

path = Path(sys.argv[1] if len(sys.argv) > 1 else "build/results.csv")
frames = [(8, 0, 10), (4, 10, 1), (1, 0xFFFFFFFF, 1), (2, 0, 3)]
expected = []
for n, base, bias in frames:
    words = [(base + i + bias) & 0xFFFFFFFF for i in range(n)]
    print(f"REFERENCE n={n} sum={sum(words) & 0xFFFFFFFF}")
    expected.extend((word, int(i == n - 1)) for i, word in enumerate(words))
with path.open(newline="") as file:
    actual = [(int(row["data"]), int(row["last"])) for row in csv.DictReader(file)]
if actual != expected:
    raise SystemExit(f"FAIL: expected {expected}, got {actual}")
print(f"PYTHON CHECK PASSED: {len(actual)} output beats")
