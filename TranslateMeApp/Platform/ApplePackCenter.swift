import SwiftUI
import TranslateCore
import UIKit

/// Tracks Apple on-device language packs (speech models and translation pairs): whether they are
/// on the phone, and downloads in progress. Shared so a download keeps its progress when the
/// settings sheet that started it is closed and reopened.
@MainActor
final class ApplePackCenter: ObservableObject {
    static let shared = ApplePackCenter()

    enum State: Equatable {
        case checking
        case installed
        case needsDownload
        /// 0…1, or nil when Apple doesn't report progress (translation packs).
        case downloading(Double?)
        case unsupported
        case failed
    }

    @Published private(set) var states: [String: State] = [:]

    static func speechKey(_ code: String) -> String { "speech:" + code }
    static func translationKey(_ source: String, _ target: String) -> String { "tr:\(source)>\(target)" }

    func state(_ key: String) -> State { states[key] ?? .checking }

    private func isDownloading(_ key: String) -> Bool {
        if case .downloading = states[key] { return true }
        return false
    }

    private static func map(_ s: AppleSpeechASR.PackState) -> State {
        switch s {
        case .installed: return .installed
        case .downloadable: return .needsDownload
        case .unsupported: return .unsupported
        }
    }

    func refreshSpeech(_ code: String) async {
        let key = Self.speechKey(code)
        guard !isDownloading(key) else { return }
        if states[key] == nil { states[key] = .checking }
        let result = await AppleSpeechASR.packState(for: code)
        if !isDownloading(key) { states[key] = Self.map(result) }
    }

    func downloadSpeech(_ code: String) {
        let key = Self.speechKey(code)
        guard !isDownloading(key) else { return }
        states[key] = .downloading(0)
        Task {
            do {
                try await AppleSpeechASR.downloadPack(code) { fraction in
                    Task { @MainActor in
                        if case .downloading = self.states[key] { self.states[key] = .downloading(fraction) }
                    }
                }
                states[key] = Self.map(await AppleSpeechASR.packState(for: code))
            } catch {
                states[key] = .failed
            }
        }
    }

    func refreshTranslation(_ source: String, _ target: String) async {
        let key = Self.translationKey(source, target)
        guard !isDownloading(key) else { return }
        if states[key] == nil { states[key] = .checking }
        let result = await AppleTranslationEngine.packState(source: source, target: target)
        if !isDownloading(key) { states[key] = Self.map(result) }
    }

    /// When each translation download started (for the "taking long? retry / cancel" escape hatch).
    @Published private(set) var downloadStartedAt: [String: Date] = [:]
    private var watchdogs: [String: Task<Void, Never>] = [:]

    /// Apple shows its own download sheet and reports no progress, so we:
    /// - poll the real pack status every 2 s and finish as soon as it's installed;
    /// - stop when Apple's callback arrives (success, failure or cancel);
    /// - never wait forever: the row offers Retry / Cancel after a while.
    func downloadTranslation(_ source: String, _ target: String, session: TranslateSession) {
        let key = Self.translationKey(source, target)
        if session.isDownloadingApplePack { session.cancelAppleTranslationPackDownload() }
        states[key] = .downloading(nil)
        downloadStartedAt[key] = Date()
        session.downloadAppleTranslationPack(source: source, target: target) { [weak self] _ in
            Task { await self?.finishTranslation(key, source, target) }
        }
        watchdogs[key]?.cancel()
        watchdogs[key] = Task { [weak self] in
            for _ in 0..<450 {   // up to 15 minutes
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled, case .downloading = self.states[key] else { return }
                if await AppleTranslationEngine.packState(source: source, target: target) == .installed {
                    await self.finishTranslation(key, source, target)
                    return
                }
            }
            await self?.finishTranslation(key, source, target)
        }
    }

    func cancelTranslationDownload(_ source: String, _ target: String, session: TranslateSession) {
        let key = Self.translationKey(source, target)
        session.cancelAppleTranslationPackDownload()
        Task { await finishTranslation(key, source, target) }
    }

    private func finishTranslation(_ key: String, _ source: String, _ target: String) async {
        watchdogs[key]?.cancel()
        watchdogs[key] = nil
        downloadStartedAt[key] = nil
        states[key] = Self.map(await AppleTranslationEngine.packState(source: source, target: target))
    }

    /// Re-check everything we know about (e.g. after returning from iOS Settings).
    func refreshAll() async {
        for key in states.keys {
            if key.hasPrefix("speech:") {
                await refreshSpeech(String(key.dropFirst("speech:".count)))
            } else if key.hasPrefix("tr:") {
                let pair = key.dropFirst("tr:".count).split(separator: ">").map(String.init)
                guard pair.count == 2 else { continue }
                if case .downloading = states[key],
                   await AppleTranslationEngine.packState(source: pair[0], target: pair[1]) == .installed {
                    await finishTranslation(key, pair[0], pair[1])
                } else {
                    await refreshTranslation(pair[0], pair[1])
                }
            }
        }
    }
}

/// One row under a language picker: "pack downloaded" ✓, or "needs download" + Download button,
/// with live progress while downloading.
struct ApplePackStatusRow: View {
    enum Kind: Equatable {
        case speech(String)
        case translation(source: String, target: String)
    }

    let kind: Kind
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage
    @ObservedObject private var center = ApplePackCenter.shared

    private var key: String {
        switch kind {
        case .speech(let code): return ApplePackCenter.speechKey(code)
        case .translation(let s, let t): return ApplePackCenter.translationKey(s, t)
        }
    }

    private var isSpeech: Bool {
        if case .speech = kind { return true }
        return false
    }

    var body: some View {
        let l = lang
        let state = center.state(key)
        VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .center, spacing: 10) {
            switch state {
            case .checking:
                ProgressView().controlSize(.small)
                Text(tr("正在检查语言包…", en: "Checking language pack...", in: l))
                    .font(.footnote).foregroundStyle(.secondary)
            case .installed:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.jade)
                Text(isSpeech
                     ? tr("语音识别语言包已下载", en: "Speech language pack downloaded", in: l)
                     : tr("翻译语言包已下载", en: "Translation language pack downloaded", in: l))
                    .font(.footnote).foregroundStyle(.secondary)
            case .needsDownload, .failed:
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isSpeech
                         ? tr("需要下载语音识别语言包", en: "Speech language pack needs downloading", in: l)
                         : tr("需要下载翻译语言包", en: "Translation language pack needs downloading", in: l))
                        .font(.footnote.weight(.semibold))
                    if state == .failed {
                        Text(tr("下载失败，请检查网络后重试", en: "Download failed — check your connection and retry", in: l))
                            .font(.caption2).foregroundStyle(.red)
                    }
                }
                Spacer(minLength: 6)
                Button {
                    startDownload()
                } label: {
                    Text(state == .failed ? tr("重试", en: "Retry", in: l) : tr("下载", en: "Download", in: l))
                        .font(.caption.weight(.bold))
                }
                .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
            case .downloading(let fraction):
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(tr("正在下载语言包…", en: "Downloading language pack...", in: l))
                            .font(.footnote.weight(.semibold))
                        Spacer()
                        if let fraction {
                            Text("\(Int((fraction * 100).rounded()))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let fraction {
                        ProgressView(value: fraction).tint(.jade)
                    } else {
                        ProgressView().progressViewStyle(.linear).tint(.jade)
                        TimelineView(.periodic(from: .now, by: 5)) { context in
                            let started = center.downloadStartedAt[key] ?? context.date
                            if context.date.timeIntervalSince(started) > 15 {
                                HStack(spacing: 14) {
                                    Button(tr("重新下载", en: "Download Again", in: l)) { startDownload() }
                                    Button(tr("取消", en: "Cancel", in: l), role: .destructive) { cancelDownload() }
                                }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            case .unsupported:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(isSpeech
                     ? tr("Apple 不支持该语言的设备端识别，可改用 Nemotron", en: "Apple can't recognize this language on-device — try Nemotron", in: l)
                     : tr("Apple 翻译不支持这个语言组合，可改用 AI 翻译", en: "Apple Translate doesn't support this pair — try AI Translate", in: l))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if case .downloading = state {} else if state != .needsDownload && state != .failed { Spacer(minLength: 0) }
        }
        if !isSpeech, state != .installed, state != .checking {
            AITranslateAlternative(session: session, lang: l)
            IOSTranslateSettingsLink(lang: l)
        }
        }
        .padding(.vertical, 2)
        .task(id: key) { await refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await center.refreshAll() }
        }
    }

    private func cancelDownload() {
        if case .translation(let s, let t) = kind { center.cancelTranslationDownload(s, t, session: session) }
    }

    private func refresh() async {
        switch kind {
        case .speech(let code): await center.refreshSpeech(code)
        case .translation(let s, let t):
            await center.refreshTranslation(s, t)   // first check for this pair
            await center.refreshAll()               // also finishes a download left in progress
        }
    }

    private func startDownload() {
        switch kind {
        case .speech(let code): center.downloadSpeech(code)
        case .translation(let s, let t): center.downloadTranslation(s, t, session: session)
        }
    }
}


/// Shortcut for managing Apple's translation packs in iOS. Apple offers no public link straight to
/// Settings → Apps → Translate, so this opens Settings and shows the path.
struct IOSTranslateSettingsLink: View {
    let lang: AppLanguage

    var body: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "gear")
                Text(tr("在 iOS 设置中管理翻译语言包（App → 翻译 → 已下载的语言）",
                        en: "Manage translation packs in iOS Settings (Apps → Translate → Downloaded Languages)",
                        in: lang))
                    .multilineTextAlignment(.leading)
            }
            .font(.caption2)
            .foregroundStyle(Color.jade)
        }
        .buttonStyle(.borderless)
    }
}


/// Shown when Apple's translation pack is missing: AI translation covers every language with one
/// download. Already have a local model → switch in one tap; otherwise download Hy-MT3 here.
struct AITranslateAlternative: View {
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage

    var body: some View {
        let l = lang
        let model = LocalAIModelID.hyMT3
        let downloading = session.downloadingLocalModel != nil
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "sparkles")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.jade)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.hyMTInstalled
                     ? tr("或改用 AI 翻译，无需语言包", en: "Or use AI translation — no language pack needed", in: l)
                     : tr("或改用 AI 翻译：下载一次，即可翻译所有语言", en: "Or use AI translation: one download translates every language", in: l))
                    .font(.footnote.weight(.semibold))
                if downloading {
                    ProgressView(value: session.hyMTProgress).tint(.jade)
                } else if !session.hyMTInstalled {
                    Text(trf("Hy-MT3 · {0}", en: "Hy-MT3 · {0}", model.approxSizeLabel, in: l))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 6)
            if session.hyMTInstalled {
                Button {
                    session.settings.translatorCategory = .ai
                    session.settings.effectiveAIBackend = .localHyMT
                } label: {
                    Text(tr("改用 AI 翻译", en: "Use AI", in: l)).font(.caption.weight(.bold))
                }
                .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
            } else if !downloading {
                Button {
                    DownloadGate.shared.confirm(sizeLabel: model.approxSizeLabel) { session.downloadLocalModel(model) }
                } label: {
                    Text(tr("下载", en: "Download", in: l)).font(.caption.weight(.bold))
                }
                .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
            }
        }
        .padding(10)
        .background(Color.jade.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
