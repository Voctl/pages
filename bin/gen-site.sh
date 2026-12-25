#!/bin/sh
# Generate the full static site:
#   /index.html         (Shrub two-column profile + ranked repository cards)
#   /table/index.html   (flat ranked repository table)
#   /commits/index.html (global recent commits feed)
#   /about/index.html   (bio, links, badges, mirroring note)
#   /<slug>/...         (complete static repo pages via bin/gen-repo.sh)
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
export ROOT_DIR
. "$ROOT_DIR/config.sh"
. "$ROOT_DIR/bin/lib.sh"

REPOS_TSV="$CACHE_DIR/repos.tsv"
if [ ! -f "$REPOS_TSV" ]; then
	echo "error: $REPOS_TSV not found; run bin/discover.sh first" >&2
	exit 1
fi

gen_at=$(date -u '+%Y-%m-%d %H:%M UTC')

mkdir -p "$PUBLIC_DIR/table" "$PUBLIC_DIR/commits" "$PUBLIC_DIR/about" "$CACHE_DIR/global_commits" "$CACHE_DIR/repo_stats" "$CACHE_DIR/stamps"
rm -rf "$PUBLIC_DIR/table" "$PUBLIC_DIR/commits" "$PUBLIC_DIR/about"
mkdir -p "$PUBLIC_DIR/table" "$PUBLIC_DIR/commits" "$PUBLIC_DIR/about"
rm -f "$PUBLIC_DIR/index.html" "$PUBLIC_DIR/404.html" "$PUBLIC_DIR/atom.xml"

# Copy static assets
cp -a "$STATIC_DIR/." "$PUBLIC_DIR/"

gen_sig=$(cat "$SCRIPT_DIR/gen-repo.sh" "$SCRIPT_DIR/lib.sh" "$ROOT_DIR/config.sh" | cksum | awk '{print $1 "-" $2}')

# Remove stale repo directories no longer in allowlist
for _d in "$PUBLIC_DIR"/*; do
	[ -d "$_d" ] || continue
	_bn=$(basename -- "$_d")
	case "$_bn" in
		table|commits|about|badges|fonts) continue ;;
	esac
	if ! is_in_list "$_bn" "$MIRROR_ALLOWLIST"; then
		rm -rf "$_d" "$CACHE_DIR/stamps/${_bn}.stamp" "$CACHE_DIR/global_commits/${_bn}.tsv" "$CACHE_DIR/repo_stats/${_bn}.tsv"
	fi
done

# Generate individual repository pages for all mirrored/local repos (incremental)
TAB=$(printf '\t')
repo_count=0
generated_count=0
fork_count=0
dup_count=0
total_stars=0

while IFS="$TAB" read -r slug name desc tstars gh_stars cb_stars gh_exists cb_exists gh_url cb_url gh_clone cb_clone default_branch is_fork mirror updated; do
	[ -z "$slug" ] && continue

	if [ "$mirror" = "1" ] && [ -d "$REPOS_DIR/${slug}.git" ]; then
		_refs=$(git -C "$REPOS_DIR/${slug}.git" show-ref 2>/dev/null | tr '\n' ';' || true)
		_stamp="${gen_sig}|${name}|${desc}|${tstars}|${gh_stars}|${cb_stars}|${gh_url}|${cb_url}|${default_branch}|${_refs}"
		_stamp_file="$CACHE_DIR/stamps/${slug}.stamp"
		if [ "${REBUILD_ALL:-0}" != "1" ] && [ -f "$_stamp_file" ] && [ "$(cat "$_stamp_file")" = "$_stamp" ] && \
		   [ -f "$PUBLIC_DIR/${slug}/index.html" ] && [ -f "$CACHE_DIR/global_commits/${slug}.tsv" ] && [ -f "$CACHE_DIR/repo_stats/${slug}.tsv" ]; then
			echo "[cached] $name (★$tstars = gh:$gh_stars + cb:$cb_stars)"
		else
			echo "[gen] $name (★$tstars = gh:$gh_stars + cb:$cb_stars)"
			sh "$SCRIPT_DIR/gen-repo.sh" \
				"$slug" "$name" "$desc" "$tstars" "$gh_stars" "$cb_stars" \
				"$gh_exists" "$cb_exists" "$gh_url" "$cb_url" "$gh_clone" "$cb_clone" \
				"$default_branch" "$is_fork" "$updated"
			printf '%s' "$_stamp" > "$_stamp_file"
		fi
		generated_count=$((generated_count + 1))
		repo_count=$((repo_count + 1))
		total_stars=$((total_stars + tstars))
		[ "$is_fork" = "1" ] && fork_count=$((fork_count + 1))
		[ "$gh_exists" = "1" ] && [ "$cb_exists" = "1" ] && dup_count=$((dup_count + 1))
	elif [ "${SHOW_ONLY_MIRRORED:-1}" != "1" ]; then
		repo_count=$((repo_count + 1))
		total_stars=$((total_stars + tstars))
		[ "$is_fork" = "1" ] && fork_count=$((fork_count + 1))
		[ "$gh_exists" = "1" ] && [ "$cb_exists" = "1" ] && dup_count=$((dup_count + 1))
	fi
done < "$REPOS_TSV"

if [ "${SHOW_ONLY_MIRRORED:-1}" = "1" ]; then
	site_stats="${generated_count} mirrored projects (${dup_count} on both forges) &middot; ${total_stars} combined stars"
	home_stats="${generated_count} mirrored projects &middot; ${dup_count} on both forges &middot; ★ ${total_stars} total"
	table_lead="all ${generated_count} mirrored projects ranked by combined star count (github + codeberg)."
else
	site_stats="${repo_count} repos (${generated_count} indexed with full history, ${dup_count} mirrored, ${fork_count} forks) &middot; ${total_stars} combined stars"
	home_stats="${repo_count} projects &middot; ${generated_count} mirrored w/ full history &middot; ${dup_count} on both forges &middot; ★ ${total_stars} total"
	table_lead="all ${repo_count} public repositories ranked by combined star count (github + codeberg)."
fi

# ============================================================
# 1. Homepage: Shrub two-column user layout (ranked by combined stars desc)
# ============================================================
{
	render_header "${SITE_TITLE}" "index"
	cat <<EOF
  <nav id="site_path">
    <div id="site_link">
      <a href="/">${SITE_NAME}</a>
    </div>
  </nav>
  <main class="action-user">
    <div class="user-layout">
      <section class="user-panel">
        <div class="box user-profile-box">
          <div class="user-profile-head">
            <img class="user-avatar-square" src="/profile.png" alt="${SITE_NAME}">
            <div class="user-profile-copy">
              <p class="repo-name">${SITE_NAME}</p>
              <div class="repo-desc">${SITE_DESC}</div>
              <div class="user-meta-row">
                <span>${SITE_LOCATION}</span>
                <span>${SITE_WORK}</span>
              </div>
            </div>
          </div>

          <section class="user-bio">
            <h1>denis gulmammadov</h1>
            <p>i am a 16-year-old software developer from azerbaijan working on systems programming, operating systems, programming languages, math and low-level software. mostly C, some rust and nim.</p>
            <p>i prefer simple designs, small tools that do one thing well, and understanding how things actually work beneath the abstractions.</p>
            <p>currently working on <a href="/kh9/">kh9 / khazar</a> (a 64-bit operating system from scratch) and small compilers, tools and math projects.</p>
            <p class="mono text-sm">/* less abstraction. more understanding. */</p>
            <ul class="user-links-list">
              <li>patches / contact: <a href="mailto:${SITE_EMAIL}">${SITE_EMAIL}</a></li>
              <li><a href="https://github.com/${GH_USER}" rel="noopener">github.com/${GH_USER}</a></li>
              <li><a href="https://codeberg.org/${CB_USER}" rel="noopener">codeberg.org/${CB_USER}</a></li>
              <li><a href="https://gitlab.com/denisgulmd" rel="noopener">gitlab.com/denisgulmd</a></li>
              <li><a href="/table/">table</a> &middot; <a href="/commits/">commits</a> &middot; <a href="/atom.xml">atom</a> &middot; <a href="/about/">about</a></li>
            </ul>
          </section>
        </div>
      </section>

      <section class="user-repos-column">
EOF
	while IFS="$TAB" read -r slug name desc tstars gh_stars cb_stars gh_exists cb_exists gh_url cb_url gh_clone cb_clone default_branch is_fork mirror updated; do
		[ -z "$slug" ] && continue
		esc_name=$(html_escape_str "$name")
		if [ "$desc" = "-" ] || [ -z "$desc" ]; then
			esc_desc='<span class="muted">-</span>'
		else
			esc_desc=$(html_escape_str "$desc")
		fi
		stars_text=$(format_stars_text "$tstars" "$gh_stars" "$cb_stars" "$gh_exists" "$cb_exists")
		def_sbr=$(sanitize_ref "$default_branch")
		[ -z "$def_sbr" ] && def_sbr="main"

		forge_nav=""
		if [ "$gh_exists" = "1" ] && [ "$gh_url" != "-" ]; then
			forge_nav="<a href=\"$(html_escape_str "$gh_url")\" rel=\"noopener\">github</a>"
		fi
		if [ "$cb_exists" = "1" ] && [ "$cb_url" != "-" ]; then
			if [ -n "$forge_nav" ]; then
				forge_nav="${forge_nav} | <a href=\"$(html_escape_str "$cb_url")\" rel=\"noopener\">codeberg</a>"
			else
				forge_nav="<a href=\"$(html_escape_str "$cb_url")\" rel=\"noopener\">codeberg</a>"
			fi
		fi

		if [ "$mirror" = "1" ] && [ -d "$PUBLIC_DIR/${slug}" ]; then
			cat <<EOF
        <div class="box home-card home-card-single">
          <div>
            <div class="repo-head">
              <p class="repo-name"><a href="/${slug}/">${SITE_NAME}/${esc_name}</a></p>
              <span class="repo-stars">${stars_text}</span>
            </div>
            <div class="repo-desc">${esc_desc}</div>
          </div>
          <nav class="repo-links">
            <span>
              <a href="/${slug}/">summary</a> |
              <a href="/${slug}/tree/${def_sbr}/index.html">tree</a> |
              <a href="/${slug}/logs/${def_sbr}/index.html">commits</a> |
              <a href="/${slug}/branches.html">branches</a> |
              <a href="/${slug}/tags.html">tags</a>
            </span>
            <span>${forge_nav}</span>
          </nav>
        </div>
EOF
		elif [ "${SHOW_ONLY_MIRRORED:-1}" != "1" ]; then
			# Non-mirrored project: link directly to forge while keeping it ranked by stars
			_primary_url="$gh_url"
			[ "$_primary_url" = "-" ] && _primary_url="$cb_url"
			_note="external only (not mirrored)"
			_tag=""
			[ "$is_fork" = "1" ] && _tag='<span class="repo-tag">fork</span>'
			cat <<EOF
        <div class="box home-card home-card-single">
          <div>
            <div class="repo-head">
              <p class="repo-name"><a href="$(html_escape_str "$_primary_url")" rel="noopener">${SITE_NAME}/${esc_name}</a>${_tag}</p>
              <span class="repo-stars">${stars_text}</span>
            </div>
            <div class="repo-desc">${esc_desc}</div>
          </div>
          <nav class="repo-links">
            <span class="muted">${_note}</span>
            <span>${forge_nav}</span>
          </nav>
        </div>
EOF
		fi
	done < "$REPOS_TSV"

	cat <<EOF
      </section>
    </div>
  </main>
EOF
	render_footer "$gen_at"
} > "$PUBLIC_DIR/index.html"

# ============================================================
# 2. Flat ranked table (/table/index.html)
# ============================================================
{
	render_header "table - ${SITE_TITLE}" "table"
	cat <<EOF
  <nav id="site_path">
    <div id="site_link"><a href="/">${SITE_NAME}</a> / table</div>
  </nav>
  <main class="action-index">
    <table class="index-table">
      <thead>
        <tr>
          <th>repository</th>
          <th>description</th>
          <th>stars</th>
          <th>forges</th>
          <th class="index-col-when">last change</th>
        </tr>
      </thead>
      <tbody>
EOF
	while IFS="$TAB" read -r slug name desc tstars gh_stars cb_stars gh_exists cb_exists gh_url cb_url gh_clone cb_clone default_branch is_fork mirror updated; do
		[ -z "$slug" ] && continue
		if [ "${SHOW_ONLY_MIRRORED:-1}" = "1" ] && { [ "$mirror" != "1" ] || [ ! -d "$PUBLIC_DIR/${slug}" ]; }; then
			continue
		fi
		esc_name=$(html_escape_str "$name")
		if [ "$desc" = "-" ] || [ -z "$desc" ]; then
			esc_desc='<span class="muted">-</span>'
		else
			esc_desc=$(html_escape_str "$desc")
		fi
		stars_text=$(format_stars_text "$tstars" "$gh_stars" "$cb_stars" "$gh_exists" "$cb_exists")
		_last="$updated"
		if [ -f "$CACHE_DIR/repo_stats/${slug}.tsv" ]; then
			_sdate=$(cut -f2 "$CACHE_DIR/repo_stats/${slug}.tsv")
			[ -n "$_sdate" ] && [ "$_sdate" != "-" ] && _last="$_sdate"
		fi
		_f=""
		[ "$gh_exists" = "1" ] && _f="<a href=\"$(html_escape_str "$gh_url")\" rel=\"noopener\">gh</a>"
		if [ "$cb_exists" = "1" ]; then
			[ -n "$_f" ] && _f="${_f} / "
			_f="${_f}<a href=\"$(html_escape_str "$cb_url")\" rel=\"noopener\">cb</a>"
		fi
		if [ "$mirror" = "1" ] && [ -d "$PUBLIC_DIR/${slug}" ]; then
			_nlink="<a href=\"/${slug}/\">${esc_name}</a>"
		else
			_pu="$gh_url"; [ "$_pu" = "-" ] && _pu="$cb_url"
			_tag_txt=""
			[ "$is_fork" = "1" ] && _tag_txt=" <span class=\"muted text-sm\">(fork)</span>"
			_nlink="<a href=\"$(html_escape_str "$_pu")\" rel=\"noopener\">${esc_name}</a>${_tag_txt}"
		fi
		cat <<EOF
        <tr>
          <td class="index-col-name">${_nlink}</td>
          <td class="index-col-desc">${esc_desc}</td>
          <td class="index-col-stars">${stars_text}</td>
          <td class="index-col-forges">${_f}</td>
          <td class="index-col-when">${_last}</td>
        </tr>
EOF
	done < "$REPOS_TSV"
	cat <<EOF
      </tbody>
    </table>
  </main>
EOF
	render_footer "$gen_at"
} > "$PUBLIC_DIR/table/index.html"

# ============================================================
# 3. Global recent commits (/commits/index.html)
# ============================================================
{
	render_header "commits - ${SITE_TITLE}" "commits"
	cat <<EOF
  <nav id="site_path">
    <div id="site_link"><a href="/">${SITE_NAME}</a> / commits</div>
  </nav>
  <main class="root-commits-shell">
    <p class="text-sm mt-0 mb"><a href="/atom.xml">atom.xml</a></p>
    <div class="box summary-commit-box">
EOF
	cat "$CACHE_DIR"/global_commits/*.tsv 2>/dev/null | sort -t"$TAB" -k1,1nr | head -n "$GLOBAL_COMMITS" | \
	while IFS="$TAB" read -r _ts cdate cslug cname csha cshort cauth csubj; do
		[ -z "$csha" ] && continue
		cat <<EOF
      <div class="summary-commit-row border-b">
        <div class="flex items-center gap mb text-sm flex-wrap">
          <a class="font-bold" href="/${cslug}/">${SITE_NAME}/$(html_escape_str "$cname")</a>
          <a class="mono" href="/${cslug}/commits/${csha}.html">${cshort}</a>
          <span>$(html_escape_str "$cauth") &middot; ${cdate}</span>
        </div>
        <div class="summary-commit-msg"><a href="/${cslug}/commits/${csha}.html">$(html_escape_str "$csubj")</a></div>
      </div>
EOF
	done
	cat <<EOF
    </div>
  </main>
EOF
	render_footer "$gen_at"
} > "$PUBLIC_DIR/commits/index.html"

# ============================================================
# 4. About page (/about/index.html)
# ============================================================
{
	render_header "about - ${SITE_TITLE}" "about"
	cat <<EOF
  <nav id="site_path">
    <div id="site_link"><a href="/">${SITE_NAME}</a> / about</div>
  </nav>
  <main class="action-index">
    <div class="box root-about-box">
      <h1>about</h1>
      <p>denis gulmammadov — systems programming, operating systems, compilers, and low-level C from azerbaijan.</p>
      <h2>links</h2>
      <ul>
        <li><a href="mailto:${SITE_EMAIL}">${SITE_EMAIL}</a> (patches / contact)</li>
        <li><a href="https://github.com/${GH_USER}" rel="noopener">github.com/${GH_USER}</a></li>
        <li><a href="https://codeberg.org/${CB_USER}" rel="noopener">codeberg.org/${CB_USER}</a></li>
        <li><a href="https://gitlab.com/denisgulmd" rel="noopener">gitlab.com/denisgulmd</a></li>
        <li><a href="/atom.xml">atom.xml</a></li>
      </ul>
      <h2>this site</h2>
      <p>static html/css generated with POSIX <code>sh</code>, <code>git</code>, <code>make</code>, <code>awk</code>, <code>curl</code>, and <code>jq</code>. zero javascript.</p>
      <p>mirrored projects (<code>${MIRROR_ALLOWLIST}</code>) keep full git history, branches, tags, and commit diffs, ranked by combined github + codeberg stars.</p>
      <div class="badges-row">
        <a href="https://www.openbsd.org/" rel="noopener"><img src="/badges/openbsd.gif" width="88" height="31" alt="OpenBSD"></a>
        <a href="https://www.freebsd.org/" rel="noopener"><img src="/badges/freebsd.gif" width="88" height="31" alt="FreeBSD"></a>
        <a href="https://www.netbsd.org/" rel="noopener"><img src="/badges/netbsd.gif" width="88" height="31" alt="NetBSD"></a>
        <a href="https://9front.org/" rel="noopener"><img src="/badges/9front.gif" width="88" height="31" alt="9front"></a>
        <a href="https://www.haiku-os.org/" rel="noopener"><img src="/badges/haiku-beos.gif" width="88" height="31" alt="Haiku / BeOS"></a>
        <a href="https://www.gnu.org/software/emacs/" rel="noopener"><img src="/badges/emacs.gif" width="88" height="31" alt="GNU Emacs"></a>
        <a href="https://riscv.org/" rel="noopener"><img src="/badges/riscv.gif" width="88" height="31" alt="RISC-V"></a>
        <a href="https://github.com/${GH_USER}" rel="noopener"><img src="/badges/github.gif" width="88" height="31" alt="GitHub"></a>
        <a href="https://gitlab.com/denisgulmd" rel="noopener"><img src="/badges/gitlab.gif" width="88" height="31" alt="GitLab"></a>
        <img src="/badges/anybrowser.gif" width="88" height="31" alt="Best viewed with any browser">
      </div>
    </div>
  </main>
EOF
	render_footer "$gen_at"
} > "$PUBLIC_DIR/about/index.html"

# ============================================================
# 5. 404 page (/404.html)
# ============================================================
{
	render_header "404 - ${SITE_TITLE}" ""
	cat <<EOF
  <nav id="site_path">
    <div id="site_link"><a href="/">${SITE_NAME}</a> / 404</div>
  </nav>
  <main class="action-index">
    <div class="box root-about-box">
      <h1>ENOENT (2)</h1>
      <p class="mono">open: no such file or directory.</p>
      <p>looks like that path does not exist on this tree. <a href="/"><code>cd /</code></a></p>
    </div>
  </main>
EOF
	render_footer "$gen_at"
} > "$PUBLIC_DIR/404.html"

# ============================================================
# 6. Atom feed (/atom.xml)
# ============================================================
feed_updated=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
{
	cat <<EOF
<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>${SITE_NAME} — commits</title>
  <subtitle>$(html_escape_str "$SITE_DESC")</subtitle>
  <id>${SITE_URL}/atom.xml</id>
  <link href="${SITE_URL}/atom.xml" rel="self" type="application/atom+xml"/>
  <link href="${SITE_URL}/" rel="alternate" type="text/html"/>
  <updated>${feed_updated}</updated>
  <author><name>${SITE_NAME}</name></author>
EOF
	cat "$CACHE_DIR"/global_commits/*.tsv 2>/dev/null | sort -t"$TAB" -k1,1nr | head -n 50 | \
	awk -F'\t' -v url="$SITE_URL" -v site="$SITE_NAME" '
	function esc(s) {
		gsub(/&/, "\\&amp;", s)
		gsub(/</, "\\&lt;", s)
		gsub(/>/, "\\&gt;", s)
		gsub(/"/, "\\&quot;", s)
		return s
	}
	{
		ts = $1 + 0
		cslug = $3; cname = $4; csha = $5; cshort = $6; cauth = $7; csubj = $8
		iso = strftime("%Y-%m-%dT%H:%M:%SZ", ts, 1)
		link = url "/" cslug "/commits/" csha ".html"
		print "  <entry>"
		print "    <title>[" esc(cname) " " cshort "] " esc(csubj) "</title>"
		print "    <id>" link "</id>"
		print "    <link href=\"" link "\" rel=\"alternate\" type=\"text/html\"/>"
		print "    <updated>" iso "</updated>"
		print "    <author><name>" esc(cauth) "</name></author>"
		print "    <summary type=\"text\">" esc(site "/" cname " (" cshort "): " csubj) "</summary>"
		print "  </entry>"
	}'
	printf '</feed>\n'
} > "$PUBLIC_DIR/atom.xml"

echo "site generated in $PUBLIC_DIR: $repo_count repos ($generated_count indexed, $dup_count mirrored, $fork_count forks), $total_stars combined stars"
