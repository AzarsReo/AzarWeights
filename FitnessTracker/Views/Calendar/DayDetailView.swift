import SwiftUI
import SwiftData
import PhotosUI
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
    private var queriedSessions: [WorkoutSession]
    @Query(sort: \ProgressPhoto.createdAt, order: .forward)
    private var queriedPhotos: [ProgressPhoto]
    private var allSessions: [WorkoutSession] { queriedSessions.filter { AccountScope.shows($0.ownerUID) } }
    private var allPhotos: [ProgressPhoto] { queriedPhotos.filter { AccountScope.shows($0.ownerUID) } }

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
    /// Decoded thumbnails, keyed by photo id, so the day sheet does not re-decode on every redraw.
    @State private var thumbnailCache: [UUID: UIImage] = [:]
    /// Shown as soon as a photo or video is chosen, before the saved media is written.
    @State private var pendingItems: [PendingMediaItem] = []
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
                    AccountSyncService.noteDeleted(session: sessionToDelete)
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

            if dayPhotos.isEmpty && pendingItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: isDropTargeted ? "plus.rectangle.on.rectangle" : "photo.on.rectangle.angled")
                        .font(.title2)
                        .foregroundStyle(GymTheme.accent)
                        .accessibilityHidden(true)
                    Text("Add a photo or video for this day")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text(emptyMediaCopy)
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
                    HStack(spacing: GymLayout.MediaStrip.thumbnailSpacing) {
                        ForEach(dayPhotos, id: \.id) { photo in
                            Button {
                                viewingPhoto = photo
                            } label: {
                                photoThumbnail(photo)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(photo.isVideo ? "Delete Video" : "Delete Photo", role: .destructive) {
                                    photoPendingDelete = photo
                                }
                            }
                            .accessibilityLabel(photo.isVideo ? "Progress video" : "Progress photo")
                            .accessibilityHint(thumbnailHint(for: photo))
                        }
                        ForEach(pendingItems) { item in
                            thumbnailImage(item.image, isVideo: item.isVideo, isSaving: true)
                                .accessibilityLabel(item.isVideo ? "Saving progress video" : "Saving progress photo")
                        }
                    }
                }
            }

            addPhotoButton

            if let photoError {
                Text(photoError)
                    .font(.caption)
                    .foregroundStyle(GymTheme.danger)
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .dropDestination(for: ImportedProgressDrop.self) { items, _ in
            let photos = items.compactMap { item -> Data? in
                if case .photo(let data) = item { return data }
                return nil
            }
            let videos = items.compactMap { item -> URL? in
                if case .video(let url) = item { return url }
                return nil
            }
            Task {
                if !photos.isEmpty { await saveImportedPhotos(photos) }
                if !videos.isEmpty { await saveImportedVideos(videos) }
            }
            return !photos.isEmpty || !videos.isEmpty
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
        .overlay {
            if isDropTargeted && !(dayPhotos.isEmpty && pendingItems.isEmpty) {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(GymTheme.accent, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .onAppear { loadThumbnails() }
        .onChange(of: dayPhotos.map(\.id)) { _, _ in
            loadThumbnails()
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

    private var emptyMediaCopy: String {
        if AccountSession.shared.isSignedIn {
            return "Pick from your library, or drop a photo or video. Photos stay with this account. Videos stay on this phone; a still can appear on your other signed-in phones."
        }
        return "Pick from your library, or drop a photo or video. Media stays on this phone."
    }

    private func thumbnailHint(for photo: ProgressPhoto) -> String {
        guard photo.isVideo else { return "Shows the photo" }
        return videoFileExists(photo) ? "Plays the video" : "Shows the saved still. The movie is on the phone that added it."
    }

    private func videoFileExists(_ photo: ProgressPhoto) -> Bool {
        guard let name = photo.videoFileName, !name.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: ProgressVideoStore.fileURL(named: name).path)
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
        thumbnailImage(
            thumbnailCache[photo.id],
            isVideo: photo.isVideo,
            movieMissing: photo.isVideo && !videoFileExists(photo)
        )
    }

    private func thumbnailImage(
        _ image: UIImage?,
        isVideo: Bool,
        isSaving: Bool = false,
        movieMissing: Bool = false
    ) -> some View {
        let size = GymLayout.MediaStrip.thumbnailSize
        return ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                Image(systemName: isVideo ? "video" : "photo")
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
                    .background(GymTheme.cardElevated)
            }
            if isSaving {
                Color.black.opacity(GymLayout.MediaStrip.savingOverlayOpacity)
                ProgressView()
                    .tint(GymTheme.mediaKindLabel)
                    .accessibilityHidden(true)
            } else if isVideo {
                Image(systemName: movieMissing ? "video.slash.fill" : "play.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Color.black.opacity(0.55))
                    .padding(GymLayout.MediaStrip.playBadgeInset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: movieMissing ? .bottomTrailing : .center)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: GymLayout.MediaStrip.thumbnailCorner))
        .contentShape(RoundedRectangle(cornerRadius: GymLayout.MediaStrip.thumbnailCorner))
        .overlay {
            RoundedRectangle(cornerRadius: GymLayout.MediaStrip.thumbnailCorner)
                .strokeBorder(Color.midGrey, lineWidth: 1)
        }
    }

    private func loadThumbnails() {
        let photos = dayPhotos
        let missing = photos.filter { thumbnailCache[$0.id] == nil }
        guard !missing.isEmpty else { return }
        Task {
            for photo in missing {
                let id = photo.id
                let data = photo.imageData
                let image = await Task.detached(priority: .userInitiated) {
                    ProgressPhotoImage.decodedImage(from: data)
                }.value
                if let image {
                    thumbnailCache[id] = image
                }
            }
        }
    }

    private func saveImportedPhotos(_ payloads: [Data]) async {
        for payload in payloads {
            let pendingID = UUID()
            let preview = await Task.detached(priority: .userInitiated) {
                ProgressPhotoImage.decodedImage(from: payload)
            }.value
            pendingItems.append(PendingMediaItem(id: pendingID, image: preview, isVideo: false))
            let jpeg = await Task.detached(priority: .userInitiated) {
                ProgressPhotoImage.jpegData(from: payload)
            }.value
            pendingItems.removeAll { $0.id == pendingID }
            guard let jpeg else {
                photoError = "That file isn’t a photo this phone can save."
                continue
            }
            let start = calendar.startOfDay(for: date)
            let photo = ProgressPhoto(capturedOn: start, imageData: jpeg)
            modelContext.insert(photo)
            if let image = ProgressPhotoImage.decodedImage(from: jpeg) {
                thumbnailCache[photo.id] = image
            }
            guard ModelSave.persist(modelContext) else {
                photoError = ModelSave.failureMessage
                return
            }
            photoError = nil
            StoreProtection.protectCurrentStore()
        }
    }

    private func saveImportedVideos(_ urls: [URL]) async {
        for url in urls {
            await persistImportedVideo(at: url, removeSource: true)
        }
    }

    /// Copies the movie and poster, showing a saving tile for the whole wait.
    private func persistImportedVideo(at url: URL, removeSource: Bool, pendingID: UUID? = nil) async {
        let id = pendingID ?? UUID()
        if pendingID == nil {
            pendingItems.append(PendingMediaItem(id: id, image: nil, isVideo: true))
        }
        let saved = await ProgressVideoStore.save(from: url)
        if removeSource {
            try? FileManager.default.removeItem(at: url)
        }
        pendingItems.removeAll { $0.id == id }
        switch saved {
        case .success(let payload):
            let start = calendar.startOfDay(for: date)
            let video = ProgressPhoto(
                capturedOn: start,
                imageData: payload.posterJPEG,
                kind: .video,
                videoFileName: payload.fileName
            )
            modelContext.insert(video)
            if let image = ProgressPhotoImage.decodedImage(from: payload.posterJPEG) {
                thumbnailCache[video.id] = image
            }
            guard ModelSave.persist(modelContext) else {
                ProgressVideoStore.delete(fileName: payload.fileName)
                modelContext.rollback()
                photoError = ModelSave.failureMessage
                return
            }
            StoreProtection.protectCurrentStore()
            photoError = nil
        case .failure(let error):
            photoError = error.message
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
        let pendingID = UUID()
        pendingItems.append(PendingMediaItem(id: pendingID, image: nil, isVideo: false))
        let imported = try? await item.loadTransferable(type: ImportedProgressPhoto.self)
        pendingItems.removeAll { $0.id == pendingID }
        photoPickerItem = nil
        if let imported {
            await saveImportedPhotos([imported.data])
        } else {
            photoError = "That file isn’t a photo this phone can save."
        }
    }

    private func importVideoItem(_ item: PhotosPickerItem) async {
        let pendingID = UUID()
        pendingItems.append(PendingMediaItem(id: pendingID, image: nil, isVideo: true))
        videoPickerItem = nil
        let imported = try? await item.loadTransferable(type: ImportedProgressVideo.self)
        guard let imported else {
            pendingItems.removeAll { $0.id == pendingID }
            photoError = "That file isn’t a video this phone can save."
            return
        }
        await persistImportedVideo(at: imported.url, removeSource: true, pendingID: pendingID)
    }

    private func deleteProgressMedia(_ photo: ProgressPhoto) {
        ProgressVideoStore.delete(fileName: photo.videoFileName)
        AccountSyncService.noteDeleted("photos", id: photo.id)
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

/// In-flight photo or video, shown on the day strip until the save finishes.
private struct PendingMediaItem: Identifiable {
    let id: UUID
    var image: UIImage?
    var isVideo: Bool
}

/// Framed keepsake for a progress photo or video opened from the calendar day sheet.
private struct ProgressPhotoViewer: View {
    let photo: ProgressPhoto
    var onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var confirmDelete = false
    @State private var player: AVPlayer?
    @State private var image: UIImage?
    @State private var didDecodeImage = false

    private var pageInset: CGFloat {
        horizontalSizeClass == .regular
            ? GymLayout.MediaViewer.pageInsetRegular
            : GymLayout.MediaViewer.pageInsetCompact
    }

    private var kindLabel: String {
        if photo.isVideo && !movieIsOnThisPhone { return "Video still" }
        return photo.isVideo ? "Video" : "Photo"
    }

    private var movieIsOnThisPhone: Bool {
        guard photo.isVideo, let name = photo.videoFileName, !name.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: ProgressVideoStore.fileURL(named: name).path)
    }

    var body: some View {
        NavigationStack {
            framedStage
                .padding(.horizontal, pageInset)
                .padding(.vertical, GymLayout.MediaViewer.stagePadding)
                .frame(maxWidth: GymLayout.MediaViewer.maxContentWidth)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(GymTheme.background.ignoresSafeArea())
                .navigationTitle(photo.isVideo ? "Progress Video" : "Progress Photo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .frame(
                                minWidth: GymLayout.MediaViewer.controlMinSize,
                                minHeight: GymLayout.MediaViewer.controlMinSize
                            )
                    }
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Delete", role: .destructive) { confirmDelete = true }
                            .frame(
                                minWidth: GymLayout.MediaViewer.controlMinSize,
                                minHeight: GymLayout.MediaViewer.controlMinSize
                            )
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
                    if photo.isVideo, movieIsOnThisPhone {
                        player = AVPlayer(url: ProgressVideoStore.fileURL(named: photo.videoFileName ?? ""))
                    } else {
                        let data = photo.imageData
                        Task {
                            image = await Task.detached(priority: .userInitiated) {
                                ProgressPhotoImage.decodedImage(from: data)
                            }.value
                            didDecodeImage = true
                        }
                    }
                }
                .onDisappear {
                    player?.pause()
                    player = nil
                }
        }
        .presentationDetents([.large])
        .gymScrollingSheet()
        .preferredColorScheme(.dark)
    }

    /// Dark ground recedes; the elevated mat holds the media and its caption as one region.
    private var framedStage: some View {
        VStack(alignment: .leading, spacing: GymLayout.MediaViewer.captionSpacing) {
            mediaWell
            caption
        }
        .padding(.horizontal, GymLayout.MediaViewer.framePadding)
        .padding(.top, GymLayout.MediaViewer.framePadding)
        .padding(.bottom, GymLayout.MediaViewer.captionBottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            GymTheme.mediaFrameFill,
            in: RoundedRectangle(cornerRadius: GymLayout.MediaViewer.frameCornerRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: GymLayout.MediaViewer.frameCornerRadius, style: .continuous)
                .strokeBorder(GymTheme.mediaFrameBorder, lineWidth: GymLayout.MediaViewer.borderWidth)
        }
        .emphasizeOnAppear()
    }

    private var mediaWell: some View {
        ZStack {
            GymTheme.mediaWell
            mediaContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: GymLayout.MediaViewer.wellCornerRadius, style: .continuous))
    }

    @ViewBuilder
    private var mediaContent: some View {
        if photo.isVideo {
            videoBody
        } else {
            photoBody
        }
    }

    @ViewBuilder
    private var photoBody: some View {
        if let image {
            ZoomableProgressPhoto(image: image)
        } else if !didDecodeImage {
            ProgressView()
                .tint(GymTheme.mediaKindLabel)
                .accessibilityLabel("Loading progress photo")
        } else {
            ContentUnavailableView(
                "Photo unavailable",
                systemImage: "photo",
                description: Text("This photo could not be opened on this phone.")
            )
        }
    }

    @ViewBuilder
    private var videoBody: some View {
        if let player {
            VideoPlayer(player: player)
                .accessibilityLabel("Progress video")
        } else if let image {
            ZoomableProgressPhoto(image: image, accessibilityName: "Progress video still")
        } else if !didDecodeImage {
            ProgressView()
                .tint(GymTheme.mediaKindLabel)
                .accessibilityLabel("Loading progress video still")
        } else {
            ContentUnavailableView(
                "Video unavailable",
                systemImage: "video.slash",
                description: Text("This video could not be opened on this phone.")
            )
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: GymLayout.MediaViewer.captionSpacing) {
            Text(kindLabel)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GymTheme.mediaKindLabel)
            Text(photo.capturedOn.formatted(date: .abbreviated, time: .omitted))
                .font(.caption)
                .foregroundStyle(GymTheme.mediaCaption)
            if photo.isVideo && !movieIsOnThisPhone {
                Text("The movie stays on the phone that saved it.")
                    .font(.caption)
                    .foregroundStyle(GymTheme.mediaCaption)
            }
        }
        .padding(.horizontal, GymLayout.MediaViewer.captionInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(captionAccessibilityLabel)
    }

    private var captionAccessibilityLabel: String {
        var parts = [kindLabel, photo.capturedOn.formatted(date: .long, time: .omitted)]
        if photo.isVideo && !movieIsOnThisPhone {
            parts.append("The movie stays on the phone that saved it.")
        }
        return parts.joined(separator: ", ")
    }
}

/// Pinch, pan, and double-tap zoom for an opened progress photo. Close and Delete stay in the toolbar.
private struct ZoomableProgressPhoto: View {
    let image: UIImage
    var accessibilityName: String = "Progress photo"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: CGFloat = GymLayout.MediaViewer.zoomMin
    @State private var offset: CGSize = .zero
    @State private var wellSize: CGSize = .zero
    @GestureState private var pinchDelta: CGFloat = 1
    @GestureState private var dragDelta: CGSize = .zero

    private var isZoomed: Bool { scale > GymLayout.MediaViewer.zoomMin }

    private var displayedScale: CGFloat {
        clampedScale(scale * pinchDelta)
    }

    private var displayedOffset: CGSize {
        clampedOffset(
            CGSize(width: offset.width + dragDelta.width, height: offset.height + dragDelta.height),
            scale: displayedScale
        )
    }

    var body: some View {
        GeometryReader { geo in
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(displayedScale)
                .offset(displayedOffset)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
                .contentShape(Rectangle())
                .gesture(pinch)
                .simultaneousGesture(pan, including: isZoomed ? .all : .none)
                .onTapGesture(count: 2, perform: toggleZoom)
                .onAppear { wellSize = geo.size }
                .onChange(of: geo.size) { _, size in
                    wellSize = size
                    offset = clampedOffset(offset, scale: scale)
                }
        }
        .accessibilityLabel(accessibilityName)
        .accessibilityHint(isZoomed
            ? "Pinch or double tap to zoom. Move actions pan the photo. Close and Delete stay at the top."
            : "Pinch or double tap to zoom. Close and Delete stay at the top.")
        .accessibilityValue(isZoomed ? "Zoomed in" : "Full photo")
        .accessibilityAdjustableAction(adjustZoom)
        .accessibilityAction(named: "Move left") { nudgePan(dx: GymLayout.MediaViewer.panStep, dy: 0) }
        .accessibilityAction(named: "Move right") { nudgePan(dx: -GymLayout.MediaViewer.panStep, dy: 0) }
        .accessibilityAction(named: "Move up") { nudgePan(dx: 0, dy: GymLayout.MediaViewer.panStep) }
        .accessibilityAction(named: "Move down") { nudgePan(dx: 0, dy: -GymLayout.MediaViewer.panStep) }
    }

    private var pinch: some Gesture {
        MagnificationGesture()
            .updating($pinchDelta) { value, state, _ in
                state = value
            }
            .onEnded { value in
                scale = clampedScale(scale * value)
                if scale <= GymLayout.MediaViewer.zoomMin {
                    resetZoom(animated: !reduceMotion)
                } else {
                    offset = clampedOffset(offset, scale: scale)
                }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .updating($dragDelta) { value, state, _ in
                guard scale > GymLayout.MediaViewer.zoomMin else { return }
                state = value.translation
            }
            .onEnded { value in
                guard scale > GymLayout.MediaViewer.zoomMin else { return }
                offset = clampedOffset(
                    CGSize(
                        width: offset.width + value.translation.width,
                        height: offset.height + value.translation.height
                    ),
                    scale: scale
                )
            }
    }

    private func nudgePan(dx: CGFloat, dy: CGFloat) {
        guard isZoomed else { return }
        offset = clampedOffset(
            CGSize(width: offset.width + dx, height: offset.height + dy),
            scale: scale
        )
    }

    private func toggleZoom() {
        if scale > GymLayout.MediaViewer.zoomMin {
            resetZoom(animated: !reduceMotion)
        } else {
            applyZoom(GymLayout.MediaViewer.zoomDoubleTap, animated: !reduceMotion)
        }
    }

    private func adjustZoom(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment:
            applyZoom(scale + GymLayout.MediaViewer.zoomStep, animated: !reduceMotion)
        case .decrement:
            let next = scale - GymLayout.MediaViewer.zoomStep
            if next <= GymLayout.MediaViewer.zoomMin {
                resetZoom(animated: !reduceMotion)
            } else {
                applyZoom(next, animated: !reduceMotion)
            }
        @unknown default:
            break
        }
    }

    private func applyZoom(_ next: CGFloat, animated: Bool) {
        let clamped = clampedScale(next)
        if animated {
            withAnimation(GymMotion.entrance) {
                scale = clamped
                offset = clampedOffset(offset, scale: clamped)
            }
        } else {
            scale = clamped
            offset = clampedOffset(offset, scale: clamped)
        }
    }

    private func resetZoom(animated: Bool) {
        if animated {
            withAnimation(GymMotion.entrance) {
                scale = GymLayout.MediaViewer.zoomMin
                offset = .zero
            }
        } else {
            scale = GymLayout.MediaViewer.zoomMin
            offset = .zero
        }
    }

    private func clampedScale(_ value: CGFloat) -> CGFloat {
        min(GymLayout.MediaViewer.zoomMax, max(GymLayout.MediaViewer.zoomMin, value))
    }

    /// Keeps the scaled photo covering the well so pan cannot drag it off-screen.
    private func clampedOffset(_ proposed: CGSize, scale: CGFloat) -> CGSize {
        guard wellSize.width > 0, wellSize.height > 0, scale > GymLayout.MediaViewer.zoomMin else {
            return .zero
        }
        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let fit = min(wellSize.width / imageSize.width, wellSize.height / imageSize.height)
        let fitted = CGSize(width: imageSize.width * fit, height: imageSize.height * fit)
        let scaled = CGSize(width: fitted.width * scale, height: fitted.height * scale)
        let maxX = max(0, (scaled.width - wellSize.width) / 2)
        let maxY = max(0, (scaled.height - wellSize.height) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, proposed.width)),
            height: min(maxY, max(-maxY, proposed.height))
        )
    }
}

#Preview("Day sheet") {
    NavigationStack {
        DayDetailView()
    }
    .preferredColorScheme(.dark)
}

#Preview("Day sheet · iPad") {
    NavigationStack {
        DayDetailView()
    }
    .preferredColorScheme(.dark)
    .environment(\.horizontalSizeClass, .regular)
}
