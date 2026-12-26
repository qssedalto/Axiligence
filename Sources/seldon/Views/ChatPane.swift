import SwiftUI
import UniformTypeIdentifiers

struct HomeHeroView: View {
    let greeting: String

    var body: some View {
        VStack(spacing: 6) {
            IntelligenceSymbol()
                .frame(height: 72)
            Text(greeting)
                .font(.system(size:31,weight:.medium))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.70)
                .frame(maxWidth:.infinity)
                .frame(height:76,alignment:.center)
                .accessibilityAddTraits(.isHeader)
                .help(greeting)
        }
        .frame(maxWidth:736)
        .padding(.horizontal,26)
        .padding(.bottom,12)
    }
}

struct ChatPane: View {
    @Bindable var model: ChatViewModel
    @Bindable var chat: Conversation
    @State private var dropping = false
    @State private var follow = true
    @State private var editing: Int?
    @State private var revised = ""
    var p: Preferences { model.preferences }
    var body: some View {
        VStack(spacing: 0) {
            if chat.record.messages.isEmpty {
                HomeHeroView(greeting:chat.greeting.render(zh:p.zh,name:p.name,custom:p.greeting))
            } else {
                transcript.id(chat.id)
            }
            Composer(model:model,chat:chat)
                .id(chat.id)
                .padding(.horizontal,26)
                .padding(.bottom,chat.record.messages.isEmpty ? 56 : 20)
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
        .contentShape(Rectangle())
        .overlay { if dropping { RoundedRectangle(cornerRadius:16).stroke(Color.accentColor,lineWidth:2).padding(6).allowsHitTesting(false) } }
        .onDrop(of:[UTType.fileURL,.image,.pdf],isTargeted:$dropping) { chat.drop($0,zh:p.zh) }
        .onChange(of:chat.id) {
            follow = true
            editing = nil
            revised = ""
        }
        .sheet(isPresented: showing($editing)) {
            VStack(alignment:.leading, spacing:14) {
                Text(p.l("编辑并重新发送","Edit and resend")).font(.headline)
                TextEditor(text:$revised).font(.system(size:p.font)).frame(width:420,height:145)
                Text(p.l("将替换此消息和之后的回复。","This replaces the message and all later replies.")).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button(p.l("取消","Cancel")) { editing = nil }.keyboardShortcut(.cancelAction)
                    Button(p.l("发送","Send")) {
                        model.retry(chat, at: editing, replacement: revised)
                        editing = nil
                    }.disabled(ChatTextUtilities.normalizePrompt(revised) == nil).keyboardShortcut(.defaultAction)
                }
            }.padding(20)
        }
    }
    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment:.leading, spacing:21) {
                    ForEach(chat.record.messages) { message in
                        row(message)
                    }
                    if chat.busy && (chat.status.waiting || !chat.status.active.isEmpty) {
                        StatusLabel(status: chat.status, preferences: p)
                    }
                    if let error = chat.error { Text(error).foregroundStyle(.secondary).textSelection(.enabled) }
                    if !chat.busy && (chat.error != nil || chat.record.messages.last?.role == .user) {
                        Button(p.l("重试","Retry")) { model.retry(chat) }
                    }
                    Color.clear.frame(height:1).id("end")
                }.frame(maxWidth:740).padding(.horizontal,30).padding(.vertical,20).frame(maxWidth:.infinity)
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height - $0.visibleRect.maxY } action: { old,new in
                if new < 36 { follow = true }
            }
            .onScrollPhaseChange { _,phase,context in
                if phase == .interacting || phase == .tracking { follow = false }
                if phase == .idle {
                    let g = context.geometry
                    follow = g.contentSize.height - g.visibleRect.maxY < 36
                }
            }
            .onAppear { proxy.scrollTo("end",anchor:.bottom) }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _,_ in
                if follow { proxy.scrollTo("end",anchor:.bottom) }
            }
            .onChange(of: chat.busy) { _,busy in
                if busy { follow = true }
                if follow { proxy.scrollTo("end",anchor:.bottom) }
            }
            .overlay(alignment:.bottom) {
                if !follow {
                    Button { follow = true; proxy.scrollTo("end",anchor:.bottom) } label: {
                        Image(systemName:"arrow.down.circle.fill").font(.title)
                    }.buttonStyle(.plain).accessibilityLabel(p.l("滚动到底部","Scroll to bottom"))
                }
            }
        }
    }
    private func row(_ m: ChatMessage) -> some View {
        let user = m.role == .user
        let last = m.id == chat.record.messages.last?.id
        return VStack(alignment: user ? .trailing : .leading, spacing: 8) {
            ForEach(m.toolNotices.indices, id:\.self) { index in
                let parts = m.toolNotices[index].split(separator:"\n",maxSplits:1)
                DisclosureGroup(String(parts.first ?? "") + (parts.last?.hasPrefix("⚠") == true ? "  ⚠" : "  ✓")) {
                    Text(String(parts.last ?? "")).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                }.foregroundStyle(.secondary)
            }
            ForEach(m.attachments ?? []) { file in AttachmentCard(file:file,zh:p.zh) }
            if !m.text.isEmpty {
                if user {
                    Text(m.text).textSelection(.enabled).font(.system(size:p.font))
                        .padding(.horizontal,16).padding(.vertical,11)
                        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius:17))
                        .padding(.leading,40)
                } else if !RichText.needsRendering(m.text) {
                    Text(m.text).textSelection(.enabled).font(.system(size:p.font)).lineSpacing(4)
                } else { RichText(text:m.text, size:p.font, zh:p.zh, streaming:last && chat.busy) }
                HStack(spacing:13) {
                    Button { copyText(m.text) } label: { Label(p.l("复制","Copy"),systemImage:"doc.on.doc") }
                    if user {
                        Button { revised = m.text; editing = chat.record.messages.firstIndex { $0.id == m.id } }
                        label: { Label(p.l("编辑","Edit"),systemImage:"pencil") }.disabled(chat.busy)
                    } else if last && !chat.busy {
                        Button { model.retry(chat) } label: { Label(p.l("重新生成","Regenerate"),systemImage:"arrow.clockwise") }
                    }
                }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }.frame(maxWidth:.infinity,alignment:user ? .trailing : .leading)
    }
}

func copyText(_ text:String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text,forType:.string)
}

struct StatusLabel: View {
    let status: GenerationStatusService
    let preferences: Preferences
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let animate = !reduce && preferences.animations
        HStack {
            Image(systemName:"sparkle").foregroundStyle(LinearGradient(colors:[IntelligenceSymbol.colors[6], IntelligenceSymbol.colors[7], IntelligenceSymbol.colors[1]],startPoint:.topLeading,endPoint:.bottomTrailing))
                .symbolEffect(.breathe, isActive:animate)
            Text(status.active.isEmpty ? status.word : preferences.l("正在调用 ","Running ") + status.active.joined(separator:", "))
                .contentTransition(.opacity).animation(animate ? .easeInOut(duration:0.25) : nil,value:status.word)
            if preferences.elapsed {
                TimelineView(.periodic(from:status.started,by:0.1)) { frame in
                    Text(String(format:"%.1f s",frame.date.timeIntervalSince(status.started))).monospacedDigit().font(.caption)
                }
            }
        }.foregroundStyle(.secondary)
    }
}

// Native SF Symbol for the Apple Intelligence feature. The gradient follows
// the ribbon clockwise, from magenta at the right through pink and blue.
struct IntelligenceSymbol: View {
    // sRGB samples from Apple智能.png, clockwise from the right edge.
    static let colors: [Color] = [
        (225,60,251), (250,43,217), (254,97,195), (198,49,251),
        (35,162,252), (4,247,249), (22,174,251), (126,71,251), (225,60,251)
    ].map { Color(.sRGB, red:Double($0.0)/255, green:Double($0.1)/255, blue:Double($0.2)/255) }
    static let gradient = AngularGradient(colors:colors,center:.center)
    var body: some View {
        Image(systemName:"apple.intelligence")
            .font(.system(size:55,weight:.regular))
            .foregroundStyle(Self.gradient)
            .accessibilityLabel("Apple Intelligence")
            .help("Apple Intelligence · Apple Foundation Models")
            .padding(.bottom,6)
    }
}
