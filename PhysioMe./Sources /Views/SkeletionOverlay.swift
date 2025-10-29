//
//  SkeletionOverlay.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import SwiftUI
import Vision

struct SkeletonOverlay: View {
    let points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    let size: CGSize

    private let bones: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        (.rightShoulder, .rightElbow),
        (.rightElbow, .rightWrist),
        (.rightShoulder, .rightHip)
    ]

    var body: some View {
        Canvas { ctx, _ in
            // bones
            for (a, b) in bones {
                if let pa = points[a], let pb = points[b] {
                    var p = Path()
                    p.move(to: pa)
                    p.addLine(to: pb)
                    ctx.stroke(p, with: .color(.white.opacity(0.9)), lineWidth: 3)
                }
            }
            // joints
            for (_, pt) in points {
                let r: CGFloat = 5
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: 2*r, height: 2*r)),
                         with: .color(.cyan))
            }
        }
        .allowsHitTesting(false)
    }
}
