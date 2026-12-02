import CmuxSettings

struct SurfaceTabBarButtonConfiguration {
    let buttons: [CmuxSurfaceTabBarButton]
    let sourcePath: String?
    let globalConfigPath: String
    let settingPresets: [String: CmuxSettingValue]
    let terminalCommandSourcePaths: [String: String]
    let workspaceCommands: [String: CmuxResolvedCommand]
    /// Work Terminal: buttons shown in the window toolbar row, kept out of the
    /// pane tab bar but still executable through this workspace.
    var toolbarButtonIDs: Set<String> = []
}
