#!/usr/bin/env python3
"""Check the bilingual documentation invariant.

The rule this repository actually follows:

  * Every document must be readable in Chinese.
  * A document whose body is Chinese may stand alone as `<name>.md`.
  * A document whose body is English must have a `<name>.zh.md` sibling, and the
    two must link to each other so a reader is never stranded in the wrong one.

Language is decided from the text, not the filename: `docs/protocol/transport.md`
is Chinese, and naming it `.zh.md` would collide with the English convention used
by README.md.

Exit status is non-zero on any violation so CI can enforce it.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

# A Chinese document is one where CJK characters are a meaningful share of the
# text. Prose is dense in CJK; a stray CJK term inside an English page is not.
CJK_SHARE_THRESHOLD = 0.10

CJK = re.compile(r"[\u4e00-\u9fff]")
LATIN = re.compile(r"[A-Za-z]")


def tracked_markdown() -> list[Path]:
    out = subprocess.run(
        ["git", "ls-files", "*.md"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    return [Path(line) for line in out.split("\n") if line]


def cjk_share(text: str) -> float:
    cjk = len(CJK.findall(text))
    latin = len(LATIN.findall(text))
    total = cjk + latin
    if total == 0:
        return 0.0
    return cjk / total


def main() -> int:
    problems: list[str] = []
    checked = 0

    for path in tracked_markdown():
        text = path.read_text(encoding="utf-8", errors="replace")

        # Skip the Chinese half of a pair; it is checked via its English original.
        if path.name.endswith(".zh.md"):
            continue

        checked += 1
        chinese = cjk_share(text) >= CJK_SHARE_THRESHOLD
        sibling = path.with_name(path.name[: -len(".md")] + ".zh.md")

        if chinese:
            if sibling.exists():
                problems.append(
                    f"{path}: body is already Chinese but a .zh.md sibling exists; "
                    f"one of the two is redundant"
                )
            continue

        if not sibling.exists():
            problems.append(
                f"{path}: body is English and there is no {sibling.name}; "
                f"every document must be readable in Chinese"
            )
            continue

        # A pair must point at each other, or a reader lands in the wrong language.
        if sibling.name not in text:
            problems.append(f"{path}: does not link to {sibling.name}")
        sibling_text = sibling.read_text(encoding="utf-8", errors="replace")
        if path.name not in sibling_text:
            problems.append(f"{sibling}: does not link back to {path.name}")

    if problems:
        print("documentation check failed:", file=sys.stderr)
        for problem in problems:
            print(f"  - {problem}", file=sys.stderr)
        return 1

    print(f"documentation check passed ({checked} documents)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
