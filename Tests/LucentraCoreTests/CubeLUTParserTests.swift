import XCTest
import CoreImage
@testable import LucentraCore

final class CubeLUTParserTests: XCTestCase {
    func testParseValidIdentityCubeLUT() throws {
        let cubeText = """
        # Sample 2x2x2 Identity 3D LUT
        TITLE "Studio Neutral 2"
        DOMAIN_MIN 0.0 0.0 0.0
        DOMAIN_MAX 1.0 1.0 1.0
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        1.0 0.0 0.0
        0.0 1.0 0.0
        1.0 1.0 0.0
        0.0 0.0 1.0
        1.0 0.0 1.0
        0.0 1.0 1.0
        1.0 1.0 1.0
        """

        let lut = try CubeLUTParser().parse(content: cubeText)
        XCTAssertEqual(lut.title, "Studio Neutral 2")
        XCTAssertEqual(lut.dimension, 2)
        // 2^3 entries * 4 floats * 4 bytes = 128 bytes
        XCTAssertEqual(lut.rgbaData.count, 128)
    }

    func testMissingDimensionThrows() {
        let invalid = """
        TITLE "Broken"
        0.0 0.0 0.0
        """
        XCTAssertThrowsError(try CubeLUTParser().parse(content: invalid))
    }

    func testMismatchedEntryCountThrows() {
        let invalid = """
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        1.0 1.0 1.0
        """
        XCTAssertThrowsError(try CubeLUTParser().parse(content: invalid))
    }

    func testApplyingCustomCubeLUTInRenderEngine() throws {
        // Warm-tinted 2x2x2 cube
        let cubeText = """
        TITLE "Warm Tint"
        LUT_3D_SIZE 2
        0.05 0.0 0.0
        1.0 0.1 0.0
        0.1 0.9 0.0
        1.0 0.95 0.05
        0.05 0.0 0.8
        1.0 0.1 0.8
        0.1 0.9 0.8
        1.0 0.95 0.85
        """
        let lutURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("lucentra-test-\(UUID().uuidString).cube")
        try cubeText.write(to: lutURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: lutURL) }

        let base = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        var settings = EditSettings()
        settings.customLUTPath = lutURL.path
        settings.lutIntensity = 0.8

        let engine = LucentraRenderEngine()
        let out = engine.render(source: base, settings: settings)
        let cg = engine.makeCGImage(from: out)
        XCTAssertNotNil(cg)
        XCTAssertEqual(cg?.width, 64)
        XCTAssertEqual(cg?.height, 64)
    }
}
