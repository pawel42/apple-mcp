import Foundation

/// Tags, flags, subtasks, sections and attachments, through the Reminders app's private ReminderKit.
///
/// The framework loads on first use. If it, or any method this server needs, is missing, calls fail
/// with `RemindersError.featureUnavailable` while everything EventKit provides keeps working.
/// The actor runs on its own serial queue because ReminderKit's calls block.
actor ReminderKitStore {
    private static let feature = "Tags, flags, subtasks, sections and attachments"
    /// The hashtag type the Reminders app uses for every tag it creates.
    private static let standardHashtagType = 0

    private let queue = DispatchSerialQueue(label: "reminders-mcp.reminderkit", autoreleaseFrequency: .workItem)
    private var session: Session?
    private var failedToLoad = false

    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Whether ReminderKit loaded. Call only after Reminders access has been granted.
    func isAvailable() -> Bool {
        (try? currentSession()) != nil
    }

    // MARK: - Reading

    /// Extras for the given reminders, by id. Sections are looked up only for `sectionLookups`,
    /// because that costs one call per reminder.
    func extras(for ids: [String], sectionLookups: Set<String> = []) throws -> [String: ReminderExtras] {
        try perform { session in
            let objectIDs = try ids.map { try session.objectID($0, entity: ReminderKitRuntime.Entity.reminder) }
            let fetched = try session.store.fetchReminders(objectIDs: objectIDs)
            var result: [String: ReminderExtras] = [:]
            for object in ReminderKitRuntime.objects(in: fetched) {
                let reminder: any REMReminderAPI = try session.runtime.view(object, as: (any REMReminderAPI).self)
                let id = try session.uuidString(of: reminder.objectID)
                var extras = try session.extras(of: reminder)
                if sectionLookups.contains(id) { extras.section = try session.section(ofReminder: reminder.objectID) }
                result[id] = extras
            }
            return result
        }
    }

    /// Subtask ids for each of the given parents that has any.
    func subtaskIDs(parentIDs: [String]) throws -> [String: [String]] {
        try perform { session in
            let objectIDs = try parentIDs.map { try session.objectID($0, entity: ReminderKitRuntime.Entity.reminder) }
            let fetched = try session.store.fetchReminders(parentIDs: objectIDs)
            var children: [String: [String]] = [:]
            for object in ReminderKitRuntime.flattened(fetched) {
                let reminder: any REMReminderAPI = try session.runtime.view(object, as: (any REMReminderAPI).self)
                guard let parent = reminder.parentReminderID else { continue }
                children[try session.uuidString(of: parent), default: []].append(
                    try session.uuidString(of: reminder.objectID))
            }
            return children
        }
    }

    /// The sections of each list, by list id.
    func sections(listIDs: [String]) throws -> [String: [ReminderSection]] {
        try perform { session in
            var result: [String: [ReminderSection]] = [:]
            for listID in listIDs {
                result[listID] = try session.sections(ofList: listID).map(\.section)
            }
            return result
        }
    }

    // MARK: - Writing

    /// Applies all changes in one save.
    func apply(_ changes: [ExtrasChange]) throws {
        guard !changes.isEmpty else { return }
        try perform { session in
            let request = try session.saveRequest()
            var reminderItems: [String: AnyObject] = [:]
            var listItems: [String: AnyObject] = [:]
            var memberships: [String: [AnyObject]] = [:]

            func reminderItem(_ id: String) throws -> any REMReminderChangeItemAPI {
                let item = try reminderItems[id] ?? request.update(reminder: session.reminder(id))
                reminderItems[id] = item
                return try session.runtime.view(item, as: (any REMReminderChangeItemAPI).self)
            }
            func listItem(_ id: String) throws -> any REMListChangeItemAPI {
                let item = try listItems[id] ?? request.update(list: session.list(id))
                listItems[id] = item
                return try session.runtime.view(item, as: (any REMListChangeItemAPI).self)
            }

            for change in changes {
                let item = try reminderItem(change.reminderID)
                if let flagged = change.isFlagged {
                    let context: any REMFlaggedContextAPI = try session.runtime.view(
                        item.flaggedContext, as: (any REMFlaggedContextAPI).self)
                    context.setFlagged(flagged ? 1 : 0)
                }
                if let tags = change.tags {
                    try edit(tags, in: item.hashtagContext, session: session)
                }
                if change.url.newValue != nil || !change.images.isEmpty {
                    let attachments: any REMAttachmentContextAPI = try session.runtime.view(
                        item.attachmentContext, as: (any REMAttachmentContextAPI).self)
                    switch change.url {
                    case .set(let url): _ = attachments.setURLAttachment(url: url)
                    case .clear: attachments.removeURLAttachments()
                    case .keep: break
                    }
                    for image in change.images {
                        _ = attachments.addImageAttachment(
                            data: image.data, uti: image.typeIdentifier,
                            width: UInt(image.width), height: UInt(image.height))
                    }
                }
                switch change.parentID {
                case .set(let parentID):
                    let subtasks: any REMSubtaskContextAPI = try session.runtime.view(
                        reminderItem(parentID).subtaskContext, as: (any REMSubtaskContextAPI).self)
                    subtasks.add(reminderChangeItem: item)
                case .clear:
                    try listItem(change.listID).add(reminderChangeItem: item)
                case .keep:
                    break
                }
                switch change.sectionID {
                case .set(let sectionID):
                    memberships[change.listID, default: []].append(
                        try session.membership(reminderID: change.reminderID, sectionID: sectionID, isObsolete: false))
                case .clear:
                    // A reminder leaves its section through an obsolete membership in a group that isn't a
                    // section. Marking its current membership obsolete instead is ignored.
                    memberships[change.listID, default: []].append(
                        try session.membership(
                            reminderID: change.reminderID, sectionID: UUID().uuidString, isObsolete: true))
                case .keep:
                    break
                }
            }

            for (listID, items) in memberships {
                let context: any REMSectionsContextAPI = try session.runtime.view(
                    listItem(listID).sectionsContext, as: (any REMSectionsContextAPI).self)
                context.setUnsavedMemberships(try session.memberships(items))
            }
            try request.saveSynchronously()
        }
    }

    func createSection(listID: String, name: String) throws -> ReminderSection {
        try perform { session in
            let existing = Set(try session.sections(ofList: listID).map(\.section.id))
            let request = try session.saveRequest()
            let list: any REMListChangeItemAPI = try session.runtime.view(
                request.update(list: session.list(listID)), as: (any REMListChangeItemAPI).self)
            _ = request.addListSection(displayName: name, to: list.sectionsContext)
            try request.saveSynchronously()
            guard
                let created = try session.sections(ofList: listID).map(\.section).first(where: {
                    !existing.contains($0.id)
                })
            else { throw RemindersError.operationFailed("The section was saved but can't be found.") }
            return created
        }
    }

    func renameSection(listID: String, sectionID: String, name: String) throws -> ReminderSection {
        try perform { session in
            let request = try session.saveRequest()
            let item: any REMListSectionChangeItemAPI = try session.runtime.view(
                request.update(listSection: session.sectionObject(listID: listID, sectionID: sectionID)),
                as: (any REMListSectionChangeItemAPI).self)
            item.setDisplayName(name)
            try request.saveSynchronously()
            return ReminderSection(id: sectionID, name: name)
        }
    }

    func deleteSection(listID: String, sectionID: String) throws {
        try perform { session in
            let request = try session.saveRequest()
            let item: any REMListSectionChangeItemAPI = try session.runtime.view(
                request.update(listSection: session.sectionObject(listID: listID, sectionID: sectionID)),
                as: (any REMListSectionChangeItemAPI).self)
            item.removeFromList()
            try request.saveSynchronously()
        }
    }

    // MARK: - Helpers

    private func edit(_ tags: ExtrasChange.TagEdit, in contextObject: AnyObject, session: Session) throws {
        let context: any REMHashtagContextAPI = try session.runtime.view(
            contextObject, as: (any REMHashtagContextAPI).self)
        if let replacement = tags.replacement {
            context.removeAllHashtags()
            var added: Set<String> = []
            for name in replacement where added.insert(TagName.key(name)).inserted {
                _ = context.addHashtag(type: Self.standardHashtagType, name: name)
            }
            return
        }
        let removing = Set(tags.remove.map(TagName.key))
        var present: Set<String> = []
        for object in ReminderKitRuntime.objects(in: context.hashtags) {
            let hashtag: any REMHashtagAPI = try session.runtime.view(object, as: (any REMHashtagAPI).self)
            let key = TagName.key(hashtag.name ?? "")
            if removing.contains(key) {
                context.removeHashtag(object)
            } else {
                present.insert(key)
            }
        }
        for name in tags.add where present.insert(TagName.key(name)).inserted {
            _ = context.addHashtag(type: Self.standardHashtagType, name: name)
        }
    }

    private func perform<T>(_ body: (Session) throws -> T) throws -> T {
        do {
            return try body(try currentSession())
        } catch let error as RemindersError {
            throw error
        } catch ReminderKitError.missingMethod(let name) {
            throw RemindersError.featureUnavailable("\(Self.feature) (ReminderKit lacks \(name))")
        } catch is ReminderKitError {
            throw RemindersError.featureUnavailable(Self.feature)
        } catch {
            throw RemindersError.operationFailed("Reminders reported an error: \(error.localizedDescription)")
        }
    }

    private func currentSession() throws -> Session {
        if let session { return session }
        guard !failedToLoad else { throw ReminderKitError.unavailable }
        do {
            guard let runtime = ReminderKitRuntime(), let storeType = runtime.storeClass as? NSObject.Type else {
                throw ReminderKitError.unavailable
            }
            let session = try Session(runtime: runtime, store: storeType.init())
            self.session = session
            return session
        } catch {
            // Missing classes or methods don't come back, so don't try again.
            failedToLoad = true
            throw error
        }
    }
}

// MARK: - Session

/// A loaded ReminderKit with its store, and the small operations everything else is built from.
private struct Session {
    let runtime: ReminderKitRuntime
    let store: any REMStoreAPI
    private let storeObject: AnyObject
    private let sectionsView: any REMListSectionsDataViewAPI

    init(runtime: ReminderKitRuntime, store: AnyObject) throws {
        self.runtime = runtime
        storeObject = store
        self.store = try runtime.view(store, as: (any REMStoreAPI).self)
        let initializer: any REMListSectionsDataViewInitializing = try runtime.allocate(
            runtime.sectionsDataViewClass, initializer: (any REMListSectionsDataViewInitializing).self)
        sectionsView = try runtime.view(
            initializer.makeDataView(store: store), as: (any REMListSectionsDataViewAPI).self)
    }

    func objectID(_ id: String, entity: String) throws -> AnyObject {
        guard let uuid = UUID(uuidString: id) else { throw RemindersError.invalidInput("'\(id)' isn't a valid id.") }
        let initializer: any REMObjectIDInitializing = try runtime.allocate(
            runtime.objectIDClass, initializer: (any REMObjectIDInitializing).self)
        return initializer.makeObjectID(uuid: uuid, entityName: entity)
    }

    func uuidString(of objectID: AnyObject) throws -> String {
        let view: any REMObjectIDAPI = try runtime.view(objectID, as: (any REMObjectIDAPI).self)
        return view.uuid.uuidString
    }

    func reminder(_ id: String) throws -> AnyObject {
        let objectID = try objectID(id, entity: ReminderKitRuntime.Entity.reminder)
        guard let reminder = try? store.fetchReminder(objectID: objectID) else {
            throw RemindersError.reminderNotFound(id)
        }
        return reminder
    }

    func list(_ id: String) throws -> AnyObject {
        let objectID = try objectID(id, entity: ReminderKitRuntime.Entity.list)
        guard let list = try? store.fetchList(objectID: objectID) else { throw RemindersError.listNotFound(id) }
        return list
    }

    func saveRequest() throws -> any REMSaveRequestAPI {
        let initializer: any REMSaveRequestInitializing = try runtime.allocate(
            runtime.saveRequestClass, initializer: (any REMSaveRequestInitializing).self)
        return try runtime.view(initializer.makeSaveRequest(store: storeObject), as: (any REMSaveRequestAPI).self)
    }

    func extras(of reminder: any REMReminderAPI) throws -> ReminderExtras {
        var extras = ReminderExtras()
        extras.isFlagged = reminder.flagged != 0
        extras.tags = try ReminderKitRuntime.objects(in: reminder.hashtags).map { object in
            let hashtag: any REMHashtagAPI = try runtime.view(object, as: (any REMHashtagAPI).self)
            return hashtag.name
        }.compactMap { $0 }
        extras.parentID = try reminder.parentReminderID.map(uuidString(of:))
        for attachment in ReminderKitRuntime.objects(in: reminder.attachments) {
            guard let object = attachment as? NSObject else { continue }
            if object.isKind(of: runtime.imageAttachmentClass) {
                extras.imageCount += 1
            } else if extras.url == nil, object.isKind(of: runtime.urlAttachmentClass) {
                let link: any REMURLAttachmentAPI = try runtime.view(object, as: (any REMURLAttachmentAPI).self)
                extras.url = link.url
            }
        }
        return extras
    }

    /// The section a reminder is in, or `nil`. ReminderKit reports "no section" as an error.
    func section(ofReminder objectID: AnyObject) throws -> ReminderSection? {
        guard let object = try? sectionsView.fetchListSection(reminderID: objectID) else { return nil }
        return try section(from: object)
    }

    func sections(ofList listID: String) throws -> [(section: ReminderSection, object: AnyObject)] {
        let listObjectID = try objectID(listID, entity: ReminderKitRuntime.Entity.list)
        return try ReminderKitRuntime.objects(in: store.fetchListSections(listObjectID: listObjectID)).map { object in
            (try section(from: object), object)
        }
    }

    func sectionObject(listID: String, sectionID: String) throws -> AnyObject {
        guard let match = try sections(ofList: listID).first(where: { $0.section.id == sectionID }) else {
            throw RemindersError.sectionNotFound(sectionID, list: listID)
        }
        return match.object
    }

    func membership(reminderID: String, sectionID: String, isObsolete: Bool) throws -> AnyObject {
        guard let member = UUID(uuidString: reminderID), let group = UUID(uuidString: sectionID) else {
            throw RemindersError.invalidInput("Invalid reminder or section id.")
        }
        let initializer: any REMMembershipInitializing = try runtime.allocate(
            runtime.membershipClass, initializer: (any REMMembershipInitializing).self)
        return initializer.makeMembership(member: member, group: group, isObsolete: isObsolete, modifiedOn: Date())
    }

    func memberships(_ items: [AnyObject]) throws -> AnyObject {
        let initializer: any REMMembershipsInitializing = try runtime.allocate(
            runtime.membershipsClass, initializer: (any REMMembershipsInitializing).self)
        return initializer.makeMemberships(NSSet(array: items))
    }

    private func section(from object: AnyObject) throws -> ReminderSection {
        let section: any REMListSectionAPI = try runtime.view(object, as: (any REMListSectionAPI).self)
        return ReminderSection(id: try uuidString(of: section.objectID), name: section.displayName ?? "")
    }
}
