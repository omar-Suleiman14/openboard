import Foundation
import OpenBoardCore

@main
enum Entry {
    static func main() {
        let name = CommandLine.arguments.first.map { URL(fileURLWithPath: $0).lastPathComponent }
        if name == "openboard" {
            exit(runCommandLine(arguments: Array(CommandLine.arguments.dropFirst())))
        }
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true])
        OpenBoardApp.main()
    }
}
