import Foundation
@testable import BNAppAuth

class KeychainWrapperMock: KeychainWrapping {
    var _data: [String:Data] = [:]
    
    var dataForKeyInvokeCount = 0
    var dataForKeyWasCalled: ((Int) -> Void)?
    var dataForKeyLastKey: String?
    func data(forKey key: String) -> Data? {
        dataForKeyInvokeCount += 1
        dataForKeyWasCalled?(dataForKeyInvokeCount)
        return _data[key]
    }
    
    var readResultOverride: KeychainReadResult?
    var readForKeyInvokeCount = 0
    func read(forKey key: String) -> KeychainReadResult {
        readForKeyInvokeCount += 1
        return readResultOverride ?? (_data[key].map { .found($0) } ?? .notFound)
    }

    // The access group items in this mock report, as a real keychain does from kSecAttrAccessGroup.
    var accessGroupName = "TEAMID.se.bonniernews.default"
    func accessGroups(forKey key: String) -> [String] {
        _data[key] == nil ? [] : [accessGroupName]
    }

    var setDropsData = false
    var setDataForKeyInvokeCount = 0
    var setDataForKeyWasCalled: ((Int) -> Void)?
    func set(_ data: Data, forKey key: String) {
        if !setDropsData {
            _data[key] = data
        }
        setDataForKeyInvokeCount += 1
        setDataForKeyWasCalled?(setDataForKeyInvokeCount)
    }
    
    var deleteForKeyInvokeCount = 0
    var deleteForKeyWasCalled: ((Int) -> Void)?
    var deleteFails = false
    func delete(forKey key: String) {
        if !deleteFails {
            _data[key] = nil
        }
        deleteForKeyInvokeCount += 1
        deleteForKeyWasCalled?(deleteForKeyInvokeCount)
    }
}
