import Testing
@testable import BenQ3DPlayer

@Test func packedLayoutsSelectEachEyeAndRestoreAspect() {
    #expect(PackedVideoLayout.halfSBS.crop(for: .right) == SIMD4(0.5, 0, 0.5, 1))
    #expect(PackedVideoLayout.fullSBS.crop(for: .left) == SIMD4(0, 0, 0.5, 1))
    #expect(PackedVideoLayout.halfTopBottom.crop(for: .right) == SIMD4(0, 0.5, 1, 0.5))
    #expect(PackedVideoLayout.fullTopBottom.crop(for: .left) == SIMD4(0, 0, 1, 0.5))
    #expect(PackedVideoLayout.mono.crop(for: .right) == SIMD4(0, 0, 1, 1))
    #expect(PackedVideoLayout.fullSBS.aspectMultiplier == 0.5)
    #expect(PackedVideoLayout.fullTopBottom.aspectMultiplier == 2)
    #expect(PackedVideoLayout.halfSBS.aspectMultiplier == 1)
    #expect(PackedVideoLayout.halfTopBottom.aspectMultiplier == 1)
}
