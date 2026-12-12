import Foundation

enum PackedVideoLayout: String, CaseIterable {
    case halfSBS, fullSBS, halfTopBottom, fullTopBottom, mono

    var title: String {
        switch self {
        case .halfSBS: "Half SBS"
        case .fullSBS: "Full SBS"
        case .halfTopBottom: "Half Top-Bottom"
        case .fullTopBottom: "Full Top-Bottom"
        case .mono: "2D"
        }
    }

    var aspectMultiplier: Double {
        switch self {
        case .fullSBS: 0.5
        case .fullTopBottom: 2
        default: 1
        }
    }

    func crop(for eye: StereoEye) -> SIMD4<Float> {
        let half: Float = eye == .left ? 0 : 0.5
        switch self {
        case .halfSBS, .fullSBS: return SIMD4(half, 0, 0.5, 1)
        case .halfTopBottom, .fullTopBottom: return SIMD4(0, half, 1, 0.5)
        case .mono: return SIMD4(0, 0, 1, 1)
        }
    }
}
