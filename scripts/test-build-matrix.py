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


def check_hardware(keyboard, count):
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
        if revision == "main" and (root / "hwmv2").is_dir():
            expected = f"-DBOARD_ROOT={root}/hwmv2"
        args = re.findall(r"-D(?:ZMK_EXTRA_MODULES|BOARD_ROOT)=\S+", plan)
        if args != [expected] * count:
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
    check_hardware(keyboard, len(entries))
    all_targets.update(expected)
check("all", all_targets)
