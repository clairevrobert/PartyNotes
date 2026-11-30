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
        // Must run before any other use of each service.
        Auth.auth().useEmulator(withHost: emulatorHost, port: 9099)

        let firestore = Firestore.firestore()
        let settings = firestore.settings
        settings.host = "\(emulatorHost):8080"
        settings.cacheSettings = MemoryCacheSettings()
        settings.isSSLEnabled = false
        firestore.settings = settings

        Functions.functions().useEmulator(withHost: emulatorHost, port: 5001)
        Storage.storage().useEmulator(withHost: emulatorHost, port: 9199)
        #endif
    }
}
