import CoreGraphics

enum HorizonSpacing {
    static let x1: CGFloat = 4
    static let x2: CGFloat = 8
    static let x3: CGFloat = 12
    static let x4: CGFloat = 16
    static let x6: CGFloat = 24
    static let x8: CGFloat = 32
    static let x12: CGFloat = 48
    static let x16: CGFloat = 64

    static let all: [CGFloat] = [x1, x2, x3, x4, x6, x8, x12, x16]
}

enum HorizonRadius {
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let extraLarge: CGFloat = 24
    static let sheet: CGFloat = 32

    static let all: [CGFloat] = [small, medium, large, extraLarge, sheet]
}

enum HorizonStroke {
    static let hairline: CGFloat = 0.5
}

enum HorizonLayout {
    static func innerRadius(outerRadius: CGFloat, padding: CGFloat) -> CGFloat {
        max(0, outerRadius - padding)
    }

    static func outerRadius(innerRadius: CGFloat, padding: CGFloat) -> CGFloat {
        max(0, innerRadius + padding)
    }
}
