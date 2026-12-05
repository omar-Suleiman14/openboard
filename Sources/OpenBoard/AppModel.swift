import AppKit
import OpenBoardCore
import SwiftUI

enum Destination: Hashable {
    case home
    case project(String)
}

enum ProjectTab: String, CaseIterable, Identifiable {
    case overview, workItems, modules, labels

    var id: Self { self }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .workItems: "Board"
        case .modules: "Modules"
        case .labels: "Labels"
        }
    }
}

struct DraggedTask: Equatable {
    let taskID: String
    let height: CGFloat
    var target: DropTarget?
    var isLanding = false
}

struct DropTarget: Equatable {
    let laneID: String
    let slot: Int
}

struct TaskDraft: Identifiable {
    let id = UUID()
    var projectID: String
    var laneID: String
    var title = ""
    var notes = ""
    var kind: TaskKind = .task
    var priority: Priority = .noPriority
    var labelIDs: Set<String> = []
    var dueDate: String?
    var moduleID: String?
    var editingTaskID: String?
}

extension TaskDraft {
    init(editing task: TaskItem) {
        self.init(
            projectID: task.projectId, laneID: task.laneId, title: task.title, notes: task.notes, kind: task.kind,
            priority: task.priority, labelIDs: Set(task.labelIds), dueDate: task.dueDate, moduleID: task.moduleId,
            editingTaskID: task.id
        )
    }
}

@Observable
final class AppModel {
    let store: ProjectStore
    let storePath: String
    let defaults: UserDefaults

    private(set) var projects: [Project] = []
    private(set) var lanes: [Lane] = []
    private(set) var labels: [TaskLabel] = []
    private(set) var modules: [Module] = []
    private(set) var tasks: [TaskItem] = []
    private var tasksByLane: [String: [TaskItem]] = [:]
    private(set) var pinsByProject: [String: [Pin]] = [:]

    var destination: Destination? = .home {
        didSet {
            guard destination != oldValue else { return }
            selectedTaskID = nil
            addingTaskInLaneID = nil
            clearFilters()
            if case .project(let id) = destination {
                defaults.set(id, forKey: SettingKey.lastProjectID)
                lastSpaceID = id
            }
            reloadTasks()
        }
    }
    var projectTab: ProjectTab = .workItems {
        didSet {
            guard projectTab != oldValue else { return }
            selectedTaskID = nil
            addingTaskInLaneID = nil
        }
    }
    var selectedTaskID: String? {
        didSet { if renamingTaskID != nil && renamingTaskID != selectedTaskID { renamingTaskID = nil } }
    }
    var renamingTaskID: String?
    var addingTaskInLaneID: String?
    var dragging: DraggedTask?
    var settlingTaskID: String?
    @ObservationIgnored let boardDrag = BoardDrag()
    @ObservationIgnored let pager = SpacePager()
    private var lastSpaceID: String?

    var priorityFilter: Set<Priority> = []
    var labelFilter: Set<String> = []
    var kindFilter: Set<TaskKind> = []
    var moduleFilter: String?

    var isSidebarVisible = true


    var isSearching = false {
        didSet {
            if isSearching { opened(.search) } else { searchQuery = "" }
        }
    }
    var searchQuery = ""
    var taskDraft: TaskDraft? {
        didSet { if taskDraft != nil { opened(.newTask) } }
    }
    var projectDraft: Project?
    var draftKeyEdited = false
    var themeEditorProjectID: String? {
        didSet { if themeEditorProjectID != nil { opened(.themeEditor) } }
    }
    var renamingProjectID: String?
    var iconEditorProjectID: String? {
        didSet { if iconEditorProjectID != nil { opened(.iconEditor) } }
    }
    var isManagingProjects = false {
        didSet { if isManagingProjects { opened(.manageProjects) } }
    }
    var isShowingProjectList = false {
        didSet { if isShowingProjectList { opened(.projectList) } }
    }
    var archiveProjectID: String? {
        didSet { if archiveProjectID != nil { opened(.archive) } }
    }
    var projectBeingEdited: Project? {
        didSet { if projectBeingEdited != nil { opened(.projectSettings) } }
    }
    var projectPendingDeletion: Project? {
        didSet { if projectPendingDeletion != nil { opened(.projectDeletion) } }
    }
    var laneBeingRenamed: Lane? {
        didSet { if laneBeingRenamed != nil { opened(.laneRename) } }
    }
    var lanePendingDeletion: Lane? {
        didSet { if lanePendingDeletion != nil { opened(.laneDeletion) } }
    }
    var taskPendingDeletion: TaskItem? {
        didSet { if taskPendingDeletion != nil { opened(.taskDeletion) } }
    }
    var moduleBeingEdited: Module? {
        didSet { if moduleBeingEdited != nil { opened(.moduleEditor) } }
    }
    var isCreatingModule = false {
        didSet { if isCreatingModule { opened(.newModule) } }
    }
    var errorMessage: String?

    init(store: ProjectStore, storePath: String, defaults: UserDefaults) {
        self.store = store
        self.storePath = storePath
        self.defaults = defaults
        projects = attempt { try store.projects(includeArchived: false) } ?? []
        lastSpaceID = defaults.string(forKey: SettingKey.lastProjectID)
        if defaults.choice(SettingKey.launchPage, default: LaunchPage.lastProject) == .lastProject,
           let lastProject = defaults.string(forKey: SettingKey.lastProjectID),
           projects.contains(where: { $0.id == lastProject }) {
            destination = .project(lastProject)
        }
        reload()
        watchOutsideChanges()
    }

    @ObservationIgnored private var seenDataVersion: Int64 = 0

    private func watchOutsideChanges() {
        seenDataVersion = (try? store.dataVersion()) ?? 0
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                guard let version = try? self.store.dataVersion(), version != self.seenDataVersion else { continue }
                guard self.dragging == nil, self.renamingTaskID == nil, self.projectDraft == nil else { continue }
                self.seenDataVersion = version
                self.reload()
            }
        }
    }

    var selectedProject: Project? {
        guard case .project(let id) = destination else { return nil }
        return projects.first { $0.id == id }
    }

    var spaceID: String? {
        if case .project(let id) = destination { return id }
        if let lastSpaceID, projects.contains(where: { $0.id == lastSpaceID }) { return lastSpaceID }
        return projects.first?.id
    }

    var spaceProject: Project? {
        spaceID.flatMap(project(withID:))
    }

    var showsInspector: Bool {
        guard case .project = destination else { return false }
        return projectTab == .workItems && selectedTask != nil
    }

    func history(of task: TaskItem) -> [TaskChange] {
        (try? store.taskHistory(taskId: task.id)) ?? []
    }

    var selectedTask: TaskItem? {
        tasks.first { $0.id == selectedTaskID }
    }

    var backlogLane: Lane? {
        lanes.first { $0.status == .backlog }
    }

    var boardLanes: [Lane] {
        lanes.filter { $0.status != .backlog }
    }

    func tasks(in lane: Lane) -> [TaskItem] {
        tasksByLane[lane.id] ?? []
    }

    func visibleTasks(in lane: Lane, doneCutoff: Int64? = nil) -> [TaskItem] {
        tasks(in: lane).filter { task in
            guard matchesFilters(task) else { return false }
            guard lane.status == .done, let doneCutoff, let completedAt = task.completedAt else { return true }
            return completedAt >= doneCutoff
        }
    }

    func project(of task: TaskItem) -> Project? {
        projects.first { $0.id == task.projectId }
    }

    func project(withID id: String) -> Project? {
        if id == SpacePager.draftID { return projectDraft }
        return projects.first { $0.id == id }
    }

    func identifier(of task: TaskItem) -> String {
        "\(project(of: task)?.key ?? "")-\(task.number)"
    }

    func lanes(forProject projectID: String) -> [Lane] {
        if projectID == selectedProject?.id { return lanes }
        return attempt { try store.lanes(projectId: projectID) } ?? []
    }

    func labels(forProject projectID: String) -> [TaskLabel] {
        if projectID == selectedProject?.id { return labels }
        return attempt { try store.labels(projectId: projectID) } ?? []
    }


    func tasks(forProject projectID: String) -> [TaskItem] {
        if projectID == selectedProject?.id { return tasks }
        return attempt { try store.tasks(projectId: projectID) } ?? []
    }

    func pins(forProject projectID: String) -> [Pin] {
        pinsByProject[projectID] ?? []
    }

    func pin(_ kind: PinKind, _ itemID: String) {
        attempt { try store.pinItem(kind: kind, itemId: itemID) }
        reloadPins()
    }

    func unpin(_ kind: PinKind, _ itemID: String) {
        attempt { try store.unpinItem(kind: kind, itemId: itemID) }
        reloadPins()
    }

    func movePin(_ pinID: String, to index: Int) {
        attempt { try store.movePin(id: pinID, index: UInt32(max(0, index))) }
        reloadPins()
    }

    func reloadPins() {
        var loaded: [String: [Pin]] = [:]
        for project in projects {
            let pins = (try? store.pins(projectId: project.id)) ?? []
            if !pins.isEmpty { loaded[project.id] = pins }
        }
        if loaded != pinsByProject { pinsByProject = loaded }
    }

    func modules(forProject projectID: String) -> [Module] {
        if projectID == selectedProject?.id { return modules }
        return attempt { try store.modules(projectId: projectID) } ?? []
    }

    func labels(of task: TaskItem) -> [TaskLabel] {
        let available = labels(forProject: task.projectId)
        return task.labelIds.compactMap { id in available.first { $0.id == id } }
    }

    func module(of task: TaskItem) -> Module? {
        task.moduleId.flatMap { id in modules(forProject: task.projectId).first { $0.id == id } }
    }

    func tasks(withLabel label: TaskLabel) -> [TaskItem] {
        tasks.filter { $0.labelIds.contains(label.id) }
    }

    func tasks(inModule module: Module) -> [TaskItem] {
        tasks.filter { $0.moduleId == module.id }
    }

    func reload() {
        projects = attempt { try store.projects(includeArchived: false) } ?? []
        reloadPins()
        if case .project(let id) = destination, !projects.contains(where: { $0.id == id }) {
            destination = .home
        }
        reloadTasks()
    }

    func reloadTasks() {
        switch destination {
        case .project(let id):
            lanes = attempt { try store.lanes(projectId: id) } ?? []
            labels = attempt { try store.labels(projectId: id) } ?? []
            modules = attempt { try store.modules(projectId: id) } ?? []
            tasks = attempt { try store.tasks(projectId: id) } ?? []
        case .home, nil:
            lanes = []
            labels = []
            modules = []
            tasks = projects.flatMap { project in attempt { try store.tasks(projectId: project.id) } ?? [] }
        }
        labelFilter = labelFilter.filter { id in labels.contains { $0.id == id } }
        if let moduleFilter, !modules.contains(where: { $0.id == moduleFilter }) { self.moduleFilter = nil }
        tasksByLane = Dictionary(grouping: tasks, by: \.laneId)
        if let selectedTaskID, !tasks.contains(where: { $0.id == selectedTaskID }) {
            self.selectedTaskID = nil
        }
    }

    func open(_ task: TaskItem) {
        destination = .project(task.projectId)
        projectTab = .workItems
        clearFilters()
        selectedTaskID = task.id
    }


    var hasActiveFilters: Bool {
        !priorityFilter.isEmpty || !labelFilter.isEmpty || !kindFilter.isEmpty || moduleFilter != nil
    }

    func clearFilters() {
        priorityFilter = []
        labelFilter = []
        kindFilter = []
        moduleFilter = nil
    }

    func matchesFilters(_ task: TaskItem) -> Bool {
        if !priorityFilter.isEmpty, !priorityFilter.contains(task.priority) { return false }
        if !labelFilter.isEmpty, labelFilter.isDisjoint(with: task.labelIds) { return false }
        if !kindFilter.isEmpty, !kindFilter.contains(task.kind) { return false }
        if let moduleFilter, task.moduleId != moduleFilter { return false }
        return true
    }

    func showWorkItems(module: Module? = nil, label: TaskLabel? = nil) {
        clearFilters()
        moduleFilter = module?.id
        if let label { labelFilter = [label.id] }
        projectTab = .workItems
    }


    func search(_ query: String) -> [TaskItem] {
        searchAll(query).tasks
    }

    func searchAll(_ query: String) -> SearchResults {
        attempt { try store.search(query: query, limit: 40) }
            ?? SearchResults(projects: [], tasks: [], modules: [])
    }


    func replaceLocally(_ project: Project) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        projects[index] = project
    }

    func replaceProjectsLocally(_ projects: [Project]) {
        self.projects = projects
    }

    func replaceLocally(_ task: TaskItem, at index: Int) {
        tasks[index] = task
        tasksByLane = Dictionary(grouping: tasks, by: \.laneId)
    }


    enum Presentation {
        case search, newTask, themeEditor, iconEditor, manageProjects, archive, projectSettings
        case projectDeletion, laneRename, laneDeletion, taskDeletion, moduleEditor, newModule, projectList
    }

    @ObservationIgnored private var isClosingPresentations = false

    private func opened(_ kept: Presentation) {
        guard !isClosingPresentations else { return }
        isClosingPresentations = true
        defer { isClosingPresentations = false }
        if kept != .search { isSearching = false }
        if kept != .newTask { taskDraft = nil }
        if kept != .themeEditor { themeEditorProjectID = nil }
        if kept != .iconEditor { iconEditorProjectID = nil }
        if kept != .manageProjects { isManagingProjects = false }
        if kept != .archive { archiveProjectID = nil }
        if kept != .projectSettings { projectBeingEdited = nil }
        if kept != .projectDeletion { projectPendingDeletion = nil }
        if kept != .laneRename { laneBeingRenamed = nil }
        if kept != .laneDeletion { lanePendingDeletion = nil }
        if kept != .taskDeletion { taskPendingDeletion = nil }
        if kept != .moduleEditor { moduleBeingEdited = nil }
        if kept != .newModule { isCreatingModule = false }
        if kept != .projectList { isShowingProjectList = false }
    }

    @discardableResult
    func attempt<T>(_ operation: () throws -> T) -> T? {
        do {
            return try operation()
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }
}
