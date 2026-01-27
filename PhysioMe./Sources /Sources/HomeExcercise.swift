//
//  HomeExcercise.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 02/12/2025.
//

// HomeModels.swift

import Foundation

struct HomeExercise: Identifiable {
    let id: String
    let name: String
    let category: String
    let description: String
    let sets: Int
    let reps: Int
    let prescribedBy: String
    let date: String
}
