import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from urllib.error import HTTPError
from unittest.mock import Mock, patch

import telegram_reports as reports


def update(text, sender=42, chat=42, kind="private", number=123):
    return {
        "update_id": number,
        "message": {
            "message_id": 56,
            "from": {"id": sender},
            "chat": {"id": chat, "type": kind},
            "text": text,
        },
    }


class TelegramReportsTest(unittest.TestCase):
    def setUp(self):
        self.telegram = Mock()
        self.github = Mock()
        self.github.find_issue.return_value = None
        self.github.create_issue.return_value = {
            "number": 17,
            "html_url": "https://github.com/mahanpyk/netpilot/issues/17",
        }
        self.agent = Mock()
        self.bridge = reports.Bridge(
            self.telegram, self.github, 42, "netpilot_test_key", self.agent
        )

    def test_private_chat_requires_both_sender_and_chat(self):
        for message in (
            update("/publish test", sender=3),
            update("/publish test", chat=-7, kind="group"),
            update("/publish test", kind="channel"),
        ):
            self.bridge.handle(message)
        self.telegram.send.assert_not_called()
        self.github.create_issue.assert_not_called()

    def test_fix_is_a_private_preview(self):
        self.bridge.handle(update("/fix@NetPilotMahanBot UI fails\nMore context"))
        self.github.create_issue.assert_not_called()
        self.agent.assert_not_called()
        self.telegram.send.assert_called_once()
        self.assertIn("/publish", self.telegram.send.call_args.args[1])

    def test_publication_can_reply_to_own_preview_request(self):
        request = update("/publish")
        request["message"]["reply_to_message"] = update(
            "/fix UI fails\nSteps to reproduce"
        )["message"]
        self.bridge.handle(request)
        payload = self.github.create_issue.call_args.args[0]
        self.assertEqual(payload["title"], "UI fails")
        self.assertIn("Steps to reproduce", payload["body"])
        self.assertNotIn("123", payload["body"])
        self.agent.assert_called_once_with(17)
        self.assertIn("/issues/17", self.telegram.send.call_args.args[1])

    def test_publication_requires_text_and_limits_notifications(self):
        self.bridge.handle(update("/publish"))
        self.bridge.handle(update("/publish " + "x" * 3001))
        self.github.create_issue.assert_not_called()

    def test_retry_reuses_issue(self):
        self.github.find_issue.return_value = {
            **self.github.create_issue.return_value,
            "assignees": [{"login": "copilot-swe-agent[bot]"}],
        }
        self.bridge.handle(update("/publish UI fails"))
        self.github.create_issue.assert_not_called()
        self.agent.assert_not_called()
        self.assertIn("/issues/17", self.telegram.send.call_args.args[1])

    def test_unavailable_agent_leaves_a_trackable_issue(self):
        self.agent.side_effect = reports.ApiError("Copilot", 403)
        self.bridge.handle(update("/publish UI fails"))
        self.assertIn("manual", self.telegram.send.call_args.args[1].lower())

    def test_updates_are_acknowledged_only_after_success(self):
        self.telegram.updates.side_effect = [
            [update("/ping", number=7), update("/ping", number=8)], [],
        ]
        self.bridge.poll()
        self.assertEqual(
            [c.args for c in self.telegram.updates.call_args_list], [(None,), (9,)]
        )

    def test_failed_reply_leaves_the_update_pending(self):
        self.telegram.updates.return_value = [update("/ping")]
        self.telegram.send.side_effect = reports.ApiError("Telegram", 503)
        with self.assertRaises(reports.ApiError):
            self.bridge.poll()
        self.telegram.updates.assert_called_once_with(None)

    def test_pairing_requires_matching_nonce_in_a_direct_chat(self):
        self.telegram.updates.return_value = [
            update("/pair wrong"),
            update("/pair 0123456789abcdef0123456789abcdef", chat=-1, kind="group"),
            update("/pair 0123456789abcdef0123456789abcdef"),
        ]
        reports.pair(self.telegram, "0123456789abcdef0123456789abcdef")
        self.telegram.send.assert_called_once()
        self.assertEqual(self.telegram.send.call_args.args[0], 42)
        self.assertIn("42", self.telegram.send.call_args.args[1])

    def test_issue_alert_uses_link_without_forwarding_description(self):
        self.bridge.notify_issue({
            "number": 4, "html_url": "https://github.com/mahanpyk/netpilot/issues/4",
            "body": "not forwarded", "user": {"login": "someone"},
        })
        alert = self.telegram.send.call_args.args[1]
        self.assertIn("/issues/4", alert)
        self.assertNotIn("not forwarded", alert)

    def test_workflow_alert_contains_pr_and_artifacts(self):
        self.github.artifacts.return_value = [
            {"id": 312, "name": "NetPilot-windows-x64", "expired": False},
            {"id": 313, "name": "old", "expired": True},
        ]
        run = {
            "id": 31, "conclusion": "success", "name": "NetPilot repair preview",
            "html_url": "https://github.com/mahanpyk/netpilot/actions/runs/31",
            "head_branch": "patch", "head_repository": {"full_name": "mahanpyk/netpilot"},
            "pull_requests": [{"number": 12}],
        }
        self.bridge.notify_run(run, "mahanpyk/netpilot")
        result = self.telegram.send.call_args.args[1]
        self.assertIn("/pull/12", result)
        self.assertIn("/artifacts/312", result)
        self.assertNotIn("313", result)

    def test_glitchtip_alerts_new_groups_only_without_error_details(self):
        self.bridge.notify_new_errors(
            [{"id": "10"}, {"id": "12", "title": "private.internal"}],
            {"10"},
            "netpilot",
        )
        self.telegram.send.assert_called_once()
        alert = self.telegram.send.call_args.args[1]
        self.assertIn("/issues/12", alert)
        self.assertNotIn("private.internal", alert)

    def test_external_fork_cannot_send_workflow_alert(self):
        self.bridge.notify_run(
            {"head_repository": {"full_name": "someone/netpilot"}}, "mahanpyk/netpilot"
        )
        self.telegram.send.assert_not_called()


class BridgeApiTest(unittest.TestCase):
    @patch("telegram_reports.request")
    def test_telegram_uses_reply_and_offset_payloads(self, request):
        request.return_value = {"ok": True, "result": []}
        telegram = reports.Telegram("test-key")
        telegram.updates(7)
        telegram.send(42, "alert", reply_to=3)
        self.assertEqual(request.call_args_list[0].args[2]["offset"], 7)
        self.assertEqual(request.call_args.args[2]["reply_parameters"]["message_id"], 3)

    @patch("telegram_reports.request")
    def test_issue_lookup_and_agent_use_distinct_token(self, request):
        marker = "<!-- unique test -->"
        item = {"number": 18, "body": f"Report\n{marker}"}
        request.side_effect = [[item], {"assignees": []}]
        github = reports.GitHub("owner/netpilot", "actions-key", "main")
        self.assertEqual(github.find_issue(marker), item)
        github.assign_agent(18, "agent-key")
        lookup, assign = request.call_args_list
        self.assertIn("creator=github-actions", lookup.args[1])
        self.assertEqual(assign.args[3]["Authorization"], "Bearer agent-key")
        self.assertEqual(
            assign.args[2]["agent_assignment"]["base_branch"], "main"
        )

    @patch("telegram_reports.build_opener")
    def test_transport_does_not_include_secret_url_in_errors(self, opener):
        url = "https://example.com/sensitive"
        opener.return_value.open.side_effect = HTTPError(url, 503, "failed", {}, None)
        with self.assertRaises(reports.ApiError) as failure:
            reports.request("Telegram", url, {"data": "private"})
        self.assertEqual(failure.exception.status, 503)
        self.assertNotIn("sensitive", str(failure.exception))

    @patch("telegram_reports.request")
    def test_glitchtip_initializes_and_persists_only_hashes(self, request):
        request.side_effect = [[{"id": "8420"}], [{"id": "8420"}, {"id": "9967"}]]
        with TemporaryDirectory() as directory:
            state = Path(directory) / "seen.json"
            bridge = reports.Bridge(Mock(), Mock(), 42, "test-key")
            with patch.dict(os.environ, {"GITHUB_OUTPUT": str(state.with_suffix(".txt"))}):
                reports.poll_glitchtip(bridge, "test-token", "owner", "netpilot", state)
                bridge.telegram.send.assert_not_called()
                reports.poll_glitchtip(bridge, "test-token", "owner", "netpilot", state)
            self.assertEqual(len(json.loads(state.read_text())), 2)
            self.assertNotIn("/issues/8420", bridge.telegram.send.call_args.args[1])
            self.assertIn("/issues/9967", bridge.telegram.send.call_args.args[1])

    @patch("telegram_reports.GitHub")
    @patch("telegram_reports.Telegram")
    def test_workflow_entrypoints_dispatch_webhook_without_polling(self, telegram, github):
        env = {
            "NETPILOT_TELEGRAM_TOKEN": "test-key",
            "NETPILOT_TELEGRAM_CHAT_ID": "42",
            "NETPILOT_BASE_BRANCH": "main",
            "GITHUB_REPOSITORY": "owner/netpilot",
            "GH_TOKEN": "test-actions-token",
        }
        with TemporaryDirectory() as directory:
            event = Path(directory) / "event.json"
            event.write_text(json.dumps({"issue": {
                "number": 4, "html_url": "https://github.com/owner/netpilot/issues/4",
                "user": {"login": "reporter"},
            }}))
            env["GITHUB_EVENT_PATH"] = str(event)
            with patch.dict(os.environ, env, clear=True), patch("sys.argv", ["bridge", "issues"]):
                reports.main()
        telegram.return_value.updates.assert_not_called()
        telegram.return_value.send.assert_called_once()


if __name__ == "__main__":
    unittest.main()
