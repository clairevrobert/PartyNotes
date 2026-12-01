import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import FirebaseStorage

/// Configures Firebase once at launch. Debug builds talk only to the local
/// Emulator Suite (ports match firebase/firebase.json).
enum FirebaseSetup {
    static let emulatorHost = "127.0.0.1"

    static func configure() {
        FirebaseApp.configure()
        #if DEBUG
        // Defaults match firebase/firebase.json. `-emulatorAuthPort N` and `-emulatorFirestorePort N`
        // point a run at another emulator (the Phase 4 demo and UI test use 9599 and 8580).
        let authPort = launchPort("-emulatorAuthPort") ?? 9099
        let firestorePort = launchPort("-emulatorFirestorePort") ?? 8080
        // Must run before any other use of each service.
        Auth.auth().useEmulator(withHost: emulatorHost, port: authPort)

        let firestore = Firestore.firestore()
        let settings = firestore.settings
        settings.host = "\(emulatorHost):\(firestorePort)"
        settings.cacheSettings = MemoryCacheSettings()
        settings.isSSLEnabled = false
        firestore.settings = settings

        Functions.functions().useEmulator(withHost: emulatorHost, port: 5001)
        Storage.storage().useEmulator(withHost: emulatorHost, port: 9199)
        #endif
    }

    private static func launchPort(_ flag: String) -> Int? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), args.indices.contains(i + 1) else { return nil }
        return Int(args[i + 1])
    }
}
