import XCTest
@testable import ClaudePetCore

final class PetShapeTests: XCTestCase {
    func testResolveDefaultsToPotato() {
        XCTAssertEqual(PetShapeChoice.resolve(nil), .potato)
        XCTAssertEqual(PetShapeChoice.resolve(""), .potato)
        XCTAssertEqual(PetShapeChoice.resolve("carrot"), .potato)
        XCTAssertEqual(PetShapeChoice.resolve(3), .potato)
    }

    func testResolveStoredValues() {
        XCTAssertEqual(PetShapeChoice.resolve("potato"), .potato)
        XCTAssertEqual(PetShapeChoice.resolve("goguma"), .goguma)
    }

    func testStoredValueRoundTrips() {
        for shape in PetShape.allCases {
            XCTAssertEqual(PetShapeChoice.resolve(shape.rawValue), shape)
        }
    }

    func testWindowHeight() {
        XCTAssertEqual(PetShape.potato.windowHeight, 64)
        XCTAssertEqual(PetShape.goguma.windowHeight, 80)
    }

    func testCarriedColorIndex() {
        XCTAssertEqual(PetShapeChoice.carriedColorIndex(3, paletteCount: 6), 3)
        XCTAssertEqual(PetShapeChoice.carriedColorIndex(5, paletteCount: 6), 5)
        XCTAssertEqual(PetShapeChoice.carriedColorIndex(6, paletteCount: 6), 0)
        XCTAssertEqual(PetShapeChoice.carriedColorIndex(-1, paletteCount: 6), 0)
    }
}
