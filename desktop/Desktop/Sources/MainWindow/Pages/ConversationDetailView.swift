import SwiftUI

/// Full detail view for a single conversation — the redesign "receipt" layout.
///
/// Structure (brief Screen 2):
///   • Header (glass chrome) — title + timestamp, status, inline actions.
///   • "What omi captured" (solid) — the transcript, lightly styled as
///     speaker-labelled lines, NOT chat bubbles.
///   • "What omi pulled from it" (solid) — extracted tasks + events as rows,
///     each carrying a `StatusTag` and a `SourceChip` / `ConfidenceBadge`.
///   • `AskComposer` pinned at the bottom (glass chrome), scoped to this
///     conversation.
///
/// Header / composer ride on glass chrome; the dense transcript and extracted
/// rows stay on solid surfaces for legibility.
struct ConversationDetailView: View {
    let conversation: ServerConversation
    let onBack: () -> Void
    var folders: [Folder] = []
    var onMoveToFolder: ((String, String?) async -> Void)?
    var onDelete: (() -> Void)?
    var onTitleUpdated: ((String) -> Void)?

    // People (speaker naming)
    var people: [Person] = []
    var onFetchPeople: (() async -> Void)?
    var onCreatePerson: ((String) async -> Person?)?
    var onAssignSpeaker: ((String, [String], String?, Bool) async -> Bool)?

    /// Optional hook for the scoped ask composer. When nil, the composer falls
    /// back to navigating to the Dashboard chat with the question prefilled.
    var onAsk: ((String) -> Void)?

    @StateObject private var appProvider = AppProvider()
    @State private var showAppSelector = false
    @State private var isReprocessing = false
    @State private var selectedAppForReprocess: OmiApp?

    // Entry animation
    @State private var hasAppeared = false

    // Full conversation loaded from API (with transcript segments)
    @State private var loadedConversation: ServerConversation?
    @State private var isLoadingConversation = false

    // Action states
    @State private var showDeleteConfirmation = false
    @State private var showEditDialog = false
    @State private var editedTitle = ""
    @State private var isUpdatingTitle = false
    @State private var isCopyingLink = false
    @State private var isDeleting = false

    // Speaker naming state
    @State private var selectedSegmentForNaming: TranscriptSegment? = nil

    static func assignmentMetadata(
        for segmentIndices: [Int],
        in segments: [TranscriptSegment]
    ) -> (targets: [String], backendIds: [String], fallbackOrders: [Int]) {
        let validIndices = segmentIndices.filter { segments.indices.contains($0) }
        let targets = validIndices.map { index in
            segments[index].backendId ?? "#index:\(index)"
        }
        let backendIds = validIndices.compactMap { index in
            segments[index].backendId
        }
        let fallbackOrders = validIndices.filter { index in
            segments[index].backendId == nil
        }
        return (targets, backendIds, fallbackOrders)
    }

    /// The conversation to display - use loaded version if available, otherwise use prop
    private var displayConversation: ServerConversation {
        loadedConversation ?? conversation
    }

    /// The date to display (prefer startedAt, fall back to createdAt)
    private var displayDate: Date {
        displayConversation.startedAt ?? displayConversation.createdAt
    }

    // Static date formatters — creating DateFormatter is expensive, avoid per-render allocation
    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        return f
    }()
    private static let timeOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    /// Format time range for the header subtitle
    /// (e.g., "Jan 15, 2025 · 2:30 PM – 3:15 PM")
    private var formattedTimeRange: String {
        let dateStr = Self.shortDateFormatter.string(from: displayDate)
        let startStr = Self.timeOnlyFormatter.string(from: displayDate)

        if let finishedAt = displayConversation.finishedAt {
            let endStr = Self.timeOnlyFormatter.string(from: finishedAt)
            return "\(dateStr) · \(startStr) – \(endStr)"
        }
        return "\(dateStr) · \(startStr)"
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            headerView

            ScrollView {
                VStack(alignment: .leading, spacing: OmiSpace.lg) {
                    // Summary / overview (the conversation's gist) stays at the
                    // top — it's the human-readable lead before the receipt.
                    if !displayConversation.overview.isEmpty {
                        overviewSection
                    }

                    metadataSection

                    capturedSection
                    pulledSection

                    // App insights stay below the receipt — they're secondary.
                    if !displayConversation.appsResults.isEmpty {
                        appResultsSection
                    }
                    suggestedAppsSection
                }
                .padding(OmiSpace.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            askComposer
        }
        .background(OmiColors.backgroundPrimary)
        .opacity(hasAppeared ? 1 : 0)
        .offset(y: hasAppeared ? 0 : 20)
        .onAppear {
            withAnimation(.easeOut(duration: 0.5)) {
                hasAppeared = true
            }
        }
        .task {
            await appProvider.fetchApps()
            await onFetchPeople?()
            AnalyticsManager.shared.conversationDetailOpened(conversationId: conversation.id)
            await loadSegmentsIfNeeded()
        }
        .dismissableSheet(isPresented: $showAppSelector) {
            AppSelectorSheet(
                apps: appProvider.apps.filter { $0.capabilities.contains("memories") },
                isLoading: isReprocessing,
                onSelect: { app in
                    selectedAppForReprocess = app
                    Task {
                        await reprocessWithApp(app)
                    }
                },
                onDismiss: { showAppSelector = false }
            )
            .frame(width: 400, height: 500)
        }
        .dismissableSheet(item: $selectedSegmentForNaming) { segment in
            NameSpeakerSheet(
                segment: segment,
                allSegments: displayConversation.transcriptSegments,
                people: people,
                onSave: { personId, isUser, segmentIndices in
                    Task {
                        let assignment = Self.assignmentMetadata(
                            for: segmentIndices,
                            in: displayConversation.transcriptSegments
                        )
                        let success = await onAssignSpeaker?(
                            conversation.id,
                            assignment.targets,
                            personId,
                            isUser
                        ) ?? false
                        if success {
                            await persistSpeakerAssignment(
                                conversationId: conversation.id,
                                backendSegmentIds: assignment.backendIds,
                                fallbackSegmentOrders: assignment.fallbackOrders,
                                isUser: isUser,
                                personId: personId
                            )
                            await updateDisplayedConversation(segmentIndices: segmentIndices, isUser: isUser, personId: personId)
                        }
                        selectedSegmentForNaming = nil
                    }
                },
                onCreatePerson: { name in
                    await onCreatePerson?(name)
                },
                onDismiss: {
                    selectedSegmentForNaming = nil
                }
            )
        }
    }

    // MARK: - Segment loading

    private func loadSegmentsIfNeeded() async {
        // Load segments from local database if not already present. Segments are
        // stored locally but not loaded with the list view for performance.
        guard conversation.transcriptSegments.isEmpty else { return }
        isLoadingConversation = true
        defer { isLoadingConversation = false }
        do {
            // First try local database (faster, works offline)
            if let session = try await TranscriptionStorage.shared.getSessionByBackendId(conversation.id) {
                let segmentRecords = try await TranscriptionStorage.shared.getSegments(sessionId: session.id!)
                if !segmentRecords.isEmpty {
                    let segments = segmentRecords.map { $0.toTranscriptSegment() }
                    var updatedConversation = conversation
                    updatedConversation.transcriptSegments = segments
                    loadedConversation = updatedConversation
                    log("ConversationDetail: Loaded \(segments.count) segments from local database")
                    return
                }
            }
            // No local segments, fetch from API
            let fullConversation = try await APIClient.shared.getConversation(id: conversation.id)
            loadedConversation = fullConversation
            log("ConversationDetail: Loaded \(fullConversation.transcriptSegments.count) segments from API")
        } catch {
            logError("ConversationDetail: Failed to load conversation segments", error: error)
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: OmiSpace.sm) {
            // Back button
            Button(action: onBack) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .scaledFont(size: 14, weight: .medium)
                    Text("Back")
                        .scaledFont(size: 14, weight: .medium)
                }
                .foregroundColor(OmiColors.purplePrimary)
            }
            .buttonStyle(.plain)

            // Emoji
            Text(displayConversation.structured.emoji.isEmpty ? "\u{1F4AC}" : displayConversation.structured.emoji)
                .scaledFont(size: 28)

            // Title + timestamp subtitle
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: OmiSpace.xs) {
                    Text(displayConversation.title)
                        .scaledFont(size: 18, weight: .semibold)
                        .foregroundColor(OmiColors.textPrimary)
                        .lineLimit(1)

                    // Edit title button (inline with title)
                    Button(action: {
                        editedTitle = displayConversation.title
                        showEditDialog = true
                    }) {
                        Image(systemName: "pencil")
                            .scaledFont(size: 14)
                            .foregroundColor(OmiColors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Edit title")
                }

                Text(formattedTimeRange)
                    .scaledFont(size: 12)
                    .foregroundColor(OmiColors.textTertiary)
            }

            Spacer()

            // Status badge
            if displayConversation.status != .completed {
                statusBadge
            }

            // Inline action buttons
            inlineActionButtons
        }
        .padding(.horizontal, OmiSpace.lg)
        .padding(.vertical, OmiSpace.md)
        .omiGlass(.chrome, radius: 0)
        .overlay(
            Rectangle().fill(OmiColors.border.opacity(0.4)).frame(height: 1),
            alignment: .bottom
        )
        .alert("Edit Conversation Title", isPresented: $showEditDialog) {
            TextField("Title", text: $editedTitle)
            Button("Cancel", role: .cancel) { }
            Button("Save") {
                Task { await updateTitle() }
            }
            .disabled(editedTitle.isEmpty || isUpdatingTitle)
        } message: {
            Text("Enter a new title for this conversation")
        }
        .alert("Delete Conversation", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                Task { await deleteConversation() }
            }
        } message: {
            Text("Are you sure you want to delete this conversation? This action cannot be undone.")
        }
    }

    // MARK: - Inline Action Buttons

    private var inlineActionButtons: some View {
        HStack(spacing: OmiSpace.xs) {
            // Copy link button
            Button(action: { Task { await copyLink() } }) {
                actionGlyph(isCopyingLink ? "arrow.triangle.2.circlepath" : "link", tint: OmiColors.textSecondary)
            }
            .buttonStyle(.plain)
            .disabled(isCopyingLink)
            .help("Copy link")

            // Copy transcript button
            Button(action: copyTranscript) {
                actionGlyph("doc.on.doc", tint: OmiColors.textSecondary)
            }
            .buttonStyle(.plain)
            .help("Copy transcript")

            // Move to folder button (menu)
            if !folders.isEmpty {
                Menu {
                    if displayConversation.folderId != nil {
                        Button(action: {
                            Task { await onMoveToFolder?(conversation.id, nil) }
                        }) {
                            Label("Remove from Folder", systemImage: "folder.badge.minus")
                        }
                        Divider()
                    }

                    ForEach(folders) { folder in
                        Button(action: {
                            Task { await onMoveToFolder?(conversation.id, folder.id) }
                        }) {
                            HStack {
                                Text(folder.name)
                                if displayConversation.folderId == folder.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        .disabled(displayConversation.folderId == folder.id)
                    }
                } label: {
                    actionGlyph(
                        displayConversation.folderId != nil ? "folder.fill" : "folder",
                        tint: displayConversation.folderId != nil ? OmiColors.purplePrimary : OmiColors.textSecondary
                    )
                }
                .menuStyle(.borderlessButton)
                .frame(width: 28)
                .help("Move to folder")
            }

            // Delete button
            Button(action: { showDeleteConfirmation = true }) {
                actionGlyph("trash", tint: OmiColors.error)
            }
            .buttonStyle(.plain)
            .help("Delete conversation")
        }
    }

    private func actionGlyph(_ systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .scaledFont(size: 14)
            .foregroundColor(tint)
            .frame(width: 28, height: 28)
            .background(Circle().fill(OmiColors.backgroundTertiary))
    }

    private var statusBadge: some View {
        Text(displayConversation.status.rawValue.replacingOccurrences(of: "_", with: " ").capitalized)
            .scaledFont(size: 11, weight: .medium)
            .foregroundColor(statusColor)
            .padding(.horizontal, OmiSpace.xs)
            .padding(.vertical, OmiSpace.xxs)
            .background(Capsule().fill(statusColor.opacity(0.2)))
    }

    private var statusColor: Color {
        switch displayConversation.status {
        case .completed: return OmiColors.success
        case .processing, .merging: return OmiColors.info
        case .inProgress: return OmiColors.warning
        case .failed: return OmiColors.error
        }
    }

    // MARK: - Overview Section

    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: OmiSpace.xs) {
            sectionLabel(icon: "star.fill", title: "Summary", tint: OmiColors.amber)

            SelectableMarkdown(text: displayConversation.overview, sender: .ai)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(OmiSpace.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OmiChrome.sectionRadius)
                        .fill(OmiColors.backgroundSecondary)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: OmiChrome.sectionRadius)
                        .strokeBorder(OmiColors.border.opacity(0.3), lineWidth: 1)
                )
        }
    }

    // MARK: - Metadata Section

    private var metadataSection: some View {
        FlowLayout(spacing: OmiSpace.xs) {
            SourceChip(source: sourceRawValue)
            metadataChip(icon: "hourglass", text: displayConversation.formattedDuration)
            if !displayConversation.structured.category.isEmpty && displayConversation.structured.category != "other" {
                metadataChip(icon: "tag", text: displayConversation.structured.category.capitalized)
            }
        }
    }

    /// Raw source string forwarded to `SourceChip`, which normalizes it.
    private var sourceRawValue: String? {
        displayConversation.source?.rawValue
    }

    private func metadataChip(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .scaledFont(size: 11)
                .foregroundColor(OmiColors.textTertiary)

            Text(text)
                .scaledFont(size: 12)
                .foregroundColor(OmiColors.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(OmiColors.backgroundTertiary))
    }

    // MARK: - "What omi captured" (transcript)

    @ViewBuilder
    private var capturedSection: some View {
        VStack(alignment: .leading, spacing: OmiSpace.sm) {
            HStack(spacing: OmiSpace.xs) {
                sectionLabel(icon: "text.quote", title: "What omi captured")
                Spacer()
                if !displayConversation.transcriptSegments.isEmpty {
                    countPill(displayConversation.transcriptSegments.count)
                    Button(action: copyTranscript) {
                        Image(systemName: "doc.on.doc")
                            .scaledFont(size: 12)
                            .foregroundColor(OmiColors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Copy transcript")
                }
            }

            if isLoadingConversation {
                placeholderCard(icon: nil, text: "Loading transcript…", showsSpinner: true)
            } else if displayConversation.transcriptSegments.isEmpty {
                placeholderCard(icon: "text.quote", text: "No transcript captured for this conversation.", showsSpinner: false)
            } else {
                let peopleDict = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(displayConversation.transcriptSegments.enumerated()), id: \.element.id) { index, segment in
                        TranscriptLineRow(
                            segment: segment,
                            personName: segment.personId.flatMap { peopleDict[$0]?.name },
                            onSpeakerTapped: segment.isUser ? nil : {
                                selectedSegmentForNaming = segment
                            }
                        )
                        if index < displayConversation.transcriptSegments.count - 1 {
                            Divider()
                                .overlay(OmiColors.border.opacity(0.25))
                        }
                    }
                }
                .padding(OmiSpace.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OmiChrome.sectionRadius)
                        .fill(OmiColors.backgroundSecondary)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: OmiChrome.sectionRadius)
                        .strokeBorder(OmiColors.border.opacity(0.3), lineWidth: 1)
                )
            }
        }
    }

    private func placeholderCard(icon: String?, text: String, showsSpinner: Bool) -> some View {
        HStack(spacing: OmiSpace.sm) {
            if showsSpinner {
                ProgressView().scaleEffect(0.7)
            } else if let icon = icon {
                Image(systemName: icon)
                    .scaledFont(size: 20)
                    .foregroundColor(OmiColors.textTertiary.opacity(0.6))
            }
            Text(text)
                .scaledFont(size: 13)
                .foregroundColor(OmiColors.textTertiary)
            Spacer()
        }
        .padding(OmiSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OmiChrome.sectionRadius)
                .fill(OmiColors.backgroundSecondary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: OmiChrome.sectionRadius)
                .strokeBorder(OmiColors.border.opacity(0.3), lineWidth: 1)
        )
    }

    // MARK: - "What omi pulled from it" (extracted tasks + events)

    @ViewBuilder
    private var pulledSection: some View {
        let actionItems = displayConversation.structured.actionItems.filter { !$0.deleted }
        let events = displayConversation.structured.events
        let total = actionItems.count + events.count

        VStack(alignment: .leading, spacing: OmiSpace.sm) {
            HStack(spacing: OmiSpace.xs) {
                sectionLabel(icon: "sparkles", title: "What omi pulled from it")
                Spacer()
                if total > 0 {
                    countPill(total)
                }
            }

            if total == 0 {
                placeholderCard(
                    icon: "sparkles",
                    text: "Nothing extracted yet — omi pulls tasks and events as it processes.",
                    showsSpinner: false
                )
            } else {
                VStack(spacing: OmiSpace.xs) {
                    ForEach(actionItems) { item in
                        ExtractedRow(
                            icon: "checklist",
                            text: item.description,
                            status: item.completed ? .done : .open,
                            source: sourceRawValue,
                            isStruckThrough: item.completed
                        )
                    }
                    ForEach(events) { event in
                        ExtractedRow(
                            icon: "calendar",
                            text: event.title,
                            subtitle: eventSubtitle(event),
                            status: event.created ? .done : .open,
                            statusLabelOverride: event.created ? "Added" : "Suggested",
                            source: sourceRawValue,
                            isStruckThrough: false
                        )
                    }
                }
            }
        }
    }

    private static let eventDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d · h:mm a"
        return f
    }()

    private func eventSubtitle(_ event: Event) -> String? {
        var parts: [String] = [Self.eventDateFormatter.string(from: event.startsAt)]
        if event.duration > 0 {
            parts.append("\(event.duration) min")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Section helpers

    private func sectionLabel(icon: String, title: String, tint: Color? = nil) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .scaledFont(size: 13)
                .foregroundColor(tint ?? OmiColors.textSecondary)
            Text(title)
                .scaledFont(size: 14, weight: .semibold)
                .foregroundColor(OmiColors.textSecondary)
        }
    }

    private func countPill(_ count: Int) -> some View {
        Text("\(count)")
            .scaledFont(size: 11, weight: .medium)
            .foregroundColor(OmiColors.purplePrimary)
            .padding(.horizontal, OmiSpace.xs)
            .padding(.vertical, 2)
            .background(Capsule().fill(OmiColors.purplePrimary.opacity(0.15)))
    }

    // MARK: - Ask Composer (scoped to this conversation)

    private var askComposer: some View {
        AskComposer(
            placeholder: "Ask about this conversation…",
            scope: displayConversation.title
        ) { question in
            handleAsk(question)
        }
        .padding(.horizontal, OmiSpace.lg)
        .padding(.vertical, OmiSpace.sm)
        .background(
            // Hairline above the composer so it reads as pinned chrome.
            OmiColors.border.opacity(0.4)
                .frame(height: 1),
            alignment: .top
        )
    }

    private func handleAsk(_ question: String) {
        if let onAsk = onAsk {
            onAsk(question)
            return
        }
        // TODO(conversation-scoped-ask): there is no conversation-scoped chat path
        // yet — the Dashboard chat is global. Until that lands, forward the
        // question (prefixed with the conversation title for context) to the
        // Dashboard chat so it isn't dropped. Replace with a true scoped ask once
        // ChatProvider accepts a conversation filter.
        let scoped = "Regarding \"\(displayConversation.title)\": \(question)"
        NotificationCenter.default.post(
            name: .navigateToChat,
            object: nil,
            userInfo: ["prefill": scoped, "conversationId": conversation.id]
        )
    }

    // MARK: - App Results Section

    private var appResultsSection: some View {
        VStack(alignment: .leading, spacing: OmiSpace.sm) {
            HStack {
                sectionLabel(icon: "wand.and.stars", title: "App Insights")
                Spacer()
                Button(action: { showAppSelector = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .scaledFont(size: 11)
                        Text("Reprocess")
                            .scaledFont(size: 12)
                    }
                    .foregroundColor(OmiColors.purplePrimary)
                }
                .buttonStyle(.plain)
                .disabled(isReprocessing)
            }

            ForEach(displayConversation.appsResults) { result in
                AppResultCard(
                    result: result,
                    app: appProvider.apps.first { $0.id == result.appId }
                )
            }
        }
    }

    // MARK: - Suggested Apps Section

    private var suggestedAppsSection: some View {
        VStack(alignment: .leading, spacing: OmiSpace.sm) {
            sectionLabel(icon: "square.grid.2x2", title: "Try with Apps")

            let memoryApps = appProvider.apps.filter {
                $0.capabilities.contains("memories") &&
                !displayConversation.appsResults.contains(where: { $0.appId == $0.id })
            }.prefix(4)

            if memoryApps.isEmpty && !appProvider.isLoading {
                Text("Enable apps with memory capability to get additional insights")
                    .scaledFont(size: 13)
                    .foregroundColor(OmiColors.textTertiary)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: OmiChrome.controlRadius)
                            .fill(OmiColors.backgroundSecondary)
                    )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: OmiSpace.sm) {
                        ForEach(Array(memoryApps)) { app in
                            SuggestedAppCard(
                                app: app,
                                isLoading: selectedAppForReprocess?.id == app.id && isReprocessing,
                                onTap: {
                                    selectedAppForReprocess = app
                                    Task {
                                        await reprocessWithApp(app)
                                    }
                                }
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func copyTranscript() {
        let peopleDict = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        let transcript: String = displayConversation.transcriptSegments.map { segment -> String in
            let speakerName: String
            if segment.isUser {
                speakerName = "You"
            } else if let personId = segment.personId, let person = peopleDict[personId] {
                speakerName = person.name
            } else {
                speakerName = "Speaker \(segment.speaker ?? "Unknown")"
            }
            return "[\(speakerName)]: \(segment.text)"
        }.joined(separator: "\n\n")

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(transcript, forType: .string)
    }

    private func copyLink() async {
        isCopyingLink = true
        defer { isCopyingLink = false }

        do {
            let shareableUrl = try await APIClient.shared.getConversationShareLink(id: conversation.id)
            await MainActor.run {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(shareableUrl, forType: .string)
            }
            AnalyticsManager.shared.shareAction(category: "conversation", properties: ["conversation_id": conversation.id])
        } catch {
            logError("Failed to get share link", error: error)
        }
    }

    private func updateTitle() async {
        guard !editedTitle.isEmpty else { return }
        isUpdatingTitle = true
        defer { isUpdatingTitle = false }

        do {
            try await APIClient.shared.updateConversationTitle(id: conversation.id, title: editedTitle)
            onTitleUpdated?(editedTitle)
        } catch {
            logError("Failed to update title", error: error)
        }
    }

    private func deleteConversation() async {
        isDeleting = true
        defer { isDeleting = false }

        do {
            try await APIClient.shared.deleteConversation(id: conversation.id)
            await MainActor.run {
                onDelete?()
                onBack()
            }
        } catch {
            logError("Failed to delete conversation", error: error)
        }
    }

    private func reprocessWithApp(_ app: OmiApp) async {
        isReprocessing = true
        defer {
            isReprocessing = false
            selectedAppForReprocess = nil
            showAppSelector = false
        }

        AnalyticsManager.shared.conversationReprocessed(conversationId: conversation.id, appId: app.id)

        do {
            try await APIClient.shared.reprocessConversation(
                conversationId: conversation.id,
                appId: app.id
            )
        } catch {
            logError("Failed to reprocess conversation", error: error)
        }
    }

    // MARK: - Speaker assignment persistence

    @MainActor
    private func updateDisplayedConversation(segmentIndices: [Int], isUser: Bool, personId: String?) {
        var updatedConversation = displayConversation
        for index in segmentIndices where updatedConversation.transcriptSegments.indices.contains(index) {
            let oldSegment = updatedConversation.transcriptSegments[index]
            updatedConversation.transcriptSegments[index] = TranscriptSegment(
                id: oldSegment.id,
                backendId: oldSegment.backendId,
                text: oldSegment.text,
                speaker: oldSegment.speaker,
                isUser: isUser,
                personId: isUser ? nil : personId,
                start: oldSegment.start,
                end: oldSegment.end,
                translations: oldSegment.translations
            )
        }
        loadedConversation = updatedConversation
    }

    private func persistSpeakerAssignment(
        conversationId: String,
        backendSegmentIds: [String],
        fallbackSegmentOrders: [Int],
        isUser: Bool,
        personId: String?
    ) async {
        do {
            try await TranscriptionStorage.shared.updateSpeakerAssignmentByBackendId(
                conversationId,
                segmentIds: backendSegmentIds,
                fallbackSegmentOrders: fallbackSegmentOrders,
                isUser: isUser,
                personId: isUser ? nil : personId
            )
        } catch {
            logError("ConversationDetail: Failed to persist speaker assignment locally", error: error)
        }
    }
}

// MARK: - Transcript Line Row

/// A lightly-styled transcript line — speaker label + text on a solid surface.
/// Deliberately NOT a chat bubble: the detail is a "receipt", so the transcript
/// reads as a document, not a messaging thread.
private struct TranscriptLineRow: View {
    let segment: TranscriptSegment
    var personName: String? = nil
    var onSpeakerTapped: (() -> Void)? = nil

    private var speakerLabel: String {
        if segment.isUser { return "You" }
        if let name = personName { return name }
        return "Speaker \(segment.speakerId)"
    }

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = Int(seconds)
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: OmiSpace.xs) {
                speakerName
                Text(formatTime(segment.start))
                    .scaledFont(size: 11)
                    .foregroundColor(OmiColors.textQuaternary)
                Spacer()
            }

            Text(segment.text)
                .scaledFont(size: 14)
                .foregroundColor(OmiColors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !segment.translations.isEmpty {
                ForEach(segment.translations, id: \.lang) { translation in
                    Text(translation.text)
                        .scaledFont(size: 13)
                        .italic()
                        .foregroundColor(OmiColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.vertical, OmiSpace.xs)
    }

    @ViewBuilder
    private var speakerName: some View {
        if !segment.isUser, let onTap = onSpeakerTapped {
            Button(action: onTap) {
                HStack(spacing: 4) {
                    Text(speakerLabel)
                        .scaledFont(size: 12, weight: .semibold)
                    if personName == nil {
                        Image(systemName: "pencil")
                            .scaledFont(size: 10)
                    }
                }
                .foregroundColor(personName != nil ? OmiColors.purplePrimary : OmiColors.textTertiary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("transcript_speaker_button_\(segment.id)")
            .accessibilityLabel("Transcript speaker \(speakerLabel)")
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        } else {
            Text(speakerLabel)
                .scaledFont(size: 12, weight: .semibold)
                .foregroundColor(segment.isUser ? OmiColors.purplePrimary : OmiColors.textTertiary)
        }
    }
}

// MARK: - Extracted Row

/// One extracted item (task or event) in "What omi pulled from it". Each row is a
/// solid surface carrying the item text, an optional subtitle (event time), a
/// `StatusTag`, and a `SourceChip` pointing back at where it came from.
private struct ExtractedRow: View {
    let icon: String
    let text: String
    var subtitle: String? = nil
    let status: StatusTag.Status
    /// When set, overrides the tag's default label (e.g. "Added"/"Suggested" for
    /// events, which aren't quite "Done"/"Open").
    var statusLabelOverride: String? = nil
    var source: String?
    var isStruckThrough: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: OmiSpace.sm) {
            Image(systemName: icon)
                .scaledFont(size: 14)
                .foregroundColor(status == .done ? OmiColors.success : OmiColors.textTertiary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: OmiSpace.xxs) {
                Text(text)
                    .scaledFont(size: 14)
                    .foregroundColor(isStruckThrough ? OmiColors.textTertiary : OmiColors.textPrimary)
                    .strikethrough(isStruckThrough, color: OmiColors.textTertiary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let subtitle = subtitle {
                    Text(subtitle)
                        .scaledFont(size: 12)
                        .foregroundColor(OmiColors.textTertiary)
                }

                FlowLayout(spacing: OmiSpace.xs) {
                    if let override = statusLabelOverride {
                        OverrideTag(label: override, status: status)
                    } else {
                        StatusTag(status: status)
                    }
                    SourceChip(source: source)
                }
                .padding(.top, 2)
            }
        }
        .padding(OmiSpace.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OmiChrome.controlRadius)
                .fill(OmiColors.backgroundSecondary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: OmiChrome.controlRadius)
                .strokeBorder(OmiColors.border.opacity(0.3), lineWidth: 1)
        )
    }
}

/// A tag styled like `StatusTag` but with a custom label — used for events,
/// whose open/done axis reads better as "Suggested"/"Added".
private struct OverrideTag: View {
    let label: String
    let status: StatusTag.Status

    var body: some View {
        HStack(spacing: OmiSpace.xxs) {
            Image(systemName: status.icon)
                .scaledFont(size: 10, weight: .semibold)
            Text(label)
                .scaledFont(size: 11, weight: .semibold)
        }
        .foregroundColor(status.tint)
        .padding(.horizontal, OmiSpace.xs)
        .padding(.vertical, OmiSpace.xxs)
        .background(Capsule(style: .continuous).fill(status.tint.opacity(0.14)))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(label)")
    }
}

// MARK: - App Result Card

struct AppResultCard: View {
    let result: AppResponse
    let app: OmiApp?

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 10) {
                if let app = app {
                    AsyncImage(url: URL(string: app.image)) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        default:
                            RoundedRectangle(cornerRadius: 8)
                                .fill(OmiColors.backgroundTertiary)
                        }
                    }
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name)
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundColor(OmiColors.textPrimary)

                        Text(app.author)
                            .scaledFont(size: 11)
                            .foregroundColor(OmiColors.textTertiary)
                    }
                } else {
                    Image(systemName: "app.fill")
                        .scaledFont(size: 16)
                        .foregroundColor(OmiColors.textTertiary)
                        .frame(width: 32, height: 32)
                        .background(OmiColors.backgroundTertiary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    Text("App")
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundColor(OmiColors.textPrimary)
                }

                Spacer()

                Button(action: { withAnimation { isExpanded.toggle() } }) {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .scaledFont(size: 12)
                        .foregroundColor(OmiColors.textTertiary)
                }
                .buttonStyle(.plain)
            }

            // Content
            if isExpanded || result.content.count < 200 {
                Text(result.content)
                    .scaledFont(size: 13)
                    .foregroundColor(OmiColors.textSecondary)
                    .textSelection(.enabled)
                    .lineSpacing(4)
            } else {
                Text(result.content.prefix(200) + "...")
                    .scaledFont(size: 13)
                    .foregroundColor(OmiColors.textSecondary)
                    .textSelection(.enabled)
                    .lineSpacing(4)
            }

            // "Generated by" footer
            if let app = app {
                HStack(spacing: 6) {
                    AsyncImage(url: URL(string: app.image)) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        default:
                            RoundedRectangle(cornerRadius: 4)
                                .fill(OmiColors.backgroundTertiary)
                        }
                    }
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                    Text("Generated by \(app.name)")
                        .scaledFont(size: 11)
                        .foregroundColor(OmiColors.textTertiary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(OmiColors.backgroundTertiary.opacity(0.6))
                )
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(OmiColors.backgroundSecondary)
        )
    }
}

// MARK: - Suggested App Card

struct SuggestedAppCard: View {
    let app: OmiApp
    let isLoading: Bool
    let onTap: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                ZStack {
                    AsyncImage(url: URL(string: app.image)) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        default:
                            RoundedRectangle(cornerRadius: 12)
                                .fill(OmiColors.backgroundTertiary)
                        }
                    }
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    if isLoading {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.black.opacity(0.5))
                            .frame(width: 56, height: 56)

                        ProgressView()
                            .scaleEffect(0.7)
                            .tint(.white)
                    }
                }

                Text(app.name)
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundColor(OmiColors.textPrimary)
                    .lineLimit(1)
            }
            .frame(width: 80)
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isHovering ? OmiColors.backgroundTertiary : OmiColors.backgroundSecondary)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .onHover { isHovering = $0 }
    }
}

// MARK: - App Selector Sheet

struct AppSelectorSheet: View {
    let apps: [OmiApp]
    let isLoading: Bool
    let onSelect: (OmiApp) -> Void
    let onDismiss: () -> Void

    @State private var selectedAppId: String?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Select App")
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundColor(OmiColors.textPrimary)

                Spacer()

                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 20)
                        .foregroundColor(OmiColors.textTertiary)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()
                .background(OmiColors.backgroundTertiary)

            // Apps list
            if apps.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "square.grid.2x2")
                        .scaledFont(size: 40)
                        .foregroundColor(OmiColors.textTertiary)

                    Text("No Apps Available")
                        .scaledFont(size: 14, weight: .medium)
                        .foregroundColor(OmiColors.textSecondary)

                    Text("Enable apps with memory capability to reprocess conversations")
                        .scaledFont(size: 12)
                        .foregroundColor(OmiColors.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(apps) { app in
                            AppSelectorRow(
                                app: app,
                                isSelected: selectedAppId == app.id,
                                isLoading: isLoading && selectedAppId == app.id
                            ) {
                                selectedAppId = app.id
                                onSelect(app)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                }
            }
        }
        .frame(width: 320, height: 400)
        .background(OmiColors.backgroundPrimary)
    }
}

struct AppSelectorRow: View {
    let app: OmiApp
    let isSelected: Bool
    let isLoading: Bool
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                AsyncImage(url: URL(string: app.image)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    default:
                        RoundedRectangle(cornerRadius: 10)
                            .fill(OmiColors.backgroundTertiary)
                    }
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundColor(OmiColors.textPrimary)

                    Text(app.author)
                        .scaledFont(size: 11)
                        .foregroundColor(OmiColors.textTertiary)
                }

                Spacer()

                if isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                } else if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .scaledFont(size: 18)
                        .foregroundColor(OmiColors.purplePrimary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected || isHovering ? OmiColors.backgroundTertiary : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .onHover { isHovering = $0 }
    }
}

// MARK: - Previews

extension ServerConversation {
    /// A fully-populated mock for previews — overview, transcript, and extracted
    /// tasks, so the receipt sections render.
    static func previewMock(transcript: Bool = true, extracted: Bool = true) -> ServerConversation {
        let segments: [TranscriptSegment] = transcript ? [
            TranscriptSegment(
                id: "s1", text: "Let's lock the redesign scope before standup tomorrow.",
                speaker: "speaker_0", isUser: false, personId: nil, start: 2, end: 6
            ),
            TranscriptSegment(
                id: "s2", text: "Agreed. I'll send the receipt-detail mock to the team tonight.",
                speaker: "speaker_1", isUser: true, personId: nil, start: 7, end: 12
            ),
            TranscriptSegment(
                id: "s3", text: "And we should book a 30-minute review for Thursday.",
                speaker: "speaker_0", isUser: false, personId: nil, start: 13, end: 17
            ),
        ] : []

        let actionItems: [ActionItem] = extracted ? [
            ActionItem(description: "Send the receipt-detail mock to the team", completed: false, deleted: false),
            ActionItem(description: "Lock the redesign scope", completed: true, deleted: false),
        ] : []

        let structured = Structured(
            title: "Redesign scope review",
            overview: "The team agreed to **lock the redesign scope** before tomorrow's standup. Action items were captured for the mock hand-off and a follow-up review.",
            emoji: "\u{1F5C2}",
            category: "work",
            actionItems: actionItems,
            events: []
        )

        return ServerConversation(
            id: "preview-conversation",
            createdAt: Date(),
            startedAt: Date().addingTimeInterval(-1800),
            finishedAt: Date().addingTimeInterval(-600),
            structured: structured,
            transcriptSegments: segments,
            geolocation: nil,
            photos: [],
            appsResults: [],
            source: .desktop,
            language: "en",
            status: .completed,
            discarded: false,
            deleted: false,
            isLocked: false,
            starred: false,
            folderId: nil,
            inputDeviceName: nil
        )
    }
}

#Preview("Detail — Wide / Light") {
    ConversationDetailView(
        conversation: .previewMock(),
        onBack: {}
    )
    .frame(width: 900, height: 720)
    .background(OmiColors.backgroundPrimary)
    .preferredColorScheme(.light)
}

#Preview("Detail — Wide / Dark") {
    ConversationDetailView(
        conversation: .previewMock(),
        onBack: {}
    )
    .frame(width: 900, height: 720)
    .background(OmiColors.backgroundPrimary)
    .preferredColorScheme(.dark)
}

#Preview("Detail — Narrow / Light") {
    ConversationDetailView(
        conversation: .previewMock(),
        onBack: {}
    )
    .frame(width: 540, height: 760)
    .background(OmiColors.backgroundPrimary)
    .preferredColorScheme(.light)
}

#Preview("Detail — Narrow / Dark (empty extraction)") {
    ConversationDetailView(
        conversation: .previewMock(transcript: false, extracted: false),
        onBack: {}
    )
    .frame(width: 540, height: 760)
    .background(OmiColors.backgroundPrimary)
    .preferredColorScheme(.dark)
}
