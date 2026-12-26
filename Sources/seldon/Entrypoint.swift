import Foundation

public enum AxiligenceEntrypoint {
    // Start AppKit from the process entry point, outside any async task.
    // Running the nested event loop inside a main-queue job can starve the
    // main actor, including streaming updates and the waiting timer.
    @MainActor public static func main() {
        if Array(CommandLine.arguments.dropFirst()) == ["--pcc-status"] {
            print("Private Cloud Compute")
            print(CloudAccess.entitlement, CloudAccess.authorized ? "authorized" : "not authorized")
            if let block = CloudAccess.block(offline: false) {
                print(block.message(true))
                exit(1)
            }
            print("Preflight passed. No request sent.")
            return
        }
        let options = CLIOptions.parse(arguments: Array(CommandLine.arguments.dropFirst()))
        if options.showHelp || options.parseError != nil || options.selfTestGUIFlow ||
            options.interactive || options.prompt != nil {
            Task.detached {
                if options.showHelp || options.parseError != nil {
                    await CLIRunner.run(with:options)
                } else if options.selfTestGUIFlow {
                    exit(await SelfTestHarness.runGUIFlow())
                } else {
                    do {
                        let tools = try options.toolsPath.map { try ToolsConfigLoader.load(from:$0) }
                        await CLIRunner.run(with:options,runner:ChatRunner(loadedTools:tools))
                    } catch {
                        fputs("Error: \(error.localizedDescription)\n", stderr)
                        exit(2)
                    }
                }
                exit(0)
            }
            dispatchMain()
        }
        if Resources.bundle == Bundle.main {
            fputs("Axiligence GUI resources missing. Launch Axiligence.app or use the with-tools archive.\n", stderr)
            exit(2)
        }
        AppRuntime.defaultTemperature = options.temperature
        AppRuntime.defaultSystemPrompt = options.systemPrompt.flatMap(ChatTextUtilities.normalizePrompt)
        AppRuntime.toolsPath = options.toolsPath
        AxiligenceApp.main()
    }
}
