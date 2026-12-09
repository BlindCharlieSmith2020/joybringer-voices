// JoyBringer Voices
// Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
// SPDX-License-Identifier: GPL-2.0-or-later

import SwiftUI

@main
struct JoyBringerVoicesApp: App {
    init() {
        // Voices saved by 1.4.0 in a private folder are moved to the shared one, so VoiceOver sees them.
        if StudioStore.shared.migrateLegacy() > 0 { Announce.refreshSystemVoices() }
        // No App Group: copy saved voices to the shared keychain, if this install allows one.
        StudioSource.publish()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
