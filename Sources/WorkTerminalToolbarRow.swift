import AppKit
import Bonsplit
import SwiftUI

/// Work Terminal: a window-wide toolbar row between the titlebar and the pane
/// tab bars.
///
/// `ui.toolbar.buttons` in cmux.json names entries of
/// `ui.surfaceTabBar.buttons`. Those buttons leave every pane tab bar and show
/// here once, at a fixed place, so opening tabs never pushes them around. A
/// button runs against the selected workspace's focused pane, exactly as a
/// click in that pane's tab bar would. With no `ui.toolbar.buttons` the row is
/// not drawn and cmux keeps its stock layout.
struct WorkTerminalToolbarRow: View {
    @ObservedObject var configStore: CmuxConfigStore
    @ObservedObject var tabManager: TabManager
    let backgroundColor: NSColor
    let colorScheme: ColorScheme

    static let height: CGFloat = WindowChromeMetrics.sharedChromeBarHeight

    var body: some View {
        let buttons = toolbarButtons
        if !buttons.isEmpty {
            // Right-aligned, so the buttons sit at the same place in every
            // window whatever the window width.
            HStack(spacing: 2) {
                Spacer(minLength: 0)
                ForEach(buttons, id: \.id) { button in
                    WorkTerminalToolbarButton(
                        button: button,
                        icon: button.bonsplitActionButton(
                            configSourcePath: configStore.surfaceTabBarButtonSourcePath,
                            globalConfigPath: configStore.globalConfigPath
                        ).icon
                    ) {
                        tabManager.selectedWorkspace?.executeToolbarButton(button)
                    }
                }
            }
            .padding(.horizontal, 8)
            .frame(height: Self.height)
            .frame(maxWidth: .infinity)
            .background(Color(nsColor: backgroundColor))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(height: 1)
            }
            .environment(\.colorScheme, colorScheme)
        }
    }

    /// The configured buttons, in `ui.toolbar.buttons` order.
    private var toolbarButtons: [CmuxSurfaceTabBarButton] {
        let byID = Dictionary(
            configStore.surfaceTabBarButtons.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return configStore.toolbarButtonIDs.compactMap { byID[$0] }
    }

    static func isVisible(configStore: CmuxConfigStore) -> Bool {
        !configStore.toolbarButtonIDs.isEmpty
    }
}

private struct WorkTerminalToolbarButton: View {
    let button: CmuxSurfaceTabBarButton
    let icon: BonsplitConfiguration.SplitActionButton.Icon
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            iconView
                .frame(width: 14, height: 14)
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: HeaderChromeControlMetrics.cornerRadius)
                        .fill(Color.primary.opacity(isHovered ? 0.10 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(button.tooltip ?? button.title ?? button.id)
        .accessibilityLabel(button.title ?? button.tooltip ?? button.id)
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .systemImage(let name):
            Image(systemName: name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        case .emoji(let value, let scale):
            Text(value)
                .font(.system(size: 13 * scale))
        case .imageData(let data):
            if let image = NSImage(data: data) {
                Image(nsImage: image)
                    .renderingMode(image.isTemplate ? .template : .original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: "questionmark.circle")
            }
        }
    }
}

/// Work Terminal: the signature at the bottom of the left sidebar.
struct WorkTerminalSignature: View {
    var body: some View {
        Text(verbatim: "by cristopardo")
            .cmuxFont(size: 11, weight: .medium)
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text(verbatim: "by cristopardo"))
    }
}

/// Work Terminal: switches for stock cmux chrome the fork leaves out.
enum WorkTerminalChrome {
    /// The sidebar footer's account, help and cloud buttons. Settings stay
    /// reachable from the app menu and Cmd-comma.
    static let showsFooterAccountHelpCloud = false
}
