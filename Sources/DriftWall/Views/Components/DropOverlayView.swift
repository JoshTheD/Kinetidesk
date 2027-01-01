import SwiftUI

struct DropOverlayView: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(DWTheme.accent.opacity(0.16))
                        .frame(width: 78, height: 78)
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundColor(DWTheme.accent)
                }
                Text("Drop GIF or HTML to Import")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(DWTheme.textPrimary)
                Text("Local animated GIFs and interactive HTML5 pages will be added to your library")
                    .font(.system(size: 13))
                    .foregroundColor(DWTheme.textSecondary)
            }
            .padding(.horizontal, 42)
            .padding(.vertical, 34)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(DWTheme.bgPanel.opacity(0.95))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(DWTheme.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
            )
            .shadow(color: DWTheme.accent.opacity(0.28), radius: 24)
        }
    }
}
