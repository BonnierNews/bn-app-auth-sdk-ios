import AppAuth
import Foundation

public enum KeychainStorageLocation: String {
    case appGroup
    case defaultGroupOnly
    case none
}

public protocol AuthStoraging {
    func getStoredState<T: OIDAuthState>() -> T?
    func store<T: OIDAuthState>(_ state: T)
    func delete()
    func useAccessGroup(_ accessGroup: String?)
    var storageLocation: KeychainStorageLocation? { get }
}

public extension AuthStoraging {
    func useAccessGroup(_ accessGroup: String?) {}
    var storageLocation: KeychainStorageLocation? { nil }
}

internal class AuthStorage: AuthStoraging {
    private let defaultKeychain: () -> KeychainWrapping = { KeychainWrapper() }
    private let keychain: KeychainWrapping
    private let makeGroupKeychain: (String) -> KeychainWrapping
    private let userDefaults: UserDefaults
    // Guards accessGroup and groupKeychain, and keeps each read or write from interleaving with a group change.
    private let lock = NSLock()
    private var accessGroup: String?
    private var groupKeychain: KeychainWrapping?

    init(
        keychain: KeychainWrapping? = nil,
        makeGroupKeychain: @escaping (String) -> KeychainWrapping = { KeychainWrapper(accessGroup: $0) },
        userDefaults: UserDefaults = .standard
    ) {
        self.keychain = keychain ?? defaultKeychain()
        self.makeGroupKeychain = makeGroupKeychain
        self.userDefaults = userDefaults
    }

    public func useAccessGroup(_ accessGroup: String?) {
        synchronized {
            self.accessGroup = accessGroup
            groupKeychain = accessGroup.map(makeGroupKeychain)
        }
    }

    public func getStoredState<T: OIDAuthState>() -> T? {
        synchronized { stateData() }.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: T.self, from: $0) }
    }

    public func store<T: OIDAuthState>(_ state: T) {
        guard let stateData = try? NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: false) else {
            return
        }
        synchronized {
            guard let groupKeychain else {
                keychain.set(stateData, forKey: Constants.keychainAuthStateKey)
                return
            }
            groupKeychain.set(stateData, forKey: Constants.keychainAuthStateKey)
            if case .found = groupKeychain.read(forKey: Constants.keychainAuthStateKey) {
                markCopiedToAccessGroup()
            } else {
                // A group the app isn't entitled to would otherwise drop the login on the next launch. The default
                // group now holds the newest login, so reads must go back to it until a group write succeeds.
                keychain.set(stateData, forKey: Constants.keychainAuthStateKey)
                clearCopiedToAccessGroup()
            }
        }
    }

    public func delete() {
        synchronized {
            groupKeychain?.delete(forKey: Constants.keychainAuthStateKey)
            keychain.delete(forKey: Constants.keychainAuthStateKey)
            if groupKeychain != nil {
                markCopiedToAccessGroup()
            }
        }
    }

    public var storageLocation: KeychainStorageLocation? {
        synchronized { currentStorageLocation() }
    }

    private func currentStorageLocation() -> KeychainStorageLocation? {
        if let groupKeychain {
            switch groupKeychain.read(forKey: Constants.keychainAuthStateKey) {
                case .found:
                    return .appGroup
                case .locked:
                    return nil
                case .notFound, .failed:
                    break
            }
        }
        switch keychain.read(forKey: Constants.keychainAuthStateKey) {
            case .found:
                return .defaultGroupOnly
            case .locked:
                return nil
            case .notFound, .failed:
                return KeychainStorageLocation.none
        }
    }

    private func stateData() -> Data? {
        guard let groupKeychain else {
            return keychain.data(forKey: Constants.keychainAuthStateKey)
        }
        switch groupKeychain.read(forKey: Constants.keychainAuthStateKey) {
            case let .found(data):
                return data
            case .locked:
                return nil
            case .failed:
                // Once the login is in the group, the default-group item is an old copy whose refresh token may be
                // spent, so treat a failed group read like a locked keychain.
                return hasCopiedToAccessGroup ? nil : keychain.data(forKey: Constants.keychainAuthStateKey)
            case .notFound:
                return hasCopiedToAccessGroup ? nil : copyFromDefaultGroup(into: groupKeychain)
        }
    }

    // The default-group item stays in place: it's the only copy until the group write is confirmed, and after an
    // App Store transfer the new team can't read it anyway.
    private func copyFromDefaultGroup(into groupKeychain: KeychainWrapping) -> Data? {
        switch keychain.read(forKey: Constants.keychainAuthStateKey) {
            case let .found(data):
                groupKeychain.set(data, forKey: Constants.keychainAuthStateKey)
                if case .found = groupKeychain.read(forKey: Constants.keychainAuthStateKey) {
                    markCopiedToAccessGroup()
                }
                return data
            case .notFound:
                markCopiedToAccessGroup()
                return nil
            case .locked, .failed:
                return nil
        }
    }

    private var hasCopiedToAccessGroup: Bool {
        guard let accessGroup else { return false }
        return userDefaults.object(forKey: UserDefaultsKeys.BnKeychainCopiedToAccessGroup.rawValue) as? String == accessGroup
    }

    private func markCopiedToAccessGroup() {
        guard let accessGroup else { return }
        userDefaults.set(accessGroup, forKey: UserDefaultsKeys.BnKeychainCopiedToAccessGroup.rawValue)
    }

    private func clearCopiedToAccessGroup() {
        userDefaults.removeObject(forKey: UserDefaultsKeys.BnKeychainCopiedToAccessGroup.rawValue)
    }

    private func synchronized<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
