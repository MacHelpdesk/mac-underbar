import Testing

@testable import Underbar

struct ProductTests {
    @Test func versionShowsTheBuildNumber() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.6.0", "CFBundleVersion": "16"]
        #expect(Product.version(in: info) == "0.6.0（16）")
        // 沒有封裝成 App 時沒有版本，畫面就不顯示這一行。
        #expect(Product.version(in: [:]) == nil)
        #expect(Product.version(in: nil) == nil)
    }
}
