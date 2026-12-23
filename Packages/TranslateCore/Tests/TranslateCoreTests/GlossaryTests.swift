import Foundation
import XCTest
@testable import TranslateCore

final class GlossaryTests: XCTestCase {
    private let manor = GlossaryEntry(zh: "银蔷薇庄园", en: "Silver Rose Manor", aliases: ["蔷薇庄园", "庄园"], type: "place")
    private let rose = GlossaryEntry(zh: "银蔷薇", en: "the Silver Rose", type: "item")
    private let lin = GlossaryEntry(zh: "林知远", en: "Lin Zhiyuan", aliases: ["老林", "Dr. Lin"], type: "character")
    private let phrase = GlossaryEntry(zh: "落灯", en: "douse the lamps", type: "phrase")
    private var all: [GlossaryEntry] { [rose, manor, lin, phrase] }

    private actor Model {
        var answers: [String]
        private(set) var prompts = [(system: String, user: String)]()
        init(_ answers: [String]) { self.answers = answers }
        func reply(_ system: String, _ user: String) -> String {
            prompts.append((system, user))
            return answers.removeFirst()
        }
    }

    private func translate(_ text: String, _ model: Model, context: [ContextTurn] = [], tag: String? = nil) async throws -> ConstrainedTranslation {
        try await ConstrainedTranslator.translate(text, target: "English", matcher: GlossaryMatcher(entries: all), context: context,
                                                  speakerTag: tag) { await model.reply($0, $1) }
    }

    func testCanonicalAndAliasesResolveToTheSameEntry() {
        let matcher = GlossaryMatcher(entries: all)
        for text in ["林知远来了", "老林来了", "dr. lin来了"] {
            XCTAssertEqual(matcher.matches(in: text).map(\.entry.en), ["Lin Zhiyuan"], text)
        }
        XCTAssertTrue(matcher.matches(in: "今天天气不错").isEmpty)
    }

    func testLongestOverlappingTermWins() {
        let matches = GlossaryMatcher(entries: all).matches(in: "银蔷薇庄园里的银蔷薇不见了，庄园乱了")
        XCTAssertEqual(matches.map(\.entry.en), ["Silver Rose Manor", "the Silver Rose", "Silver Rose Manor"])
        XCTAssertEqual(matches.map(\.range), [0..<5, 7..<10, 14..<16])
    }

    func testLatinAliasNeedsWholeWord() {
        let matcher = GlossaryMatcher(entries: [GlossaryEntry(zh: "安", en: "Ann", aliases: ["An"])])
        XCTAssertTrue(matcher.matches(in: "Another").isEmpty)
        XCTAssertEqual(matcher.matches(in: "叫An吗").count, 1)
    }

    func testImportValidatesAndRoundTrips() throws {
        let json = """
        [{"zh":"林知远","en":"Lin Zhiyuan","aliases":["老林"],"type":"character"},
         {"zh":"","en":"Nobody"},
         {"zh":"林知远","en":"Someone Else"},
         {"zh":"灯塔","en":"Lighthouse"}]
        """
        let result = try GlossaryCodec.parse(Data(json.utf8))
        XCTAssertEqual(result.entries.map(\.en), ["Lin Zhiyuan", "Lighthouse"])
        XCTAssertEqual(result.issues.count, 2)
        XCTAssertEqual(try GlossaryCodec.parse(GlossaryCodec.export(result.entries)).entries, result.entries)
        XCTAssertThrowsError(try GlossaryCodec.parse(Data("{\"zh\":1}".utf8)))
        XCTAssertThrowsError(try GlossaryCodec.parse(Data("not json".utf8)))
    }

    @MainActor
    func testLibraryKeepsSeveralProfiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TranslateStore(rootURL: root)
        let library = GlossaryLibrary(store: store)
        try library.save(GlossaryProfile(name: "A", entries: [lin]))
        let b = GlossaryProfile(name: "B", entries: [manor])
        try library.save(b)
        XCTAssertEqual(GlossaryLibrary(store: store).profiles.map(\.name), ["A", "B"])
        try library.delete(b.id)
        XCTAssertEqual(GlossaryLibrary(store: store).profiles.map(\.entries), [[lin]])
    }

    func testProtectReusesOnePlaceholderAndKeepsTheOriginal() {
        let source = "老林说林知远在庄园落灯"
        let protected = TermProtection.protect(source, matches: GlossaryMatcher(entries: all).matches(in: source))
        XCTAssertEqual(protected.original, source)
        XCTAssertEqual(protected.text, "⟦T1⟧说⟦T1⟧在⟦T2⟧落灯")
        XCTAssertEqual(protected.guided, [phrase])
    }

    func testRestoreToleratesRewrittenBracketsAndReordering() throws {
        let source = "老林在庄园"
        let protected = TermProtection.protect(source, matches: GlossaryMatcher(entries: all).matches(in: source))
        XCTAssertEqual(try TermProtection.restore("At[[ t2 ]], 【T1】waits.", for: protected), "At Silver Rose Manor, Lin Zhiyuan waits.")
        XCTAssertThrowsError(try TermProtection.restore("He waits at ⟦T2⟧.", for: protected)) {
            XCTAssertEqual($0 as? TermProtection.RestoreError, .missing(["Lin Zhiyuan"]))
        }
        XCTAssertThrowsError(try TermProtection.restore("⟦T1⟧ ⟦T2⟧ ⟦T9⟧", for: protected))
        XCTAssertThrowsError(try TermProtection.restore("⟦T1⟧ ⟦T2⟧ ⟦Tx⟧", for: protected))
    }

    func testRestoreDoesNotDoubleTheArticle() throws {
        let protected = TermProtection.protect("银蔷薇", matches: GlossaryMatcher(entries: all).matches(in: "银蔷薇"))
        XCTAssertEqual(try TermProtection.restore("Where is the ⟦T1⟧?", for: protected), "Where is the Silver Rose?")
    }

    func testPlaceholderPathTakesOneCall() async throws {
        let model = Model(["⟦T1⟧ is at ⟦T2⟧."])
        let result = try await translate("老林在庄园。", model)
        XCTAssertEqual(result, ConstrainedTranslation(text: "Lin Zhiyuan is at Silver Rose Manor.", path: .placeholders, missingTerms: []))
        let prompts = await model.prompts
        XCTAssertEqual(prompts.count, 1)
        XCTAssertFalse(prompts[0].user.contains("老林"))
    }

    func testLostPlaceholderFallsBackToGuidedTranslation() async throws {
        let model = Model(["He is there.", "Lin Zhiyuan is at 庄园."])
        let result = try await translate("老林在庄园。", model)
        XCTAssertEqual(result.path, .guided)
        XCTAssertEqual(result.text, "Lin Zhiyuan is at Silver Rose Manor.")
        XCTAssertEqual(result.missingTerms, [])
        let prompts = await model.prompts
        XCTAssertEqual(prompts.count, 2)
        XCTAssertTrue(prompts[1].user.contains("老林在庄园。"))
    }

    func testNeverMoreThanTwoCallsAndReportsWhatIsMissing() async throws {
        let model = Model(["He left.", "He left."])
        let result = try await translate("老林走了。", model)
        XCTAssertEqual(result.text, "He left.")
        XCTAssertEqual(result.missingTerms, ["Lin Zhiyuan"])
    }

    func testOnlyMatchingEntriesAreSent() async throws {
        let model = Model(["⟦T1⟧ left."])
        _ = try await translate("老林走了。", model, context: [ContextTurn(speakerTag: "S2", source: "他呢？", translation: "And him?")], tag: "S1")
        let sent = await model.prompts[0]
        XCTAssertTrue(sent.user.contains("Lin Zhiyuan"))
        XCTAssertTrue(sent.user.contains("S2: 他呢？ => And him?"))
        XCTAssertTrue(sent.user.contains("(speaker S1)"))
        for other in ["Silver Rose", "douse"] { XCTAssertFalse((sent.system + sent.user).contains(other)) }
    }

    func testEchoedSpeakerLabelIsRemoved() async throws {
        let model = Model(["S1: Good evening."])
        let result = try await translate("晚上好。", model, tag: "S1")
        XCTAssertEqual(result, ConstrainedTranslation(text: "Good evening.", path: .plain, missingTerms: []))
    }

    func testContextWindowIsBounded() {
        var window = ContextWindow()
        for i in 0..<10 { window.append(ContextTurn(speakerTag: nil, source: "\(i)", translation: "x"), limit: 4) }
        XCTAssertEqual(window.turns.map(\.source), ["6", "7", "8", "9"])
        window.append(ContextTurn(speakerTag: nil, source: String(repeating: "长", count: 599), translation: "x"), limit: 4)
        XCTAssertEqual(window.turns.count, 1)
        window.trim(to: 0)
        XCTAssertTrue(window.turns.isEmpty)
    }

    func testGlossaryAppliesOnlyToEnglish() async {
        let translator = SegmentTranslator()
        await translator.setGlossary(all)
        let english = await translator.activeMatcher(target: "en-GB")
        let french = await translator.activeMatcher(target: "fr")
        XCTAssertNotNil(english)
        XCTAssertNil(french)
    }

    func testReasoningIsOffForDeepSeekOnly() {
        XCTAssertEqual((LLMClient.reasoningOffFields(provider: .deepseek)?["thinking"] as? [String: String]), ["type": "disabled"])
        for provider in LLMProvider.allCases where provider != .deepseek { XCTAssertNil(LLMClient.reasoningOffFields(provider: provider)) }
    }
}

@MainActor
final class GlossaryPresetTests: XCTestCase {
    func testPresetSetsUpOnceAndLaterOnlyUpdatesTheGlossary() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("Preset")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "preset-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let session = TranslateSession(store: TranslateStore(rootURL: root.appendingPathComponent("Store")))
        let before = session.settings
        XCTAssertFalse(session.installPreset(from: nil, defaults: defaults))
        XCTAssertFalse(session.installPreset(from: folder, defaults: defaults), "an empty folder changes nothing")
        XCTAssertEqual(session.settings, before)

        let file = folder.appendingPathComponent("Fogmere.json")
        try Data(#"[{"zh":"雾灯镇","en":"Fogmere"}]"#.utf8).write(to: file)
        XCTAssertTrue(session.installPreset(from: folder, defaults: defaults))
        let id = try XCTUnwrap(session.settings.activeGlossaryID)
        XCTAssertEqual(session.glossaries.profile(id)?.name, "Fogmere")
        XCTAssertTrue(session.settings.usesSegmentTranslator)
        XCTAssertEqual(session.settings.speechLocale, "zh-CN")
        XCTAssertEqual(session.settings.targetLanguage, "en")
        XCTAssertEqual(session.settings.onlineTranslator.provider, .deepseek)

        session.settings.targetLanguage = "fr"
        XCTAssertFalse(session.installPreset(from: folder, defaults: defaults))
        try Data(#"[{"zh":"雾灯镇","en":"Mistlight"}]"#.utf8).write(to: file)
        XCTAssertFalse(session.installPreset(from: folder, defaults: defaults))
        XCTAssertEqual(session.glossaries.profiles.map { $0.entries.map(\.en) }, [["Mistlight"]])
        XCTAssertEqual(session.settings.targetLanguage, "fr")
        XCTAssertEqual(session.settings.activeGlossaryID, id)
    }
}

final class GlossaryPromptTests: XCTestCase {
    func testOnlyTheSpellingInTheSentenceIsSent() {
        let entry = GlossaryEntry(zh: "雾灯镇", en: "Fogmere", aliases: ["误灯镇", "雾登镇"], type: "place")
        let prompt = ConstrainedTranslator.userPrompt(text: "我在误灯镇", slots: [], guided: [entry], context: [], speakerTag: nil)
        XCTAssertTrue(prompt.contains("误灯镇 = Fogmere (place)"))
        XCTAssertFalse(prompt.contains("雾登镇"))
    }
}
