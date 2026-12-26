import SwiftUI
import UniformTypeIdentifiers

extension Conversation {
    func pickFiles(zh: Bool) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image,.pdf,.plainText,.rtf,.json,.commaSeparatedText] +
            ["md","markdown","log","tsv"].compactMap { UTType(filenameExtension:$0) }
        if panel.runModal() == .OK { addFiles(panel.urls.map(FileSource.file),zh:zh) }
    }

    @discardableResult
    func pasteFiles(_ board:NSPasteboard, zh:Bool, explicit:Bool = false) -> Bool {
        if let urls = board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL], !urls.isEmpty {
            addFiles(urls.map(FileSource.file),zh:zh)
            return true
        }
        for type in [NSPasteboard.PasteboardType.png,.tiff,.pdf] {
            if let data = board.data(forType:type) {
                let suffix = type == .pdf ? ".pdf" : type == .tiff ? ".tiff" : ".png"
                addFiles([.bytes((zh ? "剪贴板" : "Clipboard")+suffix,data)],zh:zh)
                return true
            }
        }
        if explicit {
            if let text = board.string(forType:.string) {
                addFiles([.bytes(zh ? "剪贴板.txt" : "Clipboard.txt",Data(text.utf8))],zh:zh)
            } else { fileIssue = zh ? "剪贴板中没有可用的附件。" : "No supported attachment on the clipboard." }
        }
        return false
    }

    func addFiles(_ sources:[FileSource], zh:Bool) {
        guard sources.count + importing + files.count <= 4 else {
            fileIssue = zh ? "每条消息最多添加 4 个附件。" : "Attach up to four files per message."
            return
        }
        importing += sources.count
        Task { [weak self] in
            for source in sources {
                guard let self else { return }
                defer { self.importing -= 1 }
                do { self.files.append(try await AttachmentLoader.shared.load(source,zh:zh)) }
                catch { self.fileIssue = error.localizedDescription }
            }
        }
    }

    func drop(_ providers:[NSItemProvider],zh:Bool) -> Bool {
        guard providers.count + importing + files.count <= 4 else {
            fileIssue = zh ? "每条消息最多添加 4 个附件。" : "Attach up to four files per message."
            return true
        }
        for provider in providers {
            let type: UTType = provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) ? .fileURL :
                provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) ? .pdf : .image
            importing += 1
            provider.loadDataRepresentation(forTypeIdentifier:type.identifier) { [weak self] data,_ in
                Task { @MainActor in
                    guard let self else { return }
                    self.importing -= 1
                    if type == .fileURL, let data, let url = URL(dataRepresentation:data,relativeTo:nil) {
                        self.addFiles([.file(url)],zh:zh)
                    } else if type != .fileURL, let data {
                        self.addFiles([.bytes(type == .pdf ? "PDF.pdf" : "Image.png",data)],zh:zh)
                    } else { self.fileIssue = zh ? "无法读取拖入的附件。" : "Could not read dropped file." }
                }
            }
        }
        return !providers.isEmpty
    }
}

struct AttachmentCard: View {
    let file: ChatAttachment
    let zh: Bool
    var draft: Conversation? = nil
    @State private var showing = false
    private var mode:String {
        if file.visual { return zh ? "图片理解" : "Image understanding" }
        if file.image != nil || (file.scanned > 0 && !file.name.lowercased().hasSuffix(".pdf")) {
            return zh ? "仅识别文字" : "OCR only"
        }
        if file.skipped > 0 { return zh ? "跳过 \(file.skipped) 页" : "\(file.skipped) pages skipped" }
        if file.scanned > 0 { return "PDF · OCR" }
        return zh ? "提取文字" : "Extracted text"
    }

    var body: some View {
        HStack(spacing:8) {
            Button { showing = true } label: {
                HStack {
                    if let data = file.image, let image = NSImage(data:data) {
                        Image(nsImage:image).resizable().scaledToFit().frame(width:36,height:36)
                            .clipShape(RoundedRectangle(cornerRadius:6))
                    } else { Image(systemName:"doc.text").font(.title2).foregroundStyle(Color.accentColor) }
                    VStack(alignment:.leading,spacing:3) {
                        Text(file.name).lineLimit(1).truncationMode(.middle).frame(maxWidth:136,alignment:.leading)
                        Text(mode).foregroundStyle(.secondary).font(.caption)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).popover(isPresented:$showing) {
                VStack(alignment:.leading,spacing:10) {
                    Text(file.name).font(.headline)
                    if let data = file.image, let image = NSImage(data:data) {
                        Image(nsImage:image).resizable().scaledToFit().frame(maxHeight:190)
                        if let draft {
                            Picker(zh ? "发送内容" : "Send",selection:Binding(get:{draft.files.first(where:{$0.id == file.id})?.visual ?? file.visual},set:{ value in
                                if let i = draft.files.firstIndex(where:{$0.id == file.id}) { draft.files[i].visual = value }
                            })) {
                                Text(zh ? "图片理解" : "Image understanding").tag(true).disabled(!ChatAttachment.supportsImages)
                                Text(zh ? "仅识别文字" : "OCR only").tag(false).disabled(file.text.isEmpty)
                            }.pickerStyle(.segmented)
                        }
                    }
                    if file.scanned > 0 { Text("Apple Vision · OCR").foregroundStyle(.secondary) }
                    ScrollView { Text(file.text.isEmpty ? (zh ? "未识别到文字" : "No text detected") : file.text)
                        .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.frame(height:140)
                }.padding().frame(width:380)
            }
            if let draft {
                Button { draft.files.removeAll { $0.id == file.id } } label: { Image(systemName:"xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(zh ? "移除附件" : "Remove file")
            }
        }.padding(9).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
    }
}

struct AttachmentTray: View {
    @Bindable var chat:Conversation
    let zh:Bool
    var body:some View {
        if chat.hasFiles {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(chat.files) { file in AttachmentCard(file:file,zh:zh,draft:chat) }
                    if chat.importing > 0 { ProgressView(zh ? "正在读取…" : "Reading…").controlSize(.small) }
                }
            }.scrollIndicators(.hidden).frame(height:58)
        }
        if let issue = chat.fileIssue {
            HStack {
                Text(issue)
                Button { chat.fileIssue = nil } label: { Image(systemName:"xmark") }.buttonStyle(.plain)
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}
