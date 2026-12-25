#!/usr/bin/env python3
"""Puts the notes of a version at the top of CHANGELOG.md.

    python3 scripts/changelog.py                     # the version of pubspec.yaml, today
    python3 scripts/changelog.py 5.2.1 2027-01-10    # a version and its date

It reads docs/releases/release-<version>.md. A version that is already there is
written again in its place, so correct the notes and run it again. Sections on
how to install, update or go back stay only in the notes of the version.
"""
import datetime
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FILE = ROOT / "CHANGELOG.md"
SKIP = {"validation", "installing", "updating", "going back"}
START, END = "<!-- versions -->", "<!-- /versions -->"


def key(version):
    return tuple(int(n) for n in version.split("."))


def body(version):
    text = (ROOT / f"docs/releases/release-{version}.md").read_text("utf-8")
    text = re.sub(r"\A# .*\n+", "", text)
    kept = []
    for part in re.split(r"(?m)^(?=## )", text):
        title = part.split("\n", 1)[0][3:].strip().lower()
        if part.startswith("## ") and any(title.startswith(s) for s in SKIP):
            continue
        kept.append(part.strip())
    text = "\n\n".join(p for p in kept if p)
    text = re.sub(r"(?m)^(#{2,4}) ", r"#\1 ", text)
    text = text.replace("](../../", "](").replace("](../", "](docs/")
    return re.sub(
        r"\]\(release-([\d.]+)\.md(?:#[^)]*)?\)",
        lambda m: f"](#{m[1].replace('.', '')})",
        text,
    )


def main():
    args = sys.argv[1:]
    pubspec = (ROOT / "pubspec.yaml").read_text("utf-8")
    version = args[0] if args else re.search(r"(?m)^version: ([\d.]+)", pubspec)[1]
    day = (
        datetime.date.fromisoformat(args[1])
        if len(args) > 1
        else datetime.date.today()
    )
    head, *parts = re.split(r"(?m)^(?=## \d)", FILE.read_text("utf-8"))
    sections = {re.match(r"## ([\d.]+)", p)[1]: p.strip() for p in parts}
    months = (
        "January February March April May June July August September "
        "October November December"
    ).split()
    date = f"{day.day} {months[day.month - 1]} {day.year}"
    sections[version] = f"## {version}\n\n*{date}*\n\n{body(version)}"
    order = sorted(sections, key=key, reverse=True)
    lines = {}
    for v in order:
        lines.setdefault(v.split(".")[0], []).append(f"[{v}](#{v.replace('.', '')})")
    index = "\n".join(f"- **{m}:** " + " · ".join(v) for m, v in lines.items())
    head = re.sub(
        f"{START}.*{END}", lambda _: f"{START}\n{index}\n{END}", head, flags=re.S
    )
    FILE.write_text(
        head.strip() + "\n\n" + "\n\n".join(sections[v] for v in order) + "\n", "utf-8"
    )


if __name__ == "__main__":
    main()
