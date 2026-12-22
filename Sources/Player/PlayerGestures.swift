import SwiftUI
import UIKit

/// Hình VLC và lớp cử chỉ: chạm ẩn hiện nút, chạm đúp tua, vuốt dọc chỉnh sáng/tiếng, kéo ngang để tua, giữ để phát 2x.
struct PlayerCanvas: UIViewRepresentable {
    let model: PlayerModel
    let locked: Bool
    let onTap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let root = UIView()
        root.backgroundColor = .black
        let surface = model.surface
        surface.frame = root.bounds
        surface.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        root.addSubview(surface)

        let c = context.coordinator
        let double = UITapGestureRecognizer(target: c, action: #selector(Coordinator.doubleTap(_:)))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: c, action: #selector(Coordinator.singleTap(_:)))
        single.require(toFail: double)
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:)))
        pan.maximumNumberOfTouches = 1
        let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:)))
        root.addGestureRecognizer(double)
        root.addGestureRecognizer(single)
        root.addGestureRecognizer(pan)
        root.addGestureRecognizer(hold)
        return root
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.parent = self }

    @MainActor
    final class Coordinator: NSObject {
        var parent: PlayerCanvas
        private var dragging: PlayerModel.Level?
        private var startLevel: Float = 0
        private var seeking = false

        init(_ parent: PlayerCanvas) { self.parent = parent }

        private func side(_ g: UIGestureRecognizer) -> Int64 {
            guard let view = g.view else { return 1 }
            return g.location(in: view).x < view.bounds.midX ? -1 : 1
        }

        @objc func singleTap(_ g: UITapGestureRecognizer) {
            if !parent.locked && parent.model.isJumping {
                parent.model.jump(side(g))
            } else {
                parent.onTap()
            }
        }

        @objc func doubleTap(_ g: UITapGestureRecognizer) {
            if parent.locked { parent.onTap() } else { parent.model.jump(side(g)) }
        }

        @objc func hold(_ g: UILongPressGestureRecognizer) {
            switch g.state {
            case .began: if !parent.locked { parent.model.holdFast(true) }
            case .ended, .cancelled, .failed: parent.model.holdFast(false)
            default: break
            }
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let view = g.view, !parent.locked else { return }
            switch g.state {
            case .began:
                let speed = g.velocity(in: view)
                let start = g.location(in: view)
                // Mép trên dưới để cho cử chỉ hệ thống (kéo thông báo, về màn hình chính).
                let inside = start.y > view.bounds.height * 0.12 && start.y < view.bounds.height * 0.88
                guard inside else { return }
                if abs(speed.x) > abs(speed.y) {
                    seeking = parent.model.beginDrag()
                    return
                }
                let kind: PlayerModel.Level = start.x < view.bounds.midX ? .brightness : .volume
                dragging = kind
                startLevel = parent.model.currentLevel(kind)
            case .changed:
                if seeking {
                    parent.model.moveDrag(Double(g.translation(in: view).x / max(1, view.bounds.width)))
                    return
                }
                guard let kind = dragging else { return }
                let moved = -g.translation(in: view).y / (view.bounds.height * 0.7)
                parent.model.setLevel(kind, startLevel + Float(moved))
            default:
                if seeking { parent.model.endDrag(apply: g.state == .ended) }
                seeking = false
                dragging = nil
            }
        }
    }
}
