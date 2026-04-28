import SwiftUI

// Pause-flow sheet for reducing session difficulty after pain, fatigue, or user
// discomfort. It keeps the decision user-confirmed rather than inferred from pose.
struct DifficultyAdjustmentsSheetView: View {
    let onBack: () -> Void
    let onApply: (DifficultyAdjustmentSelection) -> Void
    let onCancel: () -> Void

    @State private var selection = DifficultyAdjustmentSelection()

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.18))
                .ignoresSafeArea()

            VStack(spacing: 0) {
                headerSection
                Divider()
                    .overlay(Color(red: 0.88, green: 0.90, blue: 0.94))
                optionSection
                Divider()
                    .overlay(Color(red: 0.88, green: 0.90, blue: 0.94))
                buttonSection
            }
            .frame(maxWidth: 640)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.white.opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.white.opacity(0.94), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 28, x: 0, y: 18)
            .padding(.horizontal, 20)
        }
    }

    private var headerSection: some View {
        HStack(spacing: 16) {
            Button(action: onBack) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color(red: 0.34, green: 0.40, blue: 0.51))
                    .frame(width: 42, height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(red: 0.86, green: 0.89, blue: 0.93), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 8) {
                Text("Let's make this easier")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.29))

                Text("Choose one or more changes for this session")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
            }

            Spacer()
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 22)
    }

    private var optionSection: some View {
        VStack(spacing: 14) {
            difficultyOptionRow(
                title: "Slow the pace",
                subtitle: "Give yourself more time for each movement.",
                systemName: "metronome",
                isOn: selection.slowPace,
                action: { selection.slowPace.toggle() }
            )

            difficultyOptionRow(
                title: "Reduce reps",
                subtitle: "Lower the target for this set.",
                systemName: "minus.circle",
                isOn: selection.reduceReps,
                action: { selection.reduceReps.toggle() }
            )

            difficultyOptionRow(
                title: "Short rest",
                subtitle: "Take a short rest before continuing.",
                systemName: "cup.and.saucer",
                isOn: selection.shortRest,
                action: { selection.shortRest.toggle() }
            )

            difficultyOptionRow(
                title: "Easier version",
                subtitle: "Use a gentler version of the movement.",
                systemName: "figure.walk.motion",
                isOn: selection.easierVersion,
                action: { selection.easierVersion.toggle() }
            )
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
    }

    private var buttonSection: some View {
        HStack(spacing: 12) {
            Button("Cancel", action: onCancel)
                .buttonStyle(DifficultyOutlineActionStyle())

            Button("Apply changes") {
                onApply(selection)
            }
            .buttonStyle(DifficultyPrimaryActionStyle())
            .disabled(!selection.hasSelection)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
    }

    private func difficultyOptionRow(
        title: String,
        subtitle: String,
        systemName: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill((isOn ? Color(red: 0.95, green: 0.92, blue: 1.0) : Color(red: 0.96, green: 0.97, blue: 0.99)))
                        .frame(width: 54, height: 54)

                    Image(systemName: systemName)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(isOn ? Color(red: 0.56, green: 0.18, blue: 1.0) : Color(red: 0.24, green: 0.29, blue: 0.40))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.29))

                    Text(subtitle)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(isOn ? Color(red: 0.56, green: 0.18, blue: 1.0) : Color(red: 0.75, green: 0.78, blue: 0.84))
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(isOn ? Color(red: 0.82, green: 0.72, blue: 1.0) : Color(red: 0.88, green: 0.90, blue: 0.94), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct DifficultyPrimaryActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 0.56, green: 0.18, blue: 1.0))
            )
            .opacity(configuration.isPressed ? 0.92 : 1)
    }
}

private struct DifficultyOutlineActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(Color(red: 0.22, green: 0.27, blue: 0.37))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(red: 0.82, green: 0.85, blue: 0.90), lineWidth: 1.5)
            )
            .opacity(configuration.isPressed ? 0.92 : 1)
    }
}
