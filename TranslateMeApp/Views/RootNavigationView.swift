import SwiftUI
import TranslateCore
import UIKit

struct RootNavigationView: View {
    @ObservedObject var session: TranslateSession
    @Binding var selectedTab: AppTab
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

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
                AssistantStageView(session: session)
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
            List(selection: Binding<AppTab?>(
                get: { selectedTab },
                set: { if let next = $0 { selectedTab = next } }
            )) {
                Section {
                    ForEach(AppTab.allCases) { tab in
                        HStack(spacing: 10) {
                            Label(tab.title(in: l), systemImage: tab.icon)
                            Spacer()
                            if tab == .live && session.isRecording {
                                Circle()
                                    .fill(.red)
                                    .frame(width: 8, height: 8)
                            }
                        }
                        .tag(tab)
                    }
                }
            }
            .navigationTitle("Glose")
            .navigationBarTitleDisplayMode(.inline)
            .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 280)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    HStack {
                        CompactMemoryTag(snapshot: session.memory, hyMTLoaded: session.hyMTLoaded)
                        Spacer()
                        if session.isRecording {
                            SidebarLiveClockBadge(meter: session.meter)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
                }
                .background(.bar)
            }
        } detail: {
            NavigationStack {
                switch selectedTab {
                case .live:
                    LiveWorkspaceView(session: session, windowSize: windowSize)
                case .assistant:
                    AssistantStageView(session: session)
                case .history:
                    HistoryListView(session: session)
                case .settings:
                    SettingsView(session: session)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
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
