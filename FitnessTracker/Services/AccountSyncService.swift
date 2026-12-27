import FirebaseFirestore
import Foundation
import SwiftData

/// Uploads and downloads the signed-in account's records. Local logging does not wait on the network.
enum AccountSyncService {
    private static let photoByteLimit = 700_000
    private static var pending: Task<Void, Never>?

    /// Saves stay local. The upload runs afterward and is skipped while signed out.
    @MainActor
    static func schedule(context: ModelContext) {
        let uid = AccountScope.currentUID
        guard !uid.isEmpty else { return }
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await sync(uid: uid, context: context)
        }
    }

    @MainActor
    static func sync(uid: String, context: ModelContext) async {
        guard !uid.isEmpty else { return }
        let db = Firestore.firestore()
        do {
            try await deleteTombstonedRows(uid: uid, db: db)
            try await download(uid: uid, context: context, db: db)
            try await upload(uid: uid, context: context, db: db)
            WorkoutDataChange.notify()
        } catch {
            // Offline logging stays available. The next sign-in or save tries again.
        }
    }

    /// Remember a local delete so the next sync removes the same row from this account's cloud copy.
    static func noteDeleted(_ collection: String, id: UUID) {
        let uid = AccountScope.currentUID
        guard !uid.isEmpty else { return }
        let key = "account.deleted." + uid
        var rows = UserDefaults.standard.stringArray(forKey: key) ?? []
        let token = collection + "/" + id.uuidString
        if !rows.contains(token) {
            rows.append(token)
            UserDefaults.standard.set(rows, forKey: key)
        }
    }

    static func noteDeleted(session: WorkoutSession) {
        noteDeleted("sessions", id: session.id)
        for exercise in session.exercises {
            noteDeleted("sessionExercises", id: exercise.id)
            for set in exercise.sets {
                noteDeleted("sets", id: set.id)
            }
        }
    }

    static func isTombstoned(_ collection: String, id: UUID, uid: String) -> Bool {
        let rows = UserDefaults.standard.stringArray(forKey: "account.deleted." + uid) ?? []
        return rows.contains(collection + "/" + id.uuidString)
    }

    private static func deleteTombstonedRows(uid: String, db: Firestore) async throws {
        let key = "account.deleted." + uid
        let rows = UserDefaults.standard.stringArray(forKey: key) ?? []
        let root = db.collection("users").document(uid)
        for token in rows {
            let parts = token.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            try await root.collection(parts[0]).document(parts[1]).delete()
        }
    }

    @MainActor
    static func upload(uid: String, context: ModelContext, db: Firestore = Firestore.firestore()) async throws {
        let root = db.collection("users").document(uid)
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) where exercise.ownerUID == uid {
            try await root.collection("exercises").document(exercise.id.uuidString).setData(exercisePayload(exercise), merge: true)
        }
        for split in try context.fetch(FetchDescriptor<WorkoutSplit>()) where split.ownerUID == uid {
            try await root.collection("splits").document(split.id.uuidString).setData(splitPayload(split), merge: true)
        }
        for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) where template.ownerUID == uid {
            try await root.collection("templates").document(template.id.uuidString).setData(templatePayload(template), merge: true)
        }
        for row in try context.fetch(FetchDescriptor<TemplateExercise>()) where row.ownerUID == uid {
            try await root.collection("templateExercises").document(row.id.uuidString).setData(templateExercisePayload(row), merge: true)
        }
        for session in try context.fetch(FetchDescriptor<WorkoutSession>()) where session.ownerUID == uid {
            try await root.collection("sessions").document(session.id.uuidString).setData(sessionPayload(session), merge: true)
        }
        for row in try context.fetch(FetchDescriptor<SessionExercise>()) where row.ownerUID == uid {
            try await root.collection("sessionExercises").document(row.id.uuidString).setData(sessionExercisePayload(row), merge: true)
        }
        for set in try context.fetch(FetchDescriptor<SetLog>()) where set.ownerUID == uid {
            try await root.collection("sets").document(set.id.uuidString).setData(setPayload(set), merge: true)
        }
        for photo in try context.fetch(FetchDescriptor<ProgressPhoto>()) where photo.ownerUID == uid {
            try await root.collection("photos").document(photo.id.uuidString).setData(photoPayload(photo), merge: true)
        }
    }

    /// First row wins. Duplicate local IDs must not trap during sync.
    static func keyedByID<Model>(_ rows: [Model], id: (Model) -> UUID) -> [UUID: Model] {
        var map: [UUID: Model] = [:]
        map.reserveCapacity(rows.count)
        for row in rows where map[id(row)] == nil {
            map[id(row)] = row
        }
        return map
    }

    @MainActor
    private static func download(uid: String, context: ModelContext, db: Firestore) async throws {
        let root = db.collection("users").document(uid)
        let tombstones = Set(UserDefaults.standard.stringArray(forKey: "account.deleted." + uid) ?? [])
        func buried(_ collection: String, _ id: UUID) -> Bool {
            tombstones.contains(collection + "/" + id.uuidString)
        }

        var exercises = keyedByID(try context.fetch(FetchDescriptor<Exercise>()), id: \.id)
        var presetExerciseNames = Set(exercises.values.filter { !$0.isCustom && ($0.ownerUID == uid || $0.ownerUID.isEmpty) }.map { $0.name.lowercased() })
        for doc in try await root.collection("exercises").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), exercises[id] == nil, !buried("exercises", id) else { continue }
            let data = doc.data()
            let name = data["name"] as? String ?? "Exercise"
            let isCustom = data["isCustom"] as? Bool ?? false
            // A second preset copy with a new id is the same lift. Keep the copy already on this phone.
            if !isCustom, presetExerciseNames.contains(name.lowercased()) { continue }
            let exercise = Exercise(
                id: id,
                name: name,
                muscleGroup: data["muscleGroup"] as? String ?? "",
                equipment: data["equipment"] as? String ?? "",
                movementPattern: data["movementPattern"] as? String ?? "",
                aliases: data["aliases"] as? [String] ?? [],
                isCustom: isCustom,
                secondaryMuscleGroups: data["secondaryMuscleGroups"] as? [String] ?? [],
                emphasisRegion: data["emphasisRegion"] as? String ?? ""
            )
            exercise.ownerUID = uid
            context.insert(exercise)
            exercises[id] = exercise
            if !isCustom { presetExerciseNames.insert(name.lowercased()) }
        }

        var splits = keyedByID(try context.fetch(FetchDescriptor<WorkoutSplit>()), id: \.id)
        var presetSplitNames = Set(splits.values.filter { $0.isPreset && ($0.ownerUID == uid || $0.ownerUID.isEmpty) }.map { $0.name.lowercased() })
        for doc in try await root.collection("splits").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), splits[id] == nil, !buried("splits", id) else { continue }
            let data = doc.data()
            let name = data["name"] as? String ?? "Split"
            let isPreset = data["isPreset"] as? Bool ?? false
            if isPreset, presetSplitNames.contains(name.lowercased()) { continue }
            let split = WorkoutSplit(
                id: id,
                name: data["name"] as? String ?? "Split",
                splitDescription: data["splitDescription"] as? String ?? "",
                daysPerWeek: data["daysPerWeek"] as? Int ?? 0,
                isPreset: data["isPreset"] as? Bool ?? false,
                isActive: data["isActive"] as? Bool ?? false
            )
            split.ownerUID = uid
            context.insert(split)
            splits[id] = split
            if isPreset { presetSplitNames.insert(name.lowercased()) }
        }

        var templates = keyedByID(try context.fetch(FetchDescriptor<WorkoutTemplate>()), id: \.id)
        var starterNames = Set(templates.values.filter { $0.isStarterTemplate && ($0.ownerUID == uid || $0.ownerUID.isEmpty) }.map { $0.name.lowercased() })
        for doc in try await root.collection("templates").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), templates[id] == nil, !buried("templates", id) else { continue }
            let data = doc.data()
            let name = data["name"] as? String ?? "Workout"
            let isStarter = data["isStarterTemplate"] as? Bool ?? false
            if isStarter, starterNames.contains(name.lowercased()) { continue }
            let split = (data["splitID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { splits[$0] }
            // Preset split days belong to the split already kept for that program.
            if split == nil, let splitID = data["splitID"] as? String, !splitID.isEmpty { continue }
            let template = WorkoutTemplate(
                id: id,
                name: name,
                isCustom: data["isCustom"] as? Bool ?? false,
                isPreset: data["isPreset"] as? Bool ?? false,
                isStarterTemplate: isStarter,
                dayIndex: data["dayIndex"] as? Int ?? 0,
                assignedWeekdays: data["assignedWeekdays"] as? [Int] ?? [],
                notes: data["notes"] as? String ?? "",
                split: split
            )
            template.ownerUID = uid
            context.insert(template)
            templates[id] = template
            if isStarter { starterNames.insert(name.lowercased()) }
        }

        let localTemplateRows = Set(try context.fetch(FetchDescriptor<TemplateExercise>()).map(\.id))
        for doc in try await root.collection("templateExercises").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), !localTemplateRows.contains(id), !buried("templateExercises", id) else { continue }
            let data = doc.data()
            let template = (data["templateID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { templates[$0] }
            let exercise = (data["exerciseID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { exercises[$0] }
            let row = TemplateExercise(
                id: id,
                order: data["order"] as? Int ?? 0,
                targetSets: data["targetSets"] as? Int ?? 3,
                targetRepsMin: data["targetRepsMin"] as? Int ?? 8,
                targetRepsMax: data["targetRepsMax"] as? Int ?? 12,
                restSeconds: data["restSeconds"] as? Int ?? 90,
                template: template,
                exercise: exercise
            )
            row.ownerUID = uid
            context.insert(row)
        }

        var sessions = keyedByID(try context.fetch(FetchDescriptor<WorkoutSession>()), id: \.id)
        for doc in try await root.collection("sessions").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), sessions[id] == nil, !buried("sessions", id) else { continue }
            let data = doc.data()
            let template = (data["templateID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { templates[$0] }
            let session = WorkoutSession(
                id: id,
                checkedInAt: date(data["checkedInAt"]) ?? .now,
                checkedOutAt: date(data["checkedOutAt"]),
                status: SessionStatus(rawValue: data["status"] as? String ?? "") ?? .completed,
                notes: data["notes"] as? String ?? "",
                templateName: data["templateName"] as? String ?? "",
                template: template
            )
            session.ownerUID = uid
            context.insert(session)
            sessions[id] = session
        }

        var sessionRows = keyedByID(try context.fetch(FetchDescriptor<SessionExercise>()), id: \.id)
        for doc in try await root.collection("sessionExercises").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), sessionRows[id] == nil, !buried("sessionExercises", id) else { continue }
            let data = doc.data()
            let session = (data["sessionID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { sessions[$0] }
            let exercise = (data["exerciseID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { exercises[$0] }
            let row = SessionExercise(
                id: id,
                order: data["order"] as? Int ?? 0,
                plannedSets: data["plannedSets"] as? Int ?? 3,
                plannedRepsMin: data["plannedRepsMin"] as? Int ?? 8,
                plannedRepsMax: data["plannedRepsMax"] as? Int ?? 12,
                session: session,
                exercise: exercise
            )
            row.ownerUID = uid
            context.insert(row)
            sessionRows[id] = row
        }

        let localSets = Set(try context.fetch(FetchDescriptor<SetLog>()).map(\.id))
        for doc in try await root.collection("sets").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), !localSets.contains(id), !buried("sets", id) else { continue }
            let data = doc.data()
            let parent = (data["sessionExerciseID"] as? String).flatMap(UUID.init(uuidString:)).flatMap { sessionRows[$0] }
            let set = SetLog(
                id: id,
                setNumber: data["setNumber"] as? Int ?? 1,
                weight: data["weight"] as? Double ?? 0,
                weightUnit: data["weightUnit"] as? String ?? WeightUnit.lbs.rawValue,
                reps: data["reps"] as? Int ?? 0,
                rpe: data["rpe"] as? Int,
                durationSeconds: data["durationSeconds"] as? Int,
                isWarmup: data["isWarmup"] as? Bool ?? false,
                isDropset: data["isDropset"] as? Bool ?? false,
                completedAt: date(data["completedAt"]),
                sessionExercise: parent
            )
            set.ownerUID = uid
            context.insert(set)
        }

        let localPhotos = Set(try context.fetch(FetchDescriptor<ProgressPhoto>()).map(\.id))
        for doc in try await root.collection("photos").getDocuments().documents {
            guard let id = UUID(uuidString: doc.documentID), !localPhotos.contains(id), !buried("photos", id) else { continue }
            let data = doc.data()
            let image = (data["imageBase64"] as? String).flatMap { Data(base64Encoded: $0) } ?? Data()
            let photo = ProgressPhoto(
                id: id,
                capturedOn: date(data["capturedOn"]) ?? .now,
                imageData: image,
                kind: ProgressMediaKind(rawValue: data["kind"] as? String ?? "") ?? .photo,
                videoFileName: nil
            )
            photo.ownerUID = uid
            context.insert(photo)
        }

        try context.save()
    }

    private static func exercisePayload(_ exercise: Exercise) -> [String: Any] {
        [
            "name": exercise.name,
            "muscleGroup": exercise.muscleGroup,
            "equipment": exercise.equipment,
            "movementPattern": exercise.movementPattern,
            "aliases": exercise.aliases,
            "isCustom": exercise.isCustom,
            "secondaryMuscleGroups": exercise.secondaryMuscleGroups,
            "emphasisRegion": exercise.emphasisRegion
        ]
    }

    private static func splitPayload(_ split: WorkoutSplit) -> [String: Any] {
        [
            "name": split.name,
            "splitDescription": split.splitDescription,
            "daysPerWeek": split.daysPerWeek,
            "isPreset": split.isPreset,
            "isActive": split.isActive
        ]
    }

    private static func templatePayload(_ template: WorkoutTemplate) -> [String: Any] {
        [
            "name": template.name,
            "isCustom": template.isCustom,
            "isPreset": template.isPreset,
            "isStarterTemplate": template.isStarterTemplate,
            "dayIndex": template.dayIndex,
            "assignedWeekdays": template.assignedWeekdays,
            "notes": template.notes,
            "splitID": template.split?.id.uuidString ?? ""
        ]
    }

    private static func templateExercisePayload(_ row: TemplateExercise) -> [String: Any] {
        [
            "order": row.order,
            "targetSets": row.targetSets,
            "targetRepsMin": row.targetRepsMin,
            "targetRepsMax": row.targetRepsMax,
            "restSeconds": row.restSeconds,
            "templateID": row.template?.id.uuidString ?? "",
            "exerciseID": row.exercise?.id.uuidString ?? ""
        ]
    }

    private static func sessionPayload(_ session: WorkoutSession) -> [String: Any] {
        var payload: [String: Any] = [
            "checkedInAt": session.checkedInAt.timeIntervalSince1970,
            "status": session.statusRaw,
            "notes": session.notes,
            "templateName": session.templateName,
            "templateID": session.template?.id.uuidString ?? ""
        ]
        if let checkedOutAt = session.checkedOutAt {
            payload["checkedOutAt"] = checkedOutAt.timeIntervalSince1970
        }
        return payload
    }

    private static func sessionExercisePayload(_ row: SessionExercise) -> [String: Any] {
        [
            "order": row.order,
            "plannedSets": row.plannedSets,
            "plannedRepsMin": row.plannedRepsMin,
            "plannedRepsMax": row.plannedRepsMax,
            "sessionID": row.session?.id.uuidString ?? "",
            "exerciseID": row.exercise?.id.uuidString ?? ""
        ]
    }

    private static func setPayload(_ set: SetLog) -> [String: Any] {
        var payload: [String: Any] = [
            "setNumber": set.setNumber,
            "weight": set.weight,
            "weightUnit": set.weightUnit,
            "reps": set.reps,
            "isWarmup": set.isWarmup,
            "isDropset": set.isDropset,
            "sessionExerciseID": set.sessionExercise?.id.uuidString ?? ""
        ]
        if let rpe = set.rpe { payload["rpe"] = rpe }
        if let duration = set.durationSeconds { payload["durationSeconds"] = duration }
        if let completedAt = set.completedAt { payload["completedAt"] = completedAt.timeIntervalSince1970 }
        return payload
    }

    private static func photoPayload(_ photo: ProgressPhoto) -> [String: Any] {
        var payload: [String: Any] = [
            "capturedOn": photo.capturedOn.timeIntervalSince1970,
            "kind": photo.kindRaw
        ]
        if photo.imageData.count <= photoByteLimit {
            payload["imageBase64"] = photo.imageData.base64EncodedString()
        }
        return payload
    }

    private static func date(_ value: Any?) -> Date? {
        if let seconds = value as? Double { return Date(timeIntervalSince1970: seconds) }
        if let seconds = value as? Int { return Date(timeIntervalSince1970: TimeInterval(seconds)) }
        return nil
    }
}

/// Collapses duplicated library rows left by a repeated sync. Logged sessions stay.
enum LibraryRepair {
    @MainActor
    @discardableResult
    static func collapseDuplicates(uid: String, context: ModelContext) throws -> Bool {
        guard !uid.isEmpty else { return false }
        var changed = false
        changed = try collapseExercisesByID(uid: uid, context: context) || changed
        changed = try collapseTemplatesByID(uid: uid, context: context) || changed
        changed = try collapseSplits(uid: uid, context: context) || changed
        changed = try collapseStarters(uid: uid, context: context) || changed
        changed = try collapsePresetExercisesByName(uid: uid, context: context) || changed
        if changed {
            try context.save()
        }
        return changed
    }

    private static func owns(_ ownerUID: String, uid: String) -> Bool {
        ownerUID == uid || ownerUID.isEmpty
    }

    @MainActor
    private static func collapseExercisesByID(uid: String, context: ModelContext) throws -> Bool {
        let rows = try context.fetch(FetchDescriptor<Exercise>()).filter { owns($0.ownerUID, uid: uid) }
        var changed = false
        for group in Dictionary(grouping: rows, by: \.id).values where group.count > 1 {
            let keeper = preferredExercise(group)
            for extra in group where extra !== keeper {
                repoint(extra, to: keeper)
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    @MainActor
    private static func collapsePresetExercisesByName(uid: String, context: ModelContext) throws -> Bool {
        let rows = try context.fetch(FetchDescriptor<Exercise>()).filter { owns($0.ownerUID, uid: uid) && !$0.isCustom }
        var changed = false
        for group in Dictionary(grouping: rows, by: { $0.name.lowercased() }).values where group.count > 1 {
            let keeper = preferredExercise(group)
            for extra in group where extra !== keeper {
                repoint(extra, to: keeper)
                if extra.id != keeper.id {
                    AccountSyncService.noteDeleted("exercises", id: extra.id)
                }
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    private static func preferredExercise(_ group: [Exercise]) -> Exercise {
        group.max { lhs, rhs in
            let left = (lhs.sessionUsages.count, lhs.templateUsages.count, lhs.isCustom ? 1 : 0)
            let right = (rhs.sessionUsages.count, rhs.templateUsages.count, rhs.isCustom ? 1 : 0)
            return left < right
        } ?? group[0]
    }

    private static func repoint(_ extra: Exercise, to keeper: Exercise) {
        for usage in extra.templateUsages {
            usage.exercise = keeper
        }
        for usage in extra.sessionUsages {
            usage.exercise = keeper
        }
    }

    @MainActor
    private static func collapseTemplatesByID(uid: String, context: ModelContext) throws -> Bool {
        let rows = try context.fetch(FetchDescriptor<WorkoutTemplate>()).filter { owns($0.ownerUID, uid: uid) }
        var changed = false
        for group in Dictionary(grouping: rows, by: \.id).values where group.count > 1 {
            let keeper = group.max { $0.sessions.count < $1.sessions.count } ?? group[0]
            for extra in group where extra !== keeper {
                for session in extra.sessions {
                    session.template = keeper
                }
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    @MainActor
    private static func collapseSplits(uid: String, context: ModelContext) throws -> Bool {
        let rows = try context.fetch(FetchDescriptor<WorkoutSplit>()).filter { owns($0.ownerUID, uid: uid) }
        var changed = false
        changed = try collapseSplitGroups(Dictionary(grouping: rows, by: \.id).values, context: context) || changed
        let remaining = try context.fetch(FetchDescriptor<WorkoutSplit>()).filter { owns($0.ownerUID, uid: uid) && $0.isPreset }
        changed = try collapseSplitGroups(Dictionary(grouping: remaining, by: { $0.name.lowercased() }).values, context: context) || changed
        return changed
    }

    @MainActor
    private static func collapseSplitGroups(_ groups: Dictionary<some Hashable, [WorkoutSplit]>.Values, context: ModelContext) throws -> Bool {
        var changed = false
        for group in groups where group.count > 1 {
            let keeper = preferredSplit(group)
            if group.contains(where: \.isActive) {
                keeper.isActive = true
            }
            for extra in group where extra !== keeper {
                moveSessions(from: extra, to: keeper)
                if extra.id != keeper.id {
                    AccountSyncService.noteDeleted("splits", id: extra.id)
                    for template in extra.templates {
                        AccountSyncService.noteDeleted("templates", id: template.id)
                        for row in template.exercises {
                            AccountSyncService.noteDeleted("templateExercises", id: row.id)
                        }
                    }
                }
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }

    private static func preferredSplit(_ group: [WorkoutSplit]) -> WorkoutSplit {
        group.max { lhs, rhs in
            let left = (sessionCount(lhs), lhs.isActive ? 1 : 0, lhs.templates.count)
            let right = (sessionCount(rhs), rhs.isActive ? 1 : 0, rhs.templates.count)
            return left < right
        } ?? group[0]
    }

    private static func sessionCount(_ split: WorkoutSplit) -> Int {
        split.templates.reduce(0) { $0 + $1.sessions.count }
    }

    private static func moveSessions(from extra: WorkoutSplit, to keeper: WorkoutSplit) {
        let targets = keeper.orderedTemplates
        for template in extra.templates {
            let match = targets.first { $0.dayIndex == template.dayIndex }
                ?? targets.first { $0.name == template.name }
                ?? targets.first
            for session in template.sessions {
                session.template = match
                if session.templateName.isEmpty {
                    session.templateName = template.name
                }
            }
        }
    }

    @MainActor
    private static func collapseStarters(uid: String, context: ModelContext) throws -> Bool {
        let rows = try context.fetch(FetchDescriptor<WorkoutTemplate>()).filter {
            owns($0.ownerUID, uid: uid) && $0.isStarterTemplate
        }
        var changed = false
        let groups = Array(Dictionary(grouping: rows, by: \.id).values)
            + Array(Dictionary(grouping: rows, by: { $0.name.lowercased() }).values)
        var deleted = Set<ObjectIdentifier>()
        for group in groups where group.count > 1 {
            let live = group.filter { !deleted.contains(ObjectIdentifier($0)) }
            guard live.count > 1 else { continue }
            let keeper = live.max { $0.sessions.count < $1.sessions.count } ?? live[0]
            for extra in live where extra !== keeper {
                for session in extra.sessions {
                    session.template = keeper
                }
                if extra.id != keeper.id {
                    AccountSyncService.noteDeleted("templates", id: extra.id)
                    for row in extra.exercises {
                        AccountSyncService.noteDeleted("templateExercises", id: row.id)
                    }
                }
                deleted.insert(ObjectIdentifier(extra))
                context.delete(extra)
                changed = true
            }
        }
        return changed
    }
}
