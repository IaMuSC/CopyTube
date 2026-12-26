import SwiftUI

/// A category the user added: a name, an icon and the words to search for.
struct CustomCategory: Codable, Identifiable {
    var id = UUID()
    var name: String
    var icon: String
    var query: String
}

final class CategoryStore: ObservableObject {
    static let shared = CategoryStore()

    @Published var items: [CustomCategory] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: "categories") }
    }

    private init() {
        items = UserDefaults.standard.data(forKey: "categories")
            .flatMap { try? JSONDecoder().decode([CustomCategory].self, from: $0) } ?? []
    }
}

struct AddCategoryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var query = ""
    @State private var icon = "star.fill"
    private let icons = ["star.fill", "music.note", "gamecontroller.fill", "fork.knife", "airplane",
                         "pawprint.fill", "car.fill", "book.fill", "film.fill", "sportscourt.fill"]

    var body: some View {
        NavigationStack {
            Form {
                TextField("分類名稱", text: $name)
                TextField("搜尋關鍵字（空白就用名稱）", text: $query)
                Picker("圖示", selection: $icon) {
                    ForEach(icons, id: \.self) { Image(systemName: $0).tag($0) }
                }
                .pickerStyle(.palette)
            }
            .navigationTitle("新增分類")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加入") {
                        CategoryStore.shared.items.append(
                            CustomCategory(name: name, icon: icon, query: query.isEmpty ? name : query))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

struct CartoonView: View {
    let pick: (String) -> Void
    let openSaved: (String) -> Void
    @ObservedObject private var store = SeriesStore.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage("cartoons") private var added = ""   // one name per line
    @State private var name = ""
    @AppStorage("hiddenCartoons") private var hidden = ""
    private var shows: [String] {
        let gone = hidden.split(separator: "\n").map(String.init)
        return Region.current.cartoons.filter { !gone.contains($0) }
    }
    private var mine: [String] { added.split(separator: "\n").map(String.init) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(shows, id: \.self) { row($0) }
                        .onDelete { offsets in hidden += offsets.map { shows[$0] + "\n" }.joined() }
                    ForEach(mine, id: \.self) { row($0) }
                        .onDelete { offsets in
                            var list = mine
                            list.remove(atOffsets: offsets)
                            added = list.joined(separator: "\n")
                        }
                }
                if !store.lists.isEmpty {
                    Section("已整理的清單") {
                        ForEach(store.lists.keys.sorted(), id: \.self) { name in
                            Button(name, systemImage: "list.number") { openSaved(name) }
                                .swipeActions { Button("刪除", role: .destructive) { store.lists[name] = nil } }
                        }
                    }
                }
                if !hidden.isEmpty { Button("恢復預設分類") { hidden = "" } }
                Section("新增卡通") {
                    TextField("卡通名稱", text: $name)
                    Button("加入") {
                        added = (mine + [name]).joined(separator: "\n")
                        name = ""
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || mine.contains(name))
                }
            }
            .navigationTitle("卡通")
            .toolbar { Button("關閉") { dismiss() } }
        }
    }

    private func row(_ show: String) -> some View {
        Button(show, systemImage: "tv") { pick(show) }
    }
}
