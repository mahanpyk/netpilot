"""GitHub Actions entry point for the owner-only NetPilot Telegram chat."""

import hmac
import json
import os
import re
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import HTTPRedirectHandler, Request, build_opener


class ApiError(Exception):
    def __init__(self, service, status=None):
        self.status = status
        super().__init__(f"{service} API request failed ({status or 'network error'})")


class NoRedirects(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def request(service, url, payload=None, headers=None):
    req = Request(
        url,
        data=json.dumps(payload).encode() if payload is not None else None,
        headers={
            "Accept": "application/json",
            "Content-Type": "application/json",
            "User-Agent": "NetPilot-Reports",
            **(headers or {}),
        },
    )
    try:
        with build_opener(NoRedirects()).open(req, timeout=20) as response:
            return json.load(response)
    except HTTPError as error:
        error.close()
        raise ApiError(service, error.code) from None
    except (URLError, TimeoutError, ValueError):
        raise ApiError(service) from None


class Telegram:
    def __init__(self, token):
        self.token = token

    def api(self, method, payload):
        response = request(
            "Telegram", f"https://api.telegram.org/bot{self.token}/{method}", payload
        )
        if not response["ok"]:
            raise ApiError("Telegram", response.get("error_code"))
        return response["result"]

    def updates(self, offset):
        payload = {"allowed_updates": ["message"], "limit": 100, "timeout": 0}
        if offset is not None:
            payload["offset"] = offset
        return self.api("getUpdates", payload)

    def send(self, chat, text, reply_to=None):
        payload = {
            "chat_id": chat, "text": text,
            "link_preview_options": {"is_disabled": True},
        }
        if reply_to is not None:
            payload["reply_parameters"] = {
                "message_id": reply_to, "allow_sending_without_reply": True,
            }
        self.api("sendMessage", payload)


class GitHub:
    def __init__(self, repo, token, base):
        self.repo = repo
        self.token = token
        self.base = base

    def api(self, path, payload=None, token=None):
        return request(
            "GitHub",
            f"https://api.github.com/repos/{self.repo}/{path}",
            payload,
            {"Authorization": "Bearer " + (token or self.token),
             "X-GitHub-Api-Version": "2022-11-28"},
        )

    def create_issue(self, payload):
        return self.api("issues", payload)

    def find_issue(self, marker):
        cutoff = datetime.now(timezone.utc) - timedelta(days=2)
        query = urlencode({
            "state": "all", "since": cutoff.isoformat(timespec="seconds"),
            "creator": "github-actions[bot]", "per_page": 100,
        })
        for page in range(1, 6):
            issues = self.api(f"issues?{query}&page={page}")
            for issue in issues:
                if marker in (issue.get("body") or "").splitlines():
                    return issue
            if len(issues) < 100:
                return None
        raise ApiError("GitHub issue lookup exceeded its limit")

    def assign_agent(self, number, token):
        self.api(f"issues/{number}/assignees", {
            "assignees": ["copilot-swe-agent[bot]"],
            "agent_assignment": {
                "target_repo": self.repo,
                "base_branch": self.base,
                "custom_instructions": (
                    "Follow AGENTS.md. Handle functional NetPilot bugs only. "
                    "Reproduce on the base commit, add a regression check when feasible, "
                    "rerun the same check after the fix, and record both results and commands "
                    "in the draft PR. For visual bugs include comparable screenshots when "
                    "available. Explain missing evidence. Keep changes focused."
                ),
            },
        }, token)

    def artifacts(self, run_id):
        return self.api(f"actions/runs/{run_id}/artifacts?per_page=30")["artifacts"]


def direct_chat(message):
    chat = message.get("chat", {})
    sender = message.get("from", {})
    if chat.get("type") == "private" and chat.get("id") == sender.get("id"):
        return chat.get("id")
    return None


def command(message):
    text = (message.get("text") or "").strip()
    match = re.fullmatch(r"/([a-z]+)(?:@[a-zA-Z0-9_]+)?(?:\s+(.*))?", text, re.S)
    return (match[1], (match[2] or "").strip()) if match else (None, "")


def pair(telegram, code):
    if not re.fullmatch(r"[a-f0-9]{32}", code):
        raise ValueError("Expected a fresh 32-character pairing code.")
    for update in telegram.updates(None):
        message = update.get("message", {})
        chat = direct_chat(message)
        word, argument = command(message)
        if chat is not None and word == "pair" and hmac.compare_digest(
            code.encode(), argument.encode()
        ):
            telegram.send(chat, f"NetPilot pairing ID: {chat}")
            telegram.updates(update["update_id"] + 1)
            return
    raise ValueError("Pairing message not found in the pending updates.")


class Bridge:
    def __init__(self, telegram, github, chat, key, agent=None):
        self.telegram = telegram
        self.github = github
        self.chat = chat
        self.key = key
        self.agent = agent

    def poll(self):
        offset = None
        for _ in range(4):
            updates = self.telegram.updates(offset)
            if not updates:
                return
            for update in updates:
                self.handle(update)
                offset = update["update_id"] + 1
        self.telegram.updates(offset)

    def handle(self, update):
        message = update.get("message", {})
        if direct_chat(message) != self.chat:
            return
        word, description = command(message)
        reply_to = message["message_id"]
        if word in {"start", "help"}:
            self.telegram.send(
                self.chat,
                "NetPilot reports\n/fix <text> previews a report privately. "
                "Reply to that original message with /publish to create a public GitHub issue. "
                "/ping checks the connection.",
                reply_to,
            )
        elif word == "ping":
            self.telegram.send(self.chat, "NetPilot bridge is online.", reply_to)
        elif word == "fix":
            self.telegram.send(
                self.chat,
                "برای ثبت در GitHub عمومی، به پیام اصلی خودت با /publish پاسخ بده. "
                "اطلاعات خصوصی را پیش از انتشار حذف کن."
                if description else "Use /fix followed by the bug and steps to reproduce.",
                reply_to,
            )
        elif word == "publish":
            self.publish(update["update_id"], message, description)

    def publish(self, update_id, message, description):
        reply = message.get("reply_to_message", {})
        if not description and direct_chat(reply) == self.chat:
            word, text = command(reply)
            if word == "fix":
                description = text
        if not description or len(description) > 3000:
            self.telegram.send(
                self.chat, "Use /publish with a report of 1 to 3000 characters.",
                message["message_id"],
            )
            return
        fingerprint = hmac.digest(
            self.key.encode(), str(update_id).encode(), "sha256"
        ).hex()[:32]
        marker = f"<!-- netpilot-telegram:{fingerprint} -->"
        issue = self.github.find_issue(marker)
        if issue is None:
            title = description.splitlines()[0].strip()[:180]
            body = f"## Bug report\n\n{description}\n\n{marker}"
            issue = self.github.create_issue({"title": title, "body": body})
        assigned = any(
            actor["login"] == "copilot-swe-agent[bot]"
            for actor in issue.get("assignees", [])
        )
        if self.agent is not None and not assigned:
            try:
                self.agent(issue["number"])
                assigned = True
            except ApiError as error:
                if error.status not in {401, 403, 404, 422}:
                    raise
        status = "Sent to Copilot for a draft fix." if assigned else "Awaiting manual triage."
        self.telegram.send(self.chat, f"{issue['html_url']}\n{status}", message["message_id"])

    def notify_issue(self, issue):
        if issue["user"]["login"] != "github-actions[bot]":
            self.telegram.send(self.chat, f"New NetPilot issue #{issue['number']}\n{issue['html_url']}")

    def notify_run(self, run, repository):
        if (run.get("head_repository") or {}).get("full_name") != repository:
            return
        is_preview = run["name"] == "NetPilot repair preview"
        if not is_preview and run["conclusion"] not in {"failure", "timed_out"}:
            return
        links = [f"NetPilot CI: {run['conclusion']} ({run['name']})", run["html_url"]]
        for pull_request in run.get("pull_requests", []):
            links.append(f"https://github.com/{repository}/pull/{pull_request['number']}")
        if is_preview:
            for artifact in self.github.artifacts(run["id"]):
                if not artifact["expired"]:
                    links.append(
                        f"{artifact['name']}: {run['html_url']}/artifacts/{artifact['id']}"
                    )
        self.telegram.send(self.chat, "\n".join(links))

    def notify_new_errors(self, groups, seen, org):
        links = []
        for group in groups:
            issue_id = str(group["id"])
            if issue_id.isascii() and issue_id.isdigit() and issue_id not in seen:
                links.append(f"https://app.glitchtip.com/{org}/issues/{issue_id}")
        if links:
            for start in range(0, len(links), 15):
                links_batch = "\n".join(links[start:start + 15])
                self.telegram.send(self.chat, f"NetPilot app errors in GlitchTip\n{links_batch}")


def poll_glitchtip(bridge, token, org, project, state):
    if not all(re.fullmatch(r"[a-zA-Z0-9_-]{1,80}", slug) for slug in (org, project)):
        raise ValueError("Expected GlitchTip organization and project slugs.")
    groups = request(
        "GlitchTip",
        f"https://app.glitchtip.com/api/0/projects/{org}/{project}/issues/?sort=-first_seen&limit=100",
        headers={"Authorization": f"Bearer {token}"},
    )
    def digest(issue_id):
        message = f"glitchtip:{org}/{project}/{issue_id}"
        return hmac.digest(bridge.key.encode(), message.encode(), "sha256").hex()

    current = {str(group["id"]): digest(group["id"]) for group in groups}
    has_state = state.is_file()
    previous = set(json.loads(state.read_text())) if has_state else set()
    if has_state:
        seen = {issue_id for issue_id, key in current.items() if key in previous}
        bridge.notify_new_errors(groups, seen, org)
    additions = set(current.values()) - previous
    if not has_state or additions:
        state.write_text(json.dumps(sorted(additions | previous)))
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            output.write("changed=true\n")


def main():
    action = sys.argv[1]
    token = os.environ.get("NETPILOT_TELEGRAM_TOKEN")
    if not token:
        print("The NetPilot Telegram bot token is not configured.")
        return
    telegram = Telegram(token)
    if action == "pair":
        pair(telegram, os.environ["NETPILOT_TELEGRAM_PAIR_CODE"])
        return
    chat = os.environ.get("NETPILOT_TELEGRAM_CHAT_ID")
    if not chat:
        print("The NetPilot Telegram chat is not paired.")
        return
    repository = os.environ["GITHUB_REPOSITORY"]
    github = GitHub(repository, os.environ["GH_TOKEN"], os.environ["NETPILOT_BASE_BRANCH"])
    agent_token = os.environ.get("NETPILOT_COPILOT_TOKEN")
    agent = None
    if agent_token:
        def assign(issue_number):
            github.assign_agent(issue_number, agent_token)
        agent = assign
    bridge = Bridge(telegram, github, int(chat), token, agent)
    if action == "poll":
        bridge.poll()
    elif action == "glitchtip":
        monitor_token = os.environ.get("NETPILOT_GLITCHTIP_TOKEN")
        if monitor_token:
            poll_glitchtip(
                bridge, monitor_token, os.environ["NETPILOT_GLITCHTIP_ORG"],
                os.environ["NETPILOT_GLITCHTIP_PROJECT"], Path(".glitchtip-seen.json"),
            )
    else:
        event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
        if action == "issues":
            bridge.notify_issue(event["issue"])
        elif action == "workflow_run":
            bridge.notify_run(event["workflow_run"], repository)
        else:
            raise ValueError("Unknown Telegram bridge action.")


if __name__ == "__main__":
    try:
        main()
    except (ApiError, KeyError, ValueError) as error:
        sys.exit(str(error))
