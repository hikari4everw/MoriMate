import XCTest
@testable import DesktopPetCore

final class WindowLayoutTests: XCTestCase {
    func testNegativeCoordinateScreenAndOversizedWindow() {
        let screen = CGRect(x: -1440, y: -200, width: 1440, height: 850)
        XCTAssertEqual(WindowLayout.fit(proposed: CGRect(x: -1600, y: 800, width: 380, height: 620), visibleFrame: screen),
                       CGRect(x: -1440, y: 30, width: 380, height: 620))
        XCTAssertEqual(WindowLayout.fit(proposed: CGRect(x: 100, y: 100, width: 900, height: 670),
            visibleFrame: CGRect(x: 0, y: 0, width: 500, height: 400)), CGRect(x: 0, y: 0, width: 500, height: 400))
    }

    func testFitAfterScreenRemovalDoesNotOverwriteSavedPreference() throws {
        var placement = WindowPlacement()
        let pet = CGRect(x: -1200, y: 100, width: 380, height: 620)
        let expanded = CGRect(x: 80, y: 50, width: 1000, height: 720)
        placement.remember(pet, mode: .pet)
        placement.remember(expanded, mode: .window)
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        XCTAssertEqual(placement.frame(for: .pet, visibleFrame: screen).origin.x, 0)
        XCTAssertEqual(placement.frame(for: .window, visibleFrame: screen), expanded)
        XCTAssertEqual(placement.petFrame, pet)
        let restored = try JSONDecoder().decode(WindowPlacement.self, from: JSONEncoder().encode(placement))
        XCTAssertEqual(restored.frame(for: .pet, visibleFrame: CGRect(x: -1440, y: 0, width: 1440, height: 900)), pet)
        XCTAssertEqual(restored.windowFrame, expanded)
    }
}
