#!/usr/bin/env python3
"""End-to-end JSON-RPC 2.0 stdio test suite for update-all-mcp."""

from __future__ import annotations

import json
import os
import pathlib
import stat
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MCP_BIN = ROOT / "bin" / "update-all-mcp"


def run_rpc_session(messages: list[dict], env: dict[str, str]) -> list[dict]:
    stdin_payload = "\n".join(json.dumps(m) for m in messages) + "\n"
    proc = subprocess.run(
        [str(MCP_BIN)],
        input=stdin_payload,
        capture_output=True,
        text=True,
        timeout=30,
        env=env,
    )
    if proc.returncode != 0:
        raise AssertionError(f"MCP server exited {proc.returncode}: {proc.stderr}")
    responses = []
    for line in proc.stdout.splitlines():
        line = line.strip()
        if line:
            responses.append(json.loads(line))
    return responses


def main() -> int:
    passed = 0

    def check(cond: bool, msg: str) -> None:
        nonlocal passed
        if not cond:
            raise AssertionError(msg)
        passed += 1

    with tempfile.TemporaryDirectory(prefix="ua-mcp-test-") as td:
        tmp = pathlib.Path(td)
        fake_home = tmp / "home"
        fake_home.mkdir()
        state_home = tmp / "state"
        config_home = tmp / "config"
        cache_home = tmp / "cache"

        # Create a small fast mock update-all executable so MCP tests run in <2s and never touch the real host
        mock_ua = tmp / "mock-update-all"
        mock_log_dir = state_home / "update-all" / "safety-logs"
        mock_ua.write_text(
            "#!/usr/bin/env bash\n"
            "set -euo pipefail\n"
            "args=\"$*\"\n"
            "if [[ \"$args\" == *\"--firmware\"* ]]; then echo 'FORBIDDEN_FIRMWARE_FLAG' >&2; exit 99; fi\n"
            "mkdir -p \"$UPDATE_ALL_SAFETY_LOG_DIR\"\n"
            "if [[ \"$args\" == *\"--safety-only\"* ]]; then\n"
            "  cat <<'JSON' > \"$UPDATE_ALL_SAFETY_LOG_DIR/latest.json\"\n"
            "{\"schema_version\":1,\"tool\":\"update-all\",\"summary\":{\"actionable_total\":1,\"suppressed_benign_total\":12},\"actionable_findings\":[{\"id\":\"AI-EXPOSED-TCP-8644\",\"severity\":\"HIGH\",\"category\":\"AI EXPOSED ENDPOINT\",\"target\":\"local-agent (tcp/8644)\"}]}\n"
            "JSON\n"
            "  printf '# Safety Brief\\nActionable: 1\\n' > \"$UPDATE_ALL_SAFETY_LOG_DIR/latest.md\"\n"
            "  chmod 600 \"$UPDATE_ALL_SAFETY_LOG_DIR/latest.json\" \"$UPDATE_ALL_SAFETY_LOG_DIR/latest.md\"\n"
            "  cat \"$UPDATE_ALL_SAFETY_LOG_DIR/latest.json\"\n"
            "  exit 0\n"
            "fi\n"
            "syn_tok='sk-''1234567890abcdefghijklmnop'\n"
            "printf 'MOCK_ARGS=%s\\nLEAK_TEST=%s\\n' \"$args\" \"$syn_tok\"\n"
            "exit 0\n",
            encoding="utf-8",
        )
        os.chmod(mock_ua, 0o755)

        env = os.environ.copy()
        env.update(
            {
                "HOME": str(fake_home),
                "XDG_STATE_HOME": str(state_home),
                "XDG_CONFIG_HOME": str(config_home),
                "XDG_CACHE_HOME": str(cache_home),
                "UPDATE_ALL_BIN": str(mock_ua),
                "UPDATE_ALL_SAFETY_LOG_DIR": str(mock_log_dir),
                "UPDATE_ALL_MCP_COOLDOWN_SEC": "60",
            }
        )

        # 1. Core protocol, tools/list, resources/list, status, plan, safety audit, read latest log
        responses = run_rpc_session(
            [
                {"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-03-26"}},
                {"jsonrpc": "2.0", "method": "notifications/initialized"},
                {"jsonrpc": "2.0", "id": 2, "method": "ping"},
                {"jsonrpc": "2.0", "id": 3, "method": "tools/list"},
                {"jsonrpc": "2.0", "id": 4, "method": "resources/list"},
                {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "update_all_status", "arguments": {}}},
                {"jsonrpc": "2.0", "id": 6, "method": "tools/call", "params": {"name": "update_all_plan_updates", "arguments": {}}},
                {"jsonrpc": "2.0", "id": 7, "method": "tools/call", "params": {"name": "update_all_safety_audit", "arguments": {"export_log": True}}},
                {"jsonrpc": "2.0", "id": 8, "method": "tools/call", "params": {"name": "update_all_read_latest_safety_log", "arguments": {"format": "markdown"}}},
                {"jsonrpc": "2.0", "id": 9, "method": "resources/read", "params": {"uri": "update-all://safety-log/latest.json"}},
                {"jsonrpc": "2.0", "id": 10, "method": "tools/call", "params": {"name": "update_all_read_last_run", "arguments": {}}},
            ],
            env,
        )
        by_id = {r["id"]: r for r in responses}

        check(by_id[1]["result"]["serverInfo"]["name"] == "update-all", "initialize serverInfo.name")
        check("dry_run=false" in by_id[1]["result"]["instructions"], "initialize instructions mention dry_run gate")
        check(by_id[2]["result"] == {}, "ping returns empty object")

        tool_names = {t["name"] for t in by_id[3]["result"]["tools"]}
        hints = {t["name"]: t["annotations"] for t in by_id[3]["result"]["tools"]}
        check(hints["update_all_run_updates"]["destructiveHint"], "live update risk is advertised")
        check(hints["update_all_manage_allowlist"]["destructiveHint"], "trust policy changes are advertised")
        check(not hints["update_all_safety_audit"]["readOnlyHint"], "default audit exports files")
        check(
            tool_names
            == {
                "update_all_status",
                "update_all_plan_updates",
                "update_all_safety_audit",
                "update_all_read_latest_safety_log",
                "update_all_read_last_run",
                "update_all_run_updates",
                "update_all_manage_allowlist",
            },
            f"unexpected tool names: {tool_names}",
        )
        res_uris = {r["uri"] for r in by_id[4]["result"]["resources"]}
        check("update-all://safety-log/latest.json" in res_uris, "resources/list exposes latest.json")

        status_sc = by_id[5]["result"]["structuredContent"]
        check(status_sc["safety_boundaries"]["firmware_via_mcp"].startswith("permanently disabled"), "status documents firmware disabled")

        plan_sc = by_id[6]["result"]["structuredContent"]
        check(plan_sc["mutated_system"] is False, "plan_updates never mutates system")
        check("--dry-run" in plan_sc["plan_output"], "plan_updates passes --dry-run")
        check("[REDACTED_OPENAI_KEY]" in plan_sc["plan_output"], "plan_updates redacts OpenAI keys")
        check("1234567890abcdef" not in plan_sc["plan_output"], "plan_updates does not leak raw key")

        audit_sc = by_id[7]["result"]["structuredContent"]
        check(audit_sc["mutated_system"] is False, "safety_audit never mutates system")
        check(audit_sc["report"]["summary"]["actionable_total"] == 1, "safety_audit parses structured JSON report")

        md_sc = by_id[8]["result"]["structuredContent"]
        check(md_sc["available"] is True and "Safety Brief" in md_sc["markdown"], "read_latest_safety_log returns markdown")

        res_read = by_id[9]["result"]["contents"][0]["text"]
        check("AI-EXPOSED-TCP-8644" in res_read, "resources/read serves latest.json")
        check(not by_id[10]["result"]["structuredContent"]["available"], "missing last run is explicit")
        run_report = pathlib.Path(env["XDG_STATE_HOME"]) / "update-all" / "last-run.txt"
        run_report.write_text("pipx upgrade-all | invalid interpreter\n", encoding="utf-8")
        report_result = run_rpc_session([
            {"jsonrpc": "2.0", "id": 11, "method": "tools/call", "params": {"name": "update_all_read_last_run", "arguments": {}}},
        ], env)[0]["result"]["structuredContent"]
        check("invalid interpreter" in report_result["report"] and "untrusted" in report_result["guidance"], "local agent can read the last run")

        # 2. Guardrail tests: run_updates default dry-run, missing confirm_apply block, live apply + cooldown block
        guard_responses = run_rpc_session(
            [
                {"jsonrpc": "2.0", "id": 10, "method": "tools/call", "params": {"name": "update_all_run_updates", "arguments": {}}},
                {"jsonrpc": "2.0", "id": 11, "method": "tools/call", "params": {"name": "update_all_run_updates", "arguments": {"dry_run": False}}},
                {"jsonrpc": "2.0", "id": 12, "method": "tools/call", "params": {"name": "update_all_run_updates", "arguments": {"dry_run": False, "confirm_apply": True, "include_cleanup": True}}},
                {"jsonrpc": "2.0", "id": 13, "method": "tools/call", "params": {"name": "update_all_run_updates", "arguments": {"dry_run": False, "confirm_apply": True}}},
                {"jsonrpc": "2.0", "id": 14, "method": "tools/call", "params": {"name": "update_all_run_updates", "arguments": {"dry_run": False, "confirm_apply": "false"}}},
                {"jsonrpc": "2.0", "id": 15, "method": "tools/call", "params": {"name": "update_all_run_updates", "arguments": {"dry_run": None, "confirm_apply": True}}},
                {"jsonrpc": "2.0", "id": 16, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "add", "entry": "tap:example/tools", "confirm": "false"}}},
            ],
            env,
        )
        g_by_id = {r["id"]: r for r in guard_responses}
        for request_id in (14, 15, 16):
            check(g_by_id[request_id]["error"]["code"] == -32602, "reject malformed boolean arguments")

        r10 = g_by_id[10]["result"]["structuredContent"]
        check(r10["mode"] == "dry-run" and r10["mutated_system"] is False, "run_updates defaults to dry-run")

        r11 = g_by_id[11]["result"]["structuredContent"]
        check(r11.get("blocked") is True and r11["mutated_system"] is False, "run_updates blocks dry_run=false without confirm_apply=true")

        r12 = g_by_id[12]["result"]["structuredContent"]
        check(r12["mode"] == "live-apply" and r12["firmware_attempted"] is False, "run_updates applies when dual-gated without firmware")
        check("--all" in r12["output"] and "--firmware" not in r12["output"], "run_updates passes --all and never --firmware")

        r13 = g_by_id[13]["result"]["structuredContent"]
        check(r13.get("blocked") is True and "Cooldown guard" in r13["reason"], "cooldown guard blocks immediate repeated live apply")

        # 3. Allowlist guardrails: refuse MAL-*, CRITICAL, shell injection, unconfirmed writes; allow confirmed tap add/remove
        al_responses = run_rpc_session(
            [
                {"jsonrpc": "2.0", "id": 20, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "add", "entry": "MAL-2026-0001", "confirm": True}}},
                {"jsonrpc": "2.0", "id": 21, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "add", "entry": "tap:foo/bar;rm -rf /", "confirm": True}}},
                {"jsonrpc": "2.0", "id": 22, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "add", "entry": "tap:example/tools", "confirm": False}}},
                {"jsonrpc": "2.0", "id": 23, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "add", "entry": "tap:example/tools", "confirm": True}}},
                {"jsonrpc": "2.0", "id": 24, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "list"}}},
                {"jsonrpc": "2.0", "id": 25, "method": "tools/call", "params": {"name": "update_all_manage_allowlist", "arguments": {"action": "remove", "entry": "tap:example/tools", "confirm": True}}},
            ],
            env,
        )
        a_by_id = {r["id"]: r for r in al_responses}

        check(a_by_id[20]["result"]["structuredContent"].get("blocked") is True, "allowlist refuses MAL-* entries")
        check(a_by_id[21]["result"]["structuredContent"].get("blocked") is True, "allowlist refuses shell metacharacters")
        check(a_by_id[22]["result"]["structuredContent"].get("blocked") is True, "allowlist requires confirm=true for add")
        check(a_by_id[23]["result"]["structuredContent"].get("updated") is True, "allowlist adds valid confirmed tap entry")
        check("tap:example/tools" in a_by_id[24]["result"]["structuredContent"]["entries"], "allowlist list includes added entry")
        check("tap:example/tools" not in a_by_id[25]["result"]["structuredContent"]["entries"], "allowlist remove deletes entry")

        # 4. Audit trail exists with 0600 permissions and zero leaked tokens
        audit_file = state_home / "update-all" / "mcp-audit.jsonl"
        check(audit_file.is_file(), "mcp-audit.jsonl created")
        audit_mode = stat.S_IMODE(audit_file.stat().st_mode)
        check(audit_mode == 0o600, f"mcp-audit.jsonl mode must be 0600, got {oct(audit_mode)}")
        audit_text = audit_file.read_text(encoding="utf-8")
        check("1234567890abcdef" not in audit_text, "mcp-audit.jsonl must not contain raw tokens")

    print(f"MCP test summary: {passed} passed, 0 failed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
