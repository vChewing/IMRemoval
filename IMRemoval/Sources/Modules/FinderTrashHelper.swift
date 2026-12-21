// (c) 2023 and onwards The vChewing Project (MIT License).
// ====================
// This code is released under the MIT license (SPDX-License-Identifier: MIT)

import AppKit

// MARK: - FinderTrashHelper

enum FinderTrashHelper {
  // MARK: Internal

  struct Outcome {
    let movedURLs: [URL]
    let failedURLs: [URL]
    let errorMessage: String?
  }

  static func moveToTrash(_ urls: [URL], completion: @escaping (Outcome) -> ()) {
    guard !urls.isEmpty else {
      DispatchQueue.main.async {
        completion(Outcome(movedURLs: [], failedURLs: [], errorMessage: nil))
      }
      return
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let outcome = executeMoveToTrash(urls)
      DispatchQueue.main.async {
        completion(outcome)
      }
    }
  }

  // MARK: Private

  private static func executeMoveToTrash(_ urls: [URL]) -> Outcome {
    let targets = urls.map { url -> String in
      "POSIX file \"\(escapeAppleScriptString(url.path))\" as alias"
    }.joined(separator: ", ")
    let scriptSource = """
    tell application "Finder"
      activate
      delete {\(targets)}
    end tell
    """
    guard let script = NSAppleScript(source: scriptSource) else {
      return Outcome(
        movedURLs: [],
        failedURLs: urls,
        errorMessage: "Unable to create Finder AppleScript."
      )
    }
    var errorInfo: NSDictionary?
    script.executeAndReturnError(&errorInfo)
    if let errorInfo = errorInfo {
      let message = errorInfo[NSAppleScript.errorMessage] as? String
      return Outcome(movedURLs: [], failedURLs: urls, errorMessage: message)
    }
    return Outcome(movedURLs: urls, failedURLs: [], errorMessage: nil)
  }

  private static func escapeAppleScriptString(_ value: String) -> String {
    value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
  }
}
