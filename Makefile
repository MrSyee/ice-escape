GODOT ?= /Applications/Godot.app/Contents/MacOS/Godot
PREVIEW := build/release-preview

.PHONY: dev release import

dev: import
	"$(GODOT)" --path .

release: import
	@mkdir -p "$(PREVIEW)"
	@for item in .godot assets idea-demo scenes scripts sounds default_bus_layout.tres; do \
		ln -sfn "$(CURDIR)/$$item" "$(PREVIEW)/$$item" || exit 1; \
	done
	@sed 's/^config\/name="\(.*\)"$$/config\/name="\1 Preview"/' project.godot > "$(PREVIEW)/project.godot"
	"$(GODOT)" --path "$(PREVIEW)" -- --release-preview

import:
	@mkdir -p build
	@touch build/.gdignore
	@"$(GODOT)" --headless --path . --import --quiet
