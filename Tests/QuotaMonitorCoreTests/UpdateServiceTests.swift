import Foundation
import Testing
@testable import QuotaMonitorCore

@Suite("Secure GitHub Auto-Updater")
struct UpdateServiceTests {
    @Test("Parses and compares semantic versions cleanly")
    func semanticVersionComparison() {
        #expect(SemanticVersion(parsing: "v0.1.0") == SemanticVersion(0, 1, 0))
        #expect(SemanticVersion(parsing: "0.2.0")! > SemanticVersion(parsing: "0.1.0")!)
        #expect(SemanticVersion(parsing: "0.2.1")! > SemanticVersion(parsing: "0.2.0")!)
        #expect(SemanticVersion(parsing: "1.0.0")! > SemanticVersion(parsing: "0.9.9")!)
        #expect(SemanticVersion(parsing: "v0.2.0-beta.1") == nil)
        #expect(SemanticVersion(parsing: "not-a-version") == nil)
    }

    @Test("Parses GitHub latest release payload and validates HTTPS GitHub hosts")
    func parsesGitHubRelease() throws {
        let json = """
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/d-ufrik/codeagents-quota-monitor/releases/tag/v0.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "codeagents-quota-monitor-0.2.0-macos-universal.zip",
              "browser_download_url": "https://github.com/d-ufrik/codeagents-quota-monitor/releases/download/v0.2.0/codeagents-quota-monitor-0.2.0-macos-universal.zip"
            },
            {
              "name": "SHA256SUMS.txt",
              "browser_download_url": "https://github.com/d-ufrik/codeagents-quota-monitor/releases/download/v0.2.0/SHA256SUMS.txt"
            }
          ]
        }
        """.data(using: .utf8)!

        let info = try UpdateSecurity.parseLatestRelease(from: json)
        #expect(info.version == SemanticVersion(0, 2, 0))
        #expect(info.zipAssetName == "codeagents-quota-monitor-0.2.0-macos-universal.zip")
        #expect(info.checksumsURL != nil)
    }

    @Test("Rejects non-HTTPS or untrusted third-party download hosts")
    func rejectsUntrustedHosts() {
        #expect(UpdateSecurity.isAllowedDownloadURL(URL(string: "https://github.com/a/b")!) == true)
        #expect(UpdateSecurity.isAllowedDownloadURL(URL(string: "https://objects.githubusercontent.com/abc")!) == true)
        #expect(UpdateSecurity.isAllowedDownloadURL(URL(string: "http://github.com/a/b")!) == false)
        #expect(UpdateSecurity.isAllowedDownloadURL(URL(string: "https://evil.example.com/app.zip")!) == false)
    }

    @Test("Verifies SHA-256 checksums and rejects tampered payloads")
    func verifiesSHA256Checksums() throws {
        let payload = Data("trusted-release-archive-bytes".utf8)
        let expectedHash = UpdateSecurity.sha256Hex(of: payload)
        let sums = """
        0000000000000000000000000000000000000000000000000000000000000000  codeagents-quota-monitor-0.2.0-macos-universal.dmg
        \(expectedHash)  codeagents-quota-monitor-0.2.0-macos-universal.zip
        """

        // Valid payload succeeds
        try UpdateSecurity.verifyArchive(
            data: payload,
            assetName: "codeagents-quota-monitor-0.2.0-macos-universal.zip",
            sumsText: sums
        )

        // Tampered payload throws checksumMismatch
        let tampered = Data("tampered-release-archive-bytes".utf8)
        #expect(throws: UpdateError.self) {
            try UpdateSecurity.verifyArchive(
                data: tampered,
                assetName: "codeagents-quota-monitor-0.2.0-macos-universal.zip",
                sumsText: sums
            )
        }
    }
}
