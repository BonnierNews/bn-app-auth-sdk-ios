import AppAuth
import XCTest
@testable import BNAppAuth

final class keychain_wrapperTests: XCTestCase {
    
    var sut: KeychainWrapper!
    var securityMock: SecurityMock!
    
    override func setUpWithError() throws {
        super.setUp()
        
        securityMock = SecurityMock()
        sut = KeychainWrapper(
            addFunction: securityMock.SecItemAdd,
            copyFunction: securityMock.SecItemCopyMatching,
            deleteFunction: securityMock.SecItemDelete
        )
    }
        
    override func tearDownWithError() throws {
        sut = nil
        super.tearDown()
    }
    
    
    func testDataForKey_withNoStoredData_shouldReturnNil() {
        XCTAssertNil(sut.data(forKey: "test-key"))
    }
    
    func testDataForKey_withStoredData_shouldReturnData() {
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        XCTAssertNotNil(sut.data(forKey: "test-key"))
    }
    
    func testSetDataForKey_shouldStoreData() {
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        XCTAssertNotNil(securityMock._secureStore["test-key"])
    }
    
    func testSetDataForKey_shouldBeReadableAfterFirstUnlock() {
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        let accessible = securityMock._secureStore["test-key"]?[kSecAttrAccessible as String] as? String
        XCTAssertEqual(accessible, kSecAttrAccessibleAfterFirstUnlock as String)
    }

    func testSetDataForKey_shouldDeleteOldItemWhateverItsAccessibility() {
        var deleteQueries: [[String: Any]] = []
        sut = KeychainWrapper(
            addFunction: securityMock.SecItemAdd,
            copyFunction: securityMock.SecItemCopyMatching,
            deleteFunction: { query in
                deleteQueries.append(query as? [String: Any] ?? [:])
                return errSecSuccess
            }
        )
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        XCTAssertEqual(deleteQueries.count, 1)
        XCTAssertNil(deleteQueries.first?[kSecAttrAccessible as String])
    }

    func testDeleteForKey_shouldRemoveData() {
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        XCTAssertNotNil(securityMock._secureStore["test-key"])
        sut.delete(forKey: "test-key")
        XCTAssertNil(securityMock._secureStore["test-key"])
    }

    func testQueries_withoutAccessGroup_shouldNotNameAGroup() {
        var queries: [[String: Any]] = []
        sut = recordingWrapper(accessGroup: nil) { queries.append($0) }
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        _ = sut.read(forKey: "test-key")
        sut.delete(forKey: "test-key")
        XCTAssertEqual(queries.count, 4)
        XCTAssertTrue(queries.allSatisfy { $0[kSecAttrAccessGroup as String] == nil })
    }

    func testQueries_withAccessGroup_shouldNameTheGroupInEveryQuery() {
        var queries: [[String: Any]] = []
        sut = recordingWrapper(accessGroup: "group.test") { queries.append($0) }
        sut.set("Test".data(using: .utf8)!, forKey: "test-key")
        _ = sut.read(forKey: "test-key")
        sut.delete(forKey: "test-key")
        XCTAssertEqual(queries.count, 4)
        XCTAssertTrue(queries.allSatisfy { $0[kSecAttrAccessGroup as String] as? String == "group.test" })
    }

    func testRead_withStoredData_shouldReturnFound() {
        let data = "Test".data(using: .utf8)!
        sut.set(data, forKey: "test-key")
        XCTAssertEqual(sut.read(forKey: "test-key"), .found(data))
    }

    func testRead_withItemNotFound_shouldReturnNotFound() {
        securityMock.SecItemCopyMatchingReturnValue = errSecItemNotFound
        XCTAssertEqual(sut.read(forKey: "test-key"), .notFound)
    }

    func testRead_withLockedKeychain_shouldReturnLocked() {
        securityMock.SecItemCopyMatchingReturnValue = errSecInteractionNotAllowed
        XCTAssertEqual(sut.read(forKey: "test-key"), .locked)
        XCTAssertNil(sut.data(forKey: "test-key"))
    }

    func testRead_withMissingEntitlement_shouldReturnFailed() {
        securityMock.SecItemCopyMatchingReturnValue = errSecMissingEntitlement
        XCTAssertEqual(sut.read(forKey: "test-key"), .failed(errSecMissingEntitlement))
    }

    func testAccessGroups_shouldListTheGroupOfEveryMatchingItem() {
        var query: [String: Any] = [:]
        sut = KeychainWrapper(
            copyFunction: { cfQuery, result in
                query = cfQuery as? [String: Any] ?? [:]
                result?.pointee = [
                    [kSecAttrAccessGroup as String: "TEAMID.app"],
                    [kSecAttrAccessGroup as String: "group.test"]
                ] as CFArray
                return errSecSuccess
            }
        )
        XCTAssertEqual(sut.accessGroups(forKey: "test-key"), ["TEAMID.app", "group.test"])
        XCTAssertEqual(query[kSecMatchLimit as String] as? String, kSecMatchLimitAll as String)
        XCTAssertNil(query[kSecReturnData as String])
    }

    func testAccessGroups_withNoItem_shouldBeEmpty() {
        securityMock.SecItemCopyMatchingReturnValue = errSecItemNotFound
        XCTAssertEqual(sut.accessGroups(forKey: "test-key"), [])
    }

    private func recordingWrapper(accessGroup: String?, record: @escaping ([String: Any]) -> Void) -> KeychainWrapper {
        KeychainWrapper(
            accessGroup: accessGroup,
            addFunction: { query, _ in
                record(query as? [String: Any] ?? [:])
                return errSecSuccess
            },
            copyFunction: { query, _ in
                record(query as? [String: Any] ?? [:])
                return errSecItemNotFound
            },
            deleteFunction: { query in
                record(query as? [String: Any] ?? [:])
                return errSecSuccess
            }
        )
    }
}


/*
 func data(forKey key: String) -> Data?
 func set(_ data: Data, forKey key: String)
 func delete(forKey key: String)
 */
