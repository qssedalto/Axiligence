import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
}

struct AxiligenceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var helpRoute = HelpRoute()
    @State private var model = ChatViewModel()
    var body: some Scene {
        let p = model.preferences
        Window("Axiligence", id: "main") {
            ContentView(model: model).preferredColorScheme(p.scheme)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in model.save() }
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1080, height: 720)
        .commands {
            HelpCommands(route:helpRoute,zh:p.zh)
            CommandGroup(replacing: .newItem) {
                Button(p.l("新建对话","New Chat")) { model.newChat() }.keyboardShortcut(AppShortcut.newChat.key)
                Button(p.l("搜索对话","Search Chats")) {
                    if NSApp.keyWindow?.identifier?.rawValue == "help-center" { helpRoute.focus += 1 }
                    else { model.searchRequest += 1 }
                }.keyboardShortcut(AppShortcut.search.key)
                Button(p.l("停止生成","Stop Generating")) {
                    model.current?.stop()
                    model.save()
                }.keyboardShortcut(AppShortcut.stop.key).disabled(model.current?.busy != true)
            }
            CommandGroup(replacing: .appInfo) {
                Button(p.l("关于 Axiligence","About Axiligence")) {
                    NSApp.orderFrontStandardAboutPanel(options: [.applicationName:"Axiligence",
                        .credits:NSAttributedString(string: p.l("智能，尽在掌握。","Intelligence, entirely yours.") + "\nApple Foundation Models\nBased on Seldon by @singe")])
                }
            }
        }
        Window(AppShortcut.help.title(p.zh),id:"help-center") {
            HelpCenter(p:p,route:helpRoute).preferredColorScheme(p.scheme)
        }
        .defaultSize(width:900,height:640)
        .windowToolbarStyle(.unified)
        .restorationBehavior(.disabled)
        Settings {
            SettingsView(model:model,helpRoute:helpRoute).preferredColorScheme(p.scheme)
        }
    }
}
extension Preferences {
    var scheme: ColorScheme? { theme == "dark" ? .dark : theme == "light" ? .light : nil }
}
