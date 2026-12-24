"""Check the pinned ZMK build matrices and board discovery on both revisions."""

import re
import subprocess
from collections import Counter
from pathlib import Path

import yaml

FIELDS = ("artifact-name", "board", "shield", "snippet", "cmake-args")

# Expand the real target graph with a recorder in place of west or Docker.
# Keep the pinned revision here. ZMK main uses different board identifiers.
PROBE = """
define zmk_build
$(info image|$(1)|$(2)|$(3)|$(4)|$(5)|$(strip $(6)))
endef
"""


def targets(keyboard):
    output = subprocess.check_output(
        [
            "make",
            "-sn",
            "--no-print-directory",
            "-f",
            "Makefile",
            "-f",
            "-",
            "ZMK_REV=",
            "DOCKER=0",
            "CMAKE_ARGS=",
            keyboard,
        ],
        input=PROBE,
        text=True,
    )
    return Counter(
        tuple(line.split("|")[1:])
        for line in output.splitlines()
        if line.startswith("image|")
    )


def check(keyboard, expected):
    actual = targets(keyboard)
    if actual != expected:
        raise SystemExit(
            f"{keyboard} build matrix mismatch ({', '.join(FIELDS)})\n"
            f"Missing from Make: {list((expected - actual).elements())}\n"
            f"Extra in Make: {list((actual - expected).elements())}"
        )


def check_mriya_boards(root, entries):
    # Zephyr 4 discovers boards by name in board.yml, regardless of folder name.
    names = set()
    for path in (root / "hwmv2/boards").rglob("board.yml"):
        try:
            data = yaml.safe_load(path.read_bytes())
        except (OSError, yaml.YAMLError) as error:
            raise SystemExit(f"Invalid {path}: {error}") from error
        if not isinstance(data, dict) or ("board" in data) == ("boards" in data):
            raise SystemExit(f"{path}: expected either board or boards")
        boards = data.get("boards", [data.get("board")])
        if not isinstance(boards, list) or not all(isinstance(b, dict) for b in boards):
            raise SystemExit(f"{path}: invalid board definitions")
        names.update(b["name"] for b in boards if isinstance(b.get("name"), str))

    for board in sorted({entry["board"] for entry in entries}):
        pattern = f"boards/*/*/{board}_defconfig"
        if not any(path.is_file() for path in root.glob(pattern)):
            raise SystemExit(f"{root.name} (pinned): missing {pattern}")
        if board not in names:
            raise SystemExit(f"{root.name} (main): missing {board} in hwmv2/boards/**/board.yml")


def check_shields(root, entries):
    # ZMK supplies settings_reset. Local shields need both files side by side.
    shields = {entry["shield"] for entry in entries if "shield" in entry}
    for shield in sorted(shields - {"settings_reset"}):
        if not any(
            marker.is_file() and (marker.parent / f"{shield}.overlay").is_file()
            for marker in root.glob("boards/shields/*/**/Kconfig.shield")
        ):
            raise SystemExit(f"{root.name}: expected {shield}.overlay next to Kconfig.shield")


def check_hardware(keyboard, entries):
    root = Path(keyboard).resolve()
    module_path = root / "zephyr/module.yml"
    if not module_path.is_file():
        raise SystemExit(
            f"Missing {module_path}. Check that the {keyboard} submodule "
            "is initialized and at the expected revision."
        )
    module = yaml.safe_load(module_path.read_text())
    if module["build"]["settings"]["board_root"] != "." or not (root / "boards").is_dir():
        raise SystemExit(f"{keyboard}: missing module board root")
    if (root / "config/boards").exists():
        raise SystemExit(f"{keyboard}: move board definitions into the module")

    is_mriya = keyboard.startswith("mriya46-")
    if is_mriya:
        check_mriya_boards(root, entries)
    check_shields(root, entries)

    # Inspect the actual west command. The matrix recorder replaces zmk_build.
    for revision in ("", "main"):
        plan = subprocess.check_output(
            [
                "make", "-sn", "--no-print-directory", "DOCKER=0",
                f"ZMK_REV={revision}", "CMAKE_ARGS=", keyboard,
            ],
            text=True,
        )
        expected = f"-DZMK_EXTRA_MODULES={root}"
        if revision == "main" and is_mriya:
            expected = f"-DBOARD_ROOT={root}/hwmv2"
        args = re.findall(r"-D(?:ZMK_EXTRA_MODULES|BOARD_ROOT)=\S+", plan)
        if args != [expected] * len(entries):
            raise SystemExit(f"{keyboard} ({revision or 'pinned'}): expected {expected}, got {args}")


workflow = yaml.safe_load(Path(".github/workflows/build.yml").read_text())
keyboards = workflow["jobs"]["build"]["strategy"]["matrix"]["keyboard"]
all_targets = Counter()
for keyboard in keyboards:
    path = Path(keyboard) / "build.yaml"
    if not path.is_file():
        raise SystemExit(f"Missing {path}. Run git submodule update --init first.")
    entries = yaml.safe_load(path.read_text())["include"]
    expected = Counter(
        (keyboard, *(entry.get(key, "") for key in FIELDS)) for entry in entries
    )
    check(keyboard, expected)
    check_hardware(keyboard, entries)
    all_targets.update(expected)
check("all", all_targets)
