import SwiftUI

struct Composer: View {
    @Bindable var model: ChatViewModel
    @Bindable var chat: Conversation
    @State private var height = CGFloat(21)
    @State private var selector = false
    @State private var speech = VoiceInput()
    @State private var speakNext = false
    @Environment(\.colorScheme) private var scheme
    private var p: Preferences { model.preferences }
    private var hasText: Bool { !chat.files.isEmpty || ChatTextUtilities.normalizePrompt(chat.draft) != nil }
    private var action: String {
        if chat.busy { return p.l("停止生成","Stop generating") }
        if speech.active { return p.l("完成听写","Finish dictation") }
        if speech.playing { return p.l("停止朗读","Stop reading") }
        return hasText ? p.l("发送","Send") : p.l("语音输入并朗读回复","Voice input and spoken reply")
    }

    var body: some View {
        VStack(spacing: 8) {
            AttachmentTray(chat:chat,zh:p.zh)
            HStack(alignment:.center,spacing: 9) {
                Menu {
                    Button { chat.pickFiles(zh:p.zh) } label: {
                        Label(p.l("添加图片、PDF 或文本文档…","Add Images, PDFs or Text…"),systemImage:"paperclip")
                    }
                    Button { chat.pasteFiles(.general,zh:p.zh,explicit:true) } label: {
                        Label(p.l("粘贴为附件","Paste as Attachment"),systemImage:"doc.on.clipboard")
                    }
                    Divider()
                    if chat.hasFiles || chat.record.messages.contains(where:{ $0.attachments != nil }) {
                        Text(p.l("附件对话仅在端侧处理，工具已停用","On-device file chat · Tools disabled"))
                    } else { ToolSwitches(p:$model.preferences) }
                    Divider()
                    Toggle(p.l("离线模式","Offline mode"),isOn:$model.preferences.offline)
                    if chat.temporary { Text(p.l("临时对话","Temporary chat")) }
                } label: {
                    Image(systemName:"plus").font(.system(size:16,weight:.medium)).frame(width:20,height:28)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().foregroundStyle(.primary)
                    .help(p.l("附件、工具和离线模式","Attachments, tools and offline mode")).accessibilityLabel(p.l("添加附件与工具","Attachments and tools"))
                PromptEditor(text:$chat.draft,height:$height,size:p.font,label:p.l("消息","Message"),
                             placeholder:speech.active ? p.l("正在聆听…","Listening…") : p.l("询问 Axiligence","Ask Axiligence"),
                             pasteFiles:{ chat.pasteFiles($0,zh:p.zh) },send:submit)
                    .frame(maxWidth:.infinity).frame(height:height)
                Button { selector.toggle() } label: {
                    ModelTitle(p:p).font(.system(size:13)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).fixedSize().help(p.l("模型与回答随机性","Model and response randomness"))
                .popover(isPresented:$selector,arrowEdge:chat.record.messages.isEmpty ? .bottom : .top) { ModelPopover(p:$model.preferences) }
                Button {
                    if speech.active { speech.stop() } else { listen(reply:false) }
                } label: {
                    Image(systemName:speech.active ? "mic.fill" : "mic")
                        .font(.system(size:16,weight:.regular)).frame(width:25,height:28)
                        .foregroundStyle(speech.active ? Color.red : .primary)
                }.buttonStyle(.plain).disabled(chat.busy)
                    .accessibilityLabel(p.l("听写","Dictate")).help(p.l("端侧听写","On-device dictation"))
                Button(action:activate) {
                    Image(systemName:chat.busy || speech.playing ? "stop.fill" : speech.active ? "checkmark" : hasText ? "arrow.up" : "waveform")
                        .font(.system(size:14,weight:.semibold)).foregroundStyle(.white)
                        .frame(width:28,height:28)
                        .background(Color(red:0.17,green:0.40,blue:0.78),in:Circle())
                        .contentShape(Circle())
                }.buttonStyle(.plain).disabled(chat.importing > 0 && !chat.busy && !speech.active).accessibilityLabel(action).help(action)
            }
            .padding(.leading,12).padding(.trailing,8).padding(.vertical,8)
            .background {
                let shape = RoundedRectangle(cornerRadius:22,style:.continuous)
                if #available(macOS 26, *) {
                    shape.fill(scheme == .dark ? Color.black.opacity(0.12) : Color.primary.opacity(0.025))
                        .glassEffect(.regular,in:shape)
                } else { shape.fill(.regularMaterial).overlay(shape.stroke(.separator,lineWidth:0.5)) }
            }
            if let failure = ConversationEngine.problem(cloud:p.cloud, offline:p.offline) {
                Text(failure.message(p.zh)).foregroundStyle(.secondary).font(.caption)
            }
            if let problem = speech.issue {
                HStack {
                    Text(problem).font(.caption)
                    Button { speech.issue = nil } label: { Image(systemName:"xmark") }.buttonStyle(.plain)
                }.foregroundStyle(.secondary)
            }
        }.frame(maxWidth:736)
        .onDisappear { speech.stop(); speech.silence() }
        .onChange(of:chat.busy) { old,new in
            if old && !new && speakNext {
                speakNext = false
                if chat.error == nil, let last = chat.record.messages.last, last.role == .assistant {
                    speech.read(last.text,zh:p.zh)
                }
            }
        }
    }
    private func listen(reply:Bool) {
        speech.silence()
        speakNext = reply
        let prefix = chat.draft
        speech.listen(zh:p.zh) { value in chat.draft = prefix + value }
    }
    private func activate() {
        if chat.busy { speakNext = false; chat.stop(); model.save() }
        else if speech.active { speech.stop() }
        else if speech.playing { speech.silence() }
        else if hasText { submit() }
        else { listen(reply:true) }
    }
    private func submit() {
        speech.stop()
        speech.silence()
        model.send(chat)
    }
}

struct ModelTitle: View {
    let p: Preferences
    var body: some View {
        HStack(spacing:4) {
            Text(p.cloud ? "PCC" : p.l("端侧","On Device"))
            Text(p.levelName).foregroundStyle(.secondary)
        }
    }
}

extension Preferences {
    static let levels = [0.0,0.35,0.7,1.0,1.5]
    var level: Int {
        Self.levels.indices.min { abs(Self.levels[$0]-temperature) < abs(Self.levels[$1]-temperature) } ?? 2
    }
    var levelName: String { levelName(at:level) }
    func levelName(at level:Int) -> String {
        (zh ? ["极低","低","标准","高","很高"] : ["Min","Low","Normal","High","Max"])[level]
    }
}

struct ModelPopover: View {
    @Binding var p: Preferences
    @GestureState private var dragPosition: CGFloat?
    private var position: CGFloat { dragPosition ?? CGFloat(p.level) }
    private var preview: Int { Int(position.rounded()) }
    static func position(at x: CGFloat, span: CGFloat) -> CGFloat {
        min(4,max(0,(x-13)/span*4))
    }
    var body: some View {
        VStack(spacing:10) {
            Menu {
                if let block = CloudAccess.block(offline:p.offline) {
                    Button { p.cloud = false } label: {
                        Label(p.l("端侧模型","On Device"),systemImage:p.cloud ? "cpu" : "checkmark")
                    }
                    Text("Private Cloud Compute · " + p.l("不可用","Unavailable")).disabled(true)
                    Text(block.message(p.zh)).disabled(true)
                } else {
                    ModelPicker(p:$p).pickerStyle(.inline)
                }
                Divider()
                Text("Apple Foundation Models")
                Text(p.l("回答随机性","Randomness") + String(format:" · Temperature %.2f",p.temperature))
            } label: {
                Text((p.cloud ? "PCC" : p.l("端侧","On Device")) + "  " + p.levelName(at:preview) + "  ›")
            }
            .menuIndicator(.hidden).menuStyle(.borderlessButton)
            .font(.system(size:15,weight:.medium)).fixedSize().frame(height:21)
            .accessibilityLabel(p.l("选择模型","Select model") + " · " + p.levelName(at:preview))
            GeometryReader { geo in
                let span = max(1,geo.size.width-26)
                let x = 13 + span * position/4
                ZStack(alignment:.leading) {
                    Capsule().fill(.primary.opacity(0.11)).frame(height:24)
                        .overlay(Capsule().strokeBorder(.primary.opacity(0.08),lineWidth:0.5))
                    Capsule().fill(preview == 4 ? Color.purple : Color.blue).frame(width:x+13,height:24)
                    ForEach(0..<5) { i in
                        Circle().fill(.primary.opacity(0.3)).frame(width:4,height:4)
                            .offset(x:11+CGFloat(i)*span/4)
                    }
                    Circle().fill(.white).frame(width:28,height:28).shadow(color:.black.opacity(0.1),radius:2,y:1)
                        .offset(x:x-14)
                }.frame(height:28).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0)
                    .updating($dragPosition) { drag, position, _ in
                        position = Self.position(at:drag.location.x,span:span)
                    }
                    .onEnded { drag in
                        let index = Int(Self.position(at:drag.location.x,span:span).rounded())
                        let value = Preferences.levels[index]
                        if p.temperature != value { p.temperature = value }
                    })
            }.frame(height:28)
            .accessibilityRepresentation {
                Slider(value:Binding(get:{ Double(p.level) },set:{ p.temperature = Preferences.levels[Int($0)] }),
                       in:0...4,step:1) { Text(p.l("回答随机性","Response randomness")) }
                    .accessibilityValue(p.levelName(at:preview))
            }.help(p.l("回答随机性","Response randomness") + String(format:" · Temperature %.2f", p.temperature))
        }.padding(.horizontal,12).padding(.vertical,12).frame(width:280)
            .modifier(SelectorGlass())
    }
}
private struct SelectorGlass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        if #available(macOS 26, *) {
            content.glassEffect(.clear, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
        }
    }
}

struct ModelPicker: View {
    @Binding var p: Preferences
    var body: some View {
        let reason = CloudAccess.block(offline: p.offline)
        Picker(p.l("模型","Model"), selection:Binding(get:{ p.cloud }, set:{ requested in
            if !requested || CloudAccess.block(offline:p.offline) == nil { p.cloud = requested }
        })) {
            Text(p.l("端侧模型","On Device")).tag(false)
            Text(reason == nil ? "Private Cloud Compute" : "Private Cloud Compute · " + p.l("不可用","Unavailable"))
                .tag(true).disabled(reason != nil)
        }.help("Apple Foundation Models")
    }
}

struct ToolSwitches: View {
    @Binding var p: Preferences
    var body: some View {
        Toggle(p.l("计算器","Calculator"),isOn:$p.calculator)
        Toggle(p.l("网页搜索 · 联网","Web search · Network"),isOn:$p.search).disabled(p.offline)
        Toggle(p.l("读取网址 · 联网","Fetch URL · Network"),isOn:$p.fetch).disabled(p.offline)
    }
}

final class InputText: NSTextView {
    // A plain NSTextView may disable the system Paste menu for image-only boards.
    override func performKeyEquivalent(with event:NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "v", pasteFiles?(.general) == true { return true }
        return super.performKeyEquivalent(with:event)
    }
    override func paste(_ sender:Any?) {
        if pasteFiles?(.general) != true { super.paste(sender) }
    }
    private func accepts(_ sender:NSDraggingInfo) -> Bool {
        pasteFiles != nil && sender.draggingPasteboard.availableType(from:[.fileURL,.png,.pdf,.tiff]) != nil
    }
    override func draggingEntered(_ sender:NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : super.draggingEntered(sender)
    }
    override func draggingUpdated(_ sender:NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : super.draggingUpdated(sender)
    }
    override func prepareForDragOperation(_ sender:NSDraggingInfo) -> Bool {
        accepts(sender) || super.prepareForDragOperation(sender)
    }
    override func performDragOperation(_ sender:NSDraggingInfo) -> Bool {
        if accepts(sender) { return pasteFiles?(sender.draggingPasteboard) == true }
        return super.performDragOperation(sender)
    }
    var placeholder = "" { didSet { if oldValue != placeholder { needsDisplay = true } } }
    var showsPlaceholder: Bool { !hasMarkedText() && string.isEmpty }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard showsPlaceholder else { return }
        var point = textContainerOrigin
        point.x += textContainer?.lineFragmentPadding ?? 0
        (placeholder as NSString).draw(at:point,withAttributes:[
            .font:font ?? NSFont.systemFont(ofSize:15), .foregroundColor:NSColor.placeholderTextColor
        ])
    }
    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string,selectedRange:selectedRange,replacementRange:replacementRange)
        needsDisplay = true
    }
    override func unmarkText() {
        super.unmarkText()
        needsDisplay = true
    }
    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true
    }
    var multiline = false
    var pasteFiles: ((NSPasteboard)->Bool)? = nil
    var send: () -> Void = {}
    override func keyDown(with event: NSEvent) {
        if !multiline && (event.keyCode == 36 || event.keyCode == 76) && !hasMarkedText() {
            if event.modifierFlags.contains(.shift) { insertNewline(nil) }
            else { send() }
            return
        }
        super.keyDown(with:event)
    }
}
struct PromptEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    let size: Double
    let label: String
    let placeholder: String
    var multiline = false
    var pasteFiles: ((NSPasteboard)->Bool)? = nil
    var send: () -> Void

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptEditor
        init(_ parent: PromptEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let field = notification.object as? InputText else { return }
            parent.text = field.string
            measure(field)
        }
        func measure(_ field: InputText) {
            guard let manager = field.layoutManager, let container = field.textContainer else { return }
            manager.ensureLayout(for:container)
            let h = min(148,max(ceil(parent.size * 1.35),ceil(manager.usedRect(for:container).height)+2))
            if h != parent.height { parent.height = h }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let field = InputText(frame:.zero)
        field.drawsBackground = false
        field.isRichText = false
        if pasteFiles != nil { field.registerForDraggedTypes([.fileURL,.tiff,.pdf,.png]) }
        field.isAutomaticQuoteSubstitutionEnabled = false
        field.isAutomaticDashSubstitutionEnabled = false
        field.allowsUndo = true
        field.isVerticallyResizable = true
        field.isHorizontallyResizable = false
        field.autoresizingMask = [.width]
        field.textContainer?.widthTracksTextView = true
        field.delegate = context.coordinator
        scroll.documentView = field
        DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        return scroll
    }
    func updateNSView(_ view:NSScrollView,context:Context) {
        guard let field = view.documentView as? InputText else { return }
        context.coordinator.parent = self
        field.multiline = multiline
        field.send = send
        field.pasteFiles = pasteFiles

        field.placeholder = placeholder
        field.setAccessibilityLabel(label)
        if field.font?.pointSize != CGFloat(size) { field.font = .systemFont(ofSize:size) }
        if !field.hasMarkedText() && field.string != text { field.string = text; field.needsDisplay = true }
        let coordinator = context.coordinator
        DispatchQueue.main.async { coordinator.measure(field) }
    }
}
