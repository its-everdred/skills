#!/usr/bin/env python3
"""Render a standup brief (markdown) to one mobile page with a copy-all button.

Usage: render.py <brief.md> [more.md ...] <out-dir>
Writes <out-dir>/index.html. The copy button copies the concatenated markdown, unchanged.
Handles the markdown a brief uses: headings, nested lists, tables, bold, italics, code, https links, rules.
"""
import html, json, re, sys
from pathlib import Path


def inline(t):
    t = html.escape(t, quote=False)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", t)
    t = re.sub(r"(?<![\w*])\*([^*\n]+)\*(?![\w*])", r"<em>\1</em>", t)
    t = re.sub(r"\[([^\]]+)\]\((https://[^)\s]+)\)", r'<a href="\2">\1</a>', t)
    t = re.sub(r"\[([^\]]+)\]\([^)\s]+\)", r"\1", t)  # relative links: label only
    return t


def to_html(src):
    out, stack, para = [], [], []
    lines = src.split("\n")

    def close(to=-1):
        while stack and stack[-1][0] > to:
            out.append("</li></%s>" % stack.pop()[1])

    def flush():
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>")
            para.clear()

    i, fence = 0, None
    while i < len(lines):
        l = lines[i]
        if l.startswith("```"):
            flush(); close()
            if fence is None:
                fence = []
            else:
                out.append("<pre>" + html.escape("\n".join(fence)) + "</pre>"); fence = None
            i += 1; continue
        if fence is not None:
            fence.append(l); i += 1; continue
        m = re.match(r"^(\s*)([-*]|\d+\.|[a-z]\.)\s+(.*)", l)
        if re.match(r"^#{1,4} ", l):
            flush(); close(); n = len(l.split()[0])
            out.append("<h%d>%s</h%d>" % (n, inline(l[n + 1:]), n))
        elif l.strip() == "---":
            flush(); close(); out.append("<hr>")
        elif l.startswith("|"):
            flush(); close(); rows = []
            while i < len(lines) and lines[i].startswith("|"):
                cells = [c.strip() for c in lines[i].strip().strip("|").split("|")]
                if not all(re.match(r"^:?-+:?$", c) for c in cells):
                    rows.append(cells)
                i += 1
            out.append('<div class="tw"><table>' + "".join(
                "<tr>" + "".join(("<th>%s</th>" if k == 0 else "<td>%s</td>") % inline(c) for c in r) + "</tr>"
                for k, r in enumerate(rows)) + "</table></div>")
            continue
        elif l.startswith(">"):
            flush(); close(); out.append("<blockquote>" + inline(l.lstrip("> ")) + "</blockquote>")
        elif m:
            flush(); ind = len(m.group(1))
            tag = "ol" if re.match(r"\d+\.|[a-z]\.", m.group(2)) else "ul"
            if stack and ind < stack[-1][0]:
                close(ind)
            if not stack or ind > stack[-1][0]:
                out.append("<%s>" % tag); stack.append((ind, tag)); out.append("<li>" + inline(m.group(3)))
            else:
                out.append("</li><li>" + inline(m.group(3)))
        elif l.strip() == "":
            flush(); j = i + 1
            while j < len(lines) and lines[j].strip() == "":
                j += 1
            if stack and (j >= len(lines) or not re.match(r"^\s+\S|^\s*([-*]|\d+\.)\s", lines[j])):
                close()
        elif stack and l.startswith(" "):
            out.append(" " + inline(l.strip()))
        else:
            close(); para.append(l.strip())
        i += 1
    flush(); close()
    return "\n".join(out)


CSS = """:root{color-scheme:light dark;--fg:#1d1d1f;--bg:#fbfbfd;--line:#d2d2d7;--acc:#0a66d8;--code:#f0f0f3}
@media(prefers-color-scheme:dark){:root{--fg:#f2f2f4;--bg:#141416;--line:#333338;--acc:#5aa2ff;--code:#222226}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.55 -apple-system,system-ui,sans-serif}
main{max-width:760px;margin:0 auto;padding:16px 18px 96px}h1{font-size:1.5rem;line-height:1.25}
h2{font-size:1.25rem;margin-top:2rem;border-top:1px solid var(--line);padding-top:1.2rem}h3{font-size:1.08rem;margin-top:1.5rem}
ul,ol{padding-left:1.3rem}li{margin:.25rem 0}code{background:var(--code);padding:1px 4px;border-radius:4px;font-size:.86em;word-break:break-word}
pre{background:var(--code);padding:10px;border-radius:8px;white-space:pre-wrap;font-size:.85em}
blockquote{border-left:3px solid var(--line);margin:0;padding-left:12px}a{color:var(--acc)}hr{border:0;border-top:2px solid var(--line);margin:2rem 0}
.tw{overflow-x:auto}table{border-collapse:collapse;font-size:.9rem;min-width:480px}th,td{border:1px solid var(--line);padding:6px 8px;text-align:left;vertical-align:top}
#copy{position:fixed;right:16px;bottom:16px;width:56px;height:56px;border-radius:28px;border:0;background:var(--acc);color:#fff;box-shadow:0 4px 14px rgba(0,0,0,.25);display:grid;place-items:center}
#copy svg{width:24px;height:24px}"""

ICON = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/></svg>'
OK = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12l5 5L20 7"/></svg>'


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    *srcs, out = sys.argv[1:]
    strip = lambda t: re.sub(r"\A---\n.*?\n---\n", "", t, flags=re.S)  # drop YAML frontmatter
    src = "\n\n---\n\n".join(strip(Path(s).read_text()) for s in srcs)
    title = next((l[2:].strip() for l in src.split("\n") if l.startswith("# ")), "Standup")
    raw = json.dumps(src).replace("<", "\\u003c")
    page = f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)}</title><style>{CSS}</style></head><body><main>
{to_html(src)}
</main>
<button id="copy" aria-label="Copy the whole document">{ICON}</button>
<script>
const RAW={raw},b=document.getElementById("copy"),I=b.innerHTML,OK='{OK}';
b.addEventListener("click",async()=>{{try{{await navigator.clipboard.writeText(RAW)}}catch(e){{const t=document.createElement("textarea");t.value=RAW;document.body.appendChild(t);t.select();document.execCommand("copy");t.remove()}}
b.innerHTML=OK;b.setAttribute("aria-label","Copied");setTimeout(()=>{{b.innerHTML=I;b.setAttribute("aria-label","Copy the whole document")}},1800)}});
</script></body></html>"""
    Path(out).mkdir(parents=True, exist_ok=True)
    (Path(out) / "index.html").write_text(page)
    print(Path(out) / "index.html")


if __name__ == "__main__":
    main()
