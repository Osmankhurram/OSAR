import XCTest
@testable import ComboFlow

final class AdvertisingTests: XCTestCase {
    func testOnlyConfirmedFreeAccountsWithPermissionMayLoadAds() {
        for checked in [false, true] {
            for pro in [false, true] {
                for consent in [false, true] {
                    let allowed = AdPolicy.mayLoad(checked: checked, hasPro: pro, consent: consent)
                    XCTAssertEqual(allowed, checked && !pro && consent)
                }
            }
        }
    }

    func testDevelopmentBuildUsesOnlyGoogleTestAds() {
        #if DEBUG
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String,
                       "ca-app-pub-3940256099942544~1458002511")
        XCTAssertEqual(AdPolicy.unitID, "ca-app-pub-3940256099942544/3986624511")
        #endif
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "GADDelayAppMeasurementInit") as? Bool, true)
    }
}
