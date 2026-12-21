// (c) 2023 and onwards The vChewing Project (MIT License).
// ====================
// This code is released under the MIT license (SPDX-License-Identifier: MIT)

import SwiftUI

@main
struct IMRemovalApp: App {
  // MARK: Lifecycle

  init() {
    UserDefaults.standard.register(defaults: [
      "NSDisabledCharacterPaletteMenuItem": true,
      "NSDisabledDictationMenuItem": true,
    ])
  }

  // MARK: Internal

  var body: some Scene {
    WindowGroup {
      ContentView().onDisappear {
        NSApplication.shared.terminate(self)
      }
    }.commands {
      CommandGroup(replacing: CommandGroupPlacement.newItem) {}
    }
  }
}
