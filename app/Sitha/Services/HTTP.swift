import Foundation

enum APIError: LocalizedError {
    case missingKey(String)
    case http(Int, String)
    case invalidResponse(String)
    case refusal(String)
    case fileTooLarge(String)
    case other(String)

    var errorDescription: String? {
        switch self {
        case .missingKey(let name):
            return "Add your \(name) API key in Settings."
        case .http(let code, let body):
            let hint: String
            switch code {
            case 401, 403: hint = "The API key was rejected. Check it in Settings."
            case 413: hint = "The audio file is too large for this provider."
            case 429: hint = "Rate limit or quota reached. Wait a minute or check your plan/credits."
            case 500...599: hint = "The service had a temporary problem. Try again."
            default: hint = "Request failed."
            }
            return "\(hint) (HTTP \(code))\n\(body.prefix(400))"
        case .invalidResponse(let msg), .refusal(let msg), .fileTooLarge(let msg), .other(let msg):
            return msg
        }
    }
}

enum HTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 600     // long meetings take a while to transcribe
        config.timeoutIntervalForResource = 1800
        return URLSession(configuration: config)
    }()

    static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        return try validate(data, response)
    }

    static func upload(_ request: URLRequest, body: Data) async throws -> Data {
        let (data, response) = try await session.upload(for: request, from: body)
        return try validate(data, response)
    }

    private static func validate(_ data: Data, _ response: URLResponse) throws -> Data {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse("No HTTP response from server.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }
}

/// multipart/form-data body builder for audio uploads.
struct MultipartForm {
    let boundary = "SithaBoundary-\(UUID().uuidString)"
    private var body = Data()

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func addField(_ name: String, _ value: String) {
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        append("\(value)\r\n")
    }

    mutating func addFile(_ name: String, fileName: String, mimeType: String, data: Data) {
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(fileName)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        append("\r\n")
    }

    func finalized() -> Data {
        var out = body
        out.append(Data("--\(boundary)--\r\n".utf8))
        return out
    }

    private mutating func append(_ string: String) {
        body.append(Data(string.utf8))
    }
}
