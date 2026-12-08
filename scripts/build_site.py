#!/usr/bin/env python3
"""Builds the website's guide pages from the guides in docs/guide/.

    python3 scripts/build_site.py [site]

The guides in docs/ are the one text; this turns the ones in PAGES into
site/<name>.html and copies their pictures to site/<name>/. Both are made,
not kept: the Website workflow runs this before it publishes site/. The
pages' styles are site/guide.css.

A guide keeps a regular shape, which is all this reads: a title and an
introduction, then `## ` sections. Its steps are numbered headings, either
`## N. Title` or `### N. Title` under a section called "Steps". A step with
one picture shows it beside its text; with several, each picture goes
beside the text before it. Of Markdown it knows paragraphs, lists, tables,
quotes, code, pictures, links, bold.
"""

import html
import posixpath
import re
import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
GUIDES = REPO / "docs" / "guide"
# The guides that are pages, and the word for each in the pages' menu.
PAGES = {"parts": "Parts", "assembly": "Assembly", "install": "Install", "first-steps": "First steps"}
ON_GITHUB = "https://github.com/robert-northmind/helma/blob/main/"


def slug(title: str) -> str:
    """The anchor GitHub gives a heading, so links work in both places."""
    return re.sub(r"[^a-z0-9 -]", "", title.lower()).replace(" ", "-")


def link(target: str, name: str) -> str:
    """Where a guide's link leads from its page: to another page here, or
    to the file on GitHub."""
    if target.startswith(("http", "#")):
        return target
    path, _, anchor = target.partition("#")
    anchor = "#" + anchor if anchor else ""
    guide = path.removesuffix(".md")
    if guide == name:
        return anchor
    if guide in PAGES:
        return guide + ".html" + anchor
    return ON_GITHUB + posixpath.normpath("docs/guide/" + path) + anchor


def inline(text: str, name: str) -> str:
    out = html.escape(text, quote=False)
    out = re.sub(r"`([^`]+)`", r"<code>\1</code>", out)
    out = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", out)
    out = re.sub(r"\*([^*]+)\*", r"<em>\1</em>", out)
    out = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", lambda m: f'<a href="{html.escape(link(m[2], name))}">{m[1]}</a>', out)
    # The parts' letters, as the drawings show them.
    return re.sub(r"\[([A-D])\]", r'<span class="part">\1</span>', out)


def picture(line: str, name: str) -> str | None:
    m = re.fullmatch(r"!\[([^\]]*)\]\(([^)]+)\)", line.strip())
    if not m:
        return None
    src = f"{name}/{Path(m[2]).name}"
    # The picture alone, to zoom into on a phone.
    return f'<a href="{src}" title="Open the picture alone"><img src="{src}" alt="{html.escape(m[1])}" loading="lazy"></a>'


def cells(row: str) -> list[str]:
    return [c.strip() for c in row.strip().strip("|").split("|")]


def blocks(lines: list[str], name: str) -> list[tuple[str, str]]:
    """The lines as HTML, in order: ("picture" or "text", html)."""
    out: list[tuple[str, str]] = []
    text = lambda h: out.append(("text", h))  # noqa: E731
    i = 0
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
        elif picture(line, name):
            out.append(("picture", picture(line, name)))
            i += 1
        elif line.startswith("```"):
            j = i + 1
            while not lines[j].startswith("```"):
                j += 1
            text("<pre><code>" + html.escape("\n".join(lines[i + 1 : j]), quote=False) + "</code></pre>")
            i = j + 1
        elif line.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].startswith("|"):
                rows.append(cells(lines[i]))
                i += 1
            th = "".join(f"<th>{inline(c, name)}</th>" for c in rows[0])
            trs = "".join("<tr>" + "".join(f"<td>{inline(c, name)}</td>" for c in r) + "</tr>" for r in rows[2:])
            text(f'<div class="table"><table><thead><tr>{th}</tr></thead><tbody>{trs}</tbody></table></div>')
        elif re.match(r"(- |\d+\. )", line):
            tag = "ul" if line.startswith("- ") else "ol"
            items = []
            while i < len(lines) and re.match(r"(- |\d+\. )", lines[i]):
                items.append(re.sub(r"^(- |\d+\. )", "", lines[i]))
                i += 1
            text(f"<{tag}>" + "".join(f"<li>{inline(x, name)}</li>" for x in items) + f"</{tag}>")
        elif line.startswith("> "):
            text(f'<p class="aside">{inline(line[2:], name)}</p>')
            i += 1
        else:
            text(f"<p>{inline(line, name)}</p>")
            i += 1
    return out


def sections(lines: list[str], mark: str) -> list[tuple[str, list[str]]]:
    """[lines] cut at headings that start with [mark]: (title, lines)."""
    found: list[tuple[str, list[str]]] = [("", [])]
    for line in lines:
        if line.startswith(mark):
            found.append((line[len(mark) :].strip(), []))
        else:
            found[-1][1].append(line)
    return found


def numbered(heading: str) -> tuple[str, str] | None:
    m = re.fullmatch(r"(\d+)\. (.+)", heading)
    return (m[1], m[2]) if m else None


def step(number: str, what: str, of: int, body: list[tuple[str, str]], name: str) -> str:
    top = f'<p class="step-no">Step {number} of {of}</p><h2>{inline(what, name)}</h2>'
    pictures = [h for kind, h in body if kind == "picture"]
    if len(pictures) == 1:
        text = "".join(h for kind, h in body if kind == "text")
        inner = f'<figure>{pictures[0]}</figure><div class="step-text">{top}{text}</div>'
        return f'<section class="step" id="step-{number}" data-step="{number}">{inner}</section>'
    # Several pictures (or none): each beside the text that leads to it.
    rows, text = [], [top]
    for kind, h in body:
        if kind == "text":
            text.append(h)
        else:
            rows.append(f'<div class="shot"><div class="step-text">{"".join(text)}</div><figure>{h}</figure></div>')
            text = []
    if text:
        rows.append(f'<div class="step-text">{"".join(text)}</div>')
    return f'<section class="step flow" id="step-{number}" data-step="{number}">{"".join(rows)}</section>'


def page(name: str) -> str:
    lines = (GUIDES / f"{name}.md").read_text().splitlines()
    assert lines[0].startswith("# "), "a guide starts with its title"
    title = lines[0][2:]
    top = sections(lines[1:], "## ")
    intro = [h for _, h in blocks(top[0][1], name)]

    # The steps, wherever the guide keeps them.
    steps = []
    for heading, body in top[1:]:
        found = sections(body, "### ")[1:] if heading == "Steps" else [(heading, body)]
        steps += [(numbered(h), b) for h, b in found if numbered(h)]

    main, rail = [], []
    for heading, body in top[1:]:
        if heading == "Steps" or numbered(heading):
            if rail:
                continue  # steps follow each other: all go where the first is
            for (number, what), lines_ in steps:
                rail.append(f'<a href="#step-{number}" data-step="{number}" aria-label="Step {number}: {html.escape(what)}">{number}</a>')
                main.append(step(number, what, len(steps), blocks(lines_, name), name))
            continue
        body = blocks(body, name)
        pictures = "".join(h for kind, h in body if kind == "picture")
        text = [h for kind, h in body if kind == "text"]
        kind = "check" if heading == "Check" else "note"
        if kind == "check":
            text = [re.sub(r"<li>(.*?)</li>", r'<li><label><input type="checkbox"> <span>\1</span></label></li>', t) for t in text]
        figure = f"<figure>{pictures}</figure>" if pictures else ""
        main.append(f'<section class="{kind}" id="{slug(heading)}"><h2>{inline(heading, name)}</h2>{figure}{"".join(text)}</section>')

    # "Next: install Helma." closes a guide; here it is a button.
    buttons = '<a class="btn" href="./#build">Back to Helma</a>'
    last = re.search(r"<p>Next: (<a .*?</a>)\.</p></section>$", main[-1])
    if last:
        main[-1] = main[-1].replace(last[0], "</section>")
        buttons = last[1].replace("<a ", '<a class="btn primary" ') + buttons
    main.append(f'<p class="actions next">{buttons}</p>')

    menu = "".join(
        f'<a href="{other}.html"{" aria-current=\"page\"" if other == name else ""}>{word}</a>' for other, word in PAGES.items()
    )
    return TEMPLATE.format(
        title=html.escape(title),
        tab=title if "Helma" in title else f"{title} · Helma",
        about=html.escape(re.sub(r"<[^>]+>", "", intro[0] if intro else title + ": a guide to Helma."), quote=True),
        lede=intro[0] if intro else "",
        intro="".join(intro[1:]),
        rail=f'<nav class="rail" aria-label="Steps"><span class="rail-label">Step</span>{"".join(rail)}</nav>' if rail else "",
        menu=menu,
        guide=f"{ON_GITHUB}docs/guide/{name}.md",
        credit=" The drawings are Helma's own." if name == "assembly" else "",
        main="\n".join(main),
    )


TEMPLATE = """<!doctype html>
<html lang="en" data-look="cassette">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{tab}</title>
<meta name="description" content="{about}">
<link rel="icon" href="favicon.svg" type="image/svg+xml">
<link rel="stylesheet" href="styles.css">
<link rel="stylesheet" href="guide.css">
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
    {menu}
    <a href="https://github.com/robert-northmind/helma">GitHub</a>
  </nav>
</header>
<div class="stripes" aria-hidden="true"><i></i><i></i><i></i><i></i></div>

{rail}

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
  <p>This page is made from <a href="{guide}">the guide in the repository</a>.{credit}</p>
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
    for name in PAGES:
        (site / f"{name}.html").write_text(page(name))
        pictures = site / name
        pictures.mkdir(exist_ok=True)  # empty for a guide without pictures
        source = REPO / "docs" / "images" / name
        for file in source.iterdir() if source.is_dir() else []:
            shutil.copy(file, pictures / file.name)
        print(f"{site / name}.html, {len(list(pictures.iterdir()))} pictures")
