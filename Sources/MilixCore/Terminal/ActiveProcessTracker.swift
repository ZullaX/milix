package struct ActiveProcessTracker {
    private var foregroundJob: Int32?
    private var shellIntegration = false

    package init() {}

    package mutating func recordShellIntegration() {
        shellIntegration = true
        foregroundJob = nil
    }

    package mutating func observe(foreground: Int32, shell: Int32) -> Int32? {
        guard !shellIntegration, foreground > 0, shell > 0 else { return nil }
        if foreground != shell {
            foregroundJob = foreground
            return nil
        }
        let completed = foregroundJob
        foregroundJob = nil
        return completed
    }
}
