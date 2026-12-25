import SwiftUI
import SwiftData
import PhotosUI
import LocalAuthentication
import AVKit

private enum ProgressLibraryPicker {
    case photo
    case video
}

/// Sheet for a single calendar day.
struct DayDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.weightUnit) private var weightUnitRaw = WeightUnit.lbs.rawValue

    @Query(sort: \WorkoutSession.checkedInAt, order: .reverse)
    private var allSessions: [WorkoutSession]
    @Query(sort: \ProgressPhoto.createdAt, order: .forward)
    private var allPhotos: [ProgressPhoto]

    var date: Date = .now
    var customTemplates: [WorkoutTemplate] = []
    var splitTemplates: [WorkoutTemplate] = []
    /// True when this day is presented over the whole screen instead of a sheet.
    var isFullScreen: Bool = false
    var onRequestFullScreen: () -> Void = {}

    @State private var showStartPicker = false
    @State private var sessionToDelete: WorkoutSession?
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var videoPickerItem: PhotosPickerItem?
    @State private var libraryPicker: ProgressLibraryPicker?
    @State private var isDropTargeted = false
    @State private var photoError: String?
    @State private var viewingPhoto: ProgressPhoto?
    @State private var photoPendingDelete: ProgressPhoto?
    @State private var photoQueuedForDelete: ProgressPhoto?
    @State private var photosUnlocked = false
    @State private var sessionVM = SessionViewModel()
    @State private var navigateToSession = false
    @State private var saveError: String?

    private let calendar = Calendar.current
    private var weightUnit: WeightUnit { WeightUnit(rawValue: weightUnitRaw) ?? .lbs }

    private var sessions: [WorkoutSession] {
        allSessions.filter { calendar.isDate($0.checkedInAt, inSameDayAs: date) }
    }

    private var dayPhotos: [ProgressPhoto] {
        allPhotos.filter { calendar.isDate($0.capturedOn, inSameDayAs: date) }
    }

    var body: some View {
        Group {
            if sessions.isEmpty {
                emptyDay
            } else {
                sessionList
            }
        }
        .background(GymTheme.background.ignoresSafeArea())
        .navigationTitle(date.formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
            if !isFullScreen {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: onRequestFullScreen) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .accessibilityLabel("Full screen")
                }
            }
        }
        .confirmationDialog(
            "Delete this workout?",
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Workout", role: .destructive) {
                if let sessionToDelete {
                    let targetID = sessionToDelete.id
                    if sessionVM.session?.id == targetID {
                        sessionVM.session = nil
                        navigateToSession = false
                    }
                    modelContext.delete(sessionToDelete)
                    if ModelSave.persist(modelContext) {
                        WorkoutDataChange.notify()
                    } else {
                        modelContext.rollback()
                        saveError = ModelSave.failureMessage
                    }
                }
                sessionToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                sessionToDelete = nil
            }
        } message: {
            Text("This removes the session and all logged sets from your history.")
        }
        .sheet(isPresented: $showStartPicker) {
            NavigationStack {
                List {
                    if !splitTemplates.isEmpty {
                        Section("Split days") {
                            ForEach(splitTemplates, id: \.id) { template in
                                Button(template.name) {
                                    logPast(template: template)
                                }
                            }
                        }
                    }
                    if !customTemplates.isEmpty {
                        Section("My Workouts") {
                            ForEach(customTemplates, id: \.id) { template in
                                Button(template.name) {
                                    logPast(template: template)
                                }
                            }
                        }
                    }
                }
                .gymVerticalScroll()
                .navigationTitle("Log Workout")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showStartPicker = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .gymScrollingSheet()
        }
        .sheet(item: $viewingPhoto) { photo in
            ProgressPhotoViewer(photo: photo) {
                photoQueuedForDelete = photo
                viewingPhoto = nil
            }
        }
        .onChange(of: viewingPhoto?.id) { _, newID in
            guard newID == nil, let target = photoQueuedForDelete else { return }
            photoQueuedForDelete = nil
            deleteProgressMedia(target)
        }
        .confirmationDialog(
            photoPendingDelete?.isVideo == true ? "Delete this progress video?" : "Delete this progress photo?",
            isPresented: Binding(
                get: { photoPendingDelete != nil },
                set: { if !$0 { photoPendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(photoPendingDelete?.isVideo == true ? "Delete Video" : "Delete Photo", role: .destructive) {
                if let photoPendingDelete {
                    deleteProgressMedia(photoPendingDelete)
                }
                photoPendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                photoPendingDelete = nil
            }
        } message: {
            Text("This removes it from this day on this phone.")
        }
        .onChange(of: photoPickerItem) { _, item in
            guard let item else { return }
            Task { await importPickerItem(item) }
        }
        .onChange(of: videoPickerItem) { _, item in
            guard let item else { return }
            Task { await importVideoItem(item) }
        }
        .photosPicker(
            isPresented: Binding(
                get: { libraryPicker != nil },
                set: { if !$0 { libraryPicker = nil } }
            ),
            selection: libraryPicker == .video ? $videoPickerItem : $photoPickerItem,
            matching: libraryPicker == .video ? .videos : .images
        )
        // Full-screen logger — never push ActiveSessionView inside the calendar half-sheet.
        .fullScreenCover(isPresented: $navigateToSession, onDismiss: {
            sessionVM.releaseIfDeleted()
        }) {
            if let session = sessionVM.session {
                NavigationStack {
                    ActiveSessionView(session: session, viewModel: sessionVM)
                }
                .background(GymTheme.background.ignoresSafeArea())
            }
        }
        .saveFailureAlert($saveError)
    }

    private var emptyDay: some View {
        ScrollView {
            VStack(spacing: 16) {
                progressPhotoCard
                VStack(spacing: 8) {
                    ContentUnavailableView(
                        "No Session",
                        systemImage: "moon.zzz",
                        description: Text("Log a past workout or mark this as a rest day.")
                    )
                    Button {
                        showStartPicker = true
                    } label: {
                        Label("Log Past Workout", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(GymTheme.accent)

                    Button {
                        markRest()
                    } label: {
                        Text("Mark Rest Day")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(16)
        }
        .gymVerticalScroll()
    }

    private var sessionList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                progressPhotoCard
                ForEach(sessions, id: \.id) { session in
                    sessionCard(session)
                }
                Button {
                    showStartPicker = true
                } label: {
                    Label("Log a Workout", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.borderedProminent)
                .tint(GymTheme.accent)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .gymVerticalScroll()
    }

    private func sessionCard(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(session.displayName)
                    .font(.headline)
                Spacer()
                Text(session.status.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GymTheme.sessionMarker(session.status))
            }
            if let duration = session.duration {
                labeled("Duration", DurationFormat.string(from: duration))
            } else if session.status == .inProgress {
                labeled("Started", session.checkedInAt.formatted(date: .omitted, time: .shortened))
                Button {
                    sessionVM.resume(session)
                    navigateToSession = true
                } label: {
                    Label("Resume", systemImage: "play.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(GymTheme.accent)
            }
            if session.totalVolume(in: weightUnit) > 0 {
                labeled(
                    "Volume",
                    String(format: "%.0f %@", session.totalVolume(in: weightUnit), weightUnit.abbreviation)
                )
            } else if session.totalCardioSeconds > 0 {
                labeled("Cardio", CardioFormat.minutesLabel(session.totalCardioSeconds))
            }

            ForEach(session.orderedExercises, id: \.id) { se in
                VStack(alignment: .leading, spacing: 8) {
                    Text(se.exercise?.name ?? "Exercise")
                        .font(.subheadline.weight(.semibold))
                    ForEach(se.orderedSets, id: \.id) { set in
                        Text(SetLogFormat.line(for: set, weightUnit: weightUnit))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(
                                SetLogFormat.line(for: set, weightUnit: weightUnit)
                                    + (set.isWarmup ? ", warm-up" : "")
                                    + (set.isDropset ? ", dropset" : "")
                            )
                    }
                }
                .padding(.top, 8)
            }

            Button(role: .destructive) {
                sessionToDelete = session
            } label: {
                Label("Delete Workout", systemImage: "trash")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var progressPhotoCard: some View {
        progressPhotoBody
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var progressPhotoBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(progressMediaTitle)
                .font(.title3.bold())

            if !dayPhotos.isEmpty && !photosUnlocked {
                Button {
                    unlockPhotos()
                } label: {
                    Label("Show progress media", systemImage: "lock.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                }
                .buttonStyle(.bordered)
                .tint(GymTheme.accent)
                .privacySensitive()
            } else if dayPhotos.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: isDropTargeted ? "photo.badge.plus.fill" : "photo.on.rectangle.angled")
                        .font(.title2)
                        .foregroundStyle(GymTheme.accent)
                        .accessibilityHidden(true)
                    Text("Add a photo or video for this day")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text("Pick from your library, or drop a photo. Media stays on this phone and is left out of backups.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(
                            isDropTargeted ? GymTheme.accent : Color.midGrey,
                            style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: isDropTargeted ? [] : [6, 4])
                        )
                )
                .accessibilityElement(children: .combine)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(dayPhotos, id: \.id) { photo in
                            Button {
                                viewingPhoto = photo
                            } label: {
                                photoThumbnail(photo)
                            }
                            .privacySensitive()
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(photo.isVideo ? "Delete Video" : "Delete Photo", role: .destructive) {
                                    photoPendingDelete = photo
                                }
                            }
                            .accessibilityLabel(photo.isVideo ? "Progress video" : "Progress photo")
                            .accessibilityHint(photo.isVideo ? "Plays the video" : "Shows the photo")
                        }
                    }
                }
            }

            addPhotoButton

            if let photoError {
                Text(photoError)
                    .font(.caption)
                    .foregroundStyle(GymTheme.danger)
            }
        }
        .dropDestination(for: ImportedProgressPhoto.self) { items, _ in
            storeProgressPhotos(items.map(\.data))
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
    }

    private var progressMediaTitle: String {
        let videos = dayPhotos.filter(\.isVideo).count
        let photos = dayPhotos.count - videos
        if dayPhotos.isEmpty { return "Progress Photos & Videos" }
        if videos == 0 { return photos == 1 ? "Progress Photo" : "Progress Photos" }
        if photos == 0 { return videos == 1 ? "Progress Video" : "Progress Videos" }
        return "Progress Photos & Videos"
    }

    @ViewBuilder
    private var addPhotoButton: some View {
        let title = dayPhotos.isEmpty ? "Add Progress Media" : "Add Another"
        let menu = Menu {
            Button {
                presentLibraryPicker(video: false)
            } label: {
                Label("Photo", systemImage: "photo")
            }
            Button {
                presentLibraryPicker(video: true)
            } label: {
                Label("Video", systemImage: "video")
            }
        } label: {
            Label(title, systemImage: "plus.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
        .tint(GymTheme.accent)
        .accessibilityLabel(title)
        .accessibilityHint("Choose a photo or a video")

        if dayPhotos.isEmpty {
            menu.buttonStyle(.borderedProminent)
        } else {
            menu.buttonStyle(.bordered)
        }
    }

    private func photoThumbnail(_ photo: ProgressPhoto) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let image = UIImage(data: photo.imageData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: photo.isVideo ? "video" : "photo")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(GymTheme.cardElevated)
                }
            }
            if photo.isVideo {
                Image(systemName: "play.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Color.black.opacity(0.55))
                    .padding(6)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }

    private func storeProgressPhotos(_ payloads: [Data]) -> Bool {
        let start = calendar.startOfDay(for: date)
        var stored = 0
        for payload in payloads {
            guard let jpeg = ProgressPhotoImage.jpegData(from: payload) else { continue }
            modelContext.insert(ProgressPhoto(capturedOn: start, imageData: jpeg))
            stored += 1
        }
        guard stored > 0 else {
            photoError = "That file isn’t a photo this phone can save."
            return false
        }
        photoError = nil
        guard ModelSave.persist(modelContext) else {
            photoError = ModelSave.failureMessage
            return false
        }
        StoreProtection.protectCurrentStore()
        photosUnlocked = false
        return true
    }

    private func unlockPhotos() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            photosUnlocked = true
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Show your progress photos and videos") { success, _ in
            Task { @MainActor in
                if success {
                    photosUnlocked = true
                } else {
                    photoError = "Unlock this phone to view progress media."
                }
            }
        }
    }

    /// Menu dismissal and the photo library sheet cannot present in the same turn.
    private func presentLibraryPicker(video: Bool) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            libraryPicker = video ? .video : .photo
        }
    }

    private func importPickerItem(_ item: PhotosPickerItem) async {
        let imported = try? await item.loadTransferable(type: ImportedProgressPhoto.self)
        await MainActor.run {
            photoPickerItem = nil
            if let imported {
                _ = storeProgressPhotos([imported.data])
            } else {
                photoError = "That file isn’t a photo this phone can save."
            }
        }
    }

    private func importVideoItem(_ item: PhotosPickerItem) async {
        let imported = try? await item.loadTransferable(type: ImportedProgressVideo.self)
        guard let imported else {
            await MainActor.run {
                videoPickerItem = nil
                photoError = "That file isn’t a video this phone can save."
            }
            return
        }
        let saved = await ProgressVideoStore.save(from: imported.url)
        try? FileManager.default.removeItem(at: imported.url)
        await MainActor.run {
            videoPickerItem = nil
            switch saved {
            case .success(let payload):
                let start = calendar.startOfDay(for: date)
                modelContext.insert(
                    ProgressPhoto(
                        capturedOn: start,
                        imageData: payload.posterJPEG,
                        kind: .video,
                        videoFileName: payload.fileName
                    )
                )
                guard ModelSave.persist(modelContext) else {
                    ProgressVideoStore.delete(fileName: payload.fileName)
                    modelContext.rollback()
                    photoError = ModelSave.failureMessage
                    return
                }
                StoreProtection.protectCurrentStore()
                photosUnlocked = false
                photoError = nil
            case .failure(let error):
                photoError = error.message
            }
        }
    }

    private func deleteProgressMedia(_ photo: ProgressPhoto) {
        ProgressVideoStore.delete(fileName: photo.videoFileName)
        modelContext.delete(photo)
        if !ModelSave.persist(modelContext) {
            modelContext.rollback()
            saveError = ModelSave.failureMessage
        }
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline.monospacedDigit())
        }
    }

    private func markRest() {
        let session = WorkoutSession(
            checkedInAt: date,
            checkedOutAt: date,
            status: .skipped,
            notes: "Rest day"
        )
        modelContext.insert(session)
        guard ModelSave.persist(modelContext) else {
            modelContext.delete(session)
            saveError = ModelSave.failureMessage
            return
        }
        WorkoutDataChange.notify()
        dismiss()
    }

    /// Opens the real logger for this calendar day. The day is not marked complete until a set is logged.
    private func logPast(template: WorkoutTemplate) {
        showStartPicker = false
        let start = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        guard sessionVM.checkIn(
            template: template,
            context: modelContext,
            weightUnit: weightUnit,
            now: start
        ) else {
            saveError = sessionVM.saveError ?? ModelSave.failureMessage
            return
        }
        navigateToSession = true
    }
}

private struct ProgressPhotoViewer: View {
    let photo: ProgressPhoto
    var onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            Group {
                if photo.isVideo {
                    videoBody
                } else {
                    photoBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GymTheme.background.ignoresSafeArea())
            .navigationTitle(photo.isVideo ? "Progress Video" : "Progress Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button("Delete", role: .destructive) { confirmDelete = true }
                }
            }
            .confirmationDialog(
                photo.isVideo ? "Delete this progress video?" : "Delete this progress photo?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button(photo.isVideo ? "Delete Video" : "Delete Photo", role: .destructive) { onDelete() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes it from this day on this phone.")
            }
            .onAppear {
                guard photo.isVideo, let name = photo.videoFileName else { return }
                let url = ProgressVideoStore.fileURL(named: name)
                guard FileManager.default.fileExists(atPath: url.path) else { return }
                player = AVPlayer(url: url)
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
        }
        .privacySensitive()
        .presentationDetents([.large])
        .gymScrollingSheet()
        .preferredColorScheme(.dark)
    }

    private var photoBody: some View {
        ScrollView {
            if let image = UIImage(data: photo.imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .accessibilityLabel("Progress photo")
            } else {
                ContentUnavailableView(
                    "Photo unavailable",
                    systemImage: "photo",
                    description: Text("This photo could not be opened on this phone.")
                )
            }
        }
        .gymVerticalScroll()
    }

    @ViewBuilder
    private var videoBody: some View {
        if let player {
            VideoPlayer(player: player)
                .accessibilityLabel("Progress video")
                .padding(16)
        } else {
            ContentUnavailableView(
                "Video unavailable",
                systemImage: "video.slash",
                description: Text("This video could not be opened on this phone.")
            )
        }
    }
}

#Preview {
    NavigationStack {
        DayDetailView()
    }
    .preferredColorScheme(.dark)
}
