#!/usr/bin/env python3
"""Builds the website's assembly page from docs/guide/assembly.md.

    python3 scripts/build_site.py [site]

The guide in docs/ is the one text; this turns it into site/assembly.html
and copies its drawings to site/assembly/. Both are made, not kept: the
Website workflow runs this before it publishes site/. The page's styles are
site/assembly.css.

The guide keeps a regular shape, which is all this reads: a title and an
introduction, then `## ` sections; the section called "Steps" holds one
`### N. Title` per step, each with one picture. Of Markdown it knows
paragraphs, lists, tables, quotes, pictures, links, bold and code.
"""

import html
import re
import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
GUIDE = REPO / "docs" / "guide" / "assembly.md"
PICTURES = REPO / "docs" / "images" / "assembly"
ON_GITHUB = "https://github.com/robert-northmind/helma/blob/main/docs/guide/"


def slug(title: str) -> str:
    """The anchor GitHub gives a heading, so links work in both places."""
    return re.sub(r"[^a-z0-9 -]", "", title.lower()).replace(" ", "-")


def link(target: str) -> str:
    if target.startswith(("http", "#")):
        return target
    page, _, anchor = target.partition("#")
    if page == "assembly.md":
        return "#" + anchor
    return ON_GITHUB + page + ("#" + anchor if anchor else "")


def inline(text: str) -> str:
    out = html.escape(text, quote=False)
    out = re.sub(r"`([^`]+)`", r"<code>\1</code>", out)
    out = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", out)
    out = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", lambda m: f'<a href="{html.escape(link(m[2]))}">{m[1]}</a>', out)
    # The parts' letters, as the drawings show them.
    return re.sub(r"\[([A-D])\]", r'<span class="part">\1</span>', out)


def picture(line: str) -> str | None:
    m = re.fullmatch(r"!\[([^\]]*)\]\(([^)]+)\)", line.strip())
    if not m:
        return None
    src = f"assembly/{Path(m[2]).name}"
    # The drawing alone, to zoom into on a phone.
    return f'<a href="{src}" title="Open the drawing alone"><img src="{src}" alt="{html.escape(m[1])}" loading="lazy"></a>'


def cells(row: str) -> list[str]:
    return [c.strip() for c in row.strip().strip("|").split("|")]


def blocks(lines: list[str]) -> tuple[list[str], list[str]]:
    """The lines as HTML: (pictures, everything else)."""
    pictures, out = [], []
    i = 0
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
        elif picture(line):
            pictures.append(picture(line))
            i += 1
        elif line.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].startswith("|"):
                rows.append(cells(lines[i]))
                i += 1
            head, body = rows[0], rows[2:]
            th = "".join(f"<th>{inline(c)}</th>" for c in head)
            trs = "".join("<tr>" + "".join(f"<td>{inline(c)}</td>" for c in r) + "</tr>" for r in body)
            out.append(f'<div class="table"><table><thead><tr>{th}</tr></thead><tbody>{trs}</tbody></table></div>')
        elif re.match(r"(- |\d+\. )", line):
            tag = "ul" if line.startswith("- ") else "ol"
            items = []
            while i < len(lines) and re.match(r"(- |\d+\. )", lines[i]):
                items.append(re.sub(r"^(- |\d+\. )", "", lines[i]))
                i += 1
            out.append(f"<{tag}>" + "".join(f"<li>{inline(x)}</li>" for x in items) + f"</{tag}>")
        elif line.startswith("> "):
            out.append(f'<p class="aside">{inline(line[2:])}</p>')
            i += 1
        else:
            out.append(f"<p>{inline(line)}</p>")
            i += 1
    return pictures, out


def sections(lines: list[str], mark: str) -> list[tuple[str, list[str]]]:
    """[lines] cut at headings that start with [mark]: (title, lines)."""
    found: list[tuple[str, list[str]]] = [("", [])]
    for line in lines:
        if line.startswith(mark):
            found.append((line[len(mark) :].strip(), []))
        else:
            found[-1][1].append(line)
    return found


def page() -> str:
    lines = GUIDE.read_text().splitlines()
    assert lines[0].startswith("# "), "the guide starts with its title"
    title = lines[0][2:]
    top = sections(lines[1:], "## ")
    _, intro = blocks(top[0][1])
    lede, rest = intro[0], intro[1:]

    main, rail = [], []
    for name, body in top[1:]:
        if name == "Steps":
            steps = sections(body, "### ")[1:]
            for heading, step in steps:
                number, _, what = heading.partition(". ")
                pictures, text = blocks(step)
                assert number.isdigit() and len(pictures) == 1, f"step '{heading}' needs a number and one picture"
                rail.append(f'<a href="#step-{number}" data-step="{number}" aria-label="Step {number}: {html.escape(what)}">{number}</a>')
                main.append(
                    f'<section class="step" id="step-{number}" data-step="{number}">'
                    f'<figure>{pictures[0]}</figure>'
                    f'<div class="step-text"><p class="step-no">Step {number} of {len(steps)}</p><h2>{inline(what)}</h2>{"".join(text)}'
                    f"</div></section>"
                )
            continue
        pictures, text = blocks(body)
        if not name:
            continue
        kind = "check" if name == "Check" else "note"
        if kind == "check":
            text = [re.sub(r"<li>(.*?)</li>", r'<li><label><input type="checkbox"> <span>\1</span></label></li>', t) for t in text]
        figure = f"<figure>{''.join(pictures)}</figure>" if pictures else ""
        main.append(f'<section class="{kind}" id="{slug(name)}"><h2>{inline(name)}</h2>{figure}{"".join(text)}</section>')

    # "Next: install Helma" closes the guide; here it is a button.
    last = re.search(r"<p>Next: (<a .*?</a>)\.</p></section>$", main[-1])
    if last:
        main[-1] = main[-1].replace(last[0], "</section>")
        main.append(f'<p class="actions next">{last[1].replace("<a ", "<a class=\"btn primary\" ")}<a class="btn" href="./#build">Back to Helma</a></p>')

    return TEMPLATE.format(title=html.escape(title), lede=lede, intro="".join(rest), rail="".join(rail), main="\n".join(main))


TEMPLATE = """<!doctype html>
<html lang="en" data-look="cassette">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Helma: {title}</title>
<meta name="description" content="Putting a Raspberry Pi Zero 2 W into the Retroflag GPi Case 2W, step by step with drawings.">
<link rel="icon" href="favicon.svg" type="image/svg+xml">
<link rel="stylesheet" href="styles.css">
<link rel="stylesheet" href="assembly.css">
<script>
  try {{ var l = localStorage.getItem('helma-look'); if (l) document.documentElement.dataset.look = l; }} catch (e) {{}}
</script>
</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<div class="backdrop" aria-hidden="true"></div>
<header class="top">
  <a class="wordmark" href="./">Helma</a>
  <nav aria-label="Sections">
    <a href="./#build">Build one</a>
    <a href="https://github.com/robert-northmind/helma/blob/main/docs/guide/parts.md">Parts</a>
    <a href="https://github.com/robert-northmind/helma/blob/main/docs/guide/install.md">Install</a>
    <a href="https://github.com/robert-northmind/helma">GitHub</a>
  </nav>
</header>
<div class="stripes" aria-hidden="true"><i></i><i></i><i></i><i></i></div>

<nav class="rail" aria-label="Steps"><span class="rail-label">Step</span>{rail}</nav>

<main id="main" class="guide">
  <header class="guide-head">
    <h1>{title}</h1>
    <div class="lede">{lede}</div>
    {intro}
  </header>
{main}
</main>

<footer class="foot">
  <p>Helma is a hobby project, not affiliated with or endorsed by Retroflag, Raspberry Pi Ltd or Spotify. Their names and trademarks belong to them.</p>
  <p>This page is made from <a href="https://github.com/robert-northmind/helma/blob/main/docs/guide/assembly.md">the guide in the repository</a>. The drawings are Helma's own.</p>
</footer>
<script>
  // The rail marks the step being read.
  (function () {{
    var links = document.querySelectorAll('.rail a');
    if (!('IntersectionObserver' in window)) return;
    var seen = new IntersectionObserver(function (entries) {{
      entries.forEach(function (e) {{
        if (!e.isIntersecting) return;
        links.forEach(function (a) {{
          if (a.dataset.step === e.target.dataset.step) a.setAttribute('aria-current', 'step'); else a.removeAttribute('aria-current');
        }});
      }});
    }}, {{ rootMargin: '-45% 0px -50% 0px' }});
    document.querySelectorAll('.step').forEach(function (s) {{ seen.observe(s); }});
  }})();
</script>
</body>
</html>
"""

if __name__ == "__main__":
    site = Path(sys.argv[1]) if len(sys.argv) > 1 else REPO / "site"
    (site / "assembly.html").write_text(page())
    drawings = site / "assembly"
    drawings.mkdir(exist_ok=True)
    for svg in PICTURES.glob("*.svg"):
        shutil.copy(svg, drawings / svg.name)
    print(f"{site / 'assembly.html'}, {len(list(drawings.glob('*.svg')))} drawings")
