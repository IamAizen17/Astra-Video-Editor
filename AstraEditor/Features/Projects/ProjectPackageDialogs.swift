import SwiftUI

struct ProjectPackageExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let projectName: String
    let onExport: (Bool) -> Void
    @State private var includeMedia = true

    var body: some View {
        NavigationView {
            Form {
                Section("Package contents") {
                    Toggle("Include imported media", isOn: $includeMedia)
                    Text(includeMedia
                         ? "The project, compositions and imported source files will be packaged together."
                         : "Only the project structure and editable layers will be included. Media layers will be omitted.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Project file format") {
                    Label("No password required", systemImage: "checkmark.shield")
                    Text("Astra stores project data in a compact, reversible encoded format. This is not encryption and does not prevent someone from reverse engineering or extracting the contents.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Export Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Export") {
                        onExport(includeMedia)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct ProjectPackageImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onImport: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Import Astra project") {
                    Label("Ready to import", systemImage: "checkmark.circle")
                    Text("Astra will validate the project package and copy its included media into your project library.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        onImport()
                        dismiss()
                    }
                }
            }
        }
    }
}
