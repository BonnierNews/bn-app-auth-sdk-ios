import AppAuth
import XCTest
@testable import BNAppAuth

final class AuthStorageAccessGroupTests: XCTestCase {

    private let key = AuthStorage.Constants.keychainAuthStateKey
    private let group = "group.se.bonniernews.test"
    private let copiedKey = UserDefaultsKeys.BnKeychainCopiedToAccessGroup.rawValue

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
        sut = AuthStorage(keychain: defaultKeychain, makeGroupKeychain: { _ in groupKeychain }, userDefaults: userDefaults)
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

    // MARK: Reading with an access group

    func testGroupHit_returnsTheGroupItemWithoutReadingTheDefaultGroup() {
        sut.useAccessGroup(group)
        groupKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
        XCTAssertEqual(defaultKeychain.readForKeyInvokeCount, 0)
    }

    func testCopy_copiesTheDefaultGroupItemAndKeepsIt() {
        sut.useAccessGroup(group)
        defaultKeychain._data[key] = stateData

        XCTAssertNotNil(storedState())
        XCTAssertEqual(groupKeychain._data[key], stateData)
        XCTAssertEqual(defaultKeychain._data[key], stateData)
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
}
