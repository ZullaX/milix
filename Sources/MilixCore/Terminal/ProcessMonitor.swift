import Darwin
import Foundation

package enum ProcessMonitor {
    package static func name(pid: Int32) -> String? {
        guard pid > 0 else { return nil }
        var bytes = [CChar](repeating: 0, count: Int(MAXCOMLEN) * 2 + 1)
        let count = bytes.withUnsafeMutableBytes { proc_name(pid, $0.baseAddress, UInt32($0.count)) }
        guard count > 0 else { return nil }
        return bytes.withUnsafeBufferPointer { pointer in pointer.baseAddress.map(String.init(cString:)) }
    }
}

package struct ShellSignalParser {
    package enum Signal: Equatable {
        case marker
        case completed(Int32?)
    }

    private enum State { case idle, escape, osc, oscEscape, discard, discardEscape }
    private var state: State = .idle
    private var payload: [UInt8] = []

    package init() {}

    package mutating func collect(_ bytes: ArraySlice<UInt8>) -> [Signal] {
        var signals: [Signal] = []
        for byte in bytes {
            switch state {
            case .idle: if byte == 27 { state = .escape }
            case .escape:
                if byte == 93 {
                    payload.removeAll(keepingCapacity: true)
                    state = .osc
                } else { state = byte == 27 ? .escape : .idle }
            case .osc:
                if byte == 7 {
                    if let signal = signal() { signals.append(signal) }
                    state = .idle
                } else if byte == 27 {
                    state = .oscEscape
                } else if payload.count < 64 {
                    payload.append(byte)
                } else {
                    state = .discard
                }
            case .oscEscape:
                if byte == 92 {
                    if let signal = signal() { signals.append(signal) }
                    state = .idle
                } else {
                    state = .discard
                }
            case .discard:
                if byte == 7 { state = .idle }
                else if byte == 27 { state = .discardEscape }
            case .discardEscape:
                state = byte == 92 || byte == 7 ? .idle : .discard
            }
        }
        return signals
    }

    private func signal() -> Signal? {
        let fields = String(decoding: payload, as: UTF8.self).split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count >= 2, fields[0] == "133" else { return nil }
        switch fields[1] {
        case "A", "B", "C": return .marker
        case "D": return .completed(fields.count > 2 ? Int32(fields[2]) : nil)
        default: return nil
        }
    }
}
