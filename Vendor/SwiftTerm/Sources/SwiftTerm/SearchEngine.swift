//
//  SearchEngine.swift
//  SwiftTerm
//
//  Ported from xterm.js search addon infrastructure.
//

import Foundation
import TerminalPatterns

struct SearchResult: Equatable {
    let term: String
    let col: Int
    let row: Int
    let size: Int
}

struct SearchSelection {
    let start: Position
    let end: Position
}

final class SearchEngine {
    private let terminal: Terminal
    private let lineCache: SearchLineCache
    private var cachedRegex: (term: String, options: SearchOptions, expression: TerminalPattern?)?

    init (terminal: Terminal, lineCache: SearchLineCache) {
        self.terminal = terminal
        self.lineCache = lineCache
    }

    func find (term: String, startRow: Int, startCol: Int, searchOptions: SearchOptions? = nil) -> SearchResult? {
        if term.isEmpty {
            return nil
        }
        if startCol > terminal.cols {
            return nil
        }

        lineCache.initLinesCache()

        var searchPosition = SearchPosition(startCol: startCol, startRow: startRow)

        var result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)
        if result == nil {
            let maxRow = terminal.displayBuffer.lines.count
            if startRow + 1 < maxRow {
                for y in (startRow + 1)..<maxRow {
                    searchPosition.startRow = y
                    searchPosition.startCol = 0
                    result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)
                    if result != nil {
                        break
                    }
                }
            }
        }
        return result
    }

    func findNextWithSelection (term: String, searchOptions: SearchOptions? = nil, cachedSearchTerm: String?, previousSelection: SearchSelection?, wrapAround: Bool) -> SearchResult? {
        if term.isEmpty {
            return nil
        }

        lineCache.initLinesCache()

        var startCol = 0
        var startRow = terminal.displayBuffer.yDisp
        if let previousSelection {
            if cachedSearchTerm == term {
                startCol = previousSelection.end.col
                startRow = previousSelection.end.row
            } else {
                startCol = previousSelection.start.col
                startRow = previousSelection.start.row
            }
        } else {
            let lines = terminal.displayBuffer.lines
            // The viewport can begin on a continuation of the first searchable line.
            while startRow > 0 && startRow < lines.count && lines[startRow].isWrapped {
                startRow -= 1
            }
        }

        var searchPosition = SearchPosition(startCol: startCol, startRow: startRow)
        var result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)

        if result == nil {
            let maxRow = terminal.displayBuffer.lines.count
            if startRow + 1 < maxRow {
                for y in (startRow + 1)..<maxRow {
                    searchPosition.startRow = y
                    searchPosition.startCol = 0
                    result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)
                    if result != nil {
                        break
                    }
                }
            }
        }

        if result == nil && wrapAround && startRow != 0 {
            for y in 0..<startRow {
                searchPosition.startRow = y
                searchPosition.startCol = 0
                result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)
                if result != nil {
                    break
                }
            }
        }

        if result == nil, wrapAround, let previousSelection {
            searchPosition.startRow = previousSelection.start.row
            searchPosition.startCol = 0
            result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)
        }

        return result
    }

    func findPreviousWithSelection (term: String, searchOptions: SearchOptions? = nil, cachedSearchTerm: String?, previousSelection: SearchSelection?, wrapAround: Bool) -> SearchResult? {
        if term.isEmpty {
            return nil
        }

        lineCache.initLinesCache()

        let buffer = terminal.displayBuffer
        let maxRow = buffer.lines.count - 1
        var startRow = min(maxRow, buffer.yDisp + buffer.rows - 1)
        if previousSelection == nil {
            // Include the continuation below the viewport in the first searchable line.
            while startRow < maxRow && buffer.lines[startRow + 1].isWrapped {
                startRow += 1
            }
        }
        var startCol = terminal.cols
        let isReverseSearch = true

        var searchPosition = SearchPosition(startCol: startCol, startRow: startRow)
        var result: SearchResult?

        if let previousSelection {
            startRow = previousSelection.start.row
            startCol = previousSelection.start.col
            searchPosition.startRow = startRow
            searchPosition.startCol = startCol
            if cachedSearchTerm != term {
                result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: false)
                if result == nil {
                    startRow = previousSelection.end.row
                    startCol = previousSelection.end.col
                    searchPosition.startRow = startRow
                    searchPosition.startCol = startCol
                }
            }
        }

        if result == nil {
            result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: isReverseSearch)
        }

        if result == nil {
            searchPosition.startCol = max(searchPosition.startCol, terminal.cols)
            if startRow - 1 >= 0 {
                for y in stride(from: startRow - 1, through: 0, by: -1) {
                    searchPosition.startRow = y
                    result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: isReverseSearch)
                    if result != nil {
                        break
                    }
                }
            }
        }

        if result == nil && wrapAround {
            var firstRow = startRow
            while firstRow > 0 && firstRow <= maxRow && buffer.lines[firstRow].isWrapped {
                firstRow -= 1
            }
            searchPosition.startCol = terminal.cols
            for y in stride(from: maxRow, through: firstRow, by: -1) {
                searchPosition.startRow = y
                result = findInLine(term: term, searchPosition: &searchPosition, searchOptions: searchOptions, isReverseSearch: isReverseSearch)
                if result != nil {
                    break
                }
            }
        }

        return result
    }

    private func searchRegex(for term: String, options: SearchOptions) -> TerminalPattern? {
        if let cachedRegex, cachedRegex.term == term, cachedRegex.options == options {
            return cachedRegex.expression
        }
        let regex = options.compile(term)
        cachedRegex = (term, options, regex)
        return regex
    }

    private func findInLine (term: String, searchPosition: inout SearchPosition, searchOptions: SearchOptions? = nil, isReverseSearch: Bool = false) -> SearchResult? {
        var row = searchPosition.startRow
        var col = searchPosition.startCol
        let buffer = terminal.displayBuffer

        guard row >= 0 && row < buffer.lines.count else { return nil }

        // The original first row may have been evicted from scrollback.
        while row > 0 && buffer.lines[row].isWrapped {
            if isReverseSearch {
                searchPosition.startCol += terminal.cols
                return nil
            }
            row -= 1
            col += terminal.cols
        }

        var cache = lineCache.getLineFromCache(row: row)
        if cache == nil {
            let translated = lineCache.translateBufferLineToStringWithWrap(lineIndex: row, trimRight: true)
            lineCache.setLineInCache(row: row, entry: translated)
            cache = translated
        }

        guard let cacheEntry = cache else {
            return nil
        }

        let stringLine = cacheEntry.lineAsString
        let offsets = cacheEntry.lineOffsets
        let offset = bufferColsToStringOffset(startRow: row, cols: col)
        let options = searchOptions ?? SearchOptions()

        guard let regex = searchRegex(for: term, options: options) else { return nil }
        let offsetIndex = stringLine.index(stringLine.startIndex, offsetBy: min(offset, stringLine.count))
        guard let matchRange = regex.match(in: stringLine, from: offsetIndex, reverse: isReverseSearch) else { return nil }
        let foundIndex = stringLine.distance(from: stringLine.startIndex, to: matchRange.lowerBound)
        let matchTerm = String(stringLine[matchRange])

        var startRowOffset = 0
        while startRowOffset < offsets.count - 1 && foundIndex >= offsets[startRowOffset + 1] {
            startRowOffset += 1
        }

        var endRowOffset = startRowOffset
        while endRowOffset < offsets.count - 1 && (foundIndex + matchTerm.count) >= offsets[endRowOffset + 1] {
            endRowOffset += 1
        }

        let startColOffset = foundIndex - offsets[startRowOffset]
        let endColOffset = foundIndex + matchTerm.count - offsets[endRowOffset]
        let startColIndex = stringLengthToBufferSize(row: row + startRowOffset, offset: startColOffset)
        let endColIndex = stringLengthToBufferSize(row: row + endRowOffset, offset: endColOffset)
        let size = endColIndex - startColIndex + terminal.cols * (endRowOffset - startRowOffset)

        return SearchResult(term: matchTerm, col: startColIndex, row: row + startRowOffset, size: size)
    }

    private func stringLengthToBufferSize (row: Int, offset: Int) -> Int {
        let buffer = terminal.displayBuffer
        guard row >= 0 && row < buffer.lines.count else {
            return 0
        }
        if offset == 0 {
            return 0
        }

        let line = buffer.lines[row]
        var adjustedOffset = offset
        var i = 0
        while i < adjustedOffset && i < line.count {
            let cell = line[i]
            if cell.width == 2 {
                let nextIndex = i + 1
                if nextIndex < line.count {
                    let nextCell = line[nextIndex]
                    if nextCell.width == 0 {
                        adjustedOffset += 1
                    }
                }
            }
            i += 1
        }

        return adjustedOffset
    }

    private func bufferColsToStringOffset (startRow: Int, cols: Int) -> Int {
        let buffer = terminal.displayBuffer
        var lineIndex = startRow
        var offset = 0
        var remainingCols = cols

        while remainingCols > 0 && lineIndex < buffer.lines.count {
            let line = buffer.lines[lineIndex]
            let limit = min(remainingCols, terminal.cols)
            if limit > 0 {
                for i in 0..<limit {
                    let cell = line[i]
                    if cell.width > 0 {
                        offset += 1
                    }
                }
            }
            lineIndex += 1
            if lineIndex >= buffer.lines.count {
                break
            }
            let nextLine = buffer.lines[lineIndex]
            if !nextLine.isWrapped {
                break
            }
            remainingCols -= terminal.cols
        }

        return offset
    }
}

private struct SearchPosition {
    var startCol: Int
    var startRow: Int
}
