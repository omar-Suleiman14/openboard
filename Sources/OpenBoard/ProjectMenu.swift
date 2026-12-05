import OpenBoardCore
import SwiftUI

struct ProjectMenu: View {
    let model: AppModel
    let project: Project

    struct Item {
        let title: String
        var isDestructive = false
        let action: () -> Void
    }

    static func items(model: AppModel, project: Project) -> [Item?] {
        [
            Item(title: "Change Icon…") { model.changeIcon(of: project) },
            Item(title: "Rename") { model.beginRename(project) },
            Item(title: "Edit Theme…") { model.editTheme(of: project) },
            Item(title: "Project Settings…") { model.projectBeingEdited = project },
            nil,
            Item(title: "New Module…") { model.newModule(in: project) },
            nil,
            Item(title: "Export Project…") { DataTransfer.exportProject(project, from: model) },
            Item(title: "Archived Work Items…") { model.archiveProjectID = project.id },
            Item(title: "Manage Projects…") { model.isManagingProjects = true },
            nil,
            Item(title: "Archive") { model.archiveProject(project) },
            Item(title: "Delete…", isDestructive: true) { model.projectPendingDeletion = project },
        ]
    }

    var body: some View {
        ForEach(Array(Self.items(model: model, project: project).enumerated()), id: \.offset) { _, item in
            if let item {
                Button(item.title, role: item.isDestructive ? .destructive : nil, action: item.action)
            } else {
                Divider()
            }
        }
    }
}
