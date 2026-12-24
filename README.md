# zmk-buildroot

Umbrella repository for ZMK keyboard configs (git submodules).

## Keyboards

| Keyboard | Controller | Hardware | Build target | Regular UF2 in `firmware/` |
|---|---|---|---|---|
| Mriya46 MX, 46 keys, split | nRF52840, custom `mriya` board | Identified 2026-08-16 | `make mriya46-mx` | `mriya46_mx_left.uf2` and `mriya46_mx_right.uf2` |
| Mriya46 Choc, 46 keys, split | nRF52840, custom `mriya` board | Identified 2026-08-16 | `make mriya46-choc` | `mriya46_choc_left.uf2` and `mriya46_choc_right.uf2` |
| RevXLP42 Choc, 42 keys | Seeed XIAO nRF52840 Sense (XIAO BLE) | In use | `make revxlp42-choc-xiao-ble` | `revxlp_xiao_ble.uf2` |
| RevXLP42 Choc | Seeeduino XIAO, SAMD21G18A | Untested | `make revxlp42-choc-xiao` | `revxlp_xiao.uf2` |
| RevXLP42 Choc | XIAO RP2040 | Untested | `make revxlp42-choc-xiao-rp2040` | `revxlp_xiao_rp2040.uf2` |

Check `INFO_UF2.TXT` on the bootloader drive before choosing an image.
The bootloader details below were recorded on 2026-08-16.

- **Mriya46 MX and Choc** both report Board-ID `nRF52840-Mriya`, volume
  `Mriya`, Adafruit UF2 Bootloader `0.6.3` and SoftDevice `S140 6.1.1`.
  Check the switches and side separately. Both models and both halves
  share the same volume label.
- **RevXLP42 Choc** uses Board-ID `Seeed_XIAO_nRF52840_Sense`, volume
  `XIAO-SENSE`, UF2 Bootloader `0.6.2-12-g459adc9-dirty` and SoftDevice
  `S140 7.3.0`. Use the XIAO BLE target for this controller.
  The tested unit has 2 MiB of external QSPI flash matching the Puya
  P25Q16H (JEDEC ID `85 60 15`). See the
  [RevXLP flash measurements](https://github.com/grinderz/revxlp-zmk-config/tree/revxlp42-choc#xiao-ble-external-flash)
  before using this target on another board.

The bootloader and SoftDevice versions do not identify the installed ZMK
revision. All firmware variants built successfully. On 2026-12-24, we
flashed Studio `v0.3.0` with the P25Q16H fix on the RevXLP XIAO BLE
and verified the application bytes against the UF2. Linux detected a
USB keyboard and one CDC ACM port both before and after the fix. After
reset, Linux also detected Bluetooth HID. We have yet to test key presses,
the Studio connection, QSPI access from ZMK and the other firmware
variants on hardware.

`make revxlp42-choc` builds all RevXLP variants and `make all` builds all
keyboards.

For Mriya46, append `-left`, `-right`, `-left-studio`, `-settings-reset-left` or
`-settings-reset-right` to a keyboard target to build a single image. For
RevXLP, append `-studio` to the controller target for Studio support.
`make revxlp42-choc-settings-reset` targets the XIAO BLE only.

## Keymaps

| Submodule and branch | Keymap on the branch |
|---|---|
| `mriya46-mx` | [config/mriya.keymap](https://github.com/grinderz/mriya-zmk-config/blob/mriya46-mx/config/mriya.keymap) |
| `mriya46-choc` | [config/mriya.keymap](https://github.com/grinderz/mriya-zmk-config/blob/mriya46-choc/config/mriya.keymap) |
| `revxlp42-choc` | [config/revxlp.keymap](https://github.com/grinderz/revxlp-zmk-config/blob/revxlp42-choc/config/revxlp.keymap) |

The links follow the branches. For the exact bindings in a local build,
read the keymap in the checked-out submodule. Its `config/` directory
also contains the west manifest and keymap-editor JSON. Board and shield
definitions live under `boards/` at the submodule root. Mriya uses
`hwmv2/boards/` on ZMK `main`. The RevXLP XIAO BLE flash overlay stays in
`config/` so it also applies to the `settings_reset` build.
`build.yaml` describes the targets built by the submodule's own workflow.

### Local Keymap Editor

Start Docker, then run `make editor` from the parent repository. Open the
address for your keyboard in Chromium or Chrome. Each address keeps its
own file permissions and recent files. This matters because both Mriyas
use the same filename. The address does not restrict which file you pick.

| Default address | Import Keymaps | Custom metadata |
|---|---|---|
| [Mriya46 MX](http://mriya46-mx.localhost:8765/) | `mriya46-mx/config/mriya.keymap` | `mriya46-mx/config/mriya.json` |
| [Mriya46 Choc](http://mriya46-choc.localhost:8765/) | `mriya46-choc/config/mriya.keymap` | `mriya46-choc/config/mriya.json` |
| [RevXLP42 Choc](http://revxlp42-choc.localhost:8765/) | `revxlp42-choc/config/revxlp.keymap` | `revxlp42-choc/config/revxlp.json` |

1. Choose **File System → Import Keymaps** and pick the keymap in the table.
2. Click **Identify keyboard → Custom...**. Under **Custom metadata**,
   select **File** and load the matching JSON. Click **Confirm → Continue**.
3. Select the imported keymap in the toolbar. On later visits, select
   the saved entry and grant file access again if the browser asks.
4. Edit a binding, click **Apply**, then **Save changes**. The browser
   writes directly to the selected file. Review the diff before building.
   The editor can also reformat whitespace.

```sh
git -C mriya46-mx diff -- config/mriya.keymap
make mriya46-mx
make editor.down
```

Docker Compose serves the [published Keymap Editor](https://github.com/nickcoutsos/keymap-editor/tree/pages)
on loopback. The short-lived `editor-cache` service runs as root to write
the Docker volume. It downloads the pinned archive on first use and
verifies its SHA256 before extraction. It exits before nginx starts.
Nginx runs as the `nginx` user with read-only access to the cache. Both
services drop all Linux capabilities and have read-only root filesystems.
Neither service mounts the keyboard directories.

File System mode needs no GitHub account and makes no commits. The local
site blocks external API calls. The author is [retiring the hosted GitHub integration](https://github.com/nickcoutsos/keymap-editor/wiki/Discontinuing-GitHub-Integration).

Use `make editor EDITOR_PORT=8766` if the default port is busy. Changing
the port creates a new browser origin, so import the files again there.

### Layers

These diagrams show the 42 shared positions at the submodule revisions
recorded in the parent commit. To see the exact revisions, run
`git ls-tree HEAD -- mriya46-mx mriya46-choc revxlp42-choc`.
Mriya46 has four additional unused keys at the outer ends of the top row
and the thumb row. Studio edits can override the compiled layout.

- `..` falls through to the next active layer below. `--` does nothing.
  A single dot and an underscore are literal punctuation.
- `C/Spc` means hold Ctrl or tap Space. `A`, `C` and `G` before a slash
  stand for Alt, Ctrl and GUI. A trailing `*` marks a sticky modifier.
- Hold the right layer thumb key (L1) for Symbol or the left one (L2)
  for Extend. Key names in the instructions refer to positions on Base.

Most outer keys pass through on Symbol, Extend and Number. This keeps
the base modifiers available for `Ctrl+arrow`, `Alt+H/J/K/L` and
`GUI+digit`. The right edge of the home row on Symbol is an exception.
Control disables the outer columns to prevent accidental input.

#### Base

Ctrl is available under either pinky and the left thumb. Alt is under
the left pinky and right thumb, GUI under the left pinky and left thumb,
and Shift under the right thumb. Symbol, Extend and Number offer sticky
modifiers when a thumb is busy holding a layer key.

Tap `C/Spc` for Space or hold it for Ctrl. The mod-taps use `tap-preferred`
and a 200 ms tapping term. With `require-prior-idle-ms = 125`, a mod-tap
pressed less than 125 ms after a non-modifier key immediately registers
as a tap, even if held. This prevents accidental modifiers during fast typing.

```text
A/Esc  Q      W      E      R      T        Y      U      I      O      P      Bspc
C/Caps A      S      D      F      G        H      J      K      L      '      [
GUI    Z      X      C      V      B        N      M      ,      .      ;      C/Tab
                     L2     C/Spc  G/Ent    A/`    Shift  L1
```

#### Symbol (L1)

Hold L1 for mirrored brackets. The right edge of the home row types a
double quote on the key that sends `[` on Base. For Shift+minus, hold L1,
tap the J position for sticky Shift and then tap the A position.
For Sway's `$mod+Shift+minus` shortcut, hold left GUI with L1 and use
the same J then A sequence. This moves the focused window to the scratchpad.

```text
..     <      [      {      (      ~        ^      )      }      ]      >      ..
..     -      *      =      _      $        #      Shift* Ctrl*  Alt*   GUI*   "
..     +      |      @      /      %        :      \      &      ?      !      ..
                     L3     ..     ..       ..     ..     ..
```

#### Extend (L2)

Hold L2 for arrows on H J K L and navigation keys directly above them.
The dedicated Esc, Tab and Backspace keys can repeat while held.
The media and brightness keys match the companion Sway `XF86*` bindings.

```text
..     Mute   Play   Vol-   Vol+   Bri+     Home   PgDn   PgUp   End    --     ..
..     GUI*   Alt*   Ctrl*  Shift* Bri-     Left   Down   Up     Right  Bspc   ..
..     Esc    Prev   Next   Tab    Repeat   Repeat --     --     --     Del    ..
                     ..     ..     ..       ..     ..     L3
```

#### Number (L3)

Hold L1 and L2 in either order. Odd digits are on the left and even
digits on the right. This puts odd workspace numbers under the left hand,
matching the companion Sway configuration on a two-monitor setup.
F1 through F10 sit below their digits, with F10 under zero. The right
thumb can still hold Shift. The right home row has `. , - :` for IP
addresses, versions, dates and times.

```text
..     7      5      3      1      9        8      0      2      4      6      ..
..     GUI*   Alt*   Ctrl*  Shift* F11      F12    .      ,      -      :      ..
..     F7     F5     F3     F1     F9       F8     F10    F2     F4     F6     ..
                     ..     ..     L4       ..     ..     ..
```

#### Control (L4)

While holding Number, also hold the `G/Ent` thumb key. The three-key
chord makes accidental resets and bond clearing less likely. On Bluetooth builds,
A S D F G select profiles 0–4. `Clear` clears the current Bluetooth bond.
`Boot` enters the bootloader, `Reset` reboots the controller and `Studio`
unlocks ZMK Studio on a Studio build. On regular builds the Studio keys do
nothing. Wired-only builds also ignore the Bluetooth keys. These positions
never fall through to Number.

```text
--     Clear  --     --     --     Boot     Boot   --     --     --     Clear  --
--     BT0    BT1    BT2    BT3    BT4      BT4    BT3    BT2    BT1    BT0    --
--     Studio --     --     --     Reset    Reset  --     --     --     Studio --
                     --     --     --       --     --     --
```

### Host shortcuts

The companion dotfiles use these bindings with the shared keymap.

- In Sway, tapping Caps toggles the XKB layout (`grp:caps_toggle`). In the
  Russian layout, `[` types `х` and the grave key on the right thumb types `ё`.
  `$mod+grave` opens the drop-down terminal. `$mod+comma` and `$mod+period`
  select the previous and next workspaces on the output. `$mod+Tab` switches
  back to the last workspace.
- In Zellij, the grave key toggles locked mode. `Alt+=` and `Alt+;` resize
  the pane because `+` and `-` share a finger with Alt on this layout.

## Building

Run `make help` to list the targets by keyboard and task. Running `make`
without arguments builds all 17 images, just like `make all`.

The root `Makefile` builds all keyboards in Docker
(`zmkfirmware/zmk-build-arm:stable`). A shared west workspace in `./build`
reuses Zephyr and module downloads across keyboards. Each target rewrites
the manifest and runs `west update`, so Make runs targets one at a time
even with `-j`. Wait for one Make invocation to finish before starting
another in the same workspace.

```sh
git submodule update --init
make all                          # every keyboard, every target
make mriya46-mx                   # one keyboard (all its targets)
make mriya46-mx-left              # a single target
make revxlp42-choc-xiao-ble-studio
make ZMK_REV=main PRISTINE=1 all  # against ZMK main instead of the pinned tag
make ZMK_REV="$revision" PRISTINE=1 revxlp42-choc  # set revision to a commit SHA first
```

The docker daemon is started automatically if it is not running (via sudo).
Each submodule pins a ZMK revision in `config/west.yml` on the line marked
`# zmk-revision`. `ZMK_REV` overrides that revision for a single build.
Make checks the override syntax before starting Docker or writing to the
workspace. A nonempty override requires exactly one `revision:` line with
the `# zmk-revision` marker in the selected keyboard's manifest. A missing
or duplicate marker stops the build and leaves the previous workspace
manifest intact. With no override, the manifest is copied unchanged.
The keyboard submodules stay on their checked-out revisions.
Use `PRISTINE=1` whenever you switch revisions or after moving board files.

Each keyboard registers its boards or shield in `zephyr/module.yml`.
Make passes the keyboard directory through `ZMK_EXTRA_MODULES`, as the
standalone ZMK workflow does. For Mriya on Zephyr 4.x, Make sets
`BOARD_ROOT` to the separate `hwmv2` directory so only one definition of
each half is visible. Keymaps and the west manifest stay in `config/`.

Make selects the board layout from the spelling of `ZMK_REV`. An empty
value or a revision starting with `v0.1`, `v0.2` or `v0.3` selects the legacy
boards. All other values, including `main` and commit SHAs, select HWMv2.
For an older release, use its tag (for example `v0.3.0`). A SHA pointing
to that same release would select the wrong boards.

On the SAMD21 XIAO, matrix row D4 uses PA08, which lacks a regular
external interrupt. Both the stable and main board configurations enable
`CONFIG_ZMK_KSCAN_MATRIX_POLLING` so scanning continues after the first read.

## Publishing submodule changes

`make push MSG="..."` checks out each submodule's branch from
`.gitmodules` before checking for tracked changes. Even a clean submodule
can move to a different commit if HEAD was detached. If the working tree
and index are clean after checkout, the target skips the commit and push.
Otherwise it commits the changes and pushes the branch, including any
earlier local commits.

Both targets check all three submodules for untracked files before
switching branches and stop on inspection errors. Stage new files you
intend to publish and ignore only local files. Otherwise `git add -u`
would record a renamed file's deletion and miss its replacement.

`make push-all MSG="..."` also commits and pushes the updated submodule
pointers in the parent. It checks two more conditions before switching
branches.

- The parent must have no untracked files or staged changes outside the
  selected submodule pointers. Commit parent changes such as new scripts
  separately. Unstaged edits to tracked parent files stay in the working
  tree. Check the parent branch for earlier commits before pushing.
- Each submodule's HEAD must match the configured branch and its current
  tip on `origin`. The check needs network access. If the branch is ahead,
  review and publish those commits yourself first. If it is behind, update
  the clean branch as shown in the remote build example below.

The target verifies each newly pushed commit on `origin` before recording
the pointers. Pushes to separate repositories are independent. If one fails,
earlier successful pushes remain on the remote.

## CI

`.github/workflows/build.yml` builds all keyboards in the ZMK build container
on every push, pull request and manual run. It uploads the firmware artifacts.
For manual runs, `workflow_dispatch` accepts a `zmk_rev` input to build against
a tag, branch or commit. Leave it empty to use the pinned revision. CI accepts
Git refs containing letters, digits and `._+/-` and checks the value before
calling Make. Each submodule also has its own workflow based on ZMK's
`build-user-config.yml`.

`.github/workflows/ci.yml` runs the following checks on pull requests and
pushes to `main`.

- `docker compose config --quiet` validates the local editor configuration.
- `uv run --with pyyaml make test` checks revision overrides, rejected
  manifests and target ordering under `make -j` without building firmware.
  With submodules initialized, it compares each keyboard and the full
  Make build against the checked-out `build.yaml` files, including artifact
  names, boards, shields, snippets and CMake arguments for the pinned
  revision. It checks which module or board root Make passes to west for
  both the pinned revision and `main`. For both halves of each Mriya, it
  looks for the pinned revision's defconfig and the board name in HWMv2
  metadata for `main`. Local shield overlays must sit next to `Kconfig.shield`.
  The tests also check the CI image tag and exercise both push targets
  with a Git stub.
  With PyYAML installed, `make test` works directly.
- `make lint` runs `make lint.shellcheck` on `scripts/*.sh` and
  `make lint.pre-commit` for YAML, actionlint, Gitleaks and Renovate checks.
  Locally, install ShellCheck and uv. CI verifies the SHA256 checksum of the
  ShellCheck archive before extracting it.

On weekends, Renovate updates workflow actions, pre-commit and its hooks,
the editor's nginx image and the ShellCheck version together with its
checksum. It also opens one PR per keyboard to move the submodule to the
head of its branch. The build workflow tests each PR.

To update Keymap Editor itself, review the upstream `pages` commit and
update `revision` and the archive's `sha256` together in `scripts/editor.sh`.
Run `make editor.down` followed by `make editor` to load the new version.
After switching to the verified site, the installer removes old revisions
and abandoned downloads. A failed download or checksum check leaves the
previous cache intact and stops startup. Check `docker compose logs editor-cache`
before teardown. To reuse the previous version, restore its revision and
checksum and run `make editor` again.

## Notes

- The `mriya` board exists in two formats: `boards/arm/mriya` (legacy,
  for ZMK v0.x / Zephyr 3.5) and `hwmv2/boards/mriya` (for ZMK main /
  Zephyr 4.x). The Makefile picks the right one based on `ZMK_REV`.
- ZMK Studio: flash a `*_studio` build and connect over USB; unlock with the
  `&studio_unlock` binding in the selected keymap.

## FAQ

**Where is the keymap declared? Is it shared between stable and main?**
In one place per keyboard: `config/<kb>.keymap` in the submodule. It is used
by both pinned and override builds via
`ZMK_CONFIG`, overriding the board/shield default. The physical layout is also
single-sourced (`boards/arm/mriya/mriya-layouts.dtsi`; the HWMv2 board
includes it). Only the board definition itself exists twice (legacy + HWMv2),
because the Zephyr 3.5 and 4.x board formats are incompatible — when changing
pins, edit both.

**What does Keymap Editor build?**
[Keymap Editor](https://nickcoutsos.github.io/keymap-editor/) edits keymaps.
After a [local save](#local-keymap-editor), build directly from the working
tree with `make mriya46-mx` or `make ZMK_REV=main PRISTINE=1 mriya46-mx`.
The physical layout comes from `config/<kb>.json`.

Pushing the keymap to the submodule's branch on GitHub triggers its own
workflow (`build-user-config.yml@v0.3`), which builds every entry in
`build.yaml` against the pinned stable ZMK.

**How do I build a remote edit locally, including against main?**
Only use this procedure for changes already pushed to GitHub. With a
clean submodule, check out the latest commit on its configured branch.
This changes the local submodule checkout for the build.

```sh
git submodule update --init --remote -- mriya46-mx
make mriya46-mx                              # pinned stable
make ZMK_REV=main PRISTINE=1 mriya46-mx      # same keymap on ZMK main
```

The default `--remote` checkout leaves HEAD detached and can leave the
local branch behind. Before making edits for publication, switch to the
configured branch and fast-forward it in a clean submodule.

```sh
git -C mriya46-mx switch mriya46-mx
git -C mriya46-mx pull --ff-only origin mriya46-mx
```

For a build-only checkout, return to the commit recorded in the parent
repository with `git submodule update -- mriya46-mx`.

**What is the ZMK Studio workflow?**
Flash a `*_studio` firmware (for splits — the central/left half; the other
half stays on the regular build), connect over USB, open [zmk.studio](https://zmk.studio)
(Chrome/WebSerial or the desktop app) and use the `&studio_unlock` binding
in the selected keymap. Edits apply instantly. For custom builds, include
both `CONFIG_ZMK_STUDIO=y` and the `studio-rpc-usb-uart` snippet. It sets
`ZMK_BEHAVIORS_KEEP_ALL` before Kconfig runs. Without that flag these
keymaps disable the unlock keys.

- On nRF52840, saved edits survive reboots and reflashing the same Studio
  image. Regular images use the compiled keymap and ignore saved edits.
  Reinstalling the matching Studio image should restore them if the settings
  partition is intact. This switch has yet to be tested on hardware.
- SAMD21 Studio builds on `v0.3.0` and `main` (`603bc3c7`) have no persistent
  settings backend (`CONFIG_SETTINGS_NONE=y`). Edits are lost on reboot.
- RP2040 Studio builds on `v0.3.0` and `main` (`603bc3c7`) enable NVS
  (`CONFIG_SETTINGS_NVS=y`). Persistence across reboots has yet to be
  tested on hardware.

Studio does not write back to `config/<kb>.keymap`, so the repo and the
device can diverge. Pick one source of truth (Studio or keymap-editor/git).
To drop Studio edits, use "Restore Stock Settings" in Studio. Where available,
flashing the matching `*_settings_reset` firmware also clears BLE bonds.
Studio edits bindings and layers. Edit combos, macros and behavior parameters
in the keymap file.

**Is anything cached between builds?**
Yes. The shared west workspace lives in `./build` (zephyr + modules,
downloaded once for all keyboards, blobless clones), and compilation is
incremental per build directory (`build/build_<artifact>`). `make clean`
removes build directories and firmware but keeps the workspace; `make
distclean` removes everything. Switching `ZMK_REV` refetches only the new
revision — always pass `PRISTINE=1` when you switch.

**Which firmware file do I flash, and how?**
Everything lands in `./firmware/`. Naming: `<kb>_<half/board>[_studio].uf2`,
e.g. `mriya46_mx_left_studio.uf2` or `revxlp_xiao_ble.uf2`.

1. Double-tap reset or use the `&bootloader` key on a supported controller.
   Mount the UF2 drive if it does not mount automatically.
2. Copy the matching UF2 file onto the mounted drive. The board reboots
   automatically.
3. For splits repeat for the other half (`*_right.uf2`; the `*_studio` build
   goes on the central/left half only).

On Linux, check the mount point with `lsblk -o NAME,LABEL,MOUNTPOINTS`.
Run only the command for the connected board and half. These examples
assume the drive is mounted under `/run/media/$USER/`.

| Connected board | Copy the regular image |
|---|---|
| Mriya46 MX left | `cp firmware/mriya46_mx_left.uf2 "/run/media/$USER/Mriya/"` |
| Mriya46 MX right | `cp firmware/mriya46_mx_right.uf2 "/run/media/$USER/Mriya/"` |
| Mriya46 Choc left | `cp firmware/mriya46_choc_left.uf2 "/run/media/$USER/Mriya/"` |
| Mriya46 Choc right | `cp firmware/mriya46_choc_right.uf2 "/run/media/$USER/Mriya/"` |
| RevXLP XIAO BLE Sense | `cp firmware/revxlp_xiao_ble.uf2 "/run/media/$USER/XIAO-SENSE/"` |
| RevXLP SAMD21 (untested) | `cp firmware/revxlp_xiao.uf2 "/run/media/$USER/Arduino/"` |
| RevXLP RP2040 (untested) | `cp firmware/revxlp_xiao_rp2040.uf2 "/run/media/$USER/RPI-RP2/"` |

Linux copy helpers include `make flash-mriya46-mx-left`,
`make flash-mriya46-choc-right` and `make flash-revxlp`. Build the image first.
Each helper waits for a matching drive and uses `udisksctl` if needed.
Connect one board in bootloader mode at a time. Both halves can have
the same volume label. The RevXLP helper is for XIAO BLE only.

On the tested XIAO Sense, the UF2 drive disconnected during `fsync` and
Linux logged an I/O error. Both the diagnostic and Studio images then
booted. If this happens, check the USB disconnect and reconnect sequence
in `journalctl -k` and confirm that the expected application starts before
retrying the copy.

**In what order do I flash wireless split halves?**
The central half of Mriya46 is the **left** one (`ZMK_SPLIT_ROLE_CENTRAL` on
`mriya_left`; the `_studio` build is also left). The order itself does not
matter — what matters is that **both halves run the same build**:

1. `*_right.uf2` → right half (peripheral)
2. `*_left.uf2` (or `*_left_studio.uf2`) → left half (central)
3. Power both on — they pair; connect the left half over USB when you need a
   cable or ZMK Studio. Never rely on the peripheral over USB — it only talks
   to the central over BLE.

If the halves still fail to pair, a settings reset clears BLE bonds and
stored keymap edits. Flash the matching `*_left_settings_reset.uf2` and
`*_right_settings_reset.uf2` files to their respective halves. Wait about
10 seconds, reflash both regular images and power the halves on together
next to each other. Pair the central half with the host again.

**How do I tell what is flashed from the host?**
Use `dmesg` or `lsusb` to check the USB ID `1d50:615e` and the product
name from `CONFIG_ZMK_KEYBOARD_NAME` (e.g. `Mriya46-MX`). The nRF52840
uses full-speed USB. Different builds can report the same ID and name.

Studio uses a CDC ACM serial port (`/dev/ttyACM*` on Linux). The table
shows the number of ports in the compiled application USB descriptors.

| Keyboard | ZMK | Regular | Studio |
|---|---|---:|---:|
| Mriya46 MX and Choc, left half | `v0.3.0` and `main` (`603bc3c7`) | 0 | 1 |
| RevXLP XIAO BLE | `v0.3.0` | 0 | 1 |
| RevXLP XIAO BLE | `main` (`603bc3c7`) | 1 | 2 |
| RevXLP SAMD21 and RP2040 | `v0.3.0` and `main` (`603bc3c7`) | 0 | 1 |

On XIAO BLE with the tested `main` revision, Zephyr exposes its own console
even in the regular build. An ACM port alone cannot identify Studio.
Confirm the connection in [ZMK Studio](https://zmk.studio). If the selected
port is the console, try the other one. Record the submodule commit,
effective ZMK revision and UF2 when flashing to track the exact firmware.
