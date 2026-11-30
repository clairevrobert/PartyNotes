//
//  PartyNotesApp.swift
//  PartyNotes
//
//  Created by Claire Robert on 11/29/26.
//

import SwiftUI
import FirebaseCore

class AppDelegate: NSObject, UIApplicationDelegate {
  func application(_ application: UIApplication,
                   didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
    FirebaseApp.configure()

    return true
  }
}

@main
struct PartyNotesApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
