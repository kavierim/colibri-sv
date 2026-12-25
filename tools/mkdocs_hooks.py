# SPDX-FileCopyrightText: 2026 Kari Vierimaa, Kempele, Finland
#
# Ancillary repository file (not Covered Source). RTL is under CERN-OHL-W; see NOTICE.
#
# MkDocs hook: rewrite relative links that escape docs/ (e.g. ../CONVENTIONS.md,
# ../../../src/common/fifo.sv) to GitHub blob URLs on the rendered Pages site,
# keeping repository-local relative links intact for GitHub browsing.

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs"
LINK_RE = re.compile(r"(\[[^\]]*\]\()([^)#]+)(#[^)]*)?(\))")


def on_page_markdown(markdown: str, page, config, files):
    src = DOCS / page.file.src_path

    def repl(match: re.Match[str]) -> str:
        prefix, target, anchor, suffix = match.groups()
        t = target.strip()
        if t.startswith(("http://", "https://", "mailto:", "#", "/")):
            return match.group(0)
        resolved = (src.parent / t).resolve()
        try:
            resolved.relative_to(DOCS.resolve())
            return match.group(0)
        except ValueError:
            pass
        try:
            rel_repo = resolved.relative_to(ROOT.resolve()).as_posix()
        except ValueError:
            return match.group(0)
        if not resolved.exists():
            return match.group(0)
        kind = "tree" if resolved.is_dir() else "blob"
        url = f"https://github.com/kavierim/colibri-sv/{kind}/master/{rel_repo}{anchor or ''}"
        return f"{prefix}{url}{suffix}"

    return LINK_RE.sub(repl, markdown)
