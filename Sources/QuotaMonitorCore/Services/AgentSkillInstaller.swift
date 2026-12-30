import Foundation

/// Installation and port-sync status of the `agent-quotas` skill in `~/.agents/skills/agent-quotas`.
public enum SkillInstallStatus: Equatable, Sendable {
    case notInstalled
    case installed(port: Int)
    case portOutOfSync(configuredPort: Int, expectedPort: Int)

    public var isInstalled: Bool {
        if case .notInstalled = self { return false }
        return true
    }

    public var needsPortSync: Bool {
        if case .portOutOfSync = self { return true }
        return false
    }
}

/// Manages installing, detecting, repairing, and syncing the `agent-quotas` coding agent skill.
/// Structure:
/// ```text
/// ~/.agents/skills/agent-quotas/
/// ├── SKILL.md
/// ├── config.env              # HOST=127.0.0.1 / PORT=<configured port>
/// └── scripts/
///     └── get-quota.sh        # Single executable script accepting optional agent name
/// ```
public final class AgentSkillInstaller: Sendable {
    public static let skillName = "agent-quotas"

    public let baseDirectory: URL
    public var skillDirectory: URL { baseDirectory.appendingPathComponent(Self.skillName, isDirectory: true) }
    public var scriptsDirectory: URL { skillDirectory.appendingPathComponent("scripts", isDirectory: true) }
    public var skillMarkdownURL: URL { skillDirectory.appendingPathComponent("SKILL.md") }
    public var configFileURL: URL { skillDirectory.appendingPathComponent("config.env") }
    public var cacheFileURL: URL { skillDirectory.appendingPathComponent("quotas.json") }
    public var scriptURL: URL { scriptsDirectory.appendingPathComponent("get-quota.sh") }

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser
            self.baseDirectory = home.appendingPathComponent(".agents/skills", isDirectory: true)
        }
    }

    public func status(expectedPort: Int) -> SkillInstallStatus {
        let fm = FileManager.default
        guard fm.fileExists(atPath: skillMarkdownURL.path),
              fm.fileExists(atPath: scriptURL.path),
              fm.fileExists(atPath: configFileURL.path)
        else {
            return .notInstalled
        }
        guard let configured = readConfiguredPort() else {
            return .portOutOfSync(configuredPort: 0, expectedPort: expectedPort)
        }
        if configured != expectedPort {
            return .portOutOfSync(configuredPort: configured, expectedPort: expectedPort)
        }
        return .installed(port: configured)
    }

    public func readConfiguredPort() -> Int? {
        guard let text = try? String(contentsOf: configFileURL, encoding: .utf8) else {
            return nil
        }
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1)
            guard parts.count == 2,
                  parts[0].trimmingCharacters(in: .whitespaces) == "PORT",
                  let port = Int(parts[1].trimmingCharacters(in: .whitespaces))
            else { continue }
            return port
        }
        return nil
    }

    /// Installs or repairs the complete `agent-quotas` skill directory with `PORT=<port>`.
    public func installOrUpdate(port: Int) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: scriptsDirectory, withIntermediateDirectories: true)

        try Self.renderSkillMarkdown().write(to: skillMarkdownURL, atomically: true, encoding: .utf8)
        try Self.renderScript().write(to: scriptURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        try writeConfigPreservingExtras(port: port)
    }

    /// Updates `PORT=` inside `config.env` when the user changes the port in Settings.
    /// Does nothing if the skill has not been installed yet.
    @discardableResult
    public func updatePortConfig(port: Int) throws -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: skillDirectory.path) else {
            return false
        }
        try writeConfigPreservingExtras(port: port)
        return true
    }

    private func writeConfigPreservingExtras(port: Int) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: configFileURL.path),
           let existing = try? String(contentsOf: configFileURL, encoding: .utf8) {
            var lines = existing.components(separatedBy: .newlines)
            var foundPort = false
            var foundHost = false
            for idx in lines.indices {
                let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("PORT=") {
                    lines[idx] = "PORT=\(port)"
                    foundPort = true
                } else if trimmed.hasPrefix("HOST=") {
                    foundHost = true
                }
            }
            if !foundHost {
                lines.insert("HOST=127.0.0.1", at: 0)
            }
            if !foundPort {
                lines.append("PORT=\(port)")
            }
            let output = lines.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
            try output.write(to: configFileURL, atomically: true, encoding: .utf8)
        } else {
            let content = Self.renderConfig(port: port)
            try content.write(to: configFileURL, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Embedded Canonical Skill Files

    public static func renderConfig(port: Int) -> String {
        """
        # Configuration for the agent-quotas skill.
        # Automatically updated when you change the port in CodeAgents Quota Monitor Settings.
        HOST=127.0.0.1
        PORT=\(port)
        """ + "\n"
    }

    public static func renderScript() -> String {
        """
        #!/bin/sh
        # Query live coding agent quotas from CodeAgents Quota Monitor's local HTTP service.
        # Automatically falls back to the app's local quotas.json cache if loopback TCP is blocked
        # inside a sandboxed agent runtime (e.g., Codex CLI sandbox).
        #
        # Usage:
        #   get-quota.sh              # Returns JSON for all agents
        #   get-quota.sh <agent>      # Returns JSON for one agent (codex, agy, antigravity, claude)
        set -eu

        SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
        CONFIG_FILE="$SCRIPT_DIR/../config.env"
        CACHE_FILE="$SCRIPT_DIR/../quotas.json"

        HOST="127.0.0.1"
        PORT="\(LocalQuotaAPIServer.defaultPort)"

        if [ -f "$CONFIG_FILE" ]; then
          # Read HOST and PORT safely without executing arbitrary shell code
          CFG_HOST="$(grep -E '^HOST=' "$CONFIG_FILE" | tail -n 1 | cut -d'=' -f2- | tr -d '[:space:]' || true)"
          CFG_PORT="$(grep -E '^PORT=' "$CONFIG_FILE" | tail -n 1 | cut -d'=' -f2- | tr -d '[:space:]' || true)"
          [ -n "$CFG_HOST" ] && HOST="$CFG_HOST"
          [ -n "$CFG_PORT" ] && PORT="$CFG_PORT"
        fi

        AGENT=""
        if [ "$#" -ge 1 ] && [ -n "$1" ]; then
          AGENT="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
          URL="http://${HOST}:${PORT}/quotas/${AGENT}"
        else
          URL="http://${HOST}:${PORT}/quotas"
        fi

        # 1. Fast path: live local HTTP loopback API
        if RESPONSE="$(curl -fsS --max-time 2 "$URL" 2>/dev/null)"; then
          printf '%s\n' "$RESPONSE"
          exit 0
        fi

        # 2. Sandbox fallback: read the atomically synced quotas.json cache
        if [ -f "$CACHE_FILE" ]; then
          if [ -z "$AGENT" ]; then
            cat "$CACHE_FILE"
            printf '\n'
            exit 0
          fi
          if command -v python3 >/dev/null 2>&1; then
            python3 - "$CACHE_FILE" "$AGENT" <<'PYEOF'
        import json, sys
        cache_path, alias = sys.argv[1], sys.argv[2].strip().lower()
        alias_map = {
            "agy": "antigravity",
            "antigravity": "antigravity",
            "gemini": "antigravity",
            "codex": "codex",
            "cdx": "codex",
            "openai": "codex",
            "claude": "claude",
            "claude-code": "claude",
            "claudecode": "claude",
            "cld": "claude",
            "anthropic": "claude",
        }
        target = alias_map.get(alias)
        if not target:
            print(json.dumps({"error": "unknown_agent", "agent": alias, "supported": ["agy", "antigravity", "codex", "claude"]}))
            sys.exit(1)
        with open(cache_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        for item in data.get("agents", []):
            if item.get("agent") == target:
                print(json.dumps(item, sort_keys=True))
                sys.exit(0)
        print(json.dumps({"error": "agent_not_available", "agent": target}))
        sys.exit(1)
        PYEOF
            exit $?
          fi
        fi

        printf 'Error: Could not reach CodeAgents Quota Monitor at %s\n' "$URL" >&2
        printf 'Make sure CodeAgents Quota Monitor is running, config.env matches its port, or allow loopback access.\n' >&2
        exit 1
        """ + "\n"
    }

    public static func renderSkillMarkdown() -> String {
        """
        ---
        name: agent-quotas
        description: Query live remaining 5-hour/daily and weekly quota levels, per-model-group pools (e.g., Antigravity Gemini vs Claude/GPT), reset countdowns, account/plan metadata, and free reset credits for local coding agents (Antigravity/agy, Codex, Claude Code) via CodeAgents Quota Monitor's fast local HTTP API. Use when checking remaining quota, deciding whether enough budget remains for a long task, comparing usage across model groups or agents, or answering rate-limit / free reset questions.
        ---

        # Agent Quotas

        Reads complete, cached, sub-millisecond quota snapshots directly from **CodeAgents Quota Monitor** running on loopback (`127.0.0.1`). Zero external network calls, zero credential access, and zero CLI spawn overhead.

        ## Quick Usage

        Run the single helper script with an optional coding agent name:

        ```sh
        # Query a specific agent (returns ALL model groups, buckets, resets, account & bonus info)
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh agy
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh codex
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh claude

        # Query all agents at once
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh
        ```

        ### Supported Agent Aliases (case-insensitive)

        | Agent | Accepted Arguments |
        | :--- | :--- |
        | **Antigravity** | `agy`, `antigravity`, `gemini` |
        | **Codex** | `codex`, `cdx`, `openai` |
        | **Claude Code** | `claude`, `claude-code`, `claudecode`, `cld`, `anthropic` |

        ## Output Format (Complete JSON)

        Every response mirrors **all** information displayed inside CodeAgents Quota Monitor:
        - Every model group (e.g., Antigravity's **Gemini Models** pool *and* its **Claude and GPT models** pool, with the `subtitle` listing covered models).
        - Every quota window (`5h` rolling / daily and `7d` weekly), including percentage, fraction, duration, severity (`healthy` / `warning` / `critical`), depleted flag, ISO-8601 `resetAt`, `resetInSeconds`, and human-readable `resetDescription`.
        - Account & plan metadata (`account.email`, `account.accountType`, `account.planBadge`, `account.detailNote`).
        - Bonus / free reset credit details (`bonusCredit` + full `bonusInfo` object with `title`, `summary`, `howToUse`, `expiresAt`, and `actionURL`).

        ### Example: Antigravity (`get-quota.sh agy`)

        ```json
        {
          "account": {
            "accountType": "Google OAuth",
            "detailNote": null,
            "email": "alex.dev@example.com",
            "planBadge": "Google AI"
          },
          "accountType": "Google OAuth",
          "active": true,
          "agent": "antigravity",
          "bonusCredit": null,
          "bonusInfo": null,
          "cliName": "agy",
          "detailNote": null,
          "displayName": "Antigravity",
          "fetchedAt": "2026-12-30T03:45:00Z",
          "groups": [
            {
              "buckets": [
                {
                  "id": "gemini-5h",
                  "isDepleted": false,
                  "remainingFraction": 0.772,
                  "remainingPercent": 77.2,
                  "resetAt": "2026-12-30T08:13:05Z",
                  "resetDescription": "in 4h 28m · 02:13",
                  "resetInSeconds": 16085,
                  "severity": "healthy",
                  "statusText": null,
                  "title": "Five Hour Limit Remaining",
                  "window": "5h",
                  "windowDurationMinutes": 300,
                  "windowLabel": "5h / Daily"
                },
                {
                  "id": "gemini-weekly",
                  "isDepleted": false,
                  "remainingFraction": 0.792,
                  "remainingPercent": 79.2,
                  "resetAt": "2027-01-01T23:21:36Z",
                  "resetDescription": "in 2d 19h · Jan 1, 17:21",
                  "resetInSeconds": 243396,
                  "severity": "healthy",
                  "statusText": null,
                  "title": "Weekly Limit Remaining",
                  "window": "7d",
                  "windowDurationMinutes": 10080,
                  "windowLabel": "Weekly"
                }
              ],
              "id": "gemini-models",
              "name": "Gemini Models",
              "subtitle": "Gemini Neon, Gemini Carbon, Gemini Helium, Gemini Hydrogen, Orchestrator"
            },
            {
              "buckets": [
                {
                  "id": "3p-5h",
                  "isDepleted": false,
                  "remainingFraction": 1.0,
                  "remainingPercent": 100.0,
                  "resetAt": null,
                  "resetDescription": "Quota available",
                  "resetInSeconds": null,
                  "severity": "healthy",
                  "statusText": "Quota available",
                  "title": "Five Hour Limit Remaining",
                  "window": "5h",
                  "windowDurationMinutes": 300,
                  "windowLabel": "5h / Daily"
                },
                {
                  "id": "3p-weekly",
                  "isDepleted": false,
                  "remainingFraction": 1.0,
                  "remainingPercent": 100.0,
                  "resetAt": null,
                  "resetDescription": "Quota available",
                  "resetInSeconds": null,
                  "severity": "healthy",
                  "statusText": "Quota available",
                  "title": "Weekly Limit Remaining",
                  "window": "7d",
                  "windowDurationMinutes": 10080,
                  "windowLabel": "Weekly"
                }
              ],
              "id": "claude-and-gpt-models",
              "name": "Claude and GPT models",
              "subtitle": "Claude Opus 5.5, Claude Sonnet 5.5"
            }
          ],
          "lowestShortTermPercent": 77.2,
          "lowestWeeklyPercent": 79.2,
          "planBadge": "Google AI",
          "status": "active",
          "statusDetail": null
        }
        ```

        ### Example: Codex (`get-quota.sh codex`) with Free Reset Credit

        ```json
        {
          "account": {
            "accountType": "ChatGPT",
            "detailNote": "GPT-6-Luna (reasoning high)",
            "email": "builder@example.dev",
            "planBadge": "Plus"
          },
          "active": true,
          "agent": "codex",
          "bonusCredit": "1 free reset credit",
          "bonusInfo": {
            "actionLabel": "Open Usage Settings",
            "actionURL": "https://chatgpt.com/codex/settings/usage",
            "expiresAt": "2027-01-05T00:00:00Z",
            "howToUse": "Run /usage in Codex CLI → Redeem reset, or redeem in Codex Usage settings.",
            "label": "1 free reset credit",
            "summary": "Instantly restores your 5h and Weekly Codex limits back to 100% when you hit a cap.",
            "title": "Full reset (Weekly + 5 hr)"
          },
          "groups": [
            {
              "buckets": [
                {
                  "id": "codex-primary",
                  "isDepleted": false,
                  "remainingFraction": 0.81,
                  "remainingPercent": 81.0,
                  "resetAt": "2026-12-30T06:40:18Z",
                  "resetDescription": "in 2h 55m · 00:40",
                  "resetInSeconds": 10518,
                  "severity": "healthy",
                  "title": "5h Limit",
                  "window": "5h",
                  "windowDurationMinutes": 300,
                  "windowLabel": "5h / Daily"
                }
              ],
              "id": "codex",
              "name": "Codex Usage",
              "subtitle": null
            }
          ],
          "lowestShortTermPercent": 81.0,
          "lowestWeeklyPercent": 97.0,
          "status": "active",
          "statusDetail": null
        }
        ```

        ### Field Reference

        | Field | Type | Description |
        | :--- | :--- | :--- |
        | `agent` | `string` | Canonical ID: `antigravity`, `codex`, or `claude`. |
        | `active` | `bool` | `true` when signed in with live quota data. |
        | `status` | `string` | `active`, `inactive`, `cli_missing`, `not_installed`, or `error`. |
        | `statusDetail` | `string \\| null` | Reason when not `active` (e.g., missing CLI, signed out, or error message). |
        | `account` | `object \\| null` | `{ email, accountType, planBadge, detailNote }`. |
        | `lowestShortTermPercent` | `number \\| null` | Tightest remaining `%` across all `5h / Daily` buckets for this agent. |
        | `lowestWeeklyPercent` | `number \\| null` | Tightest remaining `%` across all `7d Weekly` buckets for this agent. |
        | `groups[]` | `array` | Every model pool exposed by the agent (e.g., Google/Gemini vs Claude/GPT). |
        | `groups[].subtitle` | `string \\| null` | Models included in that pool. |
        | `groups[].buckets[]` | `array` | Individual limit windows (`remainingPercent`, `remainingFraction`, `isDepleted`, `severity`, `resetAt`, `resetInSeconds`, `resetDescription`). |
        | `bonusCredit` | `string \\| null` | Short badge text for available free reset credits (e.g., `"1 free reset credit"`). |
        | `bonusInfo` | `object \\| null` | Full free reset credit details (`label`, `title`, `summary`, `howToUse`, `expiresAt`, `actionURL`, `actionLabel`). |
        | `fetchedAt` | `string` | ISO-8601 timestamp when this agent's data was last fetched. |

        > Calling `get-quota.sh` with **no arguments** returns `{ version, lastUpdated, nextUpdateAt, agents: [...] }` using the exact same per-agent schema above.

        ## Configuration (`config.env`)

        Connection settings live in `~/.agents/skills/agent-quotas/config.env`:

        ```ini
        HOST=127.0.0.1
        PORT=\(LocalQuotaAPIServer.defaultPort)
        ```

        Whenever you change the Local Quota API port in **CodeAgents Quota Monitor → Preferences**, the app automatically updates `PORT` in `config.env`.

        ## Troubleshooting

        - **Connection refused / exit code `1`**: Ensure **CodeAgents Quota Monitor** is running, the Local Quota API toggle is enabled in **Preferences**, and `PORT` in `config.env` matches the app's configured port (use **Sync Port / Reinstall** in Preferences if needed).
        - **Unknown agent (`404`)**: Use one of the supported aliases listed above (case-insensitive).
        """ + "\n"
    }
}
