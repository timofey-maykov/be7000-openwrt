"""Trim Go compiler cache only, never the module store or release files."""
from pathlib import Path
import sys

root = Path(sys.argv[1])
files = [(f.stat().st_mtime_ns, f.stat().st_size, f)
         for f in root.glob('[0-9a-f][0-9a-f]/*') if f.is_file() and not f.is_symlink()]
total = sum(size for _, size, _ in files)
for _, size, path in sorted(files):
    if total <= 384 * 1024 ** 2:
        break
    path.unlink()
    total -= size
