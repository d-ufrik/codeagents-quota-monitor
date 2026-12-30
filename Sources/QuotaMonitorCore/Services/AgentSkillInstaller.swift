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
        # Usage:
        #   get-quota.sh              # Returns JSON for all agents
        #   get-quota.sh <agent>      # Returns JSON for one agent (codex, agy, antigravity, claude)
        set -eu

        SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
        CONFIG_FILE="$SCRIPT_DIR/../config.env"

        HOST="127.0.0.1"
        PORT="\(LocalQuotaAPIServer.defaultPort)"

        if [ -f "$CONFIG_FILE" ]; then
          # Read HOST and PORT safely without executing arbitrary shell code
          CFG_HOST="$(grep -E '^HOST=' "$CONFIG_FILE" | tail -n 1 | cut -d'=' -f2- | tr -d '[:space:]' || true)"
          CFG_PORT="$(grep -E '^PORT=' "$CONFIG_FILE" | tail -n 1 | cut -d'=' -f2- | tr -d '[:space:]' || true)"
          [ -n "$CFG_HOST" ] && HOST="$CFG_HOST"
          [ -n "$CFG_PORT" ] && PORT="$CFG_PORT"
        fi

        if [ "$#" -ge 1 ] && [ -n "$1" ]; then
          AGENT="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
          URL="http://${HOST}:${PORT}/quotas/${AGENT}"
        else
          URL="http://${HOST}:${PORT}/quotas"
        fi

        if ! RESPONSE="$(curl -fsS --max-time 3 "$URL" 2>/dev/null)"; then
          printf 'Error: Could not reach CodeAgents Quota Monitor at %s\n' "$URL" >&2
          printf 'Make sure CodeAgents Quota Monitor is running and config.env matches its configured port.\n' >&2
          exit 1
        fi

        printf '%s\n' "$RESPONSE"
        """ + "\n"
    }

    public static func renderSkillMarkdown() -> String {
        """
        ---
        name: agent-quotas
        description: Query live remaining 5-hour/daily and weekly quota levels for local coding agents (Antigravity/agy, Codex, Claude Code) via CodeAgents Quota Monitor's fast local HTTP API. Use when checking your own remaining quota, deciding whether enough budget remains for a long task, comparing usage across agents, or handling rate-limit questions.
        ---

        # Agent Quotas

        Reads cached, sub-millisecond quota snapshots directly from **CodeAgents Quota Monitor** running on loopback (`127.0.0.1`). No external network calls, no credentials, and zero CLI spawn overhead.

        ## Quick Usage

        Run the single helper script with an optional coding agent name:

        ```sh
        # Query a specific agent
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh codex
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh agy
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh claude

        # Query all agents at once
        ~/.agents/skills/agent-quotas/scripts/get-quota.sh
        ```

        ### Supported Agent Aliases

        | Agent | Accepted Arguments |
        | :--- | :--- |
        | **Antigravity** | `agy`, `antigravity`, `gemini` |
        | **Codex** | `codex`, `cdx`, `openai` |
        | **Claude Code** | `claude`, `claude-code`, `claudecode`, `cld`, `anthropic` |

        ## JSON Response Schema

        ### Single Agent (`get-quota.sh codex`)

        ```json
        {
          "active": true,
          "accountType": "ChatGPT",
          "agent": "codex",
          "bonusCredit": "1 free reset credit",
          "cliName": "codex",
          "displayName": "Codex",
          "groups": [
            {
              "id": "codex",
              "name": "Codex Usage",
              "buckets": [
                {
                  "id": "codex-primary",
                  "remainingFraction": 0.84,
                  "remainingPercent": 84.0,
                  "resetAt": "2026-12-30T03:45:00Z",
                  "title": "5h Limit",
                  "window": "5h"
                }
              ]
            }
          ],
          "lowestShortTermPercent": 84.0,
          "lowestWeeklyPercent": 92.0,
          "planBadge": "Plus",
          "status": "active"
        }
        ```

        ### Key Fields

        - `active` (`bool`): `true` when signed in with live quota data.
        - `status` (`string`): `active`, `inactive`, `cli_missing`, `not_installed`, or `error`.
        - `lowestShortTermPercent` / `lowestWeeklyPercent` (`number | null`): Lowest remaining percentage (`0`–`100`) across all model groups for the `5h / Daily` and `7d Weekly` windows.
        - `groups[].buckets[]`: Per-window breakdown including `remainingPercent`, `remainingFraction`, and ISO-8601 `resetAt`.
        - `bonusCredit` (`string | null`): Present when the provider offers banked reset credits (e.g., Codex).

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
