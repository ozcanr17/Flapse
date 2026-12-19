import SwiftUI
import SwiftData
import CloudKit

struct ContentView: View {

    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @AppStorage(AppTheme.storageKey) private var themeID = AppTheme.filmNegative.rawValue
    @AppStorage(ThemePreference.customEnabledKey) private var customThemeEnabled = false
    @AppStorage(ThemePreference.primaryHexKey) private var customPrimaryHex = ThemePreference.defaultPrimaryHex
    @AppStorage(ThemePreference.secondaryHexKey) private var customSecondaryHex = ThemePreference.defaultSecondaryHex
    @AppStorage(AppLanguage.storageKey) private var languageID = AppLanguage.system.rawValue

    @Environment(\.modelContext) private var modelContext
    @State private var isShowingSplash = true
    @State private var splashHasCleared = false
    @State private var isDataReady = false
    @State private var milestoneMessage: String?

    private var themeConfiguration: ThemeConfiguration {
        ThemePreference.configuration(
            themeID: themeID,
            customEnabled: customThemeEnabled,
            primaryHex: customPrimaryHex,
            secondaryHex: customSecondaryHex
        )
    }

    private var appLanguage: AppLanguage {
        AppLanguage(rawValue: languageID) ?? .system
    }

    var body: some View {
        ZStack {
            if isDataReady {
                MainTabView()
                    .accessibilityHidden(!splashHasCleared && hasSeenWelcome)
                    .allowsHitTesting(splashHasCleared || !hasSeenWelcome)
            } else {
                themeConfiguration.palette.canvas.ignoresSafeArea()
            }

            if isShowingSplash && hasSeenWelcome {
                LaunchSplashView()
                    .transition(.opacity)
                    .zIndex(1)
            }

            if let milestoneMessage {
                VStack {
                    Text(milestoneMessage)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(.orange.gradient, in: Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                        .padding(.top, 8)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(2)
            }
        }
        .fullScreenCover(isPresented: needsWelcome) {
            WelcomeView { hasSeenWelcome = true }
        }
        .tint(themeConfiguration.palette.accent)
        .environment(\.theme, themeConfiguration.palette)
        .preferredColorScheme(themeConfiguration.preferredColorScheme)
        .animation(.easeInOut(duration: 0.25), value: themeChangeToken)
        .environment(\.locale, appLanguage.localeIdentifier.map(Locale.init(identifier:)) ?? .autoupdatingCurrent)
        .environment(\.layoutDirection, appLanguage.isRightToLeft ? .rightToLeft : (appLanguage == .system ? (Locale.Language(identifier: Locale.preferredLanguages.first ?? "en").characterDirection == .rightToLeft ? .rightToLeft : .leftToRight) : .leftToRight))
        .id(languageID)
        .onChange(of: languageID) {
            LanguageOverrideBundle.apply(appLanguage)
        }
        .task {
            isDataReady = true
            await Task.yield()
            let repository = ProjectRepository(context: modelContext)
            try? repository.runStartupMaintenanceIfNeeded()
            try? repository.purgeExpiredProjects(retentionDays: 30, now: Date())
            try? repository.purgeExpiredEntries(retentionDays: 30, now: Date())
            TimelapseLibrary.purgeExpired(context: modelContext)
            try? await Task.sleep(for: .seconds(1.3))
            withAnimation(.easeOut(duration: 0.4), completionCriteria: .removed) {
                isShowingSplash = false
            } completion: {
                splashHasCleared = true
            }
            Task { @MainActor in
                await synchronizeSharedProjects()
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                let projects = (try? modelContext.fetch(FetchDescriptor<Project>())) ?? []
                WidgetStateWriter.update(projects: projects)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .flapseMilestone)) { notification in
            guard let message = notification.object as? String else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { milestoneMessage = message }
            Task {
                try? await Task.sleep(for: .seconds(2.4))
                withAnimation(.easeOut(duration: 0.3)) { milestoneMessage = nil }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .flapseDidAcceptShare)) { notification in
            guard let metadata = notification.object as? CKShare.Metadata else { return }
            Task { await importSharedProject(metadata) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .flapseCloudKitChanged)) { _ in
            Task { await synchronizeSharedProjects() }
        }
    }

    private var themeChangeToken: String {
        "\(themeID)-\(customThemeEnabled)-\(customPrimaryHex)-\(customSecondaryHex)"
    }

    /// Davet kabul edilince paylaşılan projeyi (önceki kareleriyle birlikte) yerel
    /// kütüphaneye indirir. Aynı paylaşım daha önce indirildiyse yinelenmez.
    private func importSharedProject(_ metadata: CKShare.Metadata) async {
        guard SharedProjectService.isEnabledForCurrentProcess else { return }
        guard let snapshot = try? await SharedProjectService.shared.fetchSharedProject(metadata) else { return }

        let shareName = snapshot.shareRecordName
        let descriptor = FetchDescriptor<Project>(
            predicate: #Predicate { $0.cloudShareRecordName == shareName }
        )
        if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty { return }

        let repository = ProjectRepository(context: modelContext)
        guard let project = try? repository.createProject(
            title: snapshot.title,
            category: ProjectCategory(rawValue: snapshot.categoryRaw) ?? .other,
            cadence: CaptureCadence(rawValue: snapshot.cadenceRaw) ?? .daily
        ) else { return }
        project.isCollaborative = true
        project.createdAt = snapshot.createdAt
        project.deletedAt = snapshot.deletedAt
        project.sharedUpdatedAt = snapshot.updatedAt
        project.cloudShareRecordName = snapshot.shareRecordName
        project.cloudRootRecordName = snapshot.rootRecordName
        project.cloudZoneName = snapshot.zoneName
        project.cloudOwnerName = snapshot.ownerName

        let entries = snapshot.entries.map { remote in
            let entry = Entry(id: remote.id, capturedAt: remote.capturedAt, imageData: remote.data)
            entry.imageRevision = remote.imageRevision
            entry.latitude = remote.latitude
            entry.longitude = remote.longitude
            entry.placeName = remote.placeName
            entry.deletedAt = remote.deletedAt
            entry.sharedUpdatedAt = remote.isLegacy ? Date() : remote.updatedAt
            entry.sharedImageUpdatedAt = remote.imageUpdatedAt
            return entry
        }
        try? repository.addEntries(entries, to: project)
    }

    private func synchronizeSharedProjects() async {
        guard SharedProjectService.isEnabledForCurrentProcess else { return }
        let descriptor = FetchDescriptor<Project>(
            predicate: #Predicate { $0.isCollaborative == true }
        )
        guard let projects = try? modelContext.fetch(descriptor) else { return }
        for project in projects {
            await SharedProjectService.shared.synchronize(project, context: modelContext)
        }
    }

    private var needsWelcome: Binding<Bool> {
        Binding(
            get: { !hasSeenWelcome },
            set: { hasSeenWelcome = !$0 }
        )
    }
}

private struct LaunchSplashView: View {

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAnimating = false

    var body: some View {
        ZStack {
            theme.canvas.ignoresSafeArea()
            AnimatedAccentBackground(base: theme.accent)
                .opacity(isAnimating ? 0.16 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 20) {
                LogoMark(size: 108)
                    .rotationEffect(.degrees(isAnimating || reduceMotion ? 0 : -120))
                    .scaleEffect(isAnimating || reduceMotion ? 1 : 0.6)
                    .opacity(isAnimating ? 1 : 0)

                Text("Flapse")
                    .font(Theme.headline(24))
                    .foregroundStyle(theme.ink)
                    .opacity(isAnimating ? 1 : 0)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.7), value: isAnimating)
        }
        .onAppear { isAnimating = true }
    }
}

#Preview {
    ContentView()
        .modelContainer(AppModelContainer.makeInMemory())
        .environment(StoreService())
}
