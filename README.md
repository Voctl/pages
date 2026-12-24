# voctl — static personal website & git index

Minimal, static personal website and Git repository viewer modeled after
[srcdump.net/shrub](https://srcdump.net/shrub/), built with POSIX `sh`, `git`,
`make`, `awk`, `curl`, `jq`, and plain HTML/CSS.

No JavaScript, no Node.js, no frameworks, no database.

## Features

- **Shrub-style layout**: high-contrast white/navy serif & monospace aesthetic
  (`#1a2a44` ink, `#7689b3` 1px borders), two-column profile + repository cards
  homepage, flat ranked table (`/table/`), global recent commits (`/commits/`),
  and `/about/`.
- **Automatic repository discovery**: fetches all public repositories from
  GitHub (`Voctl`) and Codeberg (`voctl`) with full API pagination.
- **Duplicate grouping**: matches repositories across both forges
  case-insensitively into one entry showing both GitHub and Codeberg links.
- **Combined star ranking**: sorts all repositories highest-first by
  `github_stars + codeberg_stars`, showing each forge's count separately.
- **Curated full Git mirroring** (`bin/mirror.sh` + `MIRROR_ALLOWLIST`):
  - Only a curated allowlist of original non-fork projects in
    [`config.sh`](config.sh) receives full bare Git mirrors and static repo
    pages (`kh9 fm2k pomo rat Proce rnn NimFileM http b58`).
  - With `SHOW_ONLY_MIRRORED=1` (default), the homepage and `/table/` display
    only the mirrored projects, ranked by combined stars highest-first.
  - Preserves complete Git history, every branch, and every tag (never
    shallow). Unselected repositories are never cloned or mirrored.
  - Keeps total mirror storage around **~23 MB** (~3% of Codeberg's 750 MiB
    account quota).
  - Refuses to overwrite `EXCLUDE_REPOS` (including `pages`) or unrelated /
    diverged Codeberg repositories (checks both branches and tags).
  - Passes `CODEBERG_TOKEN` strictly via `GIT_CONFIG_COUNT` HTTP header (never
    in URLs, `.git/config`, or command output).
- **Complete commit history**:
  - Generates static HTML pages for every repository: `summary`, `tree`,
    source files (line-numbered), `branches`, `tags`, paginated `log` (every
    commit from root to latest, zero cutoff), and individual commit pages with
    parent links, stats, and colored unified diffs.

## Build locally

```sh
# 1. Discover repos & stars, fetch full bare local mirrors, generate public/
make build

# 2. Preview locally at http://127.0.0.1:8000/
make serve

# 3. Regenerate HTML without re-fetching from the network
make rebuild

# 4. Also push full mirrors of all owned GitHub repos to Codeberg
export CODEBERG_TOKEN=your_codeberg_token_with_write_repository_scope
make mirror
```

`cache/`, `repos/`, `public/`, and `state/` are gitignored and never committed
to `main`.

## Automated Deployment (Codeberg Pages)

This repository includes [`.forgejo/workflows/deploy.yml`](.forgejo/workflows/deploy.yml),
which runs on every push to `main`, every 6 hours on schedule, and via manual
dispatch. It deploys `public/` directly to `https://voctl.codeberg.page/` using
`https://codeberg.org/git-pages/action@v2`.

### One-time Codeberg setup required

1. **Enable Actions** on `voctl/pages`:
   - Open `https://codeberg.org/voctl/pages/settings/units`
   - Enable **Actions**.
2. **Add mirror secret** (for automated GitHub → Codeberg full mirroring):
   - Create a Codeberg Personal Access Token with `write:repository` and
     `write:user` scopes (required to create new mirror repositories).
   - In `voctl/pages` → **Settings → Actions → Secrets**, add:
     - `CODEBERG_MIRROR_TOKEN`: your Codeberg token.
   - *(Optional)* Add `GH_DISCOVERY_TOKEN` (public-read GitHub token) if you
     ever hit unauthenticated GitHub API rate limits.
3. **Verify `git-pages` works**:
   - Trigger the **Mirror, Build and Deploy** workflow manually once from the
     **Actions** tab and confirm `https://voctl.codeberg.page/` updates.

### Fallback manual deployment (without Actions)

If you prefer deploying without Forgejo Actions, build locally (`make build`),
publish the contents of `public/` to the orphan `pages` branch of `voctl/pages`,
and ensure the `git-pages` webhook is enabled under **Settings → Webhooks**.

## Configuration

Edit [`config.sh`](config.sh) or override variables via environment:

| Variable | Default | Purpose |
| --- | --- | --- |
| `GH_USER` | `Voctl` | GitHub username |
| `CB_USER` | `voctl` | Codeberg username |
| `MIRROR_ALLOWLIST` | `kh9 fm2k pomo rat Proce rnn NimFileM http b58` | Space-separated allowlist of original repos to mirror & render |
| `SHOW_ONLY_MIRRORED` | `1` | Show only mirrored projects on homepage and `/table/` (`0` shows all) |
| `EXCLUDE_REPOS` | `pages` | Repos never overwritten by `mirror.sh` |
| `ALLOWED_EXISTING_MIRRORS` | `kh9` | Pre-existing Codeberg repos verified as GH mirrors |
| `LOG_PAGE_SIZE` | `100` | Commits per static log page |
| `MAX_BLOB_BYTES` | `524288` | Max file size rendered inline |
| `MAX_DIFF_LINES` | `4000` | Max diff lines rendered per commit page |

## Note on stagit

`stagit` is not installed on the build host or Codeberg's default CI container
(and requires compiling against `libgit2`), and its default templates differ
from Shrub's layout and emit a single unbounded `log.html`. The generator in
[`bin/gen-repo.sh`](bin/gen-repo.sh) reproduces Shrub's exact markup and CSS
using only POSIX `sh`, `git`, and `awk` while supporting complete paginated
commit histories and full per-commit diff pages.
