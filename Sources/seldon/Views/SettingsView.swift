import SwiftUI

struct SettingsView: View {
    @Bindable var model: ChatViewModel
    let helpRoute:HelpRoute
    @Environment(\.openWindow) private var openWindow
    @State private var section: Int? = 0
    @State private var clear = false
    private var p: Preferences { model.preferences }
    private var names: [String] {
        p.zh ? ["通用","外观","个性化","模型","工具","隐私与数据","快捷键","关于"] :
            ["General","Appearance","Personalization","Model","Tools","Privacy & Data","Shortcuts","About"]
    }
    private let symbols = ["gearshape","circle.lefthalf.filled","person","cpu","wrench.and.screwdriver","hand.raised","keyboard","info.circle"]
    var body: some View {
        NavigationSplitView {
            List(selection:$section) {
                ForEach(names.indices,id:\.self) { i in Label(names[i],systemImage:symbols[i]).tag(i) }
            }.navigationSplitViewColumnWidth(178)
        } detail: {
            Form { page }.formStyle(.grouped).navigationTitle("Axiligence · " + names[section ?? 0])
        }.frame(width:700,height:490)
            .alert(p.l("清除所有本地聊天记录？","Clear local chat history?"),isPresented:$clear) {
                Button(p.l("取消","Cancel"),role:.cancel) {}
                Button(p.l("清除","Clear"),role:.destructive) { model.clear() }
            }
    }
    @ViewBuilder private var page: some View {
        let b = $model.preferences
        switch section ?? 0 {
        case 0:
            Button { helpRoute.open("index",using:openWindow) } label: {
                Label(AppShortcut.help.title(p.zh),systemImage:"questionmark.circle")
            }
            Picker(p.l("应用语言","Language"),selection:b.language) {
                Text(p.l("跟随系统","System")).tag("system")
                Text("简体中文").tag("zh")
                Text("English").tag("en")
            }
            Toggle(p.l("启动时恢复上次对话","Reopen last chat on launch"),isOn:b.restore)
            Toggle(p.l("默认创建临时对话","Make new chats temporary"),isOn:b.temporary)
        case 1:
            Picker(p.l("外观","Appearance"),selection:b.theme) {
                Text(p.l("系统","System")).tag("system")
                Text(p.l("浅色","Light")).tag("light")
                Text(p.l("深色","Dark")).tag("dark")
            }.pickerStyle(.segmented)
            Slider(value:b.font,in:12...24,step:1) { Text(p.l("字号 ","Font size ") + String(Int(p.font))) }
            Toggle(p.l("启用动画","Enable animations"),isOn:b.animations)
        case 2:
            TextField(p.l("称呼","Name"),text:b.name)
            Section(p.l("欢迎页","Welcome")) {
                Toggle(p.l("随机欢迎词","Random greeting"),isOn:b.random)
                Toggle(p.l("按时间问候","Time-aware greetings"),isOn:b.time)
                Toggle(p.l("按星期问候","Weekday greetings"),isOn:b.week)
                TextField(p.l("自定义欢迎词","Custom greeting"),text:b.greeting,prompt:Text("{name} · {weekday}"))
            }
            Section(p.l("模型等待","While waiting")) {
                Toggle(p.l("动态等待词","Rotate status"),isOn:b.dynamic)
                Toggle(p.l("显示等待时间","Show elapsed time"),isOn:b.elapsed)
                TextField(p.l("自定义等待词，每行一条","Custom status, one per line"),text:b.status,axis:.vertical).lineLimit(2...5)
            }
        case 3:
            LabeledContent(p.l("提供方","Provider"),value:"Apple Foundation Models")
            ModelPicker(p:b)
            if let block = CloudAccess.block(offline:p.offline) {
                Label("Private Cloud Compute · " + block.message(p.zh), systemImage:"lock").foregroundStyle(.secondary)
            } else if p.cloud { Text(p.l("请求将发送至 Apple 私有云计算。","Requests go to Apple Private Cloud Compute.")) }
            if !p.cloud, let issue = ConversationEngine.problem(cloud:false) { Text(issue.message(p.zh)) }
            Slider(value:b.temperature,in:0...2,step:0.1) { Text(String(format:"Temperature  %.1f",p.temperature)) }
            TextField(p.l("系统提示词","System prompt"),text:b.instructions,axis:.vertical).lineLimit(4...9)
        case 4:
            ToolSwitches(p:b)
            Section("YAML") {
                Text(p.config.isEmpty ? Preferences.standardConfig ?? "—" : p.config).textSelection(.enabled)
                HStack {
                    Button(p.l("选择配置…","Choose file…")) {
                        let panel = NSOpenPanel()
                        panel.allowedContentTypes = [.yaml]
                        if panel.runModal() == .OK, let url = panel.url { model.preferences.config = url.path }
                    }
                    Button(p.l("恢复默认","Reset")) { model.preferences.config = "" }
                }
                Text(p.l("仅允许内置脚本及参数格式。联网工具可能发送查询和网址。","Only bundled scripts and argument formats are allowed. Network tools can send queries and URLs.")).foregroundStyle(.secondary)
            }
            Stepper(p.l("超时 ","Timeout ") + "\(Int(p.timeout)) s",value:b.timeout,in:2...120)
        case 5:
            Toggle(p.l("离线模式","Offline mode"),isOn:b.offline)
            Toggle(p.l("本地保存对话","Save chats locally"),isOn:b.persist)
            Text(p.l("关闭保存后，新对话为临时对话。已保存的文件仍会保留。","With saving off, new chats are temporary. Existing files are retained.")).foregroundStyle(.secondary)
            if let chat = model.current { ExportButtons(model:model,chat:chat).disabled(chat.record.messages.isEmpty) }
            Button(p.l("清除聊天记录…","Clear chat history…"),role:.destructive) { clear = true }
        case 6:
            ForEach(AppShortcut.allCases,id:\.self) { item in
                LabeledContent(item.title(p.zh),value:item.display)
            }
        default:
            VStack(spacing:9) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:100,height:100)
                Text("Axiligence").font(.title.bold())
                Text(p.l("智能，尽在掌握。","Intelligence, entirely yours."))
                Text(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "Development")
                    .foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity)
            LabeledContent(p.l("模型提供方","Model provider"),value:"Apple Foundation Models")
            Link("Seldon · Dominic White (@singe)", destination:URL(string:"https://github.com/singe/seldon")!)
            Text(p.l("上游未附独立许可文件。保留原作者权利。","No standalone license was supplied upstream. Original rights reserved."))
            Button(p.l("第三方许可证","Third-party licenses")) {
                if let url = Resources.bundle.resourceURL { NSWorkspace.shared.open(url.appendingPathComponent("Renderer/Licenses")) }
            }
        }
    }
}
