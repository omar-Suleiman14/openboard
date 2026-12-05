import OpenBoardCore
import SwiftUI

struct SidebarView: View {
    @Bindable var model: AppModel
    @AppStorage(SettingKey.themeTint) private var tint: ThemeTint = .window
    @Environment(\.colorScheme) private var systemScheme

    private var forcedScheme: ColorScheme? {
        model.spaceScheme(tint: tint)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            PagerPages(model: model)
            SpaceBar(model: model)
        }
        .environment(\.colorScheme, forcedScheme ?? systemScheme)
        .background(SwipeCatcher { event, inside in
            model.pager.handle(event, inside: inside, model: model)
        })
        .background(SidebarMenuFallback { model.sidebarFallbackMenu() })
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Color.clear.frame(width: Sidebar.trafficLightsWidth - 24)
                SidebarToggle(model: model)
                Spacer()
            }
            .frame(height: Sidebar.titleBarRowHeight)
            .contentShape(Rectangle())
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents(true)
            .padding(.top, -4)
            .padding(.bottom, 2)
            SearchButton { model.isSearching = true }
                .focusEffectDisabled()
                .padding(.horizontal, -6)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

extension AppModel {
    func spaceScheme(tint: ThemeTint) -> ColorScheme? {
        guard tint != .off else { return nil }
        let id = pager.leadingID ?? pager.currentID(model: self)
        return SpaceTheme(id.flatMap(project(withID:))).colorScheme
    }

    var showsPageFrame: Bool {
        get { defaults.bool(forKey: SettingKey.pageFrame) }
        set { defaults.set(newValue, forKey: SettingKey.pageFrame) }
    }

    func toggleSidebar() {
        withAnimation(.snappy(duration: 0.28)) { isSidebarVisible.toggle() }
    }
}

struct PagerBackground: View {
    let model: AppModel
    let isWash: Bool

    var body: some View {
        let pager = model.pager
        ThemeBackground(
            theme: SpaceTheme(pager.currentID(model: model).flatMap(model.project(withID:))),
            other: pager.neighborID.flatMap(model.project(withID:)).map(SpaceTheme.init),
            progress: pager.progress,
            isWash: isWash
        )
    }
}

private struct PagerPages: View {
    let model: AppModel

    var body: some View {
        let pager = model.pager
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                ZStack(alignment: .top) {
                    ForEach(visiblePages, id: \.id) { page in
                        Group {
                            if page.id == SpacePager.draftID {
                                if model.projectDraft != nil {
                                    NewProjectPage(model: model)
                                } else {
                                    PlusPage(model: model)
                                }
                            } else if let project = model.project(withID: page.id) {
                                SpacePage(model: model, project: project, isCurrent: page.isCurrent)
                            }
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        .offset(x: page.isCurrent ? 0 : pager.neighborSide * geometry.size.width)
                    }
                }
                .offset(x: pager.offset)
                if model.projects.isEmpty && model.projectDraft == nil && pager.neighborID == nil {
                    ContentUnavailableView {
                        Label("No Projects", systemImage: "folder")
                    } description: {
                        Text("Projects show here one at a time.")
                    } actions: {
                        Button("New Project") { model.beginNewProject() }
                            .glassButton(prominent: true)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .onChange(of: geometry.size.width, initial: true) { pager.width = max(1, geometry.size.width) }
        }
        .clipped()
    }

    private var visiblePages: [(id: String, isCurrent: Bool)] {
        var pages: [(id: String, isCurrent: Bool)] = []
        let currentID = model.pager.currentID(model: model)
        if let currentID, currentID == SpacePager.draftID || model.project(withID: currentID) != nil {
            pages.append((currentID, true))
        }
        if let id = model.pager.neighborID, id != currentID {
            pages.append((id, false))
        }
        return pages
    }
}

private struct SpacePage: View {
    let model: AppModel
    let project: Project
    let isCurrent: Bool
    @AppStorage(SettingKey.sidebarShowsPlanning) private var showsPlanning = true

    private var isOpen: Bool {
        model.destination == .project(project.id)
    }


    private var modules: [Module] {
        model.modules(forProject: project.id)
    }

    private var labels: [TaskLabel] {
        model.labels(forProject: project.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                Color.clear
                    .frame(height: 1)
                    .appKitPopover(isPresented: isEditingTheme, arrowEdge: .trailing) {
                        ThemeEditor(model: model, project: project)
                    }

                ForEach(ProjectTab.allCases) { tab in
                    SidebarRow(title: tab.title, symbol: tab.symbol, isSelected: isSelected(tab)) { open(tab) }
                }

                PinnedSection(model: model, project: project)

                if showsPlanning && !modules.isEmpty {
                    SidebarSection(model: model, id: "modules", title: "Modules") {
                        ForEach(modules, id: \.id) { module in
                            SidebarRow(
                                title: module.name,
                                symbol: "shippingbox",
                                isSelected: isOpen && model.projectTab == .workItems && model.moduleFilter == module.id
                            ) {
                                openFiltered { model.showWorkItems(module: module) }
                            }
                            .contextMenu {
                                PinMenuItem(model: model, kind: .module, itemID: module.id, projectID: project.id)
                            }
                        }
                    }
                }
                if !labels.isEmpty {
                    SidebarSection(model: model, id: "labels", title: "Labels") {
                        ForEach(labels, id: \.id) { label in
                            SidebarRow(
                                title: label.name,
                                symbol: "circle.fill",
                                tint: Palette.color(label.color),
                                isSelected: isOpen && model.projectTab == .workItems && model.labelFilter == [label.id]
                            ) {
                                openFiltered { model.showWorkItems(label: label) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.never)
        .contextMenu {
            ProjectMenu(model: model, project: project)
            Divider()
            Button("New Project…") { model.beginNewProject() }
        }
    }

    private var isEditingTheme: Binding<Bool> {
        Binding(
            get: { isCurrent && model.themeEditorProjectID == project.id },
            set: { if !$0 && model.themeEditorProjectID == project.id { model.themeEditorProjectID = nil } }
        )
    }

    private func isSelected(_ tab: ProjectTab) -> Bool {
        guard isOpen, model.projectTab == tab else { return false }
        return tab != .workItems || (model.moduleFilter == nil && model.labelFilter.isEmpty)
    }

    private func open(_ tab: ProjectTab) {
        model.destination = .project(project.id)
        if tab == .workItems {
            model.labelFilter = []
            model.moduleFilter = nil
        }
        model.projectTab = tab
    }

    private func openFiltered(_ apply: () -> Void) {
        model.destination = .project(project.id)
        apply()
    }
}

struct SidebarRow: View {
    let title: String
    let symbol: String
    var detail: String?
    var tint: Color?
    let isSelected: Bool
    let action: () -> Void
    @ViewState private var isHovered = false

    var body: some View {
        label
            .onTapGesture(perform: action)
            .onHover { isHovered = $0 }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
    }

    private var label: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: tint == nil ? 13 : 8))
                .frame(width: 18)
                .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? (isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary)))
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background {
            if isSelected {
                Color.clear.liquidGlass(in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isHovered ? Color.primary.opacity(0.07) : .clear)
            }
        }
        .contentShape(Rectangle())
    }
}

struct SearchButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13))
                    .frame(width: 18)
                Text("Search")
                Spacer(minLength: 8)
                Text("⌘K")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 30)
            .contentShape(shape)
            .liquidGlass(in: shape, interactive: true)
        }
        .buttonStyle(.plain)
        .help("Search work items and projects (⌘K)")
    }
}

extension ProjectTab {
    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .workItems: "square.stack.3d.up"
        case .labels: "tag"
        case .modules: "shippingbox"
        }
    }
}
