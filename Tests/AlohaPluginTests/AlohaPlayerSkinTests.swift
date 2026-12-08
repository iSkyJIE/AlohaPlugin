import XCTest
@testable import AlohaPlugin

final class AlohaPlayerSkinTests: XCTestCase {
    func testAllFourOriginalSkinIdentifiersAreAvailable() {
        XCTAssertEqual(
            Set(AlohaPlayerSkin.allCases.map(\.rawValue)),
            Set(["standard", "glass", "studio", "turntable"])
        )
    }

    func testSkinTitlesAreDistinct() {
        XCTAssertEqual(Set(AlohaPlayerSkin.allCases.map(\.title)).count, 4)
    }
}
