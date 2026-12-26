import SwiftUI

@MainActor @Observable final class HelpRoute {
    var page = "index"
    var request = 0
    var focus = 0
    func open(_ id:String, using openWindow:OpenWindowAction) {
        page = id
        request += 1
        openWindow(id:"help-center")
    }
}

struct HelpCommands: Commands {
    let route:HelpRoute
    let zh:Bool
    @Environment(\.openWindow) private var openWindow
    var body:some Commands {
        CommandGroup(replacing:.help) {
            Button(AppShortcut.help.title(zh)) { route.open("index",using:openWindow) }
                .keyboardShortcut(AppShortcut.help.key)
            Divider()
            Button(zh ? "快速入门" : "Quick Start") { route.open("getting-started",using:openWindow) }
            Button(zh ? "模型与功能指南" : "Models and Features") { route.open("models",using:openWindow) }
            Button(zh ? "键盘快捷键" : "Keyboard Shortcuts") { route.open("shortcuts",using:openWindow) }
            Button(zh ? "故障排除" : "Troubleshooting") { route.open("troubleshooting",using:openWindow) }
            Divider()
            Button(zh ? "关于 Axiligence" : "About Axiligence") { route.open("about",using:openWindow) }
        }
    }
}

struct HelpCenter: View {
    let p:Preferences
    let route:HelpRoute
    @State private var reader:HelpReader
    init(p:Preferences,route:HelpRoute,reader:HelpReader = HelpReader()) {
        self.p = p
        self.route = route
        _reader = State(initialValue:reader)
    }
    @FocusState private var searching:Bool
    @State private var sidebar = true
    @State private var visible:Int?
    @ScaledMetric private var base:CGFloat = 15
    private var zh:Bool { p.zh }
    private var fontSize:CGFloat { base * p.font / 15 }

    var body:some View {
        @Bindable var reader = reader
        HStack(spacing:0) {
            if sidebar {
                VStack(spacing:10) {
                    HStack {
                        Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                        TextField(p.l("搜索帮助","Search Help"),text:$reader.query)
                            .textFieldStyle(.plain).focused($searching)
                            .onSubmit {
                                if let first = reader.matches.first { reader.visit(first.topic.id,first.section.id) }
                            }
                        if !reader.query.isEmpty {
                            Button { reader.query = "" } label:{ Image(systemName:"xmark.circle.fill") }
                                .buttonStyle(.plain).accessibilityLabel(p.l("清除搜索","Clear search"))
                        }
                    }.padding(8).background(.quaternary.opacity(0.5),in:RoundedRectangle(cornerRadius:9))
                        .padding(.horizontal,12).padding(.top,12)
                    navigation
                }.frame(width:235).background(.regularMaterial,ignoresSafeAreaEdges:.vertical)
            }
            article.padding(.top,1).clipped()
        }
        .frame(minWidth:650,minHeight:420)
        .toolbarBackground(.visible,for:.windowToolbar)
        .background(MainWindowChrome(transparent:false))
        .navigationTitle(AppShortcut.help.title(zh))
        .toolbar {
            ToolbarItemGroup(placement:.navigation) {
                Button { sidebar.toggle() } label: { Label(p.l("切换目录","Toggle sidebar"),systemImage:"sidebar.left") }
                Button { reader.goBack() } label: { Label(p.l("后退","Back"),systemImage:"chevron.left") }.disabled(reader.back.isEmpty)
                Button { reader.goForward() } label: { Label(p.l("前进","Forward"),systemImage:"chevron.right") }.disabled(reader.forward.isEmpty)
            }
            ToolbarItem {
                Menu {
                    ForEach(reader.sections) { part in
                        Button(part.heading) { reader.visit(reader.location.page,part.id) }
                    }
                } label: { Label(p.l("本章目录","Contents"),systemImage:"list.bullet") }.accessibilityLabel(p.l("本章目录","Contents"))
            }
        }
        .onAppear { reader.load(zh:zh); navigate() }
        .onDisappear { reader.release() }
        .onChange(of:route.request) { navigate() }
        .onChange(of:route.focus) { sidebar = true; searching = true }
        .onChange(of:zh) { reader.load(zh:zh) }
        .onChange(of:reader.query) { reader.search() }
    }
    private func navigate() {
        reader.query = ""
        reader.visit(route.page)
    }
    @ViewBuilder private var navigation:some View {
        if reader.keyword.isEmpty {
            let topics = reader.library?.topics ?? []
            let groups = zh ? ["入门","写作","功能","设置与支持"] : ["Essentials","Writing","Features","Settings & Support"]
            List(selection:Binding<String?>(get:{ reader.location.page },set:{ if let id = $0 { reader.visit(id) } })) {
                ForEach(0..<4) { i in
                    let ranges = [0..<4,4..<9,9..<14,14..<20]
                    Section(groups[i]) {
                        ForEach(topics.indices.filter { ranges[i].contains($0) },id:\.self) { n in
                            let topic = topics[n]
                            Label(topic.title(zh),systemImage:topic.icon).tag(topic.id)
                        }
                    }
                }
            }.listStyle(.sidebar).scrollContentBackground(.hidden)
        } else {
            List {
                ForEach(reader.matches) { match in
                    Button { reader.visit(match.topic.id,match.section.id) } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(match.topic.title(zh)).font(.caption).foregroundStyle(.secondary)
                            Text(mark(match.section.heading)).lineLimit(2)
                            if let preview = match.preview(reader.keyword) {
                                Text(mark(preview)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.listStyle(.sidebar).scrollContentBackground(.hidden)
                .overlay {
                    if reader.matches.isEmpty { Text(p.l("没有匹配的内容","No results")).foregroundStyle(.secondary) }
                }
        }
    }

    private var article:some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:22) {
                    if let issue = reader.problem { Text(issue).foregroundStyle(.secondary) }
                    ForEach(reader.sections) { part in
                        VStack(alignment:.leading,spacing:12) {
                            if part.id == 0 {
                                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:56,height:56).accessibilityHidden(true)
                            }
                            Text(mark(part.heading)).font(.system(size:fontSize * (part.id == 0 ? 1.78 : 1.26),weight:.semibold))
                                .accessibilityAddTraits(.isHeader)
                            ForEach(part.blocks.indices,id:\.self) { i in block(part.blocks[i]) }
                        }.frame(maxWidth:.infinity,alignment:.leading).id(part.id)
                    }
                }.scrollTargetLayout().font(.system(size:fontSize)).lineSpacing(4).textSelection(.enabled)
                    .frame(maxWidth:730,alignment:.leading).padding(30).frame(maxWidth:.infinity)
            }
            .scrollPosition(id:$visible,anchor:.top)
            .onScrollPhaseChange { _,phase in
                if phase == .idle, let visible { reader.track(visible) }
            }
            .onChange(of:reader.revision,initial:true) {
                proxy.scrollTo(reader.location.section,anchor:.top)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }

    @ViewBuilder private func block(_ value:String) -> some View {
        if value == "{{runtime}}" {
            HelpRuntime(p:p)
        } else if value.hasPrefix("~~~") {
            let code = value.components(separatedBy:"\n").dropFirst().dropLast().joined(separator:"\n")
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Text("Shell").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button { copyText(code) } label: { Label(p.l("复制代码","Copy code"),systemImage:"doc.on.doc") }
                }
                Text(mark(code)).font(.system(size:fontSize-1,design:.monospaced)).fixedSize(horizontal:false,vertical:true)
            }.padding(12).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:10))
        } else if value.hasPrefix("|") {
            Grid(alignment:.leading,horizontalSpacing:20,verticalSpacing:8) {
                let rows = value.components(separatedBy:"\n")
                ForEach(rows.indices,id:\.self) { i in
                    if i != 1 {
                        GridRow {
                            ForEach(Array(rows[i].split(separator:"|").enumerated()),id:\.offset) { _,cell in
                                Text(mark(String(cell))).fontWeight(i == 0 ? .semibold : .regular)
                            }
                        }
                    }
                }
            }.padding(14).frame(maxWidth:.infinity,alignment:.leading)
                .background(.quaternary.opacity(0.45),in:RoundedRectangle(cornerRadius:10))
        } else {
            let text = value.components(separatedBy:"\n").map { $0.hasPrefix("* ") ? "• " + $0.dropFirst(2) : $0 }.joined(separator:"\n")
            Text(mark(text,markdown:true)).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func mark(_ string:String,markdown:Bool = false) -> AttributedString {
        var text = markdown ? (try? AttributedString(markdown:string,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(string) : AttributedString(string)
        let key = reader.keyword
        if !key.isEmpty {
            var start = text.startIndex
            while start < text.endIndex, let range = text[start...].range(of:key,options:[.caseInsensitive,.diacriticInsensitive]), !range.isEmpty {
                text[range].backgroundColor = .yellow
                text[range].foregroundColor = .black
                start = range.upperBound
            }
        }
        return text
    }
}

private struct HelpRuntime:View {
    let p:Preferences
    var body:some View {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"
        let build = bundle.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"
        let modes = WritingFeature.allCases.map { p.l($0.info.cn,$0.info.en) }
        VStack(alignment:.leading,spacing:8) {
            Text("Axiligence \(version) · Build \(build)").bold()
            Text(ProcessInfo.processInfo.operatingSystemVersionString)
            Text(bundle.bundleIdentifier ?? "—")
            Text(p.l("界面语言 · 简体中文","Interface · English"))
            Text("Apple Foundation Models · " + (ConversationEngine.problem(cloud:false)?.message(p.zh) ?? p.l("端侧可用","On Device available")))
            Text("Private Cloud Compute · " + (CloudAccess.block(offline:p.offline)?.message(p.zh) ?? p.l("可用","Available")))
            Text(p.l("写作工作区","Writing workspaces") + " · " + modes.joined(separator:" · "))
            Text(p.l("可用工具","Enabled tools") + " · " + (p.calculator ? p.l("计算器","Calculator") : "") +
                 (p.search && !p.offline ? p.l(" 网页搜索"," Web search") : "") +
                 (p.fetch && !p.offline ? p.l(" 读取网址"," Fetch URL") : "") +
                 (!p.calculator && (p.offline || (!p.search && !p.fetch)) ? p.l("未开启","None") : ""))
        }.font(.callout).padding(14).frame(maxWidth:.infinity,alignment:.leading)
            .background(.quaternary.opacity(0.5),in:RoundedRectangle(cornerRadius:10))
    }
}
