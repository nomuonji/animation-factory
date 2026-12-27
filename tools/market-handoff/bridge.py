#!/usr/bin/env python3
"""Bind an explicitly selected My Portal video handoff to a Shorts v3 brief.

Local editorial preflight only. No network, rendering, publication or scheduling.
"""
from __future__ import annotations

import argparse
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "shorts"))
import brief as shorts_brief  # noqa: E402


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def canonical(value: object) -> bytes:
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()


def required(value: object, name: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"{name} is required")
    return value.strip()


def read_handoff(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    # Accept the direct handoff or the envelope returned by consumer_model_get.
    if isinstance(data, dict) and "handoff" in data:
        data = data["handoff"]
    if not isinstance(data, dict) or data.get("destination") != "video":
        raise ValueError("a video handoff is required")
    model = data.get("model") or {}
    required(model.get("id"), "model.id")
    if not re.fullmatch(r"\d+(?:\.\d+){0,2}", str(model.get("version", ""))):
        raise ValueError("an exact model version is required")
    if type(model.get("revision")) is not int or model["revision"] < 1:
        raise ValueError("a model revision is required")
    if model.get("status") != "active":
        raise ValueError("the selected model must be active")
    cases = data.get("cases")
    if not isinstance(cases, list) or not 1 <= len(cases) <= 5:
        raise ValueError("one to five source-local cases are required")
    seen = set()
    for case in cases:
        cid = required(case.get("id"), "case.id")
        if cid in seen:
            raise ValueError("duplicate case id")
        seen.add(cid)
        url = urlsplit(required(case.get("sourceUrl"), "case.sourceUrl"))
        if url.scheme not in ("http", "https") or not url.hostname or url.username or url.password:
            raise ValueError("case.sourceUrl must be an HTTP(S) URL without credentials")
        checked = required(case.get("checkedAt"), "case.checkedAt")
        try:
            datetime.fromisoformat(checked.replace("Z", "+00:00"))
        except ValueError as error:
            raise ValueError("case.checkedAt must be an ISO date or timestamp") from error
        required(case.get("limit"), "case.limit")
    return data


def make_receipt(brief_path: Path, handoff_path: Path, control: str,
                 decision: str, measure: str) -> dict:
    brief = shorts_brief.load(brief_path)
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{2,63}", brief["id"]):
        raise ValueError("invalid brief id")
    handoff = read_handoff(handoff_path)
    model = handoff["model"]
    receipt = {
        "schema": "shorts-market-handoff/v1",
        "brief": {"id": brief["id"], "sha256": digest(brief_path.read_bytes())},
        "handoffSha256": digest(canonical(handoff)),
        "model": {k: model.get(k) for k in ("id", "version", "revision", "role")},
        "cases": [{k: c.get(k) for k in
                   ("id", "sourceId", "sourceUrl", "checkedAt", "evidenceLabel",
                    "limit", "steps", "warnings", "stepsTruncated")}
                  for c in handoff["cases"]],
        "applicationHypotheses": handoff.get("applicationHypotheses") or [],
        "applicationsTruncated": bool(handoff.get("applicationsTruncated")),
        "distribution": handoff.get("distribution"),
        "control": required(control, "control"),
        "decision": required(decision, "decision"),
        "measure": required(measure, "measure"),
        "warnings": handoff.get("warnings") or [],
        "authorization": "none",
    }
    receipt["receiptSha256"] = digest(canonical(receipt))
    return receipt


def save_private(receipt: dict, root: Path = ROOT) -> Path:
    base = root.resolve()
    folder = base / ".private" / "market-handoffs"
    if not folder.resolve().is_relative_to(base / ".private"):
        raise ValueError("private output directory must remain inside .private")
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    path = folder / (receipt["brief"]["id"] + "-" + receipt["receiptSha256"][:16] + ".json")
    content = json.dumps(receipt, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        if path.is_symlink() or path.read_text(encoding="utf-8") != content:
            raise ValueError("existing receipt differs")
        return path
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(content)
    except BaseException:
        path.unlink(missing_ok=True)
        raise
    return path


def verify_receipt(brief_path: Path, receipt_path: Path, handoff_path: Path | None = None) -> None:
    brief = shorts_brief.load(brief_path)
    receipt = json.loads(receipt_path.read_text(encoding="utf-8"))
    checksum = receipt.pop("receiptSha256", None)
    if receipt.get("schema") != "shorts-market-handoff/v1" or digest(canonical(receipt)) != checksum:
        raise ValueError("invalid receipt or receipt checksum")
    if receipt.get("brief") != {"id": brief["id"], "sha256": digest(brief_path.read_bytes())}:
        raise ValueError("brief changed; record a new editorial decision")
    if handoff_path is not None and digest(canonical(read_handoff(handoff_path))) != receipt["handoffSha256"]:
        raise ValueError("handoff changed; record a new editorial decision")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    record = commands.add_parser("record")
    for name in ("brief", "handoff"):
        record.add_argument("--" + name, required=True, type=Path)
    for name in ("control", "decision", "measure"):
        record.add_argument("--" + name, required=True)
    verify = commands.add_parser("verify")
    for name in ("brief", "receipt"):
        verify.add_argument("--" + name, required=True, type=Path)
    verify.add_argument("--handoff", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "record":
            print(save_private(make_receipt(args.brief, args.handoff, args.control,
                                            args.decision, args.measure)))
        else:
            verify_receipt(args.brief, args.receipt, args.handoff)
            print("Receipt matches the current brief.")
    except (ValueError, OSError, TypeError, KeyError, AttributeError) as error:
        print(f"market handoff: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
