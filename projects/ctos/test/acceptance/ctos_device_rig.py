#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""Composable adb acceptance operations for the isolated ctOS QA package.

Every adb call carries an explicit ``-s SERIAL``. UI operations require the
window focus to be exactly ``im.majo.ctos.qa1008`` and the keyguard to be
dismissed; unknown focus or keyguard state is rejected. The UIAutomator
hierarchy is read from the device terminal (``/dev/tty``), never from a dump
file, and editable field values are redacted from everything this tool prints.

Only inspection and UI input commands are used: the rig never installs,
uninstalls, clears data, or changes device settings.
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import os
import re
import shlex
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from collections.abc import Sequence

DEBUG_MODE = False

EXPECTED_PRODUCT = "xagapro"
TARGET_PACKAGE = "im.majo.ctos.qa1008"

ADB_TIMEOUT_SECONDS = 120.0
DEFAULT_WAIT_TIMEOUT = 10.0
DEFAULT_WAIT_INTERVAL = 0.5
MAX_ASCII_INPUT = 200

PRODUCT_PROPERTIES = (
    "ro.product.name",
    "ro.product.device",
    "ro.product.vendor.name",
    "ro.product.vendor.device",
)

SAFE_ASCII_CHARS = frozenset(
    "abcdefghijklmnopqrstuvwxyz"
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    "0123456789"
    " ._:/@+-,="
)

KEY_EVENTS = {
    "enter": "66",
    "tab": "61",
    "escape": "111",
    "space": "62",
    "backspace": "67",
    "delete": "112",
    "arrow-up": "19",
    "arrow-down": "20",
    "arrow-left": "21",
    "arrow-right": "22",
    "home": "122",
    "end": "123",
    "page-up": "92",
    "page-down": "93",
}

KEY_COMBINATIONS = {
    "ctrl-a": ("113", "29"),
    "ctrl-c": ("113", "31"),
    "ctrl-d": ("113", "32"),
    "ctrl-e": ("113", "33"),
    "ctrl-l": ("113", "40"),
    "ctrl-r": ("113", "46"),
    "ctrl-u": ("113", "49"),
    "ctrl-w": ("113", "51"),
    "ctrl-z": ("113", "54"),
    "shift-tab": ("59", "61"),
}

KEY_NAMES = tuple(sorted(set(KEY_EVENTS) | set(KEY_COMBINATIONS)))

BOUNDS_PATTERN = re.compile(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]")
WINDOW_COMPONENT_PATTERN = re.compile(
    r"([A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)+)/"
)
SERVICE_BLOCK_PATTERN = re.compile(r"(?=^\s*\* ServiceRecord\{)", re.MULTILINE)
SERVICE_RECORD_PATTERN = re.compile(
    r"ServiceRecord\{[^\s]*\s+(?:u\d+\s+)?([^\s/]+)/([^\s}]+)"
)
KEYGUARD_FLAG_PATTERNS = (
    re.compile(r"\bmShowingLockscreen=(true|false)"),
    re.compile(r"\bmDreamingLockscreen=(true|false)"),
    re.compile(r"\bmKeyguardShowing=(true|false)"),
    re.compile(r"\bmKeyguardOccluded=(true|false)"),
)
KEYGUARD_DELEGATE_PATTERN = re.compile(
    r"(showing|showingAndNotOccluded|inputRestricted|occluded)=(true|false)"
)


class CLIStyle:
    """CLI output style shared by every command."""

    COLORS = {
        "TITLE": 7,
        "SUB_TITLE": 2,
        "CONTENT": 3,
        "EXAMPLE": 7,
        "WARNING": 4,
        "ERROR": 2,
    }

    @staticmethod
    def color(text: str = "", color: int = COLORS["CONTENT"]) -> str:
        """Apply one semantic color when stdout is an interactive terminal."""
        if not sys.stdout.isatty() or os.environ.get("NO_COLOR"):
            return text
        color_table = {
            0: "{}",
            1: "\033[1;30m{}\033[0m",
            2: "\033[1;31m{}\033[0m",
            3: "\033[1;32m{}\033[0m",
            4: "\033[1;33m{}\033[0m",
            5: "\033[1;34m{}\033[0m",
            6: "\033[1;35m{}\033[0m",
            7: "\033[1;36m{}\033[0m",
            8: "\033[1;37m{}\033[0m",
        }
        return color_table.get(color, "{}").format(text)


def debug(*parts: object) -> None:
    """Write one diagnostic line to stderr when logging is enabled."""
    if DEBUG_MODE:
        message = " ".join(str(part) for part in parts)
        print(
            CLIStyle.color(f"debug: {message}", CLIStyle.COLORS["SUB_TITLE"]),
            file=sys.stderr,
        )


class RigError(RuntimeError):
    """A rig precondition, adb call, or acceptance assertion failed."""


@dataclasses.dataclass(frozen=True)
class Node:
    """One visible UIAutomator node that belongs to the target package."""

    index: int
    parent: int | None
    class_name: str
    text: str
    content_desc: str
    resource_id: str
    bounds: tuple[int, int, int, int]
    clickable: bool
    enabled: bool
    focused: bool
    scrollable: bool
    password: bool
    editable: bool

    @property
    def center(self) -> tuple[int, int]:
        """Return the integer center of the node bounds."""
        left, top, right, bottom = self.bounds
        return (left + right) // 2, (top + bottom) // 2

    @property
    def sensitive(self) -> bool:
        """Whether the node can hold a user-entered value."""
        return self.editable or self.password


@dataclasses.dataclass(frozen=True)
class ServiceRecord:
    """One parsed ``dumpsys activity services`` record."""

    component: str
    package: str
    foreground: bool
    started: bool


def run_adb(
    serial: str,
    args: Sequence[str],
    *,
    check: bool = True,
    display_args: Sequence[str] | None = None,
) -> subprocess.CompletedProcess[str]:
    """Run one adb command with an explicit serial and captured output."""
    command = ["adb", "-s", serial, *args]
    shown = ["adb", "-s", serial, *(display_args if display_args is not None else args)]
    debug("$", " ".join(shlex.quote(part) for part in shown))
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            stdin=subprocess.DEVNULL,
            timeout=ADB_TIMEOUT_SECONDS,
            check=False,
        )
    except FileNotFoundError as exc:
        raise RigError("adb executable not found in PATH") from exc
    except subprocess.TimeoutExpired as exc:
        raise RigError(
            f"adb command timed out after {ADB_TIMEOUT_SECONDS:g}s"
        ) from exc
    if check and result.returncode != 0:
        raise RigError(f"adb command failed with exit {result.returncode}")
    return result


def device_properties(serial: str) -> dict[str, str]:
    """Read all device properties through one explicit-serial adb call."""
    output = run_adb(serial, ["shell", "getprop"]).stdout
    properties: dict[str, str] = {}
    for line in output.splitlines():
        match = re.fullmatch(r"\[([^\]]+)\]: \[(.*)\]", line.strip())
        if match is not None:
            properties[match.group(1)] = match.group(2)
    return properties


def ensure_online(serial: str) -> None:
    """Require the explicitly selected device to be online."""
    result = run_adb(serial, ["get-state"], check=False)
    if result.returncode != 0 or result.stdout.strip() != "device":
        raise RigError("adb device is unavailable")


def ensure_product(serial: str) -> dict[str, str]:
    """Require the expected product identity and return its observed values."""
    properties = device_properties(serial)
    identity = {name: properties.get(name, "") for name in PRODUCT_PROPERTIES}
    values = {value.strip().lower() for value in identity.values() if value.strip()}
    if EXPECTED_PRODUCT not in values:
        raise RigError(f"unexpected product: expected {EXPECTED_PRODUCT!r}")
    return identity


def ensure_package_installed(serial: str) -> None:
    """Require the isolated QA package to be installed without changing it."""
    output = run_adb(serial, ["shell", "pm", "path", TARGET_PACKAGE]).stdout
    if not output.strip():
        raise RigError(f"package {TARGET_PACKAGE!r} is not installed")


def _first_line_containing(text: str, needle: str) -> str | None:
    """Return the first line containing ``needle``."""
    for line in text.splitlines():
        if needle in line:
            return line
    return None


def focused_package(window_dump: str) -> str | None:
    """Resolve the package owning ``mCurrentFocus``, or None when unknown."""
    line = _first_line_containing(window_dump, "mCurrentFocus=")
    if line is None:
        return None
    match = WINDOW_COMPONENT_PATTERN.search(line)
    if match is None:
        return None
    return match.group(1)


def _keyguard_delegate_fields(output: str) -> dict[str, bool]:
    """Read the first explicit fields of the KeyguardServiceDelegate block."""
    fields: dict[str, bool] = {}
    in_section = False
    for line in output.splitlines():
        stripped = line.strip()
        if not in_section:
            if stripped.startswith("KeyguardServiceDelegate"):
                in_section = True
            continue
        if not stripped:
            continue
        if line.startswith("  ") and not line.startswith("    "):
            break
        match = KEYGUARD_DELEGATE_PATTERN.fullmatch(stripped)
        if match is not None and match.group(1) not in fields:
            fields[match.group(1)] = match.group(2) == "true"
    return fields


def _keyguard_states(output: str) -> list[bool]:
    """Collect every explicit keyguard signal from one dumpsys output."""
    states: list[bool] = []
    for pattern in KEYGUARD_FLAG_PATTERNS:
        match = pattern.search(output)
        if match is not None:
            states.append(match.group(1) == "true")
    delegate = _keyguard_delegate_fields(output)
    for name in ("showing", "showingAndNotOccluded", "inputRestricted", "occluded"):
        if name in delegate:
            states.append(delegate[name])
    return states


def keyguard_locked(serial: str, window_dump: str) -> bool | None:
    """Return keyguard lock state, or None when no explicit state is known."""
    states = _keyguard_states(window_dump)
    if not states:
        policy_dump = run_adb(
            serial, ["shell", "dumpsys", "window", "policy"]
        ).stdout
        states = _keyguard_states(policy_dump)
    if not states:
        return None
    return any(states)


def ensure_foreground(serial: str) -> None:
    """Require dismissed keyguard and exact target-package window focus."""
    window_dump = run_adb(serial, ["shell", "dumpsys", "window"]).stdout
    locked = keyguard_locked(serial, window_dump)
    if locked is None:
        raise RigError("keyguard state is unknown")
    if locked:
        raise RigError("keyguard is still showing")
    package = focused_package(window_dump)
    if package is None:
        raise RigError("foreground focus is unknown")
    if package != TARGET_PACKAGE:
        raise RigError("foreground focus does not match the isolated QA package")


def parse_bounds(raw: str) -> tuple[int, int, int, int] | None:
    """Parse ``[left,top][right,bottom]`` and reject empty rectangles."""
    match = BOUNDS_PATTERN.fullmatch(raw.strip())
    if match is None:
        return None
    left, top, right, bottom = (int(value) for value in match.groups())
    if right <= left or bottom <= top:
        return None
    return left, top, right, bottom


def extract_hierarchy_xml(raw: str) -> str:
    """Extract the hierarchy XML from UIAutomator terminal output."""
    start = raw.find("<hierarchy")
    end = raw.rfind("</hierarchy>")
    if start < 0 or end < start:
        raise RigError("UIAutomator did not return a hierarchy")
    return raw[start : end + len("</hierarchy>")]


def _node_from_element(
    element: ET.Element,
    index: int,
    parent: int | None,
) -> Node | None:
    """Convert one target-package XML element into a visible node."""
    if element.tag != "node" or element.get("package") != TARGET_PACKAGE:
        return None
    if element.get("visible-to-user") == "false":
        return None
    bounds = parse_bounds(element.get("bounds", ""))
    if bounds is None:
        return None

    class_name = element.get("class", "")
    return Node(
        index=index,
        parent=parent,
        class_name=class_name,
        text=element.get("text", ""),
        content_desc=element.get("content-desc", ""),
        resource_id=element.get("resource-id", ""),
        bounds=bounds,
        clickable=element.get("clickable") == "true",
        enabled=element.get("enabled") == "true",
        focused=element.get("focused") == "true",
        scrollable=element.get("scrollable") == "true",
        password=element.get("password") == "true",
        editable=class_name.endswith("EditText"),
    )


def parse_visible_nodes(xml_text: str) -> list[Node]:
    """Parse visible target-package nodes in document order."""
    try:
        root = ET.fromstring(xml_text)
    except ET.ParseError as exc:
        raise RigError("UIAutomator hierarchy is not valid XML") from exc

    nodes: list[Node] = []
    stack: list[tuple[ET.Element, int | None]] = [(root, None)]
    while stack:
        element, parent = stack.pop()
        node = _node_from_element(element, len(nodes), parent)
        current_parent = parent
        if node is not None:
            nodes.append(node)
            current_parent = node.index
        for child in reversed(list(element)):
            stack.append((child, current_parent))
    return nodes


def dump_visible_nodes(serial: str) -> list[Node]:
    """Read and parse the hierarchy from the device terminal, not a file."""
    result = run_adb(
        serial,
        ["shell", "-tt", "uiautomator", "dump", "/dev/tty"],
    )
    return parse_visible_nodes(extract_hierarchy_xml(result.stdout))


def matches_text(node: Node, needle: str, *, contains: bool = False) -> bool:
    """Match text or content description against the requested label."""
    values = (node.text, node.content_desc)
    if contains:
        return any(needle in value for value in values)
    return any(value == needle for value in values)


def node_payload(node: Node) -> dict[str, object]:
    """Return a printable node record with editable values redacted."""
    hidden = node.sensitive
    return {
        "index": node.index,
        "class": node.class_name,
        "text": "<redacted>" if hidden else node.text,
        "desc": "<redacted>" if hidden else node.content_desc,
        "resource": node.resource_id,
        "bounds": list(node.bounds),
        "clickable": node.clickable,
        "enabled": node.enabled,
        "focused": node.focused,
        "scrollable": node.scrollable,
        "redacted": hidden,
    }


def format_node(node: Node) -> str:
    """Render one node as a single readable line."""
    payload = node_payload(node)
    text = json.dumps(payload["text"], ensure_ascii=False)
    desc = json.dumps(payload["desc"], ensure_ascii=False)
    flags = [
        name
        for name in ("clickable", "enabled", "focused", "scrollable")
        if bool(payload[name])
    ]
    flag_text = ",".join(flags) if flags else "-"
    left, top, right, bottom = node.bounds
    return (
        f"#{node.index} {node.class_name} text={text} desc={desc} "
        f"id={node.resource_id or '-'} bounds=[{left},{top}][{right},{bottom}] "
        f"flags={flag_text}"
    )


def resolve_click_target(nodes: Sequence[Node], node: Node) -> Node:
    """Prefer the node itself, then its nearest clickable ancestor."""
    if node.clickable and node.enabled:
        return node
    parent = node.parent
    while parent is not None:
        candidate = nodes[parent]
        if candidate.clickable and candidate.enabled:
            return candidate
        parent = candidate.parent
    return node


def click_text(
    serial: str,
    needle: str,
    *,
    contains: bool,
    index: int,
) -> Node:
    """Tap the requested match and return the node that was tapped."""
    nodes = dump_visible_nodes(serial)
    matches = [
        node
        for node in nodes
        if node.enabled and matches_text(node, needle, contains=contains)
    ]
    if index >= len(matches):
        raise RigError(
            f"text match index {index} out of range ({len(matches)} matches)"
        )
    target = resolve_click_target(nodes, matches[index])
    ensure_foreground(serial)
    x, y = target.center
    run_adb(serial, ["shell", "input", "tap", str(x), str(y)])
    return target


def wait_for_text(
    serial: str,
    needle: str,
    *,
    contains: bool,
    gone: bool,
    timeout: float,
    interval: float,
) -> float:
    """Poll the hierarchy until the text appears or disappears."""
    started = time.monotonic()
    deadline = started + timeout
    while True:
        nodes = dump_visible_nodes(serial)
        found = any(
            matches_text(node, needle, contains=contains) for node in nodes
        )
        if found != gone:
            return time.monotonic() - started
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            state = "disappear" if gone else "appear"
            raise RigError(f"text did not {state} within {timeout:g}s")
        time.sleep(min(interval, remaining))


def validate_ascii_input(value: str) -> str:
    """Validate synthetic ASCII and encode spaces for ``input text``."""
    if not value:
        raise RigError("input text must not be empty")
    if len(value) > MAX_ASCII_INPUT:
        raise RigError(f"input text exceeds {MAX_ASCII_INPUT} characters")
    if any(character not in SAFE_ASCII_CHARS for character in value):
        raise RigError("input text contains characters outside the safe ASCII set")
    return value.replace(" ", "%s")


def send_ascii_input(serial: str, value: str) -> None:
    """Type validated synthetic ASCII without logging its value."""
    payload = validate_ascii_input(value)
    run_adb(
        serial,
        ["shell", "input", "text", payload],
        display_args=["shell", "input", "text", "<redacted>"],
    )


def send_key(serial: str, name: str, repeat: int) -> None:
    """Re-confirm the target before every key, optionally repeated."""
    for _ in range(repeat):
        ensure_foreground(serial)
        event = KEY_EVENTS.get(name)
        if event is not None:
            run_adb(serial, ["shell", "input", "keyevent", event])
            continue
        combination = KEY_COMBINATIONS.get(name)
        if combination is None:
            raise RigError(f"unknown key {name!r}")
        run_adb(
            serial,
            ["shell", "input", "keycombination", *combination],
        )


def parse_services(output: str) -> list[ServiceRecord]:
    """Parse service records and their foreground/started state."""
    records: list[ServiceRecord] = []
    for block in SERVICE_BLOCK_PATTERN.split(output):
        header = SERVICE_RECORD_PATTERN.search(block)
        if header is None:
            continue
        package = header.group(1)
        foreground_values = re.findall(r"isForeground=(true|false)", block)
        foreground = bool(foreground_values) and foreground_values[-1] == "true"
        if not foreground_values and re.search(r"foregroundId=[1-9]\d*", block):
            foreground = True
        records.append(
            ServiceRecord(
                component=f"{package}/{header.group(2)}",
                package=package,
                foreground=foreground,
                started="startRequested=true" in block,
            )
        )
    return records


def check_service(
    serial: str,
    state: str,
    name: str | None,
) -> list[ServiceRecord]:
    """Assert a service state for the target package."""
    output = run_adb(
        serial,
        ["shell", "dumpsys", "activity", "services", TARGET_PACKAGE],
    ).stdout
    records = [
        record
        for record in parse_services(output)
        if record.package == TARGET_PACKAGE
        and (name is None or name in record.component)
    ]
    if state == "stopped":
        if records:
            components = ", ".join(record.component for record in records)
            raise RigError(f"service is still present: {components}")
        return []
    if state == "foreground":
        selected = [record for record in records if record.foreground]
    else:
        selected = [
            record for record in records if record.started or record.foreground
        ]
    if not selected:
        raise RigError(f"no service in state {state!r} for {TARGET_PACKAGE}")
    return selected


def command_preflight(args: argparse.Namespace) -> int:
    """Validate device, product, package and foreground in one operation."""
    ensure_online(args.serial)
    identity = ensure_product(args.serial)
    ensure_package_installed(args.serial)
    ensure_foreground(args.serial)
    if args.json:
        payload = {
            "serial": args.serial,
            "product": EXPECTED_PRODUCT,
            "identity": identity,
            "package": TARGET_PACKAGE,
            "foreground": True,
        }
        print(json.dumps(payload, ensure_ascii=False))
    else:
        print(
            CLIStyle.color(
                f"preflight: ok serial={args.serial} "
                f"product={EXPECTED_PRODUCT} package={TARGET_PACKAGE}",
                CLIStyle.COLORS["CONTENT"],
            )
        )
    return 0


def command_foreground(args: argparse.Namespace) -> int:
    """Assert that the isolated QA package is in the foreground."""
    ensure_product(args.serial)
    ensure_foreground(args.serial)
    if args.json:
        print(json.dumps({"package": TARGET_PACKAGE, "foreground": True}))
    else:
        print(
            CLIStyle.color(
                f"foreground: ok package={TARGET_PACKAGE}",
                CLIStyle.COLORS["CONTENT"],
            )
        )
    return 0


def command_nodes(args: argparse.Namespace) -> int:
    """List visible target-package nodes with editable values redacted."""
    ensure_product(args.serial)
    ensure_foreground(args.serial)
    nodes = dump_visible_nodes(args.serial)
    if args.clickable:
        nodes = [node for node in nodes if node.clickable]
    if args.text is not None:
        nodes = [
            node
            for node in nodes
            if matches_text(node, args.text, contains=args.contains)
        ]
    if args.json:
        print(json.dumps([node_payload(node) for node in nodes], ensure_ascii=False))
    else:
        for node in nodes:
            print(format_node(node))
    return 0


def command_click(args: argparse.Namespace) -> int:
    """Click a visible text label in the foreground QA package."""
    ensure_product(args.serial)
    ensure_foreground(args.serial)
    target = click_text(
        args.serial,
        args.text,
        contains=args.contains,
        index=args.index,
    )
    x, y = target.center
    print(
        CLIStyle.color(
            f"click: ok target=#{target.index} class={target.class_name} "
            f"center={x},{y}",
            CLIStyle.COLORS["CONTENT"],
        )
    )
    return 0


def command_wait(args: argparse.Namespace) -> int:
    """Wait until a label appears or disappears."""
    ensure_product(args.serial)
    ensure_foreground(args.serial)
    elapsed = wait_for_text(
        args.serial,
        args.text,
        contains=args.contains,
        gone=args.gone,
        timeout=args.timeout,
        interval=args.interval,
    )
    print(
        CLIStyle.color(
            f"wait: ok after {elapsed:.1f}s",
            CLIStyle.COLORS["CONTENT"],
        )
    )
    return 0


def command_input(args: argparse.Namespace) -> int:
    """Type synthetic ASCII into the focused field."""
    ensure_product(args.serial)
    ensure_foreground(args.serial)
    send_ascii_input(args.serial, args.text)
    print(
        CLIStyle.color(
            f"input: ok chars={len(args.text)}",
            CLIStyle.COLORS["CONTENT"],
        )
    )
    return 0


def command_key(args: argparse.Namespace) -> int:
    """Send terminal keys, re-confirming the target before each one."""
    ensure_product(args.serial)
    send_key(args.serial, args.name, args.repeat)
    print(
        CLIStyle.color(
            f"key: ok name={args.name} repeat={args.repeat}",
            CLIStyle.COLORS["CONTENT"],
        )
    )
    return 0


def command_service(args: argparse.Namespace) -> int:
    """Assert foreground, running or stopped service state."""
    ensure_product(args.serial)
    records = check_service(args.serial, args.state, args.name)
    if args.json:
        print(
            json.dumps(
                [dataclasses.asdict(record) for record in records],
                ensure_ascii=False,
            )
        )
    elif records:
        for record in records:
            state = "foreground" if record.foreground else "running"
            print(
                CLIStyle.color(
                    f"service: ok state={state} component={record.component}",
                    CLIStyle.COLORS["CONTENT"],
                )
            )
    else:
        print(
            CLIStyle.color(
                f"service: ok state={args.state}",
                CLIStyle.COLORS["CONTENT"],
            )
        )
    return 0


def _add_json_flag(parser: argparse.ArgumentParser) -> None:
    """Add the common machine-readable output flag."""
    parser.add_argument(
        "--json",
        action="store_true",
        help="emit machine-readable JSON instead of text lines",
    )


def _non_negative_int(raw: str) -> int:
    """Argparse type for a zero-based index."""
    value = int(raw)
    if value < 0:
        raise argparse.ArgumentTypeError("must be >= 0")
    return value


def _positive_int(raw: str) -> int:
    """Argparse type for a repeat count."""
    value = int(raw)
    if value < 1:
        raise argparse.ArgumentTypeError("must be >= 1")
    return value


def _positive_float(raw: str) -> float:
    """Argparse type for a duration."""
    value = float(raw)
    if value <= 0:
        raise argparse.ArgumentTypeError("must be > 0")
    return value


def build_parser() -> argparse.ArgumentParser:
    """Build the composable subcommand parser."""
    parser = argparse.ArgumentParser(
        prog="ctos_device_rig.py",
        description=(
            "Composable adb acceptance operations for the isolated ctOS QA "
            "package. Every adb call uses the explicit serial."
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "Examples:\n"
            "  ctos_device_rig.py -s SERIAL preflight\n"
            "  ctos_device_rig.py -s SERIAL nodes --clickable\n"
            "  ctos_device_rig.py -s SERIAL click --text LABEL\n"
            "  ctos_device_rig.py -s SERIAL key ctrl-c --repeat 3\n"
            "  ctos_device_rig.py -s SERIAL service --state foreground\n"
        ),
    )
    parser.add_argument(
        "-s",
        "--serial",
        required=True,
        metavar="SERIAL",
        help="explicit adb device serial used by every adb call",
    )
    parser.add_argument(
        "--log",
        action="store_true",
        help="print adb commands and diagnostics to stderr",
    )
    commands = parser.add_subparsers(
        dest="command",
        required=True,
        metavar="COMMAND",
        help="acceptance operation to run",
    )

    preflight = commands.add_parser(
        "preflight",
        help="validate device, product, package and foreground",
        description="Validate the authorized device and the isolated foreground build.",
    )
    _add_json_flag(preflight)
    preflight.set_defaults(handler=command_preflight)

    foreground = commands.add_parser(
        "foreground",
        help="assert the isolated QA package is in front",
        description="Assert target-package window focus with the keyguard dismissed.",
    )
    _add_json_flag(foreground)
    foreground.set_defaults(handler=command_foreground)

    nodes = commands.add_parser(
        "nodes",
        help="list visible target-package nodes",
        description=(
            "Read the UIAutomator hierarchy from /dev/tty and list visible "
            "target-package nodes. Editable values are redacted."
        ),
    )
    nodes.add_argument(
        "--text",
        metavar="TEXT",
        help="only keep nodes matching this text or content description",
    )
    nodes.add_argument(
        "--contains",
        action="store_true",
        help="match a substring instead of the exact text",
    )
    nodes.add_argument(
        "--clickable",
        action="store_true",
        help="only keep clickable nodes",
    )
    _add_json_flag(nodes)
    nodes.set_defaults(handler=command_nodes)

    click = commands.add_parser(
        "click",
        help="click a visible text label",
        description="Tap the center of a matching visible node.",
    )
    click.add_argument(
        "--text",
        required=True,
        metavar="TEXT",
        help="exact visible text or content description (Chinese supported)",
    )
    click.add_argument(
        "--contains",
        action="store_true",
        help="match a substring instead of the exact text",
    )
    click.add_argument(
        "--index",
        type=_non_negative_int,
        default=0,
        metavar="N",
        help="zero-based match to click when several are visible",
    )
    click.set_defaults(handler=command_click)

    wait = commands.add_parser(
        "wait",
        help="wait for a label to appear or disappear",
        description="Poll the hierarchy until an acceptance condition is met.",
    )
    wait.add_argument(
        "--text",
        required=True,
        metavar="TEXT",
        help="visible text or content description to observe",
    )
    wait.add_argument(
        "--contains",
        action="store_true",
        help="match a substring instead of the exact text",
    )
    wait.add_argument(
        "--gone",
        action="store_true",
        help="wait until the text disappears instead of appearing",
    )
    wait.add_argument(
        "--timeout",
        type=_positive_float,
        default=DEFAULT_WAIT_TIMEOUT,
        metavar="SECONDS",
        help=f"maximum wait (default: {DEFAULT_WAIT_TIMEOUT:g})",
    )
    wait.add_argument(
        "--interval",
        type=_positive_float,
        default=DEFAULT_WAIT_INTERVAL,
        metavar="SECONDS",
        help=f"poll interval (default: {DEFAULT_WAIT_INTERVAL:g})",
    )
    wait.set_defaults(handler=command_wait)

    text_input = commands.add_parser(
        "input",
        help="type synthetic ASCII",
        description=(
            "Type synthetic ASCII through the focused field. Spaces are "
            "encoded for input text; the value is never echoed."
        ),
    )
    text_input.add_argument(
        "--text",
        required=True,
        metavar="ASCII",
        help="safe ASCII payload (letters, digits, space, ._:/@+-,=)",
    )
    text_input.set_defaults(handler=command_input)

    key = commands.add_parser(
        "key",
        help="send a terminal key",
        description=(
            "Send one keyevent or keycombination, re-confirming the target "
            "before every repeat."
        ),
    )
    key.add_argument(
        "name",
        choices=KEY_NAMES,
        metavar="KEY",
        help="key name, such as enter, tab, escape, arrow-up or ctrl-c",
    )
    key.add_argument(
        "--repeat",
        type=_positive_int,
        default=1,
        metavar="N",
        help="send the key N times (default: 1)",
    )
    key.set_defaults(handler=command_key)

    service = commands.add_parser(
        "service",
        help="assert service state",
        description=(
            "Assert the state of a target-package service. Foreground "
            "assertions read isForeground from dumpsys activity services."
        ),
    )
    service.add_argument(
        "--state",
        choices=("foreground", "running", "stopped"),
        default="foreground",
        help="expected state (default: foreground)",
    )
    service.add_argument(
        "--name",
        metavar="SUBSTRING",
        default=None,
        help="restrict assertions to components containing this substring",
    )
    _add_json_flag(service)
    service.set_defaults(handler=command_service)

    return parser


def main(argv: Sequence[str] | None = None) -> int:
    """Parse arguments and dispatch one acceptance operation."""
    global DEBUG_MODE
    parser = build_parser()
    args = parser.parse_args(argv)
    DEBUG_MODE = bool(args.log)
    try:
        if not args.serial.strip():
            raise RigError("serial must not be empty")
        return int(args.handler(args))
    except RigError as exc:
        print(
            CLIStyle.color(f"error: {exc}", CLIStyle.COLORS["ERROR"]),
            file=sys.stderr,
        )
        return 1
    except KeyboardInterrupt:
        print(
            CLIStyle.color("interrupted", CLIStyle.COLORS["WARNING"]),
            file=sys.stderr,
        )
        return 130
    except Exception as exc:
        print(
            CLIStyle.color(
                f"error: unexpected {type(exc).__name__}",
                CLIStyle.COLORS["ERROR"],
            ),
            file=sys.stderr,
        )
        return 1


if __name__ == "__main__":
    sys.exit(main())
