import AppAuth
@testable import BNAppAuth

enum MockHelper {
    static func authStateMock(refreshToken: String = "refreshToken", loginToken: String? = nil) -> AuthStateMock {
        let tokenResponse = OIDTokenResponse(
            request: OIDTokenRequest(
                configuration: AuthorizationServiceMock.configurationReturnValue,
                grantType: "refresh",
                authorizationCode: nil,
                redirectURL: nil,
                clientID: "clientId",
                clientSecret: nil,
                scope: nil,
                refreshToken: refreshToken,
                codeVerifier: nil,
                additionalParameters: loginToken.map { ["login_token": $0] }
            ),
            parameters: [:]
        )
        
        let state = AuthStateMock(
            authorizationResponse: OIDAuthorizationResponse(
                request: OIDAuthorizationRequest(
                    configuration: AuthorizationServiceMock.configurationReturnValue,
                    clientId: "clientId",
                    clientSecret: nil,
                    scope: nil,
                    redirectURL: nil,
                    responseType: "code",
                    state: nil,
                    nonce: nil,
                    codeVerifier: nil,
                    codeChallenge: nil,
                    codeChallengeMethod: nil,
                    additionalParameters: nil),
                parameters: [:]
            )
        )
        
        state.update(with: tokenResponse, error: nil)
        
        return state
    }
    
    static func clientConfiguration(
        customScopes: Array<String>? = nil,
        useMigration: Bool = true,
        keychainAccessGroup: String? = nil
    ) -> BNAppAuth.ClientConfiguration {
        BNAppAuth.ClientConfiguration(
            issuer: URL(string: "https://oidc-server-url")!,
            clientId: "client-id",
            clientSecret: nil,
            loginRedirectURL: URL(string: "login-callback-url")!,
            logoutRedirectUrl: URL(string: "logout-callback-url")!,
            customScopes: customScopes,
            useMigration: useMigration,
            keychainAccessGroup: keychainAccessGroup
        )
    }
}

