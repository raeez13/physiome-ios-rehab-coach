import SwiftUI

// User-confirmed pain report sheet. The app records what the user reports; it
// does not infer pain as a direct camera/model output.
struct PainReportSheetView: View {
    let onBack: () -> Void
    let onContinue: (DetailedPainReport) -> Void
    let onReduceDifficulty: (DetailedPainReport) -> Void
    let onEndSession: (DetailedPainReport) -> Void

    @State private var bodyArea: String?
    @State private var painScore = 5.0
    @State private var feelingType: String?
    @State private var onset: String?
    @State private var notes = ""

    private let bodyAreas = ["shoulder", "knee", "back", "hip", "elbow", "wrist", "neck", "other"]
    private let feelingTypes = ["sharp", "aching", "pulling", "burning", "pins and needles", "stiffness", "other"]
    private let onsetOptions = ["before session", "during this rep", "after last set"]

    private var canSubmit: Bool {
        bodyArea != nil && feelingType != nil && onset != nil
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .trailing) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(Color.black.opacity(0.20))
                    .ignoresSafeArea()

                drawerContent(maxWidth: min(max(geo.size.width * 0.46, 580), 720), screenHeight: geo.size.height)
            }
        }
    }

    private func drawerContent(maxWidth: CGFloat, screenHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            headerSection
            Divider()
                .overlay(Color(red: 0.88, green: 0.90, blue: 0.94))
            formContent
            Divider()
                .overlay(Color(red: 0.88, green: 0.90, blue: 0.94))
            actionBar
        }
        .frame(width: maxWidth)
        .frame(maxHeight: screenHeight)
        .background(Color.white)
        .shadow(color: Color.black.opacity(0.14), radius: 22, x: -8, y: 0)
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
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
                Text("Are you feeling pain or discomfort?")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.29))

                Text("Help us understand what you're experiencing")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 1.0, green: 0.96, blue: 0.90))
                    .frame(width: 48, height: 48)

                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color(red: 1.0, green: 0.40, blue: 0.00))
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 28)
        .padding(.bottom, 22)
    }

    private var formContent: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                PainSection(title: "Where does it hurt?") {
                    PainChipCloud(options: bodyAreas, selection: bodyArea) { selected in
                        bodyArea = selected
                    }
                }

                painScoreSection

                PainSection(title: "How does it feel?") {
                    PainChipCloud(options: feelingTypes, selection: feelingType) { selected in
                        feelingType = selected
                    }
                }

                PainSection(title: "When did it start?") {
                    PainChipCloud(options: onsetOptions, selection: onset) { selected in
                        onset = selected
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Anything else to note?")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color(red: 0.19, green: 0.23, blue: 0.31))

                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.white)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color(red: 0.86, green: 0.89, blue: 0.93), lineWidth: 1)
                        )
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 24)
            .padding(.bottom, 28)
        }
    }

    private var painScoreSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Pain level:")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color(red: 0.19, green: 0.23, blue: 0.31))

                Text("\(Int(painScore))/10")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color(red: 1.0, green: 0.40, blue: 0.00))
            }

            Slider(value: $painScore, in: 0 ... 10, step: 1)
                .tint(Color(red: 1.0, green: 0.48, blue: 0.08))

            HStack {
                Text("No pain")
                Spacer()
                Text("Moderate")
                Spacer()
                Text("Severe")
            }
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
        }
    }

    private var actionBar: some View {
        VStack(spacing: 12) {
            Button(action: submitContinue) {
                Text("Continue with caution")
            }
            .buttonStyle(PainPrimaryActionStyle())
            .disabled(!canSubmit)

            HStack(spacing: 12) {
                Button(action: submitReduceDifficulty) {
                    Label("Reduce difficulty", systemImage: "arrow.turn.down.right")
                }
                .buttonStyle(PainOutlineActionStyle())
                .disabled(!canSubmit)

                Button(action: submitEndSession) {
                    Label("End session", systemImage: "xmark")
                }
                .buttonStyle(PainOutlineActionStyle())
                .disabled(!canSubmit)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 22)
        .padding(.bottom, 26)
        .background(Color.white)
    }

    private func submitContinue() {
        guard let report = makeReport() else { return }
        onContinue(report)
    }

    private func submitReduceDifficulty() {
        guard let report = makeReport() else { return }
        onReduceDifficulty(report)
    }

    private func submitEndSession() {
        guard let report = makeReport() else { return }
        onEndSession(report)
    }

    private func makeReport() -> DetailedPainReport? {
        guard let bodyArea, let feelingType, let onset else { return nil }

        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let noteValue = trimmedNotes.isEmpty ? nil : trimmedNotes

        return DetailedPainReport(
            bodyArea: bodyArea,
            painScore: Int(painScore),
            feelingType: feelingType,
            onset: onset,
            notes: noteValue
        )
    }
}

private struct PainSection<Content: View>: View {
    let title: String
    private let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color(red: 0.19, green: 0.23, blue: 0.31))

            content
        }
    }
}

private struct PainChipCloud: View {
    let options: [String]
    let selection: String?
    let onSelect: (String) -> Void

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(options, id: \.self) { option in
                Button {
                    onSelect(option)
                } label: {
                    Text(option.capitalized)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(selection == option ? Color.white : Color(red: 0.22, green: 0.27, blue: 0.37))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selection == option ? Color(red: 0.20, green: 0.44, blue: 1.0) : Color.white)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(selection == option ? Color.clear : Color(red: 0.86, green: 0.89, blue: 0.93), lineWidth: 1.5)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PainPrimaryActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 0.32, green: 0.78, blue: 0.36))
            )
            .opacity(configuration.isPressed ? 0.92 : 1)
    }
}

private struct PainOutlineActionStyle: ButtonStyle {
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
