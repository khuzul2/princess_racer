"""Read-only Antigravity Stop hook enforcing AGENTS.md 'Project Tracking (mandatory)'.

Checks (strictly read-only — never modifies, commits, or pushes):
  1. git status --porcelain is empty.
  2. No unpushed commits exist (git log @{u}..HEAD).
  3. The last commit touching scripts/, scenes/, shaders/, tools/, data/, or assets/
     is not newer than the last commit touching implementation-plan.md.

Lets the agent stop immediately when continuationActive is true (prevents loops),
when fullyIdle is explicitly false (waiting on background tasks), or when the user
canceled the turn. Also allows it in a copy that holds .git/claude-delegated, where
Claude commits and tracks the work itself (see CLAUDE.md).
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

TRACKED_CODE_AND_ASSET_DIRS = (
    "scripts",
    "scenes",
    "shaders",
    "tools",
    "data",
    "assets",
)
PLAN_PATH = "implementation-plan.md"


def _emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=True) + "\n")
    sys.stdout.flush()


def _run_git(repo_dir: Path, args: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-c", "core.quotepath=false", *args],
        cwd=str(repo_dir),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=10,
        check=False,
    )


def _resolve_repo_dir(event: dict) -> Path:
    candidates: list[Path] = []
    cwd = event.get("cwd")
    if isinstance(cwd, str) and cwd.strip():
        candidates.append(Path(cwd))
    ws_paths = event.get("workspacePaths")
    if isinstance(ws_paths, list):
        for entry in ws_paths:
            if isinstance(entry, str) and entry.strip():
                candidates.append(Path(entry))
    # Fallback: repository root containing .agents/hooks/project_tracking_stop.py
    candidates.append(Path(__file__).resolve().parents[2])

    for cand in candidates:
        if cand.exists():
            probe = _run_git(cand, ["rev-parse", "--show-toplevel"])
            if probe.returncode == 0 and probe.stdout.strip():
                return Path(probe.stdout.strip())
    return Path(__file__).resolve().parents[2]


def main() -> int:
    raw = sys.stdin.read()
    try:
        event = json.loads(raw) if raw.strip() else {}
        if not isinstance(event, dict):
            event = {}
    except json.JSONDecodeError:
        event = {}

    # Anti-loop and non-terminal guards.
    if event.get("continuationActive") is True:
        _emit({"decision": "allow"})
        return 0
    if event.get("fullyIdle") is False:
        _emit({"decision": "allow"})
        return 0
    if event.get("terminationReason") == "USER_CANCELED":
        _emit({"decision": "allow"})
        return 0

    try:
        repo_dir = _resolve_repo_dir(event)
        inside = _run_git(repo_dir, ["rev-parse", "--is-inside-work-tree"])
        if inside.returncode != 0 or inside.stdout.strip().lower() != "true":
            _emit({"decision": "allow"})
            return 0

        # Claude's own copy of the game: Claude commits and tracks there itself.
        marker = _run_git(repo_dir, ["rev-parse", "--git-path", "claude-delegated"])
        if marker.returncode == 0 and (repo_dir / marker.stdout.strip()).is_file():
            _emit({"decision": "allow"})
            return 0

        missing: list[str] = []

        # 1. Check for uncommitted or untracked changes.
        status_proc = _run_git(repo_dir, ["status", "--porcelain"])
        if status_proc.returncode == 0:
            dirty_lines = [ln for ln in status_proc.stdout.splitlines() if ln.strip()]
            if dirty_lines:
                sample = ", ".join(ln[3:].strip() for ln in dirty_lines[:3])
                extra = f" (+{len(dirty_lines) - 3} more)" if len(dirty_lines) > 3 else ""
                missing.append(
                    f"uncommitted/untracked changes ({len(dirty_lines)} file(s): {sample}{extra})"
                )

        # 2. Check for commits not yet pushed to upstream.
        upstream = _run_git(
            repo_dir, ["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"]
        )
        if upstream.returncode == 0 and upstream.stdout.strip():
            unpushed_proc = _run_git(repo_dir, ["log", "@{u}..HEAD", "--oneline"])
            if unpushed_proc.returncode == 0:
                unpushed = [ln for ln in unpushed_proc.stdout.splitlines() if ln.strip()]
                if unpushed:
                    missing.append(
                        f"{len(unpushed)} unpushed commit(s) ahead of {upstream.stdout.strip()}"
                    )
        else:
            missing.append("no upstream tracking branch configured for git push check")

        # 3. Check whether the latest code/asset commit is newer than implementation-plan.md.
        code_proc = _run_git(
            repo_dir,
            ["log", "-1", "--format=%H", "--", *TRACKED_CODE_AND_ASSET_DIRS],
        )
        plan_proc = _run_git(
            repo_dir,
            ["log", "-1", "--format=%H", "--", PLAN_PATH],
        )
        code_hash = code_proc.stdout.strip() if code_proc.returncode == 0 else ""
        plan_hash = plan_proc.stdout.strip() if plan_proc.returncode == 0 else ""
        if code_hash:
            if not plan_hash:
                missing.append(
                    f"{PLAN_PATH} has no commit covering latest project commit {code_hash[:7]}"
                )
            elif code_hash != plan_hash:
                anc = _run_git(
                    repo_dir, ["merge-base", "--is-ancestor", code_hash, plan_hash]
                )
                if anc.returncode != 0:
                    missing.append(
                        f"latest code/asset commit ({code_hash[:7]}) is newer than {PLAN_PATH} ({plan_hash[:7]})"
                    )

        if missing:
            reason = (
                "Project tracking incomplete: "
                + "; ".join(missing)
                + ". Follow AGENTS.md -> 'Project Tracking (mandatory)' "
                "(update implementation-plan.md, commit task files with the plan, "
                "run git pull --no-rebase --no-edit and git push, and report hash/push/plan lines)."
            )
            _emit({"decision": "continue", "reason": reason})
            return 0

        _emit({"decision": "allow"})
        return 0
    except Exception:
        _emit({"decision": "allow"})
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
