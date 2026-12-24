# ZMK buildroot — builds firmware for every keyboard submodule in Docker,
# using a single shared west workspace in ./build (zephyr + modules are
# downloaded once for all keyboards).
#
# Variables:
#   ZMK_REV=<tag|branch|sha>  override the ZMK revision pinned in the keyboard's
#                             config/west.yml (e.g. make ZMK_REV=main, ZMK_REV=v0.3.0)
#   PRISTINE=1                force a pristine build (required after switching ZMK_REV)
#   DOCKER=0                  run west natively instead of inside the build container
#   DOCKER_IMAGE=...          build container image
#   CMAKE_ARGS=...            extra cmake arguments appended to every build
#
# Firmware is copied to ./firmware/<artifact>.uf2

# Keep the literal override so Make cannot expand e.g. a dollar sign before validation.
override ZMK_REV := $(value ZMK_REV)
export ZMK_REV
DOCKER ?= 1
DOCKER_IMAGE ?= zmkfirmware/zmk-build-arm:stable
# Build workspace. Default is ./build; override via environment, e.g. the
# (gitignored) .envrc points it at ~/.unbacked so the heavy rebuildable
# workspace stays out of btrfs snapshots and backups. Inside the build
# container the directory is bind-mounted at /build.
BUILD_DIR ?= build
FIRMWARE_DIR ?= firmware
CMAKE_ARGS ?=
PRISTINE ?=
# Blobless clones: full history metadata, file contents fetched on demand.
# Cuts the first `west update` download several-fold; safe for switching ZMK_REV.
WEST_UPDATE_ARGS ?= --fetch-opt=--filter=blob:none

.DEFAULT_GOAL := all


##@ General


.PHONY: help
help: ## Display this help screen
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} \
		/^[a-zA-Z_0-9\-\\.%]+:.*?##/ { printf "  \033[36m%-33s\033[0m %s\n", $$1, $$2 } \
		/^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

.PHONY: all
all: mriya46-mx mriya46-choc revxlp42-choc ## Build all 17 firmware images (default)

# Every firmware target rewrites the same manifest and runs west update.
# Serialize even explicitly named targets, leaving compilation to west.
.NOTPARALLEL:

# ZMK <= v0.3.x is based on Zephyr 3.5 (hardware model v1); ZMK main is based
# on Zephyr 4.x (HWMv2 only). Several things differ between the two worlds.
ifneq ($(ZMK_REV),)
ifeq ($(filter v0.1% v0.2% v0.3%,$(ZMK_REV)),)
ZMK_MODERN := 1
endif
endif

ifeq ($(ZMK_MODERN),1)
# Zephyr 4.x renamed the XIAO boards; ZMK main extends them with a `zmk`
# variant that carries the ZMK defaults (USB/BLE, uf2 offsets, ...).
XIAO_BOARD := seeeduino_xiao/samd21g18a/zmk
XIAO_BLE_BOARD := xiao_ble/nrf52840/zmk
XIAO_RP2040_BOARD := xiao_rp2040/rp2040/zmk
else
XIAO_BOARD := seeeduino_xiao
XIAO_BLE_BOARD := seeeduino_xiao_ble
XIAO_RP2040_BOARD := seeeduino_xiao_rp2040
endif

ifeq ($(DOCKER),1)

# Re-invoke the same target inside the ZMK build container.
# Starts the docker daemon first if it is not running.
define zmk_build
	@if [ -n "$$ZMK_REV" ]; then \
		scripts/render-manifest.sh "$$ZMK_REV" < $(1)/config/west.yml > /dev/null; \
	fi
	@docker info >/dev/null 2>&1 || sudo systemctl start docker
	mkdir -p $(BUILD_DIR)
	docker run --rm \
		-v $(CURDIR):/work -v $(abspath $(BUILD_DIR)):/build -w /work \
		-e HOME=/tmp \
		--user $(shell id -u):$(shell id -g) \
		$(DOCKER_IMAGE) \
		make $@ DOCKER=0 BUILD_DIR=/build ZMK_REV="$$ZMK_REV" PRISTINE="$(PRISTINE)" CMAKE_ARGS="$(CMAKE_ARGS)" WEST_UPDATE_ARGS="$(WEST_UPDATE_ARGS)"
endef

else

# Load the same module as the standalone ZMK workflow. Mriya on Zephyr 4
# needs its separate HWMv2 root because both formats use the same board IDs.
hardware_args = $(if $(and $(ZMK_MODERN),$(filter mriya46-%,$(1))),-DBOARD_ROOT=$(CURDIR)/$(1)/hwmv2,-DZMK_EXTRA_MODULES=$(CURDIR)/$(1))

# $(call zmk_build,<keyboard-dir>,<artifact-name>,<board>[,<shield>[,<snippet>[,<extra-cmake-args>]]])
define zmk_build
	mkdir -p $(BUILD_DIR)/manifest $(FIRMWARE_DIR)
	@set -e; \
		tmp=$$(mktemp "$(BUILD_DIR)/manifest/west.yml.XXXXXX"); \
		trap 'rm -f "$$tmp"' EXIT; \
		scripts/render-manifest.sh "$$ZMK_REV" < $(1)/config/west.yml > "$$tmp"; \
		mv "$$tmp" "$(BUILD_DIR)/manifest/west.yml"
	git -C $(BUILD_DIR)/manifest init -q 2>/dev/null || true
	if [ ! -d $(BUILD_DIR)/.west ]; then cd $(BUILD_DIR) && west init -l manifest; fi
	cd $(BUILD_DIR) && west update $(WEST_UPDATE_ARGS)
	cd $(BUILD_DIR) && west zephyr-export
	rm -rf $(BUILD_DIR)/config_$(2)
	cp -a $(1)/config $(BUILD_DIR)/config_$(2)
	cd $(BUILD_DIR) && west build -s zmk/app -p $(if $(PRISTINE),always,auto) -d build_$(2) -b $(3) $(if $(5),-S $(5)) -- \
		-DZMK_CONFIG=$(abspath $(BUILD_DIR))/config_$(2) $(call hardware_args,$(1)) \
		$(if $(4),-DSHIELD="$(4)") $(CMAKE_ARGS) $(6)
	if [ -f $(BUILD_DIR)/build_$(2)/zephyr/zmk.uf2 ]; then \
		cp $(BUILD_DIR)/build_$(2)/zephyr/zmk.uf2 $(FIRMWARE_DIR)/$(2).uf2; \
	else \
		cp $(BUILD_DIR)/build_$(2)/zephyr/zmk.bin $(FIRMWARE_DIR)/$(2).bin; \
	fi
endef

endif


##@ Mriya46 MX


MRIYA46_MX_TARGETS := mriya46-mx-left mriya46-mx-right mriya46-mx-left-studio \
	mriya46-mx-settings-reset-left mriya46-mx-settings-reset-right

.PHONY: mriya46-mx $(MRIYA46_MX_TARGETS)

mriya46-mx: $(MRIYA46_MX_TARGETS) ## Build all five Mriya46 MX images

mriya46-mx-left: ## Build the left half
	$(call zmk_build,mriya46-mx,mriya46_mx_left,mriya_left)

mriya46-mx-right: ## Build the right half
	$(call zmk_build,mriya46-mx,mriya46_mx_right,mriya_right)

mriya46-mx-left-studio: ## Build the left half with ZMK Studio
	$(call zmk_build,mriya46-mx,mriya46_mx_left_studio,mriya_left,,studio-rpc-usb-uart,-DCONFIG_ZMK_STUDIO=y)

mriya46-mx-settings-reset-left: ## Build the settings reset image for the left half
	$(call zmk_build,mriya46-mx,mriya46_mx_left_settings_reset,mriya_left,settings_reset)

mriya46-mx-settings-reset-right: ## Build the settings reset image for the right half
	$(call zmk_build,mriya46-mx,mriya46_mx_right_settings_reset,mriya_right,settings_reset)


##@ Mriya46 Choc


MRIYA46_CHOC_TARGETS := mriya46-choc-left mriya46-choc-right mriya46-choc-left-studio \
	mriya46-choc-settings-reset-left mriya46-choc-settings-reset-right

.PHONY: mriya46-choc $(MRIYA46_CHOC_TARGETS)

mriya46-choc: $(MRIYA46_CHOC_TARGETS) ## Build all five Mriya46 Choc images

mriya46-choc-left: ## Build the left half
	$(call zmk_build,mriya46-choc,mriya46_choc_left,mriya_left)

mriya46-choc-right: ## Build the right half
	$(call zmk_build,mriya46-choc,mriya46_choc_right,mriya_right)

mriya46-choc-left-studio: ## Build the left half with ZMK Studio
	$(call zmk_build,mriya46-choc,mriya46_choc_left_studio,mriya_left,,studio-rpc-usb-uart,-DCONFIG_ZMK_STUDIO=y)

mriya46-choc-settings-reset-left: ## Build the settings reset image for the left half
	$(call zmk_build,mriya46-choc,mriya46_choc_left_settings_reset,mriya_left,settings_reset)

mriya46-choc-settings-reset-right: ## Build the settings reset image for the right half
	$(call zmk_build,mriya46-choc,mriya46_choc_right_settings_reset,mriya_right,settings_reset)


##@ RevXLP42 Choc


REVXLP42_CHOC_TARGETS := revxlp42-choc-xiao revxlp42-choc-xiao-ble revxlp42-choc-xiao-rp2040 \
	revxlp42-choc-xiao-studio revxlp42-choc-xiao-ble-studio revxlp42-choc-xiao-rp2040-studio \
	revxlp42-choc-settings-reset

.PHONY: revxlp42-choc $(REVXLP42_CHOC_TARGETS)

revxlp42-choc: $(REVXLP42_CHOC_TARGETS) ## Build all seven RevXLP images

revxlp42-choc-xiao: ## Build for XIAO SAMD21
	$(call zmk_build,revxlp42-choc,revxlp_xiao,$(XIAO_BOARD),revxlp)

revxlp42-choc-xiao-ble: ## Build for XIAO BLE
	$(call zmk_build,revxlp42-choc,revxlp_xiao_ble,$(XIAO_BLE_BOARD),revxlp)

revxlp42-choc-xiao-rp2040: ## Build for XIAO RP2040
	$(call zmk_build,revxlp42-choc,revxlp_xiao_rp2040,$(XIAO_RP2040_BOARD),revxlp)

revxlp42-choc-xiao-studio: ## Build for XIAO SAMD21 with ZMK Studio
	$(call zmk_build,revxlp42-choc,revxlp_xiao_studio,$(XIAO_BOARD),revxlp,studio-rpc-usb-uart,-DCONFIG_ZMK_STUDIO=y)

revxlp42-choc-xiao-ble-studio: ## Build for XIAO BLE with ZMK Studio
	$(call zmk_build,revxlp42-choc,revxlp_xiao_ble_studio,$(XIAO_BLE_BOARD),revxlp,studio-rpc-usb-uart,-DCONFIG_ZMK_STUDIO=y)

revxlp42-choc-xiao-rp2040-studio: ## Build for XIAO RP2040 with ZMK Studio
	$(call zmk_build,revxlp42-choc,revxlp_xiao_rp2040_studio,$(XIAO_RP2040_BOARD),revxlp,studio-rpc-usb-uart,-DCONFIG_ZMK_STUDIO=y)

revxlp42-choc-settings-reset: ## Build the XIAO BLE settings reset image
	$(call zmk_build,revxlp42-choc,revxlp_xiao_ble_settings_reset,$(XIAO_BLE_BOARD),settings_reset)


##@ Workspace


.PHONY: check-zmk-rev clean distclean

$(MRIYA46_MX_TARGETS) $(MRIYA46_CHOC_TARGETS) $(REVXLP42_CHOC_TARGETS): | check-zmk-rev

check-zmk-rev: ## Validate ZMK_REV without building
	@scripts/check-zmk-rev.sh "$$ZMK_REV"

clean: ## Remove build outputs and firmware, keeping the west workspace
	rm -rf $(BUILD_DIR)/build_* $(BUILD_DIR)/config_* $(FIRMWARE_DIR)

distclean: ## Remove the entire west workspace and firmware
	rm -rf $(BUILD_DIR) $(FIRMWARE_DIR)


##@ Flash


# $(call uf2_flash,<artifact>,<label-glob-pattern>)
# Waits for the UF2 bootloader drive to appear (double-tap reset), mounts it
# via udisksctl if needed and copies the firmware onto it.
define uf2_flash
	@f="$(FIRMWARE_DIR)/$(1).uf2"; [ -f "$$f" ] || { echo "no $$f - build it first"; exit 1; }; \
	echo "Waiting for UF2 bootloader drive ($(2)) - double-tap reset..."; \
	dev=""; \
	for i in $$(seq 60); do \
		for d in /dev/sd? /dev/sd??; do \
			[ -b "$$d" ] || continue; \
			label=$$(lsblk -no LABEL "$$d" 2>/dev/null | head -1); \
			case "$$label" in $(2)) dev="$$d"; break;; esac; \
		done; \
		[ -n "$$dev" ] && break; sleep 1; \
	done; \
	[ -n "$$dev" ] || { echo "bootloader drive not found"; exit 1; }; \
	mp=$$(lsblk -no MOUNTPOINT "$$dev" | head -1); \
	if [ -z "$$mp" ]; then udisksctl mount -b "$$dev" >/dev/null; mp=$$(lsblk -no MOUNTPOINT "$$dev" | head -1); fi; \
	[ -n "$$mp" ] || { echo "mount failed"; exit 1; }; \
	cp "$$f" "$$mp/" && sync && echo "Flashed $$f -> $$mp" || { echo "copy failed"; exit 1; }
endef

XIAO_LABELS := XIAO-SENSE|XIAO-BLE
MRIYA_LABELS := Mriya*|MRIYA46*

.PHONY: flash-revxlp flash-revxlp-studio \
	flash-mriya46-mx-left flash-mriya46-mx-right flash-mriya46-mx-left-studio \
	flash-mriya46-choc-left flash-mriya46-choc-right flash-mriya46-choc-left-studio

flash-revxlp: ## Flash the XIAO BLE image
	$(call uf2_flash,revxlp_xiao_ble,$(XIAO_LABELS))

flash-revxlp-studio: ## Flash the XIAO BLE Studio image
	$(call uf2_flash,revxlp_xiao_ble_studio,$(XIAO_LABELS))

flash-mriya46-mx-left: ## Flash the Mriya46 MX left half
	$(call uf2_flash,mriya46_mx_left,$(MRIYA_LABELS))

flash-mriya46-mx-right: ## Flash the Mriya46 MX right half
	$(call uf2_flash,mriya46_mx_right,$(MRIYA_LABELS))

flash-mriya46-mx-left-studio: ## Flash the Mriya46 MX left half with ZMK Studio
	$(call uf2_flash,mriya46_mx_left_studio,$(MRIYA_LABELS))

flash-mriya46-choc-left: ## Flash the Mriya46 Choc left half
	$(call uf2_flash,mriya46_choc_left,$(MRIYA_LABELS))

flash-mriya46-choc-right: ## Flash the Mriya46 Choc right half
	$(call uf2_flash,mriya46_choc_right,$(MRIYA_LABELS))

flash-mriya46-choc-left-studio: ## Flash the Mriya46 Choc left half with ZMK Studio
	$(call uf2_flash,mriya46_choc_left_studio,$(MRIYA_LABELS))


##@ Keymap Editor


.PHONY: editor editor.down
editor: ## Start the local Keymap Editor and print one URL per keyboard
	docker compose up --wait --wait-timeout 90 editor
	@address=$$(docker compose port editor 8080) || exit 1; \
	for keyboard in $(SUBMODULES); do \
		printf 'http://%s.localhost:%s/\n' "$$keyboard" "$${address##*:}"; \
	done

editor.down: ## Stop the editor and keep the downloaded web app
	docker compose down


##@ Publish


SUBMODULES := mriya46-mx mriya46-choc revxlp42-choc

.PHONY: push push-all
# Pass the message as data, including any shell quotes or Make syntax.
push push-all: override export MSG := $(value MSG)

push: ## Commit and push changed submodules with MSG
# If both goals were requested, run only the stricter one.
ifeq ($(filter push-all,$(MAKECMDGOALS)),)
	@scripts/push.sh push $(SUBMODULES)
endif

push-all: ## Also commit and push the updated submodule pointers with MSG
	@scripts/push.sh push-all $(SUBMODULES)


##@ Development


# Lint the umbrella repository and its scripts.
PRE_COMMIT_VERSION ?= 4.7
PRE_COMMIT ?= uvx pre-commit@$(PRE_COMMIT_VERSION)

.PHONY: lint
lint: lint.shellcheck lint.pre-commit ## Run ShellCheck and pre-commit

.PHONY: lint.shellcheck
lint.shellcheck: ## Check shell scripts
	shellcheck --format=gcc -s sh scripts/*.sh

.PHONY: lint.pre-commit
lint.pre-commit: ## Run pre-commit hooks on all tracked files
	$(PRE_COMMIT) run --all-files

.PHONY: test
test: ## Check builds and push safeguards without Docker or publishing
	@python3 scripts/test-build-matrix.py
	@scripts/test-zmk-rev.sh
	@scripts/test-push.sh
	@test "$$(awk '$$1 == "container:" {print $$2}' .github/workflows/build.yml)" = "$(DOCKER_IMAGE)" || \
		{ echo "Build workflow and DOCKER_IMAGE must use the same image" >&2; exit 1; }
	@for rev in '' main v0.3.0 feature/keymap 01a2b3c 0123456 null true; do \
		printf '%s\n' 'revision: pinned # zmk-revision' | scripts/render-manifest.sh "$$rev" | \
			python3 -c 'import sys, yaml; sys.exit(yaml.safe_load(sys.stdin)["revision"] != sys.argv[1])' \
			"$${rev:-pinned}" || { echo "Wrong manifest revision: $$rev" >&2; exit 1; }; \
	done
	@for rev in '-option' 'not a ref' 'bad..ref' 'a|b' 'a&b' 'a$$b'; do \
		if scripts/check-zmk-rev.sh "$$rev" 2>/dev/null; then exit 1; fi; \
	done
