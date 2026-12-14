import Foundation

struct DropPose {
    let id: Int
    var center: CGPoint
    let radius: CGFloat
    var stretch: CGFloat
}

// Positions and labels share a coordinate system, including during touch and release.
enum DropLayout {
    static func positions(tasks: [Homework], today: Int, size: CGSize, time: Double,
                          moving: Bool, held: Int?, displacement: CGSize) -> [DropPose] {
        guard !tasks.isEmpty, size.width > 0, size.height > 0 else { return [] }
        let cell = size.width / 3
        let rows = (tasks.count + 2) / 3
        let rowHeight = size.height / CGFloat(rows)
        var poses = tasks.enumerated().map { index, item -> DropPose in
            let row = index / 3, column = index % 3
            let count = min(3, tasks.count - row * 3)
            let phase = Double(item.id % 37) * 0.81
            let days = min(7, max(0, item.due - today))
            let urgency = 1 - CGFloat(days) / 7
            let radius = min(cell, rowHeight) * (0.32 + urgency * 0.065 + CGFloat(item.priority) * 0.018)
            let sway = moving ? sin(time * 0.82 + phase) * 0.082 : 0
            let lift = moving ? cos(time * 0.64 + phase) * 0.09 : 0
            let cx = (CGFloat(3-count)/2 + CGFloat(column) + 0.5 + sway) * cell
            let cy = (CGFloat(row) + 0.5 + lift) * rowHeight
            let breath = moving ? sin(time + phase) * 0.028 : 0
            return DropPose(id: item.id, center: CGPoint(x: cx, y: cy), radius: radius, stretch: 1 + breath)
        }
        let hand = poses.firstIndex { $0.id == held }
        if let hand {
            poses[hand].center.x += displacement.width
            poses[hand].center.y += displacement.height
            poses[hand].stretch += min(0.09, hypot(displacement.width, displacement.height) / 600)
        }
        for _ in 0..<4 {
            for i in poses.indices {
                for j in poses.indices where j > i {
                    let dx = poses[j].center.x - poses[i].center.x
                    let dy = poses[j].center.y - poses[i].center.y
                    let distance = hypot(dx, dy)
                    let overlap = poses[i].radius + poses[j].radius + 2 - distance
                    guard overlap > 0 else { continue }
                    let nx = distance > 0.01 ? dx / distance : 1
                    let ny = distance > 0.01 ? dy / distance : 0
                    let share: CGFloat = i == hand ? 0 : (j == hand ? 1 : 0.5)
                    poses[i].center.x -= share * overlap * nx
                    poses[i].center.y -= share * overlap * ny
                    poses[j].center.x += (1-share) * overlap * nx
                    poses[j].center.y += (1-share) * overlap * ny
                }
            }
            for i in poses.indices {
                let r = poses[i].radius * max(poses[i].stretch, 1 / poses[i].stretch)
                poses[i].center.x = min(size.width-r, max(r, poses[i].center.x))
                poses[i].center.y = min(size.height-r, max(r, poses[i].center.y))
            }
        }
        return poses
    }

    static func rebound(_ displacement: CGSize, velocity: CGSize, elapsed t: Double) -> CGSize {
        guard t < 0.9 else { return .zero }
        // Damped oscillator with continuous position and the finger's release velocity.
        func axis(_ x: CGFloat, _ v: CGFloat) -> CGFloat {
            exp(-8 * t) * (x * cos(12 * t) + (v + 8*x) / 12 * sin(12*t))
        }
        return CGSize(width: axis(displacement.width, velocity.width), height: axis(displacement.height, velocity.height))
    }
}
