import CryptoKit
import Foundation

/// Semantic version (`major.minor.patch`) supporting clean GitHub tag parsing (e.g. `v0.2.0`).
public struct SemanticVersion: Comparable, Equatable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(_ major: Int, _ minor: Int, _ patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(parsing raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        // Reject prerelease tags (e.g. 0.2.0-beta.1) from stable update comparison
        guard !stripped.contains("-") else { return nil }
        let parts = stripped.split(separator: ".").map(String.init)
        guard parts.count >= 2, parts.count <= 3,
              let maj = Int(parts[0]), maj >= 0,
              let min = Int(parts[1]), min >= 0
        else { return nil }
        let pat: Int
        if parts.count == 3 {
            guard let p = Int(parts[2]), p >= 0 else { return nil }
            pat = p
        } else {
            pat = 0
        }
        self.major = maj
        self.minor = min
        self.patch = pat
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

/// Metadata for a newer release published on GitHub Releases.
public struct UpdateReleaseInfo: Equatable, Sendable {
    public let version: SemanticVersion
    public let tagName: String
    public let releasePageURL: URL
    public let zipDownloadURL: URL
    public let zipAssetName: String
    public let checksumsURL: URL?
    public let publishedAt: String?

    public init(
        version: SemanticVersion,
        tagName: String,
        releasePageURL: URL,
        zipDownloadURL: URL,
        zipAssetName: String,
        checksumsURL: URL?,
        publishedAt: String? = nil
    ) {
        self.version = version
        self.tagName = tagName
        self.releasePageURL = releasePageURL
        self.zipDownloadURL = zipDownloadURL
        self.zipAssetName = zipAssetName
        self.checksumsURL = checksumsURL
        self.publishedAt = publishedAt
    }
}

public enum UpdateCheckOutcome: Equatable, Sendable {
    case upToDate(current: SemanticVersion)
    case updateAvailable(UpdateReleaseInfo)
}

public enum UpdateError: LocalizedError, Equatable, Sendable {
    case invalidURL(String)
    case untrustedDownloadHost(String)
    case networkFailure(String)
    case invalidReleasePayload(String)
    case missingChecksumsAsset
    case missingChecksumEntry(String)
    case checksumMismatch(expected: String, actual: String)
    case extractionFailed(String)
    case codeSignatureInvalid(String)
    case teamIdentifierMismatch(expected: String, actual: String)
    case installFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let s): return "Invalid update URL: \(s)"
        case .untrustedDownloadHost(let host): return "Blocked untrusted download host: \(host)"
        case .networkFailure(let msg): return "Update check failed: \(msg)"
        case .invalidReleasePayload(let msg): return "Unexpected GitHub release format: \(msg)"
        case .missingChecksumsAsset: return "Release is missing SHA256SUMS.txt; refusing unverified update."
        case .missingChecksumEntry(let name): return "No SHA-256 entry found for \(name)."
        case .checksumMismatch: return "SHA-256 verification failed — downloaded archive may be corrupted or tampered."
        case .extractionFailed(let msg): return "Could not extract update archive: \(msg)"
        case .codeSignatureInvalid(let msg): return "Downloaded app failed code signature verification: \(msg)"
        case .teamIdentifierMismatch(let exp, let act): return "Signing team mismatch (expected \(exp), got \(act))."
        case .installFailed(let msg): return "Could not install update: \(msg)"
        }
    }
}

/// Pure security & parsing helpers for GitHub Releases updates (fully unit-tested).
public enum UpdateSecurity {
    public static let allowedHosts: Set<String> = [
        "github.com",
        "api.github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
        "github-releases.githubusercontent.com"
    ]

    public static func isAllowedDownloadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased()
        else { return false }
        return allowedHosts.contains(host)
    }

    public static func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Parses standard `shasum -a 256` output (`<hex>  <filename>`).
    public static func parseSHA256Sums(_ text: String) -> [String: String] {
        var map: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let parts = trimmed.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            guard parts.count == 2 else { continue }
            let hash = String(parts[0]).lowercased()
            let file = String(parts[1]).trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "*"))
            guard hash.count == 64, hash.allSatisfy({ $0.isHexDigit }) else { continue }
            map[file] = hash
        }
        return map
    }

    /// Verifies downloaded ZIP bytes against `SHA256SUMS.txt`.
    public static func verifyArchive(data: Data, assetName: String, sumsText: String) throws {
        let sums = parseSHA256Sums(sumsText)
        guard let expected = sums[assetName] ?? sums.first(where: { $0.key.hasSuffix("macos-universal.zip") })?.value else {
            throw UpdateError.missingChecksumEntry(assetName)
        }
        let actual = sha256Hex(of: data)
        guard actual == expected else {
            throw UpdateError.checksumMismatch(expected: expected, actual: actual)
        }
    }

    // MARK: - GitHub Release JSON Parsing

    private struct GitHubReleaseDTO: Decodable {
        let tag_name: String
        let html_url: String
        let draft: Bool?
        let prerelease: Bool?
        let published_at: String?
        let assets: [AssetDTO]

        struct AssetDTO: Decodable {
            let name: String
            let browser_download_url: String
        }
    }

    public static func parseLatestRelease(from jsonData: Data) throws -> UpdateReleaseInfo {
        let dto: GitHubReleaseDTO
        do {
            dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: jsonData)
        } catch {
            throw UpdateError.invalidReleasePayload(error.localizedDescription)
        }

        if dto.draft == true || dto.prerelease == true {
            throw UpdateError.invalidReleasePayload("Latest release is marked draft or prerelease.")
        }

        guard let version = SemanticVersion(parsing: dto.tag_name) else {
            throw UpdateError.invalidReleasePayload("Unrecognized version tag: \(dto.tag_name)")
        }
        guard let pageURL = URL(string: dto.html_url), isAllowedDownloadURL(pageURL) else {
            throw UpdateError.invalidURL(dto.html_url)
        }

        // Prefer versioned Universal ZIP (matches SHA256SUMS.txt), falling back to latest alias
        let versionedZipName = "codeagents-quota-monitor-\(version.description)-macos-universal.zip"
        let zipAsset = dto.assets.first(where: { $0.name == versionedZipName })
            ?? dto.assets.first(where: { $0.name.hasSuffix("macos-universal.zip") })

        guard let zipAsset else {
            throw UpdateError.invalidReleasePayload("No macOS Universal ZIP archive attached to \(dto.tag_name).")
        }
        guard let zipURL = URL(string: zipAsset.browser_download_url) else {
            throw UpdateError.invalidURL(zipAsset.browser_download_url)
        }
        guard isAllowedDownloadURL(zipURL) else {
            throw UpdateError.untrustedDownloadHost(zipURL.host ?? "unknown")
        }

        var checksumsURL: URL?
        if let sumsAsset = dto.assets.first(where: { $0.name == "SHA256SUMS.txt" }) {
            guard let url = URL(string: sumsAsset.browser_download_url) else {
                throw UpdateError.invalidURL(sumsAsset.browser_download_url)
            }
            guard isAllowedDownloadURL(url) else {
                throw UpdateError.untrustedDownloadHost(url.host ?? "unknown")
            }
            checksumsURL = url
        }

        return UpdateReleaseInfo(
            version: version,
            tagName: dto.tag_name,
            releasePageURL: pageURL,
            zipDownloadURL: zipURL,
            zipAssetName: zipAsset.name,
            checksumsURL: checksumsURL,
            publishedAt: dto.published_at
        )
    }
}

/// Checks GitHub Releases for newer versions and securely downloads, SHA-256 verifies,
/// validates code signatures, swaps the `.app` bundle, and relaunches transparently.
public final class GitHubUpdateService: Sendable {
    public static let defaultRepo = "d-ufrik/codeagents-quota-monitor"
    public static let fallbackVersion = SemanticVersion(0, 3, 1)

    private let repo: String

    public init(repo: String = GitHubUpdateService.defaultRepo) {
        self.repo = repo
    }

    public static var currentInstalledVersion: SemanticVersion {
        if let raw = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           let parsed = SemanticVersion(parsing: raw) {
            return parsed
        }
        return fallbackVersion
    }

    public func checkForUpdates(
        currentVersion: SemanticVersion = GitHubUpdateService.currentInstalledVersion
    ) async throws -> UpdateCheckOutcome {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            throw UpdateError.invalidURL(repo)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("codeagents-quota-monitor/\(currentVersion.description)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw UpdateError.networkFailure("GitHub API returned HTTP \(http.statusCode)")
        }

        let release = try UpdateSecurity.parseLatestRelease(from: data)
        if release.version > currentVersion {
            return .updateAvailable(release)
        }
        return .upToDate(current: currentVersion)
    }

    /// Downloads the release ZIP + SHA256SUMS.txt, verifies SHA-256 + codesign, stages atomic swap,
    /// and schedules transparent relaunch. Caller should terminate the current app when this returns.
    public func downloadVerifyAndStageInstall(
        release: UpdateReleaseInfo,
        onStage: @escaping @Sendable (String) -> Void
    ) async throws {
        guard UpdateSecurity.isAllowedDownloadURL(release.zipDownloadURL) else {
            throw UpdateError.untrustedDownloadHost(release.zipDownloadURL.host ?? "unknown")
        }
        guard let sumsURL = release.checksumsURL else {
            throw UpdateError.missingChecksumsAsset
        }
        guard UpdateSecurity.isAllowedDownloadURL(sumsURL) else {
            throw UpdateError.untrustedDownloadHost(sumsURL.host ?? "unknown")
        }

        onStage("Downloading v\(release.version)…")
        let zipData = try await fetchVerifiedHTTPSData(from: release.zipDownloadURL)

        onStage("Verifying SHA-256 checksum…")
        let sumsData = try await fetchVerifiedHTTPSData(from: sumsURL)
        guard let sumsText = String(data: sumsData, encoding: .utf8) else {
            throw UpdateError.missingChecksumsAsset
        }
        try UpdateSecurity.verifyArchive(data: zipData, assetName: release.zipAssetName, sumsText: sumsText)

        onStage("Extracting & verifying signature…")
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("codeagents-update-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let zipFile = tempDir.appendingPathComponent(release.zipAssetName)
        let extractDir = tempDir.appendingPathComponent("extracted", isDirectory: true)
        try zipData.write(to: zipFile, options: .atomic)
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

        let dittoExit = runSync("/usr/bin/ditto", ["-x", "-k", zipFile.path, extractDir.path])
        guard dittoExit == 0 else {
            try? fm.removeItem(at: tempDir)
            throw UpdateError.extractionFailed("ditto exited with status \(dittoExit)")
        }

        let extractedApp = extractDir.appendingPathComponent("codeagents-quota-monitor.app")
        guard fm.fileExists(atPath: extractedApp.path) else {
            try? fm.removeItem(at: tempDir)
            throw UpdateError.extractionFailed("codeagents-quota-monitor.app not found in archive")
        }

        // Verify signature integrity on extracted bundle
        let verifyExit = runSync("/usr/bin/codesign", ["--verify", "--deep", "--strict", extractedApp.path])
        guard verifyExit == 0 else {
            try? fm.removeItem(at: tempDir)
            throw UpdateError.codeSignatureInvalid("codesign verification exited \(verifyExit)")
        }

        // If current running app has an Apple Developer TeamIdentifier, enforce identical TeamIdentifier
        let targetAppURL = resolveInstallDestination()
        if let currentTeam = readTeamIdentifier(at: Bundle.main.bundleURL), !currentTeam.isEmpty {
            let newTeam = readTeamIdentifier(at: extractedApp) ?? ""
            guard newTeam == currentTeam else {
                try? fm.removeItem(at: tempDir)
                throw UpdateError.teamIdentifierMismatch(expected: currentTeam, actual: newTeam.isEmpty ? "unsigned/ad-hoc" : newTeam)
            }
        }

        onStage("Installing & relaunching…")
        try launchDetachedSwapAndRelaunch(
            stagedApp: extractedApp,
            targetApp: targetAppURL,
            tempDir: tempDir,
            currentPID: ProcessInfo.processInfo.processIdentifier
        )
    }

    private func fetchVerifiedHTTPSData(from url: URL) async throws -> Data {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        req.setValue("codeagents-quota-monitor/\(Self.currentInstalledVersion.description)", forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw UpdateError.networkFailure(error.localizedDescription)
        }
        if let finalURL = response.url, !UpdateSecurity.isAllowedDownloadURL(finalURL) {
            throw UpdateError.untrustedDownloadHost(finalURL.host ?? "unknown")
        }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw UpdateError.networkFailure("Download failed with HTTP \(http.statusCode)")
        }
        return data
    }

    private func resolveInstallDestination() -> URL {
        let fm = FileManager.default
        let current = Bundle.main.bundleURL
        if current.pathExtension == "app" {
            let parent = current.deletingLastPathComponent().path
            if fm.isWritableFile(atPath: parent) {
                return current
            }
        }
        if fm.isWritableFile(atPath: "/Applications") {
            return URL(fileURLWithPath: "/Applications/codeagents-quota-monitor.app")
        }
        let userApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        try? fm.createDirectory(at: userApps, withIntermediateDirectories: true)
        return userApps.appendingPathComponent("codeagents-quota-monitor.app")
    }

    private func runSync(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
            return p.terminationStatus
        } catch {
            return -1
        }
    }

    private func readTeamIdentifier(at appURL: URL) -> String? {
        guard appURL.pathExtension == "app" else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        p.arguments = ["-dv", "--verbose=2", appURL.path]
        let pipe = Pipe()
        p.standardOutput = FileHandle.nullDevice
        p.standardError = pipe
        do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let text = String(data: data, encoding: .utf8) ?? ""
            for line in text.components(separatedBy: .newlines) {
                if line.hasPrefix("TeamIdentifier=") {
                    let val = String(line.dropFirst("TeamIdentifier=".count)).trimmingCharacters(in: .whitespaces)
                    return val == "not set" ? nil : val
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    private func launchDetachedSwapAndRelaunch(
        stagedApp: URL,
        targetApp: URL,
        tempDir: URL,
        currentPID: Int32
    ) throws {
        // Atomic swap helper: waits for current app exit, moves old app aside, installs verified new app,
        // rolls back on failure, clears quarantine attribute on self-updated bundle, and relaunches.
        let script = """
        #!/bin/sh
        set -eu
        PID="$1"
        STAGED="$2"
        TARGET="$3"
        TEMPDIR="$4"
        BACKUP="${TARGET}.previous.$$"

        # Wait up to 8 seconds for the current process to exit cleanly
        i=0
        while kill -0 "$PID" 2>/dev/null && [ "$i" -lt 40 ]; do
          sleep 0.2
          i=$((i + 1))
        done

        if [ -e "$TARGET" ]; then
          mv "$TARGET" "$BACKUP"
        fi

        if cp -R "$STAGED" "$TARGET"; then
          rm -rf "$BACKUP"
          /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true
          rm -rf "$TEMPDIR"
          /usr/bin/open "$TARGET"
        else
          if [ -e "$BACKUP" ]; then
            mv "$BACKUP" "$TARGET"
          fi
          rm -rf "$TEMPDIR"
          exit 1
        fi
        """

        let scriptURL = tempDir.appendingPathComponent("apply-update.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = [scriptURL.path, "\(currentPID)", stagedApp.path, targetApp.path, tempDir.path]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        do {
            try helper.run()
        } catch {
            throw UpdateError.installFailed(error.localizedDescription)
        }
    }
}
