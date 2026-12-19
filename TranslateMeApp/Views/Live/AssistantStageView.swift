import PhotosUI
import SwiftUI
import TranslateCore
import UIKit

/// Live + AI Assistant workspace:
/// - No GeometryReader wrapper interfering with iOS keyboard safe area!
/// - Composer + Quick Prompts live in `.safeAreaInset(edge: .bottom)` so the input bar ALWAYS
///   rides cleanly right above the keyboard on the 1st, 2nd, and every subsequent tap!
/// - Tapping outside or sending a question automatically dismisses the keyboard (zero fake keyboard bar buttons).
struct AssistantStageView: View {
    @ObservedObject var session: TranslateSession
    var onStartRequested: (() -> Void)? = nil
    /// Opens the Settings tab (from the "No AI model" banner).
    var onOpenSettings: (() -> Void)? = nil
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("assistantVerticalSplitHeight") private var verticalTranscriptHeight: Double = 180
    @AppStorage("assistantHorizontalSplitRatio") private var horizontalSplitRatio: Double = 0.46
    @State private var dragStartHeight: Double?
    @State private var dragStartRatio: Double?
    @State private var showPhotoLibrary = false
    @State private var showCameraSheet = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @FocusState private var composerFocused: Bool

    private var isSideBySide: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }

    private var sessionTotalTokens: Int {
        session.replies.compactMap(\.usage?.totalTokens).reduce(0, +)
    }

    var body: some View {
        let l = session.lang
        Group {
            if !session.isRecording {
                // Idle / no live transcription: pure full-screen AI LLM chat box (no transcript split, no quick preset prompts!)
                assistantChatPanel(includeQuickPrompts: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isSideBySide {
                GeometryReader { geo in
                    if geo.size.width < 680 {
                        verticalSplitLayout
                    } else {
                        let handleW: CGFloat = 14
                        let usableW = max(1, geo.size.width - handleW)
                        let minLeftW: CGFloat = 300
                        let minRightW: CGFloat = 360
                        let minRatio = max(0.36, Double(minLeftW / usableW))
                        let maxRatio = min(0.58, Double(1.0 - minRightW / usableW))
                        let safeMaxRatio = max(minRatio, maxRatio)
                        let clampedRatio = min(max(horizontalSplitRatio, minRatio), safeMaxRatio)
                        let leftW = usableW * clampedRatio
                        HStack(spacing: 0) {
                            liveStreamPanel(isSplit: true)
                                .glassCard(cornerRadius: 22)
                                .padding(.leading, 16)
                                .padding(.vertical, 12)
                                .frame(width: leftW)
                                .frame(maxHeight: .infinity)
                                .clipped()

                            // Interactive horizontal drag handle for iPad side-by-side layout
                            ZStack {
                                Color.clear
                                Divider()
                                Capsule()
                                    .fill(Color.secondary.opacity(0.35))
                                    .frame(width: 4, height: 36)
                            }
                            .frame(width: handleW)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(coordinateSpace: .global)
                                    .onChanged { value in
                                        let base = dragStartRatio ?? clampedRatio
                                        if dragStartRatio == nil { dragStartRatio = base }
                                        let delta = Double(value.translation.width) / Double(usableW)
                                        horizontalSplitRatio = min(max(base + delta, minRatio), safeMaxRatio)
                                    }
                                    .onEnded { _ in
                                        dragStartRatio = nil
                                    }
                            )

                            assistantChatPanel(includeQuickPrompts: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        }
                    }
                }
            } else {
                verticalSplitLayout
            }
        }
        .background(AuroraBackdrop())
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle(tr("AI 助手", en: "AI Assistant", in: l))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) {
                    ASRModelStatusPill(session: session)
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    ASRModelStatusPill(session: session)
                }
            }
        }
        .animation(.snappy(duration: 0.22), value: session.isRecording)
        .photosPicker(isPresented: $showPhotoLibrary, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { _, item in
            guard let item else { return }
            Task {
                if let rawData = try? await item.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: rawData),
                   let compressed = Self.prepareVisionJPEG(uiImage) {
                    session.pendingImageData = compressed
                }
                selectedPhotoItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCameraSheet) {
            AssistantCameraPicker { image in
                if let compressed = Self.prepareVisionJPEG(image) {
                    session.pendingImageData = compressed
                }
            }
            .ignoresSafeArea()
        }
        .onDisappear {
            if session.isAssistantVoiceRecording {
                Task { await session.stopAssistantVoiceInput() }
            }
        }
    }

    private static func prepareVisionJPEG(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 768
        let size = image.size
        let longest = max(size.width, size.height)
        let targetImage: UIImage
        if longest > maxSide, longest > 0 {
            let scale = maxSide / longest
            let newSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
            let renderer = UIGraphicsImageRenderer(size: newSize)
            targetImage = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }
        } else {
            targetImage = image
        }
        return targetImage.jpegData(compressionQuality: 0.78)
    }

    private func dismissKeyboard() {
        composerFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var verticalSplitLayout: some View {
        VStack(spacing: 0) {
            let clampedH = min(max(verticalTranscriptHeight, 90), 420)
            liveStreamPanel(isSplit: false)
                .frame(height: composerFocused ? 86 : clampedH)
                .animation(.snappy(duration: 0.18), value: composerFocused)
                .clipped()

            // Interactive vertical drag handle to resize Transcript/Translation vs AI Q&A
            ZStack {
                Color.clear
                Capsule()
                    .fill(Color.secondary.opacity(0.38))
                    .frame(width: 40, height: 4)
            }
            .frame(height: 18)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { value in
                        guard !composerFocused else { return }
                        let base = dragStartHeight ?? verticalTranscriptHeight
                        if dragStartHeight == nil { dragStartHeight = base }
                        verticalTranscriptHeight = min(max(base + Double(value.translation.height), 90), 420)
                    }
                    .onEnded { _ in
                        dragStartHeight = nil
                    }
            )

            assistantChatPanel(includeQuickPrompts: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
    }

    private func liveStreamPanel(isSplit: Bool) -> some View {
        let l = session.lang
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                AssistantStartPillButton(
                    session: session,
                    meter: session.meter,
                    lang: l,
                    onTap: {
                        dismissKeyboard()
                        if let onStartRequested {
                            onStartRequested()
                        } else {
                            session.toggleRecording()
                        }
                    }
                )

                if let lastDate = session.livePartialLine?.createdAt ?? session.lines.last?.createdAt {
                    Text(wallClockText(lastDate))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                QuickTranslateIconToggle(isOn: session.settings.translatorEngine != .off) {
                    withAnimation(.snappy(duration: 0.18)) {
                        session.toggleTranslationEnabled()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if session.lines.isEmpty && session.livePartialLine == nil {
                            Text(tr("点击「开始收音」持续转录，随时在下方使用 AI 提问。", en: "Tap Start for continuous transcription and ask AI anytime.", in: l))
                                .font(.footnote)
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 10)
                        } else {
                            let joinedLines = session.lines.map(\.text).joined(separator: "\n")
                            if !joinedLines.isEmpty {
                                Text(joinedLines)
                                    .font(.system(size: session.settings.assistantFontSize))
                                    .foregroundStyle(.primary)
                                    .lineSpacing(4)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if let partial = session.livePartialLine {
                                Text(partial.text)
                                    .font(.system(size: session.settings.assistantFontSize))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if session.settings.translatorEngine != .off {
                                let transLines = session.translations
                                if !transLines.isEmpty || session.livePartialTranslation != nil {
                                    Divider().padding(.vertical, 4)
                                    if !transLines.isEmpty {
                                        Text(transLines.suffix(isSplit ? 30 : 8).map(\.text).joined(separator: "\n"))
                                            .font(.system(size: session.settings.assistantFontSize, weight: .medium))
                                            .foregroundStyle(Color.jade)
                                            .lineSpacing(4)
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    if let p = session.livePartialTranslation {
                                        Text(p.text)
                                            .font(.system(size: session.settings.assistantFontSize, weight: .medium))
                                            .foregroundStyle(Color.jade.opacity(0.75))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                        }
                        Color.clear.frame(height: 6).id("assistant-live-bottom")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: session.lines.count) { _, _ in
                    proxy.scrollTo("assistant-live-bottom", anchor: .bottom)
                }
                .onChange(of: session.translations.count) { _, _ in
                    proxy.scrollTo("assistant-live-bottom", anchor: .bottom)
                }
                // Content can change without the count changing (e.g. a different session or language).
                .onChange(of: session.translations.last?.text) { _, _ in
                    proxy.scrollTo("assistant-live-bottom", anchor: .bottom)
                }
                .onAppear { proxy.scrollTo("assistant-live-bottom", anchor: .bottom) }
            }
        }
    }

    private func assistantChatPanel(includeQuickPrompts: Bool) -> some View {
        let l = session.lang
        let activeProfile = session.settings.activeLLMProfile
        let hasModel = session.hasActiveQAModel

        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if !hasModel {
                        Button {
                            dismissKeyboard()
                            onOpenSettings?()
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundStyle(.orange)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(tr("尚未添加 AI 回答模型", en: "No Verified AI Model Configured", in: l))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(tr("请前往「设置 → AI 回答模型」启用本地 AI 或添加在线模型。", en: "Enable Local AI or add a verified model in Settings → AI Q&A Model.", in: l))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .flipsForRightToLeftLayoutDirection(true)
                                    .padding(.top, 4)
                            }
                            .padding(12)
                            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        AssistantModelSetupCard(session: session, lang: l)
                    } else if session.replies.isEmpty && !session.isAskingLLM {
                        VStack(spacing: 12) {
                            AuroraOrb(symbol: "sparkles", size: includeQuickPrompts ? 84 : 120)
                            Text(includeQuickPrompts
                                 ? tr("结合实时转录随时向 AI 提问", en: "Ask AI using live transcript context", in: l)
                                 : tr("向 AI 提问", en: "Ask AI anything", in: l))
                                .font(includeQuickPrompts ? .headline : .title2.weight(.bold))
                            if let summary = session.activeQAModelSummary {
                                HStack(spacing: 4) {
                                    if session.isUsingLocalAIForQA && session.isLiveLocalTranslationLockActive {
                                        Image(systemName: "lock.fill")
                                            .font(.caption2)
                                    }
                                    Text(summary)
                                        .font(.caption)
                                }
                                .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, includeQuickPrompts ? 20 : 90)
                        .padding(.horizontal, 20)
                    }

                    ForEach(session.replies) { reply in
                        ReplyBubbleCard(reply: reply, showTokenUsage: !session.isUsingLocalAIForQA && (activeProfile?.showTokenUsage ?? true))
                    }

                    if session.isAskingLLM {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                AISparkleBadge(size: 20)
                                Text(session.streamingQuestion)
                                    .font(.caption.weight(.semibold))
                                    .auroraForeground()
                                Spacer()
                                ProgressView().controlSize(.mini)
                            }
                            Text(session.streamingAnswer.isEmpty ? tr("思考中…", en: "Thinking...", in: l) : session.streamingAnswer)
                                .font(.callout)
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 20, highlighted: true)
                    }

                    Color.clear.frame(height: 8).id("assistant-chat-bottom")
                }
                .padding(14)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                composerDock(activeProfile: activeProfile, hasModel: hasModel, includeQuickPrompts: includeQuickPrompts, lang: l)
            }
            .onChange(of: session.replies.count) { _, _ in
                withAnimation { proxy.scrollTo("assistant-chat-bottom", anchor: .bottom) }
            }
            .onChange(of: session.streamingAnswer.count) { _, _ in
                proxy.scrollTo("assistant-chat-bottom", anchor: .bottom)
            }
            .onChange(of: composerFocused) { _, focused in
                if focused {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("assistant-chat-bottom", anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    private func composerDock(activeProfile: LLMProfile?, hasModel: Bool, includeQuickPrompts: Bool, lang l: AppLanguage) -> some View {
        VStack(spacing: 0) {
            if let nemoState = session.speechLoadingCardState, !session.isRecording {
                NemotronLoadingCard(state: nemoState, lang: l) {
                    session.switchToAppleSpeechImmediately()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }

            Divider()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let chipLabel = session.qaChipLabel {
                        Menu {
                            if AppleIntelligenceEngine.isAvailable {
                                Section("Apple") {
                                    Button {
                                        session.selectAppleIntelligenceForQA()
                                    } label: {
                                        HStack {
                                            Text(AppleIntelligenceEngine.name(in: l))
                                            if session.isUsingAppleIntelligenceForQA {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                    .disabled(session.gpuSpeechBlocksOnDeviceAI)
                                }
                            }
                            if !session.orderedInstalledLocalModels.isEmpty {
                                Section(
                                    session.isLiveLocalTranslationLockActive
                                        ? tr("本地 AI（实时翻译已锁定）", en: "Local AI (Locked to Live Translation)", in: l)
                                        : tr("本地 AI", en: "Local AI", in: l)
                                ) {
                                    ForEach(session.orderedInstalledLocalModels) { localModel in
                                        let isLockedOther = session.isLiveLocalTranslationLockActive
                                            && localModel != session.resolvedLocalTranslationModel
                                        let isSelected = session.isUsingLocalAIForQA
                                            && session.effectiveLocalQAModel == localModel
                                        Button {
                                            session.selectLocalQAModel(localModel)
                                        } label: {
                                            HStack {
                                                Text(localModel.displayName)
                                                if isSelected {
                                                    Image(systemName: session.isLiveLocalTranslationLockActive ? "lock.fill" : "checkmark")
                                                } else if isLockedOther {
                                                    Image(systemName: "lock")
                                                }
                                            }
                                        }
                                        .disabled(isLockedOther || session.gpuSpeechBlocksOnDeviceAI)
                                    }
                                }
                            }

                            let verifiedProfiles = session.settings.llmProfiles.filter(\.isVerified)
                            if !verifiedProfiles.isEmpty {
                                Section(tr("在线 AI", en: "Online AI", in: l)) {
                                    ForEach(verifiedProfiles) { profile in
                                        Button {
                                            session.selectActiveLLMProfile(id: profile.id)
                                        } label: {
                                            HStack {
                                                Text(profile.displayLabel)
                                                if !session.isUsingLocalAIForQA && !session.isUsingAppleIntelligenceForQA && profile.id == activeProfile?.id {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: session.isUsingAppleIntelligenceForQA ? "apple.intelligence" : (session.isUsingLocalAIForQA ? "cpu" : "sparkles"))
                                    .font(.caption2)
                                Text(chipLabel)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                if session.isUsingLocalAIForQA && session.isLiveLocalTranslationLockActive {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9, weight: .semibold))
                                }
                            }
                            .foregroundStyle(Color.jade)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .chipSurface(active: true)
                        }

                        if !session.isUsingLocalAIForQA, !session.isUsingAppleIntelligenceForQA,
                           let active = activeProfile,
                           active.showTokenUsage,
                           sessionTotalTokens > 0 {
                            Text("\(sessionTotalTokens) tok")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .chipSurface()
                        }
                    }

                    if !session.replies.isEmpty || session.isAskingLLM {
                        Button {
                            dismissKeyboard()
                            session.clearReplies()
                        } label: {
                            Label(tr("清除对话", en: "Clear", in: l), systemImage: "trash")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .chipSurface()
                        }
                        .buttonStyle(.plain)
                    }

                    if includeQuickPrompts {
                        ForEach(session.settings.effectiveQuickPrompts) { prompt in
                            Button {
                                dismissKeyboard()
                                session.askLLM(promptItem: prompt)
                            } label: {
                                Label(prompt.title, systemImage: prompt.symbolName)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .chipSurface()
                            }
                            .buttonStyle(.plain)
                            .disabled(session.isAskingLLM || !hasModel)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }

            // Attached image thumbnail preview (only shown when a vision photo is queued)
            if session.activeQAModelSupportsVision,
               let imgData = session.pendingImageData,
               let uiImg = UIImage(data: imgData) {
                HStack(spacing: 10) {
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Button {
                            session.pendingImageData = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white, .black.opacity(0.7))
                        }
                        .offset(x: 5, y: -5)
                        .buttonStyle(.plain)
                    }
                    Text(tr("已添加图片，发送即可识别分析", en: "Image attached — tap Send to analyze", in: l))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
            }

            HStack(spacing: 8) {
                // Vision Camera / Photo Picker button: STRICTLY shown ONLY when active Q&A model supports vision!
                if session.activeQAModelSupportsVision {
                    Menu {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button {
                                dismissKeyboard()
                                showCameraSheet = true
                            } label: {
                                Label(tr("拍照", en: "Take Photo", in: l), systemImage: "camera")
                            }
                        }
                        Button {
                            dismissKeyboard()
                            showPhotoLibrary = true
                        } label: {
                            Label(tr("选择图片", en: "Choose Photo", in: l), systemImage: "photo.on.rectangle")
                        }
                    } label: {
                        Image(systemName: session.pendingImageData != nil ? "photo.fill" : "camera.viewfinder")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.jade)
                            .frame(width: 34, height: 34)
                            .background(Color.jade.opacity(0.12), in: Circle())
                    }
                    .disabled(session.isAskingLLM)
                }

                HStack(alignment: .bottom, spacing: 6) {
                    TextField(
                        includeQuickPrompts
                            ? tr("围绕当前内容向 AI 提问…", en: "Ask AI about the conversation...", in: l)
                            : tr("输入问题向 AI 提问…", en: "Message AI...", in: l),
                        text: $session.questionInput,
                        axis: .vertical
                    )
                    .lineLimit(1...4)
                    .focused($composerFocused)
                    .submitLabel(.send)
                    .onSubmit {
                        let canSubmit = !session.questionInput.clean.isEmpty || (session.activeQAModelSupportsVision && session.pendingImageData != nil)
                        guard canSubmit, hasModel, !session.isAskingLLM else {
                            dismissKeyboard()
                            return
                        }
                        dismissKeyboard()
                        session.askLLM(promptItem: nil)
                    }

                    // Toggle voice input inside composer bar (tap ON / tap OFF)
                    AssistantVoiceToggleButton(
                        isRecording: session.isAssistantVoiceRecording,
                        meter: session.meter,
                        disabled: session.isAskingLLM,
                        onToggle: {
                            dismissKeyboard()
                            session.toggleAssistantVoiceInput()
                        }
                    )
                }
                .padding(.leading, 14)
                .padding(.trailing, 8)
                .padding(.vertical, 7)
                .glassCard(cornerRadius: 22, highlighted: composerFocused)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(session.isAssistantVoiceRecording ? Color.red.opacity(0.5) : Color.clear, lineWidth: 1.2)
                )

                let canSend = (!session.questionInput.clean.isEmpty || (session.activeQAModelSupportsVision && session.pendingImageData != nil)) && hasModel
                if session.isAskingLLM {
                    Button {
                        dismissKeyboard()
                        session.cancelAskLLM()
                    } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        dismissKeyboard()
                        session.askLLM(promptItem: nil)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background {
                                Circle().fill(canSend ? AnyShapeStyle(Aurora.diagonal) : AnyShapeStyle(Color.secondary.opacity(0.3)))
                            }
                            .shadow(color: canSend ? Color.auroraJade.opacity(0.35) : .clear, radius: 8, y: 3)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .background(.ultraThinMaterial)
    }
}

/// Isolated observer for high-frequency waveform & elapsed clock ticks inside Assistant mode.
private struct AssistantStartPillButton: View {
    @ObservedObject var session: TranslateSession
    @ObservedObject var meter: LiveMeterState
    let lang: AppLanguage
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                if session.isStartingOrStopping {
                    ProgressView().tint(.white).controlSize(.mini)
                } else {
                    Image(systemName: session.isRecording ? "stop.fill" : session.settings.audioSource.symbolName)
                        .font(.caption.weight(.bold))
                }
                Text(session.isRecording
                     ? clockText(meter.elapsedSeconds)
                     : tr("开始收音", en: "Start", in: lang))
                    .font(.caption.weight(.semibold).monospacedDigit())
                if session.isRecording {
                    LiveWaveformBars(level: meter.micLevel, isActive: true, tint: .white)
                        .scaleEffect(0.75)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(session.isRecording ? AnyShapeStyle(Aurora.recording) : AnyShapeStyle(Aurora.linear), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(session.isStartingOrStopping)
    }
}

/// Toggle voice dictation button inside the AI Assistant composer bar (tap once to start, tap again to stop).
private struct AssistantVoiceToggleButton: View {
    let isRecording: Bool
    @ObservedObject var meter: LiveMeterState
    let disabled: Bool
    let onToggle: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onToggle()
        } label: {
            HStack(spacing: 4) {
                if isRecording {
                    LiveWaveformBars(level: meter.micLevel, isActive: true, tint: .white)
                        .scaleEffect(0.65)
                    Image(systemName: "stop.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.jade)
                }
            }
            .padding(.horizontal, isRecording ? 8 : 0)
            .frame(minWidth: 28, minHeight: 28)
            .background(
                isRecording ? Color.red : Color.jade.opacity(0.12),
                in: Capsule()
            )
            .animation(.snappy(duration: 0.18), value: isRecording)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// Native iOS camera capture sheet for vision-capable AI Assistant models.
private struct AssistantCameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPicked: (UIImage) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: AssistantCameraPicker
        init(parent: AssistantCameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onPicked(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

struct ReplyBubbleCard: View {
    let reply: Reply
    var showTokenUsage: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                AISparkleBadge(size: 20)
                Text(reply.question)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.jade)
                    .lineLimit(2)
                Spacer()
                Text(reply.model)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Text(LocalizedStringKey(reply.answer))
                .font(.callout)
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .textSelection(.enabled)

            if showTokenUsage, let usage = reply.usage {
                HStack {
                    Spacer()
                    Text(usage.compactLabel)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 20)
    }
}


/// Shown in the AI Assistant when no local model and no online API is set up: pick a local LLM and
/// download it right here, with progress, resume for interrupted downloads, and delete.
struct AssistantModelSetupCard: View {
    @ObservedObject var session: TranslateSession
    let lang: AppLanguage

    /// Hy-MT3 first: one download covers both AI Q&A and translation.
    private let models: [LocalAIModelID] = [.hyMT3, .qwen35_2b, .qwen35_08b]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                AISparkleBadge(size: 22)
                Text(tr("下载本地 AI 模型", en: "Download a Local AI Model", in: lang))
                    .font(.headline)
            }
            Text(tr("下载后即可离线提问、总结会议、识别图片，数据不离开设备。", en: "Ask questions, summarize meetings and read photos offline — nothing leaves your device.", in: lang))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 6)

            ForEach(Array(models.enumerated()), id: \.element) { idx, model in
                if idx > 0 { Divider() }
                row(model, recommended: idx == 0)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20, highlighted: true)
    }

    @ViewBuilder
    private func row(_ model: LocalAIModelID, recommended: Bool) -> some View {
        let downloading = session.downloadingLocalModel == model
        let partial = session.incompleteLocalModels[model]
        let otherBusy = session.downloadingLocalModel != nil && !downloading
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(model.displayName).font(.subheadline.weight(.semibold))
                        if recommended {
                            Text(tr("推荐", en: "Recommended", in: lang))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Aurora.linear, in: Capsule())
                        }
                    }
                    Text(model.subtitle(in: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model == .hyMT3 {
                        Text(tr("一个模型同时支持 AI 问答与翻译", en: "One model for both AI Q&A and translation", in: lang))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.jade)
                    }
                    if model.recommends8GBRAM && MemoryGuard.isBelow8GBPhysicalRAM {
                        Text(tr("本机内存低于 8 GB，建议选择更轻量的模型。", en: "This device has under 8 GB RAM — the lighter model is recommended.", in: lang))
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 6)
                if session.installedLocalModels.contains(model) {
                    Label(tr("已安装", en: "Installed", in: lang), systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.jade)
                } else if downloading {
                    Button(tr("暂停", en: "Pause", in: lang)) { session.cancelLocalModelDownload() }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else if partial != nil {
                    VStack(alignment: .trailing, spacing: 6) {
                        Button {
                            DownloadGate.shared.confirm(sizeLabel: model.approxSizeLabel) { session.downloadLocalModel(model) }
                        } label: {
                            Text(tr("继续下载", en: "Resume", in: lang)).font(.caption.weight(.bold))
                        }
                        .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
                        .disabled(otherBusy)
                        Button(tr("删除", en: "Delete", in: lang), role: .destructive) {
                            session.deleteLocalModel(model)
                        }
                        .font(.caption.weight(.semibold))
                    }
                } else {
                    Button {
                        DownloadGate.shared.confirm(sizeLabel: model.approxSizeLabel) { session.downloadLocalModel(model) }
                    } label: {
                        Text(tr("下载", en: "Download", in: lang)).font(.caption.weight(.bold))
                    }
                    .buttonStyle(AuroraPrimaryButtonStyle(compact: true))
                    .opacity(otherBusy ? 0.45 : 1)
                    .disabled(otherBusy)
                }
            }
            if downloading {
                ProgressView(value: session.hyMTProgress).tint(.jade)
                Text(session.hyMTStage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if let partial {
                ProgressView(value: partial.fraction).tint(.jade.opacity(0.6))
                Text(trf("已下载 {0}%，可继续下载或删除", en: "{0}% downloaded — resume or delete", "\(Int(partial.fraction * 100))", in: lang))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
