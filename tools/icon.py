"""Draws the app's icon: a moonlit night over leaf-green hills, with a taped index card standing in it. python3 tools/icon.py [out.png]
Its colours are App/Theme.swift's. Needs Chromium ($CHROME, or /opt/pw-browsers/chromium). The tape's pattern is our own, in the spirit of the first cards' tapes."""
import math, os, pathlib, subprocess, sys, tempfile
out = sys.argv[1] if len(sys.argv) > 1 else 'App/Assets.xcassets/AppIcon.appiconset/icon.png'
def lattice(w, h, s):
    o = ''
    for r in range(int(h / s) + 2):
        for c in range(int(w / s) + 2):
            for dx, dy in ((.27, 0), (-.27, 0), (0, .27), (0, -.27)):
                o += f'<circle cx="{(c + dx) * s:.1f}" cy="{(r + dy) * s:.1f}" r="{s * .23:.1f}"/>'
    return f'<g fill="none" stroke="#f4ce8e" stroke-width="{s * .075:.1f}">{o}</g>'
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
def star(x, y, r, o=1):
    k = r * .133
    return f'<path d="M{x} {y - r}Q{x + k} {y - k} {x + r} {y}Q{x + k} {y + k} {x} {y + r}Q{x - k} {y + k} {x - r} {y}Q{x - k} {y - k} {x} {y - r}z" fill="url(#au)" opacity="{o}"/>'
sky = star(266, 185, 44) + star(143, 369, 20, .7) + star(450, 338, 23, .8) + star(921, 123, 21, .75) + ''.join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#f4ce8e" opacity=".75"/>' for x, y, r in ((82, 225, 6), (368, 123, 7), (573, 225, 6)))
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">
<defs><filter id="s" x="-10%" y="-20%" width="120%" height="150%"><feDropShadow dx="0" dy="5" stdDeviation="6" flood-opacity=".28"/></filter>
<filter id="c" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="18" stdDeviation="24" flood-opacity=".42"/></filter>
<linearGradient id="n" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0d0d10"/><stop offset=".52" stop-color="#37363f"/></linearGradient>
<linearGradient id="r" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#384e13"/><stop offset="1" stop-color="#1d2c08"/></linearGradient>
<linearGradient id="h" x1="0" y1="0" x2="1" y2=".7"><stop offset="0" stop-color="#679922"/><stop offset=".8" stop-color="#2a3d0f"/></linearGradient>
<linearGradient id="au" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f4ce8e"/><stop offset="1" stop-color="#cca567"/></linearGradient>
<radialGradient id="l"><stop offset="0" stop-color="#f4ce8e" stop-opacity=".42"/><stop offset="1" stop-color="#f4ce8e" stop-opacity="0"/></radialGradient>
<linearGradient id="p" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f8f8f8"/><stop offset="1" stop-color="#ebe8e1"/></linearGradient>
<linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#6ba6ff"/><stop offset="1" stop-color="#1246cf"/></linearGradient></defs>
<rect width="1024" height="1024" fill="url(#n)"/>
<circle cx="735" cy="305" r="265" fill="url(#l)"/>{sky}
<path d="M696 186A122 122 0 1 0 830 353A108 108 0 0 1 696 186z" fill="url(#au)"/>
<path d="M0 532C170 440 320 440 480 500S700 545 1024 432V1024H0z" fill="url(#r)"/>
<path d="M0 634C190 490 400 490 610 590S850 660 1024 572V1024H0z" fill="url(#h)"/>
<g transform="translate(512 742) rotate(-6) translate(-345 -215)">
<rect width="690" height="430" rx="14" fill="url(#p)" filter="url(#c)"/>
<path d="M345 352c-52-50-136-78-136-146 0-66 92-82 136-20 44-62 136-46 136 20 0 68-84 96-136 146z" fill="none" stroke="#1b1b1d" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>
{tape(205, -44, 280, 92, 3, '#6d3f23', lattice(290, 100, 46), 5)}
{gem(600, 348, 40)}
</g></svg>'''
with tempfile.TemporaryDirectory() as d:
    page = pathlib.Path(d) / 'icon.html'
    page.write_text(f'<body style="margin:0">{svg}')
    subprocess.run([os.environ.get('CHROME', '/opt/pw-browsers/chromium'), '--headless', '--no-sandbox', '--hide-scrollbars', '--window-size=1024,1024', f'--screenshot={pathlib.Path(out).resolve()}', page.as_uri()], check=True, capture_output=True)
