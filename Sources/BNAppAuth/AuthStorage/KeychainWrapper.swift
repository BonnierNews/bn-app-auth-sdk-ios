import Foundation
import Security

public enum KeychainReadResult: Equatable {
    case found(Data)
    case notFound
    case locked
    case failed(OSStatus)
}

public protocol KeychainWrapping {
    func data(forKey key: String) -> Data?
    func set(_ data: Data, forKey key: String)
    func delete(forKey key: String)
    func read(forKey key: String) -> KeychainReadResult
    /// The access groups that hold an item for `key`, among the groups this wrapper's queries can reach.
    func accessGroups(forKey key: String) -> [String]
}

public extension KeychainWrapping {
    func read(forKey key: String) -> KeychainReadResult {
        data(forKey: key).map { .found($0) } ?? .notFound
    }

    func accessGroups(forKey key: String) -> [String] { [] }
}

internal class KeychainWrapper: KeychainWrapping {

    typealias Add = (_: CFDictionary, _: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    typealias Copy = (_: CFDictionary, _: UnsafeMutablePointer<CFTypeRef?>?) -> OSStatus
    typealias Delete = (_: CFDictionary) -> OSStatus

    let addFunction: Add
    let copyFunction: Copy
    let deleteFunction: Delete
    let accessGroup: String?

    init(
        accessGroup: String? = nil,
        addFunction: @escaping Add = Security.SecItemAdd,
        copyFunction: @escaping Copy = Security.SecItemCopyMatching,
        deleteFunction: @escaping Delete = Security.SecItemDelete
    ) {
        self.accessGroup = accessGroup
        self.addFunction = addFunction
        self.copyFunction = copyFunction
        self.deleteFunction = deleteFunction
    }

    func data(forKey key: String) -> Data? {
        if case let .found(retrievedData) = read(forKey: key) {
            Logger.keychain.debug("Successfully retrieved keychain data for key: %@", key)
            return retrievedData
        } else {
            return nil
        }
    }

    func set(_ data: Data, forKey key: String) {
        if saveDataToKeychain(data: data, forKey: key) {
            Logger.keychain.debug("Successfully stored keychain data for key: %@", key)
        }
    }

    func delete(forKey key: String) {
        if deleteDataFromKeychain(forKey: key) {
            Logger.keychain.debug("Successfully deleted keychain data for key: %@", key)
        }
    }

    func read(forKey key: String) -> KeychainReadResult {
        var keychainQuery = baseQuery(forKey: key)
        keychainQuery[kSecMatchLimit as String] = kSecMatchLimitOne
        keychainQuery[kSecReturnData as String] = kCFBooleanTrue!

        var retrievedData: AnyObject?

        let status = copyFunction(keychainQuery as CFDictionary, &retrievedData)

        switch status {
            case errSecSuccess:
                guard let data = retrievedData as? Data else { return .notFound }
                return .found(data)
            case errSecItemNotFound:
                return .notFound
            case errSecInteractionNotAllowed:
                Logger.keychain.debug("Keychain is locked, could not read key: %@", key)
                return .locked
            default:
                Logger.keychain.debug("Failed to retrieve keychain data for key: %@, with error: %@", key, status.description)
                return .failed(status)
        }
    }

    func accessGroups(forKey key: String) -> [String] {
        var keychainQuery = baseQuery(forKey: key)
        keychainQuery[kSecMatchLimit as String] = kSecMatchLimitAll
        keychainQuery[kSecReturnAttributes as String] = kCFBooleanTrue!

        var retrievedItems: AnyObject?

        let status = copyFunction(keychainQuery as CFDictionary, &retrievedItems)
        guard status == errSecSuccess, let items = retrievedItems as? [[String: Any]] else {
            if status != errSecItemNotFound {
                Logger.keychain.debug("Failed to list access groups for key: %@, with error: %@", key, status.description)
            }
            return []
        }
        return items.compactMap { $0[kSecAttrAccessGroup as String] as? String }
    }

    // Without kSecAttrAccessGroup a query matches the item in every group the app can access.
    private func baseQuery(forKey key: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private func saveDataToKeychain(data: Data, forKey key: String) -> Bool {
        let _ = deleteFunction(baseQuery(forKey: key) as CFDictionary)

        var addQuery = baseQuery(forKey: key)
        addQuery[kSecValueData as String] = data
        // The default (when unlocked) fails reads in background launches on a locked phone, which look logged out.
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = addFunction(addQuery as CFDictionary, nil)
        if status != errSecSuccess {
            Logger.keychain.debug("Failed to save keychain data for key: %@, with error: %@", key, status.description)
        }
        return status == errSecSuccess
    }

    private func deleteDataFromKeychain(forKey key: String) -> Bool {
        let status = deleteFunction(baseQuery(forKey: key) as CFDictionary)
        if status != errSecSuccess {
            Logger.keychain.debug("Failed to delete keychain data for key: %@, with error: %@", key, status.description)
        }
        return status == errSecSuccess
    }
}

private extension Logger {
    static let keychain = Category("keychain")
}
