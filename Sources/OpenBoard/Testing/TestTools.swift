import OpenBoardCore
import SwiftUI

enum TestTools {
    static func seed(_ store: ProjectStore) throws {
        #if TEST_TOOLS
        try SeedData.fillIfEmpty(store)
        #else
        unavailable("APP_SEED")
        #endif
    }

    static func unavailable(_ variable: String) -> Never {
        FileHandle.standardError.write(Data("\(variable) needs test tools: build with ./build.sh, not --dmg\n".utf8))
        exit(2)
    }
}

extension View {
    func runsTestTools(_ model: AppModel) -> some View {
        #if TEST_TOOLS
        task { await SnapshotRunner.runIfRequested(model: model) }
            .task { await StressRunner.runIfRequested(model: model) }
        #else
        task {
            let environment = ProcessInfo.processInfo.environment
            for variable in ["APP_SNAPSHOT", "APP_STRESS"] where environment[variable] != nil {
                TestTools.unavailable(variable)
            }
        }
        #endif
    }
}
