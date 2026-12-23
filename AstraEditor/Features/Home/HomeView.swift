import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var store: ProjectStore
    let onCreate: () -> Void
    let onOpen: (EditorProject) -> Void
    var onOpenAI: () -> Void = {}
    var onOpenProjects: () -> Void = {}
    @State private var welcomeEmphasis = false

    private var recentProjects: [EditorProject] {
        Array(store.projects.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(3))
    }

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("WELCOME TO ASTRA EDITOR").font(.custom("AvenirNext-DemiBold", size: 11)).tracking(1.1)
                            .foregroundStyle(welcomeEmphasis ? AstraTheme.primaryText : AstraTheme.accent)
                        Text("Your next composition starts here.").font(.system(size: 10, weight: .medium)).foregroundStyle(AstraTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "sparkles").font(.system(size: 21, weight: .medium)).foregroundStyle(AstraTheme.accent)
                }
                .padding(.horizontal, 14).frame(height: 66)
                .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(AstraTheme.accent).frame(width: 3).padding(.vertical, 10) }
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AstraTheme.separator, lineWidth: 0.8))
                .onAppear { withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { welcomeEmphasis = true } }

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your workspace")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(AstraTheme.primaryText)
                        Text("\(store.projects.count) project\(store.projects.count == 1 ? "" : "s")")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(AstraTheme.secondaryText)
                    }
                    Spacer()
                    Button(action: onCreate) {
                        HStack(spacing: 7) {
                            Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                            Text("New Project").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .frame(height: 38)
                        .background(AstraTheme.accent, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Create new project")
                }

                HStack(alignment: .center) {
                    AstraSectionLabel(title: "Recent Projects", trailing: "LATEST 3")
                    Button(action: onOpenProjects) {
                        HStack(spacing: 4) {
                            Text("ALL PROJECTS")
                            Image(systemName: "arrow.up.right")
                        }
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(AstraTheme.accent)
                        .padding(.leading, 8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("View all projects")
                }

                if recentProjects.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 9) {
                            Image(systemName: "rectangle.stack.badge.plus")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(AstraTheme.accent)
                            Text("No projects yet")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(AstraTheme.primaryText)
                        }
                        Text("Create a project to start editing.")
                            .font(.system(size: 10))
                            .foregroundStyle(AstraTheme.secondaryText)
                        Button(action: onCreate) {
                            Text("Create project")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AstraTheme.accent)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(AstraTheme.separator, lineWidth: 0.8))
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(recentProjects) { project in
                            Button { onOpen(project) } label: {
                                HomeProjectRow(project: project)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let error = store.lastError {
                    Text(error)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 20)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background(AstraTheme.background)
    }
}

private struct HomeProjectRow: View {
    let project: EditorProject

    private func relativeLabel(referenceDate: Date) -> String {
        let seconds = max(0, Int(referenceDate.timeIntervalSince(project.modifiedAt)))
        if seconds < 60 { return "just now" }
        if seconds < 3_600 { return "\(seconds / 60)m ago" }
        if seconds < 86_400 { return "\(seconds / 3_600)h ago" }
        if seconds < 604_800 { return "\(seconds / 86_400)d ago" }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: project.modifiedAt)
    }

    var body: some View {
        HStack(spacing: 10) {
            ProjectThumbnail(project: project, height: 60)
                .frame(width: 82)
            VStack(alignment: .leading, spacing: 4) {
                Text(project.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AstraTheme.primaryText)
                    .lineLimit(1)
                Text("\(project.aspectRatioLabel) · \(project.width) × \(project.height)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(AstraTheme.secondaryText)
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(relativeLabel(referenceDate: context.date))
                        .font(.system(size: 9))
                        .foregroundStyle(AstraTheme.subtleText)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(AstraTheme.subtleText)
        }
        .padding(8)
        .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AstraTheme.separator, lineWidth: 0.8))
        .contentShape(Rectangle())
    }
}

struct ProjectThumbnail: View {
    let project: EditorProject
    var height: CGFloat = 104
    @State private var thumbnail: UIImage?

    private var thumbnailAssetID: UUID? {
        project.media.first(where: { $0.kind == .image || $0.kind == .video })?.id
    }

    var body: some View {
        ZStack {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFit()
            } else {
                Color(hex: project.backgroundHex)
                Image(systemName: "play.rectangle")
                    .font(.system(size: 18, weight: .ultraLight))
                    .foregroundStyle(AstraTheme.accent.opacity(0.75))
            }
            RoundedRectangle(cornerRadius: 4)
                .stroke(AstraTheme.accent.opacity(0.55), lineWidth: 1)
                .padding(8)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(CGFloat(project.width) / CGFloat(max(project.height, 1)), contentMode: .fit)
        .frame(maxHeight: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(AstraTheme.separator, lineWidth: 0.8))
        .task(id: thumbnailAssetID) {
            thumbnail = nil
            guard thumbnailAssetID != nil,
                  let data = await ProjectThumbnailService().thumbnailData(for: project),
                  !Task.isCancelled else { return }
            thumbnail = UIImage(data: data)
        }
    }
}
