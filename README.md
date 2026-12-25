voctl
-----

static personal site and git index for `voctl.codeberg.page`, built with
POSIX `sh`, `git`, `make`, `awk`, `curl`, and `jq`. no javascript.

design closely follows `srcdump.net/shrub`.

what it does
------------

- fetches public repo metadata and star counts from github (`Voctl`) and
  codeberg (`voctl`), merges duplicates, and sorts by combined stars.
- mirrors a curated list of original repos (`MIRROR_ALLOWLIST` in `config.sh`)
  in full — all commits, branches, and tags, never shallow.
- generates static repo pages (`summary`, `tree` with build-time syntax
  highlighting, `branches`, `tags`, paginated `log`, and per-commit diffs)
  plus `/table/`, `/commits/`, and `/atom.xml`.

build
-----

```sh
make build    # discover, fetch bare mirrors, generate public/
make serve    # preview at http://127.0.0.1:8000/
make rebuild  # regenerate public/ from cached repos
```

to also push mirrors to codeberg:

```sh
export CODEBERG_TOKEN=<token with write:repository and write:user>
make mirror
```

`cache/`, `repos/`, `public/`, and `state/` are gitignored.

deploy
------

`.forgejo/workflows/deploy.yml` runs on push to `main` and every 6 hours,
mirroring allowlisted repos (when `CODEBERG_MIRROR_TOKEN` is set in repository
secrets) and uploading `public/` to `https://voctl.codeberg.page/` via
`https://codeberg.org/git-pages/action@v2`.

config
------

override in `config.sh` or via environment:

- `GH_USER` — github username
- `CB_USER` — codeberg username
- `MIRROR_ALLOWLIST` — space-separated repos to mirror and render
- `SHOW_ONLY_MIRRORED` — `1` shows only mirrored repos, `0` shows all
- `ALLOWED_EXISTING_MIRRORS` — pre-existing codeberg repos safe to push to
- `LOG_PAGE_SIZE` — commits per log page
- `MAX_BLOB_BYTES` — max inline file size
- `MAX_DIFF_LINES` — max diff lines per commit page
