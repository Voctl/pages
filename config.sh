# Site configuration (POSIX sh)

GH_USER="${GH_USER:-Voctl}"
CB_USER="${CB_USER:-voctl}"
SITE_NAME="${SITE_NAME:-voctl}"
SITE_TITLE="${SITE_TITLE:-voctl}"
SITE_DESC="${SITE_DESC:-systems programming, operating systems, low-level software}"
SITE_LOCATION="${SITE_LOCATION:-azerbaijan}"
SITE_WORK="${SITE_WORK:-void linux / C}"
SITE_URL="${SITE_URL:-https://voctl.codeberg.page}"
SITE_EMAIL="${SITE_EMAIL:-denisgulmd@proton.me}"
SITE_FOOTER="${SITE_FOOTER:-powered by git, awk & sh}"

# Repos never overwritten on Codeberg by mirror.sh (space-separated, case-insensitive)
EXCLUDE_REPOS="${EXCLUDE_REPOS:-pages}"

# Existing Codeberg repos explicitly verified to be mirrors of GitHub (safe to sync)
ALLOWED_EXISTING_MIRRORS="${ALLOWED_EXISTING_MIRRORS:-kh9}"

# Curated allowlist of original (non-fork) repositories to mirror in full
# (complete Git history, branches, tags) and render as static repo pages.
# All other discovered public repositories still appear in the ranked index
# with direct links to GitHub/Codeberg, without being cloned or mirrored.
MIRROR_ALLOWLIST="${MIRROR_ALLOWLIST:-kh9 fm2k pomo rat Proce rnn NimFileM http b58}"

# 1 = display ONLY mirrored repositories on the homepage and /table/
# 0 = display all discovered repositories (including non-mirrored external links)
SHOW_ONLY_MIRRORED="${SHOW_ONLY_MIRRORED:-1}"

# Static pagination size for commit log pages
LOG_PAGE_SIZE="${LOG_PAGE_SIZE:-100}"

# Number of recent commits shown on repo summary page
SUMMARY_COMMITS="${SUMMARY_COMMITS:-10}"

# Number of commits shown on global /commits/ page
GLOBAL_COMMITS="${GLOBAL_COMMITS:-150}"

# Max text blob size rendered inline (bytes); larger files show metadata only
MAX_BLOB_BYTES="${MAX_BLOB_BYTES:-524288}"

# Max lines per commit diff rendered inline (prevents browser-crashing multi-MB HTML)
MAX_DIFF_LINES="${MAX_DIFF_LINES:-4000}"

# Local directories
ROOT_DIR="${ROOT_DIR:-$(pwd)}"
CACHE_DIR="${CACHE_DIR:-$ROOT_DIR/cache}"
REPOS_DIR="${REPOS_DIR:-$ROOT_DIR/repos}"
PUBLIC_DIR="${PUBLIC_DIR:-$ROOT_DIR/public}"
STATE_DIR="${STATE_DIR:-$ROOT_DIR/state}"
STATIC_DIR="${STATIC_DIR:-$ROOT_DIR/static}"
