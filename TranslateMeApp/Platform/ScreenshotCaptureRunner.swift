#if DEBUG
import SwiftUI
import TranslateCore
import UIKit

/// Drives programmatic History detail navigation during `#if DEBUG` screenshot capture.
@MainActor
final class ScreenshotCaptureDriver: ObservableObject {
    static let shared = ScreenshotCaptureDriver()
    @Published var pushedRecord: Record?
    /// iPad: push a record onto RootNavigationView's detail path (verifies sidebar tab switching).
    @Published var padPushRecord: Record?
    /// Push Settings → AI Q&A Model (theme / RTL regression check).
    @Published var showLLMSettings = false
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

    private struct ArchiveItemSpec {
        let title: String
        let origin: RecordOrigin
        let audioSource: AudioInputSource
        let asrEngine: ASREngine
        let translatorEngine: TranslatorEngine
        let duration: Double
        let isFlagged: Bool
        let hasAudio: Bool
        let offsetFromStartOfToday: TimeInterval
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
        let meetOrigLines: [String]
        let meetTransLines: [String]
        let meetQAs: [(q: String, a: String)]
        let visionQAs: [(q: String, a: String)]
        let detailOrigLines: [String]
        let detailTransLines: [String]
        let archiveItems: [ArchiveItemSpec]
    }

    private static let sharedMeetOrig = [
        "Let's lock the European flagship launch across Paris and Milan for November 18 at 10:00 AM.",
        "Custom pop-up display fixtures for Le Marais clear warehouse inspection and arrive Tuesday morning.",
        "Lucas will circulate final FSC-certified acoustic packaging samples for sign-off by Friday noon.",
        "Press desk already confirmed 42 Tier-1 design editors for Thursday's private showroom preview.",
        "Our acoustic engineering lead will calibrate offline demo stations before doors open Monday.",
        "We must hold Q4 European retail spend strictly within the approved €180,000 budget cap.",
        "Milan customs paperwork needs a 48-hour buffer so regional stock reaches stores cleanly.",
    ]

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
            meetOrigLines: sharedMeetOrig,
            meetTransLines: [
                "Fixons le lancement européen à Paris et Milan le 18 novembre à 10 h.",
                "Les présentoirs du pop-up du Marais arrivent mardi matin après contrôle.",
                "Lucas transmettra vendredi midi les derniers échantillons d'emballage certifié FSC.",
                "La presse a confirmé 42 rédacteurs design pour l'avant-première de jeudi.",
                "L'ingénieur acoustique calibrera les bornes hors ligne avant lundi.",
                "Nous maintenons le budget retail Q4 strictement sous le plafond de 180 000 €.",
                "Prévoyons 48 h de marge douanière à Milan pour sécuriser les stocks.",
            ],
            meetQAs: [
                (
                    q: "Summarize key decisions, owners & timeline",
                    a: "• **Launch Lock:** Paris & Milan rollout confirmed for **Nov 18, 10:00 AM**\n• **Marais Pop-Up:** Display fixtures arrive **Tuesday morning** post-inspection\n• **Packaging Sign-Off:** Lucas delivers FSC samples by **Friday 12:00**\n• **Press Preview:** **42 editors** confirmed for Thursday showroom walk-through\n• **Budget Guardrail:** Total Q4 EU spend capped strictly at **€180,000**"
                ),
                (
                    q: "Highlight top operational risks & mitigations",
                    a: "• **Milan Customs Buffer:** Build a mandatory **48-hour clearance cushion** ahead of store allocation\n• **Acoustic Setup:** Run full offline station calibration on **Sunday evening** before Monday handoff\n• **Contingency:** Keep backup packaging die-lines ready in Paris until Friday QA sign-off"
                ),
                (
                    q: "Draft a concise team recap message",
                    a: "Team — European flagship launch is locked for **Nov 18**. Marais fixtures arrive **Tue AM**, Lucas shares final FSC packaging **Fri 12:00**, and Thursday hosts **42 press editors**. Please keep EU spend within **€180K** and add a **48h Milan customs buffer**."
                ),
            ],
            visionQAs: [
                (
                    q: "Translate this French menu & total for Onion Soup + Tarte Tatin",
                    a: "**Today's Café Menu (French → English)**\n• **Soupe à l'oignon** — *Caramelized onion soup, Gruyère toast* — **€9.00**\n• **Croissant au beurre** — *Charentes-Poitou AOP butter pastry* — **€3.50**\n• **Tarte Tatin** — *Warm upside-down caramelized apple tart* — **€7.50**\n• **Café Crème** — *Double espresso with steamed milk* — **€4.50**\n\n**Total (Onion Soup + Tarte Tatin):** **€16.50**"
                ),
                (
                    q: "Which items are vegetarian, and what drink pairs best?",
                    a: "• **Vegetarian picks:** **Soupe à l'oignon** *(check broth in traditional bistros)*, **Croissant au beurre**, and **Tarte Tatin**.\n• **Recommended pairing:** Order a crisp **Café Crème (€4.50)** or Normandy cider alongside the warm **Tarte Tatin** to balance the caramel sweetness."
                ),
                (
                    q: "Write two natural French phrases I can say to order & pay",
                    a: "• **Ordering:** *« Bonjour, je voudrais une soupe à l'oignon et une tarte Tatin, s'il vous plaît. »*\n• **Asking for the bill:** *« L'addition, s'il vous plaît — tout était délicieux ! »*"
                ),
            ],
            detailOrigLines: [
                "Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.",
                "Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.",
                "Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.",
                "PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.",
                "All live demonstration kiosks will run completely offline on-device without showroom Wi-Fi dependencies.",
                "Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.",
                "For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.",
                "Claire will coordinate French, German, and Italian showroom printed placards before Monday morning.",
                "Final readiness sign-off across Paris, Milan, and Zurich teams takes place Monday at 9:30 AM CET.",
            ],
            detailTransLines: [
                "Bonjour à tous — confirmons le lancement européen à Paris et Milan pour le 18 novembre.",
                "Les présentoirs du pop-up du Marais ont passé l'inspection et arrivent mardi matin.",
                "Lucas finalise les prototypes d'emballage certifié FSC d'ici vendredi midi.",
                "Les relations presse ont confirmé 42 rédacteurs pour l'avant-première acoustique de jeudi.",
                "Toutes les bornes de démonstration tourneront 100 % hors ligne sur l'appareil.",
                "Maintenons le budget de production du T4 strictement sous le plafond de 180 000 €.",
                "Pour Milan, prévoyons une marge douanière de 48 heures avant la mise en boutique.",
                "Claire coordonnera les supports trilingues français, allemand et italien avant lundi.",
                "La validation finale Paris–Milan–Zurich aura lieu lundi matin à 9 h 30.",
            ],
            archiveItems: [
                ArchiveItemSpec(title: "European Launch Sync — Paris & Milan", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 2324, isFlagged: true, hasAudio: true, offsetFromStartOfToday: 3000),
                ArchiveItemSpec(title: "Tokyo Design System Review", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1458, isFlagged: true, hasAudio: false, offsetFromStartOfToday: 1800),
                ArchiveItemSpec(title: "Marais Showroom Acoustic Check", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 942, isFlagged: false, hasAudio: true, offsetFromStartOfToday: 600),
                ArchiveItemSpec(title: "Q4 European Retail Budget Committee", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3180, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -18000),
                ArchiveItemSpec(title: "Milan Customs & Logistics Briefing", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .openAICompatible, duration: 1685, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -28800),
                ArchiveItemSpec(title: "FSC Sustainable Packaging Supplier Call", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1920, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -43200),
                ArchiveItemSpec(title: "Press Preview Guestlist & Embargo Sync", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1110, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -57600),
                ArchiveItemSpec(title: "Zurich Retail Partner Keynote", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3260, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -115200),
                ArchiveItemSpec(title: "On-Device Speech Latency Benchmark", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1540, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -198000),
                ArchiveItemSpec(title: "Industrial Design Critique — Studio 4", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .apple, duration: 2745, isFlagged: false, hasAudio: true, offsetFromStartOfToday: -284400),
                ArchiveItemSpec(title: "Paris Fireside Architecture Talk", origin: .imported, audioSource: .systemAudio, asrEngine: .apple, translatorEngine: .hyMT, duration: 2520, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -370800),
            ]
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
            meetOrigLines: sharedMeetOrig,
            meetTransLines: [
                "我们锁定 11 月 18 日上午 10 点在巴黎和米兰同步发布欧洲区旗舰新品。",
                "玛黑区快闪店定制展陈道具已通过质检，将于周二上午运抵。",
                "Lucas 会在周五中午前分发最终版 FSC 环保声学包装样品以供签字。",
                "媒体部已确认 42 位一线设计与科技主编出席周四闭门预展。",
                "声学团队需在周一开馆前完成所有离线演示工位的本地校准。",
                "第四季度欧洲零售布展总预算严格控制在已批复的 18 万欧元以内。",
                "米兰清关文件请预留 48 小时缓冲期，确保各门店库存准时上架。",
            ],
            meetQAs: [
                (
                    q: "总结本次会议核心决策、负责人与时间节点",
                    a: "• **发布定档**：巴黎与米兰欧洲旗舰发布锁定 **11 月 18 日 10:00**\n• **快闪店道具**：玛黑区定制展柜通过质检，**下周二上午** 到货\n• **包装定稿**：Lucas 须于 **本周五 12:00 前** 交付 FSC 环保包装终样\n• **媒体预展**：已有 **42 位主编** 确认参加周四闭门体验\n• **预算红线**：Q4 欧洲零售物料严格控制在 **180,000€** 上限内"
                ),
                (
                    q: "梳理当前执行风险与应对建议",
                    a: "• **米兰清关缓冲**：提前 **48 小时** 提交跨境报关清单，避免门店上架延误\n• **离线设备联调**：建议周日晚完成声学与离线 AI 演示机压测，周一开馆零风险\n• **备份方案**：周六前在巴黎保留一版应急包装刀模图"
                ),
                (
                    q: "起草一段可直接发给团队的会议纪要同步",
                    a: "各位：欧洲区新品发布最终定档 **11 月 18 日**。玛黑区展陈道具 **周二上午** 进场，Lucas **周五中午** 提交环保包装终样，周四接待 **42 位媒体主编**。请各组守住 **18 万欧元** 预算并预留 **48 小时米兰清关缓冲**。"
                ),
            ],
            visionQAs: [
                (
                    q: "翻译这份法语菜单，如果点洋葱汤和苹果塔一共多少钱？",
                    a: "**今日巴黎咖啡馆菜单（法语 → 中文）**\n• **法式洋葱汤** *Soupe à l'oignon* — 焦糖洋葱熬制，配格鲁耶尔芝士脆片 — **9,00€**\n• **黄油可颂** *Croissant au beurre* — 夏朗德 AOP 发酵黄油手工酥皮 — **3,50€**\n• **焦糖翻转苹果塔** *Tarte Tatin* — 现烤温热焦糖苹果挞 — **7,50€**\n• **法式奶咖** *Café Crème* — 双份浓缩搭配绵密热奶 — **4,50€**\n\n**洋葱汤 + 苹果塔合计：16,50€**"
                ),
                (
                    q: "哪些菜适合素食，搭配什么饮品口感最好？",
                    a: "• **蛋奶素可选**：**黄油可颂**、**焦糖苹果塔**（传统洋葱汤若用牛骨高汤建议提前向侍应生确认）。\n• **搭配推荐**：点一份 **法式奶咖 (4,50€)** 或诺曼底苹果酒搭配热苹果塔，可以刚好中和焦糖的微甜口感。"
                ),
                (
                    q: "给我两句自然地道的法语点单和结账用语",
                    a: "• **礼貌点单**：*« Bonjour, je voudrais une soupe à l'oignon et une tarte Tatin, s'il vous plaît. »*\n• **买单结账**：*« L'addition, s'il vous plaît — tout était délicieux ! »*"
                ),
            ],
            detailOrigLines: [
                "Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.",
                "Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.",
                "Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.",
                "PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.",
                "All live demonstration kiosks will run completely offline on-device without showroom Wi-Fi dependencies.",
                "Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.",
                "For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.",
                "Claire will coordinate French, German, and Italian showroom printed placards before Monday morning.",
                "Final readiness sign-off across Paris, Milan, and Zurich teams takes place Monday at 9:30 AM CET.",
            ],
            detailTransLines: [
                "各位早安——我们锁定 11 月 18 日在巴黎和米兰同步开启欧洲旗舰新品发布。",
                "玛黑区快闪店的定制展陈道具已连夜通过仓库质检，将于周二上午运抵。",
                "Lucas 正在复核最终版 FSC 环保声学包装打样，周五中午前分发样品确认。",
                "公关团队已确认 42 位一线设计与科技主编出席周四的展厅闭门声学预展。",
                "现场所有演示机将全程完全离线端侧运行，不依赖任何展厅 Wi-Fi 网络。",
                "请大家务必将第四季度欧洲快闪物料制作费用严格控制在 18 万欧元预算上限内。",
                "发往米兰的展柜与备货请统一预留 48 小时清关缓冲，再安排门店陈列。",
                "Claire 将在周一上午前统筹完成法语、德语及意大利语三语展厅导览卡片。",
                "巴黎、米兰与苏黎世团队最终上线放行会定于下周一欧洲时间 9:30 举行。",
            ],
            archiveItems: [
                ArchiveItemSpec(title: "欧洲旗舰发布同步会 · 巴黎与米兰", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 2324, isFlagged: true, hasAudio: true, offsetFromStartOfToday: 3000),
                ArchiveItemSpec(title: "东京设计系统走查评审", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1458, isFlagged: true, hasAudio: false, offsetFromStartOfToday: 1800),
                ArchiveItemSpec(title: "玛黑区展厅声学环境测试", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 942, isFlagged: false, hasAudio: true, offsetFromStartOfToday: 600),
                ArchiveItemSpec(title: "Q4 欧洲零售预算专项审核会", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3180, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -18000),
                ArchiveItemSpec(title: "米兰跨境清关与物流排期录音", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .openAICompatible, duration: 1685, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -28800),
                ArchiveItemSpec(title: "FSC 环保声学包装供应商沟通", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1920, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -43200),
                ArchiveItemSpec(title: "周四媒体闭门预展名单核对", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1110, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -57600),
                ArchiveItemSpec(title: "苏黎世零售伙伴新品闭门演讲", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3260, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -115200),
                ArchiveItemSpec(title: "端侧语音识别延迟基准测试记录", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1540, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -198000),
                ArchiveItemSpec(title: "4 号工作室工业设计方案复盘", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .apple, duration: 2745, isFlagged: false, hasAudio: true, offsetFromStartOfToday: -284400),
                ArchiveItemSpec(title: "巴黎炉边建筑与声学设计对谈", origin: .imported, audioSource: .systemAudio, asrEngine: .apple, translatorEngine: .hyMT, duration: 2520, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -370800),
            ]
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
            meetOrigLines: sharedMeetOrig,
            meetTransLines: [
                "Fixons le lancement européen à Paris et Milan le 18 novembre à 10 h.",
                "Les présentoirs du pop-up du Marais arrivent mardi matin après contrôle.",
                "Lucas partagera d'ici vendredi midi les derniers emballages certifiés FSC.",
                "42 journalistes design et tech ont confirmé l'avant-première de jeudi.",
                "L'équipe acoustique calibrera les bornes hors ligne avant lundi matin.",
                "Le budget retail Q4 reste strictement plafonné à 180 000 €.",
                "Prévoyons 48 h de marge douanière à Milan pour sécuriser la mise en rayon.",
            ],
            meetQAs: [
                (
                    q: "Résumer les décisions, responsables et échéances",
                    a: "• **Lancement :** Paris & Milan confirmés le **18 novembre à 10 h**\n• **Pop-up Marais :** Présentoirs livrés **mardi matin**\n• **Packaging :** Lucas remet les épreuves FSC **vendredi midi**\n• **Presse :** **42 rédacteurs** inscrits pour l'avant-première de jeudi\n• **Budget Q4 :** Enveloppe strictement maintenue sous **180 000 €**"
                ),
                (
                    q: "Quels sont les points de vigilance opérationnels ?",
                    a: "• **Douane Milan :** Prévoir **48 h de tampon** avant l'allocation magasin.\n• **Bornes hors ligne :** Calibrage acoustique finalisé **dimanche soir** avant l'ouverture de lundi."
                ),
                (
                    q: "Rédiger un court récapitulatif pour l'équipe",
                    a: "Équipe — Lancement confirmé le **18 nov.** Mobilier Marais livré **mardi matin**, épreuves FSC de Lucas **vendredi midi**, **42 journalistes** jeudi. Cap maintenu sur **180 k€** et **48 h** de marge douanière à Milan."
                ),
            ],
            visionQAs: [
                (
                    q: "Traduis ce menu et calcule Soupe à l'oignon + Tarte Tatin",
                    a: "**Menu du jour (Bistrot parisien)**\n• **Soupe à l'oignon** — *Gratinée au comté, croûtons dorés* — **9,00 €**\n• **Croissant au beurre** — *Beurre AOP Charentes-Poitou* — **3,50 €**\n• **Tarte Tatin** — *Tarte tiède aux pommes caramélisées* — **7,50 €**\n• **Café Crème** — *Double espresso & lait moussé* — **4,50 €**\n\n**Total (Soupe + Tarte Tatin) : 16,50 €**"
                ),
                (
                    q: "Quels choix conviennent sans viande et avec quelle boisson ?",
                    a: "• **Sans viande :** **Croissant au beurre** et **Tarte Tatin** (vérifier le bouillon de la soupe à l'oignon).\n• **Accord conseillé :** Un **Café Crème (4,50 €)** équilibre parfaitement le caramel de la Tarte Tatin."
                ),
                (
                    q: "Donne deux phrases naturelles pour commander et régler",
                    a: "• **Commander :** *« Bonjour, nous allons prendre une soupe à l'oignon et une tarte Tatin, s'il vous plaît. »*\n• **L'addition :** *« L'addition, s'il vous plaît — tout était parfait ! »*"
                ),
            ],
            detailOrigLines: [
                "Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.",
                "Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.",
                "Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.",
                "PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.",
                "All live demonstration kiosks will run completely offline on-device without showroom Wi-Fi dependencies.",
                "Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.",
                "For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.",
                "Claire will coordinate French, German, and Italian showroom printed placards before Monday morning.",
                "Final readiness sign-off across Paris, Milan, and Zurich teams takes place Monday at 9:30 AM CET.",
            ],
            detailTransLines: [
                "Bonjour à tous — confirmons le lancement européen à Paris et Milan le 18 novembre.",
                "Les présentoirs du Marais ont passé le contrôle qualité et arrivent mardi matin.",
                "Lucas remettra les épreuves finales d'emballage certifié FSC vendredi midi.",
                "Les relations presse confirment 42 rédacteurs pour l'avant-première de jeudi.",
                "Toutes les bornes fonctionneront intégralement hors ligne, sans Wi-Fi.",
                "Maintenons les dépenses de fabrication du T4 strictement sous 180 000 €.",
                "Prévoyons 48 heures de marge douanière à Milan avant la mise en rayon.",
                "Claire coordonne la signalétique trilingue français, allemand et italien avant lundi.",
                "La validation finale Paris–Milan–Zurich se tiendra lundi à 9 h 30 CET.",
            ],
            archiveItems: [
                ArchiveItemSpec(title: "Point Lancement Europe — Paris & Milan", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 2324, isFlagged: true, hasAudio: true, offsetFromStartOfToday: 3000),
                ArchiveItemSpec(title: "Revue Design Client Tokyo", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1458, isFlagged: true, hasAudio: false, offsetFromStartOfToday: 1800),
                ArchiveItemSpec(title: "Calibration Acoustique Showroom Marais", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 942, isFlagged: false, hasAudio: true, offsetFromStartOfToday: 600),
                ArchiveItemSpec(title: "Comité Budget Retail Europe T4", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3180, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -18000),
                ArchiveItemSpec(title: "Logistique & Douanes Milan", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .openAICompatible, duration: 1685, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -28800),
                ArchiveItemSpec(title: "Fournisseur Packaging Certifié FSC", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1920, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -43200),
                ArchiveItemSpec(title: "Point Embargo Presse & Invités", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1110, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -57600),
                ArchiveItemSpec(title: "Conférence Partenaire Retail Zurich", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3260, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -115200),
                ArchiveItemSpec(title: "Mesure Latence Transcription Locale", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1540, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -198000),
                ArchiveItemSpec(title: "Critique Design Industriel — Studio 4", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .apple, duration: 2745, isFlagged: false, hasAudio: true, offsetFromStartOfToday: -284400),
                ArchiveItemSpec(title: "Entretien Architecture & Son à Paris", origin: .imported, audioSource: .systemAudio, asrEngine: .apple, translatorEngine: .hyMT, duration: 2520, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -370800),
            ]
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
            meetOrigLines: sharedMeetOrig,
            meetTransLines: [
                "لنعتمد الإطلاق الأوروبي الرئيسي في باريس وميلانو يوم ١٨ نوفمبر الساعة ١٠ صباحًا.",
                "وصلت تجهيزات العرض المؤقت لحي ماريه من الفحص وتُسلَّم صباح الثلاثاء.",
                "سيشارك لوكاس عينات التغليف الصوتية النهائية المعتمدة من FSC بحلول ظهر الجمعة.",
                "أكدت العلاقات العامة حضور ٤٢ محررًا للتصميم والتقنية لمعاينة الخميس الخاصة.",
                "سيقوم مهندس الصوتيات بمعايرة منصات العرض المحلية بالكامل قبل صباح الاثنين.",
                "يجب أن تبقى تكلفة التجهيز الأوروبية للربع الرابع ضمن سقف ١٨٠٬٠٠٠ يورو.",
                "نحتاج مهلة ٤٨ ساعة للتخليص الجمركي في ميلانو لضمان وصول المخزون بالموعد.",
            ],
            meetQAs: [
                (
                    q: "لخّص أهم القرارات والمسؤولين والمواعيد",
                    a: "• **موعد الإطلاق:** تأكيد الطرح في باريس وميلانو يوم **١٨ نوفمبر ١٠:٠٠**\n• **معرض ماريه:** وصول تجهيزات العرض صباح **الثلاثاء**\n• **التغليف:** يسلم لوكاس عينات FSC النهائية ظهر **الجمعة**\n• **معاينة الصحافة:** تأكيد **٤٢ محررًا** لجلسة الخميس الخاصة\n• **سقف الميزانية:** الالتزام بحد **١٨٠٬٠٠٠ يورو** للربع الرابع"
                ),
                (
                    q: "ما أبرز المخاطر التشغيلية وخطة التفادي؟",
                    a: "• **جمرك ميلانو:** تخصيص هامش **٤٨ ساعة** للتخليص قبل التوزيع.\n• **المنصات المحلية:** اختبار المعايرة الصوتية مساء **الأحد** لضمان عمل كل الأجهزة بلا إنترنت."
                ),
                (
                    q: "اكتب ملخصًا سريعًا لإرساله للفريق",
                    a: "تم تأكيد الإطلاق الأوروبي يوم **١٨ نوفمبر**. تجهيزات باريس تصل **الثلاثاء صباحًا**، وعينات لوكاس **الجمعة ظهرًا**، ومعاينة الصحافة لـ **٤٢ محررًا** الخميس ضمن ميزانية **١٨٠ ألف يورو**."
                ),
            ],
            visionQAs: [
                (
                    q: "ترجم قائمة المقهى واحسب مجموع حساء البصل + تارت تاتان",
                    a: "**قائمة المقهى اليومية (الفرنسية ← العربية)**\n• **حساء البصل الفرنسي** — *بالجبن والخبز المحمص* — **9,00€**\n• **كرواسان بالزبدة** — *زبدة فرنسية فاخرة* — **3,50€**\n• **تارت تاتان بالتفاح** — *فطيرة تفاح مكرملة دافئة* — **7,50€**\n• **قهوة بالحليب** — *إسبريسو مزدوج مع حليب مبخر* — **4,50€**\n\n**المجموع لحساء البصل + تارت تاتان: 16,50€**"
                ),
                (
                    q: "ما الخيارات النباتية وأفضل مشروب مع الحلوى؟",
                    a: "• **خيارات نباتية:** **كرواسان بالزبدة** و**تارت تاتان**.\n• **التوصية:** كوب **قهوة بالحليب (4,50€)** يوازن حلاوة الكراميل في التارت الدافئ."
                ),
                (
                    q: "أعطني عبارتين بالفرنسية للطلب ودفع الحساب",
                    a: "• **الطلب:** *« Bonjour, je voudrais une soupe à l'oignon et une tarte Tatin, s'il vous plaît. »*\n• **الحساب:** *« L'addition, s'il vous plaît — merci beaucoup ! »*"
                ),
            ],
            detailOrigLines: [
                "Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.",
                "Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.",
                "Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.",
                "PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.",
                "All live demonstration kiosks will run completely offline on-device without showroom Wi-Fi dependencies.",
                "Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.",
                "For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.",
                "Claire will coordinate French, German, and Italian showroom printed placards before Monday morning.",
                "Final readiness sign-off across Paris, Milan, and Zurich teams takes place Monday at 9:30 AM CET.",
            ],
            detailTransLines: [
                "صباح الخير جميعًا — نعتمد إطلاق المجموعة الأوروبية في باريس وميلانو يوم ١٨ نوفمبر.",
                "اجتازت تجهيزات العرض في حي ماريه الفحص الليلي وتصل صباح الثلاثاء.",
                "يراجع لوكاس نماذج التغليف النهائية المعتمدة من FSC وسيوزعها ظهر الجمعة.",
                "أكد فريق العلاقات العامة حضور ٤٢ محررًا لمعاينة العرض الصوتي يوم الخميس.",
                "ستعمل جميع منصات العرض على الجهاز دون اتصال وبلا اعتماد على شبكة Wi-Fi.",
                "يرجى إبقاء تكلفة تجهيزات الربع الرابع ضمن السقف المعتمد البالغ ١٨٠٬٠٠٠ يورو.",
                "لشحنات ميلانو، نخصص مهلة ٤٨ ساعة للتخليص الجمركي قبل التجهيز.",
                "ستنسق كلير اللوحات المطبوعة بالفرنسية والألمانية والإيطالية قبل صباح الاثنين.",
                "الاجتماع النهائي للاعتماد بين باريس وميلانو وزيورخ سيكون الاثنين ٩:٣٠ صباحًا.",
            ],
            archiveItems: [
                ArchiveItemSpec(title: "اجتماع الإطلاق الأوروبي — باريس وميلانو", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 2324, isFlagged: true, hasAudio: true, offsetFromStartOfToday: 3000),
                ArchiveItemSpec(title: "مراجعة التصميم مع فريق طوكيو", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1458, isFlagged: true, hasAudio: false, offsetFromStartOfToday: 1800),
                ArchiveItemSpec(title: "اختبار الصوتيات في صالة ماريه", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 942, isFlagged: false, hasAudio: true, offsetFromStartOfToday: 600),
                ArchiveItemSpec(title: "لجنة ميزانية التجزئة للربع الرابع", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3180, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -18000),
                ArchiveItemSpec(title: "موجز الجمارك والخدمات اللوجستية — ميلانو", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .openAICompatible, duration: 1685, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -28800),
                ArchiveItemSpec(title: "مكالمة مورد التغليف المستدام FSC", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1920, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -43200),
                ArchiveItemSpec(title: "مراجعة قائمة الصحافة والحظر الإعلامي", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1110, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -57600),
                ArchiveItemSpec(title: "الكلمة الرئيسية لشركاء زيورخ", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3260, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -115200),
                ArchiveItemSpec(title: "قياس زمن استجابة النسخ المحلي", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1540, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -198000),
                ArchiveItemSpec(title: "نقد التصميم الصناعي — استوديو ٤", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .apple, duration: 2745, isFlagged: false, hasAudio: true, offsetFromStartOfToday: -284400),
                ArchiveItemSpec(title: "حوار العمارة والصوتيات في باريس", origin: .imported, audioSource: .systemAudio, asrEngine: .apple, translatorEngine: .hyMT, duration: 2520, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -370800),
            ]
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
            meetOrigLines: sharedMeetOrig,
            meetTransLines: [
                "パリとミラノの欧州フラッグシップ発売を 11 月 18 日午前 10 時に確定します。",
                "マレ地区ポップアップ用の展示什器は倉庫検品を通過し、火曜朝に到着予定です。",
                "ルーカスが金曜正午までに FSC 認証パッケージの最終見本を共有します。",
                "広報より木曜の非公開プレスプレビューに主要誌エディター 42 名の参加が確認済みです。",
                "音響エンジニアが月曜の開場前にオフライン体験端末のキャリブレーションを完了します。",
                "第 4 四半期の欧州店舗制作費は承認済み上限 180,000 ユーロ以内に厳守してください。",
                "ミラノ向け貨物は店舗展開に遅れないよう 48 時間の通関バッファを確保します。",
            ],
            meetQAs: [
                (
                    q: "主要な決定事項・担当者・スケジュールを要約して",
                    a: "• **発売日確定**：パリ＆ミラノ欧州展開 **11 月 18 日 10:00** に決定\n• **マレ地区什器**：検品完了済み、**火曜朝** 搬入\n• **パッケージ最終承認**：ルーカスが **金曜正午** に FSC 見本提出\n• **プレスプレビュー**：木曜に **42 名のエディター** が来場予定\n• **予算上限**：Q4 欧州予算は **180,000€** 以内を厳守"
                ),
                (
                    q: "想定されるリスクと対策ポイントを整理して",
                    a: "• **ミラノ通関**：店頭納品前に **48 時間の予備日程** を設定。\n• **オフライン機調整**：月曜開場前の **日曜夜** に完全オフライン環境での音響テストを実施。"
                ),
                (
                    q: "チーム共有用の簡潔なまとめ文を作成して",
                    a: "欧州ローンチは **11 月 18 日** で確定。マレ什器は **火曜朝** 着、パッケージ見本は **金曜正午**、木曜は **42 名のプレス対応** です。予算上限 **18 万ユーロ** と **ミラノ通関 48h バッファ** を順守しましょう。"
                ),
            ],
            visionQAs: [
                (
                    q: "このフランス語メニューを翻訳し、スープとタルトの合計金額を教えて",
                    a: "**本日のカフェメニュー（仏 → 日）**\n• **オニオングラタンスープ** — *グリュイエールチーズ乗せ* — **9,00€**\n• **バタークロワッサン** — *AOP 発酵バター使用* — **3,50€**\n• **タルト・タタン** — *キャラメリゼした温かいりんごタルト* — **7,50€**\n• **カフェ・クレーム** — *ダブルエスプレッソ＋スチームミルク* — **4,50€**\n\n**スープ＋タルト・タタン合計：16,50€**"
                ),
                (
                    q: "お肉を使わないメニューとおすすめのペアリングは？",
                    a: "• **ベジタリアン向け**：**バタークロワッサン** と **タルト・タタン**。\n• **おすすめの組み合わせ**：温かいタルト・タタンの甘みに、ほろ苦い **カフェ・クレーム (4,50€)** がよく合います。"
                ),
                (
                    q: "フランス語で注文とお会計をする自然なフレーズを教えて",
                    a: "• **注文**：*« Bonjour, je voudrais une soupe à l'oignon et une tarte Tatin, s'il vous plaît. »*\n• **お会計**：*« L'addition, s'il vous plaît — c'était délicieux ! »*"
                ),
            ],
            detailOrigLines: [
                "Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.",
                "Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.",
                "Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.",
                "PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.",
                "All live demonstration kiosks will run completely offline on-device without showroom Wi-Fi dependencies.",
                "Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.",
                "For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.",
                "Claire will coordinate French, German, and Italian showroom printed placards before Monday morning.",
                "Final readiness sign-off across Paris, Milan, and Zurich teams takes place Monday at 9:30 AM CET.",
            ],
            detailTransLines: [
                "おはようございます。11 月 18 日のパリ＆ミラノ欧州フラッグシップ発売を確定しましょう。",
                "マレ地区ポップアップの展示什器は倉庫検品を終え、火曜朝に到着します。",
                "ルーカスが金曜正午までに FSC 認証パッケージの最終見本を回覧します。",
                "木曜の非公開音響プレビューには主要デザイン・テック誌 42 名が参加予定です。",
                "展示デモ機はすべてショールーム Wi-Fi 不要の完全オフライン端末として稼働します。",
                "第 4 四半期の欧州制作費は承認上限 180,000 ユーロ内に厳格に抑えてください。",
                "ミラノ便は店頭展開に先立ち 48 時間の通関バッファを確保します。",
                "クレアが月曜朝までに仏・独・伊 3 言語の展示プレートを統括します。",
                "パリ・ミラノ・チューリッヒの最終承認会議は月曜 9:30 CET に実施します。",
            ],
            archiveItems: [
                ArchiveItemSpec(title: "欧州ローンチ定例会・パリ＆ミラノ", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 2324, isFlagged: true, hasAudio: true, offsetFromStartOfToday: 3000),
                ArchiveItemSpec(title: "東京デザインシステム確認会", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1458, isFlagged: true, hasAudio: false, offsetFromStartOfToday: 1800),
                ArchiveItemSpec(title: "マレ地区ショールーム音響チェック", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 942, isFlagged: false, hasAudio: true, offsetFromStartOfToday: 600),
                ArchiveItemSpec(title: "Q4 欧州リテール予算審議会", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3180, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -18000),
                ArchiveItemSpec(title: "ミラノ通関・物流ブリーフィング", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .openAICompatible, duration: 1685, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -28800),
                ArchiveItemSpec(title: "FSC 環境パッケージ取引先ミーティング", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1920, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -43200),
                ArchiveItemSpec(title: "プレス内覧会 招待リスト最終確認", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1110, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -57600),
                ArchiveItemSpec(title: "チューリッヒ販売パートナー基調講演", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3260, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -115200),
                ArchiveItemSpec(title: "オンデバイス音声認識レイテンシ検証", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1540, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -198000),
                ArchiveItemSpec(title: "第 4 スタジオ インダストリアルデザイン講評", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .apple, duration: 2745, isFlagged: false, hasAudio: true, offsetFromStartOfToday: -284400),
                ArchiveItemSpec(title: "パリ 建築と音響デザイン対談", origin: .imported, audioSource: .systemAudio, asrEngine: .apple, translatorEngine: .hyMT, duration: 2520, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -370800),
            ]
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
            meetOrigLines: sharedMeetOrig,
            meetTransLines: [
                "파리와 밀라노 유럽 플래그십 출시일을 11월 18일 오전 10시로 최종 확정합니다.",
                "마레 지구 팝업 전시 집기는 창고 검수를 통과해 화요일 오전에 도착합니다.",
                "루카스가 금요일 정오까지 최종 FSC 인증 친환경 패키징 샘플을 공유할 예정입니다.",
                "홍보팀이 목요일 비공개 쇼룸 프리뷰에 주요 디자인·테크 에디터 42명을 확정했습니다.",
                "음향 엔지니어가 월요일 오픈 전 모든 오프라인 데모 기기 보정을 마무리합니다.",
                "4분기 유럽 리테일 제작 비용은 승인 한도 180,000유로 이내로 엄격히 관리해야 합니다.",
                "밀라노 매장 적기 입고가 지연되지 않도록 통관 48시간 여유를 반드시 확보하세요.",
            ],
            meetQAs: [
                (
                    q: "핵심 결정 사항, 담당자 및 일정을 요약해 줘",
                    a: "• **출시 확정:** 파리·밀라노 유럽 론칭 **11월 18일 10:00**\n• **마레 팝업:** 매장 전시 집기 **화요일 오전** 도착\n• **패키징 마감:** 루카스가 **금요일 정오**까지 FSC 최종 샘플 전달\n• **프레스 프리뷰:** 목요일 비공개 세션 **에디터 42명** 참석 확정\n• **예산 상한:** Q4 유럽 예산 **180,000€** 이내 엄수"
                ),
                (
                    q: "주요 운영 리스크와 대응 방안을 정리해 줘",
                    a: "• **밀라노 통관 버퍼:** 매장 배정 전 **48시간 여유 일정** 확보 필요.\n• **오프라인 데모 검증:** 월요일 개장 전 **일요일 저녁** 완전 오프라인 환경 사전 테스트 진행."
                ),
                (
                    q: "팀 공유용 짧은 요약 메시지를 작성해 줘",
                    a: "유럽 론칭일이 **11월 18일**로 확정되었습니다. 마레 집기는 **화요일 오전** 도착, 루카스 FSC 패키징 **금요일 정오** 마감, 목요일 **프레스 42명** 방문 예정입니다. **18만 유로** 예산과 **밀라노 통관 48시간** 버퍼를 꼭 지켜 주세요."
                ),
            ],
            visionQAs: [
                (
                    q: "이 프랑스어 메뉴를 번역하고 양파 수프 + 타르트 타탱 합계를 알려줘",
                    a: "**오늘의 카페 메뉴 (프랑스어 → 한국어)**\n• **양파 수프** — *그뤼예르 치즈 바게트 토스트 곁들임* — **9,00€**\n• **버터 크루아상** — *샤랑트-푸아투 AOP 발효 버터* — **3,50€**\n• **타르트 타탱** — *따뜻한 캐러멜 사과 타르트* — **7,50€**\n• **카페 크렘** — *더블 에스프레소와 스팀 밀크* — **4,50€**\n\n**양파 수프 + 타르트 타탱 합계: 16,50€**"
                ),
                (
                    q: "채식 메뉴 선택지와 잘 어울리는 음료를 추천해 줘",
                    a: "• **채식 가능:** **버터 크루아상**, **타르트 타탱**.\n• **추천 페어링:** 따뜻한 타르트 타탱의 달콤함에 부드러운 **카페 크렘 (4,50€)** 이 잘 어울립니다."
                ),
                (
                    q: "프랑스어로 자연스럽게 주문하고 계산하는 표현 두 가지만 알려줘",
                    a: "• **주문하기:** *« Bonjour, je voudrais une soupe à l'oignon et une tarte Tatin, s'il vous plaît. »*\n• **계산 요청:** *« L'addition, s'il vous plaît — c'était délicieux ! »*"
                ),
            ],
            detailOrigLines: [
                "Good morning everyone — let's lock the European flagship launch across Paris and Milan for November 18.",
                "Display fixtures for our Le Marais pop-up cleared warehouse inspection overnight and arrive Tuesday morning.",
                "Lucas is reviewing final FSC-certified acoustic packaging proofs and will circulate samples by Friday noon.",
                "PR confirmed 42 Tier-1 design and tech editors for Thursday's private showroom acoustic preview.",
                "All live demonstration kiosks will run completely offline on-device without showroom Wi-Fi dependencies.",
                "Please hold Q4 European pop-up fabrication strictly inside the €180,000 approved cap.",
                "For Milan deliveries, reserve a 48-hour customs clearance buffer ahead of retail staging.",
                "Claire will coordinate French, German, and Italian showroom printed placards before Monday morning.",
                "Final readiness sign-off across Paris, Milan, and Zurich teams takes place Monday at 9:30 AM CET.",
            ],
            detailTransLines: [
                "모두 안녕하세요. 파리와 밀라노 유럽 플래그십 출시일을 11월 18일로 확정합시다.",
                "마레 지구 팝업 집기는 야간 검수를 마치고 화요일 오전 현장에 도착합니다.",
                "루카스가 금요일 정오까지 FSC 인증 음향 패키징 최종 샘플을 공유할 예정입니다.",
                "목요일 비공개 쇼룸 음향 프리뷰에 디자인·테크 매체 에디터 42명이 확정되었습니다.",
                "모든 현장 데모 기기는 쇼룸 Wi-Fi 없이 완전한 온디바이스 오프라인으로 구동됩니다.",
                "4분기 유럽 팝업 제작 비용은 승인된 상한선인 180,000유로 이내로 유지해 주세요.",
                "밀라노 물량은 매장 진열 전에 48시간 통관 여유 기간을 확보하겠습니다.",
                "클레어가 월요일 오전 전까지 불어·독어·이탈리아어 3개 국어 안내 카드를 준비합니다.",
                "파리·밀라노·취리히 최종 점검 회의는 월요일 오전 9시 30분(CET)에 열립니다.",
            ],
            archiveItems: [
                ArchiveItemSpec(title: "유럽 론칭 싱크 · 파리 & 밀라노", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 2324, isFlagged: true, hasAudio: true, offsetFromStartOfToday: 3000),
                ArchiveItemSpec(title: "도쿄 디자인 시스템 리뷰", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1458, isFlagged: true, hasAudio: false, offsetFromStartOfToday: 1800),
                ArchiveItemSpec(title: "마레 쇼룸 음향 환경 점검", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 942, isFlagged: false, hasAudio: true, offsetFromStartOfToday: 600),
                ArchiveItemSpec(title: "Q4 유럽 리테일 예산 위원회", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3180, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -18000),
                ArchiveItemSpec(title: "밀라노 통관 및 물류 브리핑", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .openAICompatible, duration: 1685, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -28800),
                ArchiveItemSpec(title: "FSC 친환경 패키징 공급사 미팅", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1920, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -43200),
                ArchiveItemSpec(title: "목요일 프레스 프리뷰 명단 점검", origin: .live, audioSource: .microphone, asrEngine: .apple, translatorEngine: .apple, duration: 1110, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -57600),
                ArchiveItemSpec(title: "취리히 리테일 파트너 키노트", origin: .imported, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 3260, isFlagged: true, hasAudio: true, offsetFromStartOfToday: -115200),
                ArchiveItemSpec(title: "온디바이스 음성 인식 지연 벤치마크", origin: .live, audioSource: .systemAudio, asrEngine: .nemotron, translatorEngine: .hyMT, duration: 1540, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -198000),
                ArchiveItemSpec(title: "스튜디오 4 산업 디자인 크리틱", origin: .live, audioSource: .microphone, asrEngine: .nemotron, translatorEngine: .apple, duration: 2745, isFlagged: false, hasAudio: true, offsetFromStartOfToday: -284400),
                ArchiveItemSpec(title: "파리 건축과 음향 디자인 대담", origin: .imported, audioSource: .systemAudio, asrEngine: .apple, translatorEngine: .hyMT, duration: 2520, isFlagged: false, hasAudio: false, offsetFromStartOfToday: -370800),
            ]
        ),
    ]

    private static func appLanguage(for code: String) -> AppLanguage {
        AppLanguage.allCases.first { $0 != .system && $0.localeIdentifier == code } ?? .en
    }

    // MARK: - JSON scenarios (pushed to tmp/Scenarios/<code>.json before capture; never bundled)

    private struct ScenarioJSON: Decodable {
        struct QA: Decodable { let q: String; let a: String }
        let targetLang: String
        let cinemaTrans: [String]
        let splitTrans: [String]
        let islandTrans: String
        let meetTrans: [String]
        let meetQAs: [QA]
        let visionQAs: [QA]
        let detailTrans: [String]
        let archiveTitles: [String]
    }

    /// Built-in scenario, or one built from tmp/Scenarios/<code>.json on the zh-Hans template
    /// (English source → target language; archive metadata reused).
    private static func scenario(for code: String) -> ScenarioCopy? {
        if let builtIn = scenarios[code] { return builtIn }
        guard let template = scenarios["zh-Hans"] else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Scenarios/\(code).json")
        guard let data = try? Data(contentsOf: url),
              let j = try? JSONDecoder().decode(ScenarioJSON.self, from: data),
              j.cinemaTrans.count >= 2, j.splitTrans.count >= 2, j.meetTrans.count >= 7,
              j.detailTrans.count >= 9, j.archiveTitles.count >= template.archiveItems.count
        else { return nil }
        if j.cinemaTrans.count > 2, let english = cinemaMoreLines["zh-Hans"]?.orig {
            jsonCinemaMore[code] = (orig: english, trans: Array(j.cinemaTrans.dropFirst(2)))
        }
        let items = template.archiveItems.enumerated().map { idx, item in
            ArchiveItemSpec(title: j.archiveTitles[idx], origin: item.origin, audioSource: item.audioSource,
                            asrEngine: item.asrEngine, translatorEngine: item.translatorEngine, duration: item.duration,
                            isFlagged: item.isFlagged, hasAudio: item.hasAudio, offsetFromStartOfToday: item.offsetFromStartOfToday)
        }
        return ScenarioCopy(
            speechLocale: template.speechLocale,
            targetLang: j.targetLang,
            cinemaOrig1: template.cinemaOrig1, cinemaOrig2: template.cinemaOrig2,
            cinemaTrans1: j.cinemaTrans[0], cinemaTrans2: j.cinemaTrans[1],
            splitOrig1: template.splitOrig1, splitOrig2: template.splitOrig2,
            splitTrans1: j.splitTrans[0], splitTrans2: j.splitTrans[1],
            islandTrans: j.islandTrans,
            meetOrigLines: template.meetOrigLines,
            meetTransLines: Array(j.meetTrans.prefix(7)),
            meetQAs: j.meetQAs.map { (q: $0.q, a: $0.a) },
            visionQAs: j.visionQAs.map { (q: $0.q, a: $0.a) },
            detailOrigLines: template.detailOrigLines,
            detailTransLines: Array(j.detailTrans.prefix(9)),
            archiveItems: items
        )
    }

    /// Extra Cinema lines for JSON scenarios, keyed by code.
    private static var jsonCinemaMore: [String: (orig: [String], trans: [String])] = [:]

    private static func captureAll(session: TranslateSession, setTab: @escaping (AppTab) -> Void) async {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let deviceFolder = isPad ? "iPad" : "iPhone"
        let outBase = FileManager.default.temporaryDirectory
            .appendingPathComponent("Screenshots/\(deviceFolder)", isDirectory: true)
        try? FileManager.default.removeItem(at: outBase)
        try? FileManager.default.createDirectory(at: outBase, withIntermediateDirectories: true)

        // Marketing screenshots are always light mode, regardless of the device's appearance.
        if let window = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first {
            window.overrideUserInterfaceStyle = .light
        }

        // `--debug-record-playback <t>`: open the newest record with audio, capture the window while it plays.
        if ProcessInfo.processInfo.arguments.contains("--debug-record-playback") {
            let recs = ((try? session.store.listRecords()) ?? [])
                .filter { $0.hasAudio && FileManager.default.fileExists(atPath: session.store.audioURL(for: $0).path) }
                .sorted { $0.start > $1.start }
            guard let rec = recs.first else { print("NO_AUDIO_RECORD"); return }
            setTab(.history)
            try? await Task.sleep(for: .milliseconds(400))
            ScreenshotCaptureDriver.shared.pushedRecord = rec
            for k in 0..<4 {
                try? await Task.sleep(for: .seconds(k == 0 ? 2 : 4))
                await captureLiveWindow(to: outBase.appendingPathComponent("playback_\(k).png"))
            }
            print("SCREENSHOT_CAPTURE_DONE")
            return
        }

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

        var langs: [String] = ["en", "zh-Hans", "fr", "ar", "ja", "ko"]
        // `--capture-langs en,zh-Hans` limits the run; `--capture-review` adds Live home/captions shots for design review.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--capture-langs"), i + 1 < args.count {
            langs = args[i + 1].split(separator: ",").map(String.init)
        }
        let includeReview = args.contains("--capture-review")
        // `--capture-only offline_meeting,vision_chat`: re-capture just these iPhone/iPad shots.
        let onlyShots: Set<String>? = args.firstIndex(of: "--capture-only").flatMap { i in
            i + 1 < args.count ? Set(args[i + 1].split(separator: ",").map(String.init)) : nil
        }
        func want(_ name: String) -> Bool { onlyShots?.contains(name) ?? true }
        // `--capture-rtl-theme`: blue theme, open AI Models, switch to Arabic and back, capture each state.
        if args.contains("--capture-rtl-theme") {
            let dir = outBase.appendingPathComponent("rtl-theme", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var s = Settings()
            s.appTheme = .blue
            s.uiLanguage = .en
            session.applyScreenshotDemo(ScreenshotDemoState(settings: s, isRecording: false))
            for (idx, lang) in [AppLanguage.en, .ar, .en].enumerated() {
                ScreenshotCaptureDriver.shared.showLLMSettings = false
                session.settings.uiLanguage = lang
                try? await Task.sleep(for: .milliseconds(900))
                setTab(.settings)
                try? await Task.sleep(for: .milliseconds(500))
                ScreenshotCaptureDriver.shared.showLLMSettings = true
                try? await Task.sleep(for: .milliseconds(900))
                await captureLiveWindow(to: dir.appendingPathComponent("\(idx + 1)_\(lang.rawValue).png"))
            }
            return
        }
        // `--capture-pack-rows`: Live Settings with an Apple language pack that's likely missing.
        if args.contains("--capture-pack-rows") {
            guard let window = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.windows.first else { return }
            var s = Settings()
            s.uiLanguage = .zh
            s.asrEngine = .apple
            s.speechLocale = "ru-RU"
            s.translatorCategory = .apple
            s.targetLanguage = "ja"
            session.applyScreenshotDemo(ScreenshotDemoState(settings: s, isRecording: false))
            let dir = outBase.appendingPathComponent("packs", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for idx in 0..<2 {
                await snapshot(view: LiveQuickConfigSheet(session: session), size: window.bounds.size,
                               safeArea: window.safeAreaInsets, sizeClass: .compact, lang: .zh,
                               to: dir.appendingPathComponent("live_settings_\(idx).png"))
                try? await Task.sleep(for: .seconds(2))
            }
            return
        }
        // `--capture-intro-shots`: light-mode English screenshots used inside the onboarding pages.
        if args.contains("--capture-intro-shots") {
            await captureIntroShots(session: session, setTab: setTab, outBase: outBase)
            return
        }
        // `--capture-onboarding`: render every onboarding step (first language of --capture-langs).
        if args.contains("--capture-onboarding") {
            await captureOnboarding(lang: langs.first ?? "zh-Hans", session: session, outBase: outBase)
            return
        }
        // `--capture-themes green,blue,gold`: only capture Live/Settings review shots per theme.
        if let i = args.firstIndex(of: "--capture-themes"), i + 1 < args.count {
            let themes = args[i + 1].split(separator: ",").compactMap { AppTheme(rawValue: String($0)) }
            await captureThemes(themes, langs: langs, session: session, setTab: setTab, outBase: outBase)
            return
        }
        var prevRTL = session.lang.isRTL
        for code in langs {
            guard let sc = scenario(for: code) else { print("NO_SCENARIO \(code)"); continue }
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

            if includeReview {
                ScreenshotCaptureDriver.shared.pushedRecord = nil
                var idle = Settings()
                idle.uiLanguage = appLang
                idle.asrEngine = .nemotron
                idle.audioSource = .systemAudio
                idle.translatorCategory = .ai
                idle.aiTranslationBackend = .localHyMT
                idle.speechLocale = sc.speechLocale
                idle.targetLanguage = sc.targetLang
                session.applyScreenshotDemo(ScreenshotDemoState(settings: idle, isRecording: false))
                setTab(.live)
                await captureLiveWindow(to: langDir.appendingPathComponent("review_live_idle.png"))

                configureMeetingAssistant(session: session, lang: appLang, sc: sc)
                setTab(.live)
                await captureLiveWindow(to: langDir.appendingPathComponent("review_live_captions.png"))

                session.applyScreenshotDemo(ScreenshotDemoState(settings: idle, isRecording: false))
                setTab(.assistant)
                await captureLiveWindow(to: langDir.appendingPathComponent("review_ai_idle.png"))

                var textMode = idle
                textMode.liveViewMode = .translate
                session.applyScreenshotDemo(ScreenshotDemoState(settings: textMode, isRecording: false))
                session.applyScreenshotTextDemo(input: sc.meetOrigLines.prefix(2).joined(separator: " "),
                                                output: sc.meetTransLines.prefix(2).joined(separator: " "))
                setTab(.live)
                await captureLiveWindow(to: langDir.appendingPathComponent("review_text_translate.png"))
            }

            if isPad {
                if useLivePadWindow {
                    // 1. Cinema Living Room (real fullScreenCover in live landscape iPad window)
                    configureCinema(session: session, lang: appLang, sc: sc, fontSize: 44, elapsed: 1450, extended: true)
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

                    if includeReview {
                        // Navigation check: open a record, then pick another sidebar tab.
                        let recs = configureArchive(session: session, lang: appLang, sc: sc)
                        ScreenshotCaptureDriver.shared.padPushRecord = recs[0]
                        try? await Task.sleep(for: .milliseconds(600))
                        await captureLiveWindow(to: langDir.appendingPathComponent("review_pad_record_detail.png"))
                        setTab(.settings)
                        try? await Task.sleep(for: .milliseconds(500))
                        await captureLiveWindow(to: langDir.appendingPathComponent("review_pad_after_tab_switch.png"))
                        ScreenshotCaptureDriver.shared.padPushRecord = nil
                    }
                } else {
                    // Fallback when physical iPad is locked in portrait (zero manual safeArea to avoid double-insets)
                    // 1. Cinema Living Room (1366 x 1024 landscape iPad)
                    configureCinema(session: session, lang: appLang, sc: sc, fontSize: 44, elapsed: 1450, extended: true)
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
                if want("cinema_landscape") {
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
                }

                if want("dynamic_island") {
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
                }

                if want("offline_meeting") {
                // 3. Offline Meeting AI (real live portrait iPhone window)
                ScreenshotCaptureDriver.shared.pushedRecord = nil
                setTab(.assistant)
                configureMeetingAssistant(session: session, lang: appLang, sc: sc)
                await captureLiveWindow(to: langDir.appendingPathComponent("offline_meeting.png"))
                }

                if want("vision_chat") {
                // 4. Local Vision OCR Chat (real live portrait iPhone window)
                setTab(.assistant)
                configureVisionChat(session: session, lang: appLang, sc: sc, visionData: visionData)
                await captureLiveWindow(to: langDir.appendingPathComponent("vision_chat.png"))
                }

                if want("settings_models") {
                // 5. Settings Local Models (real live portrait iPhone window)
                setTab(.settings)
                configureSettingsModels(session: session, lang: appLang, sc: sc)
                await captureLiveWindow(to: langDir.appendingPathComponent("settings_models.png"))
                }

                if want("archive_detail") {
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
        }
        print("SCREENSHOT_CAPTURE_DONE")
    }

    private static func captureIntroShots(session: TranslateSession, setTab: @escaping (AppTab) -> Void, outBase: URL) async {
        guard let sc = scenarios["en"],
              let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else { return }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let dir = outBase.appendingPathComponent("intro-en", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        window.overrideUserInterfaceStyle = .light

        // Cinema in its light (black-on-white) style so the intro page isn't a black rectangle.
        configureCinema(session: session, lang: .en, sc: sc, fontSize: isPad ? 38 : 28, elapsed: 768)
        session.settings.cinemaDarkTheme = false
        await snapshot(
            view: CinemaSubtitleView(session: session, onStartRequested: {}),
            size: isPad ? CGSize(width: 1366, height: 1024) : CGSize(width: 932, height: 430),
            safeArea: isPad ? .zero : UIEdgeInsets(top: 12, left: 54, bottom: 20, right: 54),
            sizeClass: isPad ? .regular : .compact,
            lang: .en,
            to: dir.appendingPathComponent("cinema.png")
        )

        configureMeetingAssistant(session: session, lang: .en, sc: sc)
        setTab(.assistant)
        try? await Task.sleep(for: .milliseconds(500))
        await captureLiveWindow(to: dir.appendingPathComponent("meeting.png"))
    }

    private static func captureOnboarding(lang code: String, session: TranslateSession, outBase: URL) async {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else { return }
        let appLang = appLanguage(for: code)
        let dir = outBase.appendingPathComponent("onboarding-\(code)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var s = Settings()
        s.uiLanguage = appLang
        s.asrEngine = .apple
        s.speechLocale = "en-US"
        s.translatorCategory = .apple
        s.targetLanguage = code == "en" ? "zh-Hans" : code
        session.applyScreenshotDemo(ScreenshotDemoState(settings: s, isRecording: false))
        for step in OnboardingView.Step.allCases {
            await snapshot(
                view: OnboardingView(session: session, onFinish: {}, initialStep: step),
                size: window.bounds.size,
                safeArea: window.safeAreaInsets,
                sizeClass: UIDevice.current.userInterfaceIdiom == .pad ? .regular : .compact,
                lang: appLang,
                to: dir.appendingPathComponent(String(format: "%02d_step.png", step.rawValue + 1))
            )
            if step == .models {
                // The Apple-support check is async; give it a moment and capture again.
                try? await Task.sleep(for: .seconds(1.5))
                await snapshot(
                    view: OnboardingView(session: session, onFinish: {}, initialStep: step),
                    size: window.bounds.size,
                    safeArea: window.safeAreaInsets,
                    sizeClass: UIDevice.current.userInterfaceIdiom == .pad ? .regular : .compact,
                    lang: appLang,
                    to: dir.appendingPathComponent("02_step_late.png")
                )
                // "Other" speech language: Nemotron + Hy-MT3 become required.
                session.settings.speechLocale = "auto"
                await snapshot(
                    view: OnboardingView(session: session, onFinish: {}, initialStep: step),
                    size: window.bounds.size,
                    safeArea: window.safeAreaInsets,
                    sizeClass: UIDevice.current.userInterfaceIdiom == .pad ? .regular : .compact,
                    lang: appLang,
                    to: dir.appendingPathComponent("02_step_other.png")
                )
                session.settings.speechLocale = "en-US"
            }
        }
    }

    private static func captureThemes(_ themes: [AppTheme], langs: [String], session: TranslateSession,
                                      setTab: @escaping (AppTab) -> Void, outBase: URL) async {
        guard let code = langs.first, let sc = scenario(for: code) else { return }
        let appLang = appLanguage(for: code)
        for theme in themes {
            let dir = outBase.appendingPathComponent("theme-\(theme.rawValue)", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var idle = Settings()
            idle.uiLanguage = appLang
            idle.appTheme = theme
            idle.asrEngine = .apple
            idle.audioSource = .systemAudio
            idle.translatorCategory = .ai
            idle.aiTranslationBackend = .localHyMT
            idle.speechLocale = sc.speechLocale
            idle.targetLanguage = sc.targetLang
            session.applyScreenshotDemo(ScreenshotDemoState(settings: idle, isRecording: false))
            setTab(.live)
            try? await Task.sleep(for: .milliseconds(600))
            await captureLiveWindow(to: dir.appendingPathComponent("live_idle.png"))

            configureMeetingAssistant(session: session, lang: appLang, sc: sc)
            session.settings.appTheme = theme
            setTab(.live)
            try? await Task.sleep(for: .milliseconds(400))
            await captureLiveWindow(to: dir.appendingPathComponent("live_captions.png"))

            configureSettingsModels(session: session, lang: appLang, sc: sc)
            session.settings.appTheme = theme
            setTab(.settings)
            try? await Task.sleep(for: .milliseconds(400))
            await captureLiveWindow(to: dir.appendingPathComponent("settings.png"))
        }
    }

    /// Extra lines that continue the Cinema dialogue, so large canvases (iPad) are filled.
    /// Keyed by scenario code: (original, translation).
    private static let cinemaMoreLines: [String: (orig: [String], trans: [String])] = [
        "zh-Hans": (
            orig: [
                "The tide is coming in, and the lighthouse just switched on.",
                "Let's stay until the last boat leaves the harbor.",
                "I'll remember this evening for a very long time.",
                "Next autumn, we'll come back here again.",
            ],
            trans: [
                "潮水正在上涨，灯塔也刚刚亮了起来。",
                "我们待到最后一班船离开港口再走吧。",
                "这个傍晚，我会记很久很久。",
                "明年秋天，我们再一起回到这里。",
            ]
        ),
        "fr": (
            orig: [
                "The tide is coming in, and the lighthouse just switched on.",
                "Let's stay until the last boat leaves the harbor.",
                "I'll remember this evening for a very long time.",
                "Next autumn, we'll come back here again.",
            ],
            trans: [
                "La marée monte, et le phare vient de s'allumer.",
                "Restons jusqu'à ce que le dernier bateau quitte le port.",
                "Je me souviendrai de cette soirée très longtemps.",
                "L'automne prochain, on reviendra ici.",
            ]
        ),
        "ar": (
            orig: [
                "The tide is coming in, and the lighthouse just switched on.",
                "Let's stay until the last boat leaves the harbor.",
                "I'll remember this evening for a very long time.",
                "Next autumn, we'll come back here again.",
            ],
            trans: [
                "المدّ يرتفع، وقد أُضيءَ المنار للتوّ.",
                "لنبقَ حتى يغادر آخر قارب الميناء.",
                "سأتذكّر هذا المساء لوقت طويل جدًا.",
                "في الخريف القادم، سنعود إلى هنا مجددًا.",
            ]
        ),
        "ja": (
            orig: [
                "The tide is coming in, and the lighthouse just switched on.",
                "Let's stay until the last boat leaves the harbor.",
                "I'll remember this evening for a very long time.",
                "Next autumn, we'll come back here again.",
            ],
            trans: [
                "潮が満ちてきて、灯台にも明かりがともった。",
                "最後の船が港を出るまで、ここにいよう。",
                "今日の夕暮れは、きっとずっと忘れない。",
                "来年の秋も、またここへ来よう。",
            ]
        ),
        "ko": (
            orig: [
                "The tide is coming in, and the lighthouse just switched on.",
                "Let's stay until the last boat leaves the harbor.",
                "I'll remember this evening for a very long time.",
                "Next autumn, we'll come back here again.",
            ],
            trans: [
                "물이 차오르고, 등대에도 막 불이 켜졌어.",
                "마지막 배가 항구를 떠날 때까지 여기 있자.",
                "오늘 저녁은 아주 오래 기억할 거야.",
                "내년 가을에도 우리 다시 여기 오자.",
            ]
        ),
        "en": (
            orig: [
                "La marée monte, et le phare vient de s'allumer.",
                "Restons jusqu'à ce que le dernier bateau quitte le port.",
                "Je me souviendrai de cette soirée très longtemps.",
                "L'automne prochain, on reviendra encore ici.",
            ],
            trans: [
                "The tide is coming in, and the lighthouse just switched on.",
                "Let's stay until the last boat leaves the harbor.",
                "I'll remember this evening for a very long time.",
                "Next autumn, we'll come back here again.",
            ]
        ),
    ]

    private static func configureCinema(session: TranslateSession, lang: AppLanguage, sc: ScenarioCopy, fontSize: Double, elapsed: Double, extended: Bool = false) {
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
            lines: cinemaLines(sc, extended: extended, translation: false),
            translations: cinemaLines(sc, extended: extended, translation: true)
        ))
    }

    private static func cinemaLines(_ sc: ScenarioCopy, extended: Bool, translation: Bool) -> [Line] {
        var texts = translation ? [sc.cinemaTrans1, sc.cinemaTrans2] : [sc.cinemaOrig1, sc.cinemaOrig2]
        if extended {
            let builtInCode = scenarios.first(where: { $0.value.cinemaOrig1 == sc.cinemaOrig1 && $0.value.cinemaTrans1 == sc.cinemaTrans1 })?.key
            let more = builtInCode.flatMap { cinemaMoreLines[$0] } ?? jsonCinemaMore[sc.targetLang]
            if let more { texts += translation ? more.trans : more.orig }
        }
        return texts.enumerated().map { idx, text in Line(time: Double(12 + idx * 6), text: text) }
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
        UserDefaults.standard.set(0.46, forKey: "assistantHorizontalSplitRatio")
        UserDefaults.standard.set(220.0, forKey: "assistantVerticalSplitHeight")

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

        let lines = sc.meetOrigLines.enumerated().map { idx, text in
            Line(time: Double(40 + idx * 14), text: text)
        }
        let trans = sc.meetTransLines.enumerated().map { idx, text in
            Line(time: Double(40 + idx * 14), text: text)
        }
        let replies = sc.meetQAs.map { qa in
            Reply(question: qa.q, answer: qa.a, model: "Qwen3.5-2B")
        }

        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: true,
            elapsedSeconds: 1844,
            loadedLocalModel: .qwen35_2b,
            lines: lines,
            translations: trans,
            replies: replies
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

        let replies = sc.visionQAs.enumerated().map { idx, qa in
            Reply(
                question: qa.q,
                answer: qa.a,
                model: "Qwen3.5-2B",
                hasImageAttachment: idx == 0
            )
        }
        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: false,
            loadedLocalModel: .qwen35_2b,
            replies: replies,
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

        let startOfToday = Calendar.current.startOfDay(for: Date())
        let builtRecords = sc.archiveItems.map { item in
            Record(
                title: item.title,
                start: startOfToday.addingTimeInterval(item.offsetFromStartOfToday),
                duration: item.duration,
                origin: item.origin,
                audioSource: item.audioSource,
                asrEngine: item.asrEngine,
                translatorEngine: item.translatorEngine,
                targetLanguage: sc.targetLang,
                isFlagged: item.isFlagged,
                hasAudio: item.hasAudio
            )
        }

        let baseStart = builtRecords.first?.start ?? Date()
        let demoLines = sc.detailOrigLines.enumerated().map { idx, text in
            let offset = Double(70 + idx * 75)
            return Line(time: offset, text: text, createdAt: baseStart.addingTimeInterval(offset))
        }
        let demoTrans = sc.detailTransLines.enumerated().map { idx, text in
            let offset = Double(70 + idx * 75)
            return Line(time: offset, text: text, createdAt: baseStart.addingTimeInterval(offset))
        }
        let demoReplies = Array(sc.meetQAs.prefix(2)).map { qa in
            Reply(question: qa.q, answer: qa.a, model: "Qwen3.5-2B")
        }

        session.applyScreenshotDemo(ScreenshotDemoState(
            settings: s,
            isRecording: false,
            records: builtRecords,
            detailRecordLines: demoLines,
            detailRecordTranslations: demoTrans,
            detailRecordReplies: demoReplies
        ))
        return builtRecords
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
