import SwiftUI

// Manual/gesture pause menu. These actions keep the user in control of whether
// they report pain, reduce difficulty, rest, or resume.
struct PauseActionSheetView: View {
    let onReportPain: () -> Void
    let onTooHard: () -> Void
    let onNeedBreak: () -> Void
    let onResume: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.18))
                .ignoresSafeArea()

            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Text("What do you need?")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color(red: 0.15, green: 0.20, blue: 0.29))

                    Text("Choose an option to continue")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 32)
                .padding(.top, 28)
                .padding(.bottom, 24)

                Divider()
                    .overlay(Color(red: 0.88, green: 0.90, blue: 0.94))

                LazyVGrid(columns: columns, spacing: 18) {
                    PauseActionCard(
                        title: "Report pain",
                        subtitle: "Let us know if something hurts",
                        systemName: "exclamationmark.triangle",
                        accentColor: Color(red: 1.0, green: 0.40, blue: 0.00),
                        backgroundColor: Color(red: 1.0, green: 0.97, blue: 0.93),
                        action: onReportPain
                    )

                    PauseActionCard(
                        title: "This is too hard",
                        subtitle: "Adjust difficulty or pace",
                        systemName: "bubble.left",
                        accentColor: Color(red: 0.56, green: 0.18, blue: 1.0),
                        backgroundColor: Color(red: 0.97, green: 0.95, blue: 1.0),
                        action: onTooHard
                    )

                    PauseActionCard(
                        title: "I need a break",
                        subtitle: "Take a short rest period",
                        systemName: "cup.and.saucer",
                        accentColor: Color(red: 0.18, green: 0.40, blue: 1.0),
                        backgroundColor: Color(red: 0.93, green: 0.98, blue: 1.0),
                        action: onNeedBreak
                    )

                    PauseActionCard(
                        title: "Resume",
                        subtitle: "Continue your exercise",
                        systemName: "play.fill",
                        accentColor: Color(red: 0.20, green: 0.67, blue: 0.29),
                        backgroundColor: Color(red: 0.93, green: 1.0, blue: 0.95),
                        action: onResume
                    )
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 26)
            }
            .frame(maxWidth: 704)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.white.opacity(0.96))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.white.opacity(0.92), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 28, x: 0, y: 20)
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PauseActionCard: View {
    let title: String
    let subtitle: String
    let systemName: String
    let accentColor: Color
    let backgroundColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(accentColor.opacity(0.10))
                        .frame(width: 56, height: 56)

                    Image(systemName: systemName)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(accentColor)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color(red: 0.14, green: 0.18, blue: 0.27))

                    Text(subtitle)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(Color(red: 0.29, green: 0.35, blue: 0.45))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(accentColor.opacity(0.35), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}
