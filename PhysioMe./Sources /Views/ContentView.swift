//
//  ContentView.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 22/10/2025.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var vm = PoseViewModel()

    var body: some View {
        ZStack {
            CameraView(sampleHandler: vm.handleSampleBuffer)
                .ignoresSafeArea()

            SkeletonOverlay(points: vm.currentPoints, size: vm.previewSize)

            VStack {
                HStack {
                    Text("PhysioMe – Week 1")
                        .font(.headline)
                        .padding(8)
                        .background(.ultraThinMaterial)
                        .cornerRadius(8)
                    Spacer()
                }
                .padding()

                Spacer()

                VStack(spacing: 8) {
                    Text("Angle: \(Int(vm.displayAngle))°")
                        .font(.title3).bold()
                    Text(vm.hint)
                        .font(.subheadline)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
                .cornerRadius(12)
                .padding()
            }
        }
        .onAppear { vm.start() }
        .onDisappear { vm.stop() }
    }
}
