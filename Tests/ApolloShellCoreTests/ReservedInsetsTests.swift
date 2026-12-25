import CoreGraphics
import Testing
@testable import ApolloShellCore

@Suite struct ReservedInsetsTests {
    let screen = CGRect(x: 100, y: 200, width: 1000, height: 800)

    @Test func everySide() {
        #expect(ReservedInsets(strip: CGRect(x: 100, y: 200, width: 44, height: 770), in: screen, side: .left) == ReservedInsets(left: 44))
        #expect(ReservedInsets(strip: CGRect(x: 1056, y: 200, width: 44, height: 770), in: screen, side: .right) == ReservedInsets(right: 44))
        #expect(ReservedInsets(strip: CGRect(x: 100, y: 200, width: 1000, height: 44), in: screen, side: .bottom) == ReservedInsets(bottom: 44))
    }

    @Test func topCountsTheMenuBar() {
        #expect(ReservedInsets(strip: CGRect(x: 100, y: 926, width: 1000, height: 44), in: screen, side: .top) == ReservedInsets(top: 74))
        #expect(ReservedInsets(strip: CGRect(x: 100, y: 956, width: 1000, height: 44), in: screen, side: .top) == ReservedInsets(top: 44))
    }

    @Test func noStripReservesNothing() {
        #expect(ReservedInsets(strip: .zero, in: screen, side: .right) == ReservedInsets())
    }
}
