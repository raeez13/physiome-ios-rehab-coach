import SwiftUI

// Lightweight display model for the home screen's care-plan cards.
struct HomeExcercise: Identifiable {
    let id: String
    let name: String
    let category: String
    let description: String
    let sets: Int
    let reps: Int
    let prescribedBy: String
    let date: String
}

struct HealingHomeView: View {

    // Demo prescription data. A production version would load this from a
    // therapist plan or backend service.
    private let userName = "Emma"

    private let exercises: [HomeExercise] = [
        HomeExercise(
            id: "ex_shoulder_raise",
            name: "Shoulder Raise",
            category: "Shoulder",
            description: "Mindful shoulder movement to restore flexibility",
            sets: 3,
            reps: 10,
            prescribedBy: "Dr. Sarah Mitchell",
            date: "Dec 1, 2024",
            poseExercise: .shoulderRaise,
            preferredSide: .right
        ),
        HomeExercise(
            id: "ex_deep_squat",
            name: "Deep Squat",
            category: "Lower Body",
            description: "Controlled squat depth with upright posture and even weight through both legs",
            sets: 3,
            reps: 8,
            prescribedBy: "Dr. Sarah Mitchell",
            date: "Dec 1, 2024",
            poseExercise: .deepSquat,
            preferredSide: nil
        ),
        HomeExercise(
            id: "ex_active_straight_leg_raise",
            name: "Active Straight Leg Raise",
            category: "Lower Body",
            description: "Lift one leg with control while keeping the other leg quiet and stable",
            sets: 2,
            reps: 8,
            prescribedBy: "Dr. Sarah Mitchell",
            date: "Dec 1, 2024",
            poseExercise: .activeStraightLegRaise,
            preferredSide: .right
        )
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.99, blue: 0.98),
                    Color(red: 0.94, green: 0.98, blue: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                    HealingTagView()

                    // Greeting
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Hello, \(userName)")
                            .font(.title2)
                            .fontWeight(.semibold)

                        Text("Take a deep breath and settle in. Your recovery journey continues today.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    CareTeamCardView(
                        careTeamName: "Dr. Sarah Mitchell",
                        specialty: "Physical Therapy",
                        numExercises: exercises.count
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Today's Care Plan")
                            .font(.headline)

                        Text("Personalized exercises selected for your recovery")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)

                    // THIS is the navigation to the session screen
                    ForEach(exercises) { ex in
                        NavigationLink {
                            ExerciseSessionView(exercise: ex)
                        } label: {
                            ExercisePlanCardView(exercise: ex)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
        }
    }
}

// MARK: - Components

struct HealingTagView: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.footnote)
            Text("Your healing space")
                .font(.footnote)
                .fontWeight(.medium)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.9))
        )
        .overlay(
            Capsule()
                .stroke(Color.green.opacity(0.25), lineWidth: 0.5)
        )
        .foregroundStyle(Color.green)
    }
}

struct CareTeamCardView: View {
    let careTeamName: String
    let specialty: String
    let numExercises: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {

                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.55))
                    Text("🧑‍⚕️")
                        .font(.title2)
                }
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Your care team")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text(careTeamName)
                        .font(.headline)

                    Text(specialty)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.9))
                    Image(systemName: "bubble.left")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 36, height: 36)
            }

            HStack(spacing: 8) {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)

                Text("\(numExercises) exercises prescribed for today")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary)

                Spacer()
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.4))
            )
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.94, green: 0.96, blue: 1.0),
                            Color(red: 0.90, green: 0.97, blue: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.7), lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 18, x: 0, y: 10)
    }
}

struct ExercisePlanCardView: View {
    let exercise: HomeExercise

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {

                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(red: 0.92, green: 0.98, blue: 0.96))
                    Text("🌸")
                        .font(.title2)
                }
                .frame(width: 64, height: 64)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        Text(exercise.name)
                            .font(.headline)

                        Spacer()

                        Capsule()
                            .fill(Color(red: 0.82, green: 0.97, blue: 0.93))
                            .overlay(
                                Text(exercise.category)
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(Color(red: 0.09, green: 0.57, blue: 0.50))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                            )
                    }

                    Text(exercise.description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        Text("\(exercise.sets) sets")
                        Text("•")
                        Text("\(exercise.reps) reps each")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 6) {
                Text("Prescribed by \(exercise.prescribedBy)")
                Text("•")
                Text(exercise.date)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color.white)
        )
        .shadow(color: Color.black.opacity(0.04), radius: 14, x: 0, y: 8)
    }
}
