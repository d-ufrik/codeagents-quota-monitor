# Adding a New Coding Agent Provider

`codeagents-quota-monitor` is designed to make adding new local coding agents straightforward.

## Step 1: Register the Agent in `AgentKind`

Edit `Sources/QuotaMonitorCore/Models/QuotaModels.swift` and add a new case to `AgentKind`:

```swift
public enum AgentKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case antigravity
    case codex
    case claude
    case myAgent
    // Provide displayName, menuBarMonogram, shortCode, cliName, symbolName
}
```

## Step 2: Implement `AgentQuotaProvider`

Create a new file `Sources/QuotaMonitorCore/Providers/MyAgentProvider.swift` conforming to `AgentQuotaProvider`:

```swift
import Foundation

public final class MyAgentProvider: AgentQuotaProvider, Sendable {
    public let kind: AgentKind = .myAgent
    private let runner: CommandExecuting

    public init(runner: CommandExecuting = SystemCommandRunner()) {
        self.runner = runner
    }

    public func fetchSnapshot() async -> AgentQuotaSnapshot {
        guard let cliPath = runner.findExecutable(named: kind.cliName) else {
            return AgentQuotaSnapshot(agent: kind, status: .notInstalled)
        }
        let result = await runner.run(executablePath: cliPath, arguments: ["usage", "--json"], timeout: 15.0)
        // Parse JSON into AccountInfo and [QuotaGroup] with .shortTerm (5h/daily) & .weekly buckets
        ...
    }
}
```

### Best Practices for Providers
- **Use official CLI flags or stdio JSON-RPC**: Never parse private keychain secrets or browser cookies.
- **Normalize to remaining fraction (`0.0 ... 1.0`)**: If a CLI reports `usedPercent`, convert via `(100 - usedPercent) / 100.0`.
- **Keep parsers `public static`**: Pure static parsing helpers make unit testing fast and deterministic without needing live credentials in CI.
- **Degrade cleanly when signed out**: Return `.inactive(reason: "...")` so signed-out agents never trigger `≤ 10%` alerts.

## Step 3: Wire into `QuotaAggregator` and UI Accent

1. Add `MyAgentProvider(runner: runner)` to `QuotaAggregator.init` in `Sources/QuotaMonitorCore/Services/QuotaAggregator.swift`.
2. Add an accent color case in `AgentCardView.swift`.
3. Add unit tests in `Tests/QuotaMonitorCoreTests/` covering active, signed-out, and error payloads.
