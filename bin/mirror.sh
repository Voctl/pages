#!/bin/sh
# Full Git mirroring:
#   SYNC_LOCAL=1    -> full bare clone/update into repos/<slug>.git (never shallow)
#   PUSH_CODEBERG=1 -> create/sync mirror repos on Codeberg using CODEBERG_TOKEN
#                      safely (never exposes token, never overwrites unrelated repos)
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
export ROOT_DIR
. "$ROOT_DIR/config.sh"
. "$ROOT_DIR/bin/lib.sh"

SYNC_LOCAL="${SYNC_LOCAL:-1}"
PUSH_CODEBERG="${PUSH_CODEBERG:-0}"
REPOS_TSV="$CACHE_DIR/repos.tsv"
MANAGED_LIST="$STATE_DIR/managed-mirrors.txt"

if [ ! -f "$REPOS_TSV" ]; then
	echo "error: $REPOS_TSV not found; run bin/discover.sh first" >&2
	exit 1
fi

mkdir -p "$REPOS_DIR" "$STATE_DIR"
touch "$MANAGED_LIST"

if [ "$PUSH_CODEBERG" = "1" ] && [ -z "${CODEBERG_TOKEN:-}" ]; then
	echo "error: PUSH_CODEBERG=1 requires CODEBERG_TOKEN environment variable" >&2
	exit 1
fi

cb_auth_header=""
if [ -n "${CODEBERG_TOKEN:-}" ]; then
	cb_auth_header="Authorization: token ${CODEBERG_TOKEN}"
fi

# Helper: run git against Codeberg with token passed via GIT_CONFIG_COUNT
# (never on URL, never in .git/config, never printed)
git_cb() {
	_repo_dir="$1"
	shift
	_b64=$(printf '%s:%s' "$CB_USER" "$CODEBERG_TOKEN" | base64 | tr -d '\r\n')
	GIT_TERMINAL_PROMPT=0 \
	GIT_CONFIG_COUNT=4 \
	GIT_CONFIG_KEY_0="http.https://codeberg.org/.extraheader" \
	GIT_CONFIG_VALUE_0="AUTHORIZATION: basic ${_b64}" \
	GIT_CONFIG_KEY_1="http.connectTimeout" \
	GIT_CONFIG_VALUE_1="15" \
	GIT_CONFIG_KEY_2="http.lowSpeedLimit" \
	GIT_CONFIG_VALUE_2="1" \
	GIT_CONFIG_KEY_3="http.lowSpeedTime" \
	GIT_CONFIG_VALUE_3="20" \
	git -C "$_repo_dir" "$@"
}

# Helper: check if Codeberg repo exists (returns 0 if exists, 1 if 404, 2 on error)
cb_repo_info() {
	_name="$1"
	_out="$2"
	_code=$(curl -sS -o "$_out" -w '%{http_code}' --max-time 30 \
		${cb_auth_header:+-H "$cb_auth_header"} \
		"https://codeberg.org/api/v1/repos/${CB_USER}/${_name}")
	case "$_code" in
		200) return 0 ;;
		404) return 1 ;;
		*) echo "  warn: unexpected HTTP $_code checking codeberg.org/${CB_USER}/${_name}" >&2; return 2 ;;
	esac
}

cb_create_repo() {
	_name="$1"
	_desc="$2"
	_gh_url="$3"
	_payload_file="$4"

	_full_desc="mirror of ${_gh_url}"
	if [ "$_desc" != "-" ] && [ -n "$_desc" ]; then
		_full_desc="${_desc} [mirror of ${_gh_url}]"
	fi
	# Codeberg description limit is 255 chars
	_full_desc=$(printf '%s' "$_full_desc" | cut -c1-255)

	jq -n \
		--arg name "$_name" \
		--arg desc "$_full_desc" \
		--arg web "$_gh_url" \
		'{name: $name, description: $desc, private: false, auto_init: false, website: $web}' \
		> "$_payload_file"

	_resp=$(curl -sS -w '\n%{http_code}' --max-time 30 \
		-X POST \
		-H "Authorization: token ${CODEBERG_TOKEN}" \
		-H "Content-Type: application/json" \
		--data-binary "@$_payload_file" \
		"https://codeberg.org/api/v1/user/repos")
	_code=$(printf '%s\n' "$_resp" | tail -n1)
	if [ "$_code" = "201" ] || [ "$_code" = "200" ]; then
		echo "$_name" >> "$MANAGED_LIST"
		sort -u "$MANAGED_LIST" -o "$MANAGED_LIST"
		return 0
	fi
	echo "  error: failed to create codeberg.org/${CB_USER}/${_name} (HTTP $_code)" >&2
	return 1
}

cb_is_safe_to_push() {
	_name="$1"
	_gh_url="$2"
	_info_json="$3"
	_bare="$4"

	# Never overwrite excluded repos (e.g. pages)
	if is_in_list "$_name" "$EXCLUDE_REPOS"; then
		echo "  skip: $_name is in EXCLUDE_REPOS"
		return 1
	fi

	# Explicitly allowed existing mirrors
	if is_in_list "$_name" "$ALLOWED_EXISTING_MIRRORS"; then
		return 0
	fi

	# Already recorded as managed by us
	if grep -Fxq "$_name" "$MANAGED_LIST" 2>/dev/null; then
		return 0
	fi

	# Description contains our mirror marker
	_cb_desc=$(jq -r '.description // ""' "$_info_json")
	case "$_cb_desc" in
		*"mirror of ${_gh_url}"*|*"mirror of github.com/${GH_USER}/"*)
			echo "$_name" >> "$MANAGED_LIST"
			sort -u "$MANAGED_LIST" -o "$MANAGED_LIST"
			return 0
			;;
	esac

	# Empty Codeberg repo is safe to populate
	_cb_empty=$(jq -r '.empty // false' "$_info_json")
	if [ "$_cb_empty" = "true" ]; then
		echo "$_name" >> "$MANAGED_LIST"
		sort -u "$MANAGED_LIST" -o "$MANAGED_LIST"
		return 0
	fi

	# Otherwise refuse to overwrite an unrelated existing Codeberg repository
	echo "  skip: codeberg.org/${CB_USER}/${_name} already exists and is not marked as a mirror" >&2
	return 1
}

cb_verify_no_diverged_commits() {
	_bare="$1"
	_cb_url="$2"
	_cb_empty=$(jq -r '.empty // false' "$3")
	[ "$_cb_empty" = "true" ] && return 0

	# Fetch Codeberg branches and tags into temporary namespaces to inspect ancestry
	git -c http.connectTimeout=15 \
		-c http.lowSpeedLimit=1 \
		-c http.lowSpeedTime=20 \
		-C "$_bare" fetch --no-tags --quiet "$_cb_url" \
		'+refs/heads/*:refs/cb-check/heads/*' \
		'+refs/tags/*:refs/cb-check/tags/*' 2>/dev/null || return 1
	_bad=0
	for _ref in $(git -C "$_bare" for-each-ref --format='%(refname)' refs/cb-check); do
		_sha=$(git -C "$_bare" rev-parse "${_ref}^{commit}" 2>/dev/null || true)
		if [ -z "$_sha" ]; then
			_bad=1
			break
		fi
		# Check if commit is reachable from any GitHub branch/tag head
		_reach=$(git -C "$_bare" for-each-ref --contains="$_sha" --format='%(refname)' refs/heads refs/tags 2>/dev/null | head -n1 || true)
		if [ -z "$_reach" ]; then
			_bad=1
			break
		fi
	done
	# Clean up temporary check refs
	git -C "$_bare" for-each-ref --format='%(refname)' refs/cb-check | while read -r _r; do
		git -C "$_bare" update-ref -d "$_r"
	done
	[ "$_bad" -eq 0 ]
}

tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/mirror.XXXXXX")
trap 'rm -rf "$tmp_dir"' EXIT

synced=0
pushed=0
failed=0
skipped_filter=0
skipped_empty=0
skipped_excluded=0
skipped_unsafe=0
skipped_diverged=0
skip_list="$tmp_dir/skipped.txt"
fail_list="$tmp_dir/failed.txt"
: > "$skip_list"
: > "$fail_list"

# Read TSV safely using awk-free IFS tab splitting (preserve empty fields)
TAB=$(printf '\t')
while IFS="$TAB" read -r slug name desc total_stars gh_stars cb_stars gh_exists cb_exists gh_url cb_url gh_clone cb_clone default_branch is_fork mirror updated; do
	[ -z "$slug" ] && continue

	if [ "$mirror" != "1" ] || [ "$is_fork" = "1" ] || ! is_in_list "$name" "$MIRROR_ALLOWLIST"; then
		skipped_filter=$((skipped_filter + 1))
		if [ "$is_fork" = "1" ]; then
			printf '  %s (not mirrored: fork)\n' "$name" >> "$skip_list"
		else
			printf '  %s (not mirrored: not in MIRROR_ALLOWLIST)\n' "$name" >> "$skip_list"
		fi
		continue
	fi

	bare="$REPOS_DIR/${slug}.git"
	if [ "$gh_exists" = "1" ] && [ "$gh_clone" != "-" ]; then
		src_url="$gh_clone"
	elif [ "$cb_exists" = "1" ] && [ "$cb_clone" != "-" ]; then
		src_url="$cb_clone"
	else
		skipped_filter=$((skipped_filter + 1))
		printf '  %s (no clone URL)\n' "$name" >> "$skip_list"
		continue
	fi

	if [ "$SYNC_LOCAL" = "1" ]; then
		if [ -d "$bare" ]; then
			echo "[fetch] $name ($src_url)"
			# Ensure origin points to the canonical upstream URL
			git -C "$bare" remote set-url origin "$src_url"
			if timeout 180 git -c http.connectTimeout=15 \
				-c http.lowSpeedLimit=1 \
				-c http.lowSpeedTime=20 \
				-C "$bare" fetch --prune --quiet origin \
				'+refs/heads/*:refs/heads/*' '+refs/tags/*:refs/tags/*'; then
				# Update HEAD to default branch if present
				if git -C "$bare" show-ref --verify --quiet "refs/heads/${default_branch}"; then
					git -C "$bare" symbolic-ref HEAD "refs/heads/${default_branch}"
				fi
				synced=$((synced + 1))
			else
				echo "  error: fetch failed for $name" >&2
				printf '  %s (local fetch failed)\n' "$name" >> "$fail_list"
				failed=$((failed + 1))
				continue
			fi
		else
			echo "[clone] $name ($src_url)"
			if timeout 180 git -c http.connectTimeout=15 \
				-c http.lowSpeedLimit=1 \
				-c http.lowSpeedTime=20 \
				clone --bare --quiet "$src_url" "$bare"; then
				git -C "$bare" config remote.origin.fetch '+refs/heads/*:refs/heads/*'
				if git -C "$bare" show-ref --verify --quiet "refs/heads/${default_branch}"; then
					git -C "$bare" symbolic-ref HEAD "refs/heads/${default_branch}"
				fi
				synced=$((synced + 1))
			else
				echo "  error: clone failed for $name" >&2
				rm -rf "$bare"
				printf '  %s (local clone failed)\n' "$name" >> "$fail_list"
				failed=$((failed + 1))
				continue
			fi
		fi
	fi

	if [ "$PUSH_CODEBERG" = "1" ] && [ "$gh_exists" = "1" ]; then
		if is_in_list "$name" "$EXCLUDE_REPOS"; then
			echo "[mirror] skip excluded repo: $name"
			skipped_excluded=$((skipped_excluded + 1))
			printf '  %s (excluded via EXCLUDE_REPOS)\n' "$name" >> "$skip_list"
			continue
		fi
		# Check if repo is empty (no commits at all)
		if ! git -C "$bare" rev-list --all -n 1 >/dev/null 2>&1 || [ -z "$(git -C "$bare" for-each-ref refs/heads refs/tags)" ]; then
			echo "[mirror] skip empty repo: $name"
			skipped_empty=$((skipped_empty + 1))
			printf '  %s (empty repository - no commits/refs)\n' "$name" >> "$skip_list"
			continue
		fi

		info_json="$tmp_dir/${slug}.json"
		if cb_repo_info "$name" "$info_json"; then
			if ! cb_is_safe_to_push "$name" "$gh_url" "$info_json" "$bare"; then
				skipped_unsafe=$((skipped_unsafe + 1))
				printf '  %s (existing non-mirror Codeberg repo)\n' "$name" >> "$skip_list"
				continue
			fi
			if ! cb_verify_no_diverged_commits "$bare" "https://codeberg.org/${CB_USER}/${name}.git" "$info_json"; then
				echo "  skip: codeberg.org/${CB_USER}/${name} has commits not present on GitHub (refusing to overwrite)" >&2
				skipped_diverged=$((skipped_diverged + 1))
				printf '  %s (diverged Codeberg commits)\n' "$name" >> "$skip_list"
				continue
			fi
		else
			_rc=$?
			if [ "$_rc" -eq 1 ]; then
				echo "[mirror] creating codeberg.org/${CB_USER}/${name}"
				if ! cb_create_repo "$name" "$desc" "$gh_url" "$tmp_dir/create.json"; then
					printf '  %s (Codeberg repo creation failed)\n' "$name" >> "$fail_list"
					failed=$((failed + 1))
					continue
				fi
			else
				printf '  %s (Codeberg API check failed)\n' "$name" >> "$fail_list"
				failed=$((failed + 1))
				continue
			fi
		fi

		echo "[mirror] pushing all branches and tags -> codeberg.org/${CB_USER}/${name}"
		if git_cb "$bare" push --prune "https://codeberg.org/${CB_USER}/${name}.git" '+refs/heads/*:refs/heads/*' '+refs/tags/*:refs/tags/*'; then
			pushed=$((pushed + 1))
		else
			echo "  error: push failed for $name" >&2
			printf '  %s (push to Codeberg failed)\n' "$name" >> "$fail_list"
			failed=$((failed + 1))
		fi
	fi
done < "$REPOS_TSV"

total_skipped=$((skipped_filter + skipped_empty + skipped_excluded + skipped_unsafe + skipped_diverged))
echo "mirror summary: synced=$synced pushed=$pushed skipped=$total_skipped (not_allowlisted=$skipped_filter empty=$skipped_empty excluded=$skipped_excluded unsafe=$skipped_unsafe diverged=$skipped_diverged) failed=$failed"
if [ -s "$skip_list" ]; then
	echo "skipped repositories:"
	cat "$skip_list"
fi
if [ -s "$fail_list" ]; then
	echo "failed repositories:"
	cat "$fail_list"
fi
[ "$failed" -eq 0 ]
