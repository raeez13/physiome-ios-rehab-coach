//
//  HomeExcercise.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 02/12/2025.
//

import Foundation

// Model used by the home screen to bridge therapist-style exercise cards into
// the pose engine's Exercise enum and optional side selection.
struct HomeExercise: Identifiable {
    let id: String
    let name: String
    let category: String
    let description: String
    let sets: Int
    let reps: Int
    let prescribedBy: String
    let date: String
    let poseExercise: Exercise
    let preferredSide: ExerciseSide?
}
