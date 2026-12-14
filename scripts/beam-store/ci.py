"""Single job entry point, with ephemeral APK key. Publication is a separate job."""
from pathlib import Path
import os
import shutil
from store import Shop, NAME

name = os.environ['PKG']
if not NAME.fullmatch(name):
    raise SystemExit('invalid name')
base = Path.cwd()
shop = Shop(base/'owrt', base/'shop', base/'root',
            base/'src/linux-7.3.8' if name.startswith('kmod-') else None)
if shop.status(name, False)['state'] != 'missing':
    raise SystemExit('not a supported recipe')
shop.build(name)
if shop.status(name, False)['state'] != 'ready':
    print((base/'shop'/f'{name}.log').read_text(errors='replace')[-4500:])
    raise SystemExit('build failed')
shutil.copytree(base/'shop'/name, base/'out')
