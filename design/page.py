# Builds design/kopi-icons.html from build/icons (images embedded). Run: python3 -I design/page.py
import base64, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
def img(name, size, alt, cls=""):
    data = base64.b64encode((root / "build/icons" / f"{name}.png").read_bytes()).decode()
    return f'<img class="{cls}" src="data:image/png;base64,{data}" width="{size}" height="{size}" alt="{alt}">'

apps = [
 ("E", "pour", "Pour line", "The one you liked: a bubble split by one wave.", "Simplest, clearest when tiny.", "Closest to a chat app."),
 ("E1", "twin", "Twin waves", "The bubble with two waves, in espresso.", "More movement, warmer.", "Slightly busier when small."),
 ("E2", "tide", "Tide", "A full circle cut by waves that grow downward.", "Strong sense of sound building.", "No bubble and no coffee hint."),
 ("E3", "ribbons", "Ribbons", "Three loose ribbons of sound.", "Pure waves, bright in the Dock.", "Could belong to any audio app."),
 ("E4", "drop", "Wave drop", "A drop of coffee with waves inside.", "Coffee and sound in one shape.", "Can read as a water app."),
 ("E5", "swellcup", "Swell cup", "A cup whose coffee is moving.", "Says Kopi and waves together.", "No handle, so it reads as a bowl at first."),
]
cards = ""
for key, file, name, what, good, bad in apps:
    small = img(f"app-{file}-64", 64, f"{name} at 64 pixels") + img(f"app-{file}-32", 32, f"{name} at 32 pixels")
    badge = '<span class="pick">My pick</span>' if key == "E4" else ""
    cards += f'''<article>{img(f"app-{file}-384", 192, name, "big")}
<div class="text"><h3><b>{key}</b> {name} {badge}</h3><p>{what}</p>
<p><span>For</span> {good}</p><p><span>Against</span> {bad}</p>
<div class="bar">{img(f"menu-{file}", 22, name + " menu bar glyph", "glyph")}<span>9:41</span></div></div>
<div class="small">{small}</div></article>'''

html = f'''<title>Kopi icons</title>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Fraunces:opsz,wght@9..144,650&family=Inter:wght@400;600&display=swap">
<style>
/* One column: app icon choices, then menu bar glyphs, then style icons. */
:root {{ --bg:#f3eee8; --panel:#fffaf5; --fg:#221813; --dim:#6d5d53; --line:#e2d6ca; --accent:#9a5320; --bar:#e7ded5; --glyph:none }}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{ --bg:#120d0b; --panel:#1d1613; --fg:#f3e9e0; --dim:#ad9c91; --line:#33271f; --accent:#e8a567; --bar:#2b221d; --glyph:invert(1); color-scheme:dark }} }}
:root[data-theme="dark"] {{ --bg:#120d0b; --panel:#1d1613; --fg:#f3e9e0; --dim:#ad9c91; --line:#33271f; --accent:#e8a567; --bar:#2b221d; --glyph:invert(1); color-scheme:dark }}
body {{ background:var(--bg); color:var(--fg); font:15px/1.55 Inter,system-ui,sans-serif }}
main {{ max-width:860px; margin:auto; padding-block:40px 64px; padding-left:max(16px,env(safe-area-inset-left,0px)); padding-right:max(16px,env(safe-area-inset-right,0px)) }}
h1,h2 {{ font-family:Fraunces,Georgia,serif; line-height:1.15; text-wrap:balance; margin:0 }}
h1 {{ font-size:2.6rem }} h2 {{ font-size:1.5rem; margin:48px 0 6px }}
.lead,.note {{ color:var(--dim); margin:8px 0 20px; max-width:62ch }}
article {{ display:grid; grid-template-columns:192px minmax(0,1fr) 72px; gap:20px; align-items:center; background:var(--panel); border:1px solid var(--line); border-radius:20px; padding:16px; margin-bottom:14px }}
h3 {{ margin:0 0 4px; font-size:1.05rem }} h3 b {{ color:var(--accent); margin-right:6px }}
article p {{ margin:3px 0 }} article p span {{ color:var(--dim); display:inline-block; min-width:62px; font-size:.8rem }}
.pick {{ font-size:.7rem; font-weight:600; border:1px solid var(--accent); color:var(--accent); border-radius:99px; padding:2px 8px; margin-left:8px; vertical-align:2px }}
.small {{ display:flex; flex-direction:column; align-items:center; gap:14px }}
.row {{ display:flex; flex-wrap:wrap; gap:18px }} figure {{ margin:0; text-align:center }} figcaption {{ font-size:.8rem; color:var(--dim); margin-top:6px }}
.bar {{ display:inline-flex; margin-top:8px; gap:14px; justify-content:center; align-items:center; background:var(--bar); border-radius:8px; padding:6px 22px; font-size:13px; font-weight:600 }}
.glyph {{ filter:var(--glyph) }}
@media (max-width:620px) {{ article {{ grid-template-columns:1fr; justify-items:center; text-align:center }} .small {{ flex-direction:row }} }}
</style>
<main>
<h1>Kopi icons</h1>
<p class="lead">Wave versions of E. Each is one shape in two tones and doubles as its menu bar glyph. Reply with a code such as E2. Nothing is installed in the app yet.</p>
{cards}
</main>
'''
(root / "design/kopi-icons.html").write_text(html)
print(len(html) // 1024, "KB")
