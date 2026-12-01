import XCTest
import BACKit
import NightKit
@testable import FriendsKit

// Expected values come from docs/CONTRACTS.md section 3 "Stretch 1" and from Claire's hand-worked
// Check A values (docs/BRIEF.md): 180 lb male, 4 drinks (56 g) -> 0.101%; 125 lb female, 3 drinks
// (42 g) -> 0.135%; one 14 g drink for the 180 lb male -> 0.025%. Label bands are the contract's
// table (buzzed 0.02, tipsy 0.05, drunk 0.08, veryDrunk 0.15, blackoutRisk 0.20, dangerous 0.30).
// Longer cases below were worked by hand from the same Widmark formula: grams / (lbs x 453.592 x r) x 100.
// Claire should re-verify those by hand (see the commit message). None come from the code under test.

final class UsernameTests: XCTestCase {
    func testNormalizeTrimsAndLowercases() {
        XCTAssertEqual(Username.normalize("  AliCe_1 \n"), "alice_1")
    }
    func testValidNames() {
        for ok in ["abc", "alice", "a_1", "user_name_2024", String(repeating: "a", count: 20)] {
            XCTAssertNil(Username.validate(ok), ok)
        }
    }
    func testTooShort() { XCTAssertEqual(Username.validate("ab"), .tooShort); XCTAssertEqual(Username.validate(""), .tooShort) }
    func testTooLong() { XCTAssertEqual(Username.validate(String(repeating: "a", count: 21)), .tooLong) }
    func testBadCharacters() {
        for bad in ["Alice", "al ice", "al-ice", "al.ice", "ali@ce", "é_é_é"] {
            XCTAssertEqual(Username.validate(bad), .badCharacter, bad)
        }
    }
    func testClaimWritesForNewUser() {
        let w = Username.claimWrites(uid: "u1", username: "alice", releasing: nil)
        XCTAssertEqual(w, [
            FirestoreWrite(path: "usernames/alice", op: .create,
                           fields: ["uid": .string("u1"), "createdAt": .serverTimestamp]),
            FirestoreWrite(path: "users/u1", op: .merge, fields: ["username": .string("alice")]),
        ])
    }
    func testRenameDeletesTheOldNameFirstInTheSameList() {
        let w = Username.claimWrites(uid: "u1", username: "alicia", releasing: "alice")
        XCTAssertEqual(w.map(\.path), ["usernames/alice", "usernames/alicia", "users/u1"])
        XCTAssertEqual(w.first?.op, .delete)
        XCTAssertEqual(w.dropFirst().first?.op, .create)
        XCTAssertEqual(w.dropFirst(2).first?.op, .merge)
    }
    func testRenamingToTheSameNameIsNotADeleteThenCreate() {
        let w = Username.claimWrites(uid: "u1", username: "alice", releasing: "alice")
        XCTAssertFalse(w.contains { $0.op == .delete })
    }
}

final class FriendsTests: XCTestCase {
    func testPairIdIsSortedEitherWay() {
        XCTAssertEqual(Friends.pairId("bob", "alice"), "alice_bob")
        XCTAssertEqual(Friends.pairId("alice", "bob"), "alice_bob")
    }
    func testRequestWrite() {
        XCTAssertEqual(Friends.requestWrite(from: "alice", to: "bob"),
                       FirestoreWrite(path: "users/bob/friendRequests/alice", op: .set,
                                      fields: ["fromUid": .string("alice"), "createdAt": .serverTimestamp]))
    }
    func testAcceptCreatesFriendshipAndDeletesTheRequest() {
        let w = Friends.acceptWrites(me: "bob", other: "alice", theyAlsoSentMe: false)
        XCTAssertEqual(w, [
            FirestoreWrite(path: "friendships/alice_bob", op: .set,
                           fields: ["uids": .stringArray(["alice", "bob"]), "createdAt": .serverTimestamp]),
            FirestoreWrite(path: "users/bob/friendRequests/alice", op: .delete),
        ])
    }
    func testAcceptWithACrossingRequestAlsoClearsMyRequestToThem() {
        let w = Friends.acceptWrites(me: "bob", other: "alice", theyAlsoSentMe: true)
        XCTAssertEqual(w.map(\.path), ["friendships/alice_bob", "users/bob/friendRequests/alice",
                                       "users/alice/friendRequests/bob"])
        XCTAssertEqual(w.dropFirst(2).first?.op, .delete)
    }
    func testDeclineCancelUnfriend() {
        XCTAssertEqual(Friends.declineWrite(me: "bob", from: "alice"),
                       FirestoreWrite(path: "users/bob/friendRequests/alice", op: .delete))
        XCTAssertEqual(Friends.cancelWrite(me: "alice", to: "bob"),
                       FirestoreWrite(path: "users/bob/friendRequests/alice", op: .delete))
        XCTAssertEqual(Friends.unfriendWrite("bob", "alice"),
                       FirestoreWrite(path: "friendships/alice_bob", op: .delete))
    }
    func testAddActionSendsARequestToAStranger() {
        XCTAssertEqual(Friends.addAction(me: "alice", other: "bob", friends: [], incomingFrom: []), .sendRequest)
    }
    func testAddActionAcceptsWhenTheyAlreadyAskedMe() {   // contract: crossing requests count as an accept
        XCTAssertEqual(Friends.addAction(me: "alice", other: "bob", friends: [], incomingFrom: ["bob"]), .acceptTheirRequest)
    }
    func testAddActionRefusesFriendsAndSelf() {
        XCTAssertEqual(Friends.addAction(me: "alice", other: "bob", friends: ["bob"], incomingFrom: []), .alreadyFriends)
        XCTAssertEqual(Friends.addAction(me: "alice", other: "alice", friends: [], incomingFrom: []), .cannotAddSelf)
    }
}

final class InviteTests: XCTestCase {
    func testInviteWrite() {
        XCTAssertEqual(Invites.inviteWrite(from: "alice", to: "carol", circleId: "ABCD2345"),
                       FirestoreWrite(path: "users/carol/invites/ABCD2345", op: .set,
                                      fields: ["fromUid": .string("alice"), "createdAt": .serverTimestamp]))
    }
    // testdata/trophies/expected_values.md, "Circle names": the invite carries the circle name when there is one.
    func testInviteWriteWithCircleName() {
        XCTAssertEqual(Invites.inviteWrite(from: "alice", to: "carol", circleId: "ABCD2345", circleName: "Fiesta"),
                       FirestoreWrite(path: "users/carol/invites/ABCD2345", op: .set,
                                      fields: ["fromUid": .string("alice"), "createdAt": .serverTimestamp,
                                               "circleName": .string("Fiesta")]))
    }
    func testInviteWriteWithNilNameOmitsTheField() {
        XCTAssertEqual(Invites.inviteWrite(from: "alice", to: "carol", circleId: "ABCD2345", circleName: nil).fields.keys.sorted(),
                       ["createdAt", "fromUid"])
    }
    func testDeleteWrite() {
        XCTAssertEqual(Invites.deleteWrite(me: "carol", circleId: "ABCD2345"),
                       FirestoreWrite(path: "users/carol/invites/ABCD2345", op: .delete))
    }
}

final class NightSummaryTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    private func at(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }
    private func drinks(_ n: Int, at hours: Double) -> [SummaryDrink] {
        (0..<n).map { _ in SummaryDrink(time: at(hours), grams: 14) }
    }

    func testNoDrinksIsSober() {
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: []), .sober)
    }
    // Check A case 1: 56 g, 180 lb male = 0.101% -> drunk (0.08 to 0.15).
    func testCheckACase1PeaksDrunk() {
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: drinks(4, at: 0)), .drunk)
    }
    // Check A case 2: 42 g, 125 lb female = 0.135% -> drunk.
    func testCheckACase2PeaksDrunk() {
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 125, sex: .female, drinks: drinks(3, at: 0)), .drunk)
    }
    // Hand-worked: 84 g, 180 lb male = 84 / 55,520 x 100 = 0.1513% -> veryDrunk.
    func testSixDrinksPeakVeryDrunk() {
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: drinks(6, at: 0)), .veryDrunk)
    }
    // Hand-worked: 112 g -> 0.2017% -> blackoutRisk; 168 g -> 0.3026% -> dangerous.
    func testEightDrinksPeakBlackoutRisk() {
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: drinks(8, at: 0)), .blackoutRisk)
    }
    func testTwelveDrinksPeakDangerous() {
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: drinks(12, at: 0)), .dangerous)
    }
    // Check A case 3: 14 g at 8 pm and 14 g at 11 pm, 180 lb male: after the second drink 0.025% ->
    // buzzed. Adding the grams ("total minus elapsed") would give 0.005% (wrong), so peak is buzzed.
    func testSpacedDrinksPeakBuzzedNotTotalGrams() {
        let d = [SummaryDrink(time: at(0), grams: 14), SummaryDrink(time: at(3), grams: 14)]
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: d), .buzzed)
    }
    // The peak is right after the last drink of a heavy start even if the person kept sipping
    // slowly later: 4 drinks at once (0.101%), then nothing for 10 hours. Still drunk.
    func testPeakIsNotTheEndOfNightValue() {
        let d = drinks(4, at: 0) + [SummaryDrink(time: at(10), grams: 14)]
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: d), .drunk)
    }
    // Order of the input must not matter (BACKit sorts by time).
    func testUnsortedInput() {
        let d = [SummaryDrink(time: at(3), grams: 14), SummaryDrink(time: at(0), grams: 14)]
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: d), .buzzed)
    }
    // Water or a non-alcoholic drink (0 g) never raises the level.
    func testZeroGramDrinksAreIgnored() {
        let d = [SummaryDrink(time: at(0), grams: 0), SummaryDrink(time: at(1), grams: 0)]
        XCTAssertEqual(NightSummaries.peakLabel(weightLbs: 180, sex: .male, drinks: d), .sober)
    }
    func testHistoryWriteHasExactlyTheThreeContractKeys() {
        let w = NightSummaries.historyWrite(uid: "u1", nightId: "n1", startedAt: at(0), endedAt: at(5), peak: .veryDrunk)
        XCTAssertEqual(w.path, "users/u1/history/n1")
        XCTAssertEqual(w.op, .set)
        XCTAssertEqual(w.fields, ["startedAt": .timestamp(at(0)), "endedAt": .timestamp(at(5)),
                                  "peakLabel": .string("veryDrunk")])
    }
    func testEveryLabelUsesItsRawValue() {
        for label in BACLabel.allCases {
            let w = NightSummaries.historyWrite(uid: "u", nightId: "n", startedAt: at(0), endedAt: at(1), peak: label)
            XCTAssertEqual(w.fields["peakLabel"], .string(label.rawValue))
        }
    }
    func testMissingSummariesForBackfill() {
        XCTAssertEqual(NightSummaries.missing(endedNightIds: ["a", "b", "c"], existing: ["b"]), ["a", "c"])
        XCTAssertEqual(NightSummaries.missing(endedNightIds: [], existing: ["b"]), [])
        XCTAssertEqual(NightSummaries.missing(endedNightIds: ["a"], existing: ["a"]), [])
    }
}
