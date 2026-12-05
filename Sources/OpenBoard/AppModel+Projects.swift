import Foundation
import OpenBoardCore
import SwiftUI

extension AppModel {

    func beginNewProject() {
        isSidebarVisible = true
        guard projectDraft == nil else {
            pager.show(SpacePager.draftID, model: self)
            return
        }
        pager.finishPending(model: self)
        pager.hold(pager.currentID(model: self))
        startProjectDraft()
        pager.show(SpacePager.draftID, model: self)
    }

    private func startProjectDraft() {
        projectDraft = Project(
            id: SpacePager.draftID, name: "", notes: "", archived: false, sortOrder: 0, createdAt: 0,
            key: "", icon: "folder", color: Palette.tokens[projects.count % Palette.tokens.count],
            themeColors: [], themeMode: .auto, themeIntensity: 50, themeGrain: 0
        )
        draftKeyEdited = false
    }

    func landPager(on id: String) {
        if id == SpacePager.draftID {
            if projectDraft == nil { startProjectDraft() }
            return
        }
        if projectDraft != nil {
            projectDraft = nil
            if themeEditorProjectID == SpacePager.draftID { themeEditorProjectID = nil }
        }
        if destination != .project(id) { destination = .project(id) }
    }

    var draftKey: String {
        guard let draft = projectDraft else { return "" }
        if draftKeyEdited { return draft.key.uppercased() }
        return (try? store.suggestProjectKey(name: draft.name)) ?? ""
    }

    func createDraftProject() {
        guard let draft = projectDraft else { return }
        let new = NewProject(
            name: draft.name, key: draftKeyEdited ? draft.key : "", icon: draft.icon, color: draft.color,
            themeColors: draft.themeColors, themeMode: draft.themeMode,
            themeIntensity: draft.themeIntensity, themeGrain: draft.themeGrain
        )
        guard let project = attempt({ try store.createProjectFrom(draft: new) }) else { return }
        themeEditorProjectID = nil
        pager.finishPending(model: self)
        projectDraft = nil
        reload()
        destination = .project(project.id)
        projectTab = .overview
    }

    func cancelNewProject() {
        guard projectDraft != nil else { return }
        themeEditorProjectID = nil
        if let back = spaceID {
            pager.show(back, model: self)
        } else {
            projectDraft = nil
        }
    }

    func renameProject(_ project: Project, to name: String) {
        attempt { try store.renameProject(id: project.id, name: name) }
        reload()
    }

    @discardableResult
    func updateProject(_ project: Project) -> Bool {
        let saved = attempt { try store.updateProject(project: project) } != nil
        reload()
        return saved
    }

    func editTheme(of project: Project) {
        bringForward(project)
        themeEditorProjectID = project.id
    }

    func previewTheme(_ project: Project) {
        if project.id == SpacePager.draftID, var draft = projectDraft {
            draft.themeColors = project.themeColors
            draft.themeMode = project.themeMode
            draft.themeIntensity = project.themeIntensity
            draft.themeGrain = project.themeGrain
            if draft != projectDraft { projectDraft = draft }
            return
        }
        replaceLocally(project)
    }

    func saveTheme(of projectID: String) {
        guard projectID != SpacePager.draftID, let project = project(withID: projectID) else { return }
        updateProject(project)
    }

    func moveProject(_ projectID: String, to index: Int) {
        guard let moved = attempt({ try store.moveProject(id: projectID, index: UInt32(max(0, index))) }) else { return }
        replaceProjectsLocally(moved)
    }

    func allProjects() -> [Project] {
        attempt { try store.projects(includeArchived: true) } ?? []
    }

    func restoreProject(_ project: Project) {
        attempt { try store.setProjectArchived(id: project.id, archived: false) }
        reload()
    }

    func bringForward(_ project: Project) {
        isSidebarVisible = true
        if projectDraft != nil || spaceID != project.id || destination != .project(project.id) {
            pager.show(project.id, model: self)
        }
    }

    func beginRename(_ project: Project) {
        bringForward(project)
        renamingProjectID = project.id
    }

    func changeIcon(of project: Project) {
        bringForward(project)
        iconEditorProjectID = project.id
    }

    func newModule(in project: Project) {
        bringForward(project)
        destination = .project(project.id)
        isCreatingModule = true
    }

    func exportProjectJSON(_ project: Project) -> String? {
        attempt { try store.exportProjectJson(projectId: project.id) }
    }

    func archiveProject(_ project: Project) {
        attempt { try store.setProjectArchived(id: project.id, archived: true) }
        reload()
    }

    func deleteProject(_ project: Project) {
        attempt { try store.deleteProject(id: project.id) }
        reload()
    }


    func createLabel(named name: String, color: String, in project: Project) {
        attempt { try store.createLabel(projectId: project.id, name: name, color: color) }
        reloadTasks()
    }

    func updateLabel(_ label: TaskLabel) {
        attempt { try store.updateLabel(label: label) }
        reloadTasks()
    }

    func deleteLabel(_ label: TaskLabel) {
        attempt { try store.deleteLabel(id: label.id) }
        reloadTasks()
    }

    func toggle(_ label: TaskLabel, on task: TaskItem) {
        var ids = Set(task.labelIds)
        if ids.contains(label.id) { ids.remove(label.id) } else { ids.insert(label.id) }
        attempt { try store.setTaskLabels(taskId: task.id, labelIds: Array(ids)) }
        reloadTasks()
    }


    @discardableResult
    func saveModule(_ module: Module, isNew: Bool) -> Bool {
        let saved = isNew
            ? attempt { try store.createModule(projectId: module.projectId, name: module.name, description: module.description) } != nil
            : attempt { try store.updateModule(module: module) } != nil
        reloadTasks()
        return saved
    }

    func deleteModule(_ module: Module) {
        attempt { try store.deleteModule(id: module.id) }
        reloadTasks()
        reloadPins()
    }


    func createLane(named name: String) {
        guard let project = selectedProject,
              attempt({ try store.createLane(projectId: project.id, name: name, status: .doing) }) != nil
        else { return }
        reloadTasks()
    }

    func renameLane(_ lane: Lane, to name: String) {
        attempt { try store.renameLane(id: lane.id, name: name) }
        reloadTasks()
    }

    func setStatus(_ status: TaskStatus, of lane: Lane) {
        attempt { try store.setLaneStatus(id: lane.id, status: status) }
        reloadTasks()
    }

    func canMove(_ lane: Lane, by offset: Int) -> Bool {
        guard let index = boardLanes.firstIndex(where: { $0.id == lane.id }) else { return false }
        return boardLanes.indices.contains(index + offset)
    }

    func move(_ lane: Lane, by offset: Int) {
        guard canMove(lane, by: offset),
              let index = boardLanes.firstIndex(where: { $0.id == lane.id })
        else { return }
        attempt { try store.moveLane(id: lane.id, index: UInt32(index + offset)) }
        reloadTasks()
    }

    func laneReceivingTasks(from lane: Lane) -> Lane? {
        let board = boardLanes
        guard let index = board.firstIndex(where: { $0.id == lane.id }) else { return nil }
        if index > 0 { return board[index - 1] }
        if index + 1 < board.count { return board[index + 1] }
        return backlogLane
    }

    func deleteLane(_ lane: Lane) {
        guard let target = laneReceivingTasks(from: lane) else { return }
        attempt { try store.deleteLane(id: lane.id, moveTasksTo: target.id) }
        reloadTasks()
    }
}
