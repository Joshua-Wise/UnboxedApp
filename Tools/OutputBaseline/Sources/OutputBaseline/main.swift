//
//  Records what the conversion pipeline produces for a folder of MBOX files,
//  as text that can be diffed.
//
//  usage: OutputBaseline <mbox file> <output folder> <stage>
//
//  A stage is "parsing" or the name of one of `optionSets`. Each runs in its
//  own process so that slow ones can run side by side.
//

import AppKit
import CryptoKit
import PDFKit
#if canImport(MailboxKit)
import MailboxKit
#endif
#if canImport(MailboxKitAppKit)
import MailboxKitAppKit
#endif

// MARK: - Writing

nonisolated func digest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

/// Text in full when short; otherwise its size, hash and both ends.
nonisolated func describe(_ text: String) -> Any {
    guard text.utf8.count > 8_000 else { return text }
    return [
        "characters": text.count,
        "utf16": text.utf16.count,
        "sha256": digest(Data(text.utf8)),
        "start": String(text.prefix(120)),
        "end": String(text.suffix(200))
    ] as [String: Any]
}

/// A list in full when short; otherwise its count and a hash of the whole.
nonisolated func describe(list: [String]) -> Any {
    guard list.count > 400 else { return list }
    return ["count": list.count, "sha256": digest(Data(list.joined(separator: "\u{1}").utf8)),
            "first": list[0], "last": list[list.count - 1]] as [String: Any]
}

func write(_ object: Any, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    var data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    data.append(0x0A)
    try data.write(to: url)
}

// MARK: - Attributed text

func color(_ value: Any?) -> String {
    guard let color = (value as? NSColor)?.usingColorSpace(.sRGB) else { return "-" }
    return String(format: "%.3f/%.3f/%.3f/%.3f", color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
}

func runs(of text: NSAttributedString) -> [String] {
    var tables: [ObjectIdentifier: Int] = [:]
    var result: [String] = []
    text.enumerateAttributes(in: NSRange(location: 0, length: text.length), options: []) { attributes, range, _ in
        var line = "\(range.location)+\(range.length)"
        if let font = attributes[.font] as? NSFont { line += " \(font.fontName)@\(font.pointSize)" }
        line += " color=\(color(attributes[.foregroundColor]))"
        if let value = attributes[.underlineStyle] { line += " underline=\(value)" }
        if let value = attributes[.strikethroughStyle] { line += " strike=\(value)" }
        if let link = attributes[.unboxedLink] as? URL { line += " link=\(link.absoluteString)" }
        if let image = attributes[.attachment] as? NSTextAttachment {
            line += " image=\(image.image?.size ?? .zero) bounds=\(image.bounds)"
        }
        if let style = attributes[.paragraphStyle] as? NSParagraphStyle {
            line += " align=\(style.alignment.rawValue) indent=\(style.firstLineHeadIndent)/\(style.headIndent) spacing=\(style.paragraphSpacing)"
            for case let block as NSTextTableBlock in style.textBlocks {
                let id = ObjectIdentifier(block.table)
                let number = tables[id] ?? tables.count
                tables[id] = number
                line += " cell=t\(number)of\(block.table.numberOfColumns)r\(block.startingRow)+\(block.rowSpan)c\(block.startingColumn)+\(block.columnSpan) fill=\(color(block.backgroundColor))"
            }
        }
        let known: Set<NSAttributedString.Key> = [.font, .foregroundColor, .underlineStyle, .strikethroughStyle, .unboxedLink, .attachment, .paragraphStyle]
        let other = attributes.keys.filter { !known.contains($0) }.map(\.rawValue).sorted()
        if !other.isEmpty { line += " other=\(other)" }
        result.append(line)
    }
    return result
}

func record(_ text: NSAttributedString) -> Any {
    ["text": describe(text.string), "runs": describe(list: runs(of: text))]
}

// MARK: - Parsing

func recordParsing(_ file: MappedFile, _ emails: [EmailSummary]) -> [Any] {
    let iso = ISO8601DateFormatter()
    return emails.map { summary in
        autoreleasepool {
            var entry: [String: Any] = [
                "id": summary.id, "fileIndex": summary.fileIndex, "offset": summary.offset, "length": summary.length,
                "subject": describe(summary.subject), "from": summary.from, "to": describe(summary.to),
                "cc": summary.cc.map { describe($0) } ?? NSNull(),
                "date": summary.date.map { iso.string(from: $0) } ?? NSNull(), "dateString": summary.dateString,
                "attachments": summary.attachments, "sourceFile": summary.sourceFile,
                "formattedDate": summary.formattedDate, "shortDate": summary.shortDate, "senderName": summary.senderName
            ]
            for preferHTML in [true, false] {
                let parsed = MBOXIndexer.load(summary, files: [file], options: .init(preferHTML: preferHTML, loadAttachmentData: true))
                var body: [String: Any] = [
                    "segments": parsed.segments.map { ["html": $0.isHTML, "text": describe($0.text)] as [String: Any] },
                    "attachments": parsed.attachments.map {
                        ["name": $0.filename, "type": $0.mimeType, "charset": $0.charset ?? NSNull(), "bytes": $0.data.count,
                         "sha256": digest($0.data), "merges": $0.canMergeIntoPDF] as [String: Any]
                    },
                    "inlineImages": parsed.inlineImages.mapValues { digest($0) }
                ]
                if preferHTML {
                    let layout = PDFRenderer.layout(email: parsed, title: summary.subject, mergeAttachments: true)
                    let content = PDFRenderer.content(for: parsed, title: summary.subject, mergeAttachments: true)
                    body["layout"] = [
                        "pages": layout.pageCount, "stalled": layout.stalled, "truncated": layout.truncated,
                        // True when tables had to be flattened to finish the layout.
                        "firstAttemptStalled": PDFRenderer.layout(content).stalled
                    ] as [String: Any]
                    body["pdfContent"] = record(content)
                    // The same settings as the preview window.
                    let preview = MBOXIndexer.load(summary, files: [file], options: .init(preferHTML: true, loadAttachmentData: false, maxBodyLength: 300_000))
                    body["previewContent"] = record(PDFRenderer.bodyContent(for: preview, fontSize: 13, maxImageWidth: 520))
                }
                entry[preferHTML ? "preferHTML" : "preferPlain"] = body
            }
            return entry
        }
    }
}

// MARK: - PDFs

/// Hash of the page as drawn at one pixel per point.
nonisolated func pixels(_ page: PDFPage) -> String {
    let box = page.bounds(for: .mediaBox)
    let width = Int(box.width), height = Int(box.height)
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(box)
    page.draw(with: .mediaBox, to: context)
    return digest(Data(bytes: context.data!, count: width * 4 * height))
}

func recordPDF(_ url: URL) -> (content: [String: Any], pixels: Any) {
    guard let document = PDFDocument(url: url) else { return (["error": "unreadable PDF"], NSNull()) }
    var texts: [String] = [], links: [String] = [], hashes: [String] = []
    for index in 0..<document.pageCount {
        autoreleasepool {
            guard let page = document.page(at: index) else { return }
            texts.append(page.string ?? "")
            hashes.append(pixels(page))
            for annotation in page.annotations {
                let box = annotation.bounds
                let place = String(format: "%.2f,%.2f %.2fx%.2f", box.minX, box.minY, box.width, box.height)
                links.append("page \(index + 1) \(annotation.type ?? "?") \(annotation.url?.absoluteString ?? "-") at \(place)")
            }
        }
    }
    let attributes = document.documentAttributes ?? [:]
    let long = texts.reduce(0) { $0 + $1.utf8.count } > 200_000
    return ([
        "pages": document.pageCount,
        "text": long ? describe(texts.joined(separator: "\u{0C}")) : texts,
        "links": describe(list: links),
        "title": attributes[PDFDocumentAttribute.titleAttribute] ?? NSNull(),
        "creator": attributes[PDFDocumentAttribute.creatorAttribute] ?? NSNull()
    ], describe(list: hashes))
}

func files(under folder: URL) -> [String] {
    let all = FileManager.default.enumerator(atPath: folder.path)?.compactMap { $0 as? String } ?? []
    return all.filter { path in
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent(path).path, isDirectory: &isFolder) && !isFolder.boolValue
    }.sorted()
}

func unzip(_ archive: URL, to folder: URL) throws {
    let process = try Process.run(URL(fileURLWithPath: "/usr/bin/ditto"), arguments: ["-x", "-k", archive.path, folder.path])
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
}

let naming: [NamingComponent] = NamingComponent.ComponentType.allCases.map { NamingComponent(type: $0, enabled: true) }
let optionSets: [(name: String, options: ConversionOptions)] = [
    ("single-default", ConversionOptions(separatePDFs: false, mergeAttachmentsIntoPDF: false, bundleNonTextAttachments: false, preferHTML: true, namingComponents: naming)),
    ("separate-merge-bundle", ConversionOptions(separatePDFs: true, mergeAttachmentsIntoPDF: true, bundleNonTextAttachments: true, preferHTML: true, namingComponents: naming)),
    ("single-plain-bundle", ConversionOptions(separatePDFs: false, mergeAttachmentsIntoPDF: false, bundleNonTextAttachments: true, preferHTML: false, namingComponents: naming)),
    ("separate-merge", ConversionOptions(separatePDFs: true, mergeAttachmentsIntoPDF: true, bundleNonTextAttachments: false, preferHTML: true, namingComponents: naming))
]

func convert(_ file: MappedFile, _ emails: [EmailSummary], _ options: ConversionOptions, name: String, scratch: URL) throws -> (output: Any, pixels: [String: Any]) {
    let folder = scratch.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    let target = folder.appendingPathComponent(name + (options.separatePDFs ? ".zip" : ".pdf"))
    let outcome = try ConversionEngine.convert(emails: emails, files: [file], options: options, outputURL: target,
                                               progress: ProgressReporter { _, _ in }, cancel: CancelFlag())
    for archive in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where archive.pathExtension == "zip" {
        try unzip(archive, to: folder.appendingPathComponent(archive.lastPathComponent + ".contents"))
        try FileManager.default.removeItem(at: archive)
    }

    var contents: [String: Any] = [:], hashes: [String: Any] = [:]
    for path in files(under: folder) {
        let url = folder.appendingPathComponent(path)
        if url.pathExtension == "pdf", !path.contains("/attachments/"), !path.contains(".attachments.zip") {
            let (content, pixels) = recordPDF(url)
            contents[path] = content
            hashes[path] = pixels
        } else {
            let data = try Data(contentsOf: url)
            contents[path] = ["bytes": data.count, "sha256": digest(data)] as [String: Any]
        }
    }
    // Thousands of small files are summarised.
    var output: Any = contents, pixels = hashes
    if contents.count > 200 {
        let all = try JSONSerialization.data(withJSONObject: contents, options: [.sortedKeys])
        let allPixels = try JSONSerialization.data(withJSONObject: hashes, options: [.sortedKeys])
        output = ["files": contents.count, "sha256": digest(all)] as [String: Any]
        pixels = ["files": hashes.count, "sha256": digest(allPixels)]
    }
    return ([
        "pdfCount": outcome.pdfCount, "pageCount": outcome.pageCount, "failures": outcome.failures.sorted(), "warnings": outcome.warnings,
        "unsavedArchive": outcome.unsavedAttachmentsArchive != nil, "files": output
    ] as [String: Any], pixels)
}

// MARK: - Main

let arguments = CommandLine.arguments
guard arguments.count >= 4 else {
    print("usage: OutputBaseline <mbox file> <output folder> <stage>")
    exit(2)
}
let source = URL(fileURLWithPath: arguments[1])
let output = URL(fileURLWithPath: arguments[2], isDirectory: true)
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("OutputBaseline-\(UUID().uuidString)", isDirectory: true)
defer { try? FileManager.default.removeItem(at: scratch) }
let queries = ["needle-early", "needle-late", "needle-attached", "needle-split", "needle-copy", "body", "CAFE", "<b>", "tail-marker"]
let name = source.deletingPathExtension().lastPathComponent
let stage = arguments[3]
let folder = output.appendingPathComponent(name, isDirectory: true)

let file: MappedFile
let index: IndexResult
do {
    file = try MappedFile(url: source)
    index = try MBOXIndexer.index(file: file, fileIndex: 0, firstID: 1, preferHTML: true, progress: { _, _ in }, cancel: CancelFlag())
} catch let error as MBOXError {
    // Some fixtures are meant to be rejected; anything else should stop the run.
    if stage == "parsing" {
        try write(["error": error.localizedDescription], to: folder.appendingPathComponent("parsing.json"))
    }
    exit(0)
}

let emails = index.emails
if stage == "parsing" {
    let parsed = recordParsing(file, emails)
    var searches: [String: Any] = [:]
    for query in queries {
        let found = MBOXIndexer.searchBodies(query: query, in: emails, files: [file], cancel: CancelFlag()).sorted()
        searches[query] = describe(list: found.map(String.init))
    }
    var summary: [String: Any] = ["emails": emails.count, "skipped": index.skipped, "searches": searches]
    if parsed.count > 200 {
        summary["messagesSHA256"] = digest(try JSONSerialization.data(withJSONObject: parsed, options: [.sortedKeys]))
    } else {
        summary["messages"] = parsed
    }
    try write(summary, to: folder.appendingPathComponent("parsing.json"))
} else if let set = optionSets.first(where: { $0.name == stage }) {
    let result = try convert(file, emails, set.options, name: name, scratch: scratch)
    try write(result.output, to: folder.appendingPathComponent(stage + ".json"))
    try write(["macOS": ProcessInfo.processInfo.operatingSystemVersionString, "pages": result.pixels],
              to: folder.appendingPathComponent(stage + ".pixels.json"))
} else {
    print("unknown stage \(stage)")
    exit(2)
}
