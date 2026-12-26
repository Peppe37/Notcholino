// SPDX-License-Identifier: GPL-3.0-only
import Foundation

@main struct Test {
    static func main() {
        let turns = (1...9).map { NotchyTurn(asked: "q\($0)", image: $0 == 5 || $0 == 7 ? Data([1]) : nil, answered: "a\($0)") }
        let kept = NotchyTurn.trimmed(turns)
        precondition(kept.map(\.asked) == ["q4", "q5", "q6", "q7", "q8", "q9"], "the last six, in order")
        precondition(kept.filter { $0.image != nil }.map(\.asked) == ["q7"], "only the newest picture")

        let long = [NotchyTurn(asked: String(repeating: "x", count: 29_000), answered: "a"), NotchyTurn(asked: String(repeating: "y", count: 2_000), answered: "b")]
        precondition(NotchyTurn.trimmed(long).count == 1, "a long file is let go")
        precondition(NotchyTurn.trimmed([long[0], long[0]]).count == 1, "the newest stays even when it is long")

        let command = NotchyTurn(asked: "q", answered: "He said \"hi\"\nand left").asCommand.answered
        let json = try! JSONSerialization.jsonObject(with: Data(command.utf8)) as! [String: String]
        precondition(json == ["action": "answer", "text": "He said \"hi\"\nand left"])
        print("notchy: ok")
    }
}
