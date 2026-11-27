package enum NewInstanceModeHandler {
    package enum Destination: Equatable {
        case focus, window, session, splitRight, splitDown
    }

    package static func destination(for params: CommandLineParams, mode: NewInstanceMode, hasWindow: Bool) -> Destination {
        guard hasWindow else { return .window }
        if params.focusWindow || params.action != nil || params.preferences { return .focus }
        if params.quake || params.windowStyle != nil || params.fullscreen || params.maximize || params.minimize {
            return .window
        }
        if !params.sessionFiles.isEmpty { return mode == .newWindow ? .window : .session }
        switch mode {
        case .newWindow: return .window
        case .newSession: return .session
        case .splitRight: return .splitRight
        case .splitDown: return .splitDown
        case .focusWindow: return .focus
        }
    }
}
