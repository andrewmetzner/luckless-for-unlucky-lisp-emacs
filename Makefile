##
## unluckylisp build
##
## Targets:
##   make all           - static + catswithsicp + site + blog
##   make static        - sync CSS / images / favicon -> out/
##   make catswithsicp  - generate catswithsicp page from images
##   make site          - export pages/ .org files -> out/ (via site-export.el)
##   make blog          - run gikoru (posts/ -> out/blog/) via gikoru.el
##   make publish       - git add/commit/push out/ to github
##   make clean         - remove out/ (leaves sources intact)
##

V2 := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

.PHONY: all static catswithsicp site blog publish clean

all: static catswithsicp site blog

## Copy static assets into out/
static:
	@printf "  static\n"
	@mkdir -p $(V2)/out/css $(V2)/out/image
	@rsync -a $(V2)/static/css/       $(V2)/out/css/
	@rsync -a $(V2)/static/image/     $(V2)/out/image/
	@rsync -a $(V2)/static/favicon.png $(V2)/out/
	@printf "  done\n"

## Auto-build catswithsicp from images in pages/catswithsicp/image/
catswithsicp:
	@printf "  catswithsicp\n"
	@cd $(V2) && emacs --batch -l site-export.el \
	    --eval "(site-export-catswithsicp)"
	@printf "  done\n"

## Export all main site pages
site:
	@printf "  site\n"
	@cd $(V2) && emacs --batch -l site-export.el \
	    --eval "(site-export)"
	@printf "  done\n"

## Build blog (gikoru: posts/ → out/blog/)
blog:
	@printf "  blog\n"
	@cd $(V2) && emacs --batch -l gikoru.el \
	    --eval "(gikoru)"
	@printf "  done\n"

## Commit and push out/ to GitHub (unluckylisp-luckless)
publish:
	@printf "  publish\n"
	@cd $(V2)/out && git add -A && \
	  git diff --cached --quiet || \
	  git commit -m "rebuild $$(date +%Y-%m-%d)" && \
	  git push
	@printf "  done\n"

## Remove generated output but preserve out/.git
clean:
	@printf "  clean  %s/out/\n" "$(V2)"
	@find $(V2)/out -mindepth 1 -not -path '$(V2)/out/.git*' -delete 2>/dev/null || true
	@printf "  done\n"
