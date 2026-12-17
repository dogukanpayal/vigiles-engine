#!/usr/bin/env python3
"""PostInvocation hook that displays active context token count inline."""

import json
import os
import sys
import time

TAIL_WINDOWS = (65536, 262144, 1048576, 4194304)
MAX_FLUSH_ATTEMPTS = 9
FLUSH_RETRY_DELAY_SEC = 0.050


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
        if os.path.isfile(candidate):
            return candidate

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
        base_dir = artifact_dir.strip()
        for candidate in (
            os.path.join(base_dir, ".system_generated", "logs", "transcript.jsonl"),
            os.path.join(base_dir, "transcript.jsonl"),
        ):
            if os.path.isfile(candidate):
                return candidate
    return ""


def write_diag_record(payload, record):
    if os.environ.get("VIGILES_TOKEN_METER_DIAG", "").strip() == "0":
        return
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
    if not isinstance(artifact_dir, str) or not artifact_dir.strip():
        return
    base_dir = artifact_dir.strip()
    force_diag = os.environ.get("VIGILES_TOKEN_METER_DIAG", "").strip() == "1"
    if not force_diag and not os.path.isdir(os.path.join(base_dir, ".system_generated")):
        return
    try:
        scratch_dir = os.path.join(base_dir, "scratch")
        os.makedirs(scratch_dir, exist_ok=True)
        diag_path = os.path.join(scratch_dir, ".token_meter_diag.json")
        with open(diag_path, "wb") as f:
            f.write(json.dumps(record, ensure_ascii=False, indent=2).encode("utf-8"))
    except OSError:
        pass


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
    last_seen_step = None
    for attempt in range(MAX_FLUSH_ATTEMPTS):
        entry = read_latest_planner_response(transcript_path)
        if entry is not None:
            last_seen_step = parse_optional_int(entry.get("step_index"))
            if initial_num_steps is None:
                return entry, attempt + 1, last_seen_step
            if last_seen_step is not None and last_seen_step >= initial_num_steps:
                return entry, attempt + 1, last_seen_step
        if attempt < MAX_FLUSH_ATTEMPTS - 1:
            time.sleep(FLUSH_RETRY_DELAY_SEC)
    return None, MAX_FLUSH_ATTEMPTS, last_seen_step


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

    diag = {
        "ts": int(time.time()),
        "hookEventName": payload.get("hookEventName"),
        "invocationNum": payload.get("invocationNum"),
        "initialNumSteps": payload.get("initialNumSteps"),
        "transcriptPathArg": payload.get("transcriptPath"),
        "resolvedPath": "",
        "attempts": 0,
        "lastSeenStep": None,
        "hasToolCalls": None,
        "totalTokens": None,
        "label": None,
        "outcome": "init",
    }

    hook_event = str(payload.get("hookEventName") or "").strip()
    if hook_event and hook_event != "PostInvocation":
        diag["outcome"] = "skip_event"
        write_diag_record(payload, diag)
        return emit_empty()

    transcript_path = resolve_transcript_path(payload)
    diag["resolvedPath"] = transcript_path
    if not transcript_path:
        diag["outcome"] = "no_transcript"
        write_diag_record(payload, diag)
        return emit_empty()

    if not is_user_conversation(transcript_path):
        diag["outcome"] = "skip_subagent"
        write_diag_record(payload, diag)
        return emit_empty()

    initial_num_steps = parse_optional_int(payload.get("initialNumSteps"))
    entry, attempts, last_seen_step = find_fresh_planner_response(transcript_path, initial_num_steps)
    diag["attempts"] = attempts
    diag["lastSeenStep"] = last_seen_step
    if entry is None:
        diag["outcome"] = "stale_or_missing_step"
        write_diag_record(payload, diag)
        return emit_empty()

    if entry.get("tool_calls"):
        diag["hasToolCalls"] = True
        diag["outcome"] = "skip_tool_calls"
        write_diag_record(payload, diag)
        return emit_empty()
    diag["hasToolCalls"] = False

    status = str(entry.get("status") or "").strip().upper()
    if status in ("ERROR", "FAILED", "CANCELLED", "CANCELED"):
        diag["outcome"] = f"skip_status_{status.lower()}"
        write_diag_record(payload, diag)
        return emit_empty()

    in_tok = parse_optional_int(entry.get("input_tokens")) or 0
    cache_tok = parse_optional_int(entry.get("cache_read_tokens")) or 0
    if in_tok < 0 or cache_tok < 0:
        diag["outcome"] = "skip_negative_tokens"
        write_diag_record(payload, diag)
        return emit_empty()

    total_tokens = in_tok + cache_tok
    diag["totalTokens"] = total_tokens
    if total_tokens <= 0:
        diag["outcome"] = "skip_zero_tokens"
        write_diag_record(payload, diag)
        return emit_empty()

    label = format_token_label(total_tokens)
    diag["label"] = label
    diag["outcome"] = "emitted"
    write_diag_record(payload, diag)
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
