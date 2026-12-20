"""Makes the web pages the CV QR codes open (public/files/, git-ignored). Run after changing a CV, then deploy hosting.
A page, not the bare PDF: many phone scanners show a blank screen or only download a PDF. Needs: pymupdf"""
import pathlib, shutil
import pymupdf

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / 'public' / 'files'
CVS = {'huzaifa': ('Muhammad Huzaifa Samad', 'Muhammad Huzaifa Samad - CV.pdf'), 'zarmaan': ('Muhammad Amir Zarmaan Ullah Khan', 'zarmaan.pdf')}

OUT.mkdir(parents=True, exist_ok=True)
for key, (name, pdf) in CVS.items():
    shutil.copyfile(ROOT / 'CV' / pdf, OUT / f'{key}-cv.pdf')
    imgs = ''
    for n, page in enumerate(pymupdf.open(ROOT / 'CV' / pdf), 1):
        pix = page.get_pixmap(dpi=200)
        pix.save(OUT / f'{key}-{n}.png')
        imgs += f'<img src="/files/{key}-{n}.png" width="{pix.w}" height="{pix.h}" alt="CV of {name}, page {n}">\n'
    (OUT / f'{key}.html').write_text(f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="robots" content="noindex">
<title>{name} | CV</title>
<style>
body{{margin:0;background:#e9eef0;color:#0a1f23;font:17px/1.4 system-ui,sans-serif}}
header{{display:flex;flex-wrap:wrap;gap:10px 16px;align-items:center;justify-content:space-between;max-width:900px;margin:auto;padding:16px}}
h1{{font-size:20px;margin:0}}
a{{background:#0b4a52;color:#fff;text-decoration:none;font-weight:600;padding:11px 18px;border-radius:8px}}
img{{display:block;width:100%;max-width:900px;height:auto;margin:0 auto 12px;background:#fff}}
</style></head><body>
<header><h1>{name}</h1><a href="/files/{key}-cv.pdf">Open PDF</a></header>
{imgs}</body></html>
''', 'utf-8')
    print(key, n, 'pages')
