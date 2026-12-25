#!/bin/sh
# Generate Shrub-style static repository pages (pure POSIX sh + git + awk).
# Generates:
#   index.html (summary + recent commits + top-level tree + README)
#   tree/<safe-branch>/index.html & tree/<safe-branch>/item/<path>(.html|/index.html)
#   logs/<safe-branch>/index.html, page-2.html, ... (COMPLETE paginated history)
#   commits/<full-sha>.html (EVERY commit + colored unified diff)
#   branches.html
#   tags.html
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
export ROOT_DIR
. "$ROOT_DIR/config.sh"
. "$ROOT_DIR/bin/lib.sh"

# args: slug name desc total_stars gh_stars cb_stars gh_exists cb_exists gh_url cb_url gh_clone cb_clone default_branch is_fork updated
slug="$1"
name="$2"
desc="$3"
total_stars="$4"
gh_stars="$5"
cb_stars="$6"
gh_exists="$7"
cb_exists="$8"
gh_url="$9"
shift 9
cb_url="$1"
gh_clone="$2"
cb_clone="$3"
default_branch="$4"
is_fork="$5"
updated="$6"

bare="$REPOS_DIR/${slug}.git"
out="$PUBLIC_DIR/${slug}"
gen_at=$(date -u '+%Y-%m-%d %H:%M UTC')

rm -rf "$out"
mkdir -p "$out" "$CACHE_DIR/global_commits" "$CACHE_DIR/repo_stats"

# Resolve actual default branch in bare repo
if [ -d "$bare" ] && git -C "$bare" rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
	has_commits=1
	if ! git -C "$bare" show-ref --verify --quiet "refs/heads/${default_branch}"; then
		_head_br=$(git -C "$bare" symbolic-ref --short HEAD 2>/dev/null || true)
		if [ -n "$_head_br" ] && git -C "$bare" show-ref --verify --quiet "refs/heads/${_head_br}"; then
			default_branch="$_head_br"
		else
			default_branch=$(git -C "$bare" for-each-ref --sort=-committerdate --format='%(refname:short)' refs/heads | head -n1)
		fi
	fi
else
	has_commits=0
fi

def_sbr=$(sanitize_ref "$default_branch")
[ -z "$def_sbr" ] && def_sbr="main"

mkdir -p "$out/tree/$def_sbr" "$out/logs/$def_sbr" "$out/commits"

esc_name=$(html_escape_str "$name")
if [ "$desc" = "-" ] || [ -z "$desc" ]; then
	esc_desc='<span class="muted">-</span>'
	plain_desc="-"
else
	esc_desc=$(html_escape_str "$desc")
	plain_desc="$desc"
fi
stars_text=$(format_stars_text "$total_stars" "$gh_stars" "$cb_stars" "$gh_exists" "$cb_exists")

# Clone URL display
clone_html=""
if [ "$cb_clone" != "-" ] && [ -n "$cb_clone" ]; then
	clone_html="$(html_escape_str "$cb_clone")"
fi
if [ "$gh_clone" != "-" ] && [ -n "$gh_clone" ]; then
	if [ -n "$clone_html" ]; then
		clone_html="${clone_html}<br>$(html_escape_str "$gh_clone")"
	else
		clone_html="$(html_escape_str "$gh_clone")"
	fi
fi
[ -z "$clone_html" ] && clone_html="-"

# Forge links HTML
forge_html=""
if [ "$gh_url" != "-" ] && [ -n "$gh_url" ]; then
	forge_html="<a href=\"$(html_escape_str "$gh_url")\" rel=\"noopener\">github</a>"
fi
if [ "$cb_url" != "-" ] && [ -n "$cb_url" ]; then
	if [ -n "$forge_html" ]; then
		forge_html="${forge_html} <a href=\"$(html_escape_str "$cb_url")\" rel=\"noopener\">codeberg</a>"
	else
		forge_html="<a href=\"$(html_escape_str "$cb_url")\" rel=\"noopener\">codeberg</a>"
	fi
fi
[ -z "$forge_html" ] && forge_html="-"

# Handle empty repository cleanly
if [ "$has_commits" -eq 0 ]; then
	printf '0\t%s\n' "$updated" > "$CACHE_DIR/repo_stats/${slug}.tsv"
	: > "$CACHE_DIR/global_commits/${slug}.tsv"

	{
		render_header "${SITE_NAME}/${slug}" ""
		render_repo_top "$slug" "$name" "summary" "$def_sbr" "summary" "$gh_url" "$cb_url"
		cat <<EOF
  <main class="action-readme">
    <div class="box summary-meta-box">
      <div class="summary-meta-row border-b"><span class="summary-meta-key">name</span><span class="summary-meta-val">${SITE_NAME}/${esc_name}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">description</span><span class="summary-meta-val">${esc_desc}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">stars</span><span class="summary-meta-val mono">${stars_text}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">commits</span><span class="summary-meta-val mono">0</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">forges</span><span class="summary-meta-val">${forge_html}</span></div>
      <div class="summary-meta-row"><span class="summary-meta-key">clone url</span><div class="summary-meta-clone">${clone_html}</div></div>
    </div>
    <div class="box"><span class="muted">empty repository (no commits yet)</span></div>
  </main>
EOF
		render_footer "$gen_at"
	} > "$out/index.html"

	for _pg in "tree/$def_sbr/index.html:tree:tree" "logs/$def_sbr/index.html:log:log" "branches.html:branches:branches" "tags.html:tags:tags"; do
		_path="${_pg%%:*}"
		_rest="${_pg#*:}"
		_sec="${_rest%%:*}"
		_nav="${_rest#*:}"
		{
			render_header "${_sec} - ${SITE_NAME}/${slug}" ""
			render_repo_top "$slug" "$name" "$_sec" "$def_sbr" "$_nav" "$gh_url" "$cb_url"
			printf '  <main><div class="box"><span class="muted">empty repository</span></div></main>\n'
			render_footer "$gen_at"
		} > "$out/$_path"
	done
	{
		cat <<EOF
<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>${SITE_NAME}/${slug} - commits</title>
  <id>${SITE_URL}/${slug}/atom.xml</id>
  <link href="${SITE_URL}/${slug}/atom.xml" rel="self" type="application/atom+xml"/>
  <link href="${SITE_URL}/${slug}/" rel="alternate" type="text/html"/>
  <updated>$(date -u '+%Y-%m-%dT%H:%M:%SZ')</updated>
</feed>
EOF
	} > "$out/atom.xml"
	exit 0
fi

# Collect summary stats
total_commits_all=$(git -C "$bare" rev-list --all --count)
total_commits_def=$(git -C "$bare" rev-list --count "$default_branch")
last_change=$(git -C "$bare" log -1 --format='%cs' "$default_branch")
[ -z "$last_change" ] && last_change="$updated"
printf '%s\t%s\n' "$total_commits_def" "$last_change" > "$CACHE_DIR/repo_stats/${slug}.tsv"

# Collect recent commits for global /commits/ feed
git -C "$bare" log -n 40 --format="%at	%cs	${slug}	${name}	%H	%h	%an	%s" "$default_branch" \
	> "$CACHE_DIR/global_commits/${slug}.tsv"

# Generate per-repository Atom feed (/<slug>/atom.xml)
{
	_r_upd=$(git -C "$bare" log -1 --format='%at' "$default_branch" | awk '{ print strftime("%Y-%m-%dT%H:%M:%SZ", $1 + 0, 1) }')
	[ -z "$_r_upd" ] && _r_upd=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
	cat <<EOF
<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>${SITE_NAME}/${slug} - commits</title>
  <subtitle>$(html_escape_str "$plain_desc")</subtitle>
  <id>${SITE_URL}/${slug}/atom.xml</id>
  <link href="${SITE_URL}/${slug}/atom.xml" rel="self" type="application/atom+xml"/>
  <link href="${SITE_URL}/${slug}/" rel="alternate" type="text/html"/>
  <updated>${_r_upd}</updated>
EOF
	git -C "$bare" log -n 30 --format='%at	%H	%h	%an	%s' "$default_branch" | awk -F'\t' -v url="$SITE_URL" -v slug="$slug" -v rname="$name" '
	function esc(s) {
		gsub(/&/, "\\&amp;", s)
		gsub(/</, "\\&lt;", s)
		gsub(/>/, "\\&gt;", s)
		gsub(/"/, "\\&quot;", s)
		return s
	}
	{
		iso = strftime("%Y-%m-%dT%H:%M:%SZ", $1 + 0, 1)
		link = url "/" slug "/commits/" $2 ".html"
		print "  <entry>"
		print "    <title>[" $3 "] " esc(tolower($5)) "</title>"
		print "    <id>" link "</id>"
		print "    <link href=\"" link "\" rel=\"alternate\" type=\"text/html\"/>"
		print "    <updated>" iso "</updated>"
		print "    <author><name>" esc($4) "</name></author>"
		print "    <summary type=\"text\">" esc(tolower(rname " (" $3 "): " $5)) "</summary>"
		print "  </entry>"
	}'
	printf '</feed>\n'
} > "$out/atom.xml"

# ============================================================
# 1. Generate EVERY individual commit page (fast single awk pass)
# ============================================================
commit_hdr_html=$(
	render_header "commit - ${SITE_NAME}/${slug}" ""
	render_repo_top "$slug" "$name" "commit" "$def_sbr" "log" "$gh_url" "$cb_url"
)
commit_ftr_html=$(render_footer "$gen_at")

git -c core.quotepath=false -C "$bare" log --all --date-order --no-color -M \
	--pretty=format:'@@VOCTL_HDR@@%x09%H%x09%h%x09%P%x09%an%x09%ai%x09%D%x09%s%x09%ae%x09%aD%n%b%n@@VOCTL_ENDMSG@@' \
	--cc -p \
| awk \
	-v outdir="$out/commits" \
	-v slug="$slug" \
	-v repo_name="$name" \
	-v site_name="$SITE_NAME" \
	-v def_sbr="$def_sbr" \
	-v gh_url="$gh_url" \
	-v cb_url="$cb_url" \
	-v footer_html="$commit_ftr_html" \
	-v max_diff="$MAX_DIFF_LINES" \
'
function esc(s) {
	gsub(/&/, "\\&amp;", s)
	gsub(/</, "\\&lt;", s)
	gsub(/>/, "\\&gt;", s)
	gsub(/"/, "\\&quot;", s)
	return s
}
function flush_file_block(    k) {
	if (cur_file == "") return
	nfiles++
	f_path[nfiles] = cur_file
	f_status[nfiles] = cur_status
	f_add[nfiles] = cur_add
	f_del[nfiles] = cur_del
	f_bin[nfiles] = cur_bin
	f_lines[nfiles] = cur_buf
	cur_file = ""
	cur_status = "M"
	cur_add = 0
	cur_del = 0
	cur_bin = 0
	cur_buf = ""
}
function write_commit(    fn, pfn, p_html, r_html, k, n, arr, tot_add, tot_del, dl, cext) {
	if (c_sha == "") return
	flush_file_block()
	fn = outdir "/" c_sha ".html"
	pfn = outdir "/" c_sha ".patch"

	print "From " c_sha " Mon Sep 17 00:00:00 2001" > pfn
	print "From: " c_author " <" c_email ">" > pfn
	print "Date: " c_rdate > pfn
	print "Subject: [PATCH] " c_subj > pfn
	print "" > pfn
	if (c_body != "") print c_body > pfn
	print "---" > pfn
	if (raw_diff != "") printf "%s", raw_diff > pfn
	close(pfn)

	p_html = ""
	if (c_parents != "") {
		n = split(c_parents, arr, " ")
		p_html = "<div>parent "
		for (k = 1; k <= n; k++) {
			if (k > 1) p_html = p_html ", "
			p_html = p_html "<a class=\"mono\" href=\"/" slug "/commits/" arr[k] ".html\">" substr(arr[k], 1, 7) "</a>"
		}
		p_html = p_html " &middot; <a class=\"mono\" href=\"/" slug "/commits/" c_sha ".patch\">patch</a></div>"
	} else {
		p_html = "<div><span class=\"muted\">root commit</span> &middot; <a class=\"mono\" href=\"/" slug "/commits/" c_sha ".patch\">patch</a></div>"
	}

	r_html = ""
	if (c_refs != "") {
		r_html = " <code>" esc(c_refs) "</code>"
	}

	tot_add = 0; tot_del = 0
	for (k = 1; k <= nfiles; k++) {
		tot_add += f_add[k]
		tot_del += f_del[k]
	}

	cext = ""
	if (gh_url != "-" && gh_url != "") cext = cext "<a href=\"" esc(gh_url) "\" rel=\"noopener\">github</a>"
	if (cb_url != "-" && cb_url != "") cext = cext "<a href=\"" esc(cb_url) "\" rel=\"noopener\">codeberg</a>"

	print "<!doctype html>" > fn
	print "<html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">" > fn
	print "<title>" esc(tolower(c_subj)) " - " esc(site_name) "/" esc(slug) "@" c_short "</title>" > fn
	print "<link rel=\"icon\" type=\"image/svg+xml\" href=\"/favicon.svg\">" > fn
	print "<link rel=\"stylesheet\" href=\"/main.css\"><link rel=\"stylesheet\" href=\"/syntax.css\">" > fn
	print "</head><body>" > fn
	print "<header id=\"header\"><div class=\"root-header-shell\"><div id=\"got_link\"><a class=\"brand\" href=\"/\">" esc(site_name) "<span class=\"brand-sub\">/src</span></a></div>" > fn
	print "<nav class=\"root-nav-tabs\"><a href=\"/\">index</a> <a href=\"/table/\">table</a> <a href=\"/commits/\">commits</a> <a href=\"/about/\">about</a></nav></div></header>" > fn
	print "<nav id=\"site_path\"><div id=\"site_link\"><a href=\"/\">" esc(site_name) "</a> / <a href=\"/" slug "/index.html\">" esc(tolower(repo_name)) "</a> / commit</div></nav>" > fn
	print "<div class=\"navs_wrapper\"><nav class=\"navs\"><a href=\"/" slug "/index.html\">summary</a> <a href=\"/" slug "/tree/" def_sbr "/index.html\">tree</a> <a class=\"btn-active\" href=\"/" slug "/logs/" def_sbr "/index.html\">log</a> <a href=\"/" slug "/branches.html\">branches</a> <a href=\"/" slug "/tags.html\">tags</a>" cext "</nav></div>" > fn

	print "<main class=\"action-commits\">" > fn
	print "<h2>commit <code>" c_short "</code>" r_html "</h2>" > fn
	print "<div class=\"flex justify-between flex-wrap text-sm mb\">" > fn
	print "<div><span>" esc(c_author) "</span> &middot; <span class=\"mono\">" esc(c_date) "</span> &middot; <span class=\"mono muted\">" c_sha "</span></div>" > fn
	print p_html > fn
	print "</div>" > fn

	print "<pre class=\"white-space-bs\">" esc(c_msg) "</pre>" > fn

	if (nfiles > 0) {
		print "<div class=\"box mono\">" > fn
		print "<div><strong>" nfiles "</strong> file" (nfiles == 1 ? "" : "s") " changed, <span class=\"color-green\">+" tot_add "</span>, <span class=\"color-red\">-" tot_del "</span></div>" > fn
		for (k = 1; k <= nfiles; k++) {
			print "<div class=\"my\"><span>" f_status[k] "</span> <a href=\"#diff-" k "\">" esc(f_path[k]) "</a> <span class=\"muted\">(+" f_add[k] "/-" f_del[k] (f_bin[k] ? " bin" : "") ")</span></div>" > fn
		}
		print "</div>" > fn

		for (k = 1; k <= nfiles; k++) {
			print "<div id=\"diff-" k "\" class=\"diff-header flex justify-between\"><span>" f_status[k] " " esc(f_path[k]) "</span><span><span class=\"color-green\">+" f_add[k] "</span>, <span class=\"color-red\">-" f_del[k] "</span></span></div>" > fn
			if (f_bin[k]) {
				print "<div class=\"diff-block\"><span class=\"diff-line go\">binary file changed (diff omitted)</span></div>" > fn
			} else if (f_lines[k] != "") {
				print "<pre class=\"chroma diff-block\"><code>" f_lines[k] "</code></pre>" > fn
			} else {
				print "<div class=\"diff-block\"><span class=\"diff-line go\">(no text diff)</span></div>" > fn
			}
		}
		if (diff_truncated) {
			print "<div class=\"box text-sm\">diff output truncated at " max_diff " lines to keep this static page lightweight." > fn
			if (gh_url != "-" && gh_url != "") {
				print " view full diff on <a href=\"" esc(gh_url) "/commit/" c_sha "\" rel=\"noopener\">github</a>." > fn
			} else if (cb_url != "-" && cb_url != "") {
				print " view full diff on <a href=\"" esc(cb_url) "/commit/" c_sha "\" rel=\"noopener\">codeberg</a>." > fn
			}
			print "</div>" > fn
		}
	} else {
		print "<div class=\"box text-sm muted\">no file changes (empty or merge commit)</div>" > fn
	}

	print "</main>" > fn
	print footer_html > fn
	close(fn)
}

BEGIN {
	state = "idle"
	c_sha = ""
}

/^@@VOCTL_HDR@@\t/ {
	write_commit()
	line = $0
	sub(/^@@VOCTL_HDR@@\t/, "", line)
	split(line, hdr, "\t")
	c_sha = hdr[1]
	c_short = hdr[2]
	c_parents = hdr[3]
	c_author = hdr[4]
	c_date = hdr[5]
	c_refs = hdr[6]
	c_subj = hdr[7]
	c_email = hdr[8]
	c_rdate = hdr[9]
	c_msg = c_subj
	c_body = ""
	raw_diff = ""
	msg_started = 0
	nfiles = 0
	delete f_path; delete f_status; delete f_add; delete f_del; delete f_bin; delete f_lines
	cur_file = ""; cur_status = "M"; cur_add = 0; cur_del = 0; cur_bin = 0; cur_buf = ""
	diff_lines = 0
	diff_truncated = 0
	state = "msg"
	next
}

state == "msg" {
	if ($0 == "@@VOCTL_ENDMSG@@") {
		state = "diff"
		next
	}
	if ($0 != "" || msg_started) {
		if (!msg_started) {
			c_msg = c_msg "\n\n" $0
			c_body = $0
			msg_started = 1
		} else {
			c_msg = c_msg "\n" $0
			c_body = c_body "\n" $0
		}
	}
	next
}

state == "diff" {
	raw_diff = raw_diff $0 "\n"
	if ($0 ~ /^diff --git / || $0 ~ /^diff --cc / || $0 ~ /^diff --combined /) {
		flush_file_block()
		# Extract destination path
		p = $0
		if (p ~ /^diff --git /) {
			sub(/^diff --git a\/.* b\//, "", p)
		} else if (p ~ /^diff --cc /) {
			sub(/^diff --cc /, "", p)
		} else if (p ~ /^diff --combined /) {
			sub(/^diff --combined /, "", p)
		}
		cur_file = p
		cur_status = "M"
		cur_add = 0; cur_del = 0; cur_bin = 0; cur_buf = ""
		next
	}
	if (cur_file != "") {
		if ($0 ~ /^new file mode /) { cur_status = "A"; next }
		if ($0 ~ /^deleted file mode /) { cur_status = "D"; next }
		if ($0 ~ /^rename to /) { cur_status = "R"; cur_file = substr($0, 11); next }
		if ($0 ~ /^Binary files / || $0 ~ /^GIT binary patch/) { cur_bin = 1; next }
		if ($0 ~ /^index / || $0 ~ /^--- / || $0 ~ /^\+\+\+ / || $0 ~ /^old mode / || $0 ~ /^new mode / || $0 ~ /^similarity index / || $0 ~ /^rename from /) {
			next
		}
		if ($0 ~ /^\+/) {
			cur_add++
		} else if ($0 ~ /^-/) {
			cur_del++
		}
		if (diff_lines < max_diff) {
			diff_lines++
			cls = ""
			if ($0 ~ /^@@/) cls = "gu"
			else if ($0 ~ /^\+/) cls = "gi"
			else if ($0 ~ /^-/) cls = "gd"
			else if ($0 ~ /^\\/) cls = "go"
			cur_buf = cur_buf "<span class=\"diff-line " cls "\">" esc($0) "</span>\n"
		} else {
			diff_truncated = 1
		}
	}
	next
}

END {
	write_commit()
}
'

# ============================================================
# 2. Generate COMPLETE paginated commit log for EVERY branch
# ============================================================
git -C "$bare" for-each-ref --sort=-committerdate --format='%(refname:short)' refs/heads | while read -r br; do
	[ -z "$br" ] && continue
	sbr=$(sanitize_ref "$br")
	mkdir -p "$out/logs/$sbr"
	br_count=$(git -C "$bare" rev-list --count "$br")
	total_pages=$(( (br_count + LOG_PAGE_SIZE - 1) / LOG_PAGE_SIZE ))
	[ "$total_pages" -lt 1 ] && total_pages=1

	git -C "$bare" log --date-order --format='%H	%h	%an	%cs	%D	%s' "$br" \
	| awk -F'\t' \
		-v outdir="$out/logs/$sbr" \
		-v slug="$slug" \
		-v repo_name="$name" \
		-v site_name="$SITE_NAME" \
		-v br="$br" \
		-v sbr="$sbr" \
		-v def_sbr="$def_sbr" \
		-v gh_url="$gh_url" \
		-v cb_url="$cb_url" \
		-v page_size="$LOG_PAGE_SIZE" \
		-v total_commits="$br_count" \
		-v total_pages="$total_pages" \
		-v footer_html="$commit_ftr_html" \
	'
	function esc(s) {
		gsub(/&/, "\\&amp;", s)
		gsub(/</, "\\&lt;", s)
		gsub(/>/, "\\&gt;", s)
		gsub(/"/, "\\&quot;", s)
		return s
	}
	function page_file(p) {
		return (p == 1 ? "index.html" : "page-" p ".html")
	}
	function render_pager(p,    s, lo, hi, k) {
		s = "<div class=\"pagination\"><div>"
		if (p > 1) {
			s = s "<a href=\"/" slug "/logs/" sbr "/" page_file(1) "\">&laquo; first</a> &nbsp; "
			s = s "<a href=\"/" slug "/logs/" sbr "/" page_file(p - 1) "\">&lsaquo; prev</a>"
		} else {
			s = s "<span class=\"muted\">&laquo; first &nbsp; &lsaquo; prev</span>"
		}
		s = s "</div><div>page <span class=\"current\">" p "</span> of " total_pages " (" total_commits " commits)"
		if (total_pages > 1 && total_pages <= 12) {
			s = s " &middot; "
			for (k = 1; k <= total_pages; k++) {
				if (k > 1) s = s " "
				if (k == p) s = s "<span class=\"current\">" k "</span>"
				else s = s "<a href=\"/" slug "/logs/" sbr "/" page_file(k) "\">" k "</a>"
			}
		}
		s = s "</div><div>"
		if (p < total_pages) {
			s = s "<a href=\"/" slug "/logs/" sbr "/" page_file(p + 1) "\">next &rsaquo;</a> &nbsp; "
			s = s "<a href=\"/" slug "/logs/" sbr "/" page_file(total_pages) "\">last &raquo;</a>"
		} else {
			s = s "<span class=\"muted\">next &rsaquo; &nbsp; last &raquo;</span>"
		}
		s = s "</div></div>"
		return s
	}
	function open_page(p,    fn, cext, pager) {
		fn = outdir "/" page_file(p)
		cur_fn = fn
		cext = ""
		if (gh_url != "-" && gh_url != "") cext = cext "<a href=\"" esc(gh_url) "\" rel=\"noopener\">github</a>"
		if (cb_url != "-" && cb_url != "") cext = cext "<a href=\"" esc(cb_url) "\" rel=\"noopener\">codeberg</a>"
		pager = render_pager(p)
		print "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">" > fn
		print "<title>log - " esc(site_name) "/" esc(slug) "@" tolower(esc(br)) (p > 1 ? " (page " p ")" : "") "</title>" > fn
		print "<link rel=\"icon\" type=\"image/svg+xml\" href=\"/favicon.svg\"><link rel=\"stylesheet\" href=\"/main.css\"><link rel=\"stylesheet\" href=\"/syntax.css\"></head><body>" > fn
		print "<header id=\"header\"><div class=\"root-header-shell\"><div id=\"got_link\"><a class=\"brand\" href=\"/\">" esc(site_name) "<span class=\"brand-sub\">/src</span></a></div>" > fn
		print "<nav class=\"root-nav-tabs\"><a href=\"/\">index</a> <a href=\"/table/\">table</a> <a href=\"/commits/\">commits</a> <a href=\"/about/\">about</a></nav></div></header>" > fn
		print "<nav id=\"site_path\"><div id=\"site_link\"><a href=\"/\">" esc(site_name) "</a> / <a href=\"/" slug "/index.html\">" esc(tolower(repo_name)) "</a> / log</div></nav>" > fn
		print "<div class=\"navs_wrapper\"><nav class=\"navs\"><a href=\"/" slug "/index.html\">summary</a> <a href=\"/" slug "/tree/" def_sbr "/index.html\">tree</a> <a class=\"btn-active\" href=\"/" slug "/logs/" sbr "/index.html\">log</a> <a href=\"/" slug "/branches.html\">branches</a> <a href=\"/" slug "/tags.html\">tags</a>" cext "</nav></div>" > fn
		print "<main class=\"action-commits\"><div class=\"group-2\">" > fn
		print "<div class=\"box sticky flex items-center gap flex-wrap\" style=\"margin:0;\"><code>" esc(br) "</code><div><span class=\"font-bold\">" total_commits "</span> commits (complete history)</div></div>" > fn
		if (total_pages > 1) print pager > fn
		print "<div class=\"box summary-commit-box\">" > fn
	}
	function close_page(p) {
		print "</div>" > cur_fn
		if (total_pages > 1) print render_pager(p) > cur_fn
		print "</div></main>" > cur_fn
		print footer_html > cur_fn
		close(cur_fn)
	}
	BEGIN { cur_p = 0; in_p = 0 }
	{
		p = int((NR - 1) / page_size) + 1
		if (p != cur_p) {
			if (cur_p > 0) close_page(cur_p)
			cur_p = p
			open_page(cur_p)
		}
		sha = $1; short = $2; auth = $3; dt = $4; refs = $5; subj = $6
		print "<div class=\"summary-commit-row border-b\">" > cur_fn
		print "<div class=\"flex items-center gap mb text-sm flex-wrap\">" > cur_fn
		print "<a href=\"/" slug "/commits/" sha ".html\" class=\"mono\">" short "</a>" > cur_fn
		print "<span>" esc(auth) " &middot; " esc(dt) "</span>" > cur_fn
		if (refs != "") print "<code>" esc(refs) "</code>" > cur_fn
		print "</div>" > cur_fn
		print "<div class=\"summary-commit-msg\"><a href=\"/" slug "/commits/" sha ".html\">" esc(subj) "</a></div>" > cur_fn
		print "</div>" > cur_fn
	}
	END {
		if (cur_p > 0) close_page(cur_p)
	}
	'
done

# ============================================================
# 3. Generate branches.html & tags.html
# ============================================================
{
	render_header "branches - ${SITE_NAME}/${slug}" ""
	render_repo_top "$slug" "$name" "branches" "$def_sbr" "branches" "$gh_url" "$cb_url"
	printf '  <main class="action-branches">\n    <div class="box box-flush mt-0">\n'
	git -C "$bare" for-each-ref --sort=-committerdate \
		--format='%(refname:short)	%(objectname)	%(objectname:short)	%(authorname)	%(committerdate:short)	%(subject)' \
		refs/heads | while IFS=$(printf '\t') read -r bname bsha bshort bauth bdate bsubj; do
		[ -z "$bname" ] && continue
		bsbr=$(sanitize_ref "$bname")
		ebname=$(html_escape_str "$bname")
		ebauth=$(html_escape_str "$bauth")
		ebsubj=$(html_escape_str "$bsubj")
		_tag=""
		[ "$bname" = "$default_branch" ] && _tag=' <code>default</code>'
		_tree_link=""
		[ "$bname" = "$default_branch" ] && _tree_link=" <a href=\"/${slug}/tree/${bsbr}/index.html\">tree</a>"
		cat <<EOF
      <div class="flex justify-between items-center gap-2 py px tree-row border-b flex-wrap">
        <div><a class="font-bold mono" href="/${slug}/logs/${bsbr}/index.html">${ebname}</a>${_tag} <span class="muted text-sm">&mdash; ${ebsubj}</span></div>
        <div class="text-sm mono"><a href="/${slug}/commits/${bsha}.html">${bshort}</a> &middot; ${ebauth} &middot; ${bdate}${_tree_link} <a href="/${slug}/logs/${bsbr}/index.html">log</a></div>
      </div>
EOF
	done
	printf '    </div>\n  </main>\n'
	render_footer "$gen_at"
} > "$out/branches.html"

{
	render_header "tags - ${SITE_NAME}/${slug}" ""
	render_repo_top "$slug" "$name" "tags" "$def_sbr" "tags" "$gh_url" "$cb_url"
	printf '  <main class="action-tags">\n    <div class="box box-flush mt-0">\n'
	_tag_lines=$(git -C "$bare" for-each-ref --sort=-creatordate \
		--format='%(refname:short)	%(*objectname)	%(objectname)	%(creatordate:short)	%(taggername)	%(authorname)	%(subject)' \
		refs/tags)
	if [ -z "$_tag_lines" ]; then
		printf '      <div class="py px muted">no tags</div>\n'
	else
		printf '%s\n' "$_tag_lines" | while IFS=$(printf '\t') read -r tname tderef tsha tdate ttagger tauth tsubj; do
			[ -z "$tname" ] && continue
			_csha="$tderef"
			[ -z "$_csha" ] && _csha="$tsha"
			_short=$(printf '%s' "$_csha" | cut -c1-7)
			_who="$ttagger"
			[ -z "$_who" ] && _who="$tauth"
			cat <<EOF
      <div class="flex justify-between items-center gap-2 py px tree-row border-b flex-wrap">
        <div><code class="font-bold">$(html_escape_str "$tname")</code> <span class="muted text-sm">&mdash; $(html_escape_str "$tsubj")</span></div>
        <div class="text-sm mono"><a href="/${slug}/commits/${_csha}.html">${_short}</a> &middot; $(html_escape_str "$_who") &middot; ${tdate}</div>
      </div>
EOF
		done
	fi
	printf '    </div>\n  </main>\n'
	render_footer "$gen_at"
} > "$out/tags.html"

# ============================================================
# 4. Generate complete tree & source file pages for default branch
# ============================================================
tmp_tree=$(mktemp -d "${TMPDIR:-/tmp}/tree.XXXXXX")
trap 'rm -rf "$tmp_tree"' EXIT

# List all entries (blobs and trees) recursively
git -c core.quotepath=false -C "$bare" ls-tree -r -t -l "$default_branch" > "$tmp_tree/all_entries.txt"

# Group entries by parent directory
awk -v outdir="$tmp_tree/dirs" '
BEGIN {
	system("mkdir -p \"" outdir "\"")
}
{
	# format: <mode> <type> <sha> <size>\t<path>
	tab = index($0, "\t")
	if (tab == 0) next
	meta = substr($0, 1, tab - 1)
	path = substr($0, tab + 1)
	split(meta, m, " +")
	type = m[2]; sha = m[3]; sz = m[4]

	# find parent dir
	dir = "."
	base = path
	idx = 0
	for (i = length(path); i >= 1; i--) {
		if (substr(path, i, 1) == "/") { idx = i; break }
	}
	if (idx > 0) {
		dir = substr(path, 1, idx - 1)
		base = substr(path, idx + 1)
	}
	# map dir to numeric id
	if (!(dir in dir_id)) {
		nd++
		dir_id[dir] = nd
		dir_name[nd] = dir
		print nd "\t" dir >> (outdir "/index.tsv")
	}
	f = outdir "/d" dir_id[dir] ".tsv"
	print type "\t" base "\t" path "\t" sz "\t" sha >> f
}
' "$tmp_tree/all_entries.txt"

# Ensure root dir exists even if tree is empty
if [ ! -f "$tmp_tree/dirs/index.tsv" ]; then
	printf '1\t.\n' > "$tmp_tree/dirs/index.tsv"
	: > "$tmp_tree/dirs/d1.tsv"
fi

# Render each directory listing page
while IFS=$(printf '\t') read -r did dpath; do
	[ -z "$did" ] && continue
	if [ "$dpath" = "." ]; then
		page_path="$out/tree/${def_sbr}/index.html"
		bc_path="<code>$(html_escape_str "$default_branch")</code>"
		parent_link=""
	else
		mkdir -p "$out/tree/${def_sbr}/item/${dpath}"
		page_path="$out/tree/${def_sbr}/item/${dpath}/index.html"
		bc_path="<a class=\"mono\" href=\"/${slug}/tree/${def_sbr}/index.html\">$(html_escape_str "$default_branch")</a> / $(html_escape_str "$dpath")"
		_parent_dir=$(dirname -- "$dpath")
		if [ "$_parent_dir" = "." ]; then
			parent_link="/${slug}/tree/${def_sbr}/index.html"
		else
			parent_link="/${slug}/tree/${def_sbr}/item/$(url_encode_path "$_parent_dir")/index.html"
		fi
	fi

	{
		render_header "files - ${SITE_NAME}/${slug}@${default_branch}" ""
		render_repo_top "$slug" "$name" "tree" "$def_sbr" "tree" "$gh_url" "$cb_url"
		cat <<EOF
  <main class="action-code">
    <div class="box sticky flex items-center gap flex-wrap mt-0">
      <span>${bc_path}</span>
    </div>
EOF
		if [ "$dpath" = "." ] && [ "$plain_desc" != "-" ]; then
			printf '    <p>%s</p>\n' "$esc_desc"
		fi
		printf '    <div class="box box-flush">\n'
		if [ -n "$parent_link" ]; then
			printf '      <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <a href="%s">..</a></div><div class="tree-size"></div></div>\n' "$FOLDER_SVG" "$parent_link"
		fi
		# Sort trees before blobs, then alphabetically
		awk -F'\t' '{ print ($1=="tree" ? "0" : "1") "\t" $0 }' "$tmp_tree/dirs/d${did}.tsv" | sort -t"$(printf '\t')" -k1,1 -k3,3 | \
		while IFS=$(printf '\t') read -r _ord etype ebase epath esz esha; do
			[ -z "$ebase" ] && continue
			enc_path=$(url_encode_path "$epath")
			esc_base=$(html_escape_str "$ebase")
			if [ "$etype" = "tree" ]; then
				printf '      <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <a href="/%s/tree/%s/item/%s/index.html">%s</a></div><div class="tree-size"></div></div>\n' \
					"$FOLDER_SVG" "$slug" "$def_sbr" "$enc_path" "$esc_base"
			elif [ "$etype" = "commit" ]; then
				_ssha=$(printf '%s' "$esha" | cut -c1-7)
				printf '      <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <span class="mono">%s</span> <span class="muted text-sm">@ %s</span></div><div class="tree-size muted">submodule</div></div>\n' \
					"$FOLDER_SVG" "$esc_base" "$_ssha"
			else
				_sz_disp="${esz} B"
				if [ "$esz" != "-" ] && [ "$esz" -ge 1024 ] 2>/dev/null; then
					_sz_disp="$(( (esz + 512) / 1024 )) K"
				fi
				printf '      <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <a href="/%s/tree/%s/item/%s.html">%s</a></div><div class="tree-size">%s</div></div>\n' \
					"$FILE_SVG" "$slug" "$def_sbr" "$enc_path" "$esc_base" "$_sz_disp"
			fi
		done
		printf '    </div>\n  </main>\n'
		render_footer "$gen_at"
	} > "$page_path"
done < "$tmp_tree/dirs/index.tsv"

# Render blob pages for every file in default branch
grep '^[0-9]* blob ' "$tmp_tree/all_entries.txt" | while IFS= read -r line; do
	meta="${line%%	*}"
	fpath="${line#*	}"
	set -- $meta
	bsha="$3"
	bsz="$4"

	out_file="$out/tree/${def_sbr}/item/${fpath}.html"
	mkdir -p "$(dirname -- "$out_file")"
	raw_link=""
	if [ "$bsz" != "-" ] && [ "$bsz" -le 2097152 ] 2>/dev/null; then
		raw_file="$out/raw/${def_sbr}/${fpath}"
		mkdir -p "$(dirname -- "$raw_file")"
		git -C "$bare" cat-file -p "$bsha" > "$raw_file"
		raw_link="<a class=\"mono\" href=\"/${slug}/raw/${def_sbr}/$(url_encode_path "$fpath")\">raw</a> &middot; "
	fi
	esc_fpath=$(html_escape_str "$fpath")
	_parent_dir=$(dirname -- "$fpath")
	if [ "$_parent_dir" = "." ]; then
		_dir_url="/${slug}/tree/${def_sbr}/index.html"
	else
		_dir_url="/${slug}/tree/${def_sbr}/item/$(url_encode_path "$_parent_dir")/index.html"
	fi

	# Determine if binary or oversized
	_is_too_big=0
	if [ "$bsz" != "-" ] && [ "$bsz" -gt "$MAX_BLOB_BYTES" ] 2>/dev/null; then
		_is_too_big=1
	fi

	_is_bin=0
	if [ "$_is_too_big" -eq 0 ]; then
		# Check for NUL bytes in first 8KB (POSIX-safe: compare byte count with/without NUL)
		_head_bytes=$(git -C "$bare" cat-file -p "$bsha" | head -c 8192 | wc -c | tr -d ' ')
		_nonul_bytes=$(git -C "$bare" cat-file -p "$bsha" | head -c 8192 | LC_ALL=C tr -d '\000' | wc -c | tr -d ' ')
		if [ "$_head_bytes" != "$_nonul_bytes" ]; then
			_is_bin=1
		fi
	fi

	{
		render_header "${fpath} - ${SITE_NAME}/${slug}@${default_branch}" ""
		render_repo_top "$slug" "$name" "tree" "$def_sbr" "tree" "$gh_url" "$cb_url"
		cat <<EOF
  <main class="action-code">
    <div class="box sticky flex justify-between items-center gap flex-wrap mt-0">
      <div><a class="mono" href="/${slug}/tree/${def_sbr}/index.html">$(html_escape_str "$default_branch")</a> / <a class="mono" href="${_dir_url}">$(html_escape_str "$(basename -- "$_parent_dir")")</a> / <span class="mono font-bold">${esc_fpath}</span></div>
      <div class="text-sm mono">${raw_link}${bsz} bytes</div>
    </div>
EOF
		if [ "$_is_too_big" -eq 1 ]; then
			printf '    <div class="box text-sm muted">file exceeds inline display limit (%s bytes). view it on the forge.</div>\n' "$MAX_BLOB_BYTES"
		elif [ "$_is_bin" -eq 1 ]; then
			printf '    <div class="box text-sm muted">binary file (%s bytes).</div>\n' "$bsz"
		else
			printf '    <pre class="chroma code-view"><code>'
			_ext=""
			case "$fpath" in
				*.c|*.h|*.cc|*.cpp|*.hpp|*.hc|*.HC) _ext="c" ;;
				*.rs) _ext="rs" ;;
				*.nim|*.nims) _ext="nim" ;;
				*.py) _ext="py" ;;
				*.sh|*.bash|*.zsh|*.mk|*Makefile|*makefile) _ext="sh" ;;
			esac
			git -C "$bare" cat-file -p "$bsha" | awk -v lang="$_ext" '
			function esc(s) {
				gsub(/&/, "\\&amp;", s)
				gsub(/</, "\\&lt;", s)
				gsub(/>/, "\\&gt;", s)
				gsub(/"/, "\\&quot;", s)
				return s
			}
			function add_kw(str, arr,    a, n, i) {
				n = split(str, a, " ")
				for (i = 1; i <= n; i++) arr[a[i]] = 1
			}
			BEGIN {
				in_blk = 0
				if (lang == "c") {
					add_kw("auto break case const continue default do else enum extern for goto if inline register restrict return sizeof static struct switch typedef union volatile while _Alignas _Alignof _Atomic _Bool _Complex _Generic _Imaginary _Noreturn _Static_assert _Thread_local class public private protected template typename namespace using virtual override final new delete try catch throw noexcept nullptr true false", kw)
					add_kw("void char short int long float double signed unsigned size_t ssize_t int8_t int16_t int32_t int64_t uint8_t uint16_t uint32_t uint64_t uintptr_t bool FILE U0 U8 U16 U32 U64 I8 I16 I32 I64 F64", kt)
				} else if (lang == "rs") {
					add_kw("as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while", kw)
					add_kw("bool char str u8 u16 u32 u64 u128 usize i8 i16 i32 i64 i128 isize f32 f64 String Vec Option Result Box", kt)
				} else if (lang == "nim") {
					add_kw("addr and as asm bind block break case cast concept const continue converter defer discard distinct div do elif else end enum except export finally for from func if import in include interface is isnot iterator let macro method mixin mod nil not notin object of or out proc ptr raise ref return shl shr static template try tuple type using var when while xor yield true false", kw)
					add_kw("int int8 int16 int32 int64 uint uint8 uint16 uint32 uint64 float float32 float64 bool char string cstring pointer seq array openArray", kt)
				} else if (lang == "py") {
					add_kw("and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield", kw)
					add_kw("int float str bool list dict set tuple bytes object", kt)
				} else if (lang == "sh") {
					add_kw("if then else elif fi case esac for while until do done in function select time coproc return exit break continue local export readonly unset shift trap set", kw)
					add_kw("echo printf read test cd pwd ls rm cp mv mkdir awk sed grep sort cut tr wc cat head tail git make", kt)
				}
			}
			function hl(s,    n, i, c, c2, out, tok, q, j) {
				if (lang == "") return esc(s)
				n = length(s)
				out = ""
				i = 1
				if (in_blk) {
					j = index(s, "*/")
					if (j == 0) {
						return "<span class=\"c\">" esc(s) "</span>"
					}
					out = "<span class=\"c\">" esc(substr(s, 1, j + 1)) "</span>"
					in_blk = 0
					i = j + 2
				}
				if (lang == "c" && i == 1 && s ~ /^[[:space:]]*#/) {
					return "<span class=\"cp\">" esc(s) "</span>"
				}
				while (i <= n) {
					c = substr(s, i, 1)
					c2 = (i < n) ? substr(s, i, 2) : ""
					if ((lang == "c" || lang == "rs") && c2 == "//") {
						out = out "<span class=\"c\">" esc(substr(s, i)) "</span>"
						break
					}
					if ((lang == "c" || lang == "rs") && c2 == "/*") {
						j = index(substr(s, i + 2), "*/")
						if (j == 0) {
							out = out "<span class=\"c\">" esc(substr(s, i)) "</span>"
							in_blk = 1
							break
						}
						out = out "<span class=\"c\">" esc(substr(s, i, j + 3)) "</span>"
						i += j + 3
						continue
					}
					if ((lang == "py" || lang == "sh" || lang == "nim") && c == "#") {
						out = out "<span class=\"c\">" esc(substr(s, i)) "</span>"
						break
					}
					if (c == "\"" || (c == "\047" && lang != "rs")) {
						q = c
						j = i + 1
						while (j <= n) {
							if (substr(s, j, 1) == "\\") { j += 2; continue }
							if (substr(s, j, 1) == q) { j++; break }
							j++
						}
						out = out "<span class=\"s\">" esc(substr(s, i, j - i)) "</span>"
						i = j
						continue
					}
					if (c ~ /[A-Za-z_]/) {
						j = i + 1
						while (j <= n && substr(s, j, 1) ~ /[A-Za-z0-9_]/) j++
						tok = substr(s, i, j - i)
						if (tok in kw) out = out "<span class=\"k\">" esc(tok) "</span>"
						else if (tok in kt) out = out "<span class=\"kt\">" esc(tok) "</span>"
						else out = out esc(tok)
						i = j
						continue
					}
					if (c ~ /[0-9]/ && (i == 1 || substr(s, i - 1, 1) !~ /[A-Za-z0-9_]/)) {
						j = i + 1
						while (j <= n && substr(s, j, 1) ~ /[0-9A-Fa-fxXoObBuUiIfFlL_.]/) j++
						out = out "<span class=\"m\">" esc(substr(s, i, j - i)) "</span>"
						i = j
						continue
					}
					out = out esc(c)
					i++
				}
				return out
			}
			{
				printf "<span class=\"line\"><span class=\"ln\" id=\"%d\"><a class=\"lnlinks\" href=\"#%d\">%d</a></span><span class=\"cl\">%s</span></span>\n", NR, NR, NR, hl($0)
			}'
			printf '</code></pre>\n'
		fi
		printf '  </main>\n'
		render_footer "$gen_at"
	} > "$out_file"
done

# ============================================================
# 5. Generate summary index.html (with README.md rendered cleanly)
# ============================================================
readme_html=""
for _cand in README.md readme.md README.MD README README.txt readme.txt; do
	if git -C "$bare" cat-file -e "${default_branch}:${_cand}" 2>/dev/null; then
		_rpath="$_cand"
		if [ "$_cand" = "README" ] || [ "$_cand" = "README.txt" ] || [ "$_cand" = "readme.txt" ]; then
			readme_html="<pre>$(git -C "$bare" show "${default_branch}:${_cand}" | html_escape)</pre>"
		else
			# Minimal safe Markdown -> HTML converter in awk
			readme_html=$(git -C "$bare" show "${default_branch}:${_cand}" | awk '
			function esc(s) {
				gsub(/&/, "\\&amp;", s)
				gsub(/</, "\\&lt;", s)
				gsub(/>/, "\\&gt;", s)
				gsub(/"/, "\\&quot;", s)
				return s
			}
			function inline_fmt(s,    out, p, m, txt, url, code) {
				s = esc(s)
				# Remove simple HTML tags left escaped? Keep escaped for safety!
				# Markdown links [text](url)
				while (match(s, /\[[^]]+\]\((https?:\/\/[^) ]+)\)/)) {
					before = substr(s, 1, RSTART - 1)
					tok = substr(s, RSTART, RLENGTH)
					after = substr(s, RSTART + RLENGTH)
					sep = index(tok, "](")
					txt = substr(tok, 2, sep - 2)
					url = substr(tok, sep + 2, length(tok) - sep - 2)
					s = before "<a href=\"" url "\" rel=\"noopener\">" txt "</a>" after
				}
				# Inline code `...`
				while (match(s, /`[^`]+`/)) {
					before = substr(s, 1, RSTART - 1)
					code = substr(s, RSTART + 1, RLENGTH - 2)
					after = substr(s, RSTART + RLENGTH)
					s = before "<code>" code "</code>" after
				}
				return s
			}
			function close_list() {
				if (in_ul) { print "</ul>"; in_ul = 0 }
			}
			function close_p() {
				if (in_p) { print "</p>"; in_p = 0 }
			}
			BEGIN { in_code = 0; in_ul = 0; in_p = 0 }
			/^```/ {
				close_list(); close_p()
				if (!in_code) { print "<pre><code>"; in_code = 1 }
				else { print "</code></pre>"; in_code = 0 }
				next
			}
			in_code {
				print esc($0)
				next
			}
			/^[[:space:]]*$/ {
				close_list(); close_p()
				next
			}
			/^#{1,4}[[:space:]]+/ {
				close_list(); close_p()
				lvl = 0
				while (substr($0, lvl + 1, 1) == "#") lvl++
				txt = substr($0, lvl + 1)
				sub(/^[[:space:]]+/, "", txt)
				print "<h" lvl ">" inline_fmt(txt) "</h" lvl ">"
				next
			}
			/^[[:space:]]*[-*][[:space:]]+/ {
				close_p()
				if (!in_ul) { print "<ul>"; in_ul = 1 }
				txt = $0
				sub(/^[[:space:]]*[-*][[:space:]]+/, "", txt)
				print "<li>" inline_fmt(txt) "</li>"
				next
			}
			{
				close_list()
				if (!in_p) { print "<p>" inline_fmt($0); in_p = 1 }
				else { print inline_fmt($0) }
			}
			END {
				if (in_code) print "</code></pre>"
				close_list(); close_p()
			}')
		fi
		break
	fi
done

{
	render_header "${SITE_NAME}/${slug}" ""
	render_repo_top "$slug" "$name" "summary" "$def_sbr" "summary" "$gh_url" "$cb_url"
	cat <<EOF
  <main class="action-readme">
    <div class="box summary-meta-box">
      <div class="summary-meta-row border-b"><span class="summary-meta-key">name</span><span class="summary-meta-val">${SITE_NAME}/${esc_name}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">description</span><span class="summary-meta-val">${esc_desc}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">stars</span><span class="summary-meta-val mono">${stars_text}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">last change</span><span class="summary-meta-val mono">${last_change}</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">default branch</span><span class="summary-meta-val"><code>$(html_escape_str "$default_branch")</code></span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">commits</span><span class="summary-meta-val mono">${total_commits_def} (${total_commits_all} across all refs)</span></div>
      <div class="summary-meta-row border-b"><span class="summary-meta-key">forges</span><span class="summary-meta-val">${forge_html}</span></div>
      <div class="summary-meta-row"><span class="summary-meta-key">clone url</span><div class="summary-meta-clone">${clone_html}</div></div>
    </div>

    <div class="summary-briefs">
      <header class="subtitle"><h2>commit briefs</h2></header>
      <div class="box summary-commit-box">
EOF
	git -C "$bare" log -n "$SUMMARY_COMMITS" --format='%H	%h	%an	%cs	%D	%s' "$default_branch" | \
	while IFS=$(printf '\t') read -r csha cshort cauth cdate crefs csubj; do
		_ref_html=""
		[ -n "$crefs" ] && _ref_html=" <code>$(html_escape_str "$crefs")</code>"
		cat <<EOF
        <div class="summary-commit-row border-b">
          <div class="flex items-center gap mb text-sm flex-wrap">
            <a href="/${slug}/commits/${csha}.html" class="mono">${cshort}</a>
            <span>$(html_escape_str "$cauth") &middot; ${cdate}</span>${_ref_html}
          </div>
          <div class="summary-commit-msg"><a href="/${slug}/commits/${csha}.html">$(html_escape_str "$csubj")</a></div>
        </div>
EOF
	done
	cat <<EOF
        <div class="summary-commit-row text-sm">
          <a href="/${slug}/logs/${def_sbr}/index.html">all ${total_commits_def} commits</a>
        </div>
      </div>
    </div>

    <div class="summary-files">
      <header class="subtitle"><h2>files</h2></header>
      <div class="box box-flush">
EOF
	git -c core.quotepath=false -C "$bare" ls-tree -l "$default_branch" | awk -F'\t' '{
		split($1, m, " +"); print (m[2]=="tree" ? "0" : (m[2]=="commit" ? "0" : "1")) "\t" m[2] "\t" m[4] "\t" $2 "\t" m[3]
	}' | sort -t"$(printf '\t')" -k1,1 -k4,4 | while IFS=$(printf '\t') read -r _ord etype esz ebase esha; do
		[ -z "$ebase" ] && continue
		enc=$(url_encode_path "$ebase")
		esc_b=$(html_escape_str "$ebase")
		if [ "$etype" = "tree" ]; then
			printf '        <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <a href="/%s/tree/%s/item/%s/index.html">%s</a></div><div class="tree-size"></div></div>\n' \
				"$FOLDER_SVG" "$slug" "$def_sbr" "$enc" "$esc_b"
		elif [ "$etype" = "commit" ]; then
			_ssha=$(printf '%s' "$esha" | cut -c1-7)
			printf '        <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <span class="mono">%s</span> <span class="muted text-sm">@ %s</span></div><div class="tree-size muted">submodule</div></div>\n' \
				"$FOLDER_SVG" "$esc_b" "$_ssha"
		else
			_sz="${esz} B"
			if [ "$esz" != "-" ] && [ "$esz" -ge 1024 ] 2>/dev/null; then
				_sz="$(( (esz + 512) / 1024 )) K"
			fi
			printf '        <div class="flex justify-between items-center gap-2 py px tree-row border-b"><div class="flex-1 tree-path flex items-center gap">%s <a href="/%s/tree/%s/item/%s.html">%s</a></div><div class="tree-size">%s</div></div>\n' \
				"$FILE_SVG" "$slug" "$def_sbr" "$enc" "$esc_b" "$_sz"
		fi
	done
	printf '      </div>\n    </div>\n'

	if [ -n "$readme_html" ]; then
		cat <<EOF
    <div class="summary-readme">
      <header class="subtitle"><h2>readme</h2></header>
      <div class="box markdown-body">
${readme_html}
      </div>
    </div>
EOF
	fi

	printf '  </main>\n'
	render_footer "$gen_at"
} > "$out/index.html"
