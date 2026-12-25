# Shared POSIX shell helpers

html_escape() {
	awk 'BEGIN { RS = "\0"; ORS = "" }
	{
		gsub(/&/, "\\&amp;")
		gsub(/</, "\\&lt;")
		gsub(/>/, "\\&gt;")
		gsub(/"/, "\\&quot;")
		print
	}'
}

html_escape_str() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

url_encode_path() {
	LC_ALL=C awk -v s="$1" 'BEGIN {
		for (i = 0; i < 256; i++) ord[sprintf("%c", i)] = i
		len = length(s)
		out = ""
		for (i = 1; i <= len; i++) {
			c = substr(s, i, 1)
			if (c ~ /^[A-Za-z0-9._~\/-]$/) {
				out = out c
			} else {
				out = out sprintf("%%%02X", ord[c])
			}
		}
		print out
	}'
}

sanitize_ref() {
	# Convert branch/tag names like development/memory-safe to safe directory names
	printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '-' | sed 's/-\{2,\}/-/g; s/^-//; s/-$//'
}

slugify() {
	printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9._-' '-' | sed 's/-\{2,\}/-/g; s/^\.*//; s/^-//; s/-$//'
}

is_in_list() {
	_needle=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
	_list="$2"
	for _item in $_list; do
		_il=$(printf '%s' "$_item" | tr '[:upper:]' '[:lower:]')
		if [ "$_needle" = "$_il" ]; then
			return 0
		fi
	done
	return 1
}

render_header() {
	# args: title active_tab
	_title=$(html_escape_str "$1")
	_active="$2"
	_c_idx=""
	_c_tbl=""
	_c_com=""
	_c_abt=""
	case "$_active" in
		index) _c_idx=' class="btn-active"' ;;
		table) _c_tbl=' class="btn-active"' ;;
		commits) _c_com=' class="btn-active"' ;;
		about) _c_abt=' class="btn-active"' ;;
	esac
	cat <<EOF
<!doctype html>
<!--
   (\(\
  ( -.-)   glenda says: less abstraction, more understanding.
  o_(")(")
-->
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${_title}</title>
  <link rel="icon" type="image/svg+xml" href="/favicon.svg">
  <link rel="alternate" type="application/atom+xml" title="${SITE_NAME} commits" href="/atom.xml">
  <link rel="stylesheet" href="/main.css">
  <link rel="stylesheet" href="/syntax.css">
</head>
<body>
  <header id="header">
    <div class="root-header-shell">
      <div id="got_link">
        <a class="brand" href="/">${SITE_NAME}<span class="brand-sub">/src</span></a>
      </div>
      <nav class="root-nav-tabs">
        <a${_c_idx} href="/">index</a>
        |
        <a${_c_tbl} href="/table/">table</a>
        |
        <a${_c_com} href="/commits/">commits</a>
        |
        <a${_c_abt} href="/about/">about</a>
      </nav>
    </div>
  </header>
EOF
}

render_footer() {
	_gen_at="${1:-$(date -u '+%Y-%m-%d %H:%M UTC')}"
	_extra="${2:-}"
	cat <<EOF
  <footer id="site_owner_wrapper">
    <p id="site_owner">${SITE_FOOTER}</p>
EOF
	if [ -n "$_extra" ]; then
		printf '    <p id="site_owner" class="muted">%s</p>\n' "$_extra"
	fi
	cat <<EOF
    <p id="site_owner" class="muted">updated ${_gen_at}</p>
    <p class="glenda-wrap"><a class="glenda-link" href="https://9p.io/plan9/glenda.html" title="glenda, the plan 9 bunny" rel="noopener"><img class="glenda-egg" src="/glenda.jpg" alt="glenda"></a><a class="pi-egg" href="/humans.txt" title="π">&pi;</a></p>
  </footer>
</body>
</html>
EOF
}

render_repo_top() {
	# args: slug name section default_safe_branch active_nav gh_url cb_url
	_slug="$1"
	_name=$(html_escape_str "$2")
	_section="$3"
	_def_sbr="$4"
	_active="$5"
	_gh_url="$6"
	_cb_url="$7"

	_a_sum=""
	_a_tree=""
	_a_log=""
	_a_br=""
	_a_tag=""
	case "$_active" in
		summary) _a_sum=' class="btn-active"' ;;
		tree) _a_tree=' class="btn-active"' ;;
		log) _a_log=' class="btn-active"' ;;
		branches) _a_br=' class="btn-active"' ;;
		tags) _a_tag=' class="btn-active"' ;;
	esac

	_forge_links=""
	if [ "$_gh_url" != "-" ] && [ -n "$_gh_url" ]; then
		_forge_links="${_forge_links} | <a href=\"$(html_escape_str "$_gh_url")\" rel=\"noopener\">github</a>"
	fi
	if [ "$_cb_url" != "-" ] && [ -n "$_cb_url" ]; then
		_forge_links="${_forge_links} | <a href=\"$(html_escape_str "$_cb_url")\" rel=\"noopener\">codeberg</a>"
	fi

	cat <<EOF
  <nav id="site_path">
    <div id="site_link">
      <a href="/">${SITE_NAME}</a>
      /
      <a href="/${_slug}/index.html">${_name}</a>
      / ${_section}
    </div>
  </nav>
  <div class="navs_wrapper">
    <nav class="navs">
      <a${_a_sum} href="/${_slug}/index.html">summary</a>
      |
      <a${_a_tree} href="/${_slug}/tree/${_def_sbr}/index.html">tree</a>
      |
      <a${_a_log} href="/${_slug}/logs/${_def_sbr}/index.html">log</a>
      |
      <a${_a_br} href="/${_slug}/branches.html">branches</a>
      |
      <a${_a_tag} href="/${_slug}/tags.html">tags</a>
      |
      <a href="/${_slug}/atom.xml">atom</a>${_forge_links}
    </nav>
  </div>
EOF
}

format_stars_text() {
	# args: total gh_stars cb_stars gh_exists cb_exists
	_tot="$1"
	_ghs="$2"
	_cbs="$3"
	_ghe="$4"
	_cbe="$5"
	if [ "$_ghe" = "1" ] && [ "$_cbe" = "1" ]; then
		printf '%s (%s+%s)' "$_tot" "$_ghs" "$_cbs"
	elif [ "$_ghe" = "1" ]; then
		printf '%s (gh)' "$_tot"
	else
		printf '%s (cb)' "$_tot"
	fi
}

FOLDER_SVG='<svg class="tree-icon" xmlns="http://www.w3.org/2000/svg" fill="currentColor" height="15" width="15" viewBox="0 0 512 512" aria-hidden="true"><path d="M0 96C0 60.7 28.7 32 64 32H196.1c19.1 0 37.4 7.6 50.9 21.1L289.9 96H448c35.3 0 64 28.7 64 64V416c0 35.3-28.7 64-64 64H64c-35.3 0-64-28.7-64-64V96zM64 80c-8.8 0-16 7.2-16 16V416c0 8.8 7.2 16 16 16H448c8.8 0 16-7.2 16-16V160c0-8.8-7.2-16-16-16H286.6c-10.6 0-20.8-4.2-28.3-11.7L213.1 87c-4.5-4.5-10.6-7-17-7H64z"/></svg>'
FILE_SVG='<svg class="tree-icon" xmlns="http://www.w3.org/2000/svg" fill="currentColor" height="15" width="15" viewBox="0 0 384 512" aria-hidden="true"><path d="M320 464c8.8 0 16-7.2 16-16V160H256c-17.7 0-32-14.3-32-32V48H64c-8.8 0-16 7.2-16 16V448c0 8.8 7.2 16 16 16H320zM0 64C0 28.7 28.7 0 64 0H229.5c17 0 33.3 6.7 45.3 18.7l90.5 90.5c12 12 18.7 28.3 18.7 45.3V448c0 35.3-28.7 64-64 64H64c-35.3 0-64-28.7-64-64V64z"/></svg>'
