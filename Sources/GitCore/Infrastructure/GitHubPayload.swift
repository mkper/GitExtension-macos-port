extension GitHub {
    struct Payload: Encodable {
        let title: String
        let body: String
        let base: String
        let head: String
        let draft: Bool
    }
}
