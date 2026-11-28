# SwiftTerm in Milix

The macOS library sources are from SwiftTerm 1.19.0, revision
`464df5207fc2432e16c9a23abe538187196daf5f`. The library is distributed under
the included MIT license. This copy builds the macOS library and Metal
resources used by Milix. SwiftTerm's tools, examples and tests remain upstream.

The Milix changes are a per-terminal reflow switch in `Terminal.swift` and
`Buffer.swift`, preservation of clipped cells when resizing without reflow,
an AppKit grid-size measurement using the renderer’s cell metrics, a horizontal cell
spacing multiplier, and a fixed build identity for this source revision.

The ambiguous-width table uses the `A` values from [Unicode 17.0.0
EastAsianWidth.txt](https://www.unicode.org/Public/17.0.0/ucd/EastAsianWidth.txt)
with adjacent ranges merged. The data terms are in
[UNICODE-LICENSE](UNICODE-LICENSE).

Profile-defined word characters affect word-wise selection and dragging,
including across soft-wrapped rows.

Profile rendering options control the SGR 1 font weight, the default bold
foreground, legacy ANSI brightening and when SGR 5 text blinks.
