"""Builds the landscape 3 x 2 ft banner and the A4 card sheet (4 cards), and scan-tests every QR code.
Run: python build.py   (needs: segno pymupdf opencv-python-headless, and Chrome)"""
import io, pathlib, subprocess
import cv2, numpy as np, pymupdf, segno

HERE = pathlib.Path(__file__).resolve().parent
CHROME = r'C:\Program Files\Google\Chrome\Application\chrome.exe'
# The CV links are ours (firebase.json rewrites), so a CV can be replaced after printing.
CODES = {'page': 'https://cui-career-expo.pages.dev/fa26/zari/',
         'huzaifa': 'https://zaripro-a7d6a.web.app/huzaifa',
         'zarmaan': 'https://zaripro-a7d6a.web.app/zarmaan'}


def qr_svg(url):
    """QR code with the Z tile in the middle; level H still reads with up to 30% lost, the tile hides about 6%."""
    qr, b = segno.make(url, error='h', boost_error=False, micro=False), io.BytesIO()
    qr.save(b, kind='svg', border=0, xmldecl=False, svgns=True, omitsize=True)
    o = (qr.symbol_size(border=0)[0] - 9) / 2
    tile = (f'<g transform="translate({o} {o})"><path fill="#fff" d="M0 0h9v9H0z"/><rect x=".6" y=".6" width="7.8" height="7.8" rx="1.9" fill="#93F1F7"/>'
            '<path fill="#04181a" d="M2.7 2.5h3.6v1L4.25 5.5H6.3v1H2.7v-1L4.75 3.5H2.7z"/></g>')
    return b.getvalue().decode().replace('</svg>', tile + '</svg>')


def fill(html):
    for code, url in CODES.items():
        html = html.replace('{{%s}}' % code, qr_svg(url))
    assert '{{' not in html
    return html


def build(html, name, size_mm, dpi):
    """Prints html to one PDF page plus a PNG preview; returns the page as an image."""
    out, page = HERE.parent / f'{name}.pdf', HERE / '_page.html'
    page.write_text(fill(html), 'utf-8')
    subprocess.run([CHROME, '--headless', '--disable-gpu', '--no-pdf-header-footer', '--virtual-time-budget=5000',
                    f'--print-to-pdf={out}', page.as_uri()], check=True, capture_output=True, timeout=120)
    page.unlink()
    doc = pymupdf.open(out)
    got = [v / 72 * 25.4 for v in doc[0].rect.br]
    assert len(doc) == 1 and np.allclose(got, size_mm, atol=.5), (len(doc), got)
    pix = doc[0].get_pixmap(dpi=dpi)
    pix.save(out.with_suffix('.png'))
    return np.frombuffer(pix.samples, np.uint8).reshape(pix.h, pix.w, pix.n)[:, :, ::-1].copy()


def scan(img, x, y, size, page_w):
    """Reads the code at x, y (mm) on its own, the way a phone sees it."""
    k, q = img.shape[1] / page_w, size * .07
    x0, x1, y0, y1 = (int(v * k) for v in (x - q, x + size + q, y - q, y + size + q))
    return cv2.QRCodeDetector().detectAndDecode(img[y0:y1, x0:x1])[0]


if __name__ == '__main__':
    img = build((HERE / 'poster.html').read_text('utf-8'), 'ZARI Career Expo Poster', (914.4, 609.6), 60)
    got = [scan(img, 22 + i * 290.13, 482.6, 104, 914.4) for i in range(3)]
    assert got == list(CODES.values()), got

    sheet = (HERE / 'cards.html').read_text('utf-8').replace('{{cards}}', (HERE / 'card.html').read_text('utf-8') * 4)
    img = build(sheet, 'ZARI Career Expo Cards (4 per A4)', (297, 210), 200)
    for cy in (0, 1):
        for cx in (0, 1):
            card = img[cy * img.shape[0] // 2:(cy + 1) * img.shape[0] // 2, cx * img.shape[1] // 2:(cx + 1) * img.shape[1] // 2]
            ok, texts, *_ = cv2.QRCodeDetector().detectAndDecodeMulti(card)
            assert set(texts) == set(CODES.values()), (cx, cy, texts)
    print('OK: poster 3 codes, cards 4 x 3 codes')
