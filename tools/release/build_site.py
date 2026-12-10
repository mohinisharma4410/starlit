"""Builds the small public website the stores ask for (Phase 10):
privacy policy, terms, community guidelines and the account-deletion page
(Google Play requires a web link for deleting an account and its data).

    python tools/release/build_site.py
    firebase deploy --only hosting

Pages come from assets/legal/*.md, the same text the app shows.
"""
from __future__ import annotations

import html
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LEGAL = ROOT / "assets" / "legal"
OUT = ROOT / "hosting" / "public"
SUPPORT = "support@starlit.app"

STYLE = """
:root { --cream:#FEFAF3; --blush:#F6E2E9; --sage:#B8CFB3; --forest:#4F6E4D; --ink:#2E3A2D; --muted:#6B6F68; --rose:#9C4D6A; }
* { box-sizing: border-box; }
body { margin:0; background:var(--cream); color:var(--ink); font:17px/1.6 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif; }
header { background:var(--blush); padding:20px; }
header a { color:var(--ink); text-decoration:none; font:700 24px Georgia,serif; display:inline-flex; gap:10px; align-items:center; }
header img { width:36px; height:36px; border-radius:9px; }
main { max-width:760px; margin:0 auto; padding:24px 20px 64px; }
h1 { font-family:Georgia,serif; font-size:34px; line-height:1.2; }
h2 { margin-top:32px; font-size:22px; }
a { color:var(--rose); }
nav a { margin-right:16px; }
.card { background:#fff; border:1px solid #E4E7DF; border-radius:16px; padding:16px 20px; margin:16px 0; }
footer { color:var(--muted); font-size:14px; border-top:1px solid #E4E7DF; padding-top:16px; margin-top:40px; }
"""

PAGES = [("privacy", "Privacy policy"), ("terms", "Terms of use"), ("guidelines", "Community guidelines")]


def md_to_html(md: str) -> str:
    """Enough Markdown for our documents: headings, bullets, paragraphs, **bold**."""
    out, para, items = [], [], []

    def inline(t: str) -> str:
        t = html.escape(t)
        t = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", t)
        return re.sub(r"([\w.+-]+@[\w-]+\.[\w.]+)", r'<a href="mailto:\1">\1</a>', t)

    def flush():
        if para:
            out.append(f"<p>{inline(' '.join(para))}</p>")
            para.clear()
        if items:
            out.append("<ul>" + "".join(f"<li>{inline(i)}</li>" for i in items) + "</ul>")
            items.clear()

    for raw in md.splitlines():
        t = raw.strip()
        if not t:
            flush()
        elif m := re.match(r"(#{1,3}) (.*)", t):
            flush()
            n = len(m.group(1))
            out.append(f"<h{n}>{inline(m.group(2))}</h{n}>")
        elif t.startswith(("- ", "* ")):
            if para:
                flush()
            items.append(t[2:])
        else:
            if items:
                flush()
            para.append(t)
    flush()
    return "\n".join(out)


def page(title: str, body: str) -> str:
    nav = " ".join(f'<a href="/{slug}">{name}</a>' for slug, name in PAGES) + ' <a href="/delete-account">Delete your account</a>'
    return f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(title)} · Starlit</title><link rel="icon" href="/icon.png"><style>{STYLE}</style></head>
<body><header><a href="/"><img src="/icon.png" alt="">Starlit</a></header>
<main>{body}<footer><nav>{nav}</nav><p>Questions? <a href="mailto:{SUPPORT}">{SUPPORT}</a></p></footer></main>
</body></html>
"""


DELETE = f"""
<h1>Delete your Starlit account</h1>
<p>You can delete your account and data at any time. It is permanent.</p>
<div class="card"><h2>In the app (fastest)</h2>
<ol><li>Open Starlit and go to <strong>Profile</strong>.</li>
<li>Tap <strong>Privacy &amp; safety</strong>, then <strong>Delete my account</strong>.</li>
<li>Type <strong>DELETE</strong> to confirm.</li></ol></div>
<div class="card"><h2>Without the app</h2>
<p>Email <a href="mailto:{SUPPORT}?subject=Delete%20my%20Starlit%20account">{SUPPORT}</a> from the phone number or Google
account you signed up with (or tell us that number). We confirm within 7 days.</p></div>
<h2>What gets deleted</h2>
<ul><li>Your profile, photos and birth details</li><li>Your star chart and match results</li>
<li>Messages you sent (your matches see "Deleted user")</li><li>Upcoming dates, which are cancelled; deposits are refunded under the terms</li>
<li>Your selfie verification</li></ul>
<h2>What we keep, and for how long</h2>
<ul><li>Safety reports about an account: up to 3 years, to protect others</li>
<li>Payment records: as long as Indian tax law requires</li><li>Backups: overwritten within 35 days</li></ul>
<p>Just want to remove your birth details? Use <strong>Delete my birth details</strong> in the same screen; your account stays.</p>
"""

HOME = """
<h1>Matched by the stars. Dates planned for two.</h1>
<p>Starlit introduces you to people your stars align with, using Vedic compatibility (Ashtakoota) worked out
privately from your birth details, then helps you plan the date: a café you'll both love, flowers or chocolates
waiting at the table, and a whole Day Out once you've met.</p>
<p>Now in beta in Bengaluru.</p>
"""


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "index.html").write_text(page("Starlit", HOME), encoding="utf-8")
    for slug, title in PAGES:
        body = md_to_html((LEGAL / f"{slug}.md").read_text(encoding="utf-8"))
        (OUT / f"{slug}.html").write_text(page(title, body), encoding="utf-8")
    (OUT / "delete-account.html").write_text(page("Delete your account", DELETE), encoding="utf-8")
    shutil.copy(ROOT / "assets" / "brand" / "icon.png", OUT / "icon.png")
    print("wrote", ", ".join(sorted(p.name for p in OUT.iterdir())))


if __name__ == "__main__":
    main()
