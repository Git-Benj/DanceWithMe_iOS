import Foundation
import Shared

// Small helpers around the Kotlin types of the shared module.

extension Event: @retroactive Identifiable {}
extension InboxMessage: @retroactive Identifiable {}
extension Course: @retroactive Identifiable {}
extension AdminCourse: @retroactive Identifiable {}
extension Person: @retroactive Identifiable {}

extension KotlinLong {
    var value: Int64 { int64Value }
}

extension Int64 {
    var kotlin: KotlinLong { KotlinLong(value: self) }
}

extension Optional where Wrapped == Int64 {
    var kotlin: KotlinLong? { map { KotlinLong(value: $0) } }
}

/// The text of a failed server call: the server's message, or "No connection to the server".
func errorText(_ error: Error) -> String {
    let nsError = error as NSError
    if let kotlin = nsError.userInfo["KotlinException"] as? KotlinThrowable, let message = kotlin.message, !message.isEmpty {
        return message
    }
    let message = nsError.localizedDescription
    return message.isEmpty ? "Something went wrong" : message
}
