import XCTest
@testable import DOpusCore
import Foundation

final class NetworkURLHelperTests: XCTestCase {

    func testNormalizeServerURLPrependsSMBWhenSchemeMissing() {
        let url = NetworkURLHelper.normalizeServerURL("nas.local/media")
        XCTAssertEqual(url?.scheme, "smb")
        XCTAssertEqual(url?.host, "nas.local")
        XCTAssertEqual(url?.path, "/media")
    }

    func testNormalizeServerURLPreservesSupportedSchemes() {
        for raw in [
            "smb://server.local/share",
            "afp://server.local/data",
            "nfs://10.0.0.5/exports",
            "https://dav.example.com/files"
        ] {
            XCTAssertNotNil(NetworkURLHelper.normalizeServerURL(raw), "Expected valid URL for \(raw)")
        }
    }

    func testNormalizeServerURLEncodesSpacesInSharePath() {
        let url = NetworkURLHelper.normalizeServerURL("smb://nas.local/My Share")
        XCTAssertEqual(url?.host, "nas.local")
        XCTAssertEqual(url?.path, "/My Share")
    }

    func testNormalizeServerURLRejectsEmptyAndUnsupportedSchemes() {
        XCTAssertNil(NetworkURLHelper.normalizeServerURL(""))
        XCTAssertNil(NetworkURLHelper.normalizeServerURL("   "))
        XCTAssertNil(NetworkURLHelper.normalizeServerURL("ssh://server.local"))
        XCTAssertNil(NetworkURLHelper.normalizeServerURL("smb://"))
    }

    func testBonjourConnectURLMapsProtocolsAndEncodesSpaces() {
        let smb = NetworkURLHelper.bonjourConnectURL(
            name: "Home NAS",
            serviceType: "_smb._tcp.",
            domain: "local."
        )
        XCTAssertEqual(smb?.absoluteString, "smb://Home%20NAS._smb._tcp.local")

        let afp = NetworkURLHelper.bonjourConnectURL(
            name: "TimeCapsule",
            serviceType: "_afpovertcp._tcp",
            domain: "local."
        )
        XCTAssertEqual(afp?.absoluteString, "afp://TimeCapsule._afpovertcp._tcp.local")

        let webdav = NetworkURLHelper.bonjourConnectURL(
            name: "Files",
            serviceType: "_webdav._tcp.",
            domain: "local"
        )
        XCTAssertEqual(webdav?.absoluteString, "http://Files._webdav._tcp.local")

        XCTAssertNil(
            NetworkURLHelper.bonjourConnectURL(name: "Printer", serviceType: "_ipp._tcp.", domain: "local.")
        )
    }

    func testProtocolLabel() {
        XCTAssertEqual(NetworkURLHelper.protocolLabel(for: "_smb._tcp."), "SMB")
        XCTAssertEqual(NetworkURLHelper.protocolLabel(for: "_afpovertcp._tcp"), "AFP")
        XCTAssertEqual(NetworkURLHelper.protocolLabel(for: "_webdav._tcp."), "WebDAV")
        XCTAssertEqual(NetworkURLHelper.protocolLabel(for: "_webdavs._tcp."), "HTTPS WebDAV")
    }
}
