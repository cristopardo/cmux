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
                        if button.id == WorkTerminalChrome.newFolderButtonID {
                            _ = AppDelegate.shared?.createEmptyWorkspaceGroup(tabManager: tabManager)
                            return
                        }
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

    /// The cmux.json action id of the toolbar's "New folder" button. The row
    /// runs it natively (File > New Workspace Group) instead of its command,
    /// which only stock cmux, without this row, would run.
    static let newFolderButtonID = "work.folder"

    /// Whether a new workspace joins the folder of the selected workspace
    /// (stock cmux). Off: it is created as a plain workspace.
    static let newWorkspacesJoinSelectedFolder = false
}

// MARK: - Account handoff between windows

/// Work Terminal: a workspace moved to another window (drag between windows,
/// "Move to Window", `cmux move-workspace-to-window`) runs its Claude agents
/// under that window's account, keeping their conversation.
///
/// A window's account is the "account: <name>" line in the description of its
/// first workspace, written by `wt-account use <name>`: `~/.claude-<name>`, or
/// `~/.claude` for `default`. Every account links the same `projects` folder,
/// so the conversation is found under any of them. Each Claude surface whose
/// account differs is restarted with `cmux restore claude <session>` under the
/// new `CLAUDE_CONFIG_DIR`; new shells in the workspace inherit it too. With no
/// account line in the destination window nothing changes.
@MainActor
enum WorkTerminalAccountHandoff {
    static func accountName(of tabManager: TabManager) -> String? {
        guard let description = tabManager.tabs.first?.customDescription else { return nil }
        for line in description.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.lowercased().hasPrefix("account:") else { continue }
            // "account: work2 · Work #2 · someone@example.com" names work2.
            let value = text.dropFirst("account:".count).trimmingCharacters(in: .whitespaces)
            let name = value.split(whereSeparator: { $0 == " " || $0 == "·" }).first.map(String.init) ?? ""
            return name.isEmpty ? nil : name
        }
        return nil
    }

    static func configDirectory(forAccount name: String) -> String {
        let home = NSHomeDirectory()
        return name == "default" ? home + "/.claude" : home + "/.claude-" + name
    }

    static func moveAgents(of workspace: Workspace, to destination: TabManager) {
        guard let account = accountName(of: destination) else { return }
        let directory = configDirectory(forAccount: account)
        guard FileManager.default.fileExists(atPath: directory) else { return }
        let target = (directory as NSString).standardizingPath
        workspace.workspaceEnvironment["CLAUDE_CONFIG_DIR"] = directory

        for panelId in workspace.panels.keys {
            guard var binding = workspace.surfaceResumeBinding(panelId: panelId),
                  binding.kind == "claude",
                  let checkpoint = binding.checkpointId, !checkpoint.isEmpty else { continue }
            let current = binding.launchCommand?.environment?["CLAUDE_CONFIG_DIR"]
                ?? binding.environment?["CLAUDE_CONFIG_DIR"]
                ?? NSHomeDirectory() + "/.claude"
            guard (current as NSString).standardizingPath != target else { continue }

            var environment = binding.environment ?? [:]
            environment["CLAUDE_CONFIG_DIR"] = directory
            binding.environment = environment
            if var launchCommand = binding.launchCommand {
                var launchEnvironment = launchCommand.environment ?? [:]
                launchEnvironment["CLAUDE_CONFIG_DIR"] = directory
                launchCommand.environment = launchEnvironment
                binding.launchCommand = launchCommand
            }
            guard workspace.setSurfaceResumeBinding(binding, panelId: panelId),
                  let panel = workspace.respawnTerminalSurface(panelId: panelId, command: nil) else { continue }
            // Give the old agent time to exit, so restore does not find it
            // still holding the session.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                panel.sendText(" cmux restore claude \(checkpoint)\n")
            }
        }
    }
}
