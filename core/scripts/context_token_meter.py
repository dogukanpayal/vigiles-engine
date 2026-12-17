#!/usr/bin/env python3
"""PostInvocation hook that displays active context token count inline."""

import json
import os
import sys
import time

TAIL_WINDOWS = (65536, 262144, 1048576, 4194304)
MAX_FLUSH_ATTEMPTS = 3
FLUSH_RETRY_DELAY_SEC = 0.025


def emit_empty():
    sys.stdout.buffer.write(b"{}\n")
    sys.stdout.buffer.flush()
    return 0


def emit_json(data):
    encoded = (json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    sys.stdout.buffer.write(encoded)
    sys.stdout.buffer.flush()
    return 0


def parse_stdin_payload():
    raw = sys.stdin.buffer.read()
    if not raw:
        return None
    text = raw.decode("utf-8", errors="replace").lstrip("\ufeff").strip()
    if not text:
        return None
    try:
        data = json.loads(text)
    except ValueError:
        return None
    return data if isinstance(data, dict) else None


def resolve_transcript_path(payload):
    direct = payload.get("transcriptPath")
    if isinstance(direct, str) and direct.strip():
        candidate = direct.strip()
        return candidate if os.path.isfile(candidate) else ""

    artifact_dir = payload.get("artifactDirectoryPath")
    if not isinstance(artifact_dir, str) or not artifact_dir.strip():
        cid = payload.get("conversationId")
        if isinstance(cid, str) and cid.strip():
            artifact_dir = os.path.join(
                os.path.expanduser("~"),
                ".gemini",
                "antigravity",
                "brain",
                cid.strip(),
            )
    if isinstance(artifact_dir, str) and artifact_dir.strip():
        fallback = os.path.join(artifact_dir.strip(), ".system_generated", "logs", "transcript.jsonl")
        if os.path.isfile(fallback):
            return fallback
    return ""


def is_user_conversation(transcript_path):
    try:
        with open(transcript_path, "rb") as f:
            for idx in range(10):
                line = f.readline()
                if not line:
                    break
                text = line.decode("utf-8", errors="replace")
                if idx == 0:
                    text = text.lstrip("\ufeff")
                text = text.strip()
                if not text:
                    continue
                try:
                    entry = json.loads(text)
                except ValueError:
                    continue
                if not isinstance(entry, dict):
                    continue
                entry_type = entry.get("type")
                source = entry.get("source")
                if entry_type == "USER_INPUT" or source == "USER_EXPLICIT":
                    return True
                if idx == 0 and entry_type == "SYSTEM_MESSAGE":
                    content = str(entry.get("content") or "")
                    if "not actually sent by the user" in content:
                        return False
    except OSError:
        return False
    return False


def read_latest_planner_response(transcript_path):
    try:
        file_size = os.path.getsize(transcript_path)
    except OSError:
        return None
    if file_size <= 0:
        return None

    with open(transcript_path, "rb") as f:
        for window in TAIL_WINDOWS:
            offset = max(0, file_size - window)
            f.seek(offset)
            chunk = f.read(file_size - offset)
            if not chunk:
                return None

            if offset > 0:
                first_nl = chunk.find(b"\n")
                if first_nl == -1:
                    continue
                chunk = chunk[first_nl + 1 :]

            for raw_line in reversed(chunk.splitlines()):
                stripped = raw_line.strip()
                if not stripped or b"PLANNER_RESPONSE" not in stripped:
                    continue
                try:
                    entry = json.loads(stripped.decode("utf-8", errors="replace").lstrip("\ufeff"))
                except ValueError:
                    continue
                if isinstance(entry, dict) and entry.get("type") == "PLANNER_RESPONSE":
                    return entry

            if offset == 0:
                return None
    return None


def parse_optional_int(value):
    if value is None or isinstance(value, bool):
        return None
    try:
        return int(value)
    except (TypeError, ValueError):
        return None


def find_fresh_planner_response(transcript_path, initial_num_steps):
    for attempt in range(MAX_FLUSH_ATTEMPTS):
        entry = read_latest_planner_response(transcript_path)
        if entry is not None:
            if initial_num_steps is None:
                return entry
            step_idx = parse_optional_int(entry.get("step_index"))
            if step_idx is not None and step_idx >= initial_num_steps:
                return entry
        if attempt < MAX_FLUSH_ATTEMPTS - 1:
            time.sleep(FLUSH_RETRY_DELAY_SEC)
    return None


def format_token_label(total_tokens):
    if total_tokens < 1000:
        return f"Token: {total_tokens}"
    rounded_k = (total_tokens + 500) // 1000
    return f"Token: {rounded_k}K"


def main():
    if os.environ.get("VIGILES_TOKEN_METER", "").strip() == "0":
        return emit_empty()

    payload = parse_stdin_payload()
    if payload is None:
        return emit_empty()

    hook_event = str(payload.get("hookEventName") or "").strip()
    if hook_event and hook_event != "PostInvocation":
        return emit_empty()

    transcript_path = resolve_transcript_path(payload)
    if not transcript_path:
        return emit_empty()

    if not is_user_conversation(transcript_path):
        return emit_empty()

    initial_num_steps = parse_optional_int(payload.get("initialNumSteps"))
    entry = find_fresh_planner_response(transcript_path, initial_num_steps)
    if entry is None:
        return emit_empty()

    if entry.get("tool_calls"):
        return emit_empty()

    status = str(entry.get("status") or "").strip().upper()
    if status in ("ERROR", "FAILED", "CANCELLED", "CANCELED"):
        return emit_empty()

    in_tok = parse_optional_int(entry.get("input_tokens")) or 0
    cache_tok = parse_optional_int(entry.get("cache_read_tokens")) or 0
    if in_tok < 0 or cache_tok < 0:
        return emit_empty()

    total_tokens = in_tok + cache_tok
    if total_tokens <= 0:
        return emit_empty()

    label = format_token_label(total_tokens)
    return emit_json(
        {
            "injectSteps": [
                {
                    "systemMessage": {
                        "systemMessage": "",
                        "metadata": {
                            "user_markdown": label,
                        },
                    }
                }
            ],
            "terminationBehavior": "",
        }
    )


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        try:
            sys.stdout.buffer.write(b"{}\n")
            sys.stdout.buffer.flush()
        except Exception:
            pass
        sys.exit(0)
