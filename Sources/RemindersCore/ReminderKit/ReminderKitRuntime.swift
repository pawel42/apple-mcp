import Foundation
import ObjectiveC

/// Loads the Reminders app's private ReminderKit framework and hands out checked views of its objects.
///
/// Not thread-safe: `ReminderKitStore` owns the only instance and serializes all use.
final class ReminderKitRuntime {
    enum Entity {
        static let reminder = "REMCDReminder"
        static let list = "REMCDList"
    }

    private static let frameworkPath = "/System/Library/PrivateFrameworks/ReminderKit.framework/ReminderKit"

    let storeClass: AnyClass
    let saveRequestClass: AnyClass
    let objectIDClass: AnyClass
    let membershipClass: AnyClass
    let membershipsClass: AnyClass
    let sectionsDataViewClass: AnyClass
    let imageAttachmentClass: AnyClass
    let urlAttachmentClass: AnyClass

    /// Class-and-protocol pairs already checked.
    private var verified: Set<String> = []

    /// `nil` when the framework or one of its classes is missing.
    init?() {
        guard dlopen(Self.frameworkPath, RTLD_NOW) != nil,
            let storeClass = NSClassFromString("REMStore"),
            let saveRequestClass = NSClassFromString("REMSaveRequest"),
            let objectIDClass = NSClassFromString("REMObjectID"),
            let membershipClass = NSClassFromString("REMMembership"),
            let membershipsClass = NSClassFromString("REMMemberships"),
            let sectionsDataViewClass = NSClassFromString("REMListSectionsDataView"),
            let imageAttachmentClass = NSClassFromString("REMImageAttachment"),
            let urlAttachmentClass = NSClassFromString("REMURLAttachment")
        else { return nil }
        self.storeClass = storeClass
        self.saveRequestClass = saveRequestClass
        self.objectIDClass = objectIDClass
        self.membershipClass = membershipClass
        self.membershipsClass = membershipsClass
        self.sectionsDataViewClass = sectionsDataViewClass
        self.imageAttachmentClass = imageAttachmentClass
        self.urlAttachmentClass = urlAttachmentClass
    }

    // MARK: - Views

    /// `object` seen through `proto`, after checking it implements every method `proto` declares.
    /// `T` must be the existential of `proto`, such as `any REMStoreAPI`.
    func view<T>(_ object: AnyObject, as proto: Protocol) throws(ReminderKitError) -> T {
        let objectClass: AnyClass = object_getClass(object) ?? NSObject.self
        try verify(proto, key: NSStringFromClass(objectClass)) { selector in
            (object as? any NSObjectProtocol)?.responds(to: selector) ?? false
        }
        return unsafeBitCast(object, to: T.self)
    }

    /// A new, uninitialized instance of `cls` seen through an initializer protocol.
    /// Call exactly one of the protocol's `init` methods on the result.
    func allocate<T>(_ cls: AnyClass, initializer proto: Protocol) throws(ReminderKitError) -> T {
        try verify(proto, key: "+" + NSStringFromClass(cls)) { selector in
            class_respondsToSelector(cls, selector)
        }
        // `as AnyObject` yields the Objective-C class object; the metatype itself is Swift wrapper metadata.
        let allocator = unsafeBitCast(cls as AnyObject, to: (any ObjCAllocating).self)
        return unsafeBitCast(allocator.allocate(), to: T.self)
    }

    private func verify(
        _ proto: Protocol,
        key: String,
        responds: (Selector) -> Bool
    ) throws(ReminderKitError) {
        let cacheKey = key + "|" + NSStringFromProtocol(proto)
        guard !verified.contains(cacheKey) else { return }
        var count: UInt32 = 0
        guard let methods = protocol_copyMethodDescriptionList(proto, true, true, &count) else {
            verified.insert(cacheKey)
            return
        }
        defer { free(methods) }
        for index in 0..<Int(count) {
            guard let selector = methods[index].name else { continue }
            guard responds(selector) else { throw .missingMethod(NSStringFromSelector(selector)) }
        }
        verified.insert(cacheKey)
    }

    // MARK: - Collections

    /// The objects in an array, set, ordered set or dictionary (its values), as ReminderKit returns them.
    static func objects(in collection: AnyObject?) -> [AnyObject] {
        switch collection {
        case let array as NSArray: array.map { $0 as AnyObject }
        case let set as NSSet: set.map { $0 as AnyObject }
        case let ordered as NSOrderedSet: ordered.map { $0 as AnyObject }
        case let dictionary as NSDictionary: dictionary.allValues.map { $0 as AnyObject }
        default: []
        }
    }

    /// Like `objects(in:)`, also opening collections nested one level deep, such as a dictionary of arrays.
    static func flattened(_ collection: AnyObject?) -> [AnyObject] {
        objects(in: collection).flatMap { isCollection($0) ? objects(in: $0) : [$0] }
    }

    private static func isCollection(_ object: AnyObject) -> Bool {
        object is NSArray || object is NSSet || object is NSOrderedSet || object is NSDictionary
    }
}

enum ReminderKitError: Error, Equatable {
    case unavailable
    case missingMethod(String)
}
