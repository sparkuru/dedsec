#!/usr/bin/env python3
"""Build user-review checklists from the package and manifest indexes."""

from __future__ import annotations

import argparse
import collections
import csv
import json
import os
import pathlib
import sys
import tempfile
from typing import Any


class CLIStyle:
    """Format status output."""

    @staticmethod
    def show(message: str, error: bool = False) -> None:
        """Write one status line."""
        print(message, file=sys.stderr if error else sys.stdout, flush=True)


def read_csv(path: pathlib.Path) -> list[dict[str, str]]:
    """Read a UTF-8 CSV index."""
    with path.open(encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle))


def write_csv(path: pathlib.Path, fields: list[str], rows: list[dict[str, str]]) -> None:
    """Atomically write a private CSV view."""
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", newline="", dir=path.parent, delete=False) as handle:
        temporary = pathlib.Path(handle.name)
        writer = csv.DictWriter(handle, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)
    os.replace(temporary, path)


def clean(value: object) -> str:
    """Keep untrusted metadata inside one Markdown code span."""
    return str(value).replace("`", "'").replace("\r", " ").replace("\n", " ")


def review_lines(packages: list[dict[str, str]], usage_only: list[str]) -> list[str]:
    """Render package records as unchecked review items."""
    lines = ["# Package review", ""]
    groups = [
        ("Other packages, not marked as system", "other"),
        ("Updated system packages", "updated_system"),
        ("System packages", "system"),
        ("Current APEX system modules", "apex"),
        ("Original system versions retained beside updates", "system_original"),
    ]
    for title, category in groups:
        selected = [row for row in packages if row["category"] == category]
        lines.extend([f"## {title} ({len(selected)})", ""])
        for row in selected:
            version = row["version_name"] or row["version_code"] or "unknown"
            lines.append(f"- [ ] `{clean(row['package'])}` — `{clean(version)}` — `{clean(row['code_path'])}`")
        lines.append("")
    retained = [row for row in packages if row["record_type"] == "retained_name_only"]
    lines.extend([f"## Retained package names without a current registration ({len(retained)})", ""])
    lines.extend(f"- [ ] `{clean(row['package'])}`" for row in retained)
    lines.append("")
    lines.extend([f"## Package names seen in usage records but absent from current registration ({len(usage_only)})", ""])
    lines.extend(f"- [ ] `{clean(name)}`" for name in usage_only)
    lines.append("")
    return lines


def unmatched_lines(records: list[dict[str, str]]) -> list[str]:
    """Render scanned APK and APEX files without a code-path match."""
    lines = ["# APK and APEX paths without a registered code-path match", ""]
    for row in records:
        package = row["manifest_package"] or "unparsed"
        lines.append(f"- [ ] `{clean(package)}` — `{clean(row['source_path'])}`")
    lines.append("")
    return lines


def write_review_once(path: pathlib.Path, lines: list[str]) -> None:
    """Create a review checklist without overwriting later user annotations."""
    try:
        with path.open("x", encoding="utf-8") as handle:
            handle.write("\n".join(lines))
    except FileExistsError:
        return


def build_summary(
    packages: list[dict[str, str]],
    manifests: list[dict[str, str]],
    files: list[dict[str, str]],
    components: list[dict[str, str]],
    permissions: list[dict[str, str]],
    usage_names: set[str],
    system_files: list[dict[str, str]],
) -> dict[str, Any]:
    """Compute counts without inferring user behavior from retained records."""
    active = [row for row in packages if row["record_type"] == "active"]
    retained = [row for row in packages if row["record_type"] == "retained_name_only"]
    known = {row["package"] for row in packages if row["record_type"] in ("active", "apex_module")}
    manifest_packages = {row["manifest_package"] for row in manifests if row["status"] == "ok"}
    return {
        "active_packages": len(active),
        "apex_modules": sum(row["record_type"] == "apex_module" for row in packages),
        "active_by_category": dict(collections.Counter(row["category"] for row in active)),
        "user_0_installed": sum(row["user_0_installed"] == "true" for row in active),
        "user_999_installed": sum(row["user_999_installed"] == "true" for row in active),
        "original_system_versions": sum(row["record_type"] == "original_system_version" for row in packages),
        "retained_names": len(retained),
        "retained_names_with_manifest_match": sum(row["package"] in manifest_packages for row in retained),
        "user_0_omitted_from_pm_list": sum(row["user_0_installed"] == "true" and row["user_0_pm_list_u"] == "False" for row in active),
        "installation_and_support_files": len(files),
        "manifest_files": len(manifests),
        "manifest_errors": sum(row["status"] != "ok" for row in manifests),
        "manifest_warnings": sum(bool(row["warning"]) for row in manifests),
        "unmatched_manifest_paths": sum(row["path_association"] == "unmatched_path" for row in manifests),
        "unregistered_manifest_names": len({row["manifest_package"] for row in manifests if row["status"] == "ok" and row["package_registered"] != "True"}),
        "component_records": len(components),
        "permission_records": len(permissions),
        "systemhelper_exact_manifest_hits": sum(row["manifest_package"] == "com.mobiletools.systemhelper" for row in manifests),
        "usage_package_names": len(usage_names),
        "usage_names_without_current_registration": len(usage_names - known),
        "system_file_paths": len(system_files),
        "system_file_paths_containing_systemhelper": sum("systemhelper" in row["source_path"].lower() for row in system_files),
    }


def main() -> int:
    """Write review checklists and a machine-readable summary."""
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=pathlib.Path, help="Trusted working copy containing metadata/ and index/")
    root = parser.parse_args().snapshot
    if not (root / "metadata").is_dir() or (root / "index").is_symlink():
        parser.error("Expected a snapshot with metadata/ and a non-symlink index location")
    index = root / "index"
    packages = read_csv(index / "packages.csv")
    manifests = read_csv(index / "apk-manifests.csv")
    if not manifests:
        raise ValueError("Empty manifest index")
    files = read_csv(index / "files.csv")
    components = read_csv(index / "manifest-components.csv")
    permissions = read_csv(index / "manifest-permissions.csv")
    system_files = read_csv(index / "system-files.csv")
    usage_path = root / "metadata" / "usage-package-names.txt"
    usage_names = {line.strip() for line in usage_path.read_text(encoding="utf-8").splitlines() if line.strip()}
    known = {row["package"] for row in packages if row["record_type"] in ("active", "apex_module")}
    usage_only = sorted(usage_names - known)
    manifest_packages = {row["manifest_package"] for row in manifests if row["status"] == "ok"}
    usage_rows = [
        {"package": name, "currently_registered": "false", "matching_manifest_on_disk": str(name in manifest_packages)}
        for name in usage_only
    ]
    write_csv(index / "usage-names-without-registration.csv", ["package", "currently_registered", "matching_manifest_on_disk"], usage_rows)
    unmatched = [row for row in manifests if row["path_association"] == "unmatched_path"]
    write_csv(index / "unmatched-apk-apex.csv", list(manifests[0]), unmatched)
    unregistered = [row for row in manifests if row["status"] == "ok" and row["package_registered"] != "True"]
    write_csv(index / "unregistered-manifest-files.csv", list(manifests[0]), unregistered)
    file_map = {row["source_path"]: row for row in files}
    mismatches = []
    for row in manifests:
        matched_package = file_map.get(row["source_path"], {}).get("associated_package", "")
        if row["status"] == "ok" and matched_package and matched_package != row["manifest_package"]:
            mismatches.append({**row, "path_associated_package": matched_package})
    write_csv(index / "manifest-name-mismatches.csv", list(manifests[0]) + ["path_associated_package"], mismatches)
    write_review_once(index / "app-review.md", review_lines(packages, usage_only))
    write_review_once(index / "unmatched-review.md", unmatched_lines(unmatched))
    summary = build_summary(packages, manifests, files, components, permissions, usage_names, system_files)
    summary["manifest_registry_name_mismatches"] = len(mismatches)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=index, delete=False) as output:
        output.write(json.dumps(summary, indent=2) + "\n")
    os.replace(output.name, index / "review-summary.json")
    CLIStyle.show(json.dumps(summary, ensure_ascii=True))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (FileNotFoundError, OSError, ValueError) as exc:
        CLIStyle.show(f"Error: {type(exc).__name__}: {exc}", error=True)
        raise SystemExit(1)
