.PHONY: test syntax package clean

LUA ?= lua5.1
PLUGIN := shine_baby_shine.koplugin
VERSION ?= dev

test: syntax
	$(LUA) tests/run.lua
	$(LUA) tests/smoke_main.lua

syntax:
	@for file in $(PLUGIN)/*.lua tests/*.lua; do \
		$(LUA) -e "assert(loadfile('$$file'))" || exit 1; \
	done

package: clean
	mkdir -p dist
	zip -qr "dist/shine_baby_shine-$(VERSION).zip" $(PLUGIN) \
		-x '*/.*' -x '*/tests/*'

clean:
	rm -rf dist
