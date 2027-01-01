"""Draws the App Store header and search results images. Needs Google Chrome and Pillow.
Run: python3 render.py"""
import pathlib, subprocess, tempfile
from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parent
SHOT = OUT.parent / "screenshots-6.3" / "5-Ringing.png"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

DEFS = """<defs>
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2b0d12"/><stop offset=".42" stop-color="#7d2a0c"/><stop offset=".72" stop-color="#d65c08"/><stop offset="1" stop-color="#ffab2b"/></linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="#ffb23a" stop-opacity=".75"/><stop offset=".5" stop-color="#ff8a1a" stop-opacity=".28"/><stop offset="1" stop-color="#ff8a1a" stop-opacity="0"/></radialGradient>
<linearGradient id="train" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff4e6"/><stop offset="1" stop-color="#f3cfa4"/></linearGradient>
<linearGradient id="win" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffd27a"/><stop offset="1" stop-color="#ff9f2e"/></linearGradient>
</defs>"""

def pin(x, y, s):
    """The app icon's pin, with its tip at x, y."""
    return f"""<g transform="translate({x-512*s} {y-853*s}) scale({s})">
<g fill="none" stroke="#ffe2b8" stroke-width="26" stroke-linecap="round"><path d="M196 150 A 190 190 0 0 0 166 262"/><path d="M128 104 A 270 270 0 0 0 84 268" opacity=".55"/><path d="M828 150 A 190 190 0 0 1 858 262"/><path d="M896 104 A 270 270 0 0 1 940 268" opacity=".55"/></g>
<g fill="#fff"><path d="M262 289 A92 92 0 1 1 400 167 Z"/><path d="M762 289 A92 92 0 1 0 624 167 Z"/>
<path d="M512 204 A230 230 0 0 1 706 560 Q 620 688 531 838 Q512 868 493 838 Q 404 688 318 560 A230 230 0 0 1 512 204 Z"/></g>
<path d="M512 304 V434 L600 486" fill="none" stroke="#b84a00" stroke-width="46" stroke-linecap="round" stroke-linejoin="round"/></g>"""

def stars(w, h):
    import random
    r = random.Random(7)
    return "".join(f'<circle cx="{r.uniform(0,w):.0f}" cy="{r.uniform(0,h):.0f}" r="{r.uniform(2.5,6.5):.1f}" fill="#ffe6c4" opacity="{r.uniform(.25,.85):.2f}"/>' for _ in range(70))

def hills(w, y, h):
    def ridge(base, amp, n, seed, fill):
        import random
        r = random.Random(seed); step = w / n
        pts = [(i*step, base - r.uniform(.1, 1)*amp) for i in range(-1, n+2)]
        d = f"M{pts[0][0]:.0f} {pts[0][1]:.0f}"
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            m = (x0+x1)/2; d += f" C{m:.0f} {y0:.0f} {m:.0f} {y1:.0f} {x1:.0f} {y1:.0f}"
        return f'<path d="{d} V{h} H{-step:.0f} Z" fill="{fill}"/>'
    return ridge(y-20, 210, 6, 3, "#a83f08") + ridge(y+10, 120, 8, 11, "#6f240b")

def train(nose, rail, k=1.0, snore=True):
    """A train running in from the left edge, its nose at `nose` and wheels on `rail`."""
    top, bottom = rail-262*k, rail-30*k
    g = f'<path d="M-50 {top} H{nose-190*k} C{nose-70*k} {top} {nose} {bottom-90*k} {nose} {bottom-22*k} Q{nose} {bottom} {nose-26*k} {bottom} H-50 Z" fill="url(#train)"/>'
    g += f'<rect x="-50" y="{bottom-62*k}" width="{nose+10*k}" height="{18*k}" fill="#d65c08"/>'
    g += f'<path d="M{nose-176*k} {top+46*k} C{nose-106*k} {top+52*k} {nose-62*k} {top+92*k} {nose-44*k} {top+124*k} H{nose-176*k} Z" fill="#4a1a10"/>'
    x, i = nose-370*k, 0
    while x > -200*k:
        g += f'<rect x="{x}" y="{top+46*k}" width="{136*k}" height="{92*k}" rx="{20*k}" fill="url(#win)"/>'
        if i == 1:  # the sleeping passenger, head resting against the window
            g += f'<clipPath id="c"><rect x="{x}" y="{top+46*k}" width="{136*k}" height="{92*k}" rx="{20*k}"/></clipPath><g clip-path="url(#c)" fill="#4a1a10"><circle cx="{x+84*k}" cy="{top+92*k}" r="{25*k}"/><path d="M{x+14*k} {top+150*k} Q{x+22*k} {top+108*k} {x+66*k} {top+112*k} Q{x+106*k} {top+118*k} {x+108*k} {top+150*k} Z"/></g>'
            if snore: g += "".join(f'<text x="{x+dx*k}" y="{top-dy*k}" font-size="{fs*k}" font-weight="800" fill="#fff" opacity="{o}" transform="rotate(-8 {x+dx*k} {top-dy*k})">z</text>' for dx, dy, fs, o in [(90,26,80,.95),(146,92,112,.9),(222,176,150,.85)])
        x -= 176*k; i += 1
        if i % 6 == 0: 
            g += f'<rect x="{x+150*k}" y="{top}" width="{10*k}" height="{232*k}" fill="#c98f5c"/>'; x -= 24*k
    wheels = "".join(f'<circle cx="{wx}" cy="{rail-22*k}" r="{24*k}" fill="#2b0d12"/>' for wx in range(int(nose-150*k), -100, -int(230*k)))
    return wheels + g

def ground(w, h, rail):
    ties = "".join(f'<rect x="{x}" y="{rail+14}" width="44" height="20" fill="#8a3a12"/>' for x in range(0, w, 96))
    return f'<rect y="{rail+4}" width="{w}" height="{h}" fill="#2b0d12"/>{ties}<rect y="{rail}" width="{w}" height="14" fill="#ffc98a"/>'

def header():
    w, h, rail = 3840, 1646, 1120
    return w, h, f"""<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{DEFS}
<rect width="{w}" height="{h}" fill="url(#sky)"/>{stars(w,620)}{hills(w,rail-60,h)}<circle cx="2390" cy="800" r="860" fill="url(#glow)"/>
{ground(w,h,rail)}{train(1985,rail)}{pin(2390,rail-6,.74)}</svg>"""

def search():
    w, h, rail = 3840, 2560, 2110
    pw = 760; ph = pw*2622/1206; px, py = 2215, 1280-ph/2
    return w, h, f"""<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">{DEFS}
<rect width="{w}" height="{h}" fill="url(#sky)"/>{stars(w,820)}{hills(w,rail-50,h)}<circle cx="{px+pw/2}" cy="1280" r="1250" fill="url(#glow)"/>
{ground(w,h,rail)}{train(1960,rail,1.1,snore=False)}
<g font-size="300" font-weight="800" fill="#fff" letter-spacing="-8"><text x="850" y="1050">Wake</text><text x="850" y="1365">before</text><text x="850" y="1680">your stop</text></g>
<rect x="{px-26}" y="{py-26}" width="{pw+52}" height="{ph+52}" rx="126" fill="#1a0a0c"/>
<clipPath id="s"><rect x="{px}" y="{py}" width="{pw}" height="{ph}" rx="100"/></clipPath>
<image href="{SHOT.as_uri()}" x="{px}" y="{py}" width="{pw}" height="{ph}" clip-path="url(#s)"/></svg>"""

for name, (w, h, svg) in {"header": header(), "search-results": search()}.items():
    with tempfile.TemporaryDirectory() as t:
        page, png = pathlib.Path(t, "p.html"), pathlib.Path(t, "p.png")
        page.write_text(f"<!doctype html><meta charset=utf-8><style>*{{margin:0}}svg{{display:block;font-family:-apple-system,system-ui}}</style>{svg}")
        subprocess.run([CHROME, "--headless", "--hide-scrollbars", "--allow-file-access-from-files", "--force-device-scale-factor=1",
                        f"--user-data-dir={t}/profile", f"--window-size={w},{h}", f"--screenshot={png}", page.as_uri()], check=True, capture_output=True, timeout=50)
        image = Image.open(png).convert("RGB")
        assert image.size == (w, h), image.size
        image.save(OUT / f"{name}.png", optimize=True)
        print(name, image.size, image.mode)
