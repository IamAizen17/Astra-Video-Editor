import SwiftUI

struct ShapePickerPanel: View {
    let onSelect: (TimelineShapeKind) -> Void
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)
    private var shapeKinds: [TimelineShapeKind] { TimelineShapeKind.allCases }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 7) {
                    ForEach(shapeKinds) { kind in
                        shapeButton(for: kind)
                    }
                }
                .padding(12)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(AstraTheme.background)
            .navigationTitle("Shapes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AstraTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func shapeButton(for kind: TimelineShapeKind) -> some View {
        Button {
            onSelect(kind)
            dismiss()
        } label: {
            VStack(spacing: 5) {
                TimelineShapePreview(
                    shape: TimelineShape(kind: kind, width: 80, height: 80)
                )
                .frame(width: 30, height: 30)
                .frame(maxWidth: .infinity)
                Text(kind.title)
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(AstraTheme.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(height: 22)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 70)
            .background(AstraTheme.surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(AstraTheme.separator, lineWidth: 0.7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(kind.title) shape layer")
    }
}
