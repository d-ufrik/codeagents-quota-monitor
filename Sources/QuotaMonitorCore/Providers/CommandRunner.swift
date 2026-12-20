import Foundation

public struct CommandResult: Sendable {
    public let stdout: String
    public let stderr: String
    public let exitCode: Int32
    public let timedOut: Bool

    public init(stdout: String, stderr: String, exitCode: Int32, timedOut: Bool = false) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
        self.timedOut = timedOut
    }
}

public protocol CommandExecuting: Sendable {
    func findExecutable(named name: String) -> String?
    func findInstalledDesktopApp(named appNames: [String]) -> String?
    func run(
        executablePath: String,
        arguments: [String],
        timeout: TimeInterval
    ) async -> CommandResult
    func runJSONRPC(
        executablePath: String,
        arguments: [String],
        initRequest: [String: Any],
        initializedNotification: [String: Any]?,
        requests: [[String: Any]],
        expectedResponseIDs: Set<Int>,
        timeout: TimeInterval
    ) async -> [Int: Data]
}

/// Locates local CLI binaries even when launched as a macOS .app bundle (minimal PATH)
/// and executes them with strict deadlines and non-blocking I/O.
public final class SystemCommandRunner: CommandExecuting, Sendable {
    private let extraSearchDirectories: [String]

    public init(extraSearchDirectories: [String] = []) {
        self.extraSearchDirectories = extraSearchDirectories
    }

    public func findExecutable(named name: String) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates: [String] = extraSearchDirectories + [
            "\(home)/.local/bin",
            "\(home)/.gemini/antigravity/bin",
            "\(home)/Library/Application Support/Antigravity/bin",
            "\(home)/.codex/packages/standalone/current/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "\(home)/.npm-global/bin",
            "\(home)/bin",
            "/usr/bin"
        ]

        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            candidates.append(contentsOf: pathEnv.split(separator: ":").map(String.init))
        }

        var seen = Set<String>()
        for dir in candidates where !dir.isEmpty {
            guard seen.insert(dir).inserted else { continue }
            let fullPath = (dir as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: fullPath) {
                return fullPath
            }
        }
        return nil
    }

    public func findInstalledDesktopApp(named appNames: [String]) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let appDirs = ["/Applications", "\(home)/Applications"]
        let fm = FileManager.default
        for appName in appNames {
            for dir in appDirs {
                let candidate = (dir as NSString).appendingPathComponent(appName)
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: candidate, isDirectory: &isDir), isDir.boolValue {
                    return appName
                }
            }
        }
        return nil
    }

    private func buildEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let requiredPaths = [
            "\(home)/.local/bin",
            "\(home)/.gemini/antigravity/bin",
            "\(home)/Library/Application Support/Antigravity/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        ]
        let existing = env["PATH"] ?? ""
        let merged = (requiredPaths + existing.split(separator: ":").map(String.init))
            .reduce(into: [String]()) { acc, item in
                if !item.isEmpty && !acc.contains(item) {
                    acc.append(item)
                }
            }
        env["PATH"] = merged.joined(separator: ":")
        env["HOME"] = home
        env["NO_COLOR"] = "1"
        return env
    }

    public func run(
        executablePath: String,
        arguments: [String],
        timeout: TimeInterval = 15.0
    ) async -> CommandResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.environment = self.buildEnvironment()

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                final class Box: @unchecked Sendable {
                    var stdoutData = Data()
                    var stderrData = Data()
                    var timedOut = false
                }
                let box = Box()
                let readGroup = DispatchGroup()

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    box.stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    readGroup.leave()
                }

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    box.stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    readGroup.leave()
                }

                do {
                    try process.run()
                } catch {
                    continuation.resume(
                        returning: CommandResult(
                            stdout: "",
                            stderr: error.localizedDescription,
                            exitCode: -1
                        )
                    )
                    return
                }

                let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
                timer.schedule(deadline: .now() + timeout)
                timer.setEventHandler {
                    if process.isRunning {
                        box.timedOut = true
                        process.terminate()
                        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) {
                            if process.isRunning {
                                kill(process.processIdentifier, SIGKILL)
                            }
                        }
                    }
                }
                timer.resume()

                process.waitUntilExit()
                timer.cancel()
                readGroup.wait()

                let out = String(data: box.stdoutData, encoding: .utf8) ?? ""
                let err = String(data: box.stderrData, encoding: .utf8) ?? ""
                continuation.resume(
                    returning: CommandResult(
                        stdout: out,
                        stderr: err,
                        exitCode: process.terminationStatus,
                        timedOut: box.timedOut
                    )
                )
            }
        }
    }

    public func runJSONRPC(
        executablePath: String,
        arguments: [String],
        initRequest: [String: Any],
        initializedNotification: [String: Any]?,
        requests: [[String: Any]],
        expectedResponseIDs: Set<Int>,
        timeout: TimeInterval = 10.0
    ) async -> [Int: Data] {
        let initData = (try? JSONSerialization.data(withJSONObject: initRequest)) ?? Data()
        let initializedData = initializedNotification.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        let requestPayloads = requests.compactMap { try? JSONSerialization.data(withJSONObject: $0) }
        let initID = initRequest["id"] as? Int ?? 1

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.environment = self.buildEnvironment()

                let stdinPipe = Pipe()
                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardInput = stdinPipe
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: [:])
                    return
                }

                DispatchQueue.global(qos: .utility).async {
                    _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                }

                let deadline = Date().addingTimeInterval(timeout)
                let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
                timer.schedule(deadline: .now() + timeout)
                timer.setEventHandler {
                    if process.isRunning {
                        process.terminate()
                        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4) {
                            if process.isRunning {
                                kill(process.processIdentifier, SIGKILL)
                            }
                        }
                    }
                }
                timer.resume()

                func writeLine(_ data: Data) {
                    var payload = data
                    payload.append(0x0A)
                    try? stdinPipe.fileHandleForWriting.write(contentsOf: payload)
                }

                writeLine(initData)

                let stdoutFD = stdoutPipe.fileHandleForReading.fileDescriptor
                var buffer = Data()
                var responses: [Int: Data] = [:]
                var sentFollowups = false

                func processBufferedLines() {
                    while let newlineIndex = buffer.firstIndex(of: 0x0A) {
                        let lineData = buffer.subdata(in: buffer.startIndex..<newlineIndex)
                        buffer.removeSubrange(buffer.startIndex...newlineIndex)
                        guard !lineData.isEmpty else { continue }
                        guard
                            let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                            let id = obj["id"] as? Int
                        else { continue }

                        if id == initID && !sentFollowups {
                            sentFollowups = true
                            if let initializedData {
                                writeLine(initializedData)
                            }
                            for req in requestPayloads {
                                writeLine(req)
                            }
                        }
                        if expectedResponseIDs.contains(id) {
                            responses[id] = lineData
                        }
                    }
                }

                var chunk = [UInt8](repeating: 0, count: 8192)
                while Date() < deadline && responses.count < expectedResponseIDs.count {
                    var pfd = pollfd(fd: stdoutFD, events: Int16(POLLIN), revents: 0)
                    let remainingMs = max(50, Int32(deadline.timeIntervalSinceNow * 1000))
                    let pollResult = poll(&pfd, 1, min(remainingMs, 250))
                    if pollResult > 0 {
                        let bytesRead = read(stdoutFD, &chunk, chunk.count)
                        if bytesRead > 0 {
                            buffer.append(contentsOf: chunk[0..<bytesRead])
                            processBufferedLines()
                        } else {
                            break
                        }
                    } else if !process.isRunning {
                        break
                    }
                }

                timer.cancel()
                try? stdinPipe.fileHandleForWriting.close()
                if process.isRunning {
                    process.terminate()
                }
                continuation.resume(returning: responses)
            }
        }
    }
}

/// Extracts the outermost JSON object `{ ... }` from text that may contain surrounding spinner/log noise.
public enum JSONExtractor {
    public static func extractJSONObject(from raw: String) -> Data? {
        guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}") else {
            return nil
        }
        guard start <= end else { return nil }
        let slice = String(raw[start...end])
        return slice.data(using: .utf8)
    }
}
