#!/usr/bin/env python3
"""Linux-oriented static validation, integrity, link, and compat audit runner.

Uses Python 3 standard library only, requires zero .git metadata, and skips
binary/vendor artifacts via magic-byte inspection.

Usage:
    python3 .github/scripts/ci_static.py --distro <debian|fedora> \
        [--report-dir <dir>] [--strict-compat]
"""

from __future__ import annotations

import argparse
import ast
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any
from urllib.parse import unquote

EXCLUDED_TOP_DIRS = frozenset({".git", "network-scanner", "agent-tools"})
EXCLUDED_DIR_NAMES = frozenset({"history", "__pycache__"})
IMMUTABLE_MANIFEST_PREFIXES = (
    "telcom-qual-scipt/RAID-HDD/",
    "telcom-qual-scipt/NIC/20261106_nic_stress_suite/",
    "telcom-qual-scipt/NIC/20261111_cx6_ethernet_perf/",
)

# Explicitly allowlisted vendor Python 2 files (must stay strictly scoped).
PY2_ALLOWLIST = (
    "ali-qual-script/storage_stack/nvme_on_ext4_tool_v2.3/scripts/parse_result.py",
    "ali-qual-script/storage_stack/nvme_on_ext4_tool_v2.3/scripts/run_test.py",
    "ali-qual-script/storage_stack/ussfs_spdk_perf_stability/aliResultParseTerse.py",
)
PY2_ALLOWLIST_SET = frozenset(PY2_ALLOWLIST)

RAID_MANIFEST_REL = "telcom-qual-scipt/RAID-HDD/SHA256SUMS.txt"
RAID_GITATTR_REL = "telcom-qual-scipt/RAID-HDD/.gitattributes"
NIC_MANIFEST_GLOB = "telcom-qual-scipt/NIC/*/MANIFEST.sha256"

SUBPROCESS_TIMEOUT_SEC = 20

# High-confidence static bashism patterns for #!/bin/sh scripts (line-based,
# applied after stripping comments and heredoc bodies).
BASHISM_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("array_assignment", re.compile(r"^\s*(?:export\s+|readonly\s+|local\s+)?[A-Za-z_][A-Za-z0-9_]*\s*\+?\=\s*\(")),
    ("array_expansion", re.compile(r"\$\{[A-Za-z_][A-Za-z0-9_]*\[")),
    ("double_bracket", re.compile(r"(?:^[ \t]*|[;&|]\s*|\bif\s+|\bwhile\s+|\buntil\s+)\[\[")),
    ("function_keyword", re.compile(r"^\s*function\s+[A-Za-z_][A-Za-z0-9_]*\s*(?:\(\s*\))?\s*\{?")),
    ("source_builtin", re.compile(r"(?:^[ \t]*|[;&|]\s*)source\s+")),
    ("pipefail_option", re.compile(r"\bset\s+(?:-[A-Za-z]*o\s+pipefail|-o\s+pipefail)\b")),
    ("here_string", re.compile(r"<<<")),
    ("process_substitution", re.compile(r"[<>]\(")),
    ("arith_command", re.compile(r"(?:^[ \t]*|[;&|]\s*|\bif\s+|\bwhile\s+|\bfor\s+)\(\(")),
    ("redirect_both", re.compile(r"(?:&>>?|(?<!\|)\|&)(?!\s*\|)")),
    ("declare_or_typeset", re.compile(r"(?:^[ \t]*|[;&|]\s*)(?:declare|typeset|shopt|select)\s+")),
    ("read_bash_flag", re.compile(r"(?:^[ \t]*|[;&|]\s*)read\s+(?:-[A-Za-z]*[ap]\b|.*?\s-[A-Za-z]*[ap]\b)")),
    ("test_double_eq", re.compile(r"\[\s+[^\]]*\s==\s+[^\]]*\]")),
)

# Match actual yum/dnf package manager invocations (avoids dnf.log filenames and
# plain echo help text).
YUM_DNF_CMD_RE = re.compile(
    r"(?:^[ \t]*|[;&|(]\s*|\b(?:if|then|elif|else|do|sudo|env)\s+)"
    r"(?:yum|dnf)\s+"
    r"(?:-[A-Za-z0-9_.=/-]+\s+)*"
    r"(?:install|reinstall|remove|erase|update|upgrade|groupinstall|group\s+install|"
    r"makecache|provides|whatprovides|search|list|info|clean|check-update|distro-sync|"
    r"builddep|config-manager|downloadonly|module|repoquery)\b",
    re.MULTILINE,
)
YUM_DNF_PROBE_RE = re.compile(
    r"\b(?:command\s+-v|which|type)\s+(?:yum|dnf)\b",
    re.MULTILINE,
)
APT_FALLBACK_RE = re.compile(r"\bapt(?:-get)?\b")

SHEBANG_BIN_SH_RE = re.compile(r"^#!\s*/bin/sh(?:\s|$)")
SHEBANG_PLAIN_PY_RE = re.compile(r"^#!\s*(?:/usr/bin/env\s+(?:-[^\s]+\s+)*)?(?:/[^\s]*/)?python2?(?:\.\d+)?(?:\s|$)")
HEREDOC_START_RE = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1")
MD_FENCE_RE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
MD_LINK_RE = re.compile(
    r"!?\[[^\]]*\]\(\s*(?:<([^>]+)>|([^)\s]+(?:\([^)]*\)[^)\s]*)*))(?:\s+[\"'][^\"']*[\"'])?\s*\)"
)
URI_SCHEME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*:")
MANIFEST_LINE_RE = re.compile(r"^([0-9a-fA-F]{64})\s+[* ]?(.+)$")


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def is_excluded(rel_parts: tuple[str, ...]) -> bool:
    if not rel_parts:
        return False
    if rel_parts[0] in EXCLUDED_TOP_DIRS:
        return True
    return any(part in EXCLUDED_DIR_NAMES for part in rel_parts)


def detect_binary(path: Path) -> str | None:
    """Return binary classification string using magic bytes, or None for text."""
    try:
        with path.open("rb") as fh:
            head = fh.read(4096)
    except OSError:
        return "unreadable"
    if head.startswith(b"\x7fELF"):
        return "ELF"
    if head.startswith((b"PK\x03\x04", b"PK\x05\x06", b"PK\x07\x08")):
        return "ZIP"
    if head.startswith(b"\x1f\x8b"):
        return "GZIP"
    if head.startswith(b"%PDF-"):
        return "PDF"
    if head.startswith(b"BZh"):
        return "BZIP2"
    if head.startswith(b"\xfd7zXZ\x00"):
        return "XZ"
    if b"\x00" in head:
        return "NUL"
    return None


def is_immutable_manifest_pinned(rel_posix: str) -> bool:
    return any(rel_posix.startswith(prefix) for prefix in IMMUTABLE_MANIFEST_PREFIXES)


def probe_tool(candidates: list[str], args: list[str]) -> str | None:
    for cand in candidates:
        exe = cand if os.path.isabs(cand) and os.path.isfile(cand) else shutil.which(cand)
        if not exe:
            continue
        try:
            proc = subprocess.run(
                [exe, *args],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=5,
                check=False,
            )
            if proc.returncode == 0:
                return exe
        except (OSError, subprocess.TimeoutExpired):
            continue
    return None


def find_bash() -> str | None:
    if os.name == "nt":
        git_bash = r"C:\Program Files\Git\bin\bash.exe"
        return probe_tool([git_bash, "bash"], ["-c", "exit 0"])
    return probe_tool(["bash"], ["-c", "exit 0"])


def find_dash() -> str | None:
    return probe_tool(["dash"], ["-c", "exit 0"])


def find_node() -> str | None:
    return probe_tool(["node"], ["--version"])


def find_shellcheck() -> str | None:
    return probe_tool(["shellcheck"], ["--version"])


def run_shellcheck_check(
    shellcheck_exe: str,
    path: Path,
    raw: bytes,
    temp_dir: Path,
) -> tuple[bool, bool, list[dict[str, Any]]]:
    """Run `shellcheck -S error -e SC1090,SC1091 -f json` using LF copy if CRLF."""
    has_crlf = b"\r\n" in raw
    target = path
    if has_crlf:
        digest = hashlib.sha256(str(path).encode("utf-8", "replace")).hexdigest()[:12]
        tmp_path = temp_dir / f"sc_{digest}_{path.name}"
        tmp_path.write_bytes(raw.replace(b"\r\n", b"\n"))
        target = tmp_path

    try:
        proc = subprocess.run(
            [shellcheck_exe, "-S", "error", "-e", "SC1090,SC1091", "-f", "json", str(target)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=SUBPROCESS_TIMEOUT_SEC,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return False, has_crlf, [{"line": None, "column": None, "code": "TIMEOUT", "message": f"timeout after {SUBPROCESS_TIMEOUT_SEC}s"}]
    except OSError as exc:
        return False, has_crlf, [{"line": None, "column": None, "code": "OSERROR", "message": str(exc)}]

    if proc.returncode == 0:
        return True, has_crlf, []

    findings: list[dict[str, Any]] = []
    out = (proc.stdout or "").strip()
    if out:
        try:
            items = json.loads(out)
            if isinstance(items, list):
                for item in items:
                    if isinstance(item, dict):
                        findings.append({
                            "line": item.get("line"),
                            "column": item.get("column"),
                            "code": f"SC{item.get('code')}",
                            "message": str(item.get("message", ""))[:200],
                        })
        except json.JSONDecodeError:
            pass
    if not findings:
        err = (proc.stderr or out or f"shellcheck exited {proc.returncode}").strip()[:300]
        findings.append({"line": None, "column": None, "code": f"EXIT{proc.returncode}", "message": err})
    return False, has_crlf, findings


def read_shebang(raw: bytes) -> str:
    lines = raw.splitlines()
    if not lines:
        return ""
    return lines[0].decode("utf-8", errors="replace").strip()


def strip_shell_comments(text: str) -> list[tuple[int, str]]:
    """Return (lineno, line) pairs with full-line comments and heredocs removed."""
    result: list[tuple[int, str]] = []
    heredoc_end: str | None = None
    heredoc_strip_tabs = False

    for lineno, line in enumerate(text.splitlines(), 1):
        if heredoc_end is not None:
            candidate = line.lstrip("\t") if heredoc_strip_tabs else line
            if candidate == heredoc_end:
                heredoc_end = None
                heredoc_strip_tabs = False
            continue

        stripped = line.lstrip()
        if not stripped or stripped.startswith("#"):
            continue

        # Strip trailing unquoted comment marker conservatively (space+#).
        code_part = re.sub(r"\s+#.*$", "", line)
        result.append((lineno, code_part))

        # Track heredoc start to avoid scanning embedded text/templates.
        m_hd = HEREDOC_START_RE.search(code_part)
        if m_hd and not code_part.rstrip().endswith(m_hd.group(2)):
            heredoc_strip_tabs = "<<-" in m_hd.group(0)
            heredoc_end = m_hd.group(2)

    return result


def detect_bashisms(text: str) -> list[dict[str, Any]]:
    hits: list[dict[str, Any]] = []
    for lineno, line in strip_shell_comments(text):
        for rule_name, pattern in BASHISM_PATTERNS:
            if pattern.search(line):
                hits.append({"line": lineno, "rule": rule_name, "snippet": line.strip()[:120]})
                break
    return hits


def run_shell_syntax_check(
    shell_exe: str,
    path: Path,
    raw: bytes,
    temp_dir: Path,
) -> tuple[bool, bool, str]:
    """Run `<shell_exe> -n` using LF-normalized copy if CRLF is present.

    Returns (ok, normalized_from_crlf, stderr_excerpt).
    """
    has_crlf = b"\r\n" in raw
    target = path
    if has_crlf:
        digest = hashlib.sha256(str(path).encode("utf-8", "replace")).hexdigest()[:12]
        tmp_path = temp_dir / f"{digest}_{path.name}"
        tmp_path.write_bytes(raw.replace(b"\r\n", b"\n"))
        target = tmp_path

    try:
        proc = subprocess.run(
            [shell_exe, "-n", str(target)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=SUBPROCESS_TIMEOUT_SEC,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return False, has_crlf, f"timeout after {SUBPROCESS_TIMEOUT_SEC}s"
    except OSError as exc:
        return False, has_crlf, str(exc)

    err = (proc.stderr or proc.stdout or "").strip()
    if len(err) > 300:
        err = err[:300] + "..."
    return proc.returncode == 0, has_crlf, err


def check_manifests(repo_root: Path) -> dict[str, Any]:
    manifest_paths: list[Path] = []
    raid_manifest = repo_root / RAID_MANIFEST_REL
    if raid_manifest.is_file():
        manifest_paths.append(raid_manifest)
    else:
        return {
            "status": "failed",
            "manifests": [],
            "errors": [{"manifest": RAID_MANIFEST_REL, "error": "manifest file missing"}],
            "total_entries": 0,
            "verified_ok": 0,
            "mismatched": 0,
            "missing_files": 0,
            "malformed_lines": 0,
            "gitattributes_byte_pinned": False,
        }

    nic_manifests = sorted(p for p in repo_root.glob(NIC_MANIFEST_GLOB) if p.is_file())
    manifest_paths.extend(nic_manifests)

    gitattr_path = repo_root / RAID_GITATTR_REL
    gitattr_pinned = False
    if gitattr_path.is_file():
        content = gitattr_path.read_text(encoding="utf-8-sig", errors="replace")
        gitattr_pinned = any(line.strip() == "* -text" for line in content.splitlines())

    results: list[dict[str, Any]] = []
    errors: list[dict[str, Any]] = []
    total_entries = 0
    total_ok = 0
    total_bad = 0
    total_missing = 0
    total_malformed = 0

    for mf in manifest_paths:
        mf_rel = mf.relative_to(repo_root).as_posix()
        base = mf.parent.resolve()
        m_total = m_ok = m_bad = m_missing = m_malformed = 0
        m_history = 0

        text = mf.read_text(encoding="utf-8-sig", errors="replace")
        for lineno, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue
            match = MANIFEST_LINE_RE.match(line.rstrip("\r\n"))
            if not match:
                m_malformed += 1
                errors.append({"manifest": mf_rel, "line": lineno, "error": f"malformed: {line[:80]}"})
                continue
            expected_hash = match.group(1).lower()
            target_rel = match.group(2)
            m_total += 1
            if "history/" in target_rel.replace("\\", "/"):
                m_history += 1

            if Path(target_rel).is_absolute():
                m_bad += 1
                errors.append({"manifest": mf_rel, "line": lineno, "target": target_rel, "error": "absolute path rejected"})
                continue

            target_path = (base / target_rel).resolve()
            try:
                target_path.relative_to(base)
            except ValueError:
                m_bad += 1
                errors.append({"manifest": mf_rel, "line": lineno, "target": target_rel, "error": "path escapes manifest directory"})
                continue

            if not target_path.is_file():
                m_missing += 1
                errors.append({"manifest": mf_rel, "line": lineno, "target": target_rel, "error": "missing file"})
                continue

            h = hashlib.sha256()
            with target_path.open("rb") as fh:
                for chunk in iter(lambda: fh.read(65536), b""):
                    h.update(chunk)
            actual_hash = h.hexdigest()
            if actual_hash != expected_hash:
                m_bad += 1
                errors.append({
                    "manifest": mf_rel,
                    "line": lineno,
                    "target": target_rel,
                    "error": f"sha256 mismatch expected={expected_hash[:12]} actual={actual_hash[:12]}",
                })
            else:
                m_ok += 1

        results.append({
            "manifest": mf_rel,
            "total": m_total,
            "ok": m_ok,
            "mismatched": m_bad,
            "missing": m_missing,
            "malformed": m_malformed,
            "history_entries": m_history,
        })
        total_entries += m_total
        total_ok += m_ok
        total_bad += m_bad
        total_missing += m_missing
        total_malformed += m_malformed

    status = "passed" if not errors else "failed"
    return {
        "status": status,
        "manifests": results,
        "errors": errors,
        "total_entries": total_entries,
        "verified_ok": total_ok,
        "mismatched": total_bad,
        "missing_files": total_missing,
        "malformed_lines": total_malformed,
        "gitattributes_byte_pinned": gitattr_pinned,
    }


def strip_md_code(md_text: str) -> list[str]:
    out_lines: list[str] = []
    in_fence = False
    fence_char = ""
    fence_len = 0

    for line in md_text.splitlines():
        m_fence = MD_FENCE_RE.match(line)
        if not in_fence and m_fence:
            in_fence = True
            fence_char = m_fence.group(1)[0]
            fence_len = len(m_fence.group(1))
            out_lines.append("")
            continue
        if in_fence:
            if re.match(r"^ {0,3}" + re.escape(fence_char) + "{" + str(fence_len) + r",}\s*$", line):
                in_fence = False
            out_lines.append("")
            continue
        out_lines.append(re.sub(r"(`+)(.*?)\1", "", line))
    return out_lines


def check_markdown_links(repo_root: Path, md_files: list[Path]) -> dict[str, Any]:
    checked_links = 0
    broken: list[dict[str, Any]] = []

    for md_path in md_files:
        rel = md_path.relative_to(repo_root).as_posix()
        text = md_path.read_bytes().decode("utf-8-sig", errors="replace")
        for lineno, line in enumerate(strip_md_code(text), 1):
            for match in MD_LINK_RE.finditer(line):
                target = (match.group(1) or match.group(2) or "").strip()
                if not target or target.startswith("#") or target.startswith("//"):
                    continue
                if URI_SCHEME_RE.match(target):
                    continue
                path_part = target.split("#", 1)[0].split("?", 1)[0]
                if not path_part:
                    continue
                decoded = unquote(path_part)
                checked_links += 1
                resolved = (md_path.parent / decoded).resolve()
                if not resolved.exists():
                    broken.append({
                        "file": rel,
                        "line": lineno,
                        "target": target,
                        "decoded": decoded,
                    })

    return {
        "status": "passed" if not broken else "failed",
        "files_checked": len(md_files),
        "links_checked": checked_links,
        "broken_count": len(broken),
        "broken": broken,
        "policy": "hard_check",
    }


def write_step_summary(summary_path: str, report: dict[str, Any]) -> None:
    checks = report["checks"]
    compat = report["compat_debt"]
    counts = compat["counts"]
    immutable = compat["immutable_manifest_pinned"]
    frozen_py2 = compat["vendor_py2_frozen"]
    lines: list[str] = [
        f"## Static Validation Report ({report['distro']})",
        "",
        f"- **Overall status**: `{report['overall_status']}` (`strict_compat={report['strict_compat']}`)",
        f"- **Hard failures**: `{report['hard_failure_count']}`",
        f"- **Active compat debt items**: `{compat['total_count']}`",
        "",
        "| Check | Status | Details |",
        "| --- | --- | --- |",
        (
            f"| Binaries skipped | `{checks['binaries']['status']}` | "
            f"{checks['binaries']['count']} files excluded via magic bytes |"
        ),
        (
            f"| `bash -n` | `{checks['bash_n']['status']}` | "
            f"checked={checks['bash_n']['checked']}, "
            f"failed={checks['bash_n']['failed_count']}, "
            f"crlf_normalized={checks['bash_n']['normalized_count']} |"
        ),
        (
            f"| `shellcheck -S error` | `{checks['shellcheck']['status']}` | "
            f"checked={checks['shellcheck']['checked']}, "
            f"failed_files={checks['shellcheck']['failed_file_count']}, "
            f"errors={checks['shellcheck']['error_count']} |"
        ),
        (
            f"| `dash -n` (`#!/bin/sh`) | `{checks['dash_n']['status']}` | "
            f"checked={checks['dash_n']['checked']}, "
            f"failed={checks['dash_n']['failed_count']} |"
        ),
        (
            f"| Python `ast.parse`/`compile` | `{checks['python_ast']['status']}` | "
            f"checked={checks['python_ast']['checked']}, "
            f"failed={checks['python_ast']['failed_count']}, "
            f"py2_frozen={len(checks['python_ast']['allowlisted_py2'])} |"
        ),
        (
            f"| `node --check` (`.mjs`) | `{checks['node_check']['status']}` | "
            f"checked={checks['node_check']['checked']}, "
            f"failed={checks['node_check']['failed_count']} |"
        ),
        (
            f"| Checksum manifests | `{checks['manifests']['status']}` | "
            f"{checks['manifests']['verified_ok']}/{checks['manifests']['total_entries']} verified, "
            f"errors={len(checks['manifests']['errors'])} |"
        ),
        (
            f"| Markdown relative links | `{checks['markdown_links']['status']}` | "
            f"{checks['markdown_links']['links_checked']} links across "
            f"{checks['markdown_links']['files_checked']} files, "
            f"broken={checks['markdown_links']['broken_count']} |"
        ),
        "",
        "### Active Distro Compatibility Debt (fails only with `--strict-compat`)",
        "",
        "| Category | Active Count | Immutable/Frozen (info) |",
        "| --- | ---: | ---: |",
        f"| CRLF `.sh` | {counts['crlf_sh']} | {len(immutable['crlf_sh'])} |",
        f"| `yum`/`dnf`-only without `apt`/`apt-get` fallback | {counts['yum_dnf_only']} | {len(immutable['yum_dnf_only'])} |",
        f"| `/var/log/messages`-only without `syslog`/`journalctl` | {counts['var_log_messages_only']} | {len(immutable['var_log_messages_only'])} |",
        f"| Plain `python`/`python2` shebangs | {counts['plain_python_shebang']} | {len(immutable['plain_python_shebang']) + len(frozen_py2['plain_python_shebang'])} |",
        f"| `#!/bin/sh` scripts with bashisms | {counts['posix_sh_bashisms']} | {len(immutable['posix_sh_bashisms'])} |",
        f"| Frozen vendor Python 2 files | 0 | {len(frozen_py2['py2_allowlist'])} |",
        "",
    ]

    if checks["shellcheck"]["failures"]:
        lines.append("### `shellcheck -S error` Findings")
        lines.append("")
        for item in checks["shellcheck"]["failures"][:30]:
            for f in item["findings"][:5]:
                loc = f"{item['file']}:{f['line']}" if f.get("line") is not None else item["file"]
                lines.append(f"- `{loc}` `{f['code']}`: {f['message']}")
        lines.append("")

    if checks["markdown_links"]["broken"]:
        lines.append("### Broken Relative Markdown Links")
        lines.append("")
        for item in checks["markdown_links"]["broken"][:20]:
            lines.append(f"- `{item['file']}:{item['line']}` -> `{item['target']}`")
        lines.append("")

    if report["hard_failures"]:
        lines.append("### Hard Failures")
        lines.append("")
        for failure in report["hard_failures"][:30]:
            lines.append(f"- `{failure}`")
        lines.append("")

    with open(summary_path, "a", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Run static validation, checksum verification, Markdown link check, and distro-compatibility audit."
    )
    parser.add_argument(
        "--distro",
        required=True,
        choices=("debian", "fedora"),
        help="Target Linux distribution label for report metadata and filename.",
    )
    parser.add_argument(
        "--report-dir",
        default="ci-reports",
        help="Directory to write static-report-<distro>.json (default: ci-reports).",
    )
    parser.add_argument(
        "--strict-compat",
        action="store_true",
        help="Exit non-zero if any distro compatibility debt item is detected.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    repo_root = Path(__file__).resolve().parents[2]
    report_dir = Path(args.report_dir)
    if not report_dir.is_absolute():
        report_dir = Path.cwd() / report_dir
    report_dir.mkdir(parents=True, exist_ok=True)
    report_dir_resolved = report_dir.resolve()

    binaries: list[dict[str, str]] = []
    sh_files: list[Path] = []
    py_files: list[Path] = []
    mjs_files: list[Path] = []
    md_files: list[Path] = []

    for path in sorted(repo_root.rglob("*")):
        if not path.is_file():
            continue
        if report_dir_resolved != repo_root.resolve():
            try:
                path.resolve().relative_to(report_dir_resolved)
                continue
            except ValueError:
                pass
        rel = path.relative_to(repo_root)
        if is_excluded(rel.parts):
            continue
        bin_kind = detect_binary(path)
        if bin_kind is not None:
            binaries.append({"path": rel.as_posix(), "kind": bin_kind})
            continue
        suffix = path.suffix.lower()
        if suffix == ".sh":
            sh_files.append(path)
        elif suffix == ".py":
            py_files.append(path)
        elif suffix == ".mjs":
            mjs_files.append(path)
        elif suffix == ".md":
            md_files.append(path)

    bash_exe = find_bash()
    dash_exe = find_dash()
    node_exe = find_node()
    shellcheck_exe = find_shellcheck()

    hard_failures: list[str] = []

    # Active compat debt buckets
    crlf_sh_files: list[str] = []
    yum_dnf_only: list[str] = []
    vlm_only: list[str] = []
    plain_py_shebang: list[str] = []
    posix_sh_bashisms: list[dict[str, Any]] = []
    posix_sh_bashism_files: set[str] = set()

    # Informational immutable manifest-pinned & frozen vendor Py2 buckets
    imm_crlf_sh: list[str] = []
    imm_yum_dnf_only: list[str] = []
    imm_vlm_only: list[str] = []
    imm_plain_py_shebang: list[str] = []
    imm_posix_sh_bashisms: list[dict[str, Any]] = []
    frozen_py2_plain_shebang: list[str] = []

    # 2 & 3. Shell syntax checks + shellcheck + bashism detection + compat scan
    bash_checked = 0
    bash_normalized = 0
    bash_failures: list[dict[str, Any]] = []
    sc_checked = 0
    sc_normalized = 0
    sc_failures: list[dict[str, Any]] = []
    sc_error_count = 0
    dash_checked = 0
    dash_failures: list[dict[str, Any]] = []
    posix_sh_files: list[str] = []

    with tempfile.TemporaryDirectory(prefix="ci_static_") as tmp:
        temp_dir = Path(tmp)

        for sh_path in sh_files:
            rel = sh_path.relative_to(repo_root).as_posix()
            raw = sh_path.read_bytes()
            text = raw.decode("utf-8-sig", errors="replace")
            shebang = read_shebang(raw)
            immutable = is_immutable_manifest_pinned(rel)

            if b"\r\n" in raw:
                if immutable:
                    imm_crlf_sh.append(rel)
                else:
                    crlf_sh_files.append(rel)

            # yum/dnf-only scan (code lines only, with backslash continuations joined)
            code_text = "\n".join(line for _, line in strip_shell_comments(text))
            joined_code = re.sub(r"\\\n\s*", " ", code_text)
            if (YUM_DNF_CMD_RE.search(joined_code) or YUM_DNF_PROBE_RE.search(joined_code)) and not APT_FALLBACK_RE.search(joined_code):
                if immutable:
                    imm_yum_dnf_only.append(rel)
                else:
                    yum_dnf_only.append(rel)

            if "/var/log/messages" in code_text and "/var/log/syslog" not in code_text and "journalctl" not in code_text:
                if immutable:
                    imm_vlm_only.append(rel)
                else:
                    vlm_only.append(rel)

            bash_ok = True
            if bash_exe:
                bash_checked += 1
                ok, normalized, err = run_shell_syntax_check(bash_exe, sh_path, raw, temp_dir)
                if normalized:
                    bash_normalized += 1
                if not ok:
                    bash_ok = False
                    bash_failures.append({"file": rel, "normalized_from_crlf": normalized, "error": err})
                    hard_failures.append(f"bash -n failed: {rel}")

            if shellcheck_exe and not immutable:
                sc_checked += 1
                sc_ok, sc_norm, sc_findings = run_shellcheck_check(shellcheck_exe, sh_path, raw, temp_dir)
                if sc_norm:
                    sc_normalized += 1
                if not sc_ok:
                    sc_error_count += len(sc_findings)
                    sc_failures.append({
                        "file": rel,
                        "normalized_from_crlf": sc_norm,
                        "findings": sc_findings,
                    })
                    hard_failures.append(
                        f"shellcheck -S error failed: {rel} ({len(sc_findings)} error(s))"
                    )

            if SHEBANG_BIN_SH_RE.match(shebang):
                posix_sh_files.append(rel)
                hits = detect_bashisms(text)
                dash_err: str | None = None
                if dash_exe:
                    dash_checked += 1
                    d_ok, d_norm, d_err = run_shell_syntax_check(dash_exe, sh_path, raw, temp_dir)
                    if not d_ok:
                        dash_err = d_err
                        dash_failures.append({
                            "file": rel,
                            "normalized_from_crlf": d_norm,
                            "bash_n_ok": bash_ok,
                            "has_static_bashisms": bool(hits),
                            "error": d_err,
                        })
                if hits or (dash_err is not None and bash_ok):
                    entry = {
                        "file": rel,
                        "static_hits": hits,
                        "dash_n_error": dash_err,
                    }
                    if immutable:
                        imm_posix_sh_bashisms.append(entry)
                    else:
                        posix_sh_bashism_files.add(rel)
                        posix_sh_bashisms.append(entry)

    # 4. Python AST + compile check
    py_checked = 0
    py_failures: list[dict[str, Any]] = []
    py_allowlisted_hit: list[str] = []
    py_allowlisted_passed: list[str] = []

    for py_path in py_files:
        rel = py_path.relative_to(repo_root).as_posix()
        raw = py_path.read_bytes()
        shebang = read_shebang(raw)
        immutable = is_immutable_manifest_pinned(rel)
        is_frozen_py2 = rel in PY2_ALLOWLIST_SET

        if SHEBANG_PLAIN_PY_RE.match(shebang):
            if immutable:
                imm_plain_py_shebang.append(rel)
            elif is_frozen_py2:
                frozen_py2_plain_shebang.append(rel)
            else:
                plain_py_shebang.append(rel)

        try:
            text = raw.decode("utf-8-sig")
        except UnicodeDecodeError:
            text = raw.decode("latin-1")

        # /var/log/messages-only scan on Python files too
        if "/var/log/messages" in text and "/var/log/syslog" not in text and "journalctl" not in text:
            if immutable:
                imm_vlm_only.append(rel)
            else:
                vlm_only.append(rel)

        py_checked += 1
        try:
            tree = ast.parse(text, filename=rel)
            compile(tree, filename=rel, mode="exec")
            if is_frozen_py2:
                py_allowlisted_passed.append(rel)
        except SyntaxError as exc:
            if is_frozen_py2:
                py_allowlisted_hit.append(rel)
            else:
                py_failures.append({"file": rel, "line": exc.lineno, "error": exc.msg})
                hard_failures.append(f"python syntax error: {rel}:{exc.lineno}: {exc.msg}")
        except ValueError as exc:
            if is_frozen_py2:
                py_allowlisted_hit.append(rel)
            else:
                py_failures.append({"file": rel, "line": None, "error": str(exc)})
                hard_failures.append(f"python compile error: {rel}: {exc}")

    # 5. node --check on active .mjs files
    node_checked = 0
    node_failures: list[dict[str, Any]] = []
    if node_exe:
        for mjs_path in mjs_files:
            rel = mjs_path.relative_to(repo_root).as_posix()
            node_checked += 1
            try:
                proc = subprocess.run(
                    [node_exe, "--check", str(mjs_path)],
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=SUBPROCESS_TIMEOUT_SEC,
                    check=False,
                )
                if proc.returncode != 0:
                    err = (proc.stderr or proc.stdout or "").strip()[:300]
                    node_failures.append({"file": rel, "error": err})
                    hard_failures.append(f"node --check failed: {rel}")
            except subprocess.TimeoutExpired:
                node_failures.append({"file": rel, "error": f"timeout after {SUBPROCESS_TIMEOUT_SEC}s"})
                hard_failures.append(f"node --check timeout: {rel}")

    # 6. Checksum manifests
    manifest_result = check_manifests(repo_root)
    if manifest_result["status"] != "passed":
        hard_failures.append(
            f"checksum manifest verification failed: {len(manifest_result['errors'])} error(s)"
        )

    # 7. Relative Markdown links (hard check)
    md_result = check_markdown_links(repo_root, md_files)
    if md_result["status"] != "passed":
        hard_failures.append(
            f"broken relative markdown links: {md_result['broken_count']}"
        )

    # Build final active compat debt report (immutable/frozen excluded from counts)
    py2_allowlist_present = sorted(py_allowlisted_hit + py_allowlisted_passed)
    compat_counts = {
        "crlf_sh": len(crlf_sh_files),
        "yum_dnf_only": len(yum_dnf_only),
        "var_log_messages_only": len(vlm_only),
        "plain_python_shebang": len(plain_py_shebang),
        "posix_sh_bashisms": len(posix_sh_bashism_files),
    }
    compat_total = sum(compat_counts.values())

    strict_failed = bool(args.strict_compat and compat_total > 0)
    overall_status = "failed" if (hard_failures or strict_failed) else "passed"

    report: dict[str, Any] = {
        "schema_version": 2,
        "generated_at_utc": utc_now_iso(),
        "distro": args.distro,
        "strict_compat": args.strict_compat,
        "repo_root_name": repo_root.name,
        "overall_status": overall_status,
        "hard_failure_count": len(hard_failures),
        "hard_failures": hard_failures,
        "strict_compat_failed": strict_failed,
        "tools": {
            "python": sys.version.split()[0],
            "bash": bash_exe or "missing",
            "shellcheck": shellcheck_exe or "missing",
            "dash": dash_exe or "missing",
            "node": node_exe or "missing",
        },
        "checks": {
            "binaries": {
                "status": "passed",
                "count": len(binaries),
                "files": binaries,
            },
            "bash_n": {
                "status": "skipped" if not bash_exe else ("failed" if bash_failures else "passed"),
                "reason": None if bash_exe else "bash not available",
                "checked": bash_checked,
                "normalized_count": bash_normalized,
                "failed_count": len(bash_failures),
                "failures": bash_failures,
            },
            "shellcheck": {
                "status": "skipped" if not shellcheck_exe else ("failed" if sc_failures else "passed"),
                "reason": None if shellcheck_exe else "shellcheck not available",
                "flags": ["-S", "error", "-e", "SC1090,SC1091"],
                "excluded_prefixes": list(IMMUTABLE_MANIFEST_PREFIXES),
                "checked": sc_checked,
                "normalized_count": sc_normalized,
                "failed_file_count": len(sc_failures),
                "error_count": sc_error_count,
                "failures": sc_failures,
            },
            "dash_n": {
                "status": (
                    "skipped"
                    if not dash_exe
                    else ("warn" if dash_failures else "passed")
                ),
                "reason": None if dash_exe else "dash not available",
                "posix_sh_files": posix_sh_files,
                "checked": dash_checked,
                "failed_count": len(dash_failures),
                "failures": dash_failures,
            },
            "python_ast": {
                "status": "failed" if py_failures else "passed",
                "checked": py_checked,
                "failed_count": len(py_failures),
                "failures": py_failures,
                "allowlisted_py2": sorted(py_allowlisted_hit),
                "allowlisted_py2_passed_unexpectedly": sorted(py_allowlisted_passed),
            },
            "node_check": {
                "status": "skipped" if not node_exe else ("failed" if node_failures else "passed"),
                "reason": None if node_exe else "node not available",
                "checked": node_checked,
                "failed_count": len(node_failures),
                "failures": node_failures,
            },
            "manifests": manifest_result,
            "markdown_links": md_result,
        },
        "compat_debt": {
            "total_count": compat_total,
            "counts": compat_counts,
            "crlf_sh": sorted(crlf_sh_files),
            "yum_dnf_only": sorted(yum_dnf_only),
            "var_log_messages_only": sorted(vlm_only),
            "plain_python_shebang": sorted(plain_py_shebang),
            "posix_sh_bashisms": posix_sh_bashisms,
            "immutable_manifest_pinned": {
                "prefixes": list(IMMUTABLE_MANIFEST_PREFIXES),
                "crlf_sh": sorted(imm_crlf_sh),
                "yum_dnf_only": sorted(imm_yum_dnf_only),
                "var_log_messages_only": sorted(imm_vlm_only),
                "plain_python_shebang": sorted(imm_plain_py_shebang),
                "posix_sh_bashisms": imm_posix_sh_bashisms,
            },
            "vendor_py2_frozen": {
                "py2_allowlist": py2_allowlist_present,
                "plain_python_shebang": sorted(frozen_py2_plain_shebang),
            },
        },
    }

    report_path = report_dir / f"static-report-{args.distro}.json"
    with report_path.open("w", encoding="utf-8", newline="\n") as fh:
        json.dump(report, fh, indent=2, ensure_ascii=False)
        fh.write("\n")

    summary_path = os.environ.get("GITHUB_STEP_SUMMARY", "").strip()
    if summary_path:
        write_step_summary(summary_path, report)

    print(
        f"[ci_static] distro={args.distro} status={overall_status} "
        f"hard_failures={len(hard_failures)} compat_debt={compat_total} "
        f"report={report_path}"
    )
    print(
        f"[ci_static] binaries={len(binaries)} bash_n={report['checks']['bash_n']['status']}({bash_checked}) "
        f"shellcheck={report['checks']['shellcheck']['status']}({sc_checked},err={sc_error_count}) "
        f"dash_n={report['checks']['dash_n']['status']}({dash_checked}) "
        f"py={py_checked} mjs={node_checked} "
        f"manifests={manifest_result['verified_ok']}/{manifest_result['total_entries']} "
        f"md_broken={md_result['broken_count']}"
    )
    return 0 if overall_status == "passed" else 1


if __name__ == "__main__":
    raise SystemExit(main())
