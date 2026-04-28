import SwiftUI

// Rest overlay shown from the pause flow. It gives the user a timed recovery
// option without changing the underlying rep/session state directly.
struct BreakRestSheetView: View {
    let suggestedSeconds: Int
    let onResume: () -> Void
    let onEndSession: () -> Void

    @State private var secondsRemaining: Int

    init(suggestedSeconds: Int, onResume: @escaping () -> Void, onEndSession: @escaping () -> Void) {
        let safeSeconds = max(10, suggestedSeconds)
        self.suggestedSeconds = safeSeconds
        self.onResume = onResume
        self.onEndSession = onEndSession
        _secondsRemaining = State(initialValue: safeSeconds)
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.18))
                .ignoresSafeArea()

            VStack(spacing: 28) {
                topIcon
                headerText
                timerRing
                guidanceText
                actionButtons
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 34)
            .frame(maxWidth: 576)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color.white.opacity(0.97))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .stroke(Color.white.opacity(0.95), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 28, x: 0, y: 18)
            .padding(.horizontal, 20)
        }
        .onReceive(Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()) { _ in
            guard secondsRemaining > 0 else { return }
            secondsRemaining -= 1
        }
        .onChange(of: suggestedSeconds) { _, newValue in
            secondsRemaining = max(10, newValue)
        }
    }

    private var topIcon: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.84, green: 0.91, blue: 1.0))
                .frame(width: 64, height: 64)

            Image(systemName: "cup.and.saucer")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Color(red: 0.18, green: 0.40, blue: 1.0))
        }
    }

    private var headerText: some View {
        VStack(spacing: 10) {
            Text("Take a short break")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.29))

            Text("Rest and recover before continuing")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
        }
    }

    private var timerRing: some View {
        ZStack {
            Circle()
                .stroke(Color(red: 0.89, green: 0.90, blue: 0.93), lineWidth: 12)
                .frame(width: 214, height: 214)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    Color(red: 0.29, green: 0.67, blue: 0.89),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 214, height: 214)
                .animation(.linear(duration: 0.25), value: secondsRemaining)

            VStack(spacing: 2) {
                Text(timeString)
                    .font(.system(size: 54, weight: .regular, design: .rounded))
                    .foregroundStyle(Color(red: 0.16, green: 0.20, blue: 0.29))

                Text("remaining")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Color(red: 0.39, green: 0.46, blue: 0.57))
            }
        }
    }

    private var guidanceText: some View {
        Text("Take deep breaths and relax your muscles")
            .font(.system(size: 16, weight: .regular))
            .foregroundStyle(Color(red: 0.56, green: 0.61, blue: 0.69))
    }

    private var actionButtons: some View {
        VStack(spacing: 14) {
            Button(action: onResume) {
                Label("Skip break and resume", systemImage: "play.fill")
            }
            .buttonStyle(BreakPrimaryActionStyle())

            Button(action: onEndSession) {
                Label("End session", systemImage: "xmark")
            }
            .buttonStyle(BreakOutlineActionStyle())
        }
        .frame(maxWidth: .infinity)
    }

    private var progress: CGFloat {
        CGFloat(Double(max(0, suggestedSeconds - secondsRemaining)) / Double(max(1, suggestedSeconds)))
    }

    private var timeString: String {
        let minutes = secondsRemaining / 60
        let seconds = secondsRemaining % 60
        return "\(minutes):\(String(format: "%02d", seconds))"
    }
}

private struct BreakPrimaryActionStyle: ButtonStyle {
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

private struct BreakOutlineActionStyle: ButtonStyle {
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
