import SwiftUI

struct Word: Identifiable {
    let text: String
    let sentence: String
    var id: String { text + sentence }
}

struct WordView: View {
    let word: Word
    @State private var ready = AI.ready
    @State private var settings = false
    @State private var explanation = ""
    @State private var busy = false
    @State private var failed = false
    @State private var dictionary = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(word.text).font(.largeTitle.bold())
                    Text(word.sentence).foregroundStyle(.secondary)
                    Button("查 iPhone 內建字典", systemImage: "book") { dictionary = true }
                }
                Section("詞性變化與例句（AI）") {
                    if !ready {
                        Button("設定 AI 服務", systemImage: "key") { settings = true }
                    } else if busy {
                        ProgressView()
                    } else if explanation.isEmpty {
                        Button("產生解說", systemImage: "sparkles") { ask() }
                    } else {
                        Text(explanation).textSelection(.enabled)
                    }
                    if ready && failed { Button("重試") { ask() } }
                }
            }
            .navigationTitle("單字")
        }
        .sheet(isPresented: $dictionary) { Dictionary(term: word.text) }
        .sheet(isPresented: $settings, onDismiss: { ready = AI.ready }) { AISettingsView() }
    }

    private func ask() {
        busy = true
        failed = false
        Task {
            do { explanation = try await explain() }
            catch {
                explanation = String(localized: "查詢失敗：\(error.localizedDescription)")
                failed = true
            }
            busy = false
        }
    }

    private func explain() async throws -> String {
        // Answer in the iPhone's language.
        let reader = Locale.preferredLanguages.first ?? "zh-Hant"
        let prompt = """
            Explain the word "\(word.text)" as used in this sentence: "\(word.sentence)".
            Write the whole answer in the language with code \(reader).
            Give in order: pronunciation, meaning here, part of speech, its inflected forms,
            and three example sentences with translations. Plain text, no Markdown.
            """
        return try await AI.ask(prompt)
    }
}

private struct Dictionary: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController { .init(term: term) }
    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}
