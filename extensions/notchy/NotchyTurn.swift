// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// One question and its answer. The last few go along with the next question.
struct NotchyTurn: Equatable {
    var asked: String
    var image: Data?
    var answered: String

    /// The last six turns, and no more than thirty thousand characters: a long file is not sent for ever. Only the newest picture stays.
    static func trimmed(_ turns: [NotchyTurn], count: Int = 6, characters: Int = 30_000) -> [NotchyTurn] {
        var kept: [NotchyTurn] = [], size = 0
        for var turn in turns.suffix(count).reversed() {
            size += turn.asked.count + turn.answered.count
            if size > characters, !kept.isEmpty { break }
            if kept.contains(where: { $0.image != nil }) { turn.image = nil }
            kept.insert(turn, at: 0)
        }
        return kept
    }

    /// The same turn for the model that must answer with a JSON object: it copies the shape of its earlier answers
    var asCommand: NotchyTurn {
        let data = (try? JSONSerialization.data(withJSONObject: ["action": "answer", "text": answered], options: .sortedKeys)) ?? Data()
        return NotchyTurn(asked: asked, image: image, answered: String(decoding: data, as: UTF8.self))
    }
}
