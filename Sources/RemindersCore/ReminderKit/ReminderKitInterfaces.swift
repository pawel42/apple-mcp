import Foundation

// Typed Objective-C views of the ReminderKit classes this server uses.
//
// ReminderKit is the Reminders app's private framework and has no headers. These protocols name
// the selectors this server calls. `ReminderKitRuntime` checks that an object implements every
// selector of a protocol before handing out a view, so a method that disappears in a macOS update
// becomes a clean error instead of a crash.
//
// Methods whose selectors start with `alloc` or `init` follow Objective-C ownership rules.

// MARK: - Creating objects

@objc protocol ObjCAllocating {
    @objc(alloc) func allocate() -> AnyObject
}

@objc protocol REMObjectIDInitializing {
    @objc(initWithUUID:entityName:) func makeObjectID(uuid: UUID, entityName: String) -> AnyObject
}

@objc protocol REMSaveRequestInitializing {
    @objc(initWithStore:) func makeSaveRequest(store: AnyObject) -> AnyObject
}

@objc protocol REMListSectionsDataViewInitializing {
    @objc(initWithStore:) func makeDataView(store: AnyObject) -> AnyObject
}

@objc protocol REMMembershipInitializing {
    @objc(initWithMemberIdentifier:groupIdentifier:isObsolete:modifiedOn:)
    func makeMembership(member: UUID, group: UUID, isObsolete: Bool, modifiedOn: Date) -> AnyObject
}

@objc protocol REMMembershipsInitializing {
    @objc(initWithMemberships:) func makeMemberships(_ memberships: NSSet) -> AnyObject
}

// MARK: - Reading

@objc protocol REMStoreAPI {
    @objc(fetchReminderWithObjectID:error:) func fetchReminder(objectID: AnyObject) throws -> AnyObject
    @objc(fetchRemindersWithObjectIDs:error:) func fetchReminders(objectIDs: [AnyObject]) throws -> AnyObject
    @objc(fetchRemindersWithParentReminderIDs:error:) func fetchReminders(parentIDs: [AnyObject]) throws -> AnyObject
    @objc(fetchListWithObjectID:error:) func fetchList(objectID: AnyObject) throws -> AnyObject
    @objc(fetchListSectionsWithListObjectID:error:) func fetchListSections(listObjectID: AnyObject) throws -> AnyObject
}

@objc protocol REMListSectionsDataViewAPI {
    @objc(fetchListSectionWithReminderID:error:) func fetchListSection(reminderID: AnyObject) throws -> AnyObject
}

@objc protocol REMObjectIDAPI {
    @objc(uuid) var uuid: UUID { get }
}

@objc protocol REMReminderAPI {
    @objc(objectID) var objectID: AnyObject { get }
    @objc(flagged) var flagged: Int { get }
    @objc(hashtags) var hashtags: AnyObject? { get }
    @objc(parentReminderID) var parentReminderID: AnyObject? { get }
    @objc(attachments) var attachments: AnyObject? { get }
}

@objc protocol REMHashtagAPI {
    @objc(name) var name: String? { get }
}

@objc protocol REMURLAttachmentAPI {
    @objc(url) var url: URL? { get }
}

@objc protocol REMListSectionAPI {
    @objc(objectID) var objectID: AnyObject { get }
    @objc(displayName) var displayName: String? { get }
}

// MARK: - Writing

@objc protocol REMSaveRequestAPI {
    @objc(updateReminder:) func update(reminder: AnyObject) -> AnyObject
    @objc(updateList:) func update(list: AnyObject) -> AnyObject
    @objc(updateListSection:) func update(listSection: AnyObject) -> AnyObject
    @objc(addListSectionWithDisplayName:toListSectionContextChangeItem:)
    func addListSection(displayName: String, to sectionsContext: AnyObject) -> AnyObject
    @objc(saveSynchronouslyWithError:) func saveSynchronously() throws
}

@objc protocol REMReminderChangeItemAPI {
    @objc(flaggedContext) var flaggedContext: AnyObject { get }
    @objc(hashtagContext) var hashtagContext: AnyObject { get }
    @objc(attachmentContext) var attachmentContext: AnyObject { get }
    @objc(subtaskContext) var subtaskContext: AnyObject { get }
}

@objc protocol REMFlaggedContextAPI {
    @objc(setFlagged:) func setFlagged(_ flagged: Int)
}

@objc protocol REMHashtagContextAPI {
    @objc(hashtags) var hashtags: AnyObject? { get }
    @objc(addHashtagWithType:name:) func addHashtag(type: Int, name: String) -> AnyObject?
    @objc(removeHashtag:) func removeHashtag(_ hashtag: AnyObject)
    @objc(removeAllHashtags) func removeAllHashtags()
}

@objc protocol REMAttachmentContextAPI {
    @objc(setURLAttachmentWithURL:) func setURLAttachment(url: URL) -> AnyObject?
    @objc(removeURLAttachments) func removeURLAttachments()
    @objc(addImageAttachmentWithData:uti:width:height:)
    func addImageAttachment(data: Data, uti: String, width: UInt, height: UInt) -> AnyObject?
}

@objc protocol REMSubtaskContextAPI {
    @objc(addReminderChangeItem:) func add(reminderChangeItem: AnyObject)
}

@objc protocol REMListChangeItemAPI {
    @objc(sectionsContextChangeItem) var sectionsContext: AnyObject { get }
    @objc(addReminderChangeItem:) func add(reminderChangeItem: AnyObject)
}

@objc protocol REMSectionsContextAPI {
    @objc(setUnsavedMembershipsOfRemindersInSections:) func setUnsavedMemberships(_ memberships: AnyObject)
}

@objc protocol REMListSectionChangeItemAPI {
    @objc(setDisplayName:) func setDisplayName(_ name: String)
    @objc(removeFromList) func removeFromList()
}
