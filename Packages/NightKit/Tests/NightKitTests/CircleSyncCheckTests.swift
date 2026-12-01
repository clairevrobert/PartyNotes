import XCTest
import BACKit
@testable import NightKit

// CHECK C (sync). Runs only under scripts/run_sync_check.sh, which starts an isolated
// Local Emulator Suite (rules: firebase/firestore.rules) and sets the emulator env vars.
// Every write below comes from NightKit (the code the app uses); this file only sends
// them over the Firestore REST API. Expected numbers come from
// testdata/circle/expected_values.md (C1, C2). No credentials, no sleeping.

private struct Emu {
    let fs: String   // http://host:port
    let auth: String
    let project = "demo-pn-check-c"

    static func fromEnv() -> Emu? {
        let e = ProcessInfo.processInfo.environment
        guard let f = e["FIRESTORE_EMULATOR_HOST"], let a = e["FIREBASE_AUTH_EMULATOR_HOST"] else { return nil }
        return Emu(fs: "http://\(f)", auth: "http://\(a)")
    }

    private var docs: String { "\(fs)/v1/projects/\(project)/databases/(default)/documents" }
    private var docsName: String { "projects/\(project)/databases/(default)/documents" }

    func signUp() async throws -> (token: String, uid: String) {
        var r = URLRequest(url: URL(string: "\(auth)/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake")!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data("{}".utf8)
        let (d, _) = try await URLSession.shared.data(for: r)
        let j = try JSONSerialization.jsonObject(with: d) as? [String: Any] ?? [:]
        return (j["idToken"] as? String ?? "", j["localId"] as? String ?? "")
    }

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()

    private func encode(_ v: FieldValue) -> [String: Any] {
        switch v {
        case .string(let s): return ["stringValue": s]
        case .double(let d): return ["doubleValue": d]
        case .timestamp(let t): return ["timestampValue": Emu.iso.string(from: t)]
        case .serverTimestamp: return ["nullValue": NSNull()]   // replaced by a transform
        case .null: return ["nullValue": NSNull()]
        case .stringArray(let a): return ["arrayValue": ["values": a.map { ["stringValue": $0] }]]
        case .map(let m): return ["mapValue": ["fields": m.mapValues(encode)]]
        }
    }

    private func rest(_ w: FirestoreWrite) -> [String: Any] {
        let name = "\(docsName)/\(w.path)"
        if w.op == .delete { return ["delete": name] }
        var plain: [String: Any] = [:]
        var transforms: [[String: Any]] = []
        for (k, v) in w.fields {
            if v == .serverTimestamp { transforms.append(["fieldPath": k, "setToServerValue": "REQUEST_TIME"]) }
            else { plain[k] = encode(v) }
        }
        var out: [String: Any] = ["update": ["name": name, "fields": plain]]
        if w.op == .merge { out["updateMask"] = ["fieldPaths": Array(plain.keys)] }
        if w.op == .create { out["currentDocument"] = ["exists": false] }
        if !transforms.isEmpty { out["updateTransforms"] = transforms }
        return out
    }

    /// One atomic batch as `token`'s user. Returns the HTTP status.
    @discardableResult
    func commit(_ writes: [FirestoreWrite], as token: String) async throws -> Int {
        var r = URLRequest(url: URL(string: "\(docs):commit")!)
        r.httpMethod = "POST"
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["writes": writes.map(rest)])
        let (_, resp) = try await URLSession.shared.data(for: r)
        return (resp as? HTTPURLResponse)?.statusCode ?? -1
    }

    /// GET a document or collection. Returns (status, decoded plain values per document id).
    func read(_ path: String, as token: String) async throws -> (status: Int, docs: [String: [String: Any]]) {
        var r = URLRequest(url: URL(string: "\(docs)/\(path)")!)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (d, resp) = try await URLSession.shared.data(for: r)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200, let j = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { return (status, [:]) }
        var out: [String: [String: Any]] = [:]
        let list = (j["documents"] as? [[String: Any]]) ?? (j["fields"] != nil ? [j] : [])
        for doc in list {
            let id = (doc["name"] as? String)?.split(separator: "/").last.map(String.init) ?? ""
            out[id] = Emu.plain(doc["fields"] as? [String: Any] ?? [:])
        }
        return (status, out)
    }

    static func plain(_ fields: [String: Any]) -> [String: Any] {
        fields.mapValues { v in
            let m = v as? [String: Any] ?? [:]
            if let s = m["stringValue"] as? String { return s }
            if let d = m["doubleValue"] as? Double { return d }
            if let i = m["integerValue"] as? String { return Double(i) ?? 0 }
            if let t = m["timestampValue"] as? String { return iso.date(from: t) ?? Date.distantPast }
            if let mv = m["mapValue"] as? [String: Any] { return plain(mv["fields"] as? [String: Any] ?? [:]) }
            return NSNull()
        }
    }
}

private func drinkRecord(_ id: String, _ f: [String: Any]) -> DrinkRecord {
    DrinkRecord(id: id, time: f["time"] as? Date ?? .distantPast, name: f["name"] as? String ?? "",
                drinkType: f["drinkType"] as? String ?? "", sizeMl: f["sizeMl"] as? Double,
                abvPercent: f["abvPercent"] as? Double, flag: f["flag"] as? String ?? "")
}

private func expectCommit(_ emu: Emu, _ w: [FirestoreWrite], _ token: String, _ status: Int, _ msg: String,
                          file: StaticString = #filePath, line: UInt = #line) async throws {
    let got = try await emu.commit(w, as: token)
    XCTAssertEqual(got, status, msg, file: file, line: line)
}

final class CircleSyncCheckTests: XCTestCase {

    func testCheckC_AliceDrinkAppearsOnBobAndTotalsMatch() async throws {
        guard let emu = Emu.fromEnv() else { throw XCTSkip("run scripts/run_sync_check.sh (needs the emulator)") }
        let now = Date()
        var rng = SystemRandomNumberGenerator()

        let alice = try await emu.signUp(), bob = try await emu.signUp(), carol = try await emu.signUp()
        XCTAssertFalse(alice.uid.isEmpty)

        // Alice's private profile exists, so we can prove nobody else reads it.
        _ = try await emu.commit([
            FirestoreWrite(path: "users/\(alice.uid)/private/profile", op: .set,
                           fields: ["weightLbs": .double(180), "sex": .string("male")])], as: alice.token)

        // Alice creates the circle (one batch: circle + her member doc).
        let code = CircleRules.generateUniqueCode(using: &rng) { _ in false }
        let createStatus = try await emu.commit(
            CircleRules.create(code: code, creatorUid: alice.uid, displayName: "Alice"), as: alice.token)
        XCTAssertEqual(createStatus, 200, "Alice creates the circle")

        // Bob joins by code.
        let joinWrites = try CircleRules.join(circleId: code, uid: bob.uid, displayName: "Bob",
                                              knownCircle: nil, removed: false, ended: false, now: now)
        try await expectCommit(emu, joinWrites, bob.token, 200, "Bob joins")

        // Alice starts a night and shares it (the circle doc is readable now that she is a member).
        let circleDoc = try await emu.read("circles/\(code)", as: alice.token)
        let created = circleDoc.docs[code]?["createdAt"] as? Date
        XCTAssertNotNil(created, "Alice can read the circle")
        let circle = CircleInfo(id: code, creatorUid: alice.uid, createdAt: created ?? now)

        var aNight = NightSource(id: "nA", ownerUid: alice.uid, startedAt: now.addingTimeInterval(-600),
                                 lastActivityAt: now, circleIds: [], snapshotBAC: 0.100, snapshotAsOf: now)
        try await expectCommit(emu, NightSync.nightWrites(aNight), alice.token, 200, "")
        let attached = try NightSync.attach(aNight, drinks: [], to: circle, ended: false, now: now)
        aNight = attached.night
        try await expectCommit(emu, attached.writes, alice.token, 200, "Alice shares tonight")

        // Alice logs two beers (354.88 mL, 5%).
        for i in 1...2 {
            let d = DrinkRecord(id: "a\(i)", time: now.addingTimeInterval(-Double(i) * 60), name: "Beer",
                                drinkType: "beer", sizeMl: 354.88, abvPercent: 5,
                                photoPath: "drinkPhotos/\(alice.uid)/nA/a\(i).jpg", gramsBasis: "ai")
            try await expectCommit(emu, NightSync.addDrink(d, to: aNight), alice.token, 200, "Alice logs beer \(i)")
        }

        // Bob starts his night, shares it, logs a shot and a water.
        var bNight = NightSource(id: "nB", ownerUid: bob.uid, startedAt: now.addingTimeInterval(-300),
                                 lastActivityAt: now, circleIds: [], snapshotBAC: 0.020, snapshotAsOf: now)
        try await expectCommit(emu, NightSync.nightWrites(bNight), bob.token, 200, "")
        let bAttached = try NightSync.attach(bNight, drinks: [], to: circle, ended: false, now: now)
        bNight = bAttached.night
        try await expectCommit(emu, bAttached.writes, bob.token, 200, "")
        let shot = DrinkRecord(id: "b1", time: now.addingTimeInterval(-120), name: "Shot", drinkType: "spirit",
                               sizeMl: 44.36, abvPercent: 40)
        let water = DrinkRecord(id: "b2", time: now.addingTimeInterval(-60), name: "Water", drinkType: "water",
                                sizeMl: 500, abvPercent: 0)
        for d in [shot, water] {
            try await expectCommit(emu, NightSync.addDrink(d, to: bNight), bob.token, 200, "")
        }

        // C: Bob sees Alice's drinks, correctly, and no private fields.
        let seenByBob = try await emu.read("circles/\(code)/nights/nA/drinks", as: bob.token)
        XCTAssertEqual(seenByBob.status, 200)
        XCTAssertEqual(seenByBob.docs.count, 2, "Alice's two drinks appear on Bob's device")
        for (_, f) in seenByBob.docs {
            XCTAssertEqual(f["name"] as? String, "Beer")
            XCTAssertEqual(f["sizeMl"] as? Double ?? 0, 354.88, accuracy: 0.001)
            XCTAssertEqual(f["abvPercent"] as? Double ?? 0, 5, accuracy: 0.001)
            XCTAssertNil(f["photoPath"]); XCTAssertNil(f["gramsBasis"])
        }
        let aliceNightSeenByBob = try await emu.read("circles/\(code)/nights/nA", as: bob.token)
        let mirror = aliceNightSeenByBob.docs["nA"] ?? [:]
        XCTAssertEqual(mirror["ownerUid"] as? String, alice.uid)
        XCTAssertEqual((mirror["snapshot"] as? [String: Any])?["bac"] as? Double ?? -1, 0.100, accuracy: 0.000001)
        XCTAssertNil(mirror["weightLbs"]); XCTAssertNil(mirror["sex"])

        // C1: group totals match from either side (42.0 g, 3 drinks; Alice 28.0/2, Bob 14.0/1).
        let aliceSide = try await emu.read("circles/\(code)/nights/nB/drinks", as: alice.token)
        let aliceDrinksOnBob = seenByBob.docs.map { drinkRecord($0.key, $0.value) }
        let bobDrinksOnAlice = aliceSide.docs.map { drinkRecord($0.key, $0.value) }
        let totalsOnBob = CircleView.totals(aliceDrinksOnBob + [shot, water])
        let totalsOnAlice = CircleView.totals(aliceDrinksOnBob + bobDrinksOnAlice)
        for t in [totalsOnBob, totalsOnAlice] {
            XCTAssertEqual(t.grams, 42.0, accuracy: 0.05)
            XCTAssertEqual(t.drinkCount, 3)
        }
        XCTAssertEqual(CircleView.totals(aliceDrinksOnBob).grams, 28.0, accuracy: 0.05)
        XCTAssertEqual(CircleView.totals(bobDrinksOnAlice).grams, 14.0, accuracy: 0.05)

        // C2: the label Bob computes from Alice's snapshot (0.100 now) is Drunk.
        let shown = CircleView.display(night: aNight, drinks: aliceDrinksOnBob, now: now)
        XCTAssertEqual(shown.label, BACLabel.drunk)

        // Privacy and access, as the contract says.
        let src = try await emu.read("users/\(alice.uid)/nights/nA", as: bob.token)
        XCTAssertEqual(src.status, 403, "Bob cannot read Alice's source night")
        let prof = try await emu.read("users/\(alice.uid)/private/profile", as: bob.token)
        XCTAssertEqual(prof.status, 403, "Bob cannot read Alice's weight and sex")
        let outsider = try await emu.read("circles/\(code)/nights/nA/drinks", as: carol.token)
        XCTAssertEqual(outsider.status, 403, "A non-member cannot read the mirror")

        // Removal: only the creator, after which Bob loses access and cannot rejoin.
        let bobTriesRemove = try CircleRules.remove(circle: circle, actor: alice.uid, target: bob.uid, now: now)
        try await expectCommit(emu, bobTriesRemove, bob.token, 403, "Bob cannot remove himself via removed/")
        try await expectCommit(emu, bobTriesRemove, alice.token, 200, "Alice removes Bob")
        let afterRemoval = try await emu.read("circles/\(code)/nights/nA/drinks", as: bob.token)
        XCTAssertEqual(afterRemoval.status, 403, "A removed member loses access")
        let rejoin = try CircleRules.join(circleId: code, uid: bob.uid, displayName: "Bob",
                                          knownCircle: nil, removed: false, ended: false, now: now)
        try await expectCommit(emu, rejoin, bob.token, 403, "A removed member cannot rejoin")
    }
}
