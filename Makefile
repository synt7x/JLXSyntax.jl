UPSTREAM ?= master
BRANCH ?= jlx
PATCHES ?= patches
REMOTE ?= origin

PATCH ?= JLX.patch

.PHONY: all gen sync patch publish

all: sync patch

# Sync from the Julia Repository
# Run this before making any changes to the codebase
sync:
	@echo Fetching upstream changes...
	jj git fetch --remote $(REMOTE)

# Apply the patch to the codebase
# Should be run after sync to apply the changes to the codebase
patch:
	@echo Applying patch...
	jj new "$(UPSTREAM)@$(REMOTE)"
	jj bookmark set $(BRANCH) --allow-backwards -r @
	git apply $(PATCH)

# Generate a patch from your changes to the codebase
# You do not need to create a commit for this,
# just make your changes and run this command to generate a patch file
gen:
	@echo Generating patch...
	jj diff --git -r "$(UPSTREAM)@$(REMOTE)..@" > $(PATCH)
	@echo Generated: $(PATCH)

# Clean up the codebase and reset to the upstream state
clean:
	@echo Cleaning up...
	jj new "$(UPSTREAM)@$(REMOTE)"