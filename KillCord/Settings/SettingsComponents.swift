import KillCordCore
import PanelKit
import SwiftUI

extension SignalLight {
    var panel: PanelStatus {
        switch self {
        case .go: .go
        case .caution: .caution
        case .stop: .stop
        case .off: .off
        }
    }
}

extension Sequence where Element == ProviderID {
    /// Vendors A to Z by name, ignoring case (so xAI sits under X), then custom and manual connections, which
    /// aren't vendors.
    var alphabetized: [ProviderID] {
        sorted { lhs, rhs in
            let lhsLast = lhs == .custom || lhs == .manual, rhsLast = rhs == .custom || rhs == .manual
            if lhsLast != rhsLast { return rhsLast }
            if lhsLast { return lhs < rhs }
            return lhs.info.name.localizedStandardCompare(rhs.info.name) == .orderedAscending
        }
    }
}

extension ProviderID {
    /// The asset catalog name of the provider's official mark. `docs/third-party-marks.md` gives each source.
    /// Nil for custom and manual connections, which aren't a vendor and draw a symbol instead, and for vendors
    /// with no usable official symbol (Bright Data's logo is a wordmark, ScrapeCreators' a small raster tile),
    /// which draw their first letter.
    var markAssetName: String? {
        switch self {
        case .custom, .manual, .brightdata, .scrapecreators: nil
        // Batch 4 vendors with no usable vector symbol: Telnyx's logo is a wordmark; HeyGen, ZeroBounce and Prospeo
        // publish raster logos only.
        case .telnyx, .heygen, .zerobounce, .prospeo: nil
        // This batch's vendors with no usable one-colour vector: raster only, a wordmark, or colours that carry
        // the shape.
        case .scrapingbee, .kie, .bland, .postmark: nil
        default: "mark-\(rawValue)"
        }
    }

    /// How much larger than the key's mark area to draw the file. OpenAI's file carries its own clear space;
    /// Cloudflare's cloud is so wide that fitting its width alone leaves it too short to read. ElevenLabs' file
    /// is mostly clear space around its two bars, and Apify's and Deepgram's
    /// files have wide clear space.
    var markScale: CGFloat {
        switch self {
        case .openai: 1.45
        case .cloudflare: 1.3
        case .elevenlabs: 2.8
        case .apify: 1.45
        case .deepgram: 1.5
        case .llamacloud: 1.3
        // Plivo's symbol sits in a 2000-unit square with a quarter of it as clear space.
        case .plivo: 1.35
        case .fireworks: 1.3
        default: 1
        }
    }
}

extension ManualPreset {
    /// Presets whose service publishes a usable official symbol. The rest draw their first letter.
    static let marked: Set<String> = ["assemblyai", "cerebras", "cohere", "e2b", "jina", "modal", "pinecone",
                                      "truelist", "twelvelabs", "typesafe", "unstructured", "netlify", "render"]

    /// The asset catalog name of the service's official mark. `docs/third-party-marks.md` gives each source.
    var markAssetName: String? { Self.marked.contains(id) ? "preset-\(id)" : nil }

    /// E2B's small-size file leaves wide clear space around its symbol; Render's logomark fills half its canvas.
    var markScale: CGFloat {
        switch id {
        case "e2b": 1.5
        case "render": 1.8
        default: 1
        }
    }
}

/// The bundle holding the marks: the app, or the test bundle that compiles these views.
private final class MarkBundle {}

/// A provider's official mark on a small brushed key, the same material as PanelKit's tiles.
struct ProviderMark: View {
    let provider: ProviderID
    var size: CGFloat = 22
    /// A manual entry's name, so one named after a preset draws that service's mark or letter.
    var serviceName: String?

    @Environment(\.panelTheme) private var theme

    var body: some View {
        face
            .foregroundStyle(theme.ink)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.24)
                    .fill(LinearGradient(colors: theme.button2, startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: size * 0.24).strokeBorder(theme.button2Edge, lineWidth: 1))
            .accessibilityHidden(true)
    }

    private var preset: ManualPreset? { provider == .manual ? ManualPreset.matching(serviceName) : nil }

    @ViewBuilder
    private var face: some View {
        if let preset, let asset = preset.markAssetName {
            Image(asset, bundle: Bundle(for: MarkBundle.self), label: Text(preset.name))
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.5 * preset.markScale, height: size * 0.5 * preset.markScale)
                .frame(width: size * 0.5, height: size * 0.5)
        } else if let preset {
            letter(preset.name)
        } else if let asset = provider.markAssetName {
            Image(asset, bundle: Bundle(for: MarkBundle.self), label: Text(provider.info.name))
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.5 * provider.markScale, height: size * 0.5 * provider.markScale)
                .frame(width: size * 0.5, height: size * 0.5)
        } else if provider == .custom || provider == .manual {
            Image(systemName: provider == .custom ? "curlybraces" : "pencil.line")
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.5, height: size * 0.5)
        } else {
            // No official mark in the app yet: the name's first letter, never a made-up logo.
            letter(provider.info.name)
        }
    }

    private func letter(_ name: String) -> some View {
        Text(name.prefix(1).uppercased())
            .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            .minimumScaleFactor(0.5)
            .frame(width: size * 0.62, height: size * 0.62)
    }
}

/// A small outlined tag: "Dollar spend", "Hard stop".
struct Chip: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 1))
            .fixedSize()
    }
}

/// The top of a provider's detail: mark, name, status light, capability chip and one line of explanation.
struct ProviderHeader: View {
    let provider: ProviderID
    let title: String
    let status: PanelStatus
    let statusLabel: String
    let chips: [String]
    let message: String
    /// A provider not yet verified with a live account: a Beta chip, and the reason inline.
    var isBeta = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ProviderMark(provider: provider, size: 34, serviceName: title)
            VStack(alignment: .leading, spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        heading.fixedSize()
                        Spacer(minLength: 8)
                        StatusLight(status, statusLabel).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        heading.fixedSize(horizontal: false, vertical: true)
                        StatusLight(status, statusLabel)
                    }
                }
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { Chip(text: $0) }
                    if isBeta { BetaChip() }
                }
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
                if isBeta {
                    Text(ProviderVerification.betaDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 4)
    }
    private var heading: some View {
        Text(title)
            .font(PanelFont.condensed(22, .semibold))
            .accessibilityAddTraits(.isHeader)
    }
}

/// The one privacy line under anything that takes a key.
struct PrivacyLine: View {
    let providerName: String
    /// For a manual entry, which has no key and goes nowhere.
    var isManual = false

    var body: some View {
        Label {
            Text(isManual ? "Stored in your Keychain. Kill Cord never sends it anywhere."
                : "Stored in your Keychain and sent only to \(providerName). Never paste a key into a chat or "
                    + "AI agent.")
        } icon: {
            Image(systemName: "lock.fill")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// An outcome: a light, a short title, what happened and what to do next.
struct ResultBox<Actions: View>: View {
    let light: PanelStatus
    let title: String
    let message: String?
    let fix: String?
    @ViewBuilder var actions: () -> Actions

    @Environment(\.panelTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StatusLED(light, size: 8)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.callout.weight(.semibold))
                if let message {
                    Text(message).font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let fix {
                    Text(fix).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                actions().padding(.top, 3)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(theme.color(for: light).opacity(light == .off ? 0.06 : 0.1),
                    in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .combine)
    }
}

extension ResultBox where Actions == EmptyView {
    init(light: PanelStatus, title: String, message: String?, fix: String?) {
        self.init(light: light, title: title, message: message, fix: fix) { EmptyView() }
    }
}

/// The number beside a setup step. Filled once the step is done.
struct StepNumber: View {
    let number: Int
    var isDone = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(isDone ? Color.clear : Color.secondary.opacity(0.6), lineWidth: 1.2)
                .background(Circle().fill(isDone ? Color.green : Color.clear))
            if isDone {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
            } else {
                Text("\(number)").font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityLabel(isDone ? "Step \(number), done" : "Step \(number)")
    }
}

/// A numbered step: number, title, a sentence, and whatever the step needs (a button, a field).
struct SetupStepRow<Content: View>: View {
    let number: Int
    let title: String
    let detail: String?
    var isDone = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StepNumber(number: number, isDone: isDone)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.body.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content()
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}
