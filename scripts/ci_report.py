"""Run a build command and publish the relevant failure lines as an annotation.

Usage: python scripts/ci_report.py TITLE COMMAND [ARGUMENT...]
Annotations are visible on the run summary without downloading the full log.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile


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


def broken_after_passing(report):
    """Test files with an error reported after their tests had passed.

    On Windows the process of a file sometimes breaks while it closes, after
    the last test. The run ends with an error and names no test.
    """
    suites, tests, passed, broken = {}, {}, set(), {}
    try:
        with open(report, encoding="utf-8", errors="replace") as events:
            for line in events:
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(event, dict):
                    continue
                kind = event.get("type")
                if kind == "suite":
                    suites[event["suite"]["id"]] = event["suite"].get("path")
                elif kind == "testStart":
                    test = event["test"]
                    tests[test["id"]] = (test.get("suiteID"), test.get("name"))
                elif kind == "testDone" and event.get("result") == "success":
                    passed.add(event["testID"])
                    continue
                elif kind == "error" and event.get("testID") in passed:
                    reason = str(event.get("error"))
                elif kind == "testDone" and event.get("result") != "success":
                    # Also seen: a test that ends as an error without saying
                    # which one it was, and that no reporter shows.
                    reason = "ended as an error without a message"
                else:
                    continue
                suite, name = tests.get(event.get("testID"), (None, None))
                path = suites.get(suite)
                if path:
                    broken.setdefault(path, f"{name}: {reason}")
    except OSError:
        pass
    return broken


def closing_events(report, count=6):
    """The errors and the last events of the report, to look for the cause."""
    errors, last, open_tests, done = [], [], {}, 0
    try:
        with open(report, encoding="utf-8", errors="replace") as events:
            for line in events:
                line = line.strip()
                try:
                    event = json.loads(line)
                except ValueError:
                    event = {}
                kind = event.get("type") if isinstance(event, dict) else None
                if kind == "testStart":
                    open_tests[event["test"]["id"]] = event["test"].get("name")
                elif kind == "testDone":
                    open_tests.pop(event.get("testID"), None)
                    done += event.get("result") == "success"
                if kind == "error" or (
                    kind == "testDone" and event.get("result") != "success"
                ):
                    errors.append(line[:600])
                last = (last + [line[:600]])[-count:]
    except OSError as failure:
        return [str(failure)]
    unfinished = [f"Without an end: {name}" for name in open_tests.values()]
    return [f"{done} successful"] + errors[-20:] + unfinished[:20] + last


def main():
    title, command = sys.argv[1], sys.argv[2:]
    command[0] = shutil.which(command[0]) or command[0]
    if command[1:2] != ["test"]:
        return run(title, command)
    report = os.path.join(tempfile.gettempdir(), "music-time-tests.json")
    code = run(title, command + [f"--file-reporter=json:{report}"])
    if code == 0 or run.failed:
        return code
    broken = broken_after_passing(report)
    for path, error in broken.items():
        print(f"Broke after its tests had passed: {path}: {error[:600]}")
    sys.stdout.flush()
    if not broken:
        # Nothing says which file it was: only a second whole run without any
        # error is trusted.
        print("Every test passed and the run still ended with an error.")
        for line in closing_events(report):
            print(f"Report: {line}")
        sys.stdout.flush()
        return run(title, command)
    # Every test passed; run those files again, alone, before trusting it.
    options = [option for option in command[2:] if option.startswith("--")]
    return run(title, command[:2] + options + sorted(broken))


def run(title, command):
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
    run.failed = bool(failures(lines))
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
