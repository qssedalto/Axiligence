import SwiftUI

struct ContentView: View {
    @Bindable var model: ChatViewModel
    @State private var columns = NavigationSplitViewVisibility.all
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var searching: Bool
    @State private var renaming: Conversation?
    @State private var removing: Conversation?
    @State private var title = ""
    private var p: Preferences { model.preferences }

    private func group(_ chat: Conversation) -> Int {
        if chat.record.pinned { return 0 }
        let cal = Calendar.current
        if cal.isDateInToday(chat.record.updated) { return 1 }
        if cal.isDateInYesterday(chat.record.updated) { return 2 }
        return 3
    }
    private var labels: [String] {
        p.zh ? ["已置顶","今天","昨天","更早"] : ["Pinned","Today","Yesterday","Earlier"]
    }
    private var filtered: [Conversation] {
        model.chats.filter { chat in
            let r = chat.record
            return (!r.messages.isEmpty || !chat.draft.isEmpty || chat.hasFiles) && (model.query.isEmpty ||
                r.title.localizedCaseInsensitiveContains(model.query) ||
                r.messages.contains { $0.text.localizedCaseInsensitiveContains(model.query) })
        }.sorted { $0.record.updated > $1.record.updated }
    }
    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            sidebar
                .anchorPreference(key:ColumnBounds.self,value:.bounds) { [.sidebar:$0] }
                .navigationSplitViewColumnWidth(min: 195, ideal: 238, max: 330)
        } detail: {
            detail
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .anchorPreference(key:ColumnBounds.self,value:.bounds) { [.detail:$0] }
        }
        .navigationSplitViewStyle(.balanced)
        .toolbarBackground(.hidden, for:.windowToolbar)
        .overlayPreferenceValue(ColumnBounds.self) { anchors in
            if let sidebar = anchors[.sidebar], let detail = anchors[.detail],
               contrast == .standard, columns != .detailOnly {
                GeometryReader { geometry in
                    let edge = geometry[sidebar].maxX
                    let gap = geometry[detail].minX - edge
                    // Inset dividers occupy the last display pixel. Other split
                    // views reserve a separate point between the two columns.
                    let width = gap > 0 ? gap : 1 / max(1,displayScale)
                    if edge > 0 && edge < geometry.size.width && abs(gap) <= 1 {
                        Color(nsColor:.windowBackgroundColor)
                            .opacity(gap > 0 ? 0.98 : 0.8)
                            .frame(width:width)
                            .offset(x:gap > 0 ? edge : edge-width)
                            .ignoresSafeArea(.container,edges:.vertical)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .background(MainWindowChrome())
        .frame(minWidth: 680, minHeight: 470)
        .onChange(of: model.searchRequest) {
            columns = .all
            searching = true
        }
        .alert(p.l("重命名对话","Rename Chat"), isPresented: showing($renaming)) {
            TextField(p.l("标题","Title"), text: $title)
            Button(p.l("取消","Cancel"), role: .cancel) {}
            Button(p.l("保存","Save")) {
                if let text = ChatTextUtilities.normalizePrompt(title) {
                    renaming?.rename(text)
                    model.save()
                }
            }
        }
        .alert(p.l("删除这段对话？","Delete this chat?"), isPresented: showing($removing)) {
            Button(p.l("取消","Cancel"), role: .cancel) {}
            Button(p.l("删除","Delete"), role: .destructive) { if let removing { model.remove(removing) } }
        }
        .alert(p.l("数据读写失败","Data error"), isPresented: showing($model.issue)) {
            Button(p.l("好","OK")) {}
        } message: { Text(model.issue ?? "") }
    }
    @ViewBuilder private var detail: some View {
        if let chat = model.current {
            if let options = chat.writing {
                WritingWorkspaceView(model:model,chat:chat,options:Binding(
                    get:{ chat.writing ?? options },set:{ chat.writing = $0 }))
                    .id(chat.id).navigationTitle(chat.record.title.isEmpty ? (p.zh ? options.feature.info.cn : options.feature.info.en) : chat.record.title)
            } else {
            ChatPane(model: model, chat: chat)
                .navigationTitle(chat.record.title.isEmpty ? p.l("新对话","New Chat") : chat.record.title)
                .toolbar {
                    ToolbarItemGroup {
                        Button { model.newChat() } label: {
                            Label(p.l("新建对话","New Chat"), systemImage: "square.and.pencil")
                        }.help(p.l("新建对话","New Chat") + "  ⌘N")
                        Menu {
                            ExportButtons(model: model, chat: chat)
                            Divider()
                            actions(chat)
                        } label: { Label(p.l("对话选项","Chat Options"), systemImage: "ellipsis.circle") }
                        .disabled(chat.record.messages.isEmpty)
                    }
                }
            }
        } else { ContentUnavailableView(p.l("选择对话","Select a chat"), systemImage: "bubble.left") }
    }
    private var sidebar: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(p.l("搜索对话","Search chats"), text: $model.query).textFieldStyle(.plain).focused($searching)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
            }
            .padding(8).background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12).padding(.top, 8)
            Button { model.newChat() } label: {
                HStack {
                    Label(p.l("新建对话","New Chat"), systemImage: "square.and.pencil")
                    Spacer()
                    Text("⌘N").foregroundStyle(.secondary).font(.caption)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.horizontal,21).padding(.vertical,6)
            VStack(spacing:2) {
                ForEach(WritingFeature.allCases) { feature in
                    WritingLink(feature:feature, zh:p.zh, selected:model.current?.writing?.feature == feature) {
                        model.openWriting(feature)
                    }
                }
            }.padding(.horizontal,10)
            Divider().padding(.horizontal,16)
            let visible = filtered
            List(selection: Binding(get: { model.selected }, set: { if let id = $0 { model.selected = id } })) {
                ForEach(0..<4) { section in
                    let items = visible.filter { group($0) == section }
                    if !items.isEmpty {
                        Section(labels[section]) {
                            ForEach(items) { chat in
                                HStack {
                                    if let feature = chat.writing?.feature {
                                        WritingSymbol(feature:feature).frame(width:16).help(p.l(feature.info.cn,feature.info.en))
                                    } else { Image(systemName:"bubble.left").frame(width:16) }
                                    Text(chat.record.title.isEmpty ? p.l("草稿","Draft") : chat.record.title).lineLimit(1)
                                    Spacer()
                                    if chat.busy { ProgressView().controlSize(.mini) }
                                    if chat.temporary { Image(systemName: "clock.badge.questionmark") }
                                }
                                .padding(.vertical, 4).tag(chat.id).contextMenu { actions(chat) }
                            }
                        }
                    }
                }
            }.listStyle(.sidebar)
            .overlay(alignment: .topLeading) {
                if visible.isEmpty {
                    Text(model.query.isEmpty ? p.l("暂无历史对话","No chats yet") : p.l("未找到对话","No results"))
                        .font(.callout).foregroundStyle(.secondary).padding(.leading,22).padding(.top,14)
                }
            }
            SettingsLink { Label(p.l("设置","Settings"), systemImage: "gearshape") }
                .buttonStyle(.plain).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,21).padding(.bottom,18)
        }
    }
    @ViewBuilder private func actions(_ chat: Conversation) -> some View {
        Button(chat.record.pinned ? p.l("取消置顶","Unpin") : p.l("置顶","Pin")) {
            chat.record.pinned.toggle()
            model.save()
        }
        Button(p.l("重命名","Rename")) { title = chat.record.title; renaming = chat }
        Button(p.l("删除","Delete"), role: .destructive) { removing = chat }
    }
}
func showing<T: Sendable>(_ binding: Binding<T?>) -> Binding<Bool> {
    Binding(get: { binding.wrappedValue != nil }, set: { if !$0 { binding.wrappedValue = nil } })
}
struct ExportButtons: View {
    let model: ChatViewModel
    let chat: Conversation
    var body: some View {
        Menu(model.preferences.l("导出对话","Export Chat")) {
            ForEach(["md","txt","json"], id:\.self) { type in
                Button(type == "md" ? "Markdown" : type.uppercased()) { model.export(chat, type) }
            }
        }
    }
}

// Apply only to windows that explicitly opt in.
struct MainWindowChrome: NSViewRepresentable {
    var transparent = true
    final class Anchor: NSView {
        var transparent = true
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.titlebarSeparatorStyle = .none
            window.titlebarAppearsTransparent = transparent
        }
    }
    func makeNSView(context:Context) -> Anchor {
        let view = Anchor()
        view.transparent = transparent
        return view
    }
    func updateNSView(_ view:Anchor, context:Context) {}
}

private struct ColumnBounds: PreferenceKey {
    enum Column { case sidebar, detail }
    typealias Value = [Column:Anchor<CGRect>]
    static var defaultValue: Value { [:] }
    static func reduce(value:inout Value, nextValue:() -> Value) {
        value.merge(nextValue(),uniquingKeysWith:{ _,new in new })
    }
}
