import SwiftUI
import TranslateCore
import UIKit

struct RootNavigationView: View {
    @ObservedObject var session: TranslateSession
    @Binding var selectedTab: AppTab
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// iPad detail navigation path, owned alongside `selectedTab` so both live on one logic layer:
    /// picking a sidebar tab clears pushed pages (e.g. a Library record) before switching screens.
    @State private var iPadDetailPath = NavigationPath()

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var importSheetBinding: Binding<Bool> {
        Binding(
            get: { session.pendingExternalImportURL != nil },
            set: { if !$0 { session.pendingExternalImportURL = nil } }
        )
    }

    var body: some View {
        let l = session.lang
        ZStack(alignment: .top) {
            Group {
                if isPad {
                    GeometryReader { geo in
                        let useSidebar = horizontalSizeClass == .regular && geo.size.width >= 760 && geo.size.height > 400
                        let isMiniCaptionsStrip = geo.size.height <= 380
                            && selectedTab == .live
                            && session.settings.liveViewMode == .captions

                        if isMiniCaptionsStrip {
                            LiveWorkspaceView(session: session, windowSize: geo.size)
                                .safeAreaPadding(.top, 4)
                        } else if useSidebar {
                            iPadSplitLayout(lang: l, windowSize: geo.size)
                        } else {
                            iPhoneTabLayout(lang: l, windowSize: geo.size)
                        }
                    }
                } else {
                    // On iPhone: NEVER wrap TabView in GeometryReader and NEVER switch to iPadSplitLayout!
                    // Preserves native keyboard avoidance and prevents iPhone Pro Max landscape from tearing down Cinema Mode!
                    iPhoneTabLayout(lang: l, windowSize: CGSize(width: 400, height: 800))
                }
            }

            if let message = session.noticeMessage {
                NoticeBannerView(message: message) {
                    withAnimation(.snappy(duration: 0.2)) {
                        session.noticeMessage = nil
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(100)
            }
        }
        .animation(.snappy(duration: 0.22), value: session.noticeMessage)
        .sheet(isPresented: importSheetBinding) {
            if let url = session.pendingExternalImportURL {
                ImportTranscribeSheet(session: session, fileURL: url) {
                    selectedTab = .history
                }
            }
        }
        // Host Cinema Subtitle Mode at root so orientation / iPad Stage Manager changes NEVER dismiss it!
        .fullScreenCover(isPresented: $session.isCinemaModePresented) {
            CinemaSubtitleView(session: session, onStartRequested: {
                session.toggleRecording()
            })
        }
    }

    private func iPhoneTabLayout(lang l: AppLanguage, windowSize: CGSize) -> some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                LiveWorkspaceView(session: session, windowSize: windowSize)
            }
            .tabItem {
                Label(AppTab.live.title(in: l), systemImage: AppTab.live.icon)
            }
            .tag(AppTab.live)

            NavigationStack {
                AssistantStageView(session: session, onOpenSettings: { selectedTab = .settings })
            }
            .tabItem {
                Label(AppTab.assistant.title(in: l), systemImage: AppTab.assistant.icon)
            }
            .tag(AppTab.assistant)

            NavigationStack {
                HistoryListView(session: session)
            }
            .tabItem {
                Label(AppTab.history.title(in: l), systemImage: AppTab.history.icon)
            }
            .tag(AppTab.history)

            NavigationStack {
                SettingsView(session: session)
            }
            .tabItem {
                Label(AppTab.settings.title(in: l), systemImage: AppTab.settings.icon)
            }
            .tag(AppTab.settings)
        }
    }

    private func iPadSplitLayout(lang l: AppLanguage, windowSize: CGSize) -> some View {
        NavigationSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    GloseWordmark(size: 20)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 14)
                    ForEach(AppTab.allCases) { tab in
                        SidebarTabRow(
                            title: tab.title(in: l),
                            icon: tab.icon,
                            isSelected: selectedTab == tab,
                            showsLiveDot: tab == .live && session.isRecording
                        ) {
                            iPadDetailPath = NavigationPath()
                            withAnimation(.snappy(duration: 0.2)) { selectedTab = tab }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
            }
            .background(AuroraBackdrop(intensity: 0.55))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .navigationSplitViewColumnWidth(min: 220, ideal: 252, max: 290)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .font(.caption.weight(.semibold))
                        .auroraForeground()
                    ThermalStatusIcon(session: session)
                    CompactMemoryTag(snapshot: session.memory, hyMTLoaded: session.hyMTLoaded)
                    Spacer()
                    if session.isRecording {
                        SidebarLiveClockBadge(meter: session.meter)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassCard(cornerRadius: 16)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        } detail: {
            NavigationStack(path: $iPadDetailPath) {
                switch selectedTab {
                case .live:
                    LiveWorkspaceView(session: session, windowSize: windowSize)
                case .assistant:
                    AssistantStageView(session: session, onOpenSettings: { selectedTab = .settings })
                case .history:
                    HistoryListView(session: session)
                case .settings:
                    SettingsView(session: session)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: selectedTab) { _, _ in
            if !iPadDetailPath.isEmpty { iPadDetailPath = NavigationPath() }
        }
        #if DEBUG
        .onReceive(ScreenshotCaptureDriver.shared.$padPushRecord) { record in
            if let record { iPadDetailPath.append(record) }
        }
        #endif
    }
}

/// Branded sidebar row: gradient icon tile + label; selection is a frosted card with an aurora hairline.
private struct SidebarTabRow: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let showsLiveDot: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                    .frame(width: 32, height: 32)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(Aurora.diagonal) : AnyShapeStyle(Color.primary.opacity(0.06)))
                    }
                Text(title)
                    .font(.body.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if showsLiveDot {
                    Circle()
                        .fill(.red)
                        .frame(width: 8, height: 8)
                        .shadow(color: .red.opacity(0.6), radius: 4)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.auroraCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Aurora.hairline, lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarLiveClockBadge: View {
    @ObservedObject var meter: LiveMeterState

    var body: some View {
        Text(clockText(meter.elapsedSeconds))
            .font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(.red)
    }
}
