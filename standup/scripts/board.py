#!/usr/bin/env python3
"""Render the standup's visual board: a page to glance at while talking to the voice model.

Usage: board.py <board.json> <out-dir>      (images referenced in board.json are copied from its folder)
Writes <out-dir>/index.html plus media/. Everything is drawn from board.json; see references/board.md.
"""
import html, json, shutil, sys
from pathlib import Path

E = lambda s: html.escape(str(s), quote=True)
TONE = {"good": "var(--good)", "warn": "var(--warn)", "bad": "var(--bad)", "info": "var(--acc)", "mute": "var(--mute)"}


def bar(v, total, tone="info", label=""):
    pct = 0 if not total else max(0, min(100, 100 * v / total))
    return (f'<div class="bar" role="img" aria-label="{E(label or f"{v} of {total}")}">'
            f'<i style="width:{pct:.1f}%;background:{TONE.get(tone, tone)}"></i></div>')


def tile(t):
    out = f'<div class="tile"><b>{E(t["value"])}</b><span>{E(t["label"])}</span>'
    if "of" in t:
        out += bar(t.get("n", 0), t["of"], t.get("tone", "info"))
    return out + (f'<small>{E(t["note"])}</small>' if t.get("note") else "") + "</div>"


def chart(c):  # horizontal bars: {"type":"bars","rows":[{"label","value","tone","note"}],"unit","max"}
    mx = c.get("max") or max((r["value"] for r in c["rows"]), default=1) or 1
    rows = "".join(
        f'<div class="crow"><span class="cl">{E(r["label"])}</span>{bar(r["value"], mx, r.get("tone", "info"))}'
        f'<span class="cv">{E(r.get("text", str(r["value"]) + c.get("unit", "")))}</span></div>'
        + (f'<div class="cnote">{E(r["note"])}</div>' if r.get("note") else "") for r in c["rows"])
    return f'<figure class="chart">{rows}' + (f'<figcaption>{E(c["caption"])}</figcaption>' if c.get("caption") else "") + "</figure>"


def flow(c):  # {"type":"flow","steps":[{"label","sub","tone"}],"caption"}
    steps = '<span class="arr" aria-hidden="true">→</span>'.join(
        f'<span class="step" style="border-color:{TONE.get(s.get("tone", "info"))}">{E(s["label"])}'
        + (f'<small>{E(s["sub"])}</small>' if s.get("sub") else "") + "</span>" for s in c["steps"])
    return f'<figure class="flow"><div class="steps">{steps}</div>' + (f'<figcaption>{E(c["caption"])}</figcaption>' if c.get("caption") else "") + "</figure>"


def gallery(c):  # {"type":"images","items":[{"src","caption"}],"size":"s|m|l"}
    items = "".join(f'<figure><img src="{E(i["src"])}" alt="{E(i.get("caption", ""))}" loading="lazy">'
                    + (f'<figcaption>{E(i["caption"])}</figcaption>' if i.get("caption") else "") + "</figure>"
                    for i in c["items"])
    return f'<div class="gal {E(c.get("size", "m"))}">{items}</div>'


def visual(v):
    return {"bars": chart, "flow": flow, "images": gallery}[v["type"]](v)


def card(q):
    tone = TONE.get(q.get("tone", "info"))
    vis = "".join(visual(v) for v in q.get("visuals", []))
    pts = "".join(f"<li>{E(p)}</li>" for p in q.get("points", []))
    rec = f'<p class="rec"><span>Recommended</span>{E(q["rec"])}</p>' if q.get("rec") else ""
    return (f'<article class="card" id="{E(q.get("id", ""))}" style="--tone:{tone}">'
            f'<header>{f"<em>{E(q["n"])}</em>" if q.get("n") else ""}<h3>{E(q["title"])}</h3></header>'
            f'{rec}{f"<ul>{pts}</ul>" if pts else ""}{vis}</article>')


CSS = """:root{color-scheme:light dark;--fg:#16161a;--bg:#f6f6f8;--card:#fff;--line:#e1e1e6;--mute:#8a8a93;--acc:#2f6fed;--good:#1f9d55;--warn:#d98a00;--bad:#d64545}
@media(prefers-color-scheme:dark){:root{--fg:#f1f1f4;--bg:#101013;--card:#1b1b20;--line:#2c2c33;--mute:#7c7c86}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:15px/1.45 -apple-system,system-ui,sans-serif}
main{max-width:980px;margin:0 auto;padding:16px 14px 60px}h1{font-size:1.45rem;margin:.2rem 0}h2{font-size:1.05rem;text-transform:uppercase;letter-spacing:.06em;color:var(--mute);margin:1.8rem 0 .6rem}
.chip{display:inline-block;padding:3px 10px;border-radius:99px;font-weight:700;font-size:.8rem;color:#fff;background:var(--tone)}
.lede{font-size:1.05rem;margin:.6rem 0}.lede li{margin:.25rem 0}
.tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:10px}
.tile{background:var(--card);border:1px solid var(--line);border-radius:14px;padding:12px}.tile b{display:block;font-size:1.6rem;line-height:1.1}.tile span{color:var(--mute);font-size:.85rem}.tile small{display:block;color:var(--mute);font-size:.75rem;margin-top:4px}
.bar{height:10px;border-radius:6px;background:var(--line);overflow:hidden;margin-top:8px;flex:1}.bar i{display:block;height:100%;border-radius:6px}
.cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:12px}
.card{background:var(--card);border:1px solid var(--line);border-left:5px solid var(--tone);border-radius:14px;padding:12px 14px}
.card header{display:flex;gap:10px;align-items:baseline}.card em{font-style:normal;font-weight:800;font-size:1.4rem;color:var(--tone)}.card h3{margin:0;font-size:1rem}
.card ul{margin:.5rem 0 0;padding-left:1.1rem}.card li{margin:.15rem 0}
.rec{margin:.5rem 0 0;font-weight:600}.rec span{display:inline-block;font-size:.7rem;text-transform:uppercase;letter-spacing:.05em;background:var(--tone);color:#fff;border-radius:6px;padding:1px 6px;margin-right:6px}
figure{margin:.7rem 0 0}figcaption{color:var(--mute);font-size:.78rem;margin-top:4px}
.crow{display:flex;align-items:center;gap:8px;margin:4px 0}.cl{flex:0 0 38%;font-size:.85rem}.cv{flex:0 0 auto;font-weight:700;font-size:.85rem;min-width:3.2em;text-align:right}.crow .bar{margin:0}.cnote{color:var(--mute);font-size:.75rem;margin:-2px 0 4px 38%}
.steps{display:flex;flex-wrap:wrap;align-items:center;gap:6px}.step{border:2px solid;border-radius:10px;padding:5px 9px;font-weight:600;font-size:.85rem;background:var(--bg)}.step small{display:block;font-weight:400;color:var(--mute);font-size:.72rem}.arr{color:var(--mute);font-weight:700}
.gal{display:grid;gap:8px}.gal.s{grid-template-columns:repeat(auto-fill,minmax(92px,1fr))}.gal.m{grid-template-columns:repeat(auto-fill,minmax(160px,1fr))}.gal.l{grid-template-columns:1fr}
.gal figure{margin:0}.gal img{width:100%;border-radius:10px;border:1px solid var(--line);display:block;cursor:zoom-in}
#lb{position:fixed;inset:0;background:rgba(0,0,0,.88);display:none;place-items:center;z-index:9}#lb img{max-width:96vw;max-height:92vh;border-radius:8px}#lb.on{display:grid}"""


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    b = json.loads(src.read_text())
    (out / "media").mkdir(parents=True, exist_ok=True)
    for f in (src.parent / "media").glob("*"):
        shutil.copy2(f, out / "media" / f.name)
    v = b.get("verdict", {})
    parts = [f'<p><span class="chip" style="--tone:{TONE.get(v.get("tone", "info"))}">{E(v.get("label", ""))}</span> '
             f'<small style="color:var(--mute)">{E(b.get("asof", ""))}</small></p><h1>{E(b["title"])}</h1>']
    if b.get("lede"):
        parts.append('<ul class="lede">' + "".join(f"<li>{E(x)}</li>" for x in b["lede"]) + "</ul>")
    if b.get("tiles"):
        parts.append('<div class="tiles">' + "".join(tile(t) for t in b["tiles"]) + "</div>")
    for sec in b.get("sections", []):
        parts.append(f'<h2>{E(sec["title"])}</h2><div class="cards">' + "".join(card(q) for q in sec["cards"]) + "</div>")
    page = f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{E(b["title"])}</title><style>{CSS}</style></head><body><main>{''.join(parts)}</main>
<div id="lb" role="dialog" aria-label="Image"><img alt=""></div>
<script>const lb=document.getElementById("lb"),li=lb.querySelector("img");
document.querySelectorAll(".gal img").forEach(i=>i.addEventListener("click",()=>{{li.src=i.src;li.alt=i.alt;lb.classList.add("on")}}));
lb.addEventListener("click",()=>lb.classList.remove("on"));</script></body></html>"""
    (out / "index.html").write_text(page)
    print(out / "index.html")


if __name__ == "__main__":
    main()
