import AppKit
import SwiftUI

/// The About tab of the settings window.
struct AboutView: View {
    static func versionText(short: String?, build: String?) -> String {
        guard let short, !short.isEmpty else { return "Development build" }
        if let build, !build.isEmpty, build != short { return "Version \(short) (\(build))" }
        return "Version \(short)"
    }

    private let version = AboutView.versionText(
        short: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
        build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    )

    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    VStack(spacing: 2) {
                        Text("Music Router").font(.title2.bold())
                        Text(version).foregroundStyle(.secondary)
                    }
                    Text("Blocks Music.app and routes your media keys.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }
            Section {
                link("Help", "questionmark.circle", Links.help, .blue)
                link("Source on GitHub", "chevron.left.forwardslash.chevron.right", Links.repo, .gray)
                link("Report an issue", "exclamationmark.bubble", Links.issues, .red)
                Link(destination: Links.projects) {
                    Label { Text("Part of Drumandbytes") } icon: { orgIcon }
                }.buttonStyle(.plain)
            } footer: {
                HStack(spacing: 4) {
                    Text("MIT licensed. Uses mediaremote-adapter,")
                    Link("BSD 3-Clause", destination: Links.adapterLicense)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    /// The organisation's logo from the bundle, or a plain tile when running outside the app bundle.
    @ViewBuilder private var orgIcon: some View {
        if let logo = Bundle.main.image(forResource: "drumandbytes") {
            Image(nsImage: logo).resizable().frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        } else {
            IconTile(symbol: "square.grid.2x2", color: .orange, size: 24)
        }
    }

    private func link(_ title: String, _ symbol: String, _ url: URL, _ color: Color) -> some View {
        Link(destination: url) { Tile(title, symbol, color) }.buttonStyle(.plain)
    }
}
