import AppAuth
import XCTest
@testable import BNAppAuth

final class AuthStorageAccessGroupTests: XCTestCase {

    private let key = AuthStorage.Constants.keychainAuthStateKey
    private let group = "group.se.bonniernews.test"
    private let copiedKey = UserDefaultsKeys.BnKeychainCopiedToAccessGroup.rawValue
    private let deletePendingKey = UserDefaultsKeys.BnKeychainDeletePending.rawValue

    var sut: AuthStorage!
    var defaultKeychain: KeychainWrapperMock!
    var groupKeychain: KeychainWrapperMock!
    var userDefaults: UserDefaultsMock!
    var stateData: Data!

    override func setUpWithError() throws {
        try super.setUpWithError()
        defaultKeychain = KeychainWrapperMock()
        groupKeychain = KeychainWrapperMock()
        userDefaults = UserDefaultsMock()
        let groupKeychain = groupKeychain!
        let defaultKeychain = defaultKeychain!
        let group = group
        // Any other group stands in for the default group, as a real keychain query naming it would.
        sut = AuthStorage(
            keychain: defaultKeychain,
            makeGroupKeychain: { $0 == group ? groupKeychain : defaultKeychain },
            userDefaults: userDefaults
        )
        let state = OIDAuthState(authorizationResponse: MockHelper.authStateMock().lastAuthorizationResponse)
        stateData = try NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: false)
    }

    override func tearDownWithError() throws {
        sut = nil
        try super.tearDownWithError()
    }

    private func plainState() -> OIDAuthState {
        OIDAuthState(authorizationResponse: MockHelper.authStateMock().lastAuthorizationResponse)
    }

    private func storedState() -> OIDAuthState? {
        sut.getStoredState()
    }

    // MARK: Without an access group

    func testWithoutGroup_readsAndWritesTheDefaultGroupOnly() {
        defaultKeychain._data[key] = stateData
        XCTAssertNotNil(storedState())

        sut.store(MockHelper.authStateMock())
        XCTAssertEqual(groupKeychain.setDataForKeyInvokeCount, 0)
        XCTAssertEqual(groupKeychain.readForKeyInvokeCount, 0)
        XCTAssertNil(userDefaults.object(forKey: copiedKey))
    }

    func testGroupRemovedAndSetAgain_copiesTheLoginStoredWithoutTheGroup() {
        sut.useAccessGroup(group)
        sut.store(plainState())
        XCTAssertEqual(userDefaults.object(forKey: copiedKey) as? String, group)

        // A version without the group stores the login in the default group, which a real keychain does by
        // deleting the item in every group.
        sut.useAccessGroup(nil)
        sut.store(plainState())
        groupKeychain._data[key] = nil

        sut.useAccessGroup(group)
        XCTAssertNotNil(storedState())
        XCTAssertNotNil(groupKeychain._data[key])
    }

    // MARK: Reading with an access group

    func testGroupHit_returnsTheGroupItemWithoutReadingTheDefaultGroup() {
        sut.useAccessGroup(group)
        groupKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
        XCTAssertEqual(defaultKeychain.readForKeyInvokeCount, 0)
    }

    func testCopy_copiesTheDefaultGroupItemAndDeletesIt() {
        sut.useAccessGroup(group)
        defaultKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
        XCTAssertEqual(groupKeychain._data[key], stateData)
        XCTAssertNil(defaultKeychain._data[key])
        XCTAssertEqual(userDefaults.object(forKey: copiedKey) as? String, group)
    }

    func testCopy_withNothingToCopy_recordsTheCopyAsDone() {
        sut.useAccessGroup(group)

        XCTAssertNil(storedState())
        XCTAssertEqual(userDefaults.object(forKey: copiedKey) as? String, group)
    }

    func testAfterCopy_neverReadsTheDefaultGroupAgain() {
        sut.useAccessGroup(group)
        userDefaults.set(group, forKey: copiedKey)
        defaultKeychain._data[key] = stateData

        XCTAssertNil(storedState())
        XCTAssertEqual(defaultKeychain.readForKeyInvokeCount, 0)
    }

    func testCopyForAnotherGroup_copiesAgain() {
        sut.useAccessGroup(group)
        userDefaults.set("group.other", forKey: copiedKey)
        defaultKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
        XCTAssertEqual(groupKeychain._data[key], stateData)
    }

    func testLockedGroup_returnsNilAndLeavesTheCopyPending() {
        sut.useAccessGroup(group)
        groupKeychain.readResultOverride = .locked
        defaultKeychain._data[key] = stateData

        XCTAssertNil(storedState())
        XCTAssertEqual(defaultKeychain.readForKeyInvokeCount, 0)
        XCTAssertNil(userDefaults.object(forKey: copiedKey))
    }

    func testLockedDefaultGroup_returnsNilAndLeavesTheCopyPending() {
        sut.useAccessGroup(group)
        defaultKeychain.readResultOverride = .locked

        XCTAssertNil(storedState())
        XCTAssertEqual(groupKeychain.setDataForKeyInvokeCount, 0)
        XCTAssertNil(userDefaults.object(forKey: copiedKey))
    }

    func testFailedGroupWrite_returnsTheLoginAndLeavesTheCopyPending() {
        sut.useAccessGroup(group)
        groupKeychain.setDropsData = true
        defaultKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
        XCTAssertNil(userDefaults.object(forKey: copiedKey))
        XCTAssertEqual(defaultKeychain._data[key], stateData)
    }

    func testFailingGroup_fallsBackToTheDefaultGroup() {
        sut.useAccessGroup(group)
        groupKeychain.readResultOverride = .failed(errSecMissingEntitlement)
        defaultKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
    }

    func testFailingGroup_afterTheCopy_doesNotReturnTheOldDefaultGroupItem() {
        sut.useAccessGroup(group)
        userDefaults.set(group, forKey: copiedKey)
        groupKeychain.readResultOverride = .failed(errSecNotAvailable)
        defaultKeychain._data[key] = stateData

        XCTAssertNil(storedState())
        XCTAssertEqual(defaultKeychain.readForKeyInvokeCount, 0)
    }

    // MARK: Writing with an access group

    func testStore_writesTheGroupAndRecordsTheCopy() {
        sut.useAccessGroup(group)

        sut.store(MockHelper.authStateMock())
        print("DBG group", groupKeychain._data[key] as Any, "default", defaultKeychain._data[key] as Any, "flag", userDefaults.object(forKey: copiedKey) as Any)
        XCTAssertNotNil(groupKeychain._data[key])
        XCTAssertNil(defaultKeychain._data[key])
        XCTAssertEqual(userDefaults.object(forKey: copiedKey) as? String, group)
    }

    func testStore_whenTheGroupWriteFails_writesTheDefaultGroup() {
        sut.useAccessGroup(group)
        groupKeychain.setDropsData = true

        sut.store(MockHelper.authStateMock())
        XCTAssertNotNil(defaultKeychain._data[key])
        XCTAssertNil(userDefaults.object(forKey: copiedKey))
    }

    func testStore_whenTheGroupWriteFailsAfterTheCopy_keepsTheLoginReadable() {
        sut.useAccessGroup(group)
        userDefaults.set(group, forKey: copiedKey)
        groupKeychain.setDropsData = true

        sut.store(plainState())
        XCTAssertNotNil(defaultKeychain._data[key])
        XCTAssertNil(userDefaults.object(forKey: copiedKey))
        XCTAssertNotNil(storedState())
    }

    func testStore_whenAFailedWriteLeavesAnOlderGroupLogin_keepsTheNewLogin() {
        sut.useAccessGroup(group)
        userDefaults.set(group, forKey: copiedKey)
        groupKeychain._data[key] = Data("older login".utf8)
        groupKeychain.setDropsData = true

        sut.store(plainState())
        let newLogin = defaultKeychain._data[key]
        XCTAssertNotNil(newLogin)
        XCTAssertNil(groupKeychain._data[key])
        XCTAssertNil(userDefaults.object(forKey: copiedKey))

        groupKeychain.setDropsData = false
        XCTAssertNotNil(storedState())
        XCTAssertEqual(groupKeychain._data[key], newLogin)
    }

    func testStore_afterAFallback_copiesTheNewestLoginOnceTheGroupWorks() {
        sut.useAccessGroup(group)
        userDefaults.set(group, forKey: copiedKey)
        groupKeychain.setDropsData = true
        sut.store(plainState())
        let fallbackData = defaultKeychain._data[key]

        groupKeychain.setDropsData = false
        XCTAssertNotNil(storedState())
        XCTAssertEqual(groupKeychain._data[key], fallbackData)
        XCTAssertEqual(userDefaults.object(forKey: copiedKey) as? String, group)
        XCTAssertNil(defaultKeychain._data[key])
    }

    func testStore_afterAFallback_deletesTheDefaultGroupCopyOnceTheGroupWriteWorks() {
        sut.useAccessGroup(group)
        groupKeychain.setDropsData = true
        sut.store(plainState())
        XCTAssertNotNil(defaultKeychain._data[key])

        groupKeychain.setDropsData = false
        sut.store(plainState())
        print("DBG group", groupKeychain._data[key] as Any, "default", defaultKeychain._data[key] as Any, "flag", userDefaults.object(forKey: copiedKey) as Any)
        XCTAssertNotNil(groupKeychain._data[key])
        XCTAssertNil(defaultKeychain._data[key])
    }

    func testDelete_removesBothGroupsAndKeepsTheOldLoginFromComingBack() {
        sut.useAccessGroup(group)
        defaultKeychain._data[key] = stateData
        XCTAssertNotNil(storedState())

        sut.delete()
        XCTAssertNil(groupKeychain._data[key])
        XCTAssertNil(defaultKeychain._data[key])
        XCTAssertNil(storedState())
    }

    func testDelete_beforeTheCopy_stopsALaterCopy() {
        sut.useAccessGroup(group)
        defaultKeychain.readResultOverride = .locked
        XCTAssertNil(storedState())

        sut.delete()
        defaultKeychain.readResultOverride = nil
        defaultKeychain._data[key] = stateData

        XCTAssertNil(storedState())
        XCTAssertEqual(userDefaults.object(forKey: copiedKey) as? String, group)
    }

    func testDelete_whenTheGroupDeleteFails_keepsTheUserLoggedOutAndRetries() {
        sut.useAccessGroup(group)
        groupKeychain._data[key] = stateData
        groupKeychain.deleteFails = true

        sut.delete()
        print("DBG group", groupKeychain._data[key] as Any, "default", defaultKeychain._data[key] as Any, "flag", userDefaults.object(forKey: copiedKey) as Any)
        XCTAssertNotNil(groupKeychain._data[key])
        XCTAssertNil(storedState())
        XCTAssertEqual(sut.storageLocation, KeychainStorageLocation.none)

        groupKeychain.deleteFails = false
        XCTAssertNil(storedState())
        XCTAssertNil(groupKeychain._data[key])
        XCTAssertNil(userDefaults.object(forKey: deletePendingKey))
    }

    func testDelete_whenTheDefaultGroupDeleteFails_keepsTheUserLoggedOut() {
        defaultKeychain._data[key] = stateData
        defaultKeychain.deleteFails = true

        sut.delete()
        XCTAssertNil(storedState())
        XCTAssertEqual(userDefaults.object(forKey: deletePendingKey) as? Bool, true)
    }

    func testStore_afterAFailedDelete_returnsTheNewLogin() {
        sut.useAccessGroup(group)
        groupKeychain._data[key] = stateData
        groupKeychain.deleteFails = true
        sut.delete()

        sut.store(plainState())
        XCTAssertNil(userDefaults.object(forKey: deletePendingKey))
        XCTAssertNotNil(storedState())
    }

    // MARK: Storage location

    func testStorageLocation() {
        XCTAssertEqual(sut.storageLocation, KeychainStorageLocation.none)
        defaultKeychain._data[key] = stateData
        XCTAssertEqual(sut.storageLocation, .defaultGroupOnly)

        sut.useAccessGroup(group)
        XCTAssertEqual(sut.storageLocation, .defaultGroupOnly)
        groupKeychain._data[key] = stateData
        XCTAssertEqual(sut.storageLocation, .appGroup)

        groupKeychain.readResultOverride = .locked
        XCTAssertNil(sut.storageLocation)
    }

    func testStorageLocation_afterTheCopy_agreesWithGetStoredState() {
        sut.useAccessGroup(group)
        userDefaults.set(group, forKey: copiedKey)
        defaultKeychain._data[key] = stateData

        XCTAssertNil(storedState())
        XCTAssertEqual(sut.storageLocation, KeychainStorageLocation.none)

        groupKeychain.readResultOverride = .failed(errSecNotAvailable)
        XCTAssertNil(storedState())
        XCTAssertNil(sut.storageLocation)
    }
}
