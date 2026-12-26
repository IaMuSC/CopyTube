import SwiftUI
import Security

struct Word: Identifiable {
    let text: String
    let sentence: String
    var id: String { text + sentence }
}

/// The Gemini key lives in the iPhone keychain, never in the code.
private enum APIKey {
    static let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "gemini"]

    static func load() -> String {
        var out: CFTypeRef?
        let search = query.merging([kSecReturnData: true]) { $1 }
        SecItemCopyMatching(search as CFDictionary, &out)
        return (out as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    static func save(_ key: String) {
        SecItemDelete(query as CFDictionary)
        SecItemAdd(query.merging([kSecValueData: Data(key.utf8)]) { $1 } as CFDictionary, nil)
    }
}

struct WordView: View {
    let word: Word
    @State private var key = APIKey.load()
    @State private var entered = ""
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
                Section("詞性變化與例句（Gemini）") {
                    if key.isEmpty {
                        SecureField("貼上你的 Gemini API 金鑰", text: $entered)
                        Button("儲存金鑰") { APIKey.save(entered); key = APIKey.load() }.disabled(entered.isEmpty)
                        Text("金鑰只存在這支手機。查詢時會把這個單字和句子傳給 Google。").font(.caption)
                    } else if busy {
                        ProgressView()
                    } else if explanation.isEmpty {
                        Button("產生解說", systemImage: "sparkles") { ask() }
                    } else {
                        Text(explanation).textSelection(.enabled)
                        Button("更換金鑰") { APIKey.save(""); key = ""; explanation = "" }
                    }
                    if !key.isEmpty && failed { Button("重試") { ask() } }
                }
            }
            .navigationTitle("單字")
        }
        .sheet(isPresented: $dictionary) { Dictionary(term: word.text) }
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
        var request = URLRequest(url: URL(string:
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent")!)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["contents": [["parts": [["text": prompt]]]]])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw NSError(domain: "Gemini", code: status,
                          userInfo: [NSLocalizedDescriptionKey: String(localized: "Gemini 回應 \(status)，請檢查金鑰或額度")])
        }
        struct Reply: Decodable {
            struct Candidate: Decodable { let content: Content }
            struct Content: Decodable { let parts: [Part] }
            struct Part: Decodable { let text: String? }
            let candidates: [Candidate]
        }
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        return reply.candidates.first?.content.parts.compactMap(\.text).joined() ?? ""
    }
}

private struct Dictionary: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController { .init(term: term) }
    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}
