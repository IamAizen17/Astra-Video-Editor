import SwiftUI
import UniformTypeIdentifiers

private enum ProjectSort: String, CaseIterable {
    case recent = "Recently Modified"
    case oldest = "Date Created"
    case alphabetical = "Name"
}

struct ProjectsView: View {
    @EnvironmentObject private var store: ProjectStore
    let onOpen: (EditorProject) -> Void
    @Binding var selectedProjectIDs: Set<UUID>
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    @State private var sort: ProjectSort = .recent
    @State private var showingAstraImporter = false
    @State private var showingAEPImporter = false
    @State private var selectedProject: EditorProject?
    @State private var renameText = ""
    @State private var showingRename = false
    @State private var showingDelete = false
    @State private var exportDocument: AstraProjectDocument?
    @State private var showingExporter = false
    @State private var showingPackageExport = false
    @State private var showingPackageImport = false
    @State private var pendingImportData: Data?
    @State private var pendingImportFileName = ""
    @State private var requiresLegacyPackagePassword = false
    @State private var packageActivity: String?

    private var visibleProjects: [EditorProject] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = store.projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        switch sort {
        case .recent: return filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        case .oldest: return filtered.sorted { $0.createdAt < $1.createdAt }
        case .alphabetical: return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(selectedProjectIDs.isEmpty ? "Projects" : "Select Projects")
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                        Text(selectedProjectIDs.isEmpty ? "\(store.projects.count) saved project\(store.projects.count == 1 ? "" : "s")" : "\(selectedProjectIDs.count) selected")
                            .font(.system(size: 12)).foregroundStyle(AstraTheme.secondaryText)
                    }
                    Spacer()
                    Menu {
                        ForEach(ProjectSort.allCases, id: \.self) { option in
                            Button { sort = option } label: {
                                if sort == option { Label(option.rawValue, systemImage: "checkmark") }
                                else { Text(option.rawValue) }
                            }
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.up.arrow.down.circle").font(.system(size: 15, weight: .semibold))
                            Text(sort.rawValue).font(.system(size: 11, weight: .semibold))
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(AstraTheme.primaryText).padding(.horizontal, 12).padding(.vertical, 11)
                        .background(AstraTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AstraTheme.separator, lineWidth: 1))
                    }
                    Menu {
                        Button { showingAstraImporter = true } label: { Label("Import Astra Project (.astrapjf)", systemImage: "square.stack.3d.up") }
                        Button { showingAEPImporter = true } label: { Label("Import After Effects Project (.aep)", systemImage: "film") }
                    } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(AstraTheme.background)
                            .padding(.horizontal, 13).frame(height: 40)
                            .background(AstraTheme.accent, in: Capsule())
                    }
                    .accessibilityLabel("Import project")
                }

                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(AstraTheme.secondaryText)
                    TextField("Search projects", text: $searchText)
                        .font(.system(size: 13)).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($isSearchFocused)
                        .submitLabel(.done)
                        .onSubmit { isSearchFocused = false }
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(AstraTheme.secondaryText)
                        }
                        .accessibilityLabel("Clear search")
                    }
                    if isSearchFocused {
                        Button("Done") { isSearchFocused = false }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AstraTheme.accent)
                            .accessibilityLabel("Dismiss keyboard")
                    }
                }
                .padding(13).background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(AstraTheme.separator, lineWidth: 1))

                HStack(spacing: 8) {
                    Image(systemName: "doc.badge.arrow.up").foregroundStyle(AstraTheme.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Import project file").font(.system(size: 12, weight: .semibold)).foregroundStyle(AstraTheme.primaryText)
                        Text("Astra project packages are supported. After Effects .aep conversion is being implemented.")
                            .font(.system(size: 10)).foregroundStyle(AstraTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12).background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(AstraTheme.separator, lineWidth: 1))

                if visibleProjects.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "rectangle.stack").font(.system(size: 30, weight: .ultraLight)).foregroundStyle(AstraTheme.accent)
                        Text(searchText.isEmpty ? "No projects yet" : "No matching projects").font(.system(size: 16, weight: .semibold))
                        Text(searchText.isEmpty ? "Create a composition from the + button." : "Try a different search.")
                            .font(.system(size: 12)).foregroundStyle(AstraTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 38)
                    .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 14)], spacing: 14) {
                        ForEach(visibleProjects) { project in projectRow(project) }
                    }
                }
                if let error = store.lastError { Text(error).font(.footnote).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 18).padding(.top, 25).padding(.bottom, 25)
            .frame(maxWidth: 850).frame(maxWidth: .infinity)
        }
        .background(AstraTheme.background)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if let packageActivity {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(packageActivity)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AstraTheme.primaryText)
                }
                .padding(18)
                .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(AstraTheme.separator, lineWidth: 1))
            }
        }
        .fileImporter(isPresented: $showingAstraImporter, allowedContentTypes: [
            UTType(filenameExtension: "astrapjf", conformingTo: .data) ?? .data,
            UTType(filenameExtension: "aetherpjf", conformingTo: .data) ?? .data
        ], allowsMultipleSelection: false) { result in
            handleProjectImport(result)
        }
        .fileImporter(isPresented: $showingAEPImporter, allowedContentTypes: [
            UTType(filenameExtension: "aep", conformingTo: .data) ?? .data
        ], allowsMultipleSelection: false) { result in
            handleProjectImport(result)
        }
        .alert("Rename Project", isPresented: $showingRename) {
            TextField("Project name", text: $renameText)
            Button("Cancel", role: .cancel) { selectedProject = nil }
            Button("Save") {
                if let selectedProject { store.rename(selectedProject, to: renameText) }
                selectedProject = nil
            }
        }
        .confirmationDialog("Delete this project?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete Project", role: .destructive) {
                if let selectedProject { store.delete(selectedProject) }
                selectedProject = nil
            }
            Button("Cancel", role: .cancel) { selectedProject = nil }
        } message: {
            Text("The project manifest and its imported media will be deleted.")
        }
        .fileExporter(isPresented: $showingExporter, document: exportDocument, contentType: .data,
                      defaultFilename: (selectedProject?.name.replacingOccurrences(of: " ", with: "-") ?? "Astra-Project") + ".astrapjf") { result in
            if case .failure(let error) = result { store.lastError = "Project export failed: \(error.localizedDescription)" }
        }
        .sheet(isPresented: $showingPackageExport) {
            if let project = selectedProject {
                ProjectPackageExportSheet(projectName: project.name) { includeMedia in
                    packageActivity = includeMedia ? "Preparing project and media…" : "Preparing project…"
                    Task { @MainActor in
                        let data = await store.exportProject(project, includeMedia: includeMedia)
                        packageActivity = nil
                        guard let data else { return }
                        exportDocument = AstraProjectDocument(data: data)
                        showingExporter = true
                    }
                }
            }
        }
        .sheet(isPresented: $showingPackageImport) {
            ProjectPackageImportSheet(requiresLegacyPassword: requiresLegacyPackagePassword) { legacyPassword in
                guard let data = pendingImportData else { return }
                let fileName = pendingImportFileName
                packageActivity = "Importing project…"
                Task { @MainActor in
                    await store.importProject(data: data, fileName: fileName, password: legacyPassword)
                    pendingImportData = nil
                    pendingImportFileName = ""
                    packageActivity = nil
                }
            }
        }
    }

    private func handleProjectImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let fileName = url.lastPathComponent
            packageActivity = "Reading project file…"
            Task { @MainActor in
                do {
                    let data = try await Task.detached(priority: .userInitiated) {
                        try MediaImporter.readCoordinatedData(from: url)
                    }.value
                    if fileName.lowercased().hasSuffix(".aep") {
                        await store.importProject(data: data, fileName: fileName)
                    } else {
                        pendingImportData = data
                        pendingImportFileName = fileName
                        requiresLegacyPackagePassword = ProjectPackageService.requiresLegacyPassword(data)
                        showingPackageImport = true
                    }
                } catch {
                    store.lastError = "Project import failed: \\(error.localizedDescription)"
                }
                packageActivity = nil
            }
        case .failure(let error):
            store.lastError = "Project import failed: \\(error.localizedDescription)"
        }
    }
    private func projectRow(_ project: EditorProject) -> some View {
        let isSelected = selectedProjectIDs.contains(project.id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if selectedProjectIDs.isEmpty { onOpen(project) }
                else { toggleSelection(project) }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        ProjectThumbnail(project: project, height: 148).frame(maxWidth: .infinity).clipped()
                        HStack {
                            Label(project.aspectRatioLabel, systemImage: "aspectratio")
                            Spacer()
                            Text("\(project.width) × \(project.height)")
                        }
                        .font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 7).background(.black.opacity(0.42), in: Capsule()).padding(10)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(project.name).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(AstraTheme.primaryText).lineLimit(1)
                            HStack(spacing: 10) {
                                Label("\(project.frameRate) FPS", systemImage: "film")
                                Label("\(project.media.count) assets", systemImage: "square.stack.3d.up")
                                Text(project.modifiedAt, style: .relative).textCase(.lowercase)
                            }
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(AstraTheme.secondaryText)
                        }
                        Spacer(minLength: 0)
                        if isSelected { Image(systemName: "checkmark.circle.fill").font(.system(size: 23)).foregroundStyle(AstraTheme.accent) }
                    }
                    .padding(13)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { projectContextMenu(project, isSelected: isSelected) }
            if !isSelected {
                HStack {
                    Text("PROJECT SIZE · \(projectSize(project))").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(AstraTheme.subtleText)
                    Spacer()
                    Menu { projectActionMenu(project) } label: {
                        Label("Options", systemImage: "ellipsis").font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AstraTheme.secondaryText).padding(.horizontal, 11).padding(.vertical, 7)
                            .background(AstraTheme.elevated, in: Capsule())
                    }
                    .accessibilityLabel("Project actions for \(project.name)")
                }
                .padding(.horizontal, 13).padding(.bottom, 11)
            }
        }
        .background(isSelected ? AstraTheme.accent.opacity(0.09) : AstraTheme.surface, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(isSelected ? AstraTheme.accent.opacity(0.65) : AstraTheme.separator, lineWidth: 1))
    }
    @ViewBuilder
    private func projectActionMenu(_ project: EditorProject) -> some View {
        Button { toggleSelection(project) } label: { Label("Select", systemImage: "checkmark.circle") }
        Button {
            selectedProject = project
            showingPackageExport = true
        } label: { Label("Export as Project File", systemImage: "square.and.arrow.up") }
        Button {
            selectedProject = project
            renameText = project.name
            showingRename = true
        } label: { Label("Rename Project", systemImage: "pencil") }
        Button { store.duplicate(project) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button(role: .destructive) {
            selectedProject = project
            showingDelete = true
        } label: { Label("Delete", systemImage: "trash") }
    }

    @ViewBuilder
    private func projectContextMenu(_ project: EditorProject, isSelected: Bool) -> some View {
        Button { toggleSelection(project) } label: {
            Label(isSelected ? "Deselect" : "Select", systemImage: isSelected ? "checkmark.circle.fill" : "checkmark.circle")
        }
        Button { onOpen(project) } label: { Label("Open Project", systemImage: "arrow.up.right.square") }
        Button {
            selectedProject = project
            showingPackageExport = true
        } label: { Label("Export as Project File", systemImage: "square.and.arrow.up") }
        Button {
            selectedProject = project
            renameText = project.name
            showingRename = true
        } label: { Label("Rename Project", systemImage: "pencil") }
        Button { store.duplicate(project) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button(role: .destructive) {
            selectedProject = project
            showingDelete = true
        } label: { Label("Delete", systemImage: "trash") }
    }

    private func toggleSelection(_ project: EditorProject) {
        if selectedProjectIDs.contains(project.id) { selectedProjectIDs.remove(project.id) }
        else { selectedProjectIDs.insert(project.id) }
    }

    private func projectSize(_ project: EditorProject) -> String {
        let bytes = project.media.reduce(Int64(0)) { partial, asset in
            let url = (try? ProjectRepository().mediaURL(for: asset, projectID: project.id))
            let size = (try? url?.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? nil
            return partial + Int64(size ?? 0)
        }
        if bytes < 1_048_576 { return "\(bytes / 1_024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    }
}

struct AstraProjectDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
