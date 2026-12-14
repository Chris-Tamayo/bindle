import UIKit

/// Photos for UI tests (`-ui-testing -scan-fixture`), drawn so the real Vision
/// pipeline (edges, straightening, text) runs without a camera.
enum ScanFixture {
    /// A printed card for the fixtures: name, HP, number (nil: none printed).
    struct Card {
        let name: String
        let hitPoints: String
        let number: String?
        var color = UIColor(red: 0.98, green: 0.86, blue: 0.35, alpha: 1)
    }

    static let pikachu = Card(name: "Pikachu", hitPoints: "60 HP", number: "58/102")

    /// Base Set Pikachu on a dark table.
    static func photo() -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        return render(size) { _ in
            draw(pikachu, in: CGRect(x: 135, y: 130, width: 630, height: 880))
        }
    }

    /// A 9-pocket page: four cards with numbers, one with only a name (a
    /// low-confidence read that should ask), and four empty pockets.
    static func page() -> UIImage {
        let pockets: [Card?] = [
            pikachu,
            Card(name: "Charizard", hitPoints: "120 HP", number: "4/102", color: UIColor(red: 0.93, green: 0.45, blue: 0.3, alpha: 1)),
            nil,
            Card(name: "Eevee", hitPoints: "50 HP", number: "51/64", color: UIColor(red: 0.85, green: 0.8, blue: 0.7, alpha: 1)),
            nil,
            Card(name: "Gengar", hitPoints: "80 HP", number: nil, color: UIColor(red: 0.6, green: 0.5, blue: 0.8, alpha: 1)),
            Card(name: "Mewtwo", hitPoints: "60 HP", number: "10/102", color: UIColor(red: 0.75, green: 0.65, blue: 0.85, alpha: 1)),
            nil,
            nil,
        ]
        let pocket = CGSize(width: 660, height: 900)
        let margin: CGFloat = 120
        let size = CGSize(width: pocket.width * 3 + margin * 2, height: pocket.height * 3 + margin * 2)
        return render(size) { context in
            // The binder page: dark sleeves on a lighter table.
            UIColor(white: 0.08, alpha: 1).setFill()
            context.fill(CGRect(x: margin, y: margin, width: pocket.width * 3, height: pocket.height * 3))
            for (index, card) in pockets.enumerated() {
                let origin = CGPoint(x: margin + CGFloat(index % 3) * pocket.width, y: margin + CGFloat(index / 3) * pocket.height)
                UIColor(white: 0.3, alpha: 1).setStroke()
                UIBezierPath(rect: CGRect(origin: origin, size: pocket).insetBy(dx: 4, dy: 4)).stroke()
                guard let card else { continue }
                draw(card, in: CGRect(x: origin.x + 15, y: origin.y + 18, width: 630, height: 864))
            }
        }
    }

    private static func render(_ size: CGSize, _ body: (UIGraphicsImageRendererContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.12, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            body(context)
        }
    }

    private static func draw(_ card: Card, in frame: CGRect) {
        card.color.setFill()
        UIBezierPath(roundedRect: frame, cornerRadius: 30).fill()
        UIColor(white: 0.97, alpha: 1).setFill()
        UIBezierPath(rect: frame.insetBy(dx: 28, dy: 28)).fill()
        UIColor(red: 0.55, green: 0.72, blue: 0.86, alpha: 1).setFill()
        UIBezierPath(rect: CGRect(x: frame.minX + 60, y: frame.minY + 130, width: frame.width - 120, height: 330)).fill()
        func text(_ string: String, size: CGFloat, weight: UIFont.Weight, at point: CGPoint) {
            (string as NSString).draw(at: point, withAttributes: [
                .font: UIFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: UIColor.black,
            ])
        }
        text("Basic Pokémon", size: 20, weight: .regular, at: CGPoint(x: frame.minX + 50, y: frame.minY + 40))
        text(card.name, size: 54, weight: .bold, at: CGPoint(x: frame.minX + 50, y: frame.minY + 62))
        text(card.hitPoints, size: 34, weight: .bold, at: CGPoint(x: frame.maxX - 190, y: frame.minY + 70))
        text("Gnaw", size: 32, weight: .bold, at: CGPoint(x: frame.minX + 150, y: frame.minY + 520))
        text("10", size: 32, weight: .bold, at: CGPoint(x: frame.maxX - 120, y: frame.minY + 520))
        text("Illus. Mitsuhiro Arita", size: 16, weight: .regular, at: CGPoint(x: frame.minX + 50, y: frame.maxY - 70))
        if let number = card.number {
            text(number, size: 22, weight: .semibold, at: CGPoint(x: frame.maxX - 150, y: frame.maxY - 70))
        }
    }
}
