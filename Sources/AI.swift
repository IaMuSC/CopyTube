import SwiftUI
import Security

/// The person's own AI service: Gemini, or anything that speaks the OpenAI chat format.
enum AI {
    static var openAI: Bool { UserDefaults.standard.string(forKey: "aiProvider") == "openai" }
    static var baseURL: String { UserDefaults.standard.string(forKey: "aiBaseURL") ?? "https://api.openai.com/v1" }
    static var model: String { UserDefaults.standard.string(forKey: "aiModel") ?? "" }

    /// Ready to be asked. A server on the own computer may not want a key.
    static var ready: Bool { openAI ? !model.isEmpty && URL(string: baseURL)?.host != nil : !key.isEmpty }

    /// Keys live in the keychain, never in the code, and each only goes to the server it was typed for.
    private static var keyQuery: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword,
         kSecAttrService: openAI ? "openai:" + (URL(string: baseURL)?.host ?? "") : "gemini"]
    }

    static var key: String {
        get {
            var out: CFTypeRef?
            SecItemCopyMatching(keyQuery.merging([kSecReturnData: true]) { $1 } as CFDictionary, &out)
            return (out as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        set {
            SecItemDelete(keyQuery as CFDictionary)
            if !newValue.isEmpty {
                SecItemAdd(keyQuery.merging([kSecValueData: Data(newValue.utf8)]) { $1 } as CFDictionary, nil)
            }
        }
    }

    static func ask(_ prompt: String) async throws -> String {
        let address = openAI ? baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions"
            : "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent"
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any]
        if openAI {
            if !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
            body = ["model": model, "messages": [["role": "user", "content": prompt]]]
        } else {
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            body = ["contents": [["parts": [["text": prompt]]]]]
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            // Both kinds of service say what is wrong here; it beats guessing from the number.
            struct Failure: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
            var text = String(localized: "AI 回應 \(status)，請檢查金鑰、型號或額度")
            if let said = try? JSONDecoder().decode(Failure.self, from: data).error.message { text += "\n" + said }
            throw NSError(domain: "AI", code: status, userInfo: [NSLocalizedDescriptionKey: text])
        }
        struct Gemini: Decodable {
            struct Candidate: Decodable { let content: Content }
            struct Content: Decodable { let parts: [Part] }
            struct Part: Decodable { let text: String? }
            let candidates: [Candidate]
        }
        struct Chat: Decodable {
            struct Choice: Decodable { let message: Message }
            struct Message: Decodable { let content: String }
            let choices: [Choice]
        }
        if openAI { return try JSONDecoder().decode(Chat.self, from: data).choices.first?.message.content ?? "" }
        return try JSONDecoder().decode(Gemini.self, from: data)
            .candidates.first?.content.parts.compactMap(\.text).joined() ?? ""
    }

    // MARK: - Subtitles

    /// Translates subtitle lines a block at a time, the block being watched first. Only the words
    /// change: each translation stays with its own line, so the timing stays right.
    @MainActor
    static func translate(_ lines: [Line], id: String, title: String,
                          position: () -> Double, apply: (Int, String) -> Void) async throws {
        let language = Captions.language, size = 30
        let file = URL.cachesDirectory.appendingPathComponent(
            "ai \(language) \(openAI ? model : "gemini") \(id).json".replacingOccurrences(of: "/", with: "-"))
        var known = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:]
        for (i, line) in lines.enumerated() { if let text = known[line.text] { apply(i, text) } }

        var blocks = Set(lines.indices.filter { known[lines[$0].text] == nil }.map { $0 / size })
        while !blocks.isEmpty {
            try Task.checkCancellation()
            let now = (lines.lastIndex { $0.start <= position() } ?? 0) / size
            let block = blocks.filter { $0 >= now }.min() ?? blocks.min()!
            let range = block * size..<min((block + 1) * size, lines.count)
            let numbered = range.map { ["n": $0, "t": lines[$0].text] as [String: Any] }
            let json = String(decoding: try JSONSerialization.data(withJSONObject: numbered), as: UTF8.self)
            let reply = try await ask("""
                These are consecutive subtitle lines of the video "\(title)". Translate each into the \
                language with code \(language), natural and consistent, using the neighbouring lines as context. \
                Keep one output item per input item with the same "n". \
                Reply with only a JSON array like [{"n":0,"t":"..."}].
                \(json)
                """)
            try Task.checkCancellation()
            for (n, text) in parse(reply) where range.contains(n) {
                known[lines[n].text] = text
                apply(n, text)
            }
            blocks.remove(block)     // lines the reply skipped keep their old translation
            try? JSONEncoder().encode(known).write(to: file)
        }
    }

    /// The numbered lines in a reply, whatever the model put around them.
    static func parse(_ reply: String) -> [(Int, String)] {
        struct Item: Decodable { let n: Int; let t: String }
        guard let start = reply.firstIndex(of: "["), let end = reply.lastIndex(of: "]"), start < end,
              let items = try? JSONDecoder().decode([Item].self, from: Data(reply[start...end].utf8))
        else { return [] }
        return items.map { ($0.n, $0.t) }
    }
}

struct AISettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("aiProvider") private var provider = "gemini"
    @AppStorage("aiBaseURL") private var baseURL = "https://api.openai.com/v1"
    @AppStorage("aiModel") private var model = ""
    @AppStorage("aiLive") private var live = false
    @State private var entered = ""
    @State private var saved = false
    @State private var testing = false
    @State private var result: (ok: Bool, text: String)?

    var body: some View {
        NavigationStack {
            Form {
                Picker("AI 服務", selection: $provider) {
                    Text(verbatim: "Gemini").tag("gemini")
                    Text("OpenAI 相容").tag("openai")
                }
                if provider == "openai" {
                    Section("伺服器網址") {
                        TextField(text: $baseURL) { Text(verbatim: "https://api.openai.com/v1") }
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                    Section("型號名稱") {
                        TextField("向服務商查詢型號名稱", text: $model)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                Section("API 金鑰") {
                    if saved {
                        Label("金鑰已儲存", systemImage: "checkmark.circle")
                        Button("移除金鑰", role: .destructive) { AI.key = ""; saved = false }
                    } else {
                        SecureField("貼上 API 金鑰", text: $entered)
                        Button("儲存金鑰") { AI.key = entered; entered = ""; saved = !AI.key.isEmpty }
                            .disabled(entered.isEmpty)
                    }
                }
                Section {
                    Button("測試連線", systemImage: "bolt.horizontal") { test() }
                        .disabled(testing || (entered.isEmpty && !AI.ready))
                    if testing { ProgressView() }
                    if let result {
                        Label(result.text, systemImage: result.ok ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(result.ok ? .green : .red)
                            .textSelection(.enabled)
                    }
                }
                Section {
                    Toggle("播放時用 AI 即時翻譯", isOn: $live)
                } footer: {
                    Text("金鑰只存在這台裝置。翻譯時會把字幕和片名傳給你選的服務，費用算在你的帳號。")
                }
            }
            .navigationTitle("AI 翻譯設定")
            .toolbar { Button("完成") { dismiss() } }
            .onAppear { saved = !AI.key.isEmpty }
            .onChange(of: provider) { saved = !AI.key.isEmpty; result = nil }
            .onChange(of: baseURL) { saved = !AI.key.isEmpty; result = nil }
            .onChange(of: model) { result = nil }
        }
    }

    /// Asks for one word, so a wrong key, address or model shows up here and not while watching.
    private func test() {
        if !entered.isEmpty { AI.key = entered; entered = ""; saved = !AI.key.isEmpty }
        testing = true
        result = nil
        Task {
            do {
                let reply = try await AI.ask("Reply with the single word OK.")
                result = reply.isEmpty ? (false, String(localized: "服務有回應，但沒有內容，請檢查型號名稱"))
                    : (true, String(localized: "設定正確，AI 已回覆"))
            } catch { result = (false, error.localizedDescription) }
            testing = false
        }
    }
}
