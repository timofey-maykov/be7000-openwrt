"""Generate public search metadata, never publish paths or build commands."""
from pathlib import Path
import sys,json
from store import Shop
base=Path(sys.argv[1])
s=Shop(base/'owrt',base/'catalogue',base/'root',base/'frozen/src/linux-7.3.8')
print(json.dumps([[r['name'],r['title'],r['category'],r['feed'],r['version'],int(bool(r['target']))]
                  for r in sorted(s.rows.values(),key=lambda r:r['name'])],ensure_ascii=False,separators=(',',':')))
