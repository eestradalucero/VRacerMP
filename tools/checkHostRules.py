"""Checks the server plugin zip against the rules hosts use to refuse uploads (B-15).

Hosts such as the user's BeamMP host scan uploaded plugins and refuse them when the code:
  - uses the debug library (also indirectly);
  - runs programs or uses the network (os.execute, io.popen, sockets, ...);
  - loads code at runtime (load, loadstring, loadfile, dofile, package.loadlib, ...);
  - reaches a forbidden library in a roundabout way (_G, `local o = os`, require("os"));
  - sets package.path in any form but one quoted "<folder>/?.lua" appended to it:
        package.path = package.path .. ";Resources/Server/MyPlugin/?.lua"
Files are not written by VRacerMP either, so any io.* use is flagged. os.date / os.time /
os.clock are allowed (the race clock uses them).

Run tools/build.ps1 first, then:
    python tools/checkHostRules.py
Exits with 1 when something would be refused. This only covers the rules we know; the host
may have more.
"""
import os
import re
import sys
import zipfile

SERVER_ZIP = os.path.join("export", "Resources", "Server", "VRacerMP-server.zip")

ALLOWED_PACKAGE_PATH = re.compile(
    r'^package\.path\s*=\s*package\.path\s*\.\.\s*"\;Resources/Server/[A-Za-z0-9_-]+/\?\.lua"\s*$')

RULES = [
    (re.compile(r"\bdebug\b"), "uses the debug library"),
    (re.compile(r"\b_G\b"), "reaches globals through _G"),
    # io.open is allowed (the host notes it, 2026-12-17) while it stays in the plugin's own
    # folder; saves must go in a code-free folder shipped in the zip, like data/ (B-18).
    (re.compile(r"\bio\s*\.\s*(?!open\b)\w+"), "uses io beyond io.open (programs or other files)"),
    (re.compile(r"\bio\s*\["), "uses io through an index"),
    (re.compile(r"\bos\s*\.\s*(?!date\b|time\b|clock\b)\w+"), "uses os beyond date/time/clock"),
    (re.compile(r"\bos\s*\["), "uses os through an index"),
    (re.compile(r"=\s*(os|io|debug|package)\s*(?:$|[,;)])"), "keeps a forbidden library in a variable"),
    (re.compile(r"\b(load|loadstring|loadfile|dofile)\s*\("), "loads code at runtime"),
    (re.compile(r"\bpackage\s*\.\s*(loadlib|cpath|loaders|searchers|preload)\b"), "changes how modules load"),
    (re.compile(r"""\brequire\s*\(?\s*["'](os|io|debug|socket|ffi)["']"""), "requires a forbidden library"),
    (re.compile(r"\b(socket|http|https)\s*\."), "uses the network"),
]


def strip_comment(line):
    """Drops a -- comment, ignoring -- inside a string (good enough for our code)."""
    in_string = None
    for index, char in enumerate(line):
        if in_string:
            if char == in_string and line[index - 1] != "\\":
                in_string = None
        elif char in "\"'":
            in_string = char
        elif line.startswith("--", index):
            return line[:index]
    return line


def check_package_path(code):
    if "package.path" not in code:
        return None
    if ALLOWED_PACKAGE_PATH.match(code.strip()):
        return None
    return 'sets package.path in a form hosts refuse; use: package.path = package.path .. ";Resources/Server/<Plugin>/?.lua"'


def check_line(code):
    problems = []
    package_path_problem = check_package_path(code)
    if package_path_problem:
        problems.append(package_path_problem)
    for pattern, reason in RULES:
        if pattern.search(code):
            problems.append(reason)
    return problems


def check_zip(zip_path):
    findings = []
    with zipfile.ZipFile(zip_path) as plugin_zip:
        for name in plugin_zip.namelist():
            if not name.endswith(".lua"):
                continue
            lines = plugin_zip.read(name).decode("utf-8").splitlines()
            for number, line in enumerate(lines, 1):
                for reason in check_line(strip_comment(line)):
                    findings.append(f"{name}:{number}: {reason}\n    {line.strip()}")
    return findings


def main():
    os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    if not os.path.exists(SERVER_ZIP):
        print("Build first: tools/build.ps1")
        return 1
    findings = check_zip(SERVER_ZIP)
    for finding in findings:
        print(finding)
    print(f"{SERVER_ZIP}: " + ("OK, no known host rule broken" if not findings else f"{len(findings)} problems"))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
