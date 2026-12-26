import SwiftUI

/// Episode lists that were already sorted, kept so they don't have to be searched again.
final class SeriesStore: ObservableObject {
    static let shared = SeriesStore()

    @Published var lists: [String: [FoundVideo]] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(lists), forKey: "series") }
    }

    private init() {
        lists = UserDefaults.standard.data(forKey: "series")
            .flatMap { try? JSONDecoder().decode([String: [FoundVideo]].self, from: $0) } ?? [:]
    }
}

struct EpisodeList: View {
    let name: String
    let open: (URL) -> Void
    /// Searches again and returns what was found.
    let search: () async -> [FoundVideo]
    @ObservedObject private var store = SeriesStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var status: String?

    var body: some View {
        NavigationStack {
            List {
                if let status { Text(status).foregroundStyle(.secondary) }
                ForEach(store.lists[name] ?? []) { video in
                    Button { open(video.url); dismiss() } label: {
                        HStack(alignment: .top) {
                            Text(Episodes.number(in: video.title).map { "\($0)" } ?? "–")
                                .font(.headline.monospacedDigit()).frame(width: 44, alignment: .leading)
                            Text(video.title).foregroundStyle(.primary)
                        }
                    }
                }
                .onDelete { store.lists[name]?.remove(atOffsets: $0) }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("關閉") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if busy {
                        ProgressView()
                    } else {
                        Menu("更新", systemImage: "arrow.clockwise") {
                            Button("加入新影片") { update(keepOld: true) }
                            Button("重新搜尋排序") { update(keepOld: false) }
                        }
                    }
                }
            }
        }
    }

    private func update(keepOld: Bool) {
        busy = true
        Task {
            let found = await search()
            busy = false
            if found.isEmpty { return status = String(localized: "這一頁沒有找到影片") }
            let old = keepOld ? store.lists[name] ?? [] : []
            let merged = Episodes.merged(old, found)
            status = String(localized: "新增 \(merged.count - old.count) 部")
            store.lists[name] = merged
        }
    }
}
