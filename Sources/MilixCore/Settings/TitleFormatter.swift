// Port of: ../tilix/source/gx/tilix/customtitle.d
// License: MPL-2.0

import Foundation

/// Pure function for expanding title variable templates like `${title}`.
///
/// Replaces known `${name}` placeholders with values from `values` dictionary.
/// Unknown variables are left untouched (e.g. `${foo}` remains `${foo}`).
/// If no variables are present, the template is returned as-is.
package enum TitleFormatter {
    /// Expands all `${key}` placeholders in `template` using `values`.
    /// - Parameters:
    ///   - template: A string containing zero or more `${name}` placeholders.
    ///   - values: A dictionary mapping variable names to their replacement strings.
    /// - Returns: The template with known variables substituted; unknown ones preserved.
    package static func expand(_ template: String, values: [String: String]) -> String {
        var result = template

        // Phase 1: Replace ${name} patterns
        let bracePattern = "\\$\\{([^}]+)\\}"
        if let braceRegex = try? NSRegularExpression(pattern: bracePattern, options: []) {
            let range = NSRange(result.startIndex..., in: result)
            let matches = braceRegex.matches(in: result, options: [], range: range)
            for match in matches.reversed() {
                guard let nameRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range, in: result)
                else { continue }
                let variableName = String(result[nameRange])
                if let replacement = values[variableName] {
                    result.replaceSubrange(fullRange, with: replacement)
                }
            }
        }

        // Phase 2: Replace varname}} patterns (variable name followed by one or more })
        let varPattern = "\\b([a-zA-Z_][\\w._-]+)\\}+"
        if let varRegex = try? NSRegularExpression(pattern: varPattern, options: []) {
            let range = NSRange(result.startIndex..., in: result)
            let matches = varRegex.matches(in: result, options: [], range: range)
            for match in matches.reversed() {
                guard let nameRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range, in: result)
                else { continue }
                let variableName = String(result[nameRange])
                if let replacement = values[variableName] {
                    result.replaceSubrange(fullRange, with: replacement)
                }
            }
        }

        return result
    }
}
