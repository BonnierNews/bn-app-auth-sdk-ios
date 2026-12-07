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
    private let key = Constants.keychainAuthStateKey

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
                // A query without a group writes the default group and deletes the item in every other group, so a
                // group set again later must copy this login instead of trusting a copy made before.
                keychain.set(stateData, forKey: key)
                clearCopiedToAccessGroup()
                clearDeletePendingIfStored(stateData, in: keychain)
                return
            }
            groupKeychain.set(stateData, forKey: key)
            // A failed write can leave an older login in the group, so only this login counts as stored.
            if groupKeychain.read(forKey: key) == .found(stateData) {
                markCopiedToAccessGroup()
                deleteCopiesOutsideAccessGroup()
                clearDeletePendingIfStored(stateData, in: groupKeychain)
            } else {
                // A group the app isn't entitled to would otherwise drop the login on the next launch. The default
                // group now holds the newest login, so reads must go back to it until a group write succeeds.
                groupKeychain.delete(forKey: key)
                keychain.set(stateData, forKey: key)
                clearCopiedToAccessGroup()
                clearDeletePendingIfStored(stateData, in: keychain)
            }
        }
    }

    public func delete() {
        synchronized {
            deleteEverywhere()
            if groupKeychain != nil {
                markCopiedToAccessGroup()
            }
        }
    }

    public var storageLocation: KeychainStorageLocation? {
        synchronized { currentStorageLocation() }
    }

    // Mirrors stateData(): reports where getStoredState() finds the login, or nil when it can't tell.
    private func currentStorageLocation() -> KeychainStorageLocation? {
        if isDeletePending {
            return KeychainStorageLocation.none
        }
        if let groupKeychain {
            switch groupKeychain.read(forKey: key) {
                case .found:
                    return .appGroup
                case .locked:
                    return nil
                case .failed:
                    if hasCopiedToAccessGroup { return nil }
                case .notFound:
                    if hasCopiedToAccessGroup { return KeychainStorageLocation.none }
            }
        }
        switch keychain.read(forKey: key) {
            case .found:
                return .defaultGroupOnly
            case .locked:
                return nil
            case .notFound, .failed:
                return KeychainStorageLocation.none
        }
    }

    private func stateData() -> Data? {
        if isDeletePending {
            // A logout couldn't delete the login, so don't let it come back. Try again instead.
            deleteEverywhere()
            return nil
        }
        guard let groupKeychain else {
            return keychain.data(forKey: key)
        }
        switch groupKeychain.read(forKey: key) {
            case let .found(data):
                return data
            case .locked:
                return nil
            case .failed:
                // Once the login is in the group, the default-group item is an old copy whose refresh token may be
                // spent, so treat a failed group read like a locked keychain.
                return hasCopiedToAccessGroup ? nil : keychain.data(forKey: key)
            case .notFound:
                return hasCopiedToAccessGroup ? nil : copyFromDefaultGroup(into: groupKeychain)
        }
    }

    // The default-group item is only deleted once the group write is confirmed, since until then it's the only copy.
    private func copyFromDefaultGroup(into groupKeychain: KeychainWrapping) -> Data? {
        switch keychain.read(forKey: key) {
            case let .found(data):
                groupKeychain.set(data, forKey: key)
                if groupKeychain.read(forKey: key) == .found(data) {
                    markCopiedToAccessGroup()
                    deleteCopiesOutsideAccessGroup()
                }
                return data
            case .notFound:
                markCopiedToAccessGroup()
                return nil
            case .locked, .failed:
                return nil
        }
    }

    // Once the group holds the newest login, older copies in other groups must go. A query that names no group, as
    // before configure(client:) or after keychainAccessGroup is removed again, matches every group and could
    // otherwise return one of them, with a refresh token that may be spent.
    private func deleteCopiesOutsideAccessGroup() {
        guard let accessGroup else { return }
        for otherGroup in Set(keychain.accessGroups(forKey: key)) where otherGroup != accessGroup {
            makeGroupKeychain(otherGroup).delete(forKey: key)
        }
    }

    // Records a failed delete, so the next read tries again instead of returning the logged-out login.
    private func deleteEverywhere() {
        groupKeychain?.delete(forKey: key)
        keychain.delete(forKey: key)
        let groupIsEmpty = groupKeychain.map { $0.read(forKey: key) == .notFound } ?? true
        let defaultIsEmpty = keychain.read(forKey: key) == .notFound
        if groupIsEmpty && defaultIsEmpty {
            userDefaults.removeObject(forKey: UserDefaultsKeys.BnKeychainDeletePending.rawValue)
        } else {
            userDefaults.set(true, forKey: UserDefaultsKeys.BnKeychainDeletePending.rawValue)
        }
    }

    private var isDeletePending: Bool {
        userDefaults.object(forKey: UserDefaultsKeys.BnKeychainDeletePending.rawValue) as? Bool == true
    }

    // A new login replaces the one a failed delete left, but only once it's really stored.
    private func clearDeletePendingIfStored(_ stateData: Data, in keychain: KeychainWrapping) {
        guard isDeletePending, keychain.read(forKey: key) == .found(stateData) else { return }
        userDefaults.removeObject(forKey: UserDefaultsKeys.BnKeychainDeletePending.rawValue)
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
