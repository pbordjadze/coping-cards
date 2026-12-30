"""Draws the app's icon: a card taped to purple paper, with a row of gems. python3 tools/icon.py [out.png]
Needs Chromium ($CHROME, or /opt/pw-browsers/chromium). The tape's pattern is our own, in the spirit of the first cards' tapes."""
import math, os, pathlib, subprocess, sys, tempfile
out = sys.argv[1] if len(sys.argv) > 1 else 'App/Assets.xcassets/AppIcon.appiconset/icon.png'
def lattice(w, h, s):
    o = ''
    for r in range(int(h / s) + 2):
        for c in range(int(w / s) + 2):
            for dx, dy in ((.27, 0), (-.27, 0), (0, .27), (0, -.27)):
                o += f'<circle cx="{(c + dx) * s:.1f}" cy="{(r + dy) * s:.1f}" r="{s * .23:.1f}"/>'
    return f'<g fill="none" stroke="#eebd5c" stroke-width="{s * .075:.1f}">{o}</g>'
def waves(w, h, r):
    o = ''
    for row in range(int(h / r) + 3):
        for i in range(-1, int(w / (2 * r)) + 2):
            x, y = (2 * i + row % 2) * r, row * r * 1.05 - r
            o += f'<path d="M{x - r:.1f} {y:.1f}a{r} {r} 0 0 0 {2 * r} 0" /><path d="M{x - r * .6:.1f} {y:.1f}a{r * .6:.1f} {r * .6:.1f} 0 0 0 {r * 1.2:.1f} 0" opacity=".6"/>'
    return f'<g fill="none" stroke="#fff" stroke-width="{r * .14:.1f}">{o}</g>'
def tape(x, y, w, h, angle, colour, art, seed):
    n = 8; bite = lambda i: (seed * 37 + i * 53) % 17
    pts = [(bite(0), 0)] + [(w - bite(i + 9), h * i / n) for i in range(n + 1)] + [(bite(i), h * i / n) for i in range(n, -1, -1)]
    p = ' '.join(f'{a:.1f},{b:.1f}' for a, b in pts)
    return f'<g transform="translate({x} {y}) rotate({angle})" filter="url(#s)"><clipPath id="t{seed}"><polygon points="{p}"/></clipPath><g clip-path="url(#t{seed})"><rect width="{w}" height="{h}" fill="{colour}"/>{art}</g></g>'
def gem(x, y, r):
    o = f'<circle cx="{x}" cy="{y}" r="{r}" fill="#08288c"/>'
    for i in range(8):
        a, b = i * math.pi / 4 + .2, (i + 1) * math.pi / 4 + .2; l = .5 + .5 * math.cos(a + 2.2)
        q = [(x + math.cos(t) * r * k, y + math.sin(t) * r * k) for t, k in ((a, .58), (a + .05, .95), (b - .05, .95), (b, .58))]
        o += f'<polygon points="{" ".join(f"{u:.1f},{v:.1f}" for u, v in q)}" fill="rgb({int(13 + 77 * l)},{int(64 + 102 * l)},{int(191 + 64 * l)})"/>'
    q = ' '.join(f'{x + math.cos(i * math.pi / 4 + .2) * r * .56:.1f},{y + math.sin(i * math.pi / 4 + .2) * r * .56:.1f}' for i in range(8))
    return o + f'<polygon points="{q}" fill="url(#g)"/><ellipse cx="{x - r * .27}" cy="{y - r * .36}" rx="{r * .18}" ry="{r * .11}" fill="#fff" opacity=".95"/>'
gems = ''.join(gem(118 + i * 103, 330, 42) for i in range(5))
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">
<defs><filter id="s" x="-10%" y="-20%" width="120%" height="150%"><feDropShadow dx="0" dy="5" stdDeviation="6" flood-opacity=".28"/></filter>
<filter id="c" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="22" stdDeviation="24" flood-opacity=".38"/></filter>
<radialGradient id="p" cx=".35" cy=".25" r="1"><stop offset="0" stop-color="#8d3a94"/><stop offset="1" stop-color="#4d1a5c"/></radialGradient>
<linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#6ba6ff"/><stop offset="1" stop-color="#1246cf"/></linearGradient></defs>
<rect width="1024" height="1024" fill="url(#p)"/>
<g transform="translate(512 530) rotate(-7) translate(-330 -225)">
<rect width="660" height="450" rx="10" fill="#fffdf8" filter="url(#c)"/>
{tape(-46, 372, 752, 92, -4, '#a3154a', lattice(760, 100, 46), 3)}
{gems}
{tape(200, -52, 270, 96, 3, '#12388f', waves(280, 100, 28), 5)}
<path d="M70 118c80-26 120 22 190-4s120-14 180 2" fill="none" stroke="#2b2833" stroke-width="15" stroke-linecap="round" opacity="0"/>
<g fill="none" stroke="#2b2833" stroke-width="15" stroke-linecap="round" stroke-linejoin="round"><path d="M330 236c-34-34-86-52-86-94 0-44 62-54 86-12 24-42 86-32 86 12 0 42-52 60-86 94z"/></g>
</g></svg>'''
with tempfile.TemporaryDirectory() as d:
    page = pathlib.Path(d) / 'icon.html'
    page.write_text(f'<body style="margin:0">{svg}')
    subprocess.run([os.environ.get('CHROME', '/opt/pw-browsers/chromium'), '--headless', '--no-sandbox', '--hide-scrollbars', '--window-size=1024,1024', f'--screenshot={pathlib.Path(out).resolve()}', page.as_uri()], check=True, capture_output=True)
