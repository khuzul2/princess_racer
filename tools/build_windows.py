#!/usr/bin/env python3
"""Renew the one Windows build in builds/ from the newest main.

Run it in C:\\dev\\princess_racer after finished work has arrived on main:

    python tools/build_windows.py

The new .exe is exported and started in a side folder first. It replaces
builds/PrincessCombatRacer.exe only if that worked, so a failed build leaves the
last working one in place. The owner's savegame is never touched.

After each build it frees disk space: old test pictures, films and logs go. See
clean_up() for the exact rule. A folder holding a file named KEEP is left alone.
"""

from __future__ import annotations

import argparse
import msvcrt
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent
BUILD_DIR = PROJECT_DIR / "builds"
STAGING_DIR = BUILD_DIR / ".staging"
EXE_NAME = "PrincessCombatRacer.exe"
INFO_FILE = BUILD_DIR / "build_info.txt"
PRESET = "Windows Desktop"
WORK_DIR = PROJECT_DIR.parent / "princess_racer_work"
# Only these folders are cleaned, and in them only these kinds of file.
OUTPUT_DIRS = (PROJECT_DIR / "test_output", WORK_DIR / "output")
OUTPUT_KINDS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".mp4", ".webm", ".avi", ".ogv", ".wav", ".log"}
KEEP_DAYS = 14
ERROR_MARKERS = ("SCRIPT ERROR", "Parse Error", "SHADER ERROR")
START_COUNT = 3


class BuildError(Exception):
    pass


def git(*args: str, check: bool = True, strip: bool = True) -> str:
    done = subprocess.run(
        ["git", *args], cwd=PROJECT_DIR, capture_output=True, text=True, encoding="utf-8", errors="replace"
    )
    if check and done.returncode != 0:
        raise BuildError(f"git {' '.join(args)} failed: {done.stderr.strip()}")
    return done.stdout.strip() if strip else done.stdout


def run(command: list[str], env: dict[str, str], timeout: float, label: str) -> tuple[int, str]:
    print(f"  {label} ...", flush=True)
    try:
        done = subprocess.run(
            command, cwd=PROJECT_DIR, env=env, capture_output=True,
            text=True, encoding="utf-8", errors="replace", timeout=timeout,
        )
    except subprocess.TimeoutExpired:
        raise BuildError(f"{label} did not finish within {timeout:.0f} s") from None
    return done.returncode, done.stdout + done.stderr


def require_clean_main(allow_dirty: bool) -> None:
    branch = git("branch", "--show-current")
    changes = git("status", "--porcelain")
    if allow_dirty:
        return
    if branch != "main":
        raise BuildError(f"the folder is on '{branch}', not on main")
    if changes:
        raise BuildError("the folder has uncommitted changes, so the build would not match main:\n" + changes)


def restore_line_ending_noise() -> None:
    """Clear files that git status lists as changed although only their line endings differ.

    An import rewrites many .import files. Some then have the very content of the
    last commit and `git diff` shows nothing, so only `git add` clears them. Files
    whose content really changed are left as they are.
    """
    for entry in git("status", "--porcelain", "-z", "--no-renames", strip=False).split("\0"):
        if not entry.startswith(" M "):
            continue
        name = entry[3:]
        if git("hash-object", f"--path={name}", name) == git("rev-parse", f":{name}"):
            git("add", "--", name)  # same content as committed: nothing gets staged
        elif name.endswith(".import") and not git("diff", "--ignore-space-at-eol", "--", name):
            git("checkout", "--", name)


def private_environment(folder: Path) -> dict[str, str]:
    """A temporary APPDATA, so that no run reads or writes the owner's savegame."""
    templates = Path(os.environ["APPDATA"]) / "Godot" / "export_templates"
    found = sorted(templates.glob("4.7*"))
    if not found:
        raise BuildError(f"no Godot 4.7 export templates in {templates} (they are a download)")
    target = folder / "Godot" / "export_templates" / found[-1].name
    target.mkdir(parents=True)
    for name in ("version.txt", "windows_debug_x86_64.exe", "windows_release_x86_64.exe"):
        shutil.copy2(found[-1] / name, target / name)
    env = dict(os.environ)
    env["APPDATA"] = str(folder)
    env["LOCALAPPDATA"] = str(folder)
    return env


def old_output_files() -> list[Path]:
    """Test pictures, films and logs that nothing has changed for KEEP_DAYS days.

    Git ignores all of these folders and the checks and renders can make them
    again. The archive, the workshops' sources and newer files, which the owner
    may still have to judge, are never listed.
    """
    limit = time.time() - KEEP_DAYS * 86400
    roots = [*OUTPUT_DIRS, *WORK_DIR.glob("workshops/*/test_output")]
    old: list[Path] = []
    for root in roots:
        for folder, subfolders, names in os.walk(root):
            if "KEEP" in names:
                subfolders.clear()
                continue
            subfolders[:] = [n for n in subfolders if not os.path.isjunction(os.path.join(folder, n))]
            for name in names:
                path = Path(folder) / name
                if path.suffix.lower() in OUTPUT_KINDS and not path.is_symlink() and path.stat().st_mtime < limit:
                    old.append(path)
    return old


def clean_up(dry_run: bool = False) -> None:
    """Remove what can be made again. A file that is in use stays for next time."""
    # builds/ holds exactly one .exe.
    doomed = [p for p in BUILD_DIR.iterdir() if p.suffix.lower() in (".exe", ".pck", ".tmp") and p.name != EXE_NAME]
    doomed += old_output_files()
    count, freed = 0, 0
    for path in doomed:
        try:
            size = path.stat().st_size
            if not dry_run:
                path.unlink()
            count, freed = count + 1, freed + size
        except OSError:
            pass
    # Temporary folders that an interrupted build left behind.
    for folder in Path(tempfile.gettempdir()).glob("pcr_build_*"):
        if not dry_run and time.time() - folder.stat().st_mtime > 86400:
            shutil.rmtree(folder, ignore_errors=True)
    verb = "would remove" if dry_run else "removed"
    print(f"  cleanup: {verb} {count} old files, {freed / 1e6:.0f} MB")


def build(godot: str, env: dict[str, str]) -> Path:
    base = [godot, "--headless", "--path", str(PROJECT_DIR)]
    code, output = run([*base, "--import"], env, 1800, "import")
    if code != 0:  # the first import of a fresh clone can crash inside Godot
        code, output = run([*base, "--import"], env, 1800, "import, second try")
    restore_line_ending_noise()
    if code != 0:
        raise BuildError(f"import failed with exit code {code}:\n{output[-3000:]}")

    shutil.rmtree(STAGING_DIR, ignore_errors=True)
    STAGING_DIR.mkdir(parents=True)
    staged = STAGING_DIR / EXE_NAME
    code, output = run([*base, "--export-release", PRESET, str(staged)], env, 1800, "export")
    restore_line_ending_noise()
    if code != 0 or not staged.is_file() or any(mark in output for mark in ERROR_MARKERS):
        raise BuildError(f"export failed with exit code {code}:\n{output[-3000:]}")

    for attempt in range(1, START_COUNT + 1):
        log = STAGING_DIR / f"start_{attempt}.log"
        command = [str(staged), "--headless", "--audio-driver", "Dummy", "--log-file", str(log), "--quit-after", "180"]
        code, output = run(command, env, 300, f"start {attempt} of {START_COUNT}")
        if log.is_file():
            output += log.read_text(encoding="utf-8", errors="replace")
        if code != 0 or any(mark in output for mark in ERROR_MARKERS):
            raise BuildError(f"the new .exe does not start cleanly (exit code {code}):\n{output[-3000:]}")
    return staged


def publish(staged: Path, commit: str) -> None:
    final = BUILD_DIR / EXE_NAME
    try:
        os.replace(staged, final)
    except PermissionError:
        raise BuildError(f"{final} is in use. Close the game and run the build again.") from None
    INFO_FILE.write_text(
        f"built: {time.strftime('%Y-%m-%d %H:%M')}\ncommit: {commit}\n{git('log', '-1', '--format=%s', commit)}\n",
        encoding="utf-8",
    )


def built_commit() -> str:
    if not INFO_FILE.is_file() or not (BUILD_DIR / EXE_NAME).is_file():
        return ""
    for line in INFO_FILE.read_text(encoding="utf-8").splitlines():
        if line.startswith("commit: "):
            return line.removeprefix("commit: ")
    return ""


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--godot", default=os.environ.get("GODOT") or "godot", help="Godot 4.7 command")
    parser.add_argument("--force", action="store_true", help="build even if the .exe is already current")
    parser.add_argument("--no-pull", action="store_true", help="build the local main without asking GitHub")
    parser.add_argument("--allow-dirty", action="store_true", help="for trying out this script itself")
    parser.add_argument("--dry-clean", action="store_true", help="only say what the cleanup would remove")
    args = parser.parse_args()
    if args.dry_clean:
        BUILD_DIR.mkdir(exist_ok=True)
        clean_up(dry_run=True)
        return 0

    BUILD_DIR.mkdir(exist_ok=True)
    lock = open(BUILD_DIR / ".build.lock", "w")
    try:
        msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
    except OSError:
        print("BUILD NOT RUN: another build is running. Run this again when it has finished.")
        return 2

    try:
        godot = shutil.which(args.godot)
        if not godot:
            raise BuildError(f"Godot not found: {args.godot}")
        restore_line_ending_noise()  # an import outside this script may have left some
        require_clean_main(args.allow_dirty)
        if not args.no_pull:
            git("pull", "--ff-only")
        commit = git("rev-parse", "HEAD")
        if commit == built_commit() and not args.force:
            clean_up()
            print(f"BUILD IS CURRENT: {BUILD_DIR / EXE_NAME} ({commit[:8]})")
            return 0
        with tempfile.TemporaryDirectory(prefix="pcr_build_", ignore_cleanup_errors=True) as folder:
            staged = build(godot, private_environment(Path(folder)))
            if git("rev-parse", "HEAD") != commit:
                raise BuildError("main moved during the build. Run the build again.")
            publish(staged, commit)
        shutil.rmtree(STAGING_DIR, ignore_errors=True)
        clean_up()
        print(f"BUILD OK: {BUILD_DIR / EXE_NAME} ({commit[:8]})")
        return 0
    except BuildError as error:
        shutil.rmtree(STAGING_DIR, ignore_errors=True)
        print(f"BUILD FAILED, the last working .exe stays in place.\n{error}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
