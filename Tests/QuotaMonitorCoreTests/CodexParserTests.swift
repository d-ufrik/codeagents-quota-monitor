import Foundation
import Testing
@testable import QuotaMonitorCore

@Suite("Codex Provider Parsing")
struct CodexParserTests {
    @Test("Parses codex app-server account, rateLimits, and config RPC responses")
    func parsesRPCResponses() throws {
        let accountJSON = """
        {"id":2,"result":{"account":{"type":"chatgpt","email":"builder@example.dev","planType":"plus","workspaceName":null},"requiresOpenaiAuth":true}}
        """.data(using: .utf8)

        let rateLimitsJSON = """
        {"id":3,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":0,"windowDurationMins":300,"resetsAt":1797732734},"secondary":{"usedPercent":1,"windowDurationMins":10080,"resetsAt":1798173403},"planType":"plus"},"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":0,"windowDurationMins":300,"resetsAt":1797732734},"secondary":{"usedPercent":1,"windowDurationMins":10080,"resetsAt":1798173403},"planType":"plus"}},"rateLimitResetCredits":{"availableCount":1,"credits":[{"status":"available","title":"Full reset (Weekly + 5 hr)","expiresAt":1798262690}]}}}
        """.data(using: .utf8)

        let configJSON = """
        {"id":4,"result":{"config":{"model":"gpt-6-luna","model_reasoning_effort":"high"}}}
        """.data(using: .utf8)

        let snapshot = CodexProvider.parseRPCResponses(
            accountData: accountJSON,
            rateLimitsData: rateLimitsJSON,
            configData: configJSON
        )

        #expect(snapshot.status == .active)
        #expect(snapshot.account?.email == "builder@example.dev")
        #expect(snapshot.account?.accountType == "ChatGPT")
        #expect(snapshot.account?.planBadge == "Plus")
        #expect(snapshot.account?.detailNote == "GPT-6-Luna (reasoning high)")
        #expect(snapshot.bonusBadge == "1 free reset credit")
        #expect(snapshot.bonusInfo?.title == "Full reset (Weekly + 5 hr)")
        #expect(snapshot.bonusInfo?.expiresAt == Date(timeIntervalSince1970: 1798262690))
        #expect(snapshot.bonusInfo?.howToUse.contains("/usage") == true)
        #expect(snapshot.bonusInfo?.actionURL?.absoluteString == "https://chatgpt.com/codex/settings/usage")

        #expect(snapshot.groups.count == 1)
        let buckets = snapshot.groups[0].buckets
        #expect(buckets.count == 2)
        #expect(buckets[0].windowKind == .shortTerm)
        #expect(buckets[0].remainingFraction == 1.0)
        #expect(buckets[1].windowKind == .weekly)
        #expect(abs(buckets[1].remainingFraction - 0.99) < 0.0001)
    }

    @Test("Handles API key accounts cleanly as inactive rolling quota")
    func handlesAPIKeyAccount() {
        let accountJSON = """
        {"id":2,"result":{"account":{"type":"apiKey"},"requiresOpenaiAuth":false}}
        """.data(using: .utf8)
        let rateLimitsJSON = """
        {"id":3,"result":{"rateLimits":{"primary":null,"secondary":null}}}
        """.data(using: .utf8)

        let snapshot = CodexProvider.parseRPCResponses(
            accountData: accountJSON,
            rateLimitsData: rateLimitsJSON,
            configData: nil
        )
        #expect(snapshot.account?.accountType == "OpenAI API Key")
        #expect(snapshot.account?.planBadge == "Pay-as-you-go")
        #expect(!snapshot.status.isActive)
    }
}
