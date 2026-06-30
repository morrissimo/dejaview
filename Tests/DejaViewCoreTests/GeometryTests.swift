import Testing
import Foundation
@testable import DejaViewCore

@Test func pointCodableRoundTrips() throws {
    let p = Point(x: -10, y: 20)
    let data = try JSONEncoder().encode(p)
    let decoded = try JSONDecoder().decode(Point.self, from: data)
    #expect(decoded == p)
}
