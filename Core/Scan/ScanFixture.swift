import UIKit

/// A card photo for UI tests (`-ui-testing -scan-fixture`): Base Set Pikachu's
/// name and number drawn on a card-shaped blank, on a dark table, so the real
/// Vision pipeline (edges, straightening, text) runs without a camera.
enum ScanFixture {
    static func photo() -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.12, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let card = CGRect(x: 135, y: 130, width: 630, height: 880)
            UIColor(red: 0.98, green: 0.86, blue: 0.35, alpha: 1).setFill()
            UIBezierPath(roundedRect: card, cornerRadius: 30).fill()
            UIColor(white: 0.97, alpha: 1).setFill()
            UIBezierPath(rect: card.insetBy(dx: 28, dy: 28)).fill()
            UIColor(red: 0.55, green: 0.72, blue: 0.86, alpha: 1).setFill()
            UIBezierPath(rect: CGRect(x: card.minX + 60, y: card.minY + 130, width: card.width - 120, height: 330)).fill()
            func draw(_ text: String, size: CGFloat, weight: UIFont.Weight, at point: CGPoint) {
                (text as NSString).draw(at: point, withAttributes: [
                    .font: UIFont.systemFont(ofSize: size, weight: weight),
                    .foregroundColor: UIColor.black,
                ])
            }
            draw("Basic Pokémon", size: 20, weight: .regular, at: CGPoint(x: card.minX + 50, y: card.minY + 40))
            draw("Pikachu", size: 54, weight: .bold, at: CGPoint(x: card.minX + 50, y: card.minY + 62))
            draw("60 HP", size: 34, weight: .bold, at: CGPoint(x: card.maxX - 170, y: card.minY + 70))
            draw("Gnaw", size: 32, weight: .bold, at: CGPoint(x: card.minX + 150, y: card.minY + 520))
            draw("10", size: 32, weight: .bold, at: CGPoint(x: card.maxX - 120, y: card.minY + 520))
            draw("Thunder Jolt", size: 32, weight: .bold, at: CGPoint(x: card.minX + 150, y: card.minY + 620))
            draw("Illus. Mitsuhiro Arita", size: 16, weight: .regular, at: CGPoint(x: card.minX + 50, y: card.maxY - 70))
            draw("58/102", size: 22, weight: .semibold, at: CGPoint(x: card.maxX - 150, y: card.maxY - 70))
        }
    }
}
