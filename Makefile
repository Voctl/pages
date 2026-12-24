.POSIX:

SH = sh
PORT = 8000

all: build

discover:
	$(SH) bin/discover.sh

fetch: discover
	SYNC_LOCAL=1 PUSH_CODEBERG=0 $(SH) bin/mirror.sh

mirror: discover
	SYNC_LOCAL=1 PUSH_CODEBERG=1 $(SH) bin/mirror.sh

mirror-ci: discover
	@if [ -n "$$CODEBERG_TOKEN" ]; then \
		SYNC_LOCAL=1 PUSH_CODEBERG=1 $(SH) bin/mirror.sh; \
	else \
		echo "note: CODEBERG_TOKEN not set; skipping push mirror step"; \
		SYNC_LOCAL=1 PUSH_CODEBERG=0 $(SH) bin/mirror.sh; \
	fi

site:
	$(SH) bin/gen-site.sh

build: fetch site

rebuild: site

serve:
	@echo "serving public/ at http://127.0.0.1:$(PORT)/"
	@if command -v python3 >/dev/null 2>&1; then \
		python3 -m http.server $(PORT) --directory public; \
	else \
		echo "python3 not found; serve public/ with any static HTTP server" >&2; \
		exit 1; \
	fi

clean:
	rm -rf public cache

distclean: clean
	rm -rf repos

.PHONY: all discover fetch mirror mirror-ci site build rebuild serve clean distclean
