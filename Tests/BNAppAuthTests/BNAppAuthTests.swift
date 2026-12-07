import AppAuth
import XCTest
@testable import BNAppAuth

final class bn_app_authTests: XCTestCase {
    
    var sut: BNAppAuth!
    var authStorageMock: AuthStorageMock!
    var authServiceMock: AuthorizationServiceMock.Type!
    var authFlowBuilderMock: AuthorizationFlowBuilderMock!
    var userDefaultsMock: UserDefaultsMock!
    var delegateMock: UIViewController!
    
    override func setUpWithError() throws {
        super.setUp()
        
        authStorageMock = AuthStorageMock()
        authServiceMock = AuthorizationServiceMock.self
        authServiceMock.reset()
        authFlowBuilderMock = AuthorizationFlowBuilderMock()
        userDefaultsMock = UserDefaultsMock()
        userDefaultsMock.set(true, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
    
        
        delegateMock = UIViewController()
        
        sut = BNAppAuth(
            authStorage: authStorageMock,
            authService: authServiceMock,
            authFlowBuilder: authFlowBuilderMock,
            userDefaults: userDefaultsMock,
        )
    }

    override func tearDownWithError() throws {
        sut = nil
        authStorageMock = nil
        authFlowBuilderMock = nil
        delegateMock = nil
        super.tearDown()
    }
    
    func testGetIdToken_withNoClientConfiguration_shouldReturnNil() throws {
        authStorageMock._storedState = MockHelper.authStateMock()
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")
        
        sut.getIdToken() { result in
            switch result {
            case .success(let value):
                XCTAssertNil(value)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation.fulfill()
        }
        
        wait(for: [expectation])
    }
    
    func testGetIdToken_withNoAuthState_shouldReturnNil() throws {
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")
        
        sut.getIdToken() { result in
            switch result {
            case .success(let value):
                XCTAssertNil(value)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation.fulfill()
        }
        
        wait(for: [expectation])
    }

    func testGetIdToken_withAuthState_shouldReturnToken_withIsUpdatedFalse() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        authStorageMock._storedState = MockHelper.authStateMock()
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")

        sut.getIdToken() { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
                XCTAssertFalse(tokenResult!.isUpdated)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation.fulfill()
        }

        wait(for: [expectation])
    }
    
    func testGetIdToken_withAuthState_shouldReturnToken_withIsUpdatedTrue() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")

        authState.performActionIdTokenReturnValue = "newIdToken"
        
        sut.getIdToken() { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
                XCTAssertTrue(tokenResult!.isUpdated)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation.fulfill()
        }

        wait(for: [expectation])
    }
    
    
    func testGetIdToken_withExchange_shouldReturnToken() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        authState.performActionIdTokenReturnValue = "newIdToken"
        let exchangedTokenResponseMock = TokenResponseMock(
            request: OIDTokenRequest(
                configuration: authServiceMock.configurationReturnValue,
                grantType: "exchange-token",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scope: nil,
                refreshToken: nil,
                codeVerifier: nil,
                additionalParameters: nil
            ),
            parameters: ["id_token": "exchanged-id-token" as NSString, "refresh_token": "new-refresh-token" as NSString]
        )
        exchangedTokenResponseMock.idTokenReturnValue = "exchanged-id-token"
        authServiceMock.performReturnValue = exchangedTokenResponseMock
        
        sut.getIdToken() { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation.fulfill()
        }

        wait(for: [expectation])
    }
    
    func testGetIdToken_withAuthState_shouldReturnToken_withLoginToken() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock(loginToken: "testToken")
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")
        authState.performActionIdTokenReturnValue = "newIdToken"
        
        sut.getIdToken(getLoginToken: true) { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
                XCTAssertNotNil(tokenResult!.loginToken)
                XCTAssertTrue(tokenResult!.isUpdated)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation.fulfill()
        }

        wait(for: [expectation])
    }
    
    func testMultipleGetIdToken_withAuthState_shouldReturnToken_withIsUpdatedTrue_forFirstRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authStorageMock._storedState = authState
        let expectation1 = XCTestExpectation(description: "Call getIdToken() with completion")
        let expectation2 = XCTestExpectation(description: "Call getIdToken() with completion")
        let expectation3 = XCTestExpectation(description: "Call getIdToken() with completion")

        authState.performActionIdTokenReturnValue = "newIdToken"
        
        sut.getIdToken() { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
                XCTAssertTrue(tokenResult!.isUpdated)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation1.fulfill()
        }
        
        sut.getIdToken() { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
                XCTAssertFalse(tokenResult!.isUpdated)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation2.fulfill()
        }
        
        sut.getIdToken(forceRefresh: true) { result in
            switch result {
            case .success(let tokenResult):
                XCTAssertNotNil(tokenResult)
                XCTAssertFalse(tokenResult!.isUpdated)
            case .failure:
                XCTFail("Should not produce an error")
            }
            expectation3.fulfill()
        }

        wait(for: [expectation1,expectation2,expectation3])
    }

    func testGetIdToken_whenPerformActionReturnsError_shouldReturnError() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authState.performActionErrorReturnValue = NSError(domain: "idToken", code: 0)
        authState.performActionIdTokenReturnValue = nil
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")

        sut.getIdToken() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
            expectation.fulfill()
        }

        wait(for: [expectation])
    }
    
    func testGetIdToken_whenPerformActionReturnsNetworkError_shouldReturnError() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authState.performActionErrorReturnValue = NSError(domain: "idToken", code: -5)
        authState.performActionIdTokenReturnValue = nil
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")

        sut.getIdToken() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success — all errors propagate (matches Android)")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
            expectation.fulfill()
        }

        wait(for: [expectation])
    }

    func testLogin_configureNotCalledAndNoDelegate_shouldReturnError() throws {
        sut.login() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
        }
    }
    
    func testLogin_configureNotCalled_shouldReturnError() throws {
        sut.delegate = delegateMock
        sut.login() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
        }
    }
    
    func testLogin_noDelegate_shouldReturnError() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.login() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
        }
    }
    
    func testConfigure_shouldPassTheKeychainAccessGroupToStorage() throws {
        sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
        XCTAssertEqual(authStorageMock.useAccessGroupLastValue, .some("group.test"))
    }

    func testConfigure_withoutKeychainAccessGroup_shouldPassNil() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        XCTAssertEqual(authStorageMock.useAccessGroupLastValue, .some(nil))
    }

    func testConfigure_withANewAccessGroup_shouldReloadStateReadBeforeConfigure() throws {
        authStorageMock._storedState = nil
        XCTAssertFalse(sut.isAuthorized)

        authStorageMock._storedState = MockHelper.authStateMock()
        sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
        XCTAssertTrue(sut.isAuthorized)
    }

    func testConfigure_withTheSameAccessGroup_shouldKeepTheLoadedState() throws {
        sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
        authStorageMock._storedState = nil
        XCTAssertFalse(sut.isAuthorized)

        authStorageMock._storedState = MockHelper.authStateMock()
        sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
        XCTAssertFalse(sut.isAuthorized)
    }

    func testConfigure_withANewAccessGroupDuringARefresh_shouldNotBlockAndReloadAfterIt() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let refreshingState = MockHelper.authStateMock()
        authStorageMock._storedState = refreshingState
        let reloadedState = MockHelper.authStateMock()
        let expectation = XCTestExpectation(description: "Refresh completes")

        // AppAuth delivers the refresh on the main queue while getIdToken holds tokenMutex, so configure must not
        // wait for that lock on main.
        refreshingState.performActionBeforeCompletion = { [unowned self] in
            DispatchQueue.main.sync {
                self.authStorageMock._storedState = reloadedState
                self.sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
            }
        }
        sut.getIdToken(forceRefresh: true) { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)

        let reloaded = XCTestExpectation(description: "State reloaded after the refresh")
        sut.getIdToken { _ in
            reloaded.fulfill()
        }
        wait(for: [reloaded], timeout: 2)
        XCTAssertTrue(reloadedState.stateChangeDelegate === sut)
    }

    func testConfigure_withANewAccessGroupDuringARefresh_shouldSwitchStorageOnlyAfterIt() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let refreshingState = MockHelper.authStateMock()
        authStorageMock._storedState = refreshingState
        let expectation = XCTestExpectation(description: "Refresh completes")
        var groupDuringRefresh: String??

        refreshingState.performActionBeforeCompletion = { [unowned self] in
            DispatchQueue.main.sync {
                self.sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
                groupDuringRefresh = self.authStorageMock.useAccessGroupLastValue
            }
        }
        sut.getIdToken(forceRefresh: true) { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
        refreshingState.performActionBeforeCompletion = nil

        let afterRefresh = XCTestExpectation(description: "Storage switched after the refresh")
        sut.getIdToken { _ in
            afterRefresh.fulfill()
        }
        wait(for: [afterRefresh], timeout: 2)
        XCTAssertEqual(groupDuringRefresh, .some(nil))
        XCTAssertEqual(authStorageMock.useAccessGroupLastValue, .some("group.test"))
    }

    func testConfigure_loginDuringADeferredSwitch_shouldCarryTheLoginIntoTheNewGroup() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        let refreshingState = MockHelper.authStateMock()
        authStorageMock._storedState = refreshingState
        let loggedInState = MockHelper.authStateMock()
        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            self?.authFlowBuilderMock.defaultAuthorizationFlowLastCompletion?(loggedInState, nil)
        }
        let expectation = XCTestExpectation(description: "Refresh completes")

        refreshingState.performActionBeforeCompletion = { [unowned self] in
            DispatchQueue.main.sync {
                self.sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
                self.sut.login(completion: nil)
            }
        }
        sut.getIdToken(forceRefresh: true) { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
        refreshingState.performActionBeforeCompletion = nil

        let afterSwitch = XCTestExpectation(description: "Storage switched after the refresh")
        sut.getIdToken { _ in
            afterSwitch.fulfill()
        }
        wait(for: [afterSwitch], timeout: 2)
        XCTAssertEqual(authStorageMock.useAccessGroupLastValue, .some("group.test"))
        XCTAssertEqual(authStorageMock.storedInGroups.last, .some("group.test"))
        XCTAssertTrue(authStorageMock._storedState === loggedInState)
        XCTAssertTrue(sut.isAuthorized)
    }

    func testConfigure_logoutDuringADeferredSwitch_shouldDeleteTheLoginInTheNewGroup() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let refreshingState = MockHelper.authStateMock()
        authStorageMock._storedState = refreshingState
        let expectation = XCTestExpectation(description: "Refresh completes")

        refreshingState.performActionBeforeCompletion = { [unowned self] in
            DispatchQueue.main.sync {
                self.sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
                self.sut.clearState()
            }
        }
        sut.getIdToken(forceRefresh: true) { _ in
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
        refreshingState.performActionBeforeCompletion = nil

        let afterSwitch = XCTestExpectation(description: "Storage switched after the refresh")
        sut.getIdToken { _ in
            afterSwitch.fulfill()
        }
        wait(for: [afterSwitch], timeout: 2)
        XCTAssertEqual(authStorageMock.deletedInGroups.last, .some("group.test"))
        XCTAssertFalse(sut.isAuthorized)
    }

    func testConfigure_migrationFailingDuringADeferredSwitch_shouldNotDeleteTheLoginInTheNewGroup() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        authStorageMock._storedState = MockHelper.authStateMock()
        AuthorizationServiceMock.performErrorReturnValue = NSError(domain: "test", code: 401)
        AuthorizationServiceMock.performBeforeCallback = { [unowned self] in
            DispatchQueue.main.sync {
                self.sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
            }
        }
        let migrated = XCTestExpectation(description: "Migration fails")
        sut.getIdToken { _ in
            migrated.fulfill()
        }
        wait(for: [migrated], timeout: 2)
        AuthorizationServiceMock.performBeforeCallback = nil

        let afterSwitch = XCTestExpectation(description: "Storage switched after the migration")
        sut.getIdToken { _ in
            afterSwitch.fulfill()
        }
        wait(for: [afterSwitch], timeout: 2)
        XCTAssertEqual(authStorageMock.useAccessGroupLastValue, .some("group.test"))
        XCTAssertFalse(authStorageMock.deletedInGroups.contains(.some("group.test")))
    }

    func testConfigure_migrationDuringADeferredSwitch_shouldNotStoreItsResultInTheNewGroup() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        let oldState = MockHelper.authStateMock()
        oldState.performActionIdTokenReturnValue = "old-token"
        authStorageMock._storedState = oldState
        authServiceMock.performReturnValue = TokenResponseMock(
            request: OIDTokenRequest(
                configuration: AuthorizationServiceMock.configurationReturnValue,
                grantType: "urn:ietf:params:oauth:grant-type:token-exchange",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scopes: ["openid"],
                refreshToken: nil,
                codeVerifier: nil,
                additionalParameters: nil
            ),
            parameters: ["id_token": "migrated-token" as NSString, "refresh_token": "new-refresh-token" as NSString]
        )
        AuthorizationServiceMock.performBeforeCallback = { [unowned self] in
            DispatchQueue.main.sync {
                self.sut.configure(client: MockHelper.clientConfiguration(keychainAccessGroup: "group.test"))
            }
        }
        let migrated = XCTestExpectation(description: "Migration completes")
        sut.getIdToken { _ in
            migrated.fulfill()
        }
        wait(for: [migrated], timeout: 2)
        AuthorizationServiceMock.performBeforeCallback = nil

        authStorageMock._storedState = nil
        let afterSwitch = XCTestExpectation(description: "Storage switched after the migration")
        sut.getIdToken { _ in
            afterSwitch.fulfill()
        }
        wait(for: [afterSwitch], timeout: 2)
        XCTAssertEqual(authStorageMock.useAccessGroupLastValue, .some("group.test"))
        XCTAssertFalse(authStorageMock.storedInGroups.contains(.some("group.test")))
    }

    func testKeychainStorageLocation_shouldComeFromStorage() throws {
        authStorageMock.storageLocationReturnValue = .appGroup
        XCTAssertEqual(sut.keychainStorageLocation, .appGroup)
    }

    func testLogin_configuredAndWithDelegate_shouldCallDiscoveryAndDefaultAuthorizationFlowBuilder() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let discoveryExpectation = XCTestExpectation(description: "Call to discoverConfiguration was made")
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")
        
        authServiceMock.discoverConfigurationWasCalled = {
            discoveryExpectation.fulfill()
        }
        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { _ in
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.login() { result in
            XCTFail("Should not get here")
        }
        
        wait(for: [discoveryExpectation, defaultAuthorizationFlowExpectation], timeout: 2)
    }
    
    func testLogin_withToken_configuredAndWithDelegate_shouldHaveIncludedTokenInRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.additionalParameters?["token"] == "a-token")
            } else {
                XCTFail("Should not get here")
            }
            
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.login(token: "a-token") { result in
            XCTFail("Should not get here")
        }
        
        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }
    
    func testLogin_authFlowCallbackTriggered_shouldReturnResult() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let loginExpectation = XCTestExpectation(description: "Call to login should return callback")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            self?.authFlowBuilderMock.defaultAuthorizationFlowLastCompletion?(MockHelper.authStateMock(), nil)
        }
        
        sut.login() { result in
            switch result {
            case .success(let value):
                XCTAssertNotNil(value)
            case .failure:
                XCTFail("Should not produce an error")
            }
            loginExpectation.fulfill()
        }

        wait(for: [loginExpectation], timeout: 2)
    }
    
    func testLogin_authFlowCallbackTriggered_shouldSetIsAuthorizedToTrue() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let loginExpectation = XCTestExpectation(description: "Call to login should return callback")

        
        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            let authState = MockHelper.authStateMock()

            self?.authFlowBuilderMock.defaultAuthorizationFlowLastCompletion?(authState, nil)
        }
        
        sut.login() { [weak self] result in
            XCTAssertTrue(self?.sut.isAuthorized == true)
            loginExpectation.fulfill()
        }

        wait(for: [loginExpectation], timeout: 2)
    }
    
    func testLogout_configureNotCalledAndNoDelegate_shouldReturnError() throws {
        sut.logout() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
        }
    }
    
    func testLogout_configureNotCalled_shouldReturnError() throws {
        sut.delegate = delegateMock
        sut.login() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
        }
    }
    
    func testLogout_noDelegate_shouldReturnError() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.login() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssertNotNil(error)
            }
        }
    }
    
    func testLogout_configuredAndWithDelegate_shouldCallDiscoveryAndDefaultAuthorizationFlowBuilder() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let discoveryExpectation = XCTestExpectation(description: "Call to discoverConfiguration was made")
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultEndSessionFlow was made")
        
        authServiceMock.discoverConfigurationWasCalled = {
            discoveryExpectation.fulfill()
        }
        authFlowBuilderMock.defaultEndSessionFlowWasCalledTimes = { _ in
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.logout() { result in
            XCTFail("Should not get here")
        }
        
        wait(for: [discoveryExpectation, defaultAuthorizationFlowExpectation], timeout: 2)
    }
    
    func testLogout_authFlowCallbackTriggered_shouldReturnResult() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let loginExpectation = XCTestExpectation(description: "Call to logout should return callback")
        
        authFlowBuilderMock.defaultEndSessionFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultEndSessionFlowLastRequest {
                self?.authFlowBuilderMock.defaultEndSessionFlowLastCompletion?(OIDEndSessionResponse(request: request, parameters: [:]), nil)
            }
        }
        
        sut.logout() { result in
            switch result {
            case .success(let value):
                XCTAssertNotNil(value)
            case .failure:
                XCTFail("Should not produce an error")
            }
            loginExpectation.fulfill()
        }

        wait(for: [loginExpectation], timeout: 2)
    }
    
    func testLogout_authFlowCallbackTriggeredWithError_shouldReturnSuccess() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let loginExpectation = XCTestExpectation(description: "Call to logout should return callback")
        
        authFlowBuilderMock.defaultEndSessionFlowWasCalledTimes = { [weak self] _ in
            if let _ = self?.authFlowBuilderMock.defaultEndSessionFlowLastRequest {
                self?.authFlowBuilderMock.defaultEndSessionFlowLastCompletion?(nil, NSError(domain: "test", code: OIDErrorCode.idTokenParsingError.rawValue) )
            }
        }
        
        sut.logout() { result in
            switch result {
            case .success(let value):
                XCTAssertNotNil(value)
            case .failure:
                XCTFail("Should not produce an error")
            }
            loginExpectation.fulfill()
        }

        wait(for: [loginExpectation], timeout: 2)
    }
    
    func testLogout_authFlowCallbackTriggeredWithUserCancelledError_shouldReturnFailed() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let loginExpectation = XCTestExpectation(description: "Call to logout should return callback")
        
        authFlowBuilderMock.defaultEndSessionFlowWasCalledTimes = { [weak self] _ in
            if let _ = self?.authFlowBuilderMock.defaultEndSessionFlowLastRequest {
                self?.authFlowBuilderMock.defaultEndSessionFlowLastCompletion?(nil, NSError(domain: "test", code: OIDErrorCode.userCanceledAuthorizationFlow.rawValue) )
            }
        }
        
        sut.logout() { result in
            switch result {
            case .success:
                XCTFail("Should not produce success")
            case .failure(let error):
                XCTAssert((error as NSError).code == OIDErrorCode.userCanceledAuthorizationFlow.rawValue)
            }
            loginExpectation.fulfill()
        }

        wait(for: [loginExpectation], timeout: 2)
    }
    
    func testCreateAccount_callingLoginWithAction_shouldHaveIncludedActionInRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.additionalParameters?["action"] == "create-user")
            } else {
                XCTFail("Should not get here")
            }
            
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.createAccount() { result in
            XCTFail("Should not get here")
        }
        
        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }
    
    func testLogin_withLocaleSet_shouldHaveIncludedParameterInRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.additionalParameters?["ui_locales"] == "sv-SE")
            } else {
                XCTFail("Should not get here")
            }
            
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.login(locale: "sv-SE") { result in
            XCTFail("Should not get here")
        }
        
        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }
    
    func testCreateAccount_withLocaleSet_shouldHaveIncludedParameterInRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock
        
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.additionalParameters?["ui_locales"] == "sv-SE")
                XCTAssert(request.additionalParameters?["action"] == "create-user")
            } else {
                XCTFail("Should not get here")
            }
            
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.createAccount(locale: "sv-SE") { result in
            XCTFail("Should not get here")
        }

        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }

    func testLogin_withConsentIdSet_shouldHaveIncludedParameterInRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock

        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.additionalParameters?["consent_id"] == "consent-id-string")
            } else {
                XCTFail("Should not get here")
            }

            defaultAuthorizationFlowExpectation.fulfill()
        }

        sut.login(consentId: "consent-id-string") { result in
            XCTFail("Should not get here")
        }

        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }

    func testCreateAccount_withConsentIdSet_shouldHaveIncludedParameterInRequest() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        sut.delegate = delegateMock

        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.additionalParameters?["consent_id"] == "consent-id-string")
                XCTAssert(request.additionalParameters?["action"] == "create-user")
            } else {
                XCTFail("Should not get here")
            }

            defaultAuthorizationFlowExpectation.fulfill()
        }

        sut.createAccount(consentId: "consent-id-string") { result in
            XCTFail("Should not get here")
        }

        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }

    func testClearState_whenStateIsSet_shouldClearState() throws {
        authStorageMock._storedState = MockHelper.authStateMock()

        XCTAssertTrue(sut.isAuthorized)
        sut.clearState()
        XCTAssertFalse(sut.isAuthorized)
    }
    
    func testDidChange_whenStateCallsDelegate_keychainWrapperSetShouldBeCalled() throws {
        let state = MockHelper.authStateMock()
        authStorageMock._storedState = state
        XCTAssertTrue(sut.isAuthorized)
        sut.didChange(state)
        XCTAssert(authStorageMock.storeInvokeCount == 1)
    }

    func testDidChange_whenStateIsNoLongerCurrent_shouldNotStoreIt() throws {
        let state = MockHelper.authStateMock()
        authStorageMock._storedState = state
        XCTAssertTrue(sut.isAuthorized)
        sut.clearState()

        sut.didChange(state)

        XCTAssertEqual(authStorageMock.storeInvokeCount, 0)
        XCTAssertFalse(sut.isAuthorized)
    }
    
    func test_customScopes() throws {
        sut.configure(client: MockHelper.clientConfiguration(customScopes: ["profile", "offline_access", "customScope1", "customScope2"]))
        sut.delegate = delegateMock
        
        let defaultAuthorizationFlowExpectation = XCTestExpectation(description: "Call to AuthorizationFlowBuilder for defaultAuthorizationFlow was made")

        authFlowBuilderMock.defaultAuthorizationFlowWasCalledTimes = { [weak self] _ in
            if let request = self?.authFlowBuilderMock.defaultAuthorizationFlowLastRequest {
                XCTAssert(request.scope == "openid profile offline_access customScope1 customScope2")
            } else {
                XCTFail("Should not get here")
            }
            
            defaultAuthorizationFlowExpectation.fulfill()
        }
        
        sut.login(locale: "sv-SE") { result in
            XCTFail("Should not get here")
        }
        
        wait(for: [defaultAuthorizationFlowExpectation], timeout: 2)
    }
    
    func testGetIdToken_withForceRefresh_shouldSetBypassCacheParameter() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken(forceRefresh: true) with completion")

        sut.getIdToken(forceRefresh: true) { _ in
            expectation.fulfill()
        }

        wait(for: [expectation])

        XCTAssertEqual(authState.performActionLastAdditionalParameters?["bypass_cache"], "true")
    }

    func testGetIdToken_withoutForceRefresh_shouldNotSetBypassCacheParameter() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        let authState = MockHelper.authStateMock()
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "Call getIdToken() with completion")

        sut.getIdToken() { _ in
            expectation.fulfill()
        }

        wait(for: [expectation])

        XCTAssertNil(authState.performActionLastAdditionalParameters?["bypass_cache"])
    }

    func testGetIdToken_whenMigrationRequired_shouldPerformExchangeAndReturnToken() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)

        let mockState = MockHelper.authStateMock()
        mockState.performActionIdTokenReturnValue = "old-token-before-exchange"
        authStorageMock._storedState = mockState

        let exchangedTokenResponseMock = TokenResponseMock(
            request: OIDTokenRequest(
                configuration: AuthorizationServiceMock.configurationReturnValue,
                grantType: "urn:ietf:params:oauth:grant-type:token-exchange",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scopes: ["openid"],
                refreshToken: nil,
                codeVerifier: nil,
                additionalParameters: nil
            ),
            parameters: ["id_token": "migrated-token" as NSString, "refresh_token": "new-refresh-token" as NSString]
        )
        exchangedTokenResponseMock.idTokenReturnValue = "final-token"
        authServiceMock.performReturnValue = exchangedTokenResponseMock

        let expectation = XCTestExpectation(description: "Migration should complete")

        sut.getIdToken { result in
            if case .success(let tokenResult) = result {
                XCTAssertNotNil(tokenResult)
                XCTAssertEqual(tokenResult?.idToken, "final-token")
            } else {
                XCTFail("Migration failed")
            }
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
    }
    
    func testGetIdToken_whenMigrationFails_shouldClearStateAndReturnError() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        
        authStorageMock._storedState = MockHelper.authStateMock()
        
        AuthorizationServiceMock.performErrorReturnValue = NSError(domain: "test", code: 401)
        
        let expectation = XCTestExpectation(description: "Migration should fail and clear state")

        sut.getIdToken { result in
            if case .failure = result {
                XCTAssertFalse(self.sut.isAuthorized)
                // Migration flag is set BEFORE the exchange attempt (matches Android) so it stays
                // true even on failure — preventing infinite retry loops across app restarts.
                XCTAssertTrue(self.userDefaultsMock.bool(forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue))
            } else {
                XCTFail("Should have failed due to mock error")
            }
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 2)
    }

    func testGetIdToken_multipleConcurrentCalls_shouldOnlyPerformOneMigration() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        
        let mockState = MockHelper.authStateMock()
        mockState.performActionIdTokenReturnValue = "final-token"
        authStorageMock._storedState = mockState

        AuthorizationServiceMock.performReturnValue = TokenResponseMock(
            request: OIDTokenRequest(
                configuration: AuthorizationServiceMock.configurationReturnValue,
                grantType: "exchange",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scopes: nil,
                refreshToken: nil,
                codeVerifier: nil,
                additionalParameters: nil
            ),
            parameters: ["id_token": "migrated-token" as NSString]
        )

        let exp1 = XCTestExpectation(description: "Call 1")
        let exp2 = XCTestExpectation(description: "Call 2")
        let exp3 = XCTestExpectation(description: "Call 3")

        sut.getIdToken { _ in exp1.fulfill() }
        sut.getIdToken { _ in exp2.fulfill() }
        sut.getIdToken { _ in exp3.fulfill() }

        wait(for: [exp1, exp2, exp3], timeout: 5)
        
        XCTAssertEqual(AuthorizationServiceMock.performInvokeCount, 1, "The 'Mutex' logic failed: Multiple migration requests were fired.")
    }
    
    func testGetIdToken_whenUseMigrationIsFalse_shouldNotPerformExchange() throws {
        let disabledConfig = MockHelper.clientConfiguration(useMigration: false)
        sut.configure(client: disabledConfig)
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        let authState = MockHelper.authStateMock()
        authStorageMock._storedState = authState
        let expectation = XCTestExpectation(description: "getIdToken should finish without migration")
        
        sut.getIdToken { result in
            if case .success = result {
            } else {
                XCTFail("Should not fail")
            }
            expectation.fulfill()
        }
        
        wait(for: [expectation], timeout: 2)
        
        XCTAssertEqual(
            AuthorizationServiceMock.performInvokeCount,
            0,
            "Migration exchange should not have been triggered when useMigration is false"
        )
        
        XCTAssertFalse(
            userDefaultsMock.bool(forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue),
            "Migration status should not have been updated"
        )
    }
    
    func testGetIdToken_afterTokenExchange_shouldUseNewAuthStateForTokenRefresh() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        
        // Create the initial auth state with old token
        let oldAuthState = MockHelper.authStateMock()
        oldAuthState.tokenResponseIdTokenReturnValue = "old-id-token"
        authStorageMock._storedState = oldAuthState
        
        // Mock the token exchange response with a new token
        let exchangedTokenResponseMock = TokenResponseMock(
            request: OIDTokenRequest(
                configuration: authServiceMock.configurationReturnValue,
                grantType: "urn:ietf:params:oauth:grant-type:token-exchange",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scopes: ["openid"],
                refreshToken: nil,
                codeVerifier: nil,
                additionalParameters: nil
            ),
            parameters: ["id_token": "exchanged-id-token" as NSString, "refresh_token": "new-refresh-token" as NSString]
        )
        exchangedTokenResponseMock.idTokenReturnValue = "exchanged-id-token"
        authServiceMock.performReturnValue = exchangedTokenResponseMock
        
        let expectation = XCTestExpectation(description: "Token exchange should create new auth state")
        
        sut.getIdToken { result in
            if case .success(let tokenResult) = result {
                XCTAssertNotNil(tokenResult, "Token result should not be nil")
                
                // Verify that the final token is from the NEW auth state, not the old one
                XCTAssertNotEqual(tokenResult?.idToken, "old-id-token", "Should not be using the old token")
                
                // Verify that the auth storage has been updated with the new auth state
                XCTAssertTrue(self.authStorageMock.storeInvokeCount >= 1, "Auth storage should have been updated with new state")
                
                // Verify that the migration was marked as completed
                XCTAssertTrue(
                    self.userDefaultsMock.bool(forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue),
                    "Migration should be marked as completed after successful exchange"
                )
                
                // Verify that the token exchange was performed exactly once
                XCTAssertEqual(
                    self.authServiceMock.performInvokeCount,
                    1,
                    "Token exchange should have been performed exactly once"
                )
            } else {
                XCTFail("Token exchange should succeed")
            }
            expectation.fulfill()
        }
        
        wait(for: [expectation], timeout: 2)
    }
    
    func testGetIdToken_afterTokenExchange_newAuthStateShouldReceivePerformAction() throws {
        sut.configure(client: MockHelper.clientConfiguration())
        userDefaultsMock.set(false, forKey: UserDefaultsKeys.BnMigrationCompleted.rawValue)
        
        // Track the old auth state to verify it's not used after exchange
        let oldAuthState = MockHelper.authStateMock()
        oldAuthState.tokenResponseIdTokenReturnValue = "old-id-token"
        oldAuthState.performActionIdTokenReturnValue = "old-refreshed-token"
        
        let oldPerformActionCount = oldAuthState.performActionInvokeCount
        authStorageMock._storedState = oldAuthState
        
        // Mock the token exchange response
        let exchangedTokenResponseMock = TokenResponseMock(
            request: OIDTokenRequest(
                configuration: authServiceMock.configurationReturnValue,
                grantType: "urn:ietf:params:oauth:grant-type:token-exchange",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scopes: ["openid"],
                refreshToken: nil,
                codeVerifier: nil,
                additionalParameters: nil
            ),
            parameters: ["id_token": "exchanged-id-token" as NSString, "refresh_token": "new-refresh-token" as NSString]
        )
        exchangedTokenResponseMock.idTokenReturnValue = "exchanged-id-token"
        authServiceMock.performReturnValue = exchangedTokenResponseMock
        
        let expectation = XCTestExpectation(description: "New auth state should be used for performAction")
        
        sut.getIdToken { result in
            if case .success(let tokenResult) = result {
                // Verify that performAction was called on the NEW auth state created after exchange
                // The old auth state's performActionInvokeCount should not have increased
                XCTAssertEqual(
                    oldAuthState.performActionInvokeCount,
                    oldPerformActionCount,
                    "Old auth state should not have performAction called on it"
                )
                
                // The stored state should be a new instance (not the old one)
                XCTAssertTrue(self.sut.isAuthorized, "Should be authorized with new state")
                
                XCTAssertNotNil(tokenResult, "Should have a token result")
            } else {
                XCTFail("Token exchange should succeed")
            }
            expectation.fulfill()
        }
        
        wait(for: [expectation], timeout: 2)
    }
}
