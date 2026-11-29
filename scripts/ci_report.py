"""Run a build command and publish the relevant failure lines as an annotation.

Usage: python scripts/ci_report.py TITLE COMMAND [ARGUMENT...]
Annotations are visible on the run summary without downloading the full log.
"""
import re
import shutil
import subprocess
import sys


def excerpt(lines):
    picked = []
    for index, line in enumerate(lines):
        if re.match(r"\s*(error|warning|info) [-•]", line):
            picked.append(line)
        elif "[E]" in line:
            picked.extend(lines[index : index + 14])
        elif re.search(r"(: Error:|error [A-Z]+\d+:)", line):
            picked.append(line)
    if not picked:
        picked = lines[-80:]
    tests = [line for line in lines if "[E]" in line]
    return "\n".join(tests[:60] + picked)[:60000]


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
        message = excerpt(lines)
        for old, new in (("%", "%25"), ("\r", "%0D"), ("\n", "%0A")):
            message = message.replace(old, new)
        sys.stdout.buffer.write(
            f"::error title={title}::{message}\n".encode("utf-8")
        )
    return code


if __name__ == "__main__":
    sys.exit(main())
