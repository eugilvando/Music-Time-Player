"""Run a build command and publish the relevant failure lines as an annotation.

Usage: python scripts/ci_report.py TITLE COMMAND [ARGUMENT...]
Annotations are visible on the run summary without downloading the full log.
"""
import re
import shutil
import subprocess
import sys


def failures(lines):
    """Failed test blocks from the Flutter GitHub and expanded reporters."""
    blocks = []
    for index, line in enumerate(lines):
        if "\u274c" not in line and "[E]" not in line:
            continue
        block = [line.replace("::group::", "")]
        for following in lines[index + 1 : index + 40]:
            if "::group::" in following or "::endgroup::" in following:
                break
            if following.strip() and not following.lstrip().startswith("#"):
                block.append(following)
        blocks.append(block)
    return blocks


def excerpt(lines):
    picked = []
    for line in lines:
        if re.match(r"\s*(error|warning|info) [-\u2022]", line):
            picked.append(line)
        elif re.search(r"(: Error:|error [A-Z]+\d+:)", line):
            picked.append(line)
    return "\n".join(picked or lines[-80:])[:60000]


def tail_parts(lines, size=3500, count=5):
    """The last lines of the output, newest last, split into small messages."""
    parts, current = [], []
    for line in reversed(lines):
        line = line[:600]
        if current and sum(len(x) + 1 for x in current) + len(line) > size:
            parts.append("\n".join(reversed(current)))
            current = []
            if len(parts) == count:
                break
        current.append(line)
    if current and len(parts) < count:
        parts.append("\n".join(reversed(current)))
    return list(reversed(parts)) or [""]


def annotations(title, lines):
    """One list of failed tests followed by their details, within GitHub limits."""
    blocks = failures(lines)
    if not blocks:
        picked = excerpt(lines)
        # GitHub cuts long annotations, so publish the end of the output in parts.
        parts = tail_parts(picked.splitlines())
        return [(f"{title} part {i + 1}", part) for i, part in enumerate(parts)]
    names = "\n".join(block[0] for block in blocks)
    result = [(f"{title}: {len(blocks)} failed", names[:4000])]
    size = max(1, -(-len(blocks) // 8))
    for start in range(0, len(blocks), size):
        group = blocks[start : start + size]
        detail = "\n\n".join("\n".join(block[:18])[:1800] for block in group)
        result.append((f"{title} detail {start // size + 1}", detail))
    return result


def main():
    title, command = sys.argv[1], sys.argv[2:]
    command[0] = shutil.which(command[0]) or command[0]
    process = subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    lines = []
    for line in process.stdout:
        line = line.rstrip("\r\n")
        lines.append(line)
        sys.stdout.buffer.write((line + "\n").encode("utf-8"))
        sys.stdout.flush()
    code = process.wait()
    if code != 0:
        for heading, message in annotations(title, lines):
            for old, new in (("%", "%25"), ("\r", "%0D"), ("\n", "%0A")):
                message = message.replace(old, new)
            heading = heading.replace(":", " -").replace(",", " ")
            sys.stdout.buffer.write(
                f"::error title={heading}::{message}\n".encode("utf-8")
            )
    return code


if __name__ == "__main__":
    sys.exit(main())
