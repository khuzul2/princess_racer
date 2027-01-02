#!/usr/bin/env python3
"""Run headless Godot verification checks sequentially and summarize results."""

from __future__ import annotations

import argparse
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent
LOG_DIR = PROJECT_DIR / "test_output" / "check_logs"

SCOPES: dict[str, tuple[str, ...]] = {
    "character": (
        "headless_fit_test",
        "headless_m1_verify",
        "headless_m2_verify",
        "headless_uv_mask_audit",
        "headless_quiver_verify",
        "headless_living_face_verify",
        "headless_cloth_run_verify",
        "headless_outfit_fit_verify",
        "headless_wardrobe_ui_verify",
        "headless_outfit_tiers_verify",
        "headless_character_roster_verify",
        "headless_progression_verify",
    ),
    "mounts": (
        "headless_mount_audit",
        "headless_fit_test",  # holds the P6 gates for the rider and lance on horse and Pegasus
        "headless_mount_bumping_verify",
        "headless_mount_rules_verify",
    ),
    "world": (
        "headless_proving_grounds_verify",
        "headless_solo_race_verify",
        "headless_tailor_race_verify",
        "headless_race_stamina_verify",
        "headless_race_obstacles_verify",
        "headless_race_guidance_verify",
        "headless_race_snag_probe",
        "headless_step_and_slope_verify",
        "headless_road_and_path_audit",
    ),
    "shaders": (
        "verify_shaders",
        "headless_settings_shader_verify",
    ),
    "combat": (
        "headless_hit_feedback_verify",
        "headless_charged_moves_verify",
        "headless_held_charge_verify",
    ),
    "fast": (
        "verify_shaders",
        "headless_settings_shader_verify",
        "headless_uv_mask_audit",
        "headless_character_roster_verify",
        "headless_progression_verify",
        "headless_mount_bumping_verify",
        "headless_mount_rules_verify",
    ),
}

ALL_CHECKS: tuple[str, ...] = tuple(
    dict.fromkeys(
        check
        for scope in ("character", "mounts", "world", "shaders", "combat")
        for check in SCOPES[scope]
    )
)
SCOPES["all"] = ALL_CHECKS

# Arguments a check needs after "--", and the least time it needs in seconds.
# Without --v6-strict the mount audit silently skips gates G18 to G22.
CHECK_USER_ARGS: dict[str, tuple[str, ...]] = {"headless_mount_audit": ("--v6-strict",)}
CHECK_MIN_TIMEOUT: dict[str, float] = {"headless_mount_audit": 1800.0}

# Godot arguments a check needs. A fixed frame rate makes the wind measurement of
# m2 the same on every run; with real frame times it varies several-fold. The hit
# check counts frames and stops without it, and the skirt that sways against the
# quiver and the cloth around her legs while she runs need it too.
CHECK_ENGINE_ARGS: dict[str, tuple[str, ...]] = {
    "headless_m2_verify": ("--fixed-fps", "60"),
    "headless_hit_feedback_verify": ("--fixed-fps", "60"),
    "headless_charged_moves_verify": ("--fixed-fps", "60"),
    "headless_held_charge_verify": ("--fixed-fps", "60"),
    "headless_living_face_verify": ("--fixed-fps", "60"),
    "headless_quiver_verify": ("--fixed-fps", "60"),
    "headless_cloth_run_verify": ("--fixed-fps", "60"),
    "headless_solo_race_verify": ("--fixed-fps", "60"),
    "headless_tailor_race_verify": ("--fixed-fps", "60"),
    "headless_mount_bumping_verify": ("--fixed-fps", "60"),
    "headless_mount_rules_verify": ("--fixed-fps", "60"),
    "headless_race_obstacles_verify": ("--fixed-fps", "60"),
    "headless_race_guidance_verify": ("--fixed-fps", "60"),
    "headless_race_snag_probe": ("--fixed-fps", "60"),
    "headless_step_and_slope_verify": ("--fixed-fps", "60"),
}

SCRIPT_ERROR_MARKERS = ("SCRIPT ERROR", "Parse Error", "SHADER ERROR")
# Findings that do not fail a check, but must not go unseen.
NOTICE_MARKERS = ("G23r WARN",)
ERROR_LINE_MARKERS = ("FAIL", "ERROR", "SCRIPT ERROR", "Parse Error", "SHADER ERROR")


def resolve_godot(cli_path: str | None) -> str | None:
    candidate = cli_path or os.environ.get("GODOT") or "godot"
    resolved = shutil.which(candidate)
    if resolved:
        return resolved
    path = Path(candidate)
    if path.is_file() and (os.name == "nt" or os.access(path, os.X_OK)):
        return str(path.resolve())
    return None


def kill_process_tree(proc: subprocess.Popen[bytes]) -> None:
    if proc.poll() is not None:
        return
    if os.name == "nt":
        subprocess.run(
            ["taskkill", "/PID", str(proc.pid), "/T", "/F"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        try:
            proc.kill()
        except OSError:
            pass
    else:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        except OSError:
            try:
                proc.kill()
            except OSError:
                pass


def matching_lines(text: str, markers: tuple[str, ...]) -> list[str]:
    stripped = (raw.strip() for raw in text.splitlines())
    return [line for line in stripped if any(marker in line for marker in markers)]


def summarize_errors(text: str, limit: int = 5) -> list[str]:
    """First error lines, how many there are, and the last line of the log."""
    found = matching_lines(text, ERROR_LINE_MARKERS)
    summary = found[:limit]
    summary.append(f"({len(found)} error lines in the log)")
    last = next((line.strip() for line in reversed(text.splitlines()) if line.strip()), "")
    if last and last not in summary:
        summary.append(f"last line: {last}")
    return summary


def unlisted_checks() -> list[str]:
    tools = PROJECT_DIR / "tools"
    names = {p.stem for pattern in ("headless_*.gd", "verify_*.gd") for p in tools.glob(pattern)}
    return sorted(names - set(ALL_CHECKS))


def run_check(godot: str, name: str, timeout: float) -> tuple[str, float, int | None, list[str]]:
    log_path = LOG_DIR / f"{name}.log"
    if log_path.exists():  # keep the last run for a before-and-after comparison
        log_path.replace(LOG_DIR / f"{name}.previous.log")
    cmd = [
        godot,
        "--path",
        str(PROJECT_DIR),
        "--headless",
        "--audio-driver",
        "Dummy",
        *CHECK_ENGINE_ARGS.get(name, ()),
        "--script",
        f"res://tools/{name}.gd",
    ]
    user_args = CHECK_USER_ARGS.get(name, ())
    if user_args:
        cmd += ["--", *user_args]
    popen_kwargs: dict[str, object] = {
        "stdin": subprocess.DEVNULL,
        "stderr": subprocess.STDOUT,
    }
    if os.name == "nt":
        popen_kwargs["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP
    else:
        popen_kwargs["start_new_session"] = True

    timed_out = False
    start = time.monotonic()
    with log_path.open("wb") as log_fp:
        proc = subprocess.Popen(cmd, stdout=log_fp, **popen_kwargs)
        try:
            proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            kill_process_tree(proc)
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
        except KeyboardInterrupt:
            kill_process_tree(proc)
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                pass
            raise
    elapsed = time.monotonic() - start
    exit_code = proc.returncode

    output = log_path.read_bytes().decode("utf-8", errors="replace")
    has_script_error = any(marker in output for marker in SCRIPT_ERROR_MARKERS)

    if timed_out:
        status = "TIMEOUT"
    elif exit_code != 0 or has_script_error:
        status = "FAIL"
    else:
        status = "PASS"

    details = [] if status == "PASS" else summarize_errors(output)
    details += [line for line in dict.fromkeys(matching_lines(output, NOTICE_MARKERS)) if line not in details]
    return status, elapsed, exit_code, details


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Run headless Godot verification checks.")
    parser.add_argument(
        "--scope",
        choices=tuple(SCOPES.keys()),
        default="all",
        help="Check group to run (default: all).",
    )
    parser.add_argument(
        "--only",
        action="append",
        metavar="NAME",
        help="Run only the named check(s), with or without .gd (repeatable).",
    )
    parser.add_argument(
        "--godot",
        metavar="PATH",
        help="Path to Godot executable (defaults to $GODOT or 'godot' on PATH).",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=None,
        metavar="SECONDS",
        help="Timeout per check in seconds (default: 900, mount audit 1800).",
    )
    args = parser.parse_args(argv)
    if args.timeout is not None and args.timeout <= 0:
        parser.error("--timeout must be greater than 0")
    return args


def select_checks(args: argparse.Namespace) -> list[str]:
    if not args.only:
        return list(SCOPES[args.scope])
    selected: list[str] = []
    for raw in args.only:
        name = raw[:-3] if raw.endswith(".gd") else raw
        if (
            not name
            or "/" in name
            or "\\" in name
            or ".." in name
            or (name not in ALL_CHECKS and not (PROJECT_DIR / "tools" / f"{name}.gd").is_file())
        ):
            print(f"error: unknown check '{raw}'", file=sys.stderr)
            sys.exit(2)
        if name not in selected:
            selected.append(name)
    return selected


def main(argv: list[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    checks = select_checks(args)

    godot = resolve_godot(args.godot)
    if not godot:
        print("error: Godot executable not found (use --godot, $GODOT, or PATH)", file=sys.stderr)
        return 2

    LOG_DIR.mkdir(parents=True, exist_ok=True)

    passed = 0
    failed = 0
    timed_out = 0
    total_start = time.monotonic()

    for name in checks:
        status, elapsed, exit_code, errors = run_check(godot, name, args.timeout or max(900.0, CHECK_MIN_TIMEOUT.get(name, 0.0)))
        code_str = "-" if exit_code is None else str(exit_code)
        print(f"{status:<7} {elapsed:6.1f}s  exit={code_str:<4}  {name}", flush=True)
        for line in errors:
            print(f"  {line}", flush=True)
        if status == "PASS":
            passed += 1
        elif status == "TIMEOUT":
            timed_out += 1
        else:
            failed += 1

    total_elapsed = time.monotonic() - total_start
    print(
        f"TOTAL: {passed} passed, {failed} failed, {timed_out} timed out "
        f"({len(checks)} checks, {total_elapsed:.1f}s)",
        flush=True,
    )
    if not args.only:
        for name in unlisted_checks():
            print(f"WARNING: tools/{name}.gd is in no scope and was not run", flush=True)
    return 1 if (failed or timed_out) else 0


if __name__ == "__main__":
    sys.exit(main())
