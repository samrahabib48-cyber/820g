#!/usr/bin/env python3
"""Set BOARD_KERNEL_CMDLINE in BoardConfig.mk.

Used by the GitHub Actions workflow, which passes the value in from a
repository variable. Kept as a real file rather than an inline heredoc so it
can be tested directly.

    python3 scripts/inject_cmdline.py "<cmdline>" [BoardConfig.mk]

Exit codes:
    0  value written
    1  bad usage / file missing
"""
import re
import sys
import pathlib

PATTERN = re.compile(r"^BOARD_KERNEL_CMDLINE[ \t]*:?=[^\n]*$", re.M)


def inject(cmdline: str, path: pathlib.Path) -> str:
    text = path.read_text(encoding="utf-8")
    replacement = "BOARD_KERNEL_CMDLINE := " + cmdline

    # A lambda is required. Passing a plain string makes re.sub treat it as a
    # replacement template, so a cmdline containing a backslash raises
    # "bad escape" and the whole step dies.
    new_text, count = PATTERN.subn(lambda _m: replacement, text)

    if count == 0:
        # No existing assignment: append one so the build still sees a value.
        if not new_text.endswith("\n"):
            new_text += "\n"
        new_text += replacement + "\n"
        count = 1

    path.write_text(new_text, encoding="utf-8")
    return replacement


def main(argv):
    if len(argv) < 2:
        print("usage: inject_cmdline.py <cmdline> [BoardConfig.mk]", file=sys.stderr)
        return 1

    cmdline = argv[1]
    path = pathlib.Path(argv[2] if len(argv) > 2 else "BoardConfig.mk")

    if not path.is_file():
        print(f"error: {path} not found", file=sys.stderr)
        return 1

    written = inject(cmdline, path)
    print(f"wrote: {written}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
