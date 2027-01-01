import SwiftUI

enum DWTheme {
    static var current: AppThemePalette = AppThemePalette.palette(for: .obsidian)

    static var bgCanvas: Color { current.bgCanvas }
    static var bgPanel: Color { current.bgPanel }
    static var bgCard: Color { current.bgCard }
    static var bgElevated: Color { current.bgElevated }
    static var border: Color { current.border }
    static var borderStrong: Color { current.borderStrong }
    static var accent: Color { current.accent }
    static var accentSecondary: Color { current.accentSecondary }
    static var accentInk: Color { current.accentInk }
    static var accentGradient: LinearGradient { current.accentGradient }
    static var success: Color { current.success }
    static var warning: Color { current.warning }
    static var danger: Color { current.danger }
    static var textPrimary: Color { current.textPrimary }
    static var textSecondary: Color { current.textSecondary }
    static var textMuted: Color { current.textMuted }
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
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(DWTheme.textMuted)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Reset \(title)")
                    .accessibilityLabel("Reset \(title)")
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
                .accessibilityLabel(title)
                .accessibilityHint(subtitle ?? "")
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
            .foregroundColor(solid ? Color(hex: CustomThemePalette.wcagAccentInk(for: DWTheme.current.accentHex)) : color)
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
            .foregroundColor(DWTheme.accentInk)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(DWTheme.accentGradient)
                    .opacity(configuration.isPressed ? 0.82 : 1.0)
            )
            .shadow(color: DWTheme.accent.opacity(0.28), radius: configuration.isPressed ? 2 : 8, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct DWSecondaryButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let tint = DWTheme.current.isLight ? Color.black : Color.white
        configuration.label
            .font(.system(size: compact ? 11.5 : 12, weight: .medium))
            .foregroundColor(DWTheme.textPrimary)
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, compact ? 5.5 : 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(DWTheme.borderStrong, lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
