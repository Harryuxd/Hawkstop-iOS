#!/usr/bin/env python3
"""Raise the app build on every commit, and the marketing version when the change is large.

Small commits increment CURRENT_PROJECT_VERSION only. A commit that changes 400 or more
lines, or 12 or more code files, also bumps MARKETING_VERSION's minor component
(0.1.0 -> 0.2.0). Images, animation JSON, and package lockfiles do not count toward size.
A build number still increases on a version bump, because App Store and TestFlight reject
a repeat build.

The hook leaves a commit alone when that commit already edits either number, and it does
nothing while a rebase is replaying existing commits.
"""

import os
import re
import subprocess
import sys

LINE_THRESHOLD = 400
FILE_THRESHOLD = 12
PROJECT = "Hawkstop.xcodeproj/project.pbxproj"
SKIP_SUFFIXES = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".pdf", ".riv", ".json"}
CODE_SUFFIXES = {".swift", ".m", ".metal", ".ts", ".tsx", ".js", ".sql"}


def git(*args: str) -> str:
    return subprocess.check_output(["git", *args], text=True)


def rebasing() -> bool:
    root = git("rev-parse", "--git-path", ".").strip()
    return os.path.isdir(os.path.join(root, "rebase-merge")) or os.path.isdir(os.path.join(root, "rebase-apply"))


def staged_size() -> tuple[int, int]:
    lines = 0
    code_files = 0
    numstat = git("diff", "--cached", "--numstat")
    for row in numstat.splitlines():
        added, removed, path = row.split("\t", 2)
        if path == PROJECT or path.endswith("Package.resolved"):
            continue
        suffix = os.path.splitext(path)[1].lower()
        if suffix in SKIP_SUFFIXES or added == "-":
            continue
        lines += int(added) + int(removed)
        if suffix in CODE_SUFFIXES:
            code_files += 1
    return lines, code_files


def already_bumped() -> bool:
    diff = git("diff", "--cached", "--", PROJECT)
    return "CURRENT_PROJECT_VERSION" in diff or "MARKETING_VERSION" in diff


def values(text: str, key: str) -> list[str]:
    return re.findall(rf"{key} = ([^;]+);", text)


def replace_all(text: str, key: str, value: str) -> str:
    return re.sub(rf"({key} = )[^;]+;", rf"\g<1>{value};", text)


def next_version(current: str) -> str:
    major, minor, *_ = (current.split(".") + ["0", "0"])[:2]
    return f"{int(major)}.{int(minor) + 1}.0"


def main() -> int:
    if os.environ.get("HAWKSTOP_SKIP_VERSION_BUMP") == "1" or rebasing():
        return 0
    if git("diff", "--cached", "--name-only").strip() == "":
        return 0
    if already_bumped():
        return 0

    lines, code_files = staged_size()
    large = lines >= LINE_THRESHOLD or code_files >= FILE_THRESHOLD
    with open(PROJECT, encoding="utf-8") as handle:
        text = handle.read()
    builds = [int(value) for value in values(text, "CURRENT_PROJECT_VERSION")]
    versions = values(text, "MARKETING_VERSION")
    if not builds or not versions:
        print("bump-version: no build or version in the Xcode project", file=sys.stderr)
        return 1

    build = max(builds) + 1
    version = versions[0]
    text = replace_all(text, "CURRENT_PROJECT_VERSION", str(build))
    if large:
        version = next_version(version)
        text = replace_all(text, "MARKETING_VERSION", version)
    with open(PROJECT, "w", encoding="utf-8") as handle:
        handle.write(text)
    subprocess.check_call(["git", "add", "--", PROJECT])
    kind = f"version {versions[0]} -> {version}, build {max(builds)} -> {build}" if large else f"build {max(builds)} -> {build}"
    print(f"bump-version: {kind} ({lines} lines, {code_files} code files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
