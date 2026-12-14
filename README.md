# Denis' New Old Website

Personal website of **Denis Gulmammadov** — a static recreation, in plain
HTML/CSS/JS, of the kind of site built with the Avalonia Classic theme:
dark teal desktop, one big raised gray window, a narrow blue title bar,
group boxes, a tabbed "terminal", tree views and a ListView of projects.

No frameworks, no build step, no backend.

## Files

| File         | What it is                                            |
|--------------|-------------------------------------------------------|
| `index.html` | The whole page (semantic HTML)                        |
| `style.css`  | All Windows 9x styling (bevels via borders/inset shadows) |
| `script.js`  | Tab switching + tree expand/collapse (vanilla JS)     |
| `favicon.svg`| 32×32 classic window icon                             |
| `fonts/`     | Self-hosted Pixelated MS Sans Serif woff2 + license   |
| `README.md`  | This file                                             |

## Run locally

Either open `index.html` in a browser, or serve the folder:

```sh
python3 -m http.server 8000
# then visit http://localhost:8000/
```

## Deploy

Codeberg Pages serves the **`pages` branch** of the `pages` repository
(not `main`) at `https://voctl.codeberg.page/`. This repo keeps the site
on both `main` and `pages`; after committing on `main`, publish with:

```sh
git push origin main:pages
```

There is nothing to compile — the files at the branch root are served as-is.

## Editing

- **Last updated date** — in the footer of `index.html`, edit the
  `<time>` element's text and its `datetime` attribute by hand.
- **Add a project** — copy an `<li>` in the *My Projects* ListView, change
  the link, name, description (`title` holds the tooltip text) and the
  little inline SVG pixel icon. Add a matching link in the terminal tabs
  (`whoami` → Current projects, and `netstat -rn` → Projects).
- **whoami / uname -a content** — plain `<li>`s in the tree views; branches
  with a `+`/`-` toggle button expand and collapse.

## Notes

- Design inspiration: Crystal's website source
  (https://codeberg.org/crystaltrd/pages), an Avalonia Classic app.
  Layout and control styling follow that original; all text, icons and
  links here are Denis's own. No personal data, images, PGP keys or
  donation links were carried over.
- Typography is the self-hosted **Pixelated MS Sans Serif** (by &ldquo;lou&rdquo;
  via Fontstruct, CC BY-SA 3.0 — see `fonts/LICENSE-ms-sans-serif.txt`),
  used at its designed 11px size. Embedding it fixes the old Tahoma
  fallback lottery (wide DejaVu Sans on Linux, etc.): every visitor gets
  the same authentic Windows 9x pixel text.
- The *Webrings / Internet* box deliberately claims no webring membership.
  Its 88&times;31 badges are all GIF images in `badges/` (no CSS text badges)
  linking only to real destinations: NetBSD, GNU Emacs, 9front, Haiku,
  OpenBSD, RISC-V, GitHub, GitLab and Buy Me a Coffee (plus one
  non-linking joke badge:
  &ldquo;best viewed with any browser&rdquo;). The NetBSD, Emacs, GitHub,
  Haiku/BeOS and any-browser GIFs are from the dabamos 88&times;31
  collection (https://cyber.dabamos.de/88x31/), copied locally instead of
  hotlinked; the 9front, OpenBSD, RISC-V, GitLab and Buy Me a Coffee GIFs
  are home-made two-frame blink animations (no suitable buttons exist in
  the dabamos collection). Add a real webring badge there only when
  actually joined.
- The NetBSD (Tenor) and GNU Emacs (88&times;31) images in *About me* are
  hotlinked from their original hosts, as specified; if either host stops
  serving them, download copies locally and point the `<img>` tags at them.
  (The *Webrings / Internet* Emacs badge is a local copy: `badges/emacs.gif`.)

© Denis Gulmammadov
