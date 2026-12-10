#if DEBUG
import SwiftUI
import TranslateCore
import UIKit

/// Drives programmatic History detail navigation during `#if DEBUG` screenshot capture.
@MainActor
final class ScreenshotCaptureDriver: ObservableObject {
    static let shared = ScreenshotCaptureDriver()
    @Published var pushedRecord: Record?
}

/// Captures 100% real native SwiftUI + UIKit screenshots directly on connected iPhone / iPad
/// when launched with `--capture-screenshots`, saving exact `@3x`/`@2x` PNGs to `tmp/Screenshots/`.
@MainActor
enum ScreenshotCaptureRunner {
    private static var hasStarted = false

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--capture-screenshots")
    }

    static func runIfEnabled(session: TranslateSession, setTab: @escaping (AppTab) -> Void) {
        guard isEnabled, !hasStarted else { return }
        hasStarted = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            await captureAll(session: session, setTab: setTab)
        }
    }

    private struct ScenarioCopy {
        let speechLocale: String
        let targetLang: String
        let cinemaOrig1: String
        let cinemaOrig2: String
        let cinemaTrans1: String
        let cinemaTrans2: String
        let splitOrig1: String
        let splitOrig2: String
        let splitTrans1: String
        let splitTrans2: String
        let islandTrans: String
        let meetOrig1: String
        let meetOrig2: String
        let meetTrans1: String
        let meetQ: String
        let meetA: String
        let visionQ: String
        let visionA: String
        let recTitle1: String
        let recTitle2: String
        let recTitle3: String
        let recLine1: String
        let recLine2: String
        let recLine3: String
    }

    private static let scenarios: [String: ScenarioCopy] = [
        "en": ScenarioCopy(
            speechLocale: "fr-FR",
            targetLang: "en",
            cinemaOrig1: "Tu m'avais promis qu'on reviendrait voir cette côte avant la fin de l'automne.",
            cinemaOrig2: "Regarde l'horizon — j'ai tenu parole, n'est-ce pas ?",
            cinemaTrans1: "You promised we would come back to this coast before autumn ended.",
            cinemaTrans2: "Look at the horizon — I kept my word, didn't I?",
            splitOrig1: "Good architecture isn't about filling a room.",
            splitOrig2: "It's about how morning light moves quietly across the oak floor.",
            splitTrans1: "L'architecture ne consiste pas à remplir une pièce.",
            splitTrans2: "C'est la façon dont la lumière du matin glisse sur le chêne.",
            islandTrans: "Good architecture is how morning light moves across the oak floor.",
            meetOrig1: "Let's lock the European collection launch for November 18.",
            meetOrig2: "Paris pop-up fixtures arrive Tuesday, and Lucas will finalize packaging samples by Friday.",
            meetTrans1: "Fixons le lancement européen au 18 novembre. Les présentoirs arrivent mardi à Paris.",
            meetQ: "Summarize key decisions & next steps",
            meetA: "• **Launch Date:** European rollout confirmed for **Nov 18**\n• **Paris Pop-Up:** Display fixtures arrive **Tuesday**\n• **Action Item:** Lucas delivers packaging samples by **Friday**",
            visionQ: "Translate this French menu & total for Onion Soup + Tarte Tatin",
            visionA: "**Today's Menu (French → English)**\n• Onion Soup — **€9.00**\n• Butter Croissant — **€3.50**\n• Tarte Tatin — **€7.50**\n• Café Crème — **€4.50**\n\nOnion Soup + Tarte Tatin = **€16.50**",
            recTitle1: "European Launch Sync — Paris",
            recTitle2: "Tokyo Client Design Review",
            recTitle3: "Paris Fireside Talk",
            recLine1: "Let's lock the European collection launch for November 18 across Paris and Milan.",
            recLine2: "Display fixtures for the Marais pop-up arrive next Tuesday afternoon.",
            recLine3: "Lucas will share the final sustainable packaging samples with everyone by Friday."
        ),
        "zh-Hans": ScenarioCopy(
            speechLocale: "en-US",
            targetLang: "zh-Hans",
            cinemaOrig1: "You promised we'd come back to this coast before autumn ended.",
            cinemaOrig2: "Look at the horizon — I kept my word, didn't I?",
            cinemaTrans1: "你曾答应过我，要在秋天结束前一起回到这片海岸。",
            cinemaTrans2: "你看那片海平线——我终究还是信守了承诺，对吧？",
            splitOrig1: "Good architecture isn't about filling a room.",
            splitOrig2: "It's about how morning light moves quietly across the oak floor.",
            splitTrans1: "好的建筑从不在于塞满房间，而在于清晨的阳光如何轻轻掠过橡木地板。",
            splitTrans2: "当空间安静下来，人们才会真正开始倾听彼此。",
            islandTrans: "好的建筑，在于清晨的阳光如何轻轻掠过橡木地板。",
            meetOrig1: "Let's lock the European launch for November 18 in Paris.",
            meetOrig2: "Pop-up fixtures arrive Tuesday, and Lucas will finalize packaging samples by Friday.",
            meetTrans1: "我们将巴黎与欧洲新品发布定在 11 月 18 日，展陈道具周二运抵，包装定稿周五交付。",
            meetQ: "总结本次会议核心结论与后续待办",
            meetA: "• **发布时间**：欧洲区上线日定于 **11 月 18 日**\n• **巴黎快闪店**：定制展陈道具将于 **下周二** 到货\n• **后续待办**：Lucas 须于 **本周五前** 交付最终环保包装样品",
            visionQ: "翻译这份法语菜单，如果点洋葱汤和苹果塔一共多少钱？",
            visionA: "**今日菜单翻译**\n• 法式洋葱汤 — **9,00€**\n• 黄油可颂 — **3,50€**\n• 焦糖翻转苹果塔 — **7,50€**\n• 法式奶咖 — **4,50€**\n\n洋葱汤 + 苹果塔合计：**16,50€**",
            recTitle1: "欧洲新品发布同步会 · 巴黎",
            recTitle2: "东京客户设计评审",
            recTitle3: "巴黎炉边设计对谈",
            recLine1: "我们确定将欧洲区新品发布时间锁定在 11 月 18 日。",
            recLine2: "巴黎玛黑区快闪店的定制展陈道具预计将在下周二下午运抵。",
            recLine3: "Lucas 会在本周五前把最终版环保包装样品分发给团队确认。"
        ),
        "fr": ScenarioCopy(
            speechLocale: "en-US",
            targetLang: "fr",
            cinemaOrig1: "You promised we'd come back to this coast before autumn ended.",
            cinemaOrig2: "Look at the horizon — I kept my word, didn't I?",
            cinemaTrans1: "Tu m'avais promis qu'on reviendrait sur cette côte avant la fin de l'automne.",
            cinemaTrans2: "Regarde l'horizon — j'ai tenu ma promesse, pas vrai ?",
            splitOrig1: "Good architecture isn't about filling a room.",
            splitOrig2: "It's about how morning light moves quietly across the oak floor.",
            splitTrans1: "Une belle architecture ne remplit pas une pièce ; elle laisse glisser la lumière du matin sur le chêne.",
            splitTrans2: "Quand un lieu s'apaise, on recommence enfin à s'écouter.",
            islandTrans: "La belle architecture, c'est la lumière du matin glissant sur le chêne.",
            meetOrig1: "Let's lock the European launch for November 18 in Paris.",
            meetOrig2: "Pop-up fixtures arrive Tuesday, and Lucas will deliver final packaging by Friday.",
            meetTrans1: "Lancement européen fixé au 18 novembre à Paris ; mobilier mardi et packaging vendredi.",
            meetQ: "Résumer les décisions et prochaines étapes",
            meetA: "• **Lancement :** Déploiement européen confirmé le **18 novembre**\n• **Pop-up Paris :** Le mobilier arrive **mardi**\n• **Action :** Lucas remet les échantillons de packaging **vendredi**",
            visionQ: "Traduis ce menu et calcule le total Soupe + Tarte Tatin.",
            visionA: "**Menu du jour**\n• Soupe à l'oignon — **9,00 €**\n• Croissant au beurre — **3,50 €**\n• Tarte Tatin — **7,50 €**\n• Café Crème — **4,50 €**\n\nSoupe à l'oignon + Tarte Tatin = **16,50 €**",
            recTitle1: "Point Lancement Europe — Paris",
            recTitle2: "Revue Design Client Tokyo",
            recTitle3: "Entretien Design à Paris",
            recLine1: "Lancement de la collection européenne confirmé pour le 18 novembre à Paris et Milan.",
            recLine2: "Les présentoirs du pop-up du Marais arrivent mardi après-midi.",
            recLine3: "Lucas finalisera et partagera les échantillons de packaging d'ici vendredi."
        ),
        "ar": ScenarioCopy(
            speechLocale: "en-US",
            targetLang: "ar",
            cinemaOrig1: "You promised we'd come back to this coast before autumn ended.",
            cinemaOrig2: "Look at the horizon — I kept my word, didn't I?",
            cinemaTrans1: "لقد وعدتني أن نعود إلى هذا الساحل قبل انتهاء الخريف.",
            cinemaTrans2: "انظري إلى الأفق — لقد وفيت بوعدي، أليس كذلك؟",
            splitOrig1: "Good architecture isn't about filling a room.",
            splitOrig2: "It's about how morning light moves quietly across the oak floor.",
            splitTrans1: "العمارة الجميلة لا تعني ملء الغرفة، بل كيف يتحرك ضوء الصباح بهدوء فوق خشب البلوط.",
            splitTrans2: "عندما يصبح المكان هادئًا، يبدأ الناس بالإنصات حقًا.",
            islandTrans: "العمارة الجميلة هي حركة ضوء الصباح بهدوء فوق أرضية البلوط.",
            meetOrig1: "Let's lock the European launch for November 18 in Paris.",
            meetOrig2: "Pop-up fixtures arrive Tuesday, and Lucas will deliver packaging samples by Friday.",
            meetTrans1: "تم اعتماد الإطلاق الأوروبي في ١٨ نوفمبر بباريس، وتصل التجهيزات الثلاثاء والعيّنات الجمعة.",
            meetQ: "لخّص أهم القرارات والخطوات القادمة",
            meetA: "• **موعد الإطلاق:** تأكيد الطرح الأوروبي يوم **١٨ نوفمبر**\n• **معرض باريس:** وصول تجهيزات العرض يوم **الثلاثاء**\n• **المهام:** يسلم لوكاس عينات التغليف النهائية يوم **الجمعة**",
            visionQ: "ترجم قائمة المقهى واحسب مجموع حساء البصل + تارت تاتان",
            visionA: "**قائمة اليوم (الفرنسية ← العربية)**\n• حساء البصل الفرنسي — **9,00€**\n• كرواسان بالزبدة — **3,50€**\n• تارت تاتان بالتفاح — **7,50€**\n• قهوة بالحليب — **4,50€**\n\nالمجموع لحساء البصل + تارت تاتان: **16,50€**",
            recTitle1: "اجتماع الإطلاق الأوروبي — باريس",
            recTitle2: "مراجعة التصميم مع فريق طوكيو",
            recTitle3: "حوار التصميم في باريس",
            recLine1: "تم الاتفاق على إطلاق المجموعة الأوروبية في ١٨ نوفمبر عبر باريس وميلانو.",
            recLine2: "تصل تجهيزات المتجر المؤقت في حي ماريه بعد ظهر الثلاثاء القادم.",
            recLine3: "سيسلّم لوكاس العينات النهائية للتغليف المستدام بحلول يوم الجمعة."
        ),
        "ja": ScenarioCopy(
            speechLocale: "en-US",
            targetLang: "ja",
            cinemaOrig1: "You promised we'd come back to this coast before autumn ended.",
            cinemaOrig2: "Look at the horizon — I kept my word, didn't I?",
            cinemaTrans1: "秋が終わる前に、またこの海辺へ戻ってこようと約束したよね。",
            cinemaTrans2: "ほら、水平線を見て——僕は約束を守っただろう？",
            splitOrig1: "Good architecture isn't about filling a room.",
            splitOrig2: "It's about how morning light moves quietly across the oak floor.",
            splitTrans1: "優れた建築は部屋をモノで満たすことではなく、朝の光がオーク材の床をどう渡るかに宿ります。",
            splitTrans2: "空間が穏やかになると、人は初めて互いの声に耳を傾けられるのです。",
            islandTrans: "優れた建築とは、朝の光がオーク材の床を静かに渡ることです。",
            meetOrig1: "Let's lock the European launch for November 18 in Paris.",
            meetOrig2: "Pop-up fixtures arrive Tuesday, and Lucas will finalize packaging samples by Friday.",
            meetTrans1: "欧州発売は 11 月 18 日に決定。パリの什器は火曜着、パッケージ試作は金曜締切です。",
            meetQ: "会議の主な決定事項と次のアクションを要約して",
            meetA: "• **発売日決定**：欧州ローンチは **11 月 18 日** に確定\n• **パリポップアップ**：展示什器は **火曜日** に搬入予定\n• **担当タスク**：ルーカスが **金曜日** までに最終パッケージ見本を提出",
            visionQ: "このフランス語メニューを翻訳して、スープとタルトの合計金額を教えて",
            visionA: "**本日のメニュー**\n• オニオングラタンスープ — **9,00€**\n• バタークロワッサン — **3,50€**\n• タルト・タタン — **7,50€**\n• カフェ・クレーム — **4,50€**\n\nスープ＋タルト・タタン合計：**16,50€**",
            recTitle1: "欧州ローンチ定例会・パリ",
            recTitle2: "東京クライアントデザイン確認",
            recTitle3: "パリ・デザイン対談",
            recLine1: "パリとミラノでの欧州コレクション発売日は 11 月 18 日で確定しました。",
            recLine2: "マレ地区ポップアップ用の展示什器は来週火曜の午後に到着予定です。",
            recLine3: "ルーカスが金曜日までにサステナブルパッケージの最終見本を共有します。"
        ),
        "ko": ScenarioCopy(
            speechLocale: "en-US",
            targetLang: "ko",
            cinemaOrig1: "You promised we'd come back to this coast before autumn ended.",
            cinemaOrig2: "Look at the horizon — I kept my word, didn't I?",
            cinemaTrans1: "가을이 끝나기 전에 이 바닷가에 다시 오자고 약속했잖아.",
            cinemaTrans2: "저 수평선을 봐 — 내가 약속을 지켰지?",
            splitOrig1: "Good architecture isn't about filling a room.",
            splitOrig2: "It's about how morning light moves quietly across the oak floor.",
            splitTrans1: "좋은 건축은 공간을 채우는 것이 아니라 아침 햇살이 참나무 마루 위를 어떻게 스쳐 가는지에 달려 있습니다.",
            splitTrans2: "공간이 고요해질 때 비로소 사람들은 서로의 이야기에 귀 기울이게 됩니다.",
            islandTrans: "좋은 건축이란 아침 빛이 참나무 마루 위를 조용히 스쳐 가는 것입니다.",
            meetOrig1: "Let's lock the European launch for November 18 in Paris.",
            meetOrig2: "Pop-up fixtures arrive Tuesday, and Lucas will deliver packaging samples by Friday.",
            meetTrans1: "유럽 론칭일은 11월 18일로 확정하며 파리 팝업 집기는 화요일 도착, 패키징 시안은 금요일 마감입니다.",
            meetQ: "주요 결정 사항과 다음 일정을 요약해 줘",
            meetA: "• **출시 일정**: 유럽 컬렉션 론칭일 **11월 18일** 확정\n• **파리 팝업**: 매장 전시 집기 **화요일** 도착 예정\n• **담당 작업**: 루카스가 **금요일**까지 최종 패키징 샘플 전달",
            visionQ: "이 프랑스어 메뉴를 번역하고 양파 수프 + 타르트 합계를 알려줘",
            visionA: "**오늘의 메뉴**\n• 양파 수프 — **9,00€**\n• 버터 크루아상 — **3,50€**\n• 타르트 타탱 — **7,50€**\n• 카페 크렘 — **4,50€**\n\n양파 수프 + 타르트 타탱 합계: **16,50€**",
            recTitle1: "유럽 론칭 싱크 · 파리",
            recTitle2: "도쿄 클라이언트 디자인 리뷰",
            recTitle3: "파리 디자인 대담",
            recLine1: "파리와 밀라노 유럽 컬렉션 출시일을 11월 18일로 최종 확정했습니다.",
            recLine2: "마레 지구 팝업 스토어 집기는 다음 주 화요일 오후에 도착합니다.",
            recLine3: "루카스가 금요일까지 최종 친환경 패키징 샘플을 공유할 예정입니다."
        ),
    ]

    private static let uiLanguages: [AppLanguage] = [.en, .zhHansCompat, .fr, .ar, .ja, .ko]

    private static func appLanguage(for code: String) -> AppLanguage {
        switch code {
        case "zh-Hans": return .zh
        case "fr": return .fr
        case "ar": return .ar
        case "ja": return .ja
        case "ko": return .ko
        default: return .en
        }
    }

    private static func captureAll(session: TranslateSession, setTab: @escaping (AppTab) -> Void) async {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let deviceFolder = isPad ? "iPad" : "iPhone"
        let outBase = FileManager.default.temporaryDirectory
            .appendingPathComponent("Screenshots/\(deviceFolder)", isDirectory: true)
        try? FileManager.default.removeItem(at: outBase)
        try? FileManager.default.createDirectory(at: outBase, withIntermediateDirectories: true)

        let visionURL = FileManager.default.temporaryDirectory.appendingPathComponent("vision_demo.png")
        let visionData = try? Data(contentsOf: visionURL)

        var useLivePadWindow = false
        if isPad, let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
            if let win = scene.windows.first {
                print("IPAD_WINDOW_BOUNDS_INITIAL: \(win.bounds)")
                if win.bounds.width < win.bounds.height {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                    try? await Task.sleep(for: .milliseconds(600))
                }
                print("IPAD_WINDOW_BOUNDS: \(win.bounds)")
                useLivePadWindow = win.bounds.width > win.bounds.height
            }
        }

        let langs: [String] = ["en", "zh-Hans", "fr", "ar", "ja", "ko"]
        var prevRTL = session.lang.isRTL
        for code in langs {
            guard let sc = scenarios[code] else { continue }
            let appLang = appLanguage(for: code)
            let langDir = outBase.appendingPathComponent(code, isDirectory: true)
            try? FileManager.default.createDirectory(at: langDir, withIntermediateDirectories: true)

            session.settings.uiLanguage = appLang
            if appLang.isRTL != prevRTL {
                prevRTL = appLang.isRTL
                try? await Task.sleep(for: .milliseconds(450))
            } else {
                try? await Task.sleep(for: .milliseconds(150))
            }

            if isPad {
                if useLivePadWindow {
                    // 1. Cinema Living Room (real fullScreenCover in live landscape iPad window)
                    configureCinema(session: session, lang: appLang, sc: sc, fontSize: 38, elapsed: 1450)
                    session.isCinemaModePresented = true
                    try? await Task.sleep(for: .milliseconds(500))
                    await captureLiveWindow(to: langDir.appendingPathComponent("cinema_livingroom.png"))
                    session.isCinemaModePresented = false
                    try? await Task.sleep(for: .milliseconds(350))

                    // 2. Split View 1/4 Cinema Mode (342 x 1024 narrow iPad split)
                    configureSplitCinema(session: session, lang: appLang, sc: sc)
                    await snapshot(
                        view: CinemaSubtitleView(session: session, onStartRequested: {}),
                        size: CGSize(width: 342, height: 1024),
                        safeArea: .zero,
                        sizeClass: .compact,
                        lang: appLang,
                        to: langDir.appendingPathComponent("cinema_split_quarter.png")
                    )

                    // 3. Offline Meeting AI (real live landscape iPad window)
                    setTab(.assistant)
                    configureMeetingAssistant(session: session, lang: appLang, sc: sc)
                    await captureLiveWindow(to: langDir.appendingPathComponent("offline_meeting.png"))

                    // 4. Local Vision OCR Chat (real live landscape iPad window)
                    setTab(.assistant)
                    configureVisionChat(session: session, lang: appLang, sc: sc, visionData: visionData)
                    await captureLiveWindow(to: langDir.appendingPathComponent("vision_chat.png"))

                    // 5. Settings Local Models (real live landscape iPad window)
                    setTab(.settings)
                    configureSettingsModels(session: session, lang: appLang, sc: sc)
                    await captureLiveWindow(to: langDir.appendingPathComponent("settings_models.png"))

                    // 6. Archive Library (real live landscape iPad window)
                    _ = configureArchive(session: session, lang: appLang, sc: sc)
                    setTab(.history)
                    await captureLiveWindow(to: langDir.appendingPathComponent("archive_library.png"))
                } else {
                    // Fallback when physical iPad is locked in portrait (zero manual safeArea to avoid double-insets)
                    // 1. Cinema Living Room (1366 x 1024 landscape iPad)
                    configureCinema(session: session, lang: appLang, sc: sc, fontSize: 38, elapsed: 1450)
                    await snapshot(
                        view: CinemaSubtitleView(session: session, onStartRequested: {}),
                        size: CGSize(width: 1366, height: 1024),
                        safeArea: .zero,
                        sizeClass: .regular,
                        lang: appLang,
                        to: langDir.appendingPathComponent("cinema_livingroom.png")
                    )

                    // 2. Split View 1/4 Cinema Mode (342 x 1024 narrow iPad split)
                    configureSplitCinema(session: session, lang: appLang, sc: sc)
                    await snapshot(
                        view: CinemaSubtitleView(session: session, onStartRequested: {}),
                        size: CGSize(width: 342, height: 1024),
                        safeArea: .zero,
                        sizeClass: .compact,
                        lang: appLang,
                        to: langDir.appendingPathComponent("cinema_split_quarter.png")
                    )

                    // 3. Offline Meeting AI (1366 x 1024 landscape iPad side-by-side)
                    configureMeetingAssistant(session: session, lang: appLang, sc: sc)
                    await snapshot(
                        view: ScreenshotRootHost(session: session, initialTab: .assistant),
                        size: CGSize(width: 1366, height: 1024),
                        safeArea: .zero,
                        sizeClass: .regular,
                        lang: appLang,
                        to: langDir.appendingPathComponent("offline_meeting.png")
                    )

                    // 4. Local Vision OCR Chat (1366 x 1024 landscape iPad)
                    configureVisionChat(session: session, lang: appLang, sc: sc, visionData: visionData)
                    await snapshot(
                        view: ScreenshotRootHost(session: session, initialTab: .assistant),
                        size: CGSize(width: 1366, height: 1024),
                        safeArea: .zero,
                        sizeClass: .regular,
                        lang: appLang,
                        to: langDir.appendingPathComponent("vision_chat.png")
                    )

                    // 5. Settings Local Models (1366 x 1024 landscape iPad)
                    configureSettingsModels(session: session, lang: appLang, sc: sc)
                    await snapshot(
                        view: ScreenshotRootHost(session: session, initialTab: .settings),
                        size: CGSize(width: 1366, height: 1024),
                        safeArea: .zero,
                        sizeClass: .regular,
                        lang: appLang,
                        to: langDir.appendingPathComponent("settings_models.png")
                    )

                    // 6. Archive Library (real RootNavigationView on 1366 x 1024 landscape iPad)
                    _ = configureArchive(session: session, lang: appLang, sc: sc)
                    await snapshot(
                        view: ScreenshotRootHost(session: session, initialTab: .history),
                        size: CGSize(width: 1366, height: 1024),
                        safeArea: .zero,
                        sizeClass: .regular,
                        lang: appLang,
                        to: langDir.appendingPathComponent("archive_library.png")
                    )
                }
            } else {
                // 1. iPhone Cinema Landscape (932 x 430)
                configureCinema(session: session, lang: appLang, sc: sc, fontSize: 28, elapsed: 768)
                await snapshot(
                    view: CinemaSubtitleView(session: session, onStartRequested: {}),
                    size: CGSize(width: 932, height: 430),
                    safeArea: UIEdgeInsets(top: 12, left: 54, bottom: 20, right: 54),
                    sizeClass: .compact,
                    lang: appLang,
                    to: langDir.appendingPathComponent("cinema_landscape.png")
                )

                // 2. Real SwiftUI Dynamic Island Expanded Pill (transparent outside black capsule)
                await snapshot(
                    view: DemoDynamicIslandBanner(translatedText: sc.islandTrans, isRTL: appLang.isRTL),
                    size: CGSize(width: 396, height: 134),
                    safeArea: .zero,
                    sizeClass: .compact,
                    lang: appLang,
                    opaque: false,
                    to: langDir.appendingPathComponent("dynamic_island.png")
                )

                // 3. Offline Meeting AI (real live portrait iPhone window)
                ScreenshotCaptureDriver.shared.pushedRecord = nil
                setTab(.assistant)
                configureMeetingAssistant(session: session, lang: appLang, sc: sc)
                await captureLiveWindow(to: langDir.appendingPathComponent("offline_meeting.png"))

                // 4. Local Vision OCR Chat (real live portrait iPhone window)
                setTab(.assistant)
                configureVisionChat(session: session, lang: appLang, sc: sc, visionData: visionData)
                await captureLiveWindow(to: langDir.appendingPathComponent("vision_chat.png"))

                // 5. Settings Local Models (real live portrait iPhone window)
                setTab(.settings)
                configureSettingsModels(session: session, lang: appLang, sc: sc)
                await captureLiveWindow(to: langDir.appendingPathComponent("settings_models.png"))

                // 6. Archive Detail via real NavigationStack inside TabView
                let recs = configureArchive(session: session, lang: appLang, sc: sc)
                setTab(.history)
                try? await Task.sleep(for: .milliseconds(350))
                ScreenshotCaptureDriver.shared.pushedRecord = recs[0]
                try? await Task.sleep(for: .milliseconds(550))
                await captureLiveWindow(to: langDir.appendingPathComponent("archive_detail.png"))
                ScreenshotCaptureDriver.shared.pushedRecord = nil
            }
        }
        print("SCREENSHOT_CAPTURE_DONE")
    }

    private static func configureCinema(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy, fontSize: Double, elapsed: Double) {
        var s = Settings()
        s.uiLanguage = lang
        s.audioSource = .systemAudio
        s.asrEngine = .nemotron
        s.speechLocale = sc.speechLocale
        s.translatorCategory = .ai
        s.aiTranslationBackend = .localHyMT
        s.localTranslationModel = .hyMT3
        s.targetLanguage = sc.targetLang
        s.cinemaDarkTheme = true
        s.cinemaShowOriginal = true
        s.cinemaFontSize = fontSize

        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: true,
            elapsedSeconds: elapsed,
            loadedLocalModel: .hyMT3,
            lines: [
                Line(time: 12, text: sc.cinemaOrig1),
                Line(time: 18, text: sc.cinemaOrig2),
            ],
            translations: [
                Line(time: 12, text: sc.cinemaTrans1),
                Line(time: 18, text: sc.cinemaTrans2),
            ]
        ))
    }

    private static func configureSplitCinema(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy) {
        var s = Settings()
        s.uiLanguage = lang
        s.audioSource = .systemAudio
        s.asrEngine = .nemotron
        s.speechLocale = "en-US"
        s.translatorCategory = .ai
        s.aiTranslationBackend = .localHyMT
        s.localTranslationModel = .hyMT3
        s.targetLanguage = sc.targetLang
        s.cinemaDarkTheme = true
        s.cinemaShowOriginal = true
        s.cinemaFontSize = 24

        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: true,
            elapsedSeconds: 862,
            loadedLocalModel: .hyMT3,
            lines: [
                Line(time: 8, text: sc.splitOrig1),
                Line(time: 14, text: sc.splitOrig2),
            ],
            translations: [
                Line(time: 8, text: sc.splitTrans1),
                Line(time: 14, text: sc.splitTrans2),
            ]
        ))
    }

    private static func configureMeetingAssistant(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy) {
        var s = Settings()
        s.uiLanguage = lang
        s.audioSource = .microphone
        s.asrEngine = .nemotron
        s.speechLocale = "en-US"
        s.translatorCategory = .ai
        s.aiTranslationBackend = .localHyMT
        s.localTranslationModel = .qwen35_2b
        s.localQAModel = .qwen35_2b
        s.useLocalHyMTForQA = true
        s.targetLanguage = sc.targetLang

        let reply = Reply(
            question: sc.meetQ,
            answer: sc.meetA,
            model: "Qwen3.5-2B"
        )
        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: true,
            elapsedSeconds: 1124,
            loadedLocalModel: .qwen35_2b,
            lines: [
                Line(time: 40, text: sc.meetOrig1),
                Line(time: 52, text: sc.meetOrig2),
            ],
            translations: [
                Line(time: 40, text: sc.meetTrans1),
            ],
            replies: [reply]
        ))
    }

    private static func configureVisionChat(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy, visionData: Data?) {
        var s = Settings()
        s.uiLanguage = lang
        s.asrEngine = .apple
        s.translatorCategory = .ai
        s.aiTranslationBackend = .localHyMT
        s.localTranslationModel = .qwen35_2b
        s.localQAModel = .qwen35_2b
        s.useLocalHyMTForQA = true
        s.targetLanguage = sc.targetLang

        let reply = Reply(
            question: sc.visionQ,
            answer: sc.visionA,
            model: "Qwen3.5-2B",
            hasImageAttachment: true
        )
        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: false,
            loadedLocalModel: .qwen35_2b,
            replies: [reply],
            pendingImageData: visionData
        ))
    }

    private static func configureSettingsModels(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy) {
        var s = Settings()
        s.uiLanguage = lang
        s.audioSource = .systemAudio
        s.asrEngine = .nemotron
        s.translatorCategory = .ai
        s.aiTranslationBackend = .localHyMT
        s.localTranslationModel = .hyMT3
        s.localQAModel = .qwen35_2b
        s.targetLanguage = sc.targetLang

        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: false,
            loadedLocalModel: .hyMT3
        ))
    }

    private static func configureArchive(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy) -> [Record] {
        var s = Settings()
        s.uiLanguage = lang
        s.asrEngine = .nemotron
        s.translatorCategory = .ai
        s.aiTranslationBackend = .localHyMT
        s.targetLanguage = sc.targetLang

        let now = Date()
        let rec1 = Record(
            title: sc.recTitle1,
            start: now.addingTimeInterval(-3600),
            duration: 665,
            origin: .live,
            audioSource: .microphone,
            asrEngine: .nemotron,
            translatorEngine: .hyMT,
            targetLanguage: sc.targetLang,
            isFlagged: true,
            hasAudio: false
        )
        let rec2 = Record(
            title: sc.recTitle2,
            start: now.addingTimeInterval(-7200),
            duration: 1458,
            origin: .live,
            audioSource: .microphone,
            asrEngine: .apple,
            translatorEngine: .apple,
            targetLanguage: sc.targetLang,
            isFlagged: true,
            hasAudio: false
        )
        let rec3 = Record(
            title: sc.recTitle3,
            start: now.addingTimeInterval(-14400),
            duration: 2520,
            origin: .live,
            audioSource: .systemAudio,
            asrEngine: .nemotron,
            translatorEngine: .hyMT,
            targetLanguage: sc.targetLang,
            isFlagged: false,
            hasAudio: false
        )
        let demoLines = [
            Line(time: 80, text: sc.recLine1, createdAt: rec1.start.addingTimeInterval(80)),
            Line(time: 160, text: sc.recLine2, createdAt: rec1.start.addingTimeInterval(160)),
            Line(time: 240, text: sc.recLine3, createdAt: rec1.start.addingTimeInterval(240)),
        ]
        let demoTrans = [
            Line(time: 80, text: sc.meetTrans1, createdAt: rec1.start.addingTimeInterval(80)),
        ]
        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: false,
            records: [rec1, rec2, rec3],
            detailRecordLines: demoLines,
            detailRecordTranslations: demoTrans
        ))
        return [rec1, rec2, rec3]
    }

    private static func captureLiveWindow(to url: URL) async {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first
        else { return }

        let wasAnimEnabled = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        try? await Task.sleep(for: .milliseconds(700))
        window.setNeedsLayout()
        window.layoutIfNeeded()
        CATransaction.flush()
        try? await Task.sleep(for: .milliseconds(150))

        let fmt = UIGraphicsImageRendererFormat()
        fmt.opaque = true
        fmt.scale = UIScreen.main.scale
        let renderer = UIGraphicsImageRenderer(size: window.bounds.size, format: fmt)
        let image = renderer.image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        UIView.setAnimationsEnabled(wasAnimEnabled)

        if let data = image.pngData() {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func snapshot<V: View>(
        view: V,
        size: CGSize,
        safeArea: UIEdgeInsets,
        sizeClass: UIUserInterfaceSizeClass,
        lang: AppLanguage,
        opaque: Bool = true,
        to url: URL
    ) async {
        let attr: UISemanticContentAttribute = lang.isRTL ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = attr
        UINavigationBar.appearance().semanticContentAttribute = attr
        UITabBar.appearance().semanticContentAttribute = attr

        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first
        else { return }

        let rootView = view
            .tint(.jade)
            .environment(\.locale, Locale(identifier: lang.localeIdentifier))
            .environment(\.layoutDirection, lang.isRTL ? .rightToLeft : .leftToRight)

        let host = UIHostingController(rootView: AnyView(rootView))
        host.additionalSafeAreaInsets = safeArea
        host.setOverrideTraitCollection(
            UITraitCollection { traits in
                traits.horizontalSizeClass = sizeClass
                traits.verticalSizeClass = (size.height < size.width && sizeClass == .compact) ? .compact : .regular
                traits.layoutDirection = lang.isRTL ? .rightToLeft : .leftToRight
            },
            forChild: host
        )

        let wrapper = UIViewController()
        wrapper.view.backgroundColor = opaque ? .black : .clear
        wrapper.view.frame = CGRect(origin: .zero, size: size)
        wrapper.setOverrideTraitCollection(
            UITraitCollection { traits in
                traits.horizontalSizeClass = sizeClass
                traits.verticalSizeClass = (size.height < size.width && sizeClass == .compact) ? .compact : .regular
                traits.layoutDirection = lang.isRTL ? .rightToLeft : .leftToRight
            },
            forChild: host
        )
        wrapper.addChild(host)
        host.view.frame = CGRect(origin: .zero, size: size)
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        wrapper.view.addSubview(host.view)
        host.didMove(toParent: wrapper)

        let originY: CGFloat = (size.width > window.bounds.width && window.bounds.height >= size.height + 140) ? 100 : 0
        let container = UIView(frame: CGRect(origin: CGPoint(x: 0, y: originY), size: size))
        container.backgroundColor = .clear
        container.semanticContentAttribute = attr
        wrapper.view.semanticContentAttribute = attr
        host.view.semanticContentAttribute = attr
        container.addSubview(wrapper.view)

        let wasAnimEnabled = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        window.addSubview(container)
        container.setNeedsLayout()
        container.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(650))
        container.setNeedsLayout()
        container.layoutIfNeeded()
        CATransaction.flush()
        try? await Task.sleep(for: .milliseconds(150))

        let fmt = UIGraphicsImageRendererFormat()
        fmt.opaque = opaque
        fmt.scale = UIScreen.main.scale
        let renderer = UIGraphicsImageRenderer(size: size, format: fmt)
        let image = renderer.image { _ in
            container.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        container.removeFromSuperview()
        host.willMove(toParent: nil)
        host.removeFromParent()
        UIView.setAnimationsEnabled(wasAnimEnabled)

        if let data = image.pngData() {
            try? data.write(to: url, options: .atomic)
        }
    }
}

private extension AppLanguage {
    static var zhHansCompat: AppLanguage { .zh }
}

private struct ScreenshotRootHost: View {
    @ObservedObject var session: TranslateSession
    @State var initialTab: AppTab

    var body: some View {
        RootNavigationView(session: session, selectedTab: $initialTab)
    }
}

/// Shows iPad sidebar + Records list + Detail side-by-side cleanly for the iPad Archive screenshot.
private struct ScreenshotSplitArchiveHost: View {
    @ObservedObject var session: TranslateSession
    let records: [Record]
    @State private var selectedTab: AppTab = .history

    var body: some View {
        let l = session.lang
        HStack(spacing: 0) {
            List {
                ForEach(AppTab.allCases) { tab in
                    Label(tab.title(in: l), systemImage: tab.icon)
                        .foregroundStyle(tab == .history ? Color.jade : Color.primary)
                        .fontWeight(tab == .history ? .semibold : .regular)
                }
            }
            .listStyle(.sidebar)
            .frame(width: 240)

            Divider()

            NavigationStack {
                HistoryListView(session: session)
            }
            .frame(width: 390)

            Divider()

            NavigationStack {
                RecordDetailView(session: session, record: records[0])
            }
            .frame(maxWidth: .infinity)
        }
        .background(Color.appBackground)
    }
}

/// Real SwiftUI expanded Dynamic Island view using pure black capsule and crisp live translation typography.
private struct DemoDynamicIslandBanner: View {
    let translatedText: String
    let isRTL: Bool
    private let jadeAccent = Color(red: 0.17, green: 0.80, blue: 0.63)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "translate")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(jadeAccent)
                Text("Glose")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                Text("AI")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(jadeAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(jadeAccent.opacity(0.18), in: Capsule())
                Spacer()
                Text("14:22")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }

            Text(translatedText)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineSpacing(3)
                .lineLimit(3)
                .multilineTextAlignment(isRTL ? .trailing : .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
    }
}
#endif
