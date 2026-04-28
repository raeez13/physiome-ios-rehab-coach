//
//  ContentView.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 22/10/2025.
//

import SwiftUI

// Prototype camera/control layout retained for quick pose-debugging outside the
// polished home-to-session flow.
struct ContentView: View {
    @StateObject private var vm = PoseViewModel()

    var body: some View {
        // Landscape split layout
        HStack(spacing: 0) {
            // Left: camera + skeleton overlay
            ZStack {
                CameraView(
                    sampleHandler: vm.handleSampleBuffer,
                    desiredZoomFactor: vm.exercise.defaultCameraZoomFactor
                )
                    .ignoresSafeArea()
                SkeletonOverlay(points: vm.currentPoints, size: vm.previewSize)

                // Minimal HUD
                VStack {
                    HStack {
                        TagCapsule(text: "PhysioMe", systemName: "figure.walk.motion")
                        Spacer()
                        TagCapsule(text: vm.exercise.displayName, systemName: "target")
                    }
                    .padding(.horizontal, 16).padding(.top, 10)

                    Spacer()

                    // Angle + message
                    VStack(spacing: 6) {
                        Text("\(Int(vm.displayAngle))°")
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                        Text(vm.hint)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    .padding(.bottom, 14)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)
            .background(Color.black.edgesIgnoringSafeArea(.all))

            // Right: control panel
            ControlPanel(vm: vm)
                .frame(width: 360)
                .background(.thinMaterial)
        }
        .onAppear {
            // optional: force landscape look/feel on appear
        }
    }
}

// Small pill label
struct TagCapsule: View {
    let text: String
    let systemName: String
    var body: some View {
        Label(text, systemImage: systemName)
            .font(.caption)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
    }
}
