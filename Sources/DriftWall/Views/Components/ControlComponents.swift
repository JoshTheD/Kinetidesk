import SwiftUI

enum DWTheme {
    static let bgCanvas = Color(hex: "#0B0E14")
    static let bgPanel = Color(hex: "#111620")
    static let bgCard = Color(hex: "#151B27")
    static let bgElevated = Color(hex: "#1A2231")
    static let border = Color.white.opacity(0.08)
    static let borderStrong = Color.white.opacity(0.16)
    static let accent = Color(hex: "#00D4FF")
    static let accentSecondary = Color(hex: "#7C5CFF")
    static let accentGradient = LinearGradient(
        colors: [Color(hex: "#00D4FF"), Color(hex: "#6D5DFF")],
        startPoint: .leading,
        endPoint: .trailing
    )
    static let success = Color(hex: "#28E09B")
    static let warning = Color(hex: "#FFB84D")
    static let danger = Color(hex: "#FF5C75")
    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.58)
    static let textMuted = Color.white.opacity(0.38)
}

struct DWSectionHeader: View {
    let title: String
    var icon: String? = nil
    var trailing: AnyView? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(DWTheme.accent)
            }
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.9)
                .foregroundColor(DWTheme.textSecondary)
            Spacer()
            if let trailing = trailing {
                trailing
            }
        }
        .padding(.top, 4)
    }
}

struct DWSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    var format: (Double) -> String = { String(format: "%.2f", $0) }
    var onChange: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(DWTheme.textPrimary.opacity(0.88))
                Spacer()
                Text(format(value))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(abs(value - defaultValue) > 0.001 ? DWTheme.accent : DWTheme.textSecondary)
                if abs(value - defaultValue) > 0.001 {
                    Button {
                        value = defaultValue
                        onChange?()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(DWTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Reset \(title)")
                }
            }
            Slider(value: $value, in: range) { _ in
                onChange?()
            }
            .tint(DWTheme.accent)
            .controlSize(.small)
        }
    }
}

struct DWToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(DWTheme.textPrimary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(DWTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(DWTheme.accent)
        }
    }
}

struct DWBadge: View {
    let text: String
    let color: Color
    var solid: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .tracking(0.5)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .foregroundColor(solid ? Color.black.opacity(0.9) : color)
            .background(
                Capsule()
                    .fill(solid ? color : color.opacity(0.18))
            )
            .overlay(
                Capsule()
                    .stroke(color.opacity(solid ? 0 : 0.4), lineWidth: 0.8)
            )
    }
}

struct DWPrimaryButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
            .foregroundColor(Color(hex: "#041019"))
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(DWTheme.accentGradient)
                    .opacity(configuration.isPressed ? 0.82 : 1.0)
            )
            .shadow(color: DWTheme.accent.opacity(0.28), radius: configuration.isPressed ? 2 : 8, y: 2)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct DWSecondaryButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12, weight: .medium))
            .foregroundColor(DWTheme.textPrimary)
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 5.5 : 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(DWTheme.borderStrong, lineWidth: 0.8)
            )
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
