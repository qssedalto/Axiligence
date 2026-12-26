import SwiftUI
import UniformTypeIdentifiers

struct WritingSymbol: View {
    let feature: WritingFeature
    var body: some View {
        Image(systemName:feature.icon)
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(.primary)
    }
}

struct WritingLink: View {
    let feature: WritingFeature
    let zh, selected: Bool
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action:action) {
            HStack(spacing:9) {
                WritingSymbol(feature:feature).font(.system(size:15)).frame(width:19)
                Text(zh ? feature.info.cn : feature.info.en)
                Spacer()
            }.padding(.horizontal,10).frame(height:31).contentShape(Rectangle())
                .background(selected ? Color.accentColor.opacity(0.17) : Color.primary.opacity(hover ? 0.07 : 0),
                            in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).onHover { hover = $0 }
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct WritingHeaderSymbol: View {
    @State private var active = NSApp.isActive
    let feature: WritingFeature
    var body: some View {
        let glyph = Image(systemName:feature.icon)
            .symbolRenderingMode(.monochrome)
            .font(.system(size:55,weight:.regular))
        // The diagonal pencil leaves the upper-left cyan sector empty when centered.
        let gradient = feature == .creative
            ? AngularGradient(colors:IntelligenceSymbol.colors,center:UnitPoint(x:0.69,y:0.56))
            : IntelligenceSymbol.gradient
        // Smooth the angular gradient at its origin before masking the sharp SF glyph.
        Group {
            if active {
                glyph.hidden().overlay {
                    Rectangle().fill(gradient)
                        .padding(-18).blur(radius:7)
                }.mask(glyph)
            } else {
                glyph.foregroundStyle(.primary)
            }
        }
        .onAppear { active = NSApp.isActive }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in active = true }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)) { _ in active = false }
        .accessibilityHidden(true)
        .padding(.bottom,6)
    }
}

struct WritingWorkspaceView: View {
    @Bindable var model: ChatViewModel
    @Bindable var chat: Conversation
    @Binding var options: WritingOptions
    @State private var comparison = 0
    private var info: WritingPromptRegistry.Entry { options.feature.info }
    private var p: Preferences { model.preferences }
    private var source: String { chat.record.messages.first?.text ?? chat.draft }
    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:18) {
                        VStack(spacing:6) {
                            WritingHeaderSymbol(feature:options.feature)
                            Text(p.l(info.cn,info.en)).font(.system(size:26,weight:.semibold))
                            Text(p.l(info.subtitle,info.intro)).foregroundStyle(.secondary)
                        }.padding(.top,geo.size.height > 600 ? 24 : 2)
                        VStack(alignment:.leading,spacing:12) {
                            controls(wide:geo.size.width > 600)
                            editor(height:min(310,max(156,geo.size.height * 0.30)))
                        }
                        if let error = chat.error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                        if chat.busy || !chat.result.isEmpty { output(wide:geo.size.width > 640).id("output") }
                        Label("Apple Foundation Models · " + p.l("设备端","On Device"),systemImage:"cpu")
                            .font(.caption).foregroundStyle(.secondary).help(info.requirement)
                    }.frame(maxWidth:730).padding(.horizontal,24).padding(.vertical,22)
                        .frame(maxWidth:.infinity)
                }.onChange(of:chat.busy) { _,busy in
                    if busy { comparison = 0; proxy.scrollTo("output",anchor:.bottom) }
                }
            }
        }
        .toolbar {
            Button { model.newChat() } label: { Label(p.l("新建对话","New Chat"),systemImage:"square.and.pencil") }
        }
    }

    private func controls(wide:Bool) -> some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:14),count:wide ? 3 : 2),spacing:10) {
            Picker(options.feature == .creative ? p.l("体裁","Genre") : p.l("模式","Mode"),selection:$options.modeID) {
                ForEach(info.modes) { mode in Text(mode.name(p.zh)).tag(mode.id) }
            }.help(options.mode.description(p.zh))
            ForEach(options.fields,id:\.self) { field in
                let labels = field.labels(p.zh)
                Picker(labels[0],selection:$options[dynamicMember:field.path]) {
                    ForEach(1..<labels.count,id:\.self) { i in Text(labels[i]).tag(i-1) }
                }
            }
            if options.length == 4 {
                TextField(p.l("目标字数（约）","Target (approx.)"),value:$options.target,format:.number)
                    .textFieldStyle(.roundedBorder)
            }
        }.disabled(chat.busy)
    }

    private func editor(height:CGFloat) -> some View {
        VStack(spacing:10) {
            PromptEditor(text:$chat.draft,height:.constant(height),size:p.font,label:p.l("原文","Source"),
                         placeholder:p.l(info.hint,info.placeholder),multiline:true,send:{})
                .frame(height:height).disabled(chat.busy)
            Divider()
            HStack(spacing:12) {
                Group {
                    Button {
                        if let value = NSPasteboard.general.string(forType:.string) { chat.draft += value }
                    } label: { Label(p.l("粘贴","Paste"),systemImage:"doc.on.clipboard") }
                    .help(p.l("粘贴到末尾","Append clipboard"))
                    Button(action:load) { Label(p.l("导入文件","Import"),systemImage:"doc.badge.plus") }
                        .help(p.l("导入 TXT、Markdown 或 RTF","Import TXT, Markdown or RTF"))
                    Button { chat.draft = "" } label: { Label(p.l("清空","Clear"),systemImage:"trash") }
                        .help(p.l("清空输入","Clear input")).disabled(chat.draft.isEmpty)
                }.labelStyle(.iconOnly).buttonStyle(.borderless).disabled(chat.busy)
                Spacer()
                Text("\(chat.draft.count)" + p.l(" 字"," chars")).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                if chat.busy {
                    Button { chat.stop() } label: { Label(p.l("停止","Stop"),systemImage:"stop.fill") }
                } else {
                    Button { model.write(chat) } label: {
                        Label(p.l("开始生成","Generate"),systemImage:"arrow.up")
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(ChatTextUtilities.normalizePrompt(chat.draft) == nil || (options.length == 4 && options.target < 1))
                }
            }
        }.padding(14).background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(.separator,lineWidth:0.6))
    }

    private func output(wide:Bool) -> some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                if chat.busy {
                    ProgressView().controlSize(.small)
                    Text(chat.progressLabel)
                } else {
                    Picker("",selection:$comparison) {
                        Text(p.l("结果","Result")).tag(0)
                        Text(p.l("对照","Compare")).tag(1)
                        Text(p.l("差异","Changes")).tag(2)
                    }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:240)
                    Spacer()
                    Button { copyText(chat.result) } label: { Label(p.l("复制","Copy"),systemImage:"doc.on.doc") }
                        .labelStyle(.iconOnly).help(p.l("复制结果","Copy result"))
                    Menu {
                        Button(p.l("重新生成","Regenerate")) {
                            chat.draft = source
                            if let saved = chat.record.writing { options = saved }
                            model.write(chat)
                        }
                        Button(p.l("保存为对话","Save as Chat")) { model.saveAsChat(chat) }
                        Button(p.l("替换输入","Replace Input")) { chat.draft = chat.result }
                        Divider()
                        Button(p.l("导出 TXT","Export TXT")) { export("txt") }
                        Button(p.l("导出 Markdown","Export Markdown")) { export("md") }
                    } label: { Image(systemName:"ellipsis.circle") }.menuIndicator(.hidden).fixedSize()
                        .accessibilityLabel(p.l("结果操作","Result actions"))
                }
            }
            if comparison == 2 {
                WritingDifference(before:source,after:chat.result,size:p.font)
            } else if comparison == 1 {
                let layout = wide ? AnyLayout(HStackLayout(alignment:.top,spacing:20)) : AnyLayout(VStackLayout(alignment:.leading,spacing:16))
                layout {
                    column(p.l("原文","Original"),source)
                    column(p.l("结果","Result"),chat.result)
                }
            } else if RichText.needsRendering(chat.result) {
                RichText(text:chat.result,size:p.font,zh:p.zh,streaming:chat.busy)
            } else {
                Text(chat.result).font(.system(size:p.font)).lineSpacing(4).textSelection(.enabled)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(6)
    }
    private func column(_ label:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(label).font(.headline).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled).font(.system(size:p.font)).lineSpacing(4)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func load() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText,.rtf,UTType(filenameExtension:"md") ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = url.pathExtension.lowercased() == "rtf" ?
                try NSAttributedString(url:url,options:[.documentType:NSAttributedString.DocumentType.rtf],documentAttributes:nil).string :
                try String(contentsOf:url,encoding:.utf8)
            chat.draft += (chat.draft.isEmpty ? "" : "\n") + text
        } catch { model.issue = error.localizedDescription }
    }
    private func export(_ ext:String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Axiligence." + ext
        panel.allowedContentTypes = [UTType(filenameExtension:ext) ?? .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try chat.result.write(to:url,atomically:true,encoding:.utf8) }
        catch { model.issue = error.localizedDescription }
    }
}

private struct WritingDifference: View {
    let before, after: String
    let size: Double
    var body: some View {
        Text(Self.diff(before,after)).font(.system(size:size)).textSelection(.enabled).lineSpacing(4)
    }
    static func diff(_ before:String,_ after:String) -> AttributedString {
        // Bound the edit-distance work on long documents by grouping text.
        let width = max(1,(before.count+after.count)/1800)
        func tokens(_ text:String) -> [String] {
            var rest = text[...]
            var parts = [String]()
            while !rest.isEmpty {
                let part = rest.prefix(width)
                parts.append(String(part))
                rest = rest[part.endIndex...]
            }
            return parts
        }
        let a = tokens(before), b = tokens(after)
        let changes = b.difference(from:a)
        var removed = Set<Int>(), added = Set<Int>()
        for change in changes {
            switch change {
            case .insert(let n,_,_): added.insert(n)
            case .remove(let n,_,_): removed.insert(n)
            }
        }
        var result = AttributedString()
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if removed.contains(i) {
                var run = AttributedString(a[i])
                run.foregroundColor = .red
                run.strikethroughStyle = .single
                result += run
                i += 1
            } else if added.contains(j) {
                var run = AttributedString(b[j])
                run.foregroundColor = .green
                result += run
                j += 1
            } else if i < a.count && j < b.count {
                result += AttributedString(a[i])
                i += 1
                j += 1
            } else { break }
        }
        return result
    }
}
