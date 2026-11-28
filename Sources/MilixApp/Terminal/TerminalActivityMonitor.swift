import Foundation
import MilixCore

final class TerminalActivityMonitor {
    private weak var engine: TerminalWidgetEngine?
    private var tracker = ActiveProcessTracker()
    private var timer: Timer?
    private var lastPID: Int32?
    private var lastOutput: (time: TimeInterval?, position: TerminalOutputPosition?) = (nil, nil)
    private var generation = 0
    var tracksProcesses = false { didSet { if oldValue != tracksProcesses { lastPID = nil } } }
    var tracksCompletions = false
    var silenceInterval: TimeInterval? {
        didSet { if silenceInterval != oldValue { resetOutputTracking() } }
    }
    var onProcess: ((String) -> Void)?
    var onCompletion: ((String) -> Void)?
    var onSilence: ((TimeInterval, String?) -> Void)?

    init(engine: TerminalWidgetEngine) {
        self.engine = engine
        engine.onOutput = { [weak self] in self?.recordOutput() }
        engine.onShellSignal = { [weak self] in self?.recordSignal($0) }
    }

    deinit { timer?.invalidate() }

    func start() {
        stop()
        tracker = ActiveProcessTracker()
        resetOutputTracking()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.sample() }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        generation += 1
        lastPID = nil
        onProcess?("")
    }

    private func resetOutputTracking() {
        lastOutput = (nil, silenceInterval == nil ? nil : engine?.recentOutputPosition())
    }

    private func recordOutput() {
        guard let interval = silenceInterval, let engine, engine.isRunning,
              let position = engine.recentOutputPosition(), position != lastOutput.position else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let previous = lastOutput.time
        lastOutput = (now, position)
        guard let previous, now - previous >= interval, !tracksCompletions || engine.isBusy else { return }
        onSilence?(now - previous, position.line)
    }

    private func recordSignal(_ signal: ShellSignalParser.Signal) {
        tracker.recordShellIntegration()
        if tracksCompletions, case let .completed(status) = signal {
            onCompletion?(status.map { UIStrings.format("Exit status %d", $0) } ?? UIStrings.text("The shell returned to its prompt."))
        }
    }

    private func sample() {
        guard engine?.isRunning == true else { return }
        guard tracksProcesses || tracksCompletions,
              let process = engine?.foregroundProcess else { return }
        if let finished = tracker.observe(foreground: process.foreground, shell: process.shell), tracksCompletions {
            onCompletion?(UIStrings.format("Foreground job %d returned to the shell.", finished))
        }
        guard tracksProcesses, lastPID != process.foreground else { return }
        lastPID = process.foreground
        let pid = process.foreground
        let currentGeneration = generation
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let name = ProcessMonitor.name(pid: pid) ?? ""
            DispatchQueue.main.async { [weak self] in
                guard let self, tracksProcesses, generation == currentGeneration, lastPID == pid else { return }
                onProcess?(name)
            }
        }
    }
}
