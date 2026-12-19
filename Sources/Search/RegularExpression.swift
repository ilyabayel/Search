import Foundation

extension NSRegularExpression {
    /// Compile a programmer-controlled pattern and explain an invalid expression.
    static func required(pattern: String, options: Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("Invalid regular expression \(pattern): \(error)")
        }
    }
}
