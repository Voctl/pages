#!/bin/sh
# Discover all public repositories from GitHub and Codeberg, deduplicate
# duplicates into single entries, and rank by combined star count descending.
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
export ROOT_DIR
. "$ROOT_DIR/config.sh"
. "$ROOT_DIR/bin/lib.sh"

mkdir -p "$CACHE_DIR"

gh_all="$CACHE_DIR/gh_repos.json"
cb_all="$CACHE_DIR/cb_repos.json"
repos_tsv="$CACHE_DIR/repos.tsv"
tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/discover.XXXXXX")
trap 'rm -rf "$tmp_dir"' EXIT

echo "discovering GitHub repos for $GH_USER..."
printf '[]\n' > "$tmp_dir/gh_acc.json"
page=1
while :; do
	out="$tmp_dir/gh_p${page}.json"
	if [ -n "${GITHUB_TOKEN:-}" ]; then
		curl -fsSL --retry 3 --max-time 30 \
			-H "Accept: application/vnd.github+json" \
			-H "Authorization: Bearer $GITHUB_TOKEN" \
			"https://api.github.com/users/${GH_USER}/repos?type=public&per_page=100&page=${page}" \
			-o "$out"
	else
		curl -fsSL --retry 3 --max-time 30 \
			-H "Accept: application/vnd.github+json" \
			"https://api.github.com/users/${GH_USER}/repos?type=public&per_page=100&page=${page}" \
			-o "$out"
	fi
	count=$(jq 'length' "$out")
	[ "$count" -eq 0 ] && break
	jq -s '.[0] + .[1]' "$tmp_dir/gh_acc.json" "$out" > "$tmp_dir/gh_next.json"
	mv "$tmp_dir/gh_next.json" "$tmp_dir/gh_acc.json"
	[ "$count" -lt 100 ] && break
	page=$((page + 1))
done
mv "$tmp_dir/gh_acc.json" "$gh_all"
gh_count=$(jq 'length' "$gh_all")
echo "  found $gh_count GitHub public repos"

echo "discovering Codeberg repos for $CB_USER..."
printf '[]\n' > "$tmp_dir/cb_acc.json"
page=1
while :; do
	out="$tmp_dir/cb_p${page}.json"
	if [ -n "${CODEBERG_TOKEN:-}" ]; then
		curl -fsSL --retry 3 --max-time 30 \
			-H "Accept: application/json" \
			-H "Authorization: token $CODEBERG_TOKEN" \
			"https://codeberg.org/api/v1/users/${CB_USER}/repos?limit=50&page=${page}" \
			-o "$out"
	else
		curl -fsSL --retry 3 --max-time 30 \
			-H "Accept: application/json" \
			"https://codeberg.org/api/v1/users/${CB_USER}/repos?limit=50&page=${page}" \
			-o "$out"
	fi
	count=$(jq 'length' "$out")
	[ "$count" -eq 0 ] && break
	jq -s '.[0] + .[1]' "$tmp_dir/cb_acc.json" "$out" > "$tmp_dir/cb_next.json"
	mv "$tmp_dir/cb_next.json" "$tmp_dir/cb_acc.json"
	[ "$count" -lt 50 ] && break
	page=$((page + 1))
done
mv "$tmp_dir/cb_acc.json" "$cb_all"
cb_count=$(jq 'length' "$cb_all")
echo "  found $cb_count Codeberg public repos"

# Merge, deduplicate case-insensitively, compute combined star count, sort desc.
# Output columns (tab-separated):
# slug name desc total_stars gh_stars cb_stars gh_exists cb_exists gh_url cb_url gh_clone cb_clone default_branch is_fork mirror updated
jq -rn \
	--arg allowlist "$MIRROR_ALLOWLIST" \
	--slurpfile gh "$gh_all" \
	--slurpfile cb "$cb_all" '
def in_allowlist($name):
  ($allowlist | ascii_downcase | split(" ") | map(select(length > 0))) as $items |
  (($name | ascii_downcase) as $n | any($items[]; . == $n));
def clean:
  if . == null then "-"
  else (tostring | gsub("[\t\r\n]+"; " ") | gsub("^ +| +$"; "") | if . == "" then "-" else . end)
  end;

def to_slug:
  (ascii_downcase
   | gsub("[^a-z0-9._-]+"; "-")
   | gsub("^\\.+"; "")
   | gsub("^-+|-+$"; "")
   | if . == "" then "repo" else . end);

def safe_slug:
  to_slug as $s
  | if ($s == "table" or $s == "commits" or $s == "about" or $s == "static" or $s == "badges")
    then "repo-" + $s
    else $s
    end;

def date10:
  if . == null or . == "" then "-"
  else tostring[0:10]
  end;

($gh[0] | map(select(.private != true))) as $glist |
($cb[0] | map(select(.private != true))) as $clist |

(reduce $glist[] as $r ({};
  .[($r.name | ascii_downcase)] = {
    name: $r.name,
    desc: ($r.description | clean),
    gh_stars: ($r.stargazers_count // 0),
    cb_stars: 0,
    gh_exists: 1,
    cb_exists: 0,
    gh_url: ($r.html_url | clean),
    cb_url: "-",
    gh_clone: ($r.clone_url | clean),
    cb_clone: "-",
    default_branch: ($r.default_branch // "main"),
    is_fork: (if $r.fork == true then 1 else 0 end),
    updated: (($r.pushed_at // $r.updated_at) | date10)
  }
)) as $m1 |

(reduce $clist[] as $r ($m1;
  ($r.name | ascii_downcase) as $k |
  if has($k) then
    .[$k] += {
      cb_stars: ($r.stars_count // 0),
      cb_exists: 1,
      cb_url: ($r.html_url | clean),
      cb_clone: ($r.clone_url | clean),
      desc: (if .[$k].desc != "-" then .[$k].desc else ($r.description | clean) end),
      updated: (if (($r.updated_at | date10) > .[$k].updated) then ($r.updated_at | date10) else .[$k].updated end)
    }
  else
    .[$k] = {
      name: $r.name,
      desc: ($r.description | clean),
      gh_stars: 0,
      cb_stars: ($r.stars_count // 0),
      gh_exists: 0,
      cb_exists: 1,
      gh_url: "-",
      cb_url: ($r.html_url | clean),
      gh_clone: "-",
      cb_clone: ($r.clone_url | clean),
      default_branch: ($r.default_branch // "main"),
      is_fork: (if $r.fork == true then 1 else 0 end),
      updated: ($r.updated_at | date10)
    }
  end
)) as $merged |

[ $merged[] |
  . + {
    slug: (.name | safe_slug),
    total_stars: (.gh_stars + .cb_stars),
    mirror: (if (.is_fork == 0 and in_allowlist(.name)) then 1 else 0 end)
  }
] |
sort_by([-.total_stars, -.gh_stars, (.name | ascii_downcase)]) |
.[] |
[
  .slug,
  .name,
  .desc,
  .total_stars,
  .gh_stars,
  .cb_stars,
  .gh_exists,
  .cb_exists,
  .gh_url,
  .cb_url,
  .gh_clone,
  .cb_clone,
  .default_branch,
  .is_fork,
  .mirror,
  .updated
] | @tsv
' > "$repos_tsv.tmp"

mv "$repos_tsv.tmp" "$repos_tsv"

total=$(wc -l < "$repos_tsv" | tr -d ' ')
mirrored=$(awk -F'\t' '$15 == 1 { c++ } END { print c+0 }' "$repos_tsv")
dups=$(awk -F'\t' '$7 == 1 && $8 == 1 { c++ } END { print c+0 }' "$repos_tsv")
total_stars=$(awk -F'\t' '{ s += $4 } END { print s+0 }' "$repos_tsv")

echo "wrote $repos_tsv: $total projects ($dups mirrored on both forges, $mirrored eligible for full local sync, $total_stars total stars)"
