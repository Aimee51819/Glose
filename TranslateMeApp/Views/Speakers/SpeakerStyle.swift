import SwiftUI
import TranslateCore

enum SpeakerPalette {
    static let colors: [Color] = [.blue, .orange, .purple, .green, .pink, .teal, .red, .indigo, .brown, .mint, .yellow, .cyan]

    static func color(_ profile: SpeakerProfile?) -> Color {
        guard let profile else { return .secondary }
        return colors[((profile.colorIndex % colors.count) + colors.count) % colors.count]
    }
}

struct SpeakerLabel: View {
    let tag: SpeakerTag?
    let profile: SpeakerProfile?
    let lang: AppLanguage

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(SpeakerPalette.color(profile).opacity(profile == nil ? 0.45 : 1))
                .frame(width: 8, height: 8)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(profile == nil ? Color.secondary : Color.primary)
                .lineLimit(1)
            if tag?.overlapping == true {
                Image(systemName: "person.2.wave.2")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(tr("多人同时说话", en: "People talking at once", in: lang))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        guard let tag else { return tr("识别中…", en: "Identifying…", in: lang) }
        if let profile { return profile.displayName(in: lang) }
        return tag.overlapping ? tr("多人同时说话", en: "Overlap", in: lang) : tr("未知", en: "Unknown", in: lang)
    }
}
