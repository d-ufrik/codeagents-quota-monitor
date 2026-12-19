import Foundation
import Testing
@testable import QuotaMonitorCore

@Suite("Antigravity Provider Parsing")
struct AntigravityParserTests {
    @Test("Parses agy usage --json payload with weekly and 5h buckets")
    func parsesUsageJSON() throws {
        let sample = """
        {"conversation_id":"","status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","description":"Models within this group: Gemini Neon, Gemini Carbon","buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.8836,"reset_time":"2026-12-25T23:21:36Z"},{"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":0.6472,"reset_time":"2026-12-19T22:20:25Z"}]},{"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5","buckets":[{"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":1},{"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1}]}]}}}
        """

        let groups = try AntigravityProvider.parseUsageJSON(sample)
        #expect(groups.count == 2)

        let gemini = groups[0]
        #expect(gemini.name == "Gemini Models")
        #expect(gemini.subtitle == "Gemini Neon, Gemini Carbon")
        #expect(gemini.buckets.count == 2)
        #expect(gemini.buckets[0].windowKind == .shortTerm)
        #expect(abs(gemini.buckets[0].remainingFraction - 0.6472) < 0.0001)
        #expect(gemini.buckets[0].resetAt != nil)

        #expect(gemini.buckets[1].windowKind == .weekly)
        #expect(abs(gemini.buckets[1].remainingFraction - 0.8836) < 0.0001)

        let thirdParty = groups[1]
        #expect(thirdParty.buckets[0].statusText == "Quota available")
    }

    @Test("Parses agy login --status email and OAuth account type")
    func parsesLoginStatus() {
        let output = "Signed in as developer@example.com (Google OAuth).\n"
        let info = AntigravityProvider.parseLoginStatus(output, tierHint: "Google AI")
        #expect(info?.email == "developer@example.com")
        #expect(info?.accountType == "Google OAuth")
        #expect(info?.planBadge == "Google AI")
    }
}
