# NetPilot Telegram reports

NetPilot uses a direct Telegram bot chat and GitHub-hosted Actions runners.
The inbox checks for Telegram messages every ten minutes when the schedule is
active. GitHub can delay scheduled runs. Use **Run workflow** on **NetPilot
Telegram reports** to check the inbox on demand. GitHub pauses schedules on
public repositories after 60 days without repository activity.

## Report a bug

1. Send `/fix <description and steps to reproduce>` in the bot's private chat.
2. Review the message for private data. Reply to your original report with
   `/publish` to create an issue in the public NetPilot repository. You can also
   send `/publish <public report>` explicitly.
3. The bot replies with the issue URL. With Copilot Cloud Agent configured, the
   bot requests a draft fix. Otherwise, the issue is available for manual
   triage. `/ping` checks the bot connection.

New GitHub issues and failed first-party release/build workflows are sent to
the chat. PRs from this repository's owner or Copilot run the same Flutter checks
on the base and proposed commits. The preview workflow sends the status and
available artifact links to Telegram. Artifacts include the two check reports,
a macOS debug app for UI inspection, and the Windows packages from the existing
Windows CI. Testing the privileged macOS helper still uses the signed release
workflow. Review the patch and test evidence in GitHub before merging.

## Maintainer setup

- Keep the bot token in the repository's Actions secret
  `NETPILOT_TELEGRAM_TOKEN`. Store the owner's direct-chat numeric ID in
  `NETPILOT_TELEGRAM_CHAT_ID`. The bridge verifies both the chat and its sender.
- To pair a new bot, send it `/start` and `/pair <code>` from your private
  chat. Use a fresh 32-character hexadecimal code, for example one generated
  by `openssl rand -hex 16`. Set `NETPILOT_TELEGRAM_PAIR_CODE` to that code,
  then run the workflow with **pair** enabled. The bot returns the chat ID
  in the same chat. Store the ID and remove the one-time pairing secret.
  Pairing requires polling mode on the bot.
- For automatic fixes, first confirm the target repository offers **Copilot**
  as an issue assignee. Store a user token limited to this repository with
  the Issues write permission required by GitHub in `NETPILOT_COPILOT_TOKEN`.
  Copilot cloud access depends on your GitHub plan and repository settings.
  The token is used only by the inbox job for explicitly published reports.

## Optional app error monitoring

[GlitchTip Hosted](https://glitchtip.com/pricing/) has a free quota of 1,000
events per month. Set up a project, then pass its Sentry-compatible DSN into
an internal Flutter build and optionally add a read-only API token in GitHub.

- Build with `--dart-define=NETPILOT_ERROR_DSN=<project DSN>`. Normal builds
  keep reporting off. An opted-in build sends the error category, Dart error
  type and allowlisted NetPilot Dart frames. Raw exception messages, routing
  diagnostics, local paths and native process crashes are outside this feed.
- Set the GitHub Actions variables `NETPILOT_GLITCHTIP_ORG` and
  `NETPILOT_GLITCHTIP_PROJECT` to the project slugs on `app.glitchtip.com`.
  Save a GlitchTip token with `event:read` access as
  `NETPILOT_GLITCHTIP_TOKEN`. Keep the token in Actions only.
- Run **NetPilot Telegram reports** once to establish the existing issue
  baseline. A subsequent run sends links for newly observed GlitchTip error
  groups, using the 100 most recently created groups returned by the service.
  Alert history stores keyed hashes in the Actions cache. If the cache
  expires, the next run establishes a fresh baseline.

For a local check, run
`python3 -m unittest discover -s .github/scripts` and
`flutter test test/core/error_reporting_test.dart`.
