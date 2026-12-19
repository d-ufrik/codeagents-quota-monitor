import Foundation
import Testing
@testable import QuotaMonitorCore

@Suite("Claude Provider Parsing")
struct ClaudeParserTests {
    @Test("Handles logged-out Claude auth status with trailing CLI noise")
    func parsesLoggedOutStatus() {
        let raw = """
        {
          "loggedIn": false,
          "authMethod": "none",
          "apiProvider": "firstParty"
        }
        B 
        """
        let snap = ClaudeProvider.parseAuthStatus(raw)
        #expect(snap.agent == .claude)
        #expect(!snap.status.isActive)
        #expect(snap.account?.planBadge == "Not Signed In")
    }

    @Test("Handles active Claude Pro subscription auth status")
    func parsesLoggedInStatus() {
        let raw = """
        {
          "loggedIn": true,
          "authMethod": "claudeai",
          "apiProvider": "firstParty",
          "email": "dev@example.com",
          "subscriptionType": "pro"
        }
        """
        let snap = ClaudeProvider.parseAuthStatus(raw)
        #expect(snap.status == .active)
        #expect(snap.account?.email == "dev@example.com")
        #expect(snap.account?.accountType == "Claude OAuth")
        #expect(snap.account?.planBadge == "Claude Pro")
    }
}
