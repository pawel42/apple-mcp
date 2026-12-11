/// Any inbound JSON-RPC message. Its kind follows from which members are present:
/// a request has `method` and `id`, a notification has only `method`, a response has neither.
struct InboundMessage: Decodable, Sendable {
    let id: RequestID?
    let method: String?
    let params: JSONValue?
}

/// A successful response to a request.
struct ResultResponse<Result: Encodable>: Encodable {
    let jsonrpc = "2.0"
    let id: RequestID
    let result: Result
}

/// A failed response. The id is `null` when the request couldn't be read far enough to find it.
struct ErrorResponse: Encodable {
    let id: RequestID?
    let error: JSONRPCError

    private enum CodingKeys: String, CodingKey {
        case jsonrpc, id, error
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("2.0", forKey: .jsonrpc)
        try container.encode(id, forKey: .id)
        try container.encode(error, forKey: .error)
    }
}

/// The empty object returned by methods that have nothing to report, such as `ping`.
struct EmptyResult: Encodable {}
