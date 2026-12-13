"""Ricalcola i badge di ogni categoria del README del profilo.

Per ogni categoria legge le righe dei progetti nella tabella a destra:
- linguaggi: dall'attributo data-lang="..." della riga (anche piu' di uno, separati da virgola);
  se manca, prova a chiederlo a GitHub (solo repository pubblici);
- attivi: conta le righe con lo stato 🟢.
Poi riscrive i badge tra <!--badges--> e <!--/badges--> e crea i file SVG che mancano.
"""
import html
import json
import math
import os
import re
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
README = os.path.join(ROOT, "README.md")
BADGES = os.path.join(ROOT, "badges")

BLUE = ("#388bfd", "#4493f8")
GREEN = ("#2ea043", "#3fb950")

CATEGORY = re.compile(r"<!--badges-->(.*?)<!--/badges-->(.*?)</table>", re.S)
ROW = re.compile(r"(<tr[^>]*>.*?</tr>)", re.S)
LANG = re.compile(r'<tr[^>]*\bdata-lang="([^"]*)"')
REPO = re.compile(r'href="https://github\.com/([^/"]+/[^/"#?]+)"')
SHOWN = re.compile(r'<img src="badges/([^"]+)\.svg" alt="([^"]+)">')


def slug(text):
    s = text.lower().replace("#", "sharp").replace("+", "plus")
    if s == "csharp":
        return s
    return re.sub(r"[^a-z0-9]+", "-", s).strip("-")


def badge_svg(text, colors):
    bg, fg = colors
    w = math.ceil(len(text) * 6.6 + 18)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="20" viewBox="0 0 {w} 20">'
        f'<rect width="{w}" height="20" rx="10" fill="{bg}" fill-opacity="0.2"/>'
        f'<text x="{w / 2:g}" y="14" text-anchor="middle" '
        f'font-family="-apple-system,Segoe UI,Helvetica,Arial,sans-serif" '
        f'font-size="12" font-weight="500" fill="{fg}">{html.escape(text)}</text></svg>'
    )


def ensure_badge(name, text, colors):
    path = os.path.join(BADGES, name + ".svg")
    svg = badge_svg(text, colors)
    old = open(path, encoding="utf-8").read() if os.path.exists(path) else None
    if old != svg:
        os.makedirs(BADGES, exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(svg)
    return f'<img src="badges/{name}.svg" alt="{html.escape(text)}">'


def language_from_github(repo):
    token = os.environ.get("GITHUB_TOKEN")
    req = urllib.request.Request(f"https://api.github.com/repos/{repo}")
    req.add_header("Accept", "application/vnd.github+json")
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            return json.load(r).get("language")
    except Exception:
        return None


def rebuild(match):
    shown, rows = match.group(1), match.group(2)
    langs, active = [], 0
    for row in ROW.findall(rows):
        found = LANG.search(row)
        names = [x.strip() for x in found.group(1).split(",")] if found else []
        if not found:
            repo = REPO.search(row)
            lang = language_from_github(repo.group(1)) if repo else None
            names = [lang] if lang else []
        for n in names:
            if n and n not in langs:
                langs.append(n)
        cells = re.findall(r"<td[^>]*>(.*?)</td>", row, re.S)
        if cells and "🟢" in cells[-1]:
            active += 1
    # tiene l'ordine dei linguaggi gia' mostrati, aggiunge in fondo quelli nuovi
    before = [alt for _, alt in SHOWN.findall(shown) if not re.match(r"\d+ attiv", alt)]
    ordered = [l for l in before if l in langs] + [l for l in langs if l not in before]
    parts = [ensure_badge(slug(l), l, BLUE) for l in ordered]
    if active:
        text = f"{active} attiv{'i' if active > 1 else 'o'}"
        parts.append(ensure_badge(f"attivi-{active}", text, GREEN))
    return "<!--badges-->" + " ".join(parts) + "<!--/badges-->" + rows + "</table>"


def main():
    text = open(README, encoding="utf-8").read()
    new = CATEGORY.sub(rebuild, text)
    if new != text:
        with open(README, "w", encoding="utf-8", newline="") as f:
            f.write(new)
        print("README aggiornato")
    else:
        print("Nessuna modifica")


if __name__ == "__main__":
    main()
