//
//  SkeletionOverlay.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import SwiftUI
import Vision

/// Draws a full-body stick figure from NORMALIZED points (0..1).
/// Coordinates: x→right, y→down (SwiftUI view space).
struct SkeletonOverlay: View {
    let points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    let size: CGSize // kept for API compatibility

    private let bones: [(VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
        // Torso
        (.leftShoulder, .rightShoulder),
        (.leftHip, .rightHip),
        (.neck, .leftShoulder),
        (.neck, .rightShoulder),
        (.root, .leftHip),
        (.root, .rightHip),
        (.root, .neck),

        // Right arm
        (.rightShoulder, .rightElbow),
        (.rightElbow, .rightWrist),

        // Left arm
        (.leftShoulder, .leftElbow),
        (.leftElbow, .leftWrist),

        // Right leg
        (.rightHip, .rightKnee),
        (.rightKnee, .rightAnkle),

        // Left leg
        (.leftHip, .leftKnee),
        (.leftKnee, .leftAnkle)
    ]

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, _ in
                func toView(_ p: CGPoint) -> CGPoint {
                    CGPoint(x: p.x * geo.size.width, y: p.y * geo.size.height)
                }

                // Bones
                for (a, b) in bones {
                    if let pa = points[a], let pb = points[b] {
                        var path = Path()
                        path.move(to: toView(pa))
                        path.addLine(to: toView(pb))
                        ctx.stroke(path, with: .color(.white.opacity(0.95)), lineWidth: 3)
                    }
                }

                // Joints
                for (_, p) in points {
                    let pt = toView(p)
                    let r: CGFloat = 4.5
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: 2*r, height: 2*r)),
                             with: .color(.cyan))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
