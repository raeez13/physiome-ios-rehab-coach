//
//  AngleMath.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import CoreGraphics

enum AngleMath {
    /// Angle at point b formed by segments b->a and b->c (degrees)
    static func angleAt(b: CGPoint, a: CGPoint, c: CGPoint) -> CGFloat {
        let v1 = CGVector(dx: a.x - b.x, dy: a.y - b.y)
        let v2 = CGVector(dx: c.x - b.x, dy: c.y - b.y)
        let dot = v1.dx*v2.dx + v1.dy*v2.dy
        let m1 = sqrt(v1.dx*v1.dx + v1.dy*v1.dy)
        let m2 = sqrt(v2.dx*v2.dx + v2.dy*v2.dy)
        guard m1 > 0, m2 > 0 else { return 0 }
        let cosang = max(-1.0, min(1.0, dot / (m1*m2)))
        return CGFloat(acos(cosang) * 180 / .pi)
    }
}

