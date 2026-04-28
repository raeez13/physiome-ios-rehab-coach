//
//  PhysioMe_App.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import SwiftUI

// App entry point. Keeping launch small makes it clear that the main user flow
// starts in HealingHomeView rather than hiding setup work in global state.
@main
struct PhysioMe_App: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                HealingHomeView()
            }
        }
    }
}
