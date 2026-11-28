import AppKit
import SwiftUI

/// Vaulto Island — the sibling app that lives in the MacBook notch.
/// Both apps work on their own; together the notch shows dictation in progress.
enum VaultoIsland {
    static let bundleID = "com.vaulto.island"
    static let releasesURL = URL(string: "https://github.com/dirusanov/vaulto-island/releases/latest")!

    static var isInstalled: Bool {
        // Snapshot hook: render the "get it" variant on a Mac that has the app.
        if ProcessInfo.processInfo.environment["VAULTO_PREVIEW_NO_ISLAND"] != nil { return false }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// The island's own "show dictation" switch. If it's off there, Vaulto Note must
    /// keep its HUD, or the user would see no recording indicator at all.
    static var showsDictation: Bool {
        UserDefaults(suiteName: bundleID)?.object(forKey: "islet.dictationWings") as? Bool ?? true
    }

    static func openOrDownload() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(releasesURL)
        }
    }
}

/// Publishes the dictation state to other Vaulto apps through distributed notifications.
///
/// Protocol (version 1), see docs/ECOSYSTEM.md:
/// - `com.vaulto.dictation.state` — `phase`: "recording" | "transcribing" | "idle",
///   `started` (seconds since 1970, recording only), `outcome` (idle only): "done" | "none".
/// - `com.vaulto.dictation.level` — `level`: 0…1, at most 12 times a second while recording.
///
/// Distributed notifications are visible to every process of the user, so only the
/// state goes out — never audio or text.
final class DictationBroadcaster {
    static let stateName = Notification.Name("com.vaulto.dictation.state")
    static let levelName = Notification.Name("com.vaulto.dictation.level")
    static let sender = "com.vaultonote.mac"

    var isEnabled = true
    private var lastLevel = Date.distantPast
    private let center = DistributedNotificationCenter.default()

    func recording(started: Date) {
        post(["v": 1, "phase": "recording", "started": started.timeIntervalSince1970])
    }

    func transcribing() {
        post(["v": 1, "phase": "transcribing"])
    }

    func idle(done: Bool) {
        post(["v": 1, "phase": "idle", "outcome": done ? "done" : "none"])
    }

    func level(_ value: Float) {
        guard isEnabled else { return }
        let now = Date()
        guard now.timeIntervalSince(lastLevel) >= 1.0 / 12 else { return }
        lastLevel = now
        center.postNotificationName(Self.levelName, object: Self.sender,
                                    userInfo: ["level": Double(min(1, max(0, value)))],
                                    deliverImmediately: true)
    }

    private func post(_ info: [String: Any]) {
        guard isEnabled else { return }
        center.postNotificationName(Self.stateName, object: Self.sender, userInfo: info, deliverImmediately: true)
    }
}

/// Settings card: toggle when Vaulto Island is installed, a friendly pointer to it otherwise.
struct VaultoIslandSection: View {
    @ObservedObject var app: AppController
    @State private var installed = VaultoIsland.isInstalled

    var body: some View {
        Section(L10n.t(installed ? "island.section" : "island.section_more")) {
            if installed {
                Toggle(isOn: $app.showInIsland) {
                    RowLabel(title: L10n.t("island.toggle"), detail: L10n.t("island.toggle_detail"))
                }
            } else {
                LabeledContent {
                    Button(L10n.t("island.get")) { VaultoIsland.openOrDownload() }
                } label: {
                    HStack(spacing: 10) {
                        IslandGlyph()
                        RowLabel(title: "Vaulto Island", detail: L10n.t("island.pitch"))
                    }
                }
            }
        }
        .onAppear { installed = VaultoIsland.isInstalled }
    }
}

/// Small "also from Vaulto" card for the end of onboarding. Shown only when Vaulto Island
/// isn't installed; it's a link, never an automatic download.
struct VaultoIslandSuggestion: View {
    var body: some View {
        Button { VaultoIsland.openOrDownload() } label: {
            HStack(spacing: 12) {
                IslandGlyph()
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("island.also_from"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(VaultoColor.textTertiary)
                    Text(L10n.t("island.pitch"))
                        .font(.system(size: 12))
                        .foregroundStyle(VaultoColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(VaultoColor.textTertiary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(VaultoColor.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(VaultoColor.border, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 360)
    }
}

/// The island pill drawn in SwiftUI, so Vaulto Note doesn't ship the other app's icon.
private struct IslandGlyph: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(white: 0.1))
                .frame(width: 32, height: 32)
            Capsule()
                .fill(.black)
                .overlay(Capsule().stroke(.white.opacity(0.15), lineWidth: 0.5))
                .frame(width: 22, height: 8)
                .overlay(alignment: .leading) {
                    Circle().fill(Color(red: 0, green: 0.45, blue: 1)).frame(width: 4, height: 4).padding(.leading, 3)
                }
                .offset(y: -6)
        }
    }
}
