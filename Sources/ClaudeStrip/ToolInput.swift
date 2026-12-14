import Foundation

/// The parts of a hook's `tool_input` worth showing on the Touch Bar. Each
/// tool sends its own fields; those not listed here are ignored.
struct ToolInput: Decodable {
    /// Bash.
    let command: String?
    /// Read, Edit, Write.
    let filePath: String?
    /// WebFetch.
    let url: String?
    /// Grep, Glob.
    let pattern: String?

    enum CodingKeys: String, CodingKey {
        case command
        case filePath = "file_path"
        case url
        case pattern
    }
}
