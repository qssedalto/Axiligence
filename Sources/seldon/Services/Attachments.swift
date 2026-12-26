import AppKit
import PDFKit
import Vision
import FoundationModels
import UniformTypeIdentifiers

struct ChatAttachment: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let name: String
    let text: String
    var image: Data?
    var visual: Bool
    var scanned = 0
    var skipped = 0

    static var supportsImages: Bool {
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            return SystemLanguageModel.default.isAvailable && SystemLanguageModel.default.capabilities.contains(.vision)
        }
        #endif
        return false
    }
    var pixels: CGImage? {
        guard let image, let src = CGImageSourceCreateWithData(image as CFData,nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src,0,nil)
    }
    var archived: Self {
        var value = self
        if !visual { value.image = nil }
        return value
    }
}

enum FileSource: Sendable {
    case file(URL), bytes(String,Data)
}

actor AttachmentLoader {
    static let shared = AttachmentLoader()
    static let limit = 16 * 1024 * 1024

    func load(_ source: FileSource, zh: Bool) throws -> ChatAttachment {
        try Self.read(source,zh:zh)
    }
    private static func read(_ source:FileSource,zh:Bool) throws -> ChatAttachment {
        func error(_ cn:String,_ en:String) -> ToolsConfigError { ToolsConfigError(zh ? cn : en) }
        let data: Data, name: String
        switch source {
        case .file(let url):
            guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let info = try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
            guard info.isRegularFile == true, (info.fileSize ?? .max) <= Self.limit else {
                throw error("请选择不超过 16 MB 的文件。","Choose a file up to 16 MB.")
            }
            name = url.lastPathComponent
            data = try Data(contentsOf:url)
        case .bytes(let label,let bytes): name = label; data = bytes
        }
        guard data.count <= Self.limit else { throw error("附件超过 16 MB。","Attachment exceeds 16 MB.") }
        let ext = (name as NSString).pathExtension.lowercased()
        var text = "", image: Data?, scanned = 0, skipped = 0
        if ext == "pdf" {
            guard let doc = PDFDocument(data:data), !doc.isLocked, doc.allowsCopying, (1...40).contains(doc.pageCount) else {
                throw error("PDF 已锁定、受限、损坏或超过 40 页。","PDF locked, restricted, damaged or over 40 pages.")
            }
            for i in 0..<doc.pageCount {
                try Task.checkCancellation()
                let content: String = try autoreleasepool {
                    guard let page = doc.page(at:i) else { return "" }
                    if let value = ChatTextUtilities.normalizePrompt(page.string ?? "") { return value }
                    scanned += 1
                    let rect = page.bounds(for:.cropBox)
                    guard rect.width > 0, rect.height > 0 else { return "" }
                    let scale = 2000 / max(rect.width,rect.height)
                    let thumbnail = page.thumbnail(of:NSSize(width:rect.width*scale,height:rect.height*scale),for:.cropBox)
                    guard let cg = thumbnail.cgImage(forProposedRect:nil,context:nil,hints:nil) else { return "" }
                    return try recognize(cg)
                }
                if content.isEmpty { skipped += 1; continue }
                text += "[\(i+1)]\n\(content)\n"
                if text.count > 60000 { break }
            }
        } else if let src = CGImageSourceCreateWithData(data as CFData,nil),
                  let type = CGImageSourceGetType(src), UTType(type as String)?.conforms(to:.image) == true {
            let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:2048]
            let bytes = NSMutableData()
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary),
                  let dest = CGImageDestinationCreateWithData(bytes,UTType.jpeg.identifier as CFString,1,nil) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            CGImageDestinationAddImage(dest,cg,[kCGImageDestinationLossyCompressionQuality:0.88] as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileReadCorruptFile) }
            image = bytes as Data
            text = try recognize(cg)
            scanned = 1
        } else if ["txt","md","markdown","csv","tsv","json","log","rtf"].contains(ext) ||
                    UTType(filenameExtension:ext)?.conforms(to:.plainText) == true {
            if ext == "rtf" { text = NSAttributedString(rtf:data,documentAttributes:nil)?.string ?? "" }
            else if data.starts(with:[255,254]) || data.starts(with:[254,255]) { text = String(data:data,encoding:.utf16) ?? "" }
            else { text = String(data:data,encoding:.utf8) ?? "" }
            if text.contains("\0") { throw CocoaError(.fileReadCorruptFile) }
        } else { throw error("请选择图片、PDF 或文本文档。","Choose an image, PDF or text document.") }
        let visual = image != nil && ChatAttachment.supportsImages
        guard visual || ChatTextUtilities.normalizePrompt(text) != nil else {
            throw error("未提取到文字，请检查文件或编码。","No text extracted. Check the file or encoding.")
        }
        guard text.count <= 60000 else { throw error("超过 6 万字，请拆分文件。","Split files over 60,000 characters.") }
        return ChatAttachment(id:UUID(),name:name,text:text,image:image,visual:visual,scanned:scanned,skipped:skipped)
    }

    private static func recognize(_ cg:CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans","en-US"]
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage:cg).perform([request])
        return request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n") ?? ""
    }
}
