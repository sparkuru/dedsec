#!/usr/bin/env python3
"""Build searchable indexes from captured Android package metadata."""

from __future__ import annotations

import argparse
import csv
import datetime
import os
import pathlib
import re
import sys
import tempfile
import xml.etree.ElementTree as etree
from collections.abc import Iterable, Iterator


class CLIStyle:
    """Format status output."""

    @staticmethod
    def show(message: str, error: bool = False) -> None:
        """Write a status line."""
        print(message, file=sys.stderr if error else sys.stdout, flush=True)


def read_registry(path: pathlib.Path) -> tuple[dict[str, dict[str, str]], list[dict[str, str]]]:
    """Read active and disabled-system package registrations."""
    root = etree.parse(path).getroot()
    active: dict[str, dict[str, str]] = {}
    updated: list[dict[str, str]] = []
    for node in root:
        if node.tag == "package" and node.get("name"):
            active[node.attrib["name"]] = dict(node.attrib)
        if node.tag == "updated-package" and node.get("name"):
            updated.append(dict(node.attrib))
    return active, updated


def read_restrictions(path: pathlib.Path) -> dict[str, dict[str, str]]:
    """Read per-user package state and retained package-name records."""
    root = etree.parse(path).getroot()
    return {node.attrib["name"]: dict(node.attrib) for node in root if node.tag == "pkg" and node.get("name")}


def read_pm_list(path: pathlib.Path) -> set[str]:
    """Read package names visible in one package-manager listing."""
    names: set[str] = set()
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        match = re.match(r"package:([^\s]+)", line)
        if match:
            names.add(match.group(1))
    return names


def read_apex_list(path: pathlib.Path) -> dict[str, dict[str, str]]:
    """Read APEX package names, source paths, and version codes."""
    result: dict[str, dict[str, str]] = {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        match = re.match(r"^package:(.+)=(\S+)\s+versionCode:(\S+)", line)
        if match:
            source, name, version = match.groups()
            result[name] = {"name": name, "codePath": source, "version": version}
    return result


def read_apex_runtime(path: pathlib.Path) -> dict[str, dict[str, str]]:
    """Read active APEX module information keyed by its source path."""
    root = etree.parse(path).getroot()
    return {node.attrib["modulePath"]: dict(node.attrib) for node in root if node.get("modulePath")}


def read_dump(path: pathlib.Path) -> tuple[dict[tuple[str, str], dict[str, str]], dict[str, dict[str, str]]]:
    """Read package details and per-user state from the active dumpsys section."""
    text = path.read_text(encoding="utf-8", errors="replace")
    section = text.split("\nPackages:\n", 1)[1].split("\nHidden system packages:\n", 1)[0]
    package = ""
    states: dict[tuple[str, str], dict[str, str]] = {}
    details: dict[str, dict[str, str]] = {}
    for line in section.splitlines():
        header = re.match(r"^  Package \[([^]]+)\]", line)
        if header:
            package = header.group(1)
            details.setdefault(package, {})
            continue
        if package and line.startswith("    versionName="):
            details[package]["version_name"] = line.split("=", 1)[1]
        if package and line.startswith("    pkgFlags=["):
            details[package]["package_flags"] = line.split("[", 1)[1].rstrip("]")
        state = re.match(r"^    User (\d+): (.*installed=.*)$", line)
        if package and state:
            states[(package, state.group(1))] = dict(re.findall(r"(\w+)=(\S+)", state.group(2)))
    return states, details


def first_install_time(value: str | None) -> str:
    """Convert Android's hexadecimal install timestamp when it is plausible."""
    if not value:
        return ""
    try:
        milliseconds = int(value, 16)
        result = datetime.datetime.fromtimestamp(milliseconds / 1000, datetime.timezone(datetime.timedelta(hours=8)))
        if not 2000 <= result.year <= 2100:
            return ""
        return result.isoformat()
    except (OverflowError, OSError, ValueError):
        return ""


def read_files(metadata: pathlib.Path) -> list[tuple[str, int]]:
    """Read all captured filesystem scan manifests."""
    found: dict[str, int] = {}
    for filename in ("filesystem-components.nul", "application-support.nul", "extra-installers.nul", "additional-code.nul", "system-extra-installers.nul"):
        path = metadata / filename
        if not path.exists():
            continue
        for row in path.read_bytes().split(b"\0"):
            if row:
                size, source = row.split(b"\t", 1)
                found[source.decode("utf-8", "strict")] = int(size)
    return sorted(found.items())


def write_csv(path: pathlib.Path, columns: list[str], rows: Iterable[dict[str, object]]) -> int:
    """Atomically write one private CSV index."""
    count = 0
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", newline="", dir=path.parent, delete=False) as output:
        temp = pathlib.Path(output.name)
        writer = csv.DictWriter(output, fieldnames=columns, extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            writer.writerow(row)
            count += 1
    os.replace(temp, path)
    return count


def package_rows(
    active: dict[str, dict[str, str]],
    updated: list[dict[str, str]],
    apex: dict[str, dict[str, str]],
    apex_visible: dict[str, set[str]],
    apex_runtime: dict[str, dict[str, str]],
    restrictions: dict[str, dict[str, dict[str, str]]],
    visible: dict[str, set[str]],
    states: dict[tuple[str, str], dict[str, str]],
    details: dict[str, dict[str, str]],
) -> list[dict[str, object]]:
    """Build current, original-system, and retained-name package rows."""
    rows: list[dict[str, object]] = []
    updated_names = {entry["name"] for entry in updated}
    history = set().union(*(set(value) for value in restrictions.values())) - set(active) - updated_names - set(apex)
    groups = [("active", item) for item in active.values()]
    groups += [("original_system_version", item) for item in updated]
    groups += [("apex_module", item) for item in apex.values()]
    groups += [("retained_name_only", {"name": name}) for name in history]
    for kind, package in sorted(groups, key=lambda item: (item[1]["name"], item[0])):
        name = package["name"]
        detail = details.get(name, {}) if kind == "active" else {}
        flags = detail.get("package_flags", "").split()
        category = "updated_system" if "UPDATED_SYSTEM_APP" in flags else "system" if "SYSTEM" in flags else "other" if flags else "unknown"
        if kind == "original_system_version":
            category = "system_original"
        if kind == "apex_module":
            category = "apex"
        runtime = apex_runtime.get(package.get("codePath", ""), {}) if kind == "apex_module" else {}
        row: dict[str, object] = {
            "package": name,
            "record_type": kind,
            "category": category,
            "code_path": package.get("codePath", ""),
            "native_library_path": package.get("nativeLibraryPath", ""),
            "version_code": package.get("version", ""),
            "version_name": detail.get("version_name", ""),
            "target_sdk": package.get("targetSdkVersion", ""),
            "installer_package": package.get("installer", ""),
            "package_flags": detail.get("package_flags", ""),
            "apex_module_name": runtime.get("moduleName", ""),
            "apex_active": runtime.get("isActive", ""),
        }
        for user in ("0", "999"):
            state = states.get((name, user), {}) if kind == "active" else {}
            restriction = restrictions[user].get(name, {})
            row[f"user_{user}_pm_list_u"] = name in visible[user]
            row[f"user_{user}_pm_apex_list"] = name in apex_visible[user]
            installed = state.get("installed", "unknown")
            if kind == "apex_module":
                installed = "true" if name in apex_visible[user] else "false" if restriction.get("inst") == "false" else "unknown"
            row[f"user_{user}_installed"] = installed
            row[f"user_{user}_hidden"] = state.get("hidden", "unknown")
            row[f"user_{user}_enabled_setting"] = state.get("enabled", "unknown")
            row[f"user_{user}_stopped"] = state.get("stopped", "unknown")
            row[f"user_{user}_first_install"] = first_install_time(restriction.get("first-install-time"))
        rows.append(row)
    return rows


def file_rows(
    sources: list[tuple[str, int]],
    package_index: list[dict[str, object]],
) -> Iterator[dict[str, object]]:
    """Associate scanned paths with the most specific registered code path."""
    paths = [
        (str(row["code_path"]).rstrip("/"), str(row["package"]), str(row["record_type"]))
        for row in package_index
        if row["code_path"]
    ]
    paths.sort(key=lambda entry: len(entry[0]), reverse=True)
    for path, size in sources:
        matches = [entry for entry in paths if path == entry[0] or path.startswith(entry[0] + "/")]
        yield {
            "source_path": path,
            "scan_size": size,
            "extension": pathlib.PurePosixPath(path).suffix.lower(),
            "associated_package": matches[0][1] if matches else "",
            "association_type": matches[0][2] if matches else "unmatched_path",
        }


def system_file_rows(path: pathlib.Path) -> Iterator[dict[str, object]]:
    """List regular files in scanned system partitions and module directories."""
    data = path.read_bytes()
    if data and not data.endswith(b"\0"):
        raise ValueError("Incomplete system file scan")
    for entry in data.split(b"\0"):
        if not entry:
            continue
        size, raw_path = entry.split(b"\t", 1)
        source = raw_path.decode("utf-8", "replace")
        suffix = pathlib.PurePosixPath(source).suffix.lower()
        category = {
            ".so": "shared_library", ".jar": "java_archive", ".apk": "apk", ".apex": "apex",
            ".capex": "compressed_apex", ".dex": "dex", ".odex": "optimized_dex",
            ".vdex": "verified_dex", ".ko": "kernel_module",
        }.get(suffix, "bin_path" if "/bin/" in source else "other")
        yield {
            "source_path": source,
            "scan_size": int(size),
            "partition": source.split("/", 2)[1],
            "extension": suffix,
            "category_by_name": category,
        }


def main() -> int:
    """Create package and file indexes from captured metadata."""
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=pathlib.Path, help="Trusted working copy containing metadata/ and index/")
    root = parser.parse_args().snapshot
    if not (root / "metadata").is_dir() or (root / "index").is_symlink():
        parser.error("Expected a snapshot with metadata/ and a non-symlink index location")
    metadata = root / "metadata"
    index = root / "index"
    index.mkdir(mode=0o700, exist_ok=True)
    active, updated = read_registry(metadata / "packages.xml")
    apex_by_user = {user: read_apex_list(metadata / f"pm-apex-user-{user}.txt") for user in ("0", "999")}
    apex = {**apex_by_user["999"], **apex_by_user["0"]}
    apex_runtime = read_apex_runtime(metadata / "apex-info-list.xml")
    restrictions = {user: read_restrictions(metadata / f"user-{user}-restrictions.xml") for user in ("0", "999")}
    visible = {user: read_pm_list(metadata / f"pm-user-{user}.txt") for user in ("0", "999")}
    states, details = read_dump(metadata / "dumpsys-package.txt")
    packages = package_rows(active, updated, apex, {user: set(items) for user, items in apex_by_user.items()}, apex_runtime, restrictions, visible, states, details)
    sources = read_files(metadata)
    columns = [
        "package", "record_type", "category", "code_path", "native_library_path", "version_code", "version_name", "target_sdk",
        "installer_package", "package_flags", "apex_module_name", "apex_active", "user_0_pm_list_u", "user_0_pm_apex_list", "user_0_installed", "user_0_hidden",
        "user_0_enabled_setting", "user_0_stopped", "user_0_first_install", "user_999_pm_list_u",
        "user_999_pm_apex_list", "user_999_installed", "user_999_hidden", "user_999_enabled_setting", "user_999_stopped",
        "user_999_first_install",
    ]
    file_columns = [
        "source_path", "scan_size", "extension", "associated_package", "association_type",
    ]
    package_count = write_csv(index / "packages.csv", columns, packages)
    file_count = write_csv(index / "files.csv", file_columns, file_rows(sources, packages))
    hidden = [
        row for row in packages
        if row["record_type"] == "active" and row["user_0_installed"] == "true" and not row["user_0_pm_list_u"]
    ]
    hidden_count = write_csv(index / "not-listed-user-0.csv", columns, hidden)
    historical = [row for row in packages if row["record_type"] == "retained_name_only"]
    historical_count = write_csv(index / "retained-package-names.csv", columns, historical)
    for category in ("system", "updated_system", "other"):
        selected = [row for row in packages if row["record_type"] == "active" and row["category"] == category]
        write_csv(index / f"{category}-packages.csv", columns, selected)
    modules = [row for row in packages if row["record_type"] == "apex_module"]
    write_csv(index / "apex-modules.csv", columns, modules)
    clone = [row for row in packages if row["record_type"] == "active" and row["user_999_installed"] == "true"]
    write_csv(index / "installed-user-999.csv", columns, clone)
    system_count = write_csv(
        index / "system-files.csv",
        ["source_path", "scan_size", "partition", "extension", "category_by_name"],
        (row for filename in ("system-all-files.nul", "system-extra-files.nul") for row in system_file_rows(metadata / filename)),
    )
    CLIStyle.show(
        f"Indexed {package_count} package records, {file_count} files, "
        f"{hidden_count} omitted from user 0 listing, {historical_count} retained names, "
        f"and {system_count} system paths"
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (FileNotFoundError, OSError, ValueError, etree.ParseError) as exc:
        CLIStyle.show(f"Error: {type(exc).__name__}: {exc}", error=True)
        sys.exit(1)
