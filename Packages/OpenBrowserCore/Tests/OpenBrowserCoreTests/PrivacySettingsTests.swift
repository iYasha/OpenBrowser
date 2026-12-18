import Foundation
import Testing
@testable import OpenBrowserCore

@Test func obsoleteReportingSettingsAreDiscarded() throws {
    let old = #"{"sendAnonymousData":true,"shareUsageStats":true,"crashReports":"send","askedToShare":true}"#
    let settings = try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8))
    let data = try JSONEncoder().encode(settings)
    let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    for name in ["sendAnonymousData", "shareUsageStats", "crashReports", "askedToShare"] {
        #expect(fields[name] == nil)
    }
}
